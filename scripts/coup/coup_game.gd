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
signal recorded(match_data: Dictionary)  # for training the bots, see MatchLog

## 1v1: best of three, and everything about the match lives in state.duel.
const DUEL_WINS := 2
const DUEL_SECONDS := 45.0  # to pick a pair, or to choose who starts
## 1 vs All: one round, and everything about the sides lives in state.team.
const TEAM_MIN := 3
const TEAM_MAX := 6

var state: Dictionary = {}
## What each bot has privately seen. Kept out of state, which is sent to clients.
var bot_memory: Dictionary = {}
## Set before starting a game to have it recorded.
var record := false
var _log: MatchLog
var _auto := false  # the move being made was not chosen by its player


## players: [{"id": "p1", "name": "...", "is_ai": false}, ...]
func start(players: Array, extended_points := false, forced_roles: Array = []) -> bool:
	if players.size() < 2 or players.size() > 6:
		return false
	var roles := _pick_roles(forced_roles)
	var deck: Array = []
	for role in roles:
		deck.append_array([role, role, role])
	deck.shuffle()
	var list: Array = []
	for p in players:
		list.append({"id": p.id, "name": p.name, "is_ai": p.get("is_ai", false), "coins": 2,
			"hand": [{"type": deck.pop_back(), "lost": false}, {"type": deck.pop_back(), "lost": false}]})
	close_record()
	CoupAI.remember(state)
	bot_memory.clear()
	state = {
		"extended": extended_points, "mixed": forced_roles.is_empty(), "roles": roles, "deck": deck, "players": list,
		"turn_index": randi() % list.size(), "turn_seconds": CoupData.TURN_SECONDS, "turn_time_left": CoupData.TURN_SECONDS,
		"bank": 50 - list.size() * 2, "log": "", "winner_id": "", "out_order": [], "tax_assignments": [],
		"pending": {}, "pending_loss": {}, "pending_exchange": {}, "pending_estate": {},
		"pending_reactive_tax": {}, "pending_inspect": {}, "pending_jester": {}, "pending_share": {},
		"next_window": 0, "turn_no": 0,
	}
	_open_record()
	_say("كل واحد بدا بزوز فلوس وزوز كوارط. التبلعيط محلول، أما \"تكذب!\" تستنى.")
	changed.emit()
	return true


## The five roles of a game: the ones given, or else one random card per family.
func _pick_roles(forced_roles: Array) -> Array:
	if not forced_roles.is_empty():
		return forced_roles.duplicate()
	return ["assassin", CoupData.CAPTAIN_FAMILY.pick_random(), "contessa",
		CoupData.DUKE_FAMILY.pick_random(), CoupData.AMB_FAMILY.pick_random()]


# ── 1v1 ───────────────────────────────────────────────────────
# Phases: "pick" (both choose a pair), "play" (an ordinary round), "order"
# (the loser chooses who starts) and "done" (winner_id is the match winner).

func start_duel(players: Array, extended_points := false, forced_roles: Array = []) -> bool:
	if players.size() != 2:
		return false
	var list: Array = []
	var wins := {}
	for p in players:
		list.append({"id": p.id, "name": p.name, "is_ai": p.get("is_ai", false), "coins": 0, "hand": []})
		wins[p.id] = 0
	var first := randi() % 2
	close_record()
	CoupAI.remember(state)
	bot_memory.clear()
	state = {
		"extended": extended_points, "mixed": forced_roles.is_empty(), "roles": _pick_roles(forced_roles), "deck": [], "players": list,
		"turn_index": first, "turn_seconds": CoupData.TURN_SECONDS, "turn_time_left": CoupData.TURN_SECONDS,
		"bank": 50, "log": "", "winner_id": "", "out_order": [], "tax_assignments": [],
		"pending": {}, "pending_loss": {}, "pending_exchange": {}, "pending_estate": {},
		"pending_reactive_tax": {}, "pending_inspect": {}, "pending_jester": {}, "pending_share": {},
		"next_window": 0, "turn_no": 0,
		# picks: this round's pairs. last: the pairs of the round before, which are public.
		"duel": {"phase": "pick", "round": 1, "wins": wins, "first": list[first].id, "loser": "",
			"picks": {}, "last": {}, "time_left": DUEL_SECONDS},
	}
	_open_record()
	changed.emit()
	return true


func duel_phase() -> String:
	return state.get("duel", {}).get("phase", "")


func between_rounds() -> bool:
	return duel_phase() in ["pick", "order"]


## Every pair this player may take now: not the one they took last round.
func legal_pairs(id: String) -> Array:
	var roles: Array = state.roles
	var out: Array = []
	for i in roles.size():
		for j in range(i + 1, roles.size()):
			if not is_repeat(id, [roles[i], roles[j]]):
				out.append([roles[i], roles[j]])
	return out


func is_repeat(id: String, pair: Array) -> bool:
	var last: Array = state.duel.last.get(id, [])
	return last.size() == 2 and pair.size() == 2 and pair[0] in last and pair[1] in last


func pick_pair(id: String, pair: Array, round_no: int) -> bool:
	if duel_phase() != "pick" or round_no != state.duel.round or player(id).is_empty() \
			or state.duel.picks.has(id) or pair.size() != 2 or not pair.all(func(r): return r is String and r in state.roles) \
			or pair[0] == pair[1] or is_repeat(id, pair):
		return false
	_note(id, ["pick", pair])
	state.duel.picks[id] = pair.duplicate()
	if state.duel.picks.size() == state.players.size():
		_deal_round()
	changed.emit()
	return true


## Each hand is the chosen pair plus one card of a third set; the rest of that set is the deck.
func _deal_round() -> void:
	var duel: Dictionary = state.duel
	var spare: Array = state.roles.duplicate()
	spare.shuffle()
	for i in state.players.size():
		var p: Dictionary = state.players[i]
		var cards: Array = duel.picks[p.id] + [spare.pop_back()]
		cards.shuffle()  # so a card's place says nothing about where it came from
		p.hand = cards.map(func(c): return {"type": c, "lost": false})
		p.coins = 1 if p.id == duel.first else 2
		if p.id == duel.first:
			state.turn_index = i
	state.deck = spare
	state.bank = 50 - 3
	state.out_order = []
	state.tax_assignments = []  # a tax does not outlive its round
	state.claims = {}  # new hands
	state.denied = {}
	state.avoided = {}
	state.stops = {}
	bot_memory.clear()
	state.turn_no += 1  # keeps counting across rounds, so old clicks stay old
	state.turn_time_left = state.turn_seconds
	duel.phase = "play"
	_say("الجولة %d بدات. %s يبدا بفلوس واحد، والثاني بزوز." % [duel.round, player(duel.first).name])


func _end_round(winner_id: String) -> void:
	var duel: Dictionary = state.duel
	if _log:
		_log.round_won(self, winner_id)
	duel.wins[winner_id] += 1
	duel.last = duel.picks.duplicate(true)
	for id in duel.picks:
		for role in duel.picks[id]:
			_count("picked", "%s|%s" % [id, role])
	for p in state.players:
		if p.id != winner_id:
			duel.loser = p.id
	if duel.wins[winner_id] >= DUEL_WINS:
		duel.phase = "done"
		state.winner_id = winner_id
		_say("🏆 %s ربح الماتش!" % player(winner_id).name, "good")
	else:
		duel.phase = "order"
		duel.time_left = DUEL_SECONDS
		_say("%s ربح الجولة %d." % [player(winner_id).name, duel.round], "good")


## The loser of a round says who starts the next one.
func choose_first(id: String, first_id: String, round_no: int) -> bool:
	if duel_phase() != "order" or round_no != state.duel.round or id != state.duel.loser or player(first_id).is_empty():
		return false
	_note(id, ["first", first_id])
	var duel: Dictionary = state.duel
	duel.first = first_id
	duel.round += 1
	duel.picks = {}
	duel.phase = "pick"
	duel.time_left = DUEL_SECONDS
	for i in state.players.size():
		state.players[i].hand = []
		state.players[i].coins = 0
		if state.players[i].id == first_id:
			state.turn_index = i
	changed.emit()
	return true


## Makes a random legal choice for a player who owes one between rounds.
func _auto_duel(id: String) -> bool:
	if duel_phase() == "pick":
		return not state.duel.picks.has(id) and pick_pair(id, legal_pairs(id).pick_random(), state.duel.round)
	return choose_first(id, state.players.pick_random().id, state.duel.round)


# ── 1 vs All ──────────────────────────────────────────────────
# A player picked at random (the "solo") has two cards and one coin. Everyone
# else is one team, with one card each. The solo starts, then everyone plays in
# seat order. After every turn the solo's live cards are reshuffled into the deck
# and drawn again. Teammates only ever act against the solo, so no card or coin
# can pass between them and none can look at another's card.

func start_team(players: Array, extended_points := false, forced_roles: Array = []) -> bool:
	if players.size() < TEAM_MIN or players.size() > TEAM_MAX:
		return false
	var roles := _pick_roles(forced_roles)
	var deck: Array = []
	for role in roles:
		deck.append_array([role, role, role])
	deck.shuffle()
	var solo := randi() % players.size()
	var list: Array = []
	var coins := 0
	for i in players.size():
		var p: Dictionary = players[i]
		var hand: Array = []
		for n in 2 if i == solo else 1:
			hand.append({"type": deck.pop_back(), "lost": false})
		var start_coins := 1 if i == solo else 2
		coins += start_coins
		list.append({"id": p.id, "name": p.name, "is_ai": p.get("is_ai", false), "coins": start_coins, "hand": hand})
	close_record()
	CoupAI.remember(state)
	bot_memory.clear()
	state = {
		"extended": extended_points, "mixed": forced_roles.is_empty(), "roles": roles, "deck": deck, "players": list,
		"turn_index": solo, "turn_seconds": CoupData.TURN_SECONDS, "turn_time_left": CoupData.TURN_SECONDS,
		"bank": 50 - coins, "log": "", "winner_id": "", "out_order": [], "tax_assignments": [],
		"pending": {}, "pending_loss": {}, "pending_exchange": {}, "pending_estate": {},
		"pending_reactive_tax": {}, "pending_inspect": {}, "pending_jester": {}, "pending_share": {},
		"next_window": 0, "turn_no": 0,
		"team": {"solo": list[solo].id},
	}
	_open_record()
	_say("القرعة خرجت: %s وحدو ضد الكل!" % list[solo].name)
	changed.emit()
	return true


func is_team() -> bool:
	return state.has("team")


func solo_id() -> String:
	return state.get("team", {}).get("solo", "")


## Two different players of the team. Always false outside 1 vs All.
func same_side(a: String, b: String) -> bool:
	return is_team() and a != "" and b != "" and a != b and a != solo_id() and b != solo_id()


## The living players this one may act against.
func foes(id: String) -> Array:
	return alive_players().filter(func(p): return p.id != id and not same_side(id, p.id))


## Whether this player is on the winning side of a finished game.
func won(id: String) -> bool:
	return state.winner_id != "" and (state.winner_id == id or same_side(id, state.winner_id))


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
	return CoupData.prices(state.extended)


## True while something is waiting for a player's answer.
func is_busy() -> bool:
	if between_rounds():
		return true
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
	var list := alive_players().filter(func(p): return p.id != claimant)
	if not is_team():
		return list
	# A deflection can turn an assassination on the assassin's own teammate,
	# who is then the only one with something to say.
	var target: String = state.pending.get("target_id", "")
	if state.pending.get("stage", "") == "" and same_side(target, claimant):
		return list.filter(func(p): return p.id == target)
	return list.filter(func(p): return not same_side(p.id, claimant))


func may_respond(id: String) -> bool:
	return _can_respond(id, "")


## window_id (state.pending.id) rejects clicks meant for an earlier window.
func _can_respond(id: String, window_id: String) -> bool:
	var p: Dictionary = state.pending
	if p.is_empty() or (window_id != "" and window_id != p.id):
		return false
	return responders().any(func(r): return r.id == id)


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
		and alive_players().size() > 2 \
		and foes(id).any(func(o): return o.id != p.actor_id)  # someone to send it to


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
	"reactive": [TYPE_BOOL, TYPE_INT],  # claim or pass
	# 1v1. The last value is the round.
	"pick": [TYPE_ARRAY, TYPE_INT],  # two roles
	"first": [TYPE_STRING, TYPE_INT]}  # who starts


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
		"pick": return pick_pair(id, move[1], move[2])
		"first": return choose_first(id, move[1], move[2])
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
	var before := _auto
	_auto = true
	var moved := _autoplay(id)
	_auto = before
	return moved


func _autoplay(id: String) -> bool:
	if state.is_empty() or state.winner_id != "":
		return false
	if between_rounds():
		return _auto_duel(id)
	if not is_alive(id):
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
	return start_action(id, "coup", foes(id).pick_random().id)


# ── Turn actions ──────────────────────────────────────────────

## tax_role is only used by taxAssignment.
func start_action(actor_id: String, action: String, target_id := "", tax_role := "") -> bool:
	if state.winner_id != "" or is_busy():
		return false
	var actor := current_player()
	if actor.id != actor_id or not is_alive(actor_id) or not can_start(action):
		return false
	if action in CoupData.TARGETED:
		if target_id == actor_id or not is_alive(target_id) or same_side(actor_id, target_id):
			return false
	else:
		target_id = ""
	if action == "taxAssignment" and tax_role not in state.roles:
		return false
	var claim := claim_for(action)
	var seen := _view(actor_id, ["action", action, target_id, tax_role])
	if claim != "" and not _pay_role_tax(actor, claim, thresholds().assassinate if action == "assassinate" else 0):
		changed.emit()
		return false
	_keep(seen)
	if target_id != "" and action != "coup":  # a coup has its own sound
		targeted.emit()
	var p := _make_pending(action, actor_id, target_id, claim, block_roles(action))
	if action in ["steal", "invoice", "assassinate"]:
		_count("faced", "%s|%s" % [target_id, action])
	elif action == "foreignAid":
		for o in foes(actor_id):
			_count("faced", "%s|%s" % [o.id, action])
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
		if tax.role == claim and tax.officer_id != actor.id and is_alive(tax.officer_id) \
				and not same_side(tax.officer_id, actor.id):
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
		_note(id, ["pass"])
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
	var seen := _view(id, ["block", choice.role])
	var paid := "%s/%s" % [id, choice.role]  # a reopened window must not charge twice
	if paid not in p.taxed:
		if not _pay_role_tax(player(id), choice.role):
			changed.emit()
			return false
		p.taxed.append(paid)
		_count("blocked", "%s|%s" % [id, p.action])
	_keep(seen)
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
	if not can_deflect(id) or (window_id != "" and window_id != state.pending.id) or not is_alive(new_target_id) \
			or new_target_id in [id, state.pending.actor_id] or same_side(id, new_target_id):
		return false
	var seen := _view(id, ["deflect", new_target_id])
	if not _pay_role_tax(player(id), "contessa", CoupData.DEFLECT_COST):
		changed.emit()
		return false
	_keep(seen)
	var p: Dictionary = state.pending.duplicate(true)
	targeted.emit()
	_count("blocked", "%s|assassinate" % id)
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
	_note(id, ["challenge"])
	var p: Dictionary = state.pending.duplicate(true)
	var stage: String = p.stage
	var claimant := player(claimant_id())
	var challenger := player(id)
	var role: String = p.block_role if stage == "block" else p.claim
	state.pending = {}
	challenged.emit()
	if not state.has("called"):
		state.called = {}
	state.called[id] = state.called.get(id, 0) + 1
	# for the reveal on screen; lives in state so online players get it too
	state.last_challenge = {"id": p.id, "claimant": claimant.id, "challenger": challenger.id, "role": role,
		"honest": live_indices(claimant).any(func(i): return claimant.hand[i].type == role)}

	if live_indices(claimant).any(func(i): return claimant.hand[i].type == role):
		# Truthful: the challenger loses a card, then play continues.
		_count("truths", claimant.id)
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
		_forget(claimant.id, role)
		if not state.has("lies"):
			state.lies = {}
		state.lies[claimant.id] = state.lies.get(claimant.id, 0) + 1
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
	_count("stops", "%s|%s|%s" % [p.actor_id, p.action, p.blocker_id])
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
	if p.action in ["steal", "invoice", "assassinate", "jesterDisorder"]:
		_note_denied(p.target_id, p.block_roles)
	if p.action in ["income", "foreignAid"] and duke_role() in ["duke", "bureaucrat"]:
		_note_avoided(p.actor_id, duke_role())
	var shown: Array = {"tax": ["duke", "tax"], "steal": ["captain", "steal"], "exchange": ["ambassador", "exchange"],
		"assassinate": ["assassin", "assassinate"], "coup": ["common", "coup"],
		"taxAssignment": ["customsOfficer", "action"], "reactiveTax": ["customsOfficer", "action"],
		"inquireInspect": ["inquisitor", "action"],
		"bureaucratTax": ["bureaucrat", "cooperation"], "speculatorGamble": ["speculator", "gamble"],
		"invoice": ["lawyer", "invoice"], "socialistShare": ["socialist", "redistribute"],
		"jesterDisorder": ["jester", "disorder"]}.get(p.action, [])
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
				"opponents": foes(actor.id).map(func(o): return o.id)}
			_say("%s يوزّع بالمدير. كل لاعب يختار: يعطي فلوس أو كارطة." % actor.name)
			return
		"taxAssignment":
			# One tax per officer and one per card: a new one moves or replaces it.
			state.tax_assignments = state.tax_assignments.filter(
				func(t): return t.officer_id != actor.id and t.role != p.tax_role)
			state.tax_assignments.append({"role": p.tax_role, "officer_id": actor.id})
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
			if "customsOfficer" not in state.roles:
				_after_loss(loss)
				return
			var live := live_indices(target)
			if live.size() == 1:
				# Their last card falls first: they are out before anyone can tax the hit.
				_reveal(target, live[0])
				loss = {"type": "turn"}
			# Nothing answers a coup, so its target cannot tax it. Others still can.
			_open_reactive_tax(actor.id, 3 if is_coup else 2, loss, [target.id] if is_coup else [])
			return
	_next_turn()


## What happens once an interruption is over.
func _after_loss(next: Dictionary) -> void:
	state.pending_loss = {}
	if _is_over():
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
	_note(id, ["loss", player(id).hand[hand_index].type])
	_reveal(player(id), hand_index)
	_after_loss(loss.next)
	changed.emit()
	return true


func _reveal(p: Dictionary, index: int) -> void:
	p.hand[index].lost = true
	var type: String = p.hand[index].type
	_forget(p.id, type)
	var out := live_indices(p).is_empty()
	card_lost.emit(p.id, type, out)
	_say("%s خسر %s%s" % [p.name, CoupData.CARDS[type].name, " وخرج من الطرح" if out else ""], "bad")
	if not out:
		return
	state.out_order.append(p.id)
	state.tax_assignments = state.tax_assignments.filter(func(t): return t.officer_id != p.id)
	if p.coins > 0 and "lawyer" in state.roles:
		# In 1 vs All a teammate's teammates count as having passed already.
		var barred: Array = state.players.filter(func(o): return same_side(o.id, p.id)).map(func(o): return o.id)
		state.pending_estate = {"eliminated_id": p.id, "coins": p.coins, "next": {}, "passed": barred,
			"time_left": CoupData.RESPONSE_SECONDS}
		p.coins = 0
		_say("%s خرج وعندو فلوس. %s ينجم يدعي الكبران ويطالب بالميراث!" % [p.name,
			"أي لاعب" if barred.is_empty() else "الوحيد"])


# ── Lawyer and Customs Officer reactions ──────────────────────

func claim_estate(id: String) -> bool:
	var estate: Dictionary = state.pending_estate
	if estate.is_empty() or not is_alive(id) or id in estate.passed:
		return false
	var seen := _view(id, ["estate", true])
	if not _pay_role_tax(player(id), "lawyer"):
		changed.emit()
		return false
	_keep(seen)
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
	_note(id, ["estate", false])
	estate.passed.append(id)
	# The offer stays open until everyone still playing has skipped.
	if alive_players().all(func(a): return a.id in estate.passed):
		state.pending_estate = {}
		_say("حتى واحد ما طالب بالتركة")
		_after_loss(estate.next)
	changed.emit()
	return true


## barred: players who may not claim, so they count as having passed already.
func _open_reactive_tax(actor_id: String, amount: int, next: Dictionary, barred: Array = []) -> void:
	if _is_over() or foes(actor_id).all(func(a): return a.id in barred):
		_after_loss(next)  # nobody to ask
		return
	state.pending_reactive_tax = {"actor_id": actor_id, "amount": amount, "next": next, "passed": barred.duplicate(),
		"time_left": CoupData.RESPONSE_SECONDS}
	_say("سي فلان: هل تدعي الضريبة؟ (+%d فلوس من %s)" % [amount, player(actor_id).name])


## The first player to claim wins; otherwise everyone eligible has to pass.
func respond_reactive_tax(id: String, claim: bool) -> bool:
	var rt: Dictionary = state.pending_reactive_tax
	if rt.is_empty() or id == rt.actor_id or not is_alive(id) or id in rt.passed or same_side(id, rt.actor_id):
		return false
	var seen := _view(id, ["reactive", claim])
	if claim:
		if not _pay_role_tax(player(id), "customsOfficer"):
			changed.emit()
			return false
		_keep(seen)
		state.pending_reactive_tax = {}
		var p := _make_pending("reactiveTax", id, rt.actor_id, "customsOfficer", ["customsOfficer"])
		p.amount = rt.amount
		p.next = rt.next
		_open_window(p, "%s ادعى سي فلان ويطالب بضريبة من %s. تقدر تكذّبو ولا تسكّر بسي فلان!" % [
			player(id).name, player(rt.actor_id).name])
	else:
		_keep(seen)
		rt.passed.append(id)
		if foes(rt.actor_id).all(func(a): return a.id in rt.passed):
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
	_note(id, ["exchange", indices.map(func(i): return ex.pool[i])])
	var p := player(id)
	var live := live_indices(p)
	for n in live.size():
		p.hand[live[n]].type = ex.pool[indices[n]]
	for i in ex.pool.size():
		if i not in indices:
			state.deck.append(ex.pool[i])
	state.deck.shuffle()
	state.pending_exchange = {}
	_forget(id)
	_notes(id).deck = range(ex.pool.size()).filter(func(i): return i not in indices).map(func(i): return ex.pool[i])
	_say("%s بدّل كوارطو مع الدكّة." % p.name, "good")
	_next_turn()
	changed.emit()
	return true


func show_card(id: String, hand_index: int) -> bool:
	var insp: Dictionary = state.pending_inspect
	if insp.is_empty() or insp.target_id != id or insp.hand_index >= 0 or hand_index not in live_indices(player(id)):
		return false
	_note(id, ["show", player(id).hand[hand_index].type])
	insp.hand_index = hand_index
	insp.card_type = player(id).hand[hand_index].type
	changed.emit()
	return true


func resolve_inspect(id: String, force_swap: bool) -> bool:
	var insp: Dictionary = state.pending_inspect
	if insp.is_empty() or insp.actor_id != id or insp.hand_index < 0:
		return false
	_note(id, ["inspect", force_swap])
	var target := player(insp.target_id)
	if force_swap and not target.hand[insp.hand_index].lost:
		# Draw before returning the old card, so it cannot come straight back.
		if not state.deck.is_empty():
			var old: String = target.hand[insp.hand_index].type
			target.hand[insp.hand_index].type = state.deck.pop_back()
			state.deck.append(old)
			state.deck.shuffle()
		_forget(target.id)
		_say("%s خلّى %s يبدّل كارطتو." % [player(id).name, target.name])
	else:
		_notes(id).seen[target.id] = insp.card_type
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
	_note(id, ["jester", pool[give], pool[back]])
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
	_forget(id)
	_forget(target.id)
	_notes(id).seen[target.id] = pool[give]
	_notes(id).deck = [pool[back]]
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
	_note(id, ["give", take, player(id).hand[hand_index].type if take == "card" else ""])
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
			_forget(opp_id)
			_forget(id)
			(kept if opp_id in keep_from_ids else unkept).append(card.type)
	if not slots.is_empty() and kept.size() != live.size():
		return false
	_note(id, ["share", kept, keep_from_ids])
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
	if between_rounds():
		state.duel.time_left -= delta
		if state.duel.time_left <= 0.0:
			var phase := duel_phase()
			_auto = true
			for p in state.players:
				_auto_duel(p.id)
				if duel_phase() != phase:
					break
			_auto = false
		return
	if not state.pending.is_empty():
		state.pending.time_left -= delta
		if state.pending.time_left <= 0.0:
			_auto = true
			for r in responders():
				if r.id not in state.pending.passes:
					_note(r.id, ["pass"])  # silence
			_auto = false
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
				_auto = true
				_note(actor.id, ["timeout"])
				_auto = false
				_gain(actor, 1)
				_say("%s فات الوقت، خذا شهرية +1 وعدّى الدور." % actor.name)
				_next_turn()
			changed.emit()


# ── Recording ─────────────────────────────────────────────────

func _open_record() -> void:
	_log = MatchLog.new() if record else null
	if _log:
		state.record_id = _log.id


## Hands over the record, once. Call before dropping or replacing a game.
func close_record() -> void:
	if _log == null:
		return
	var data := _log.finish(self)
	_log = null
	if not data.is_empty():
		recorded.emit(data)


func _view(id: String, move: Array) -> Dictionary:
	return _log.view(self, id, move, _auto) if _log else {}


func _keep(seen: Dictionary) -> void:
	if _log and not seen.is_empty():
		_log.add(seen, self)


func _note(id: String, move: Array) -> void:
	_keep(_view(id, move))


# ── Helpers ───────────────────────────────────────────────────

## Public memory for the bots: who says they hold what, and who was caught.
func _note_claim(id: String, role: String) -> void:
	if not state.has("claims"):
		state.claims = {}
	if not state.claims.has(id):
		state.claims[id] = {}
	var said: Dictionary = state.claims[id]
	var fresh := not said.has(role)
	said[role] = int(said.get(role, 0)) + 1
	# More roles than cards: at least one of them was a lie.
	if fresh and said.size() > live_indices(player(id)).size():
		_count("overclaims", id)
	_count("claim_count", id)
	state.windows = state.get("windows", 0) + 1


## A target who let an action through probably has nothing to block it with.
func _note_denied(id: String, roles: Array) -> void:
	if not state.has("denied"):
		state.denied = {}
	if not state.denied.has(id):
		state.denied[id] = {}
	for role in roles:
		state.denied[id][role] = true


func _count(key: String, id: String) -> void:
	if not state.has(key):
		state[key] = {}
	state[key][id] = state[key].get(id, 0) + 1


func _note_avoided(id: String, role: String) -> void:
	if not state.has("avoided"):
		state.avoided = {}
	if not state.avoided.has(id):
		state.avoided[id] = {}
	state.avoided[id][role] = state.avoided[id].get(role, 0) + 1


func _notes(id: String) -> Dictionary:
	if not bot_memory.has(id):
		bot_memory[id] = {"seen": {}}
	return bot_memory[id]


## A claim stops meaning anything once those cards change. No role: all of them.
func _forget(id: String, role := "") -> void:
	for notes in bot_memory.values():
		notes.erase("deck")  # cards have moved
		if role == "" or notes.get("seen", {}).get(id, "") == role:
			notes.get("seen", {}).erase(id)
	if role == "":
		state.get("denied", {}).erase(id)
		state.get("avoided", {}).erase(id)
		var stops: Dictionary = state.get("stops", {})
		for key in stops.keys():
			if key.ends_with("|" + id):
				stops.erase(key)
	var claims: Dictionary = state.get("claims", {})
	if role == "":
		claims.erase(id)
	elif claims.has(id):
		claims[id].erase(role)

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
	var role: String = p.block_role if p.stage == "block" else p.claim
	if role != "":
		_note_claim(claimant_id(), role)
	_say(text)


## One player left, or in 1 vs All one side left.
func _is_over() -> bool:
	return alive_players().size() <= 1 or (is_team() and not is_alive(solo_id()))


## The seat that plays after this one.
func next_index() -> int:
	var index: int = state.turn_index
	for n in state.players.size():
		index = (index + 1) % state.players.size()
		if not live_indices(state.players[index]).is_empty():
			break
	return index


func _next_turn() -> void:
	if _is_over():
		_end_game()
		return
	if is_team():
		_reshuffle_solo()
	state.turn_index = next_index()
	state.turn_no += 1
	state.turn_time_left = state.turn_seconds


## 1 vs All: the solo's live cards go back, the deck is shuffled and the same
## number is drawn. Lost cards stay where they are.
func _reshuffle_solo() -> void:
	var p := player(solo_id())
	var live := live_indices(p)
	for i in live:
		state.deck.append(p.hand[i].type)
	state.deck.shuffle()
	for i in live:
		p.hand[i].type = state.deck.pop_back()
	_forget(p.id)  # claims and peeks were about the old cards


func _end_game() -> void:
	_settle_game()
	if state.winner_id != "":
		close_record()


func _settle_game() -> void:
	if state.has("duel") and duel_phase() != "play":
		return  # this round is already counted
	for key in ["pending", "pending_loss", "pending_exchange", "pending_estate",
			"pending_reactive_tax", "pending_inspect", "pending_jester", "pending_share"]:
		state[key] = {}
	var alive := alive_players()
	if state.has("duel"):
		_end_round(alive[0].id)
		return
	if is_team():
		# winner_id is the solo, or a surviving teammate standing for the whole team
		var solo_won := is_alive(solo_id())
		state.winner_id = solo_id() if solo_won else alive[0].id
		_say("🏆 %s غلب الكل!" % player(solo_id()).name if solo_won \
			else "🏆 الفريق غلب %s!" % player(solo_id()).name, "good")
		return
	if not alive.is_empty():
		state.winner_id = alive[0].id
		_say("🏆 %s ربح الطرح!" % alive[0].name, "good")


func _prove_and_replace(p: Dictionary, role: String) -> void:
	for i in live_indices(p):
		if p.hand[i].type == role:
			claim_proven.emit(p.id, role)
			_prove_and_replace_at(p, i)
			_forget(p.id, role)
			state.get("denied", {}).erase(p.id)  # a new card
			state.get("avoided", {}).erase(p.id)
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
