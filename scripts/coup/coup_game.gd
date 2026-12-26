class_name CoupGame
extends RefCounted
## Coup rules engine, ported from coup_online.js.
## No nodes, UI or networking: moves take a player id and return true if accepted.
## All game data lives in `state`, so a host can send it to clients as is
## (it contains every hand, so strip other players' cards before sending).

signal changed
signal event_logged(text: String, kind: String)
signal card_lost(player_id: String, card_type: String, eliminated: bool)
signal claim_proven(player_id: String, card_type: String)
signal action_played(role: String, anim: String)
signal blocked
signal challenged
signal targeted
signal resolved(action: String)  # an action went through

var state: Dictionary = {}


## players: [{"id": "p1", "name": "...", "is_ai": false}, ...]
func start(players: Array, extended := false, turn_seconds := CoupData.TURN_SECONDS, forced_roles: Array = []) -> bool:
	if players.size() < 2 or players.size() > 6:
		return false
	var roles: Array = forced_roles.duplicate()
	if roles.is_empty():
		roles = ["assassin", CoupData.CAPTAIN_FAMILY.pick_random(), "contessa",
			CoupData.DUKE_FAMILY.pick_random(), CoupData.AMB_FAMILY.pick_random()]
	var deck: Array = []
	for role in roles:
		deck.append_array([role, role, role])
	deck.shuffle()
	var list: Array = []
	for p in players:
		list.append({"id": p.id, "name": p.name, "is_ai": p.get("is_ai", false), "coins": 2,
			"hand": [{"type": deck.pop_back(), "lost": false}, {"type": deck.pop_back(), "lost": false}]})
	state = {
		"extended": extended, "mixed": forced_roles.is_empty(), "roles": roles, "deck": deck, "players": list,
		"turn_index": randi() % list.size(), "turn_seconds": turn_seconds, "turn_time_left": turn_seconds,
		"bank": 50 - list.size() * 2, "log": "", "winner_id": "", "out_order": [], "tax_assignments": [],
		"pending": {}, "pending_loss": {}, "pending_exchange": {}, "pending_estate": {},
		"pending_reactive_tax": {}, "pending_inspect": {}, "pending_jester": {}, "pending_share": {},
		"next_window": 0, "turn_no": 0,
	}
	_say("كل واحد بدا بزوز فلوس وزوز كوارط. التبلعيط محلول، أما \"تكذب!\" تستنى.")
	changed.emit()
	return true


# ── Queries ───────────────────────────────────────────────────

func player(id: String) -> Dictionary:
	for p in state.players:
		if p.id == id:
			return p
	return {}


func live_indices(p: Dictionary) -> Array:
	var out: Array = []
	if not p.is_empty():
		for i in p.hand.size():
			if not p.hand[i].lost:
				out.append(i)
	return out


func is_alive(id: String) -> bool:
	return not live_indices(player(id)).is_empty()


func alive_players() -> Array:
	return state.players.filter(func(p): return not live_indices(p).is_empty())


func current_player() -> Dictionary:
	return state.players[state.turn_index]


func thresholds() -> Dictionary:
	if state.extended:
		return {"coup": 14, "assassinate": 6, "must_coup": 20}
	return {"coup": 7, "assassinate": 3, "must_coup": 10}


## True while something is waiting for a player's answer.
func is_busy() -> bool:
	for key in ["pending", "pending_loss", "pending_exchange", "pending_estate",
			"pending_reactive_tax", "pending_inspect", "pending_jester", "pending_share"]:
		if not state[key].is_empty():
			return true
	return false


func _role_in(family: Array, fallback: String) -> String:
	for role in state.roles:
		if role in family:
			return role
	return fallback


func duke_role() -> String:
	return _role_in(CoupData.DUKE_FAMILY, "duke")


func amb_role() -> String:
	return _role_in(CoupData.AMB_FAMILY, "ambassador")


func captain_role() -> String:
	return _role_in(CoupData.CAPTAIN_FAMILY, "captain")


func claim_for(action: String) -> String:
	match action:
		"tax": return duke_role()
		"bureaucratTax": return "bureaucrat"
		"speculatorGamble": return "speculator"
		"assassinate": return "assassin"
		"exchange": return amb_role()
		"inquireExchange", "inquireInspect": return "inquisitor"
		"jesterDisorder": return "jester"
		"socialistShare": return "socialist"
		"steal": return captain_role()
		"invoice": return "lawyer"
		"taxAssignment": return "customsOfficer"
	return ""


func block_roles(action: String) -> Array:
	match action:
		"foreignAid": return [duke_role()]
		"assassinate": return ["contessa"]
		# An inheritance claim is not listed: it can only be challenged.
		"taxAssignment": return ["customsOfficer"]
		# Inquisitor and Socialist actions cannot be blocked.
		"steal", "invoice": return [captain_role(), amb_role()].filter(func(r): return r in state.roles)
		"jesterDisorder": return ["jester"] if "jester" in state.roles else []
	return []


## Actions this game's roles offer, ignoring coin limits (see can_start).
func actions_in_play() -> Array:
	var out: Array = ["income", "foreignAid"]
	out.append({"duke": "tax", "bureaucrat": "bureaucratTax", "speculator": "speculatorGamble"}[duke_role()])
	out.append({"captain": "steal", "lawyer": "invoice", "customsOfficer": "taxAssignment"}[captain_role()])
	match amb_role():
		"inquisitor": out.append_array(["inquireExchange", "inquireInspect"])
		"jester": out.append("jesterDisorder")
		"socialist": out.append("socialistShare")
		_: out.append("exchange")
	out.append_array(["assassinate", "coup"])
	return out


func can_start(action: String) -> bool:
	var coins: int = current_player().coins
	var th := thresholds()
	if action not in actions_in_play() or (coins >= th.must_coup and action != "coup"):
		return false
	if action == "assassinate":
		return coins >= th.assassinate
	if action == "coup":
		return coins >= th.coup
	return true


func claimant_id() -> String:
	var p: Dictionary = state.pending
	match p.get("stage", ""):
		"block": return p.blocker_id
		"deflect": return p.deflector_id
	return p.get("actor_id", "")


func responders() -> Array:
	var claimant := claimant_id()
	return alive_players().filter(func(p): return p.id != claimant)


## window_id (state.pending.id) rejects clicks meant for an earlier window.
func _can_respond(id: String, window_id: String) -> bool:
	var p: Dictionary = state.pending
	if p.is_empty() or (window_id != "" and window_id != p.id):
		return false
	return id != claimant_id() and is_alive(id)


func can_challenge(id: String, window_id := "") -> bool:
	return _can_respond(id, window_id) and (state.pending.stage == "block" or state.pending.claim != "") \
		and id not in state.pending.passes  # passing is final


func can_block(id: String, window_id := "") -> bool:
	var p: Dictionary = state.pending
	if not _can_respond(id, window_id) or p.stage != "" or p.block_roles.is_empty() or p.has("queued_block"):
		return false
	return p.action in ["foreignAid", "reactiveTax"] or p.target_id == "" or p.target_id == id


func can_deflect(id: String) -> bool:
	var p: Dictionary = state.pending
	return not p.is_empty() and p.stage == "" and not p.has("queued_block") and p.action == "assassinate" and p.can_deflect \
		and p.target_id == id and is_alive(id) and player(id).coins >= CoupData.DEFLECT_COST \
		and alive_players().size() > 2


# ── Moves as data (UI and network) ────────────────────────────

const MOVES := {"action": [TYPE_STRING, TYPE_STRING, TYPE_INT], "pass": [TYPE_STRING],
	"block": [TYPE_STRING, TYPE_STRING], "challenge": [TYPE_STRING],
	"deflect": [TYPE_STRING, TYPE_STRING], "loss": [TYPE_INT, TYPE_STRING],
	"exchange": [TYPE_ARRAY, TYPE_STRING],
	# New cards. The last value is always state.turn_no.
	"tax": [TYPE_STRING, TYPE_INT],  # role to tax
	"show": [TYPE_INT, TYPE_INT],  # examined player: hand index
	"inspect": [TYPE_BOOL, TYPE_INT],  # inquisitor: force the swap?
	"jester": [TYPE_INT, TYPE_INT, TYPE_INT],  # give, back
	"give": [TYPE_STRING, TYPE_INT, TYPE_INT],  # "coin"/"card", hand index
	"share": [TYPE_ARRAY, TYPE_ARRAY, TYPE_INT],  # own indices, giver ids
	"estate": [TYPE_BOOL, TYPE_INT],  # claim or skip
	"reactive": [TYPE_BOOL, TYPE_INT]}  # claim or pass


## Every move carries the turn or prompt it was made for, so a late or repeated
## click from the network cannot land on a later one.
func apply(id: String, move: Array) -> bool:
	if state.is_empty() or state.winner_id != "" or move.is_empty() or not MOVES.has(str(move[0])):
		return false
	var types: Array = MOVES[str(move[0])]
	if move.size() != types.size() + 1:
		return false
	for i in types.size():
		if typeof(move[i + 1]) != types[i]:
			return false
	match str(move[0]):
		"action": return move[3] == state.turn_no and start_action(id, move[1], move[2])
		"pass": return pass_response(id, move[1])
		"block": return block(id, move[1], move[2])
		"challenge": return challenge(id, move[1])
		"deflect": return deflect(id, move[1], move[2])
		"loss": return choose_loss(id, move[1], move[2])
		"exchange": return move[1].all(func(i): return i is int) and choose_exchange(id, move[1], move[2])
	if move.back() != state.turn_no:
		return false
	match str(move[0]):
		"tax": return start_action(id, "taxAssignment", "", move[1])
		"show": return show_card(id, move[1])
		"inspect": return resolve_inspect(id, move[1])
		"jester": return resolve_jester(id, move[1], move[2])
		"give": return share_choice(id, move[1], move[2])
		"share": return resolve_share(id, move[1], move[2])
		"estate": return claim_estate(id) if move[1] else skip_estate(id)
		"reactive": return respond_reactive_tax(id, move[1])
	return false


## A safe move for someone who dropped out, so the table never stalls on them.
func autoplay(id: String) -> bool:
	if state.is_empty() or state.winner_id != "" or not is_alive(id):
		return false
	if state.pending_loss.get("player_id", "") == id:
		return choose_loss(id, live_indices(player(id)).pick_random())
	if state.pending_exchange.get("player_id", "") == id:
		return choose_exchange(id, range(state.pending_exchange.keep))  # keeps the same cards
	if not state.pending_estate.is_empty():
		return skip_estate(id)
	if not state.pending_reactive_tax.is_empty():
		return respond_reactive_tax(id, false)
	var insp: Dictionary = state.pending_inspect
	if not insp.is_empty():
		if insp.hand_index < 0:
			return show_card(id, live_indices(player(id)).pick_random())
		return resolve_inspect(id, false)
	if not state.pending_jester.is_empty():
		var n := live_indices(player(id)).size()
		return resolve_jester(id, n + 1, n)  # keeps their own hand
	var share: Dictionary = state.pending_share
	if not share.is_empty():
		if share.actor_id == id:
			return resolve_share(id, live_indices(player(id)), [])
		if player(id).coins > 0:
			return share_choice(id, "coin")
		return share_choice(id, "card", live_indices(player(id)).pick_random())
	if not state.pending.is_empty():
		return id not in state.pending.passes and pass_response(id)
	if is_busy() or current_player().id != id:
		return false
	if start_action(id, "income"):
		return true
	var others: Array = alive_players().filter(func(o): return o.id != id)
	return start_action(id, "coup", others.pick_random().id)


# ── Turn actions ──────────────────────────────────────────────

## tax_role is only used by taxAssignment.
func start_action(actor_id: String, action: String, target_id := "", tax_role := "") -> bool:
	if state.winner_id != "" or is_busy():
		return false
	var actor := current_player()
	if actor.id != actor_id or not is_alive(actor_id) or not can_start(action):
		return false
	if action in CoupData.TARGETED:
		if target_id == actor_id or not is_alive(target_id):
			return false
	else:
		target_id = ""
	if action == "taxAssignment" and tax_role not in state.roles:
		return false
	var claim := claim_for(action)
	if claim != "" and not _pay_role_tax(actor, claim, thresholds().assassinate if action == "assassinate" else 0):
		changed.emit()
		return false
	if target_id != "" and action != "coup":  # a coup has its own sound
		targeted.emit()
	var p := _make_pending(action, actor_id, target_id, claim, block_roles(action))
	p.tax_role = tax_role
	if claim == "" and p.block_roles.is_empty():
		_apply(p)
	else:
		if action == "assassinate":
			actor.coins -= thresholds().assassinate
			_pay_bank(thresholds().assassinate)
		_open_window(p, "%s قال يعمل %s. قولولو \"تكذب!\" كان شاكين." % [actor.name, CoupData.ACTION_NAMES.get(action, action)])
	changed.emit()
	return true


func _pay_role_tax(actor: Dictionary, claim: String, cost := 0) -> bool:
	var officers: Array = []
	for tax in state.tax_assignments:
		if tax.role == claim and tax.officer_id != actor.id and is_alive(tax.officer_id):
			officers.append(player(tax.officer_id))
	if officers.is_empty():
		return true
	if actor.coins < officers.size() + cost:
		_say("%s ما يقدرش يكمّل — يلزمه %d فلوس ضريبة لسي فلان وما عندوش." % [actor.name, officers.size()], "bad")
		return false
	for officer in officers:
		actor.coins -= 1
		officer.coins += 1
	_say("%s دفع ضريبة %d فلوس لسي فلان." % [actor.name, officers.size()])
	return true


# ── Responses to a pending window ─────────────────────────────

func pass_response(id: String, window_id := "") -> bool:
	if not _can_respond(id, window_id):
		return false
	var p: Dictionary = state.pending
	if id not in p.passes:
		p.passes.append(id)
	if responders().all(func(r): return r.id in p.passes):
		_close_window()
	changed.emit()
	return true


func block(id: String, role := "", window_id := "") -> bool:
	if not can_block(id, window_id):
		return false
	var p: Dictionary = state.pending
	var choice := {"id": id, "role": role if role in p.block_roles else p.block_roles[0]}
	var paid := "%s/%s" % [id, choice.role]  # a reopened window must not charge twice
	if paid not in p.taxed:
		if not _pay_role_tax(player(id), choice.role):
			changed.emit()
			return false
		p.taxed.append(paid)
	# Everyone else gets to call the actor's claim before the block takes effect.
	if p.claim != "" and responders().any(func(r): return r.id != id and r.id not in p.passes):
		p.queued_block = choice
		if id not in p.passes:
			p.passes.append(id)
	else:
		_open_block(choice)
	changed.emit()
	return true


func _open_block(choice: Dictionary) -> void:
	var p: Dictionary = state.pending.duplicate(true)
	p.erase("queued_block")
	p.stage = "block"
	p.blocker_id = choice.id
	p.block_role = choice.role
	blocked.emit()
	_open_window(p, "%s قال يسكّرها ب%s. %s ينجم يقوللو \"تكذب!\"." % [
		player(p.blocker_id).name, CoupData.CARDS[p.block_role].name, player(p.actor_id).name])


func deflect(id: String, new_target_id: String, window_id := "") -> bool:
	if not can_deflect(id) or (window_id != "" and window_id != state.pending.id) or not is_alive(new_target_id) or new_target_id in [id, state.pending.actor_id]:
		return false
	if not _pay_role_tax(player(id), "contessa", CoupData.DEFLECT_COST):
		changed.emit()
		return false
	var p: Dictionary = state.pending.duplicate(true)
	targeted.emit()
	player(id).coins -= CoupData.DEFLECT_COST
	_pay_bank(CoupData.DEFLECT_COST)
	p.merge({"stage": "deflect", "deflector_id": id, "deflect_target_id": new_target_id,
		"claim": "contessa", "block_roles": ["contessa"], "can_deflect": false}, true)
	_open_window(p, "%s دفع %d فرنك وقال عندي \"البية\" وحوّل الاغتيال لـ%s. تقدر تكذّبه!" % [
		player(id).name, CoupData.DEFLECT_COST, player(new_target_id).name])
	changed.emit()
	return true


func challenge(id: String, window_id := "") -> bool:
	if not can_challenge(id, window_id):
		return false
	var p: Dictionary = state.pending.duplicate(true)
	var stage: String = p.stage
	var claimant := player(claimant_id())
	var challenger := player(id)
	var role: String = p.block_role if stage == "block" else p.claim
	state.pending = {}
	challenged.emit()
	# for the reveal on screen; lives in state so online players get it too
	state.last_challenge = {"id": p.id, "claimant": claimant.id, "challenger": challenger.id, "role": role,
		"honest": live_indices(claimant).any(func(i): return claimant.hand[i].type == role)}

	if live_indices(claimant).any(func(i): return claimant.hand[i].type == role):
		# Truthful: the challenger loses a card, then play continues.
		_prove_and_replace(claimant, role)
		_say("%s طلع غالط! %s عندو الكارتة." % [challenger.name, claimant.name], "bad")
		var next: Dictionary
		if stage == "block":
			action_played.emit(role, "block")
			next = p.next
			if p.action == "assassinate" and role == "contessa" and "customsOfficer" in state.roles:
				next = {"type": "reactive", "actor_id": p.actor_id, "amount": 1, "next": p.next}
		elif stage == "deflect":
			next = {"type": "deflect", "pending": p, "proven": true}
		elif not p.block_roles.is_empty():
			var again := p.duplicate(true)
			again.claim = ""
			again.erase("queued_block")  # the blocker decides again
			next = {"type": "reopen", "pending": again}
		else:
			next = {"type": "apply", "pending": p}
		_request_loss(challenger.id, "طلعت غالط في التكذيب. اختار كارتة تخسرها.", next)
	else:
		var next: Dictionary = p.next
		_say("%s تڨبض يبوّع!" % claimant.name, "bad")
		if stage == "block":
			next = {"type": "apply", "pending": p}
		elif stage == "deflect":
			claimant.coins += CoupData.DEFLECT_COST
			_take_bank(CoupData.DEFLECT_COST)
			var hit := _make_pending("assassinate", p.actor_id, claimant.id, "", [])
			next = {"type": "apply", "pending": hit}
		elif p.action == "estateClaim":
			var estate: Dictionary = p.estate.duplicate(true)
			estate.passed.append(claimant.id)  # a caught bluffer cannot claim again
			next = {"type": "estate", "estate": estate}
		elif p.action == "assassinate":
			claimant.coins += thresholds().assassinate
			_take_bank(thresholds().assassinate)
		elif p.action == "speculatorGamble":
			challenger.coins += claimant.coins
			claimant.coins = 0
		elif p.action == "taxAssignment" and claimant.coins > 0:
			claimant.coins -= 1
			challenger.coins += 1
		_request_loss(claimant.id, "تكذّبت وما عندكش الكارتة. اختار كارتة تكشفها.", next)
	changed.emit()
	return true


## Everyone passed, or the response timer ran out.
func _close_window() -> void:
	var p: Dictionary = state.pending
	if p.has("queued_block"):
		_open_block(p.queued_block)
		return
	state.pending = {}
	match p.stage:
		"block": _accept_block(p)
		"deflect": _accept_deflect(p, false)
		_: _apply(p)


func _accept_block(p: Dictionary) -> void:
	action_played.emit(p.block_role, "block")
	_say("%s سكّرها. الأكشن مات غادي." % player(p.blocker_id).name, "good")
	if p.action == "assassinate" and p.block_role == "contessa" and "customsOfficer" in state.roles:
		_open_reactive_tax(p.actor_id, 1, {"type": "turn"})
	else:
		_after_loss(p.next)


func _accept_deflect(p: Dictionary, already_proven: bool) -> void:
	action_played.emit("contessa", "deflect")
	var deflector := player(p.deflector_id)
	if not already_proven and live_indices(deflector).any(func(i): return deflector.hand[i].type == "contessa"):
		_prove_and_replace(deflector, "contessa")
	if not is_alive(p.deflect_target_id):
		_next_turn()
		return
	var q := _make_pending("assassinate", p.actor_id, p.deflect_target_id, "", ["contessa"])
	q.can_deflect = false
	_open_window(q, "البية حوّلت الاغتيال بنجاح. %s توة هو المستهدف!" % player(p.deflect_target_id).name)


# ── Resolution ────────────────────────────────────────────────

func _apply(p: Dictionary) -> void:
	state.pending = {}
	resolved.emit(p.action)
	var actor := player(p.actor_id)
	var target := player(p.target_id)
	var th := thresholds()
	var shown: Array = {"tax": ["duke", "tax"], "steal": ["captain", "steal"], "exchange": ["ambassador", "exchange"],
		"assassinate": ["assassin", "assassinate"], "coup": ["common", "coup"],
		"taxAssignment": ["customsOfficer", "action"], "reactiveTax": ["customsOfficer", "action"],
		"inquireInspect": ["inquisitor", "action"]}.get(p.action, [])
	if shown:
		action_played.emit(shown[0], shown[1])
	match p.action:
		"income":
			_gain(actor, 1)
			_say("%s خذا دينار. رزق بارد." % actor.name, "good")
		"foreignAid":
			_gain(actor, 2)
			_say("%s خذا اعانة. ما تسكّرتش." % actor.name, "good")
		"tax":
			_gain(actor, 3)
			_say("%s كول بالشلغمي وخذا 3 فلوس." % actor.name, "good")
		"bureaucratTax":
			_gain(actor, 2)
			if is_alive(p.target_id):  # may have died on a wrong challenge
				_gain(target, 1)
			_say("%s كول بالشيخ، خذا +2 وعطا +1 لـ%s." % [actor.name, target.name], "good")
		"speculatorGamble":
			var gain: int = mini(actor.coins, 5)
			_gain(actor, gain)
			_say("%s قامبل بالكلاب وخذا %d فلوس!" % [actor.name, gain], "good")
		"steal", "invoice":
			var amount: int = mini(2, target.coins)
			target.coins -= amount
			actor.coins += amount
			var verb := "سرق" if p.action == "steal" else "بعث فاتورة وخذا"
			_say("%s %s %d فلوس من %s." % [actor.name, verb, amount, target.name], "good")
		"exchange":
			_open_exchange(actor, 2)
			return
		"inquireExchange":
			_open_exchange(actor, 1)
			return
		"inquireInspect":
			var live := live_indices(target)
			if not live.is_empty():
				# The examined player picks which card to show (show_card).
				state.pending_inspect = {"actor_id": actor.id, "target_id": target.id,
					"hand_index": -1, "card_type": ""}
				_say("%s يفحص %s. %s يختار الكارطة الي يورّيها." % [actor.name, target.name, target.name])
				if live.size() == 1:
					show_card(target.id, live[0])
				return
		"jesterDisorder":
			var live := live_indices(target)
			if not live.is_empty() and not state.deck.is_empty():
				var index: int = live.pick_random()
				# The taken card stays in the target's hand (not marked lost) until the swap.
				state.pending_jester = {"actor_id": actor.id, "target_id": target.id, "target_index": index,
					"temps": [state.deck.pop_back(), target.hand[index].type]}
				_say("%s جاب من الدكة وخذ عشوائي من %s. يختار شنوة يبقى معاه." % [actor.name, target.name])
				return
		"socialistShare":
			state.pending_share = {"actor_id": actor.id, "choices": {},
				"opponents": alive_players().filter(func(o): return o.id != actor.id).map(func(o): return o.id)}
			_say("%s يوزّع بالمدير. كل لاعب يختار: يعطي فلوس أو كارطة." % actor.name)
			return
		"taxAssignment":
			state.tax_assignments = state.tax_assignments.filter(func(t): return t.officer_id != actor.id)
			state.tax_assignments.append({"role": p.tax_role, "officer_id": actor.id, "turn_index": state.turn_index})
			_say("%s فرض ضريبة على %s. سي فلان يراقب." % [actor.name, CoupData.CARDS[p.tax_role].name], "good")
		"reactiveTax":
			var paid: int = mini(p.amount, target.coins)
			target.coins -= paid
			actor.coins += paid
			_say("%s تقبّض %d فلوس من %s بسي فلان." % [actor.name, paid, target.name], "good")
			_after_loss(p.next)
			return
		"estateClaim":
			if live_indices(actor).any(func(i): return actor.hand[i].type == "lawyer"):
				_prove_and_replace(actor, "lawyer")
			actor.coins += p.coins
			_say("%s أخد %d فلوس بالميراث. يخسر كارطة." % [actor.name, p.coins], "good")
			_request_loss(actor.id, "الكبران يأخذ الميراث لكن يخسر كارطة. اختار كارطة تخسرها.", p.next)
			return
		"assassinate", "coup":
			var is_coup: bool = p.action == "coup"
			if is_coup:
				actor.coins -= th.coup
				_pay_bank(th.coup)
			_say("%s ضرب %s. %s يختار كارتة يخسرها." % [actor.name, target.name, target.name], "bad")
			var loss := {"type": "loss", "target_id": target.id,
				"reason": "تضرّبت بCoup. اختار شنية الكارتة الي تخسرها." if is_coup
					else "تضرّبت من حفار القبور. اختار شنية الكارتة الي تخسرها."}
			if "customsOfficer" in state.roles:
				_open_reactive_tax(actor.id, 3 if is_coup else 2, loss)
			else:
				_after_loss(loss)
			return
	_next_turn()


## What happens once an interruption is over.
func _after_loss(next: Dictionary) -> void:
	state.pending_loss = {}
	if alive_players().size() <= 1:
		_end_game()
		return
	# A lawyer estate claim pauses the flow; it resumes `next` afterwards.
	if not state.pending_estate.is_empty() and state.pending_estate.next.is_empty():
		state.pending_estate.next = next
		return
	# The target may have just been eliminated by their own wrong challenge.
	if next.get("type", "") in ["apply", "reopen"]:
		var q: Dictionary = next.pending
		if q.action in CoupData.TARGETED and q.action != "bureaucratTax" and not is_alive(q.target_id):
			_next_turn()
			return
	match next.get("type", "turn"):
		"apply":
			_apply(next.pending)
		"reopen":
			var p: Dictionary = next.pending
			_open_window(p, "%s ورّى الكارتة الصحيحة. مازال تنجم تتسكر كان عندكم الكارتة المناسبة." % player(p.actor_id).name)
		"deflect":
			_accept_deflect(next.pending, next.proven)
		"reactive":
			if is_alive(next.actor_id):
				_open_reactive_tax(next.actor_id, next.amount, next.next)
			else:
				_after_loss(next.next)
		"estate":
			var estate: Dictionary = next.estate
			if alive_players().all(func(a): return a.id in estate.passed):
				_after_loss(estate.next)
			else:
				estate.time_left = CoupData.RESPONSE_SECONDS
				state.pending_estate = estate
		"loss":
			if not _request_loss(next.target_id, next.reason, {"type": "turn"}):
				_next_turn()
		_:
			_next_turn()


# ── Losing cards ──────────────────────────────────────────────

func _request_loss(id: String, reason: String, next: Dictionary) -> bool:
	var live := live_indices(player(id))
	if live.is_empty():
		return false
	state.pending = {}
	if live.size() == 1:
		_reveal(player(id), live[0])
		_after_loss(next)
	else:
		state.pending_loss = {"id": _new_id(), "player_id": id, "reason": reason, "next": next}
	return true


func choose_loss(id: String, hand_index: int, prompt_id := "") -> bool:
	var loss: Dictionary = state.pending_loss
	if loss.is_empty() or (prompt_id != "" and prompt_id != loss.id) or loss.player_id != id or hand_index not in live_indices(player(id)):
		return false
	_reveal(player(id), hand_index)
	_after_loss(loss.next)
	changed.emit()
	return true


func _reveal(p: Dictionary, index: int) -> void:
	p.hand[index].lost = true
	var type: String = p.hand[index].type
	var out := live_indices(p).is_empty()
	card_lost.emit(p.id, type, out)
	_say("%s خسر %s%s" % [p.name, CoupData.CARDS[type].name, " وخرج من الطرح" if out else ""], "bad")
	if not out:
		return
	state.out_order.append(p.id)
	state.tax_assignments = state.tax_assignments.filter(func(t): return t.officer_id != p.id)
	if p.coins > 0 and "lawyer" in state.roles:
		state.pending_estate = {"eliminated_id": p.id, "coins": p.coins, "next": {}, "passed": [],
			"time_left": CoupData.RESPONSE_SECONDS}
		p.coins = 0
		_say("%s خرج وعندو فلوس. أي لاعب ينجم يدعي الكبران ويطالب بالميراث!" % p.name)


# ── Lawyer and Customs Officer reactions ──────────────────────

func claim_estate(id: String) -> bool:
	var estate: Dictionary = state.pending_estate
	if estate.is_empty() or not is_alive(id) or id in estate.passed:
		return false
	if not _pay_role_tax(player(id), "lawyer"):
		changed.emit()
		return false
	state.pending_estate = {}
	var p := _make_pending("estateClaim", id, "", "lawyer", [])
	p.estate = estate
	p.coins = estate.coins
	p.next = estate.next
	_open_window(p, "%s يدعي الكبران ويطالب بميراث %s (%d فلوس). تقدر تكذّبو!" % [
		player(id).name, player(estate.eliminated_id).name, estate.coins])
	changed.emit()
	return true


func skip_estate(id: String) -> bool:
	var estate: Dictionary = state.pending_estate
	if estate.is_empty() or not is_alive(id) or id in estate.passed:
		return false
	estate.passed.append(id)
	# The offer stays open until everyone still playing has skipped.
	if alive_players().all(func(a): return a.id in estate.passed):
		state.pending_estate = {}
		_say("حتى واحد ما طالب بالتركة")
		_after_loss(estate.next)
	changed.emit()
	return true


func _open_reactive_tax(actor_id: String, amount: int, next: Dictionary) -> void:
	state.pending_reactive_tax = {"actor_id": actor_id, "amount": amount, "next": next, "passed": [],
		"time_left": CoupData.RESPONSE_SECONDS}
	_say("سي فلان: هل تدعي الضريبة؟ (+%d فلوس من %s)" % [amount, player(actor_id).name])


## The first player to claim wins; otherwise everyone eligible has to pass.
func respond_reactive_tax(id: String, claim: bool) -> bool:
	var rt: Dictionary = state.pending_reactive_tax
	if rt.is_empty() or id == rt.actor_id or not is_alive(id) or id in rt.passed:
		return false
	if claim:
		if not _pay_role_tax(player(id), "customsOfficer"):
			changed.emit()
			return false
		state.pending_reactive_tax = {}
		var p := _make_pending("reactiveTax", id, rt.actor_id, "customsOfficer", ["customsOfficer"])
		p.amount = rt.amount
		p.next = rt.next
		_open_window(p, "%s ادعى سي فلان ويطالب بضريبة من %s. تقدر تكذّبو ولا تسكّر بسي فلان!" % [
			player(id).name, player(rt.actor_id).name])
	else:
		rt.passed.append(id)
		if alive_players().all(func(a): return a.id == rt.actor_id or a.id in rt.passed):
			state.pending_reactive_tax = {}
			_after_loss(rt.next)
	changed.emit()
	return true


# ── Card choices ──────────────────────────────────────────────

func _open_exchange(p: Dictionary, draw_count: int) -> void:
	var live := live_indices(p)
	var pool: Array = live.map(func(i): return p.hand[i].type)
	for n in mini(draw_count, state.deck.size()):
		pool.append(state.deck.pop_back())
	state.pending_exchange = {"id": _new_id(), "player_id": p.id, "keep": live.size(), "pool": pool}
	_say("%s يشوف كوارط من الدكّة ويختار شنوّة يخلي." % p.name)


## indices point into state.pending_exchange.pool.
func choose_exchange(id: String, indices: Array, prompt_id := "") -> bool:
	var ex: Dictionary = state.pending_exchange
	if ex.is_empty() or (prompt_id != "" and prompt_id != ex.id) or ex.player_id != id or indices.size() != ex.keep:
		return false
	var seen: Array = []
	for i in indices:
		if i < 0 or i >= ex.pool.size() or i in seen:
			return false
		seen.append(i)
	var p := player(id)
	var live := live_indices(p)
	for n in live.size():
		p.hand[live[n]].type = ex.pool[indices[n]]
	for i in ex.pool.size():
		if i not in indices:
			state.deck.append(ex.pool[i])
	state.deck.shuffle()
	state.pending_exchange = {}
	_say("%s بدّل كوارطو مع الدكّة." % p.name, "good")
	_next_turn()
	changed.emit()
	return true


func show_card(id: String, hand_index: int) -> bool:
	var insp: Dictionary = state.pending_inspect
	if insp.is_empty() or insp.target_id != id or insp.hand_index >= 0 or hand_index not in live_indices(player(id)):
		return false
	insp.hand_index = hand_index
	insp.card_type = player(id).hand[hand_index].type
	changed.emit()
	return true


func resolve_inspect(id: String, force_swap: bool) -> bool:
	var insp: Dictionary = state.pending_inspect
	if insp.is_empty() or insp.actor_id != id or insp.hand_index < 0:
		return false
	var target := player(insp.target_id)
	if force_swap and not target.hand[insp.hand_index].lost:
		# Draw before returning the old card, so it cannot come straight back.
		if not state.deck.is_empty():
			var old: String = target.hand[insp.hand_index].type
			target.hand[insp.hand_index].type = state.deck.pop_back()
			state.deck.append(old)
			state.deck.shuffle()
		_say("%s خلّى %s يبدّل كارطتو." % [player(id).name, target.name])
	else:
		_say("%s شاف كارطة %s وما عملش شي." % [player(id).name, target.name])
	state.pending_inspect = {}
	_next_turn()
	changed.emit()
	return true


## Pool: the actor's live cards, then the deck card, then the taken card.
## "give" goes back to the target, "back" goes to the deck, the actor keeps the rest.
func resolve_jester(id: String, give: int, back: int) -> bool:
	var j: Dictionary = state.pending_jester
	if j.is_empty() or j.actor_id != id:
		return false
	var actor := player(id)
	var live := live_indices(actor)
	var pool: Array = live.map(func(i): return actor.hand[i].type) + j.temps
	if give == back or give not in range(pool.size()) or back not in range(pool.size()):
		return false
	var kept: Array = []
	for i in pool.size():
		if i != give and i != back:
			kept.append(pool[i])
	for n in live.size():
		actor.hand[live[n]].type = kept[n]
	var target := player(j.target_id)
	target.hand[j.target_index].type = pool[give]
	state.deck.append(pool[back])
	state.deck.shuffle()
	state.pending_jester = {}
	_say("%s عمل فوضى مع %s. الكوارط اختلطت!" % [actor.name, target.name])
	_next_turn()
	changed.emit()
	return true


## take: "coin" or "card" (with hand_index). Every opponent must give one.
func share_choice(id: String, take: String, hand_index := -1) -> bool:
	var s: Dictionary = state.pending_share
	if s.is_empty() or id not in s.opponents or s.choices.has(id) or take not in ["coin", "card"]:
		return false
	if take == "coin" and player(id).coins < 1:
		return false
	if take == "card" and hand_index not in live_indices(player(id)):
		return false
	s.choices[id] = {"take": take, "index": hand_index}
	changed.emit()
	return true


func share_ready() -> bool:
	var s: Dictionary = state.pending_share
	return not s.is_empty() and s.choices.size() == s.opponents.size()


## The actor picks from their own live cards and the ones handed over.
## They must keep as many cards as they had live, at most one of them collected.
func resolve_share(id: String, keep_hand_indices: Array, keep_from_ids: Array) -> bool:
	var s: Dictionary = state.pending_share
	if not share_ready() or s.actor_id != id:
		return false
	if keep_from_ids.filter(func(o): return o in s.choices and s.choices[o].take == "card").size() > 1:
		return false
	var actor := player(id)
	var live := live_indices(actor)
	var kept: Array = live.filter(func(i): return i in keep_hand_indices).map(func(i): return actor.hand[i].type)
	var unkept: Array = live.filter(func(i): return i not in keep_hand_indices).map(func(i): return actor.hand[i].type)
	var slots: Array = []
	for opp_id in s.opponents:
		var choice: Dictionary = s.choices[opp_id]
		if choice.take == "card":
			var card: Dictionary = player(opp_id).hand[choice.index]
			slots.append(card)
			(kept if opp_id in keep_from_ids else unkept).append(card.type)
	if not slots.is_empty() and kept.size() != live.size():
		return false
	for opp_id in s.opponents:
		var opp := player(opp_id)
		if s.choices[opp_id].take == "coin" and opp.coins > 0:
			opp.coins -= 1
			actor.coins += 1
	if not slots.is_empty():
		for n in live.size():
			actor.hand[live[n]].type = kept[n]
		if not state.deck.is_empty():
			unkept.append(state.deck.pop_back())
		unkept.shuffle()
		slots.shuffle()
		for slot in slots:
			slot.type = unkept.pop_back()
		state.deck.append_array(unkept)
		state.deck.shuffle()
	state.pending_share = {}
	_say("%s وزّع بالمدير." % actor.name, "good")
	_next_turn()
	changed.emit()
	return true


# ── Time ──────────────────────────────────────────────────────

## Call every frame on the host. Card choices have no timer, as on the web.
func tick(delta: float) -> void:
	if state.is_empty() or state.winner_id != "":
		return
	if not state.pending.is_empty():
		state.pending.time_left -= delta
		if state.pending.time_left <= 0.0:
			_close_window()
			changed.emit()
	elif not state.pending_estate.is_empty():
		state.pending_estate.time_left -= delta
		if state.pending_estate.time_left <= 0.0:
			var next: Dictionary = state.pending_estate.next
			state.pending_estate = {}
			_say("حتى واحد ما طالب بالتركة")
			_after_loss(next)
			changed.emit()
	elif not state.pending_reactive_tax.is_empty():
		state.pending_reactive_tax.time_left -= delta
		if state.pending_reactive_tax.time_left <= 0.0:
			var next: Dictionary = state.pending_reactive_tax.next
			state.pending_reactive_tax = {}
			_after_loss(next)
			changed.emit()
	elif not is_busy():
		state.turn_time_left -= delta
		if state.turn_time_left <= 0.0:
			var actor := current_player()
			if actor.coins >= thresholds().must_coup:
				autoplay(actor.id)  # a forced coup cannot be timed out
			else:
				_gain(actor, 1)
				_say("%s فات الوقت، خذا شهرية +1 وعدّى الدور." % actor.name)
				_next_turn()
			changed.emit()


# ── Helpers ───────────────────────────────────────────────────

func _make_pending(action: String, actor_id: String, target_id: String, claim: String, blockers: Array) -> Dictionary:
	return {"action": action, "actor_id": actor_id, "target_id": target_id, "claim": claim,
		"block_roles": blockers, "stage": "", "passes": [], "can_deflect": true, "tax_role": "",
		"amount": 0, "coins": 0, "taxed": [], "next": {"type": "turn"}, "id": "", "time_left": 0.0}


func _new_id() -> String:
	state.next_window += 1
	return str(state.next_window)


func _open_window(p: Dictionary, text: String) -> void:
	p.id = _new_id()
	p.passes = []
	p.time_left = CoupData.RESPONSE_SECONDS
	state.pending = p
	_say(text)


func _next_turn() -> void:
	if alive_players().size() <= 1:
		_end_game()
		return
	var index: int = state.turn_index
	for n in state.players.size():
		index = (index + 1) % state.players.size()
		if not live_indices(state.players[index]).is_empty():
			break
	state.turn_index = index
	state.turn_no += 1
	state.turn_time_left = state.turn_seconds
	# A tax lasts until its officer's next turn.
	state.tax_assignments = state.tax_assignments.filter(func(t): return t.turn_index != index)


func _end_game() -> void:
	for key in ["pending", "pending_loss", "pending_exchange", "pending_estate",
			"pending_reactive_tax", "pending_inspect", "pending_jester", "pending_share"]:
		state[key] = {}
	var alive := alive_players()
	if not alive.is_empty():
		state.winner_id = alive[0].id
		_say("🏆 %s ربح الطرح!" % alive[0].name, "good")


func _prove_and_replace(p: Dictionary, role: String) -> void:
	for i in live_indices(p):
		if p.hand[i].type == role:
			claim_proven.emit(p.id, role)
			_prove_and_replace_at(p, i)
			return


func _prove_and_replace_at(p: Dictionary, index: int) -> void:
	state.deck.append(p.hand[index].type)
	state.deck.shuffle()
	p.hand[index].type = state.deck.pop_back()


func _gain(p: Dictionary, amount: int) -> void:
	p.coins += amount
	_take_bank(amount)


func _take_bank(amount: int) -> void:
	state.bank = maxi(0, state.bank - amount)


func _pay_bank(amount: int) -> void:
	state.bank += amount


func _say(text: String, kind := "notice") -> void:
	state.log = text
	event_logged.emit(text, kind)
