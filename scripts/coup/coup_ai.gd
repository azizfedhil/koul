class_name CoupAI
extends RefCounted
## Bots that play from public information only: their own cards, revealed cards,
## coins, claims (state.claims) and caught bluffs (state.lies). They never read
## another hand or the deck, except where the rules show them a card.
## step() makes at most one bot move.

const VALUES := {"duke": 6.0, "bureaucrat": 5.5, "speculator": 4.0, "assassin": 5.0, "contessa": 4.5,
	"captain": 5.0, "lawyer": 4.0, "customsOfficer": 3.0, "ambassador": 3.5, "inquisitor": 3.5,
	"jester": 4.0, "socialist": 4.0}
## How often a player without the card is assumed to claim it anyway.
const BLUFF_RATE := 0.35


static func step(game: CoupGame) -> void:
	var s: Dictionary = game.state
	if s.is_empty() or s.winner_id != "":
		return
	if game.between_rounds():
		_between_rounds(game)
	elif not s.pending_loss.is_empty():
		if _is_ai(game, s.pending_loss.player_id):
			var id: String = s.pending_loss.player_id
			game.choose_loss(id, _worst_index(game, id))
	elif not s.pending_exchange.is_empty():
		if _is_ai(game, s.pending_exchange.player_id):
			var ex: Dictionary = s.pending_exchange
			game.choose_exchange(ex.player_id, _best(game, ex.player_id, ex.pool, ex.keep))
	elif not s.pending_reactive_tax.is_empty():
		_reactive_tax(game)
	elif not s.pending_estate.is_empty():
		_estate(game)
	elif not s.pending_inspect.is_empty():
		var insp: Dictionary = s.pending_inspect
		if insp.hand_index < 0:
			if _is_ai(game, insp.target_id):
				game.show_card(insp.target_id, _worst_index(game, insp.target_id))
		elif _is_ai(game, insp.actor_id):
			# Make them swap a strong card, leave them with a weak one.
			game.resolve_inspect(insp.actor_id, VALUES.get(insp.card_type, 4.0) >= 4.5)
	elif not s.pending_jester.is_empty():
		_jester(game)
	elif not s.pending_share.is_empty():
		_share(game)
	elif not s.pending.is_empty():
		for p in game.responders():
			if p.is_ai and p.id not in s.pending.passes:
				_respond(game, p)
				return
	elif game.current_player().is_ai:
		_take_turn(game, game.current_player())


static func _is_ai(game: CoupGame, id: String) -> bool:
	return game.player(id).get("is_ai", false)


# ── What a bot knows ──────────────────────────────────────────

static func _hand(game: CoupGame, id: String) -> Array:
	var p: Dictionary = game.player(id)
	return game.live_indices(p).map(func(i): return p.hand[i].type)


static func _cards(game: CoupGame, id: String) -> int:
	return game.live_indices(game.player(id)).size()


static func _claimed(game: CoupGame, id: String) -> Dictionary:
	return game.state.get("claims", {}).get(id, {})


static func _notes(game: CoupGame, me: String) -> Dictionary:
	return game.bot_memory.get(me, {})


## The card this bot was shown in that hand, if it is still there.
static func _known(game: CoupGame, me: String, who: String) -> String:
	return _notes(game, me).get("seen", {}).get(who, "")


static func _denied(game: CoupGame, id: String, role: String) -> bool:
	return game.state.get("denied", {}).get(id, {}).has(role)


## Whether this player has, or says they have, something to block the action.
static func _blocks(game: CoupGame, me: String, action: String, id: String) -> bool:
	var roles: Array = game.block_roles(action)
	return _known(game, me, id) in roles or roles.any(func(r): return _claimed(game, id).has(r))


## How often this player calls claims, learned as the game goes.
static func _rate(game: CoupGame, who: String) -> float:
	return float(game.state.get("called", {}).get(who, 0) + 1) / float(game.state.get("windows", 0) + 4)


## Chance that no opponent calls a claim.
static func _safety(game: CoupGame, me: String) -> float:
	var safe := 1.0
	for o in game.foes(me):
		safe *= 1.0 - minf(0.8, _rate(game, o.id))
	return safe


## Opponents who can coup on their next turn.
static func _imminent(game: CoupGame, me: String) -> Array:
	return game.foes(me).filter(func(o): return o.coins >= game.thresholds().coup)


## Copies of a role this bot cannot account for (there are three of each).
## With `who`, also counts cards it has privately seen somewhere else.
static func _unseen(game: CoupGame, me: String, role: String, who := "") -> int:
	var seen: int = _hand(game, me).count(role)
	if who != "":
		seen += _notes(game, me).get("deck", []).count(role)
		var known: Dictionary = _notes(game, me).get("seen", {})
		for other in known:
			if other != who and known[other] == role:
				seen += 1
	for p in game.state.players:
		for card in p.hand:
			if card.lost and card.type == role:
				seen += 1
	return maxi(0, 3 - seen)


## Chance that a player's claim of this role is true, as far as this bot can tell.
static func _honesty(game: CoupGame, me: String, who: String, role: String) -> float:
	if _known(game, me, who) == role:
		return 1.0
	var unseen := _unseen(game, me, role, who)
	if unseen == 0:
		return 0.0
	var pool: int = game.state.roles.size() * 3 - _hand(game, me).size()
	for p in game.state.players:
		pool -= p.hand.filter(func(c): return c.lost).size()
	var none := 1.0
	for i in _cards(game, who):
		none *= maxf(0.0, float(pool - unseen - i)) / maxf(1.0, float(pool - i))
	var has := 1.0 - none
	var bluff: float = minf(0.8, BLUFF_RATE + 0.12 * game.state.get("lies", {}).get(who, 0))
	var chance := has / maxf(0.01, has + (1.0 - has) * bluff)
	# More different roles claimed than cards held: some of them are lies.
	if _claimed(game, who).size() > _cards(game, who):
		chance *= 0.6
	if _denied(game, who, role):
		chance *= 0.5
	return chance


## What a card is worth to this bot right now.
static func _value(game: CoupGame, me: String, role: String) -> float:
	var value: float = VALUES.get(role, 3.0)
	var foes: Array = game.foes(me)
	if role == "contessa" and foes.any(func(o): return o.coins >= 3 and _claimed(game, o.id).has("assassin")):
		value += 2.5
	if role in ["captain", "ambassador", "inquisitor"] and foes.any(func(o): return _claimed(game, o.id).has("captain")):
		value += 1.5
	if role == "captain" and foes.any(func(o): return o.coins >= 5):
		value += 1.0
	if _claimed(game, me).has(role):
		value += 1.0  # keeps the story true
	return value


# ── Card choices ──────────────────────────────────────────────

## Indices into pool of the cards worth keeping. A second copy is worth less.
static func _best(game: CoupGame, me: String, pool: Array, keep: int) -> Array:
	var picked: Array = []
	var roles: Array = []
	while picked.size() < keep:
		var best := -1
		var top := -1.0
		for i in pool.size():
			if i in picked:
				continue
			var value: float = _value(game, me, pool[i]) * (0.45 if pool[i] in roles else 1.0) + randf()
			if value > top:
				top = value
				best = i
		if best < 0:
			break
		picked.append(best)
		roles.append(pool[best])
	return picked


## The hand index of the card this bot would rather not have.
static func _worst_index(game: CoupGame, id: String) -> int:
	var live: Array = game.live_indices(game.player(id))
	var kept := _best(game, id, _hand(game, id), live.size() - 1)
	for i in live.size():
		if i not in kept:
			return live[i]
	return live[0]


static func _between_rounds(game: CoupGame) -> void:
	for p in game.state.players:
		if not p.is_ai:
			continue
		if game.duel_phase() == "order":
			if p.id == game.state.duel.loser and game.autoplay(p.id):
				return
		elif not game.state.duel.picks.has(p.id):
			var pairs: Array = game.legal_pairs(p.id)
			pairs.shuffle()
			var best: Array = pairs[0]
			for pair in pairs:
				# Strong pairs more often, but never fully predictable.
				if VALUES.get(pair[0], 3.0) + VALUES.get(pair[1], 3.0) + randf() * 4.0 \
						> VALUES.get(best[0], 3.0) + VALUES.get(best[1], 3.0) + 2.0:
					best = pair
			game.pick_pair(p.id, best, game.state.duel.round)
			return


static func _jester(game: CoupGame) -> void:
	var j: Dictionary = game.state.pending_jester
	var id: String = j.actor_id
	if not _is_ai(game, id):
		return
	var pool: Array = _hand(game, id) + j.temps
	var kept := _best(game, id, pool, pool.size() - 2)
	var rest: Array = range(pool.size()).filter(func(i): return i not in kept)
	# The weaker leftover goes to the target, the other back to the deck.
	if _value(game, id, pool[rest[0]]) > _value(game, id, pool[rest[1]]):
		rest.reverse()
	game.resolve_jester(id, rest[0], rest[1])


static func _share(game: CoupGame) -> void:
	var share: Dictionary = game.state.pending_share
	for id in share.opponents:
		if _is_ai(game, id) and not share.choices.has(id):
			if game.player(id).coins > 0:
				game.share_choice(id, "coin")
			else:
				game.share_choice(id, "card", _worst_index(game, id))
			return
	var actor_id: String = share.actor_id
	if not game.share_ready() or not _is_ai(game, actor_id):
		return
	var own: Array = game.live_indices(game.player(actor_id))
	var pool: Array = _hand(game, actor_id)
	var givers: Array = share.opponents.filter(func(o): return share.choices[o].take == "card")
	for o in givers:
		pool.append(game.player(o).hand[share.choices[o].index].type)
	# Keep the best cards, at most one of them collected.
	var keep: Array = []
	var from: Array = []
	var roles: Array = []
	while keep.size() + from.size() < own.size():
		var best := -1
		var top := -1.0
		for i in pool.size():
			var mine: bool = i < own.size()
			if mine and own[i] in keep:
				continue
			if not mine and not from.is_empty():
				continue
			var value: float = _value(game, actor_id, pool[i]) * (0.45 if pool[i] in roles else 1.0)
			if value > top:
				top = value
				best = i
		if best < 0:
			break
		roles.append(pool[best])
		if best < own.size():
			keep.append(own[best])
		else:
			from.append(givers[best - own.size()])
	game.resolve_share(actor_id, keep, from)


static func _reactive_tax(game: CoupGame) -> void:
	var rt: Dictionary = game.state.pending_reactive_tax
	for p in game.alive_players():
		if p.is_ai and p.id != rt.actor_id and p.id not in rt.passed and not game.same_side(p.id, rt.actor_id):
			var claim: bool = "customsOfficer" in _hand(game, p.id) or (_cards(game, p.id) > 1 \
				and _unseen(game, p.id, "customsOfficer") > 1 and randf() < 0.12)
			if not game.respond_reactive_tax(p.id, claim):
				game.respond_reactive_tax(p.id, false)
			return


static func _estate(game: CoupGame) -> void:
	var estate: Dictionary = game.state.pending_estate
	var bots: Array = game.alive_players().filter(func(p): return p.is_ai and p.id not in estate.passed)
	if bots.is_empty():
		return
	var id: String = bots.pick_random().id
	# Claiming costs a card even when honest, so it has to be worth a lot.
	if _cards(game, id) > 1 and estate.coins >= 6 and "lawyer" in _hand(game, id) and game.claim_estate(id):
		return
	game.skip_estate(id)


# ── Responses ─────────────────────────────────────────────────

## Whether calling this claim is worth risking a card.
static func _should_challenge(game: CoupGame, me: String, who: String, role: String, hurts: bool) -> bool:
	var lie := 1.0 - _honesty(game, me, who, role)
	if lie >= 0.999:
		return true
	var need := 0.62 if _cards(game, me) > 1 else 0.78
	need += -0.1 if hurts else 0.12
	if _cards(game, who) == 1 and game.foes(me).size() == 1:
		need -= 0.08  # winning it ends the game
	return lie + randf_range(-0.12, 0.12) > need


static func _respond(game: CoupGame, bot: Dictionary) -> void:
	var p: Dictionary = game.state.pending
	var me: String = bot.id
	var who: String = game.claimant_id()
	var role: String = p.block_role if p.stage == "block" else p.claim
	var targeted: bool = p.target_id == me and p.stage == ""
	var hurts: bool = targeted or (p.stage == "block" and p.actor_id == me) \
		or (p.stage == "deflect" and p.deflect_target_id == me)

	if role != "" and game.can_challenge(me) and _known(game, me, who) != role and _unseen(game, me, role, who) == 0 and game.challenge(me):
		return
	if game.can_deflect(me) and _try_deflect(game, me):
		return
	var hand := _hand(game, me)
	if game.can_block(me):
		for r in p.block_roles:
			if r in hand and game.block(me, r):
				return
	# Facing death on the last card with nothing real to stop it.
	var doomed: bool = targeted and p.action == "assassinate" and hand.size() == 1
	if role != "" and game.can_challenge(me) and _should_challenge(game, me, who, role, hurts) and game.challenge(me):
		return
	if game.can_block(me) and _try_bluff_block(game, me, doomed):
		return
	if doomed and role != "" and game.can_challenge(me) and game.challenge(me):
		return
	game.pass_response(me)


static func _try_deflect(game: CoupGame, me: String) -> bool:
	var p: Dictionary = game.state.pending
	var others: Array = game.foes(me).filter(func(o): return o.id != p.actor_id)
	if others.is_empty():
		return false
	var target: Dictionary = _threat(game, others)
	var finish: Array = others.filter(func(o): return _cards(game, o.id) == 1)
	if not finish.is_empty():
		target = _threat(game, finish)
	var chance := 0.0
	if "contessa" in _hand(game, me):
		chance = 0.75 if not finish.is_empty() else 0.2
	elif _unseen(game, me, "contessa") > 1 and not finish.is_empty():
		chance = 0.15
	return randf() < chance and game.deflect(me, target.id)


static func _try_bluff_block(game: CoupGame, me: String, doomed: bool) -> bool:
	var p: Dictionary = game.state.pending
	var options: Array = p.block_roles.filter(func(r): return _unseen(game, me, r) > 0)
	if options.is_empty():
		return false
	# Stick to a story already told.
	var told: Array = options.filter(func(r): return _claimed(game, me).has(r))
	var role: String = told.pick_random() if not told.is_empty() else options.pick_random()
	var chance := 0.04
	if p.action == "assassinate":
		chance = 0.85 if doomed else 0.45
	elif p.action in ["steal", "invoice"]:
		chance = 0.22 if game.player(me).coins > 0 else 0.0
	elif p.action == "jesterDisorder":
		chance = 0.12
	if not told.is_empty():
		chance = minf(0.95, chance * 1.8)
	if not doomed:
		chance *= clampf(_safety(game, me) / 0.7, 0.4, 1.3)
	return randf() < chance and game.block(me, role)


# ── Turns ─────────────────────────────────────────────────────

## The most dangerous player: most cards, then most coins.
static func _threat(game: CoupGame, players: Array) -> Dictionary:
	var best: Dictionary = players[0]
	var top := -1.0
	for p in players:
		var cards: int = p.hand.filter(func(c): return not c.lost).size()
		var score: float = cards * 6.0 + p.coins + randf() * 3.0
		if p.coins >= game.thresholds().coup:
			score += 7.0
		if cards == 1:
			score += 4.0  # can be knocked out now
		if score > top:
			top = score
			best = p
	return best


static func _target(game: CoupGame, me: String, action: String, others: Array) -> Dictionary:
	if action == "bureaucratTax":
		# The tip goes to whoever can do the least with it.
		var weak: Array = others.duplicate()
		weak.sort_custom(func(a, b): return a.coins < b.coins)
		return weak[0]
	var pool: Array = others
	if action in ["steal", "invoice"]:
		pool = others.filter(func(o): return o.coins > 0)
		if pool.is_empty():
			return others.pick_random()
	if action != "coup":
		var open: Array = pool.filter(func(o): return not _blocks(game, me, action, o.id))
		if not open.is_empty():
			pool = open
	if action in ["steal", "invoice"]:
		var coup: int = game.thresholds().coup
		var stoppable: Array = pool.filter(func(o): return o.coins >= coup and o.coins - 2 < coup)
		if not stoppable.is_empty():
			return _threat(game, stoppable)
		var rich: Array = pool.duplicate()
		rich.sort_custom(func(a, b): return a.coins > b.coins)
		return rich[0]
	return _threat(game, pool)


static func _score(game: CoupGame, bot: Dictionary, action: String, target: Dictionary) -> float:
	var me: String = bot.id
	var hand := _hand(game, me)
	var score := 0.0
	match action:
		"income": score = 1.1
		"foreignAid":
			score = 2.0
			if game.foes(me).any(func(o): return _blocks(game, me, action, o.id)):
				score = 0.5
		"tax": score = 3.6
		"bureaucratTax": score = 2.8
		"speculatorGamble": score = minf(bot.coins, 5.0)
		"steal", "invoice":
			score = minf(target.coins, 2.0) * 1.6
			if _blocks(game, me, action, target.id):
				score *= 0.35
		"assassinate":
			score = 2.2 if _blocks(game, me, action, target.id) else 6.0
			if _denied(game, target.id, "contessa"):
				score += 1.5
			if _cards(game, target.id) == 1:
				score += 2.0
		"exchange", "inquireExchange":
			var weakest := 9.0
			for card in hand:
				weakest = minf(weakest, VALUES.get(card, 3.0))
			score = 2.0 if weakest < 4.0 or (hand.size() > 1 and hand[0] == hand[1]) else 0.5
		"inquireInspect": score = 1.4
		"jesterDisorder": score = 2.4
		"socialistShare": score = 1.1 * game.foes(me).size()
		"taxAssignment":
			var active: bool = game.state.tax_assignments.any(func(t): return t.officer_id == me)
			score = 0.3 if active else 3.0  # lasts all game
	# Someone is about to coup: stopping that comes first.
	var danger: Array = _imminent(game, me)
	var saves := false
	if danger.size() == 1 and target.id == danger[0].id:
		var coup: int = game.thresholds().coup
		if action in ["steal", "invoice"]:
			saves = target.coins - 2 < coup
		elif action == "assassinate":
			saves = _cards(game, target.id) == 1 and not _blocks(game, me, action, target.id)
	if saves:
		score += 6.0
	var desperate: bool = hand.size() == 1 and not danger.is_empty()
	if desperate and not saves:
		score *= 0.3
	var claim := game.claim_for(action)
	if claim != "" and claim not in hand:
		if _unseen(game, me, claim) == 0:
			return 0.0  # anyone can see it would be a lie
		if desperate and saves:
			return score  # losing anyway if it does not try
		score *= _safety(game, me)
		if not _claimed(game, me).has(claim):
			score *= 0.65 if _claimed(game, me).size() < hand.size() else 0.2
		if hand.size() == 1:
			score *= 0.45
		elif action == "speculatorGamble" and bot.coins >= 4:
			score *= 0.4
	return score


static func _take_turn(game: CoupGame, bot: Dictionary) -> void:
	var others: Array = game.foes(bot.id)
	if others.is_empty():
		return
	if game.can_start("coup"):
		var victim := _target(game, bot.id, "coup", others)
		# Same result for less, when the card is real and they showed no block.
		if bot.coins < game.thresholds().must_coup and "assassin" in _hand(game, bot.id) \
				and _denied(game, victim.id, "contessa") and game.start_action(bot.id, "assassinate", victim.id):
			return
		if game.start_action(bot.id, "coup", victim.id):
			return
	var choices: Array = []
	var total := 0.0
	for action in game.actions_in_play():
		if action == "coup" or not game.can_start(action):
			continue
		var target := _target(game, bot.id, action, others)
		# Cubed: the best move usually wins, without being certain.
		var weight := pow(_score(game, bot, action, target), 3.0)
		if weight > 0.0:
			choices.append([action, target.id, weight])
			total += weight
	var roll := randf() * total
	for choice in choices:
		roll -= choice[2]
		if roll <= 0.0:
			var tax_role := ""
			if choice[0] == "taxAssignment":
				# Tax what the others say they have.
				var said: Array = []
				for o in others:
					said.append_array(_claimed(game, o.id).keys().filter(func(r): return r in game.state.roles))
				tax_role = (said if not said.is_empty() else game.state.roles).pick_random()
			if game.start_action(bot.id, choice[0], choice[1], tax_role):
				return
			break
	game.start_action(bot.id, "income")
