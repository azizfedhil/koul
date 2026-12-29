class_name CoupAI
extends RefCounted
## Bots that play from public information only: their own cards, revealed cards,
## coins, claims and how earlier showdowns went. They never read another hand or
## the deck, except where the rules show them a card.
##
## How a bot decides:
##  1. belief: the chance each opponent really holds a role (card counting, what
##     they claimed, what they passed up, how often they were caught lying);
##  2. reading: how often each player bluffs and calls, kept between games;
##  3. choice: every legal move is scored by the chance of winning it leads to,
##     over the ways others may answer it. Near-equal moves are mixed, so the
##     same spot does not always get the same answer.
## step() makes at most one bot move.

const VALUES := {"duke": 6.0, "bureaucrat": 5.5, "speculator": 4.0, "assassin": 5.0, "contessa": 4.5,
	"captain": 5.0, "lawyer": 4.0, "customsOfficer": 3.0, "ambassador": 3.5, "inquisitor": 3.5,
	"jester": 4.0, "socialist": 4.0}
## Strength of holding 0 to 3 cards, before coins.
const CARD_POWER := [0.0, 1.0, 2.2, 3.3]
## How sharply the best move is preferred. Lower is stricter.
const TEMPERATURE := 0.012

## What human players did in earlier games of this session, by player id.
static var _profiles: Dictionary = {}
## Per player: Vector2(coins a turn, coins needed to strike), for _eval.
static var _tempo: Dictionary = {}


static func _read_tempo(game: CoupGame, me: String) -> void:
	_tempo.clear()
	var th: Dictionary = game.thresholds()
	var hand := _hand(game, me)
	var duke: String = game.duke_role()
	for p in game.state.players:
		var money: float = 1.0 if duke in hand else 0.0
		var killer: float = 1.0 if "assassin" in hand else 0.0
		if p.id != me:
			money = _belief(game, me, p.id, duke)
			killer = _belief(game, me, p.id, "assassin")
		var boost: float = {"duke": 1.4, "bureaucrat": 0.8, "speculator": 1.6}.get(duke, 1.4)
		_tempo[p.id] = Vector2(1.6 + boost * money, lerpf(th.coup, th.assassinate, killer))
	_read_powers(game, me)


# ── Looking ahead, one against one ────────────────────────────
# Both sides play out the next turns, each picking its best line. Unsure
# cards and blocks count as chances.

const DEPTH := 8
## For [this bot, the foe]: chances of [money card, assassin, steal, stops a kill, stops a steal].
static var _powers: Array = []
static var _memo: Dictionary = {}
static var _coup := 7
static var _kill := 3
static var _cap := 12
static var _duke := "duke"


static func _read_powers(game: CoupGame, me: String) -> void:
	_memo.clear()
	_powers.clear()
	var foes: Array = game.foes(me)
	if foes.size() != 1:
		return
	var foe: String = foes[0].id
	var hand := _hand(game, me)
	var captain: String = game.captain_role()
	var steals := captain != "customsOfficer"
	_duke = game.duke_role()
	var th: Dictionary = game.thresholds()
	_coup = th.coup
	_kill = th.assassinate
	_cap = th.must_coup + 2
	var mine: Array = [1.0 if _duke in hand else 0.15, 1.0 if "assassin" in hand else 0.1,
		(1.0 if captain in hand else 0.15) if steals else 0.0, 1.0 if "contessa" in hand else 0.25,
		1.0 if game.block_roles("steal").any(func(r): return r in hand) else 0.2]
	var theirs: Array = [maxf(0.15, _belief(game, me, foe, _duke)), maxf(0.1, _belief(game, me, foe, "assassin")),
		maxf(0.15, _belief(game, me, foe, captain)) if steals else 0.0,
		_block_chance(game, me, foe, "assassinate"), _block_chance(game, me, foe, "steal")]
	# A card nobody can still hold is not even worth bluffing.
	var cards: Array = [_duke, "assassin", captain, "contessa"]
	for i in cards.size():
		if _unseen(game, me, cards[i], foe) == 0:
			theirs[i] = 0.0
		if cards[i] not in hand and _unseen(game, me, cards[i]) == 0:
			mine[i] = 0.0
	var can_stop := false
	for r in game.block_roles("steal"):
		can_stop = can_stop or r in hand or _unseen(game, me, r) > 0
	if not can_stop:
		mine[4] = 0.0
	_powers = [mine, theirs]


## This bot's chance with a and x its coins and cards, b and y the foe's.
static func _race(a: int, b: int, x: int, y: int, turn: int, depth: int) -> float:
	if x <= 0:
		return 0.0
	if y <= 0:
		return 1.0
	if depth <= 0:
		var mine: float = x + 0.7 * minf(a, _coup) / _coup
		var theirs: float = y + 0.7 * minf(b, _coup) / _coup
		return mine * mine / (mine * mine + theirs * theirs)
	var key: int = a | (b << 6) | (x << 12) | (y << 14) | (turn << 16) | (depth << 17)
	if _memo.has(key):
		return _memo[key]
	var c := a if turn == 0 else b
	var o := b if turn == 0 else a
	var p: Array = _powers[turn]
	var q: Array = _powers[1 - turn]
	# Card counts after the side to move lands a hit.
	var hx := x - turn
	var hy := y - 1 + turn
	var out := 0.0
	if c >= _coup:
		out = _after(turn, c - _coup, o, hx, hy, depth)
	else:
		var income := _after(turn, c + 1, o, x, y, depth)
		var aid: float = q[0] * _after(turn, c, o, x, y, depth) + (1.0 - q[0]) * _after(turn, c + 2, o, x, y, depth)
		var gain: int = 3 if _duke == "duke" else (2 if _duke == "bureaucrat" else maxi(2, mini(c, 5)))
		var lines: Array = [income, aid,
			p[0] * _after(turn, c + gain, o, x, y, depth) + (1.0 - p[0]) * income]
		if p[2] > 0.0 and o > 0:
			var n := mini(2, o)
			var took: float = q[4] * _after(turn, c, o, x, y, depth) \
				+ (1.0 - q[4]) * _after(turn, c + n, o - n, x, y, depth)
			lines.append(p[2] * took + (1.0 - p[2]) * income)
		if c >= _kill:
			var hit: float = q[3] * _after(turn, c - _kill, o, x, y, depth) \
				+ (1.0 - q[3]) * _after(turn, c - _kill, o, hx, hy, depth)
			lines.append(p[1] * hit + (1.0 - p[1]) * income)
		out = lines.max() if turn == 0 else lines.min()
	_memo[key] = out
	return out


## The position once the side to move ends on c coins and the other on o.
static func _after(turn: int, c: int, o: int, x: int, y: int, depth: int) -> float:
	c = mini(c, _cap)
	return _race(c if turn == 0 else o, o if turn == 0 else c, x, y, 1 - turn, depth - 1)


## Turns until this player can afford to hit someone.
static func _strike_time(id: String, v: Vector2i) -> float:
	var t: Vector2 = _tempo.get(id, Vector2(1.6, 7.0))
	return maxf(0.0, t.y - v.y) / t.x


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
		_inspect(game)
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


## Called before a new game replaces the state, so habits carry over.
static func remember(s: Dictionary) -> void:
	for p in s.get("players", []):
		if p.is_ai:
			continue
		var profile: Dictionary = _profiles.get(p.id, {})
		for key in ["lies", "truths", "called", "claim_count", "overclaims"]:
			profile[key] = int(profile.get(key, 0)) + int(s.get(key, {}).get(p.id, 0))
		profile["windows"] = int(profile.get("windows", 0)) + int(s.get("windows", 0))
		for key in ["faced", "blocked", "picked"]:
			var counts: Dictionary = s.get(key, {})
			for k in counts:
				if k.begins_with(p.id + "|"):
					var slot: String = key + "|" + k.get_slice("|", 1)
					profile[slot] = int(profile.get(slot, 0)) + int(counts[k])
		_profiles[p.id] = profile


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


static func _revealed(game: CoupGame, role: String) -> int:
	var count := 0
	for p in game.state.players:
		for card in p.hand:
			if card.lost and card.type == role:
				count += 1
	return count


## Copies of a role this bot cannot account for (there are three of each).
## With `who`, also counts cards it has privately seen somewhere else.
static func _unseen(game: CoupGame, me: String, role: String, who := "") -> int:
	var seen: int = _hand(game, me).count(role) + _revealed(game, role)
	if who != "":
		seen += _notes(game, me).get("deck", []).count(role)
		var known: Dictionary = _notes(game, me).get("seen", {})
		for other in known:
			if other != who and known[other] == role:
				seen += 1
	return maxi(0, 3 - seen)


# ── Reading the players ───────────────────────────────────────

static func _stat(game: CoupGame, who: String, key: String) -> float:
	return float(game.state.get(key, {}).get(who, 0)) + float(_profiles.get(who, {}).get(key, 0))


## A count about one player and one action or card, over all games.
static func _habit(game: CoupGame, who: String, key: String, what: String) -> float:
	return float(game.state.get(key, {}).get(who + "|" + what, 0)) \
		+ float(_profiles.get(who, {}).get(key + "|" + what, 0))


## How often a claim of theirs turns out to be a lie. Claims nobody has tested
## raise it, so repeating the same trick gets less safe each time.
static func _bluff_rate(game: CoupGame, who: String) -> float:
	var lies := _stat(game, who, "lies") + 0.6 * _stat(game, who, "overclaims")
	var truths := _stat(game, who, "truths")
	var untested := maxf(0.0, _stat(game, who, "claim_count") - lies - truths)
	return clampf((lies + 1.3) / (lies + truths + 3.8) + minf(0.18, untested * 0.018), 0.08, 0.85)


## How often this player calls claims.
static func _call_rate(game: CoupGame, who: String) -> float:
	var windows: float = float(game.state.get("windows", 0)) + float(_profiles.get(who, {}).get("windows", 0))
	return (_stat(game, who, "called") + 1.2) / (windows + 8.0)


## Chance that a player holds a role, as far as this bot can tell: every hand
## they could have, weighed against all they have claimed and passed up.
static func _belief(game: CoupGame, me: String, who: String, role: String) -> float:
	var known := _known(game, me, who)
	if known == role:
		return 1.0
	var live := _cards(game, who)
	var roles: Array = game.state.roles
	var left: Array = []
	for r in roles:
		left.append(_unseen(game, me, r, who))
	var at := roles.find(role)
	if live == 0 or at < 0 or left[at] == 0:
		return 0.0
	var claims := _claimed(game, who)
	var denied: Dictionary = game.state.get("denied", {}).get(who, {})
	var avoided: Dictionary = game.state.get("avoided", {}).get(who, {})
	var bluff := _bluff_rate(game, who)
	var fresh_duel: bool = game.state.has("duel") and live == 3
	var last: Array = game.state.duel.last.get(who, []) if fresh_duel else []
	# Every possible hand, as sorted role indices.
	var hands: Array = [[]]
	for slot in live:
		var more: Array = []
		for h in hands:
			for i in range(0 if h.is_empty() else h.back(), roles.size()):
				if h.count(i) < left[i]:
					more.append(h + [i])
		hands = more
	var total := 0.0
	var held := 0.0
	for h in hands:
		if known != "" and roles.find(known) not in h:
			continue
		var weight := 1.0
		var distinct: Array = []
		for i in roles.size():
			var n: int = h.count(i)
			if n == 0:
				continue
			distinct.append(roles[i])
			var fixed := 1 if roles[i] == known else 0
			for k in n - fixed:
				weight *= float(left[i] - fixed - k) / (k + 1)
		# 1v1: two different picks, never last round's exact pair.
		if fresh_duel and (distinct.size() < 2 or (distinct.size() == 2 and distinct.all(func(r): return r in last))):
			continue
		# Every claim this hand cannot back must have been a bluff.
		for r in claims:
			if r not in distinct:
				weight *= pow(bluff, 1.0 + 0.3 * mini(int(claims[r]) - 1, 3))
		for r in distinct:
			if denied.has(r):
				weight *= 0.55 if claims.has(r) else 0.3
			if not claims.has(r):
				weight *= pow(0.65, mini(int(avoided.get(r, 0)), 3))
		total += weight
		if role in distinct:
			held += weight
	if total <= 0.0:
		return float(left[at]) / 6.0
	return clampf(held / total, 0.0, 0.97)


## Chance that this player stops the action, with the card or without it.
static func _block_chance(game: CoupGame, me: String, who: String, action: String) -> float:
	var roles: Array = game.block_roles(action)
	if roles.is_empty():
		return 0.0
	# Every blocking card is in sight: a block would be a lie this bot calls.
	var possible := false
	for r in roles:
		possible = possible or _unseen(game, me, r, who) > 0
	if not possible:
		return 0.0
	var none := 1.0
	for role in roles:
		none *= 1.0 - _belief(game, me, who, role)
	var real := 1.0 - none
	var bluff := _bluff_rate(game, who)
	if action == "assassinate":
		bluff = 0.85 if _cards(game, who) == 1 else bluff * 1.2
	elif action == "foreignAid":
		bluff *= 0.2
		real *= 0.8  # holders do not always bother
	elif action == "taxAssignment":
		bluff *= 0.1
		real *= 0.4
	else:
		bluff *= 0.5
	var chance := real + (1.0 - real) * bluff
	var faced := _habit(game, who, "faced", action)
	if faced >= 2.0 and not (action == "assassinate" and _cards(game, who) == 1):
		var seen := (_habit(game, who, "blocked", action) + 0.5) / (faced + 1.0)
		chance = lerpf(chance, seen, minf(0.5, faced / 12.0))
	return clampf(chance, 0.0, 0.95)


## Chance that some opponent calls this bot's claim.
static func _call_chance(game: CoupGame, me: String, role: String, involved: String, deadly := false) -> float:
	var claims := _claimed(game, me)
	var gone := _revealed(game, role)
	var safe := 1.0
	for o in game.foes(me):
		var rate := _call_rate(game, o.id)
		rate *= 1.6 if o.id == involved else 0.65
		rate *= 1.0 + 0.6 * gone  # fewer copies left, less believable
		if claims.has(role):
			rate *= 0.75
		elif claims.size() >= _cards(game, me):
			rate *= 1.9  # the story no longer adds up
		rate *= 1.0 + 0.15 * minf(3.0, _stat(game, me, "lies"))
		if deadly and o.id == involved:
			rate *= 1.8  # nothing left to lose
		safe *= 1.0 - clampf(rate, 0.02, 0.85)
	return 1.0 - safe


# ── Judging a position ────────────────────────────────────────
# A position is {player id: Vector2i(live cards, coins)}.

static func _position(game: CoupGame) -> Dictionary:
	var pos := {}
	for p in game.state.players:
		pos[p.id] = Vector2i(game.live_indices(p).size(), int(p.coins))
	return pos


static func _lose(pos: Dictionary, id: String) -> Dictionary:
	var out := pos.duplicate()
	var v: Vector2i = out[id]
	out[id] = Vector2i(maxi(0, v.x - 1), v.y)
	return out


static func _add(pos: Dictionary, id: String, coins: int) -> Dictionary:
	var out := pos.duplicate()
	var v: Vector2i = out[id]
	out[id] = Vector2i(v.x, maxi(0, v.y + coins))
	return out


static func _move(pos: Dictionary, from: String, to: String, coins: int) -> Dictionary:
	var amount: int = mini(coins, pos[from].y)
	return _add(_add(pos, from, -amount), to, amount)


## What an action does once it goes through. Costs are paid separately.
static func _effect(game: CoupGame, pos: Dictionary, action: String, actor: String, target: String,
		amount := 0) -> Dictionary:
	match action:
		"income": return _add(pos, actor, 1)
		"foreignAid": return _add(pos, actor, 2)
		"tax": return _add(pos, actor, 3)
		"bureaucratTax": return _add(_add(pos, actor, 2), target, 1)
		"speculatorGamble": return _add(pos, actor, mini(pos[actor].y, 5))
		"steal", "invoice": return _move(pos, target, actor, 2)
		"assassinate", "coup": return _lose(pos, target)
		"reactiveTax": return _move(pos, target, actor, amount)
		"estateClaim": return _lose(_add(pos, actor, amount), actor)
		"socialistShare":
			var out := pos
			for o in game.foes(actor):
				out = _move(out, o.id, actor, 1)
			return out
	return pos


static func _next_id(game: CoupGame) -> String:
	return game.state.players[game.next_index()].id


## The first living player from the one due to move next.
static func _mover(game: CoupGame, pos: Dictionary, next_id: String) -> String:
	var players: Array = game.state.players
	var start := 0
	for i in players.size():
		if players[i].id == next_id:
			start = i
	for n in players.size():
		var id: String = players[(start + n) % players.size()].id
		if pos[id].x > 0:
			return id
	return next_id


## Roughly this bot's chance of winning from a position.
static func _eval(game: CoupGame, pos: Dictionary, me: String, next_id: String) -> float:
	var th: Dictionary = game.thresholds()
	var team: bool = game.is_team()
	var sides := {}
	for id in pos:
		if pos[id].x > 0:
			var side: String = "me" if id == me or game.same_side(me, id) else ("them" if team else id)
			sides[side] = true
	if not sides.has("me"):
		return 0.0
	if sides.size() == 1:
		return 1.0
	# With more opponents, saved coins matter less than cards.
	var weight := 1.0 / float(sides.size() - 1)
	var power := {}
	var mover := _mover(game, pos, next_id)
	for id in pos:
		var v: Vector2i = pos[id]
		if v.x == 0:
			continue
		var side: String = "me" if id == me or game.same_side(me, id) else ("them" if team else id)
		var soon: float = 0.75 / (1.0 + _strike_time(id, v) + (0.0 if id == mover else 0.5))
		var strength: float = CARD_POWER[mini(v.x, 3)] * (1.0 + weight * (soon + 0.15 * minf(v.y, th.coup) / th.coup))
		power[side] = power.get(side, 0.0) + strength
	var total := 0.0
	for side in power:
		total += power[side] * power[side]
	var value: float = power["me"] * power["me"] / total
	if pos.has(me) and pos[me].x > 0:
		value += 0.006 * mini(pos[me].y, th.coup)

	# Game-ending threats.
	var mover_mine: bool = mover == me or game.same_side(me, mover)
	var exposed: Array = pos.keys().filter(
		func(id): return pos[id].x > 0 and id != mover and not game.same_side(id, mover))
	if pos[mover].y >= th.coup and exposed.size() == 1 and pos[exposed[0]].x == 1:
		return 0.98 if mover_mine else 0.02
	var mine: Array = pos.keys().filter(func(id): return pos[id].x > 0 and (id == me or game.same_side(me, id)))
	var rivals: Array = pos.keys().filter(func(id): return pos[id].x > 0 and id not in mine)
	if mine.size() == 1 and pos[mine[0]].x == 1 and rivals.any(func(id): return pos[id].y >= th.coup):
		value *= 0.6  # one chance to stop it
	if rivals.size() == 1 and pos[rivals[0]].x == 1 and pos.has(me) and pos[me].x > 0 and pos[me].y >= th.coup:
		value += (1.0 - value) * 0.35
	if not _powers.is_empty() and mine.size() == 1 and mine[0] == me and rivals.size() == 1:
		var foe: String = rivals[0]
		var ahead := _race(mini(pos[me].y, _cap), mini(pos[foe].y, _cap), pos[me].x, pos[foe].x,
			0 if mover == me else 1, DEPTH)
		value = lerpf(value, ahead, 0.55)
	return clampf(value, 0.001, 0.999)


## Picks an option by its "v": clearly better ones win, close ones are mixed.
static func _pick(options: Array) -> int:
	var best := -100.0
	var top := 0
	for i in options.size():
		if options[i].v > best:
			best = options[i].v
			top = i
	if best >= 0.999:
		return top
	var temperature := clampf(best * 0.08, 0.001, TEMPERATURE)
	var weights: Array = []
	var total := 0.0
	for option in options:
		var w := exp((option.v - best) / temperature) if best - option.v < 0.08 else 0.0
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in options.size():
		roll -= weights[i]
		if weights[i] > 0.0 and roll <= 0.0:
			return i
	return top


## Customs officers this player must pay to claim a role.
static func _officers(game: CoupGame, id: String, role: String) -> Array:
	var out: Array = []
	for tax in game.state.tax_assignments:
		var officer: String = tax.officer_id
		if tax.role == role and officer != id and game.is_alive(officer) and not game.same_side(officer, id):
			out.append(officer)
	return out


static func _pay_officers(pos: Dictionary, id: String, officers: Array) -> Dictionary:
	var out := pos
	for officer in officers:
		out = _move(out, id, officer, 1)
	return out


## The strongest of these players.
static func _strongest(game: CoupGame, players: Array) -> String:
	var best := ""
	var top := -1.0
	for p in players:
		var score: float = _cards(game, p.id) * 6.0 + p.coins + _tempo.get(p.id, Vector2.ZERO).x * 2.0 + randf()
		if score > top:
			top = score
			best = p.id
	return best


# ── Card choices ──────────────────────────────────────────────

## What a card is worth to this bot right now.
static func _value(game: CoupGame, me: String, role: String) -> float:
	var value: float = VALUES.get(role, 3.0)
	var foes: Array = game.foes(me)
	var th: Dictionary = game.thresholds()
	var coins: int = game.player(me).coins
	var heads_up: bool = foes.size() == 1
	if role == "contessa":
		if foes.any(func(o): return _claimed(game, o.id).has("assassin")):
			value += 2.0
			if foes.any(func(o): return o.coins >= th.assassinate - 1):
				value += 1.0
		elif foes.all(func(o): return o.coins < th.assassinate - 1):
			value -= 0.5
	if heads_up:
		var foe: String = foes[0].id
		if role == "contessa" and foes[0].coins >= th.assassinate - 1:
			value += 3.0 * (_belief(game, me, foe, "assassin") - 0.35)
		elif role == "assassin":
			value -= 2.0 * (_belief(game, me, foe, "contessa") - 0.35)
	if role in game.block_roles("steal") and foes.any(func(o): return _claimed(game, o.id).has(game.captain_role())):
		value += 1.5
	if role == "captain":
		if heads_up:
			value += 1.0
		if foes.any(func(o): return o.coins >= th.coup - 2):
			value += 1.0
	if role == "assassin" and coins >= th.assassinate - 1:
		value += 1.5
	if role in CoupData.DUKE_FAMILY:
		if coins >= th.coup - 1:
			value -= 1.0  # money is no longer the problem
		elif coins < th.assassinate:
			value += 0.5
	if _claimed(game, me).has(role):
		value += 1.0  # keeps the story true
	return value


## Indices into pool of the cards worth keeping. A second copy is worth less.
static func _best(game: CoupGame, me: String, pool: Array, keep: int) -> Array:
	var picked: Array = []
	var roles: Array = []
	while picked.size() < keep:
		var best := -1
		var top := -100.0
		for i in pool.size():
			if i in picked:
				continue
			var value: float = _value(game, me, pool[i]) * (0.45 if pool[i] in roles else 1.0) + randf() * 0.6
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


# ── 1v1 between rounds ────────────────────────────────────────

static func _between_rounds(game: CoupGame) -> void:
	for p in game.state.players:
		if not p.is_ai:
			continue
		if game.duel_phase() == "order":
			if p.id != game.state.duel.loser:
				continue
			# Moving first is usually worth the missing coin.
			var first: String = p.id if randf() < 0.85 else game.foes(p.id)[0].id
			if game.choose_first(p.id, first, game.state.duel.round):
				return
		elif not game.state.duel.picks.has(p.id):
			if game.pick_pair(p.id, _choose_pair(game, p.id), game.state.duel.round):
				return


## A strong pair that also answers what the opponent is likely to bring. Only
## last round's pairs are used: this round's pick is secret.
static func _choose_pair(game: CoupGame, me: String) -> Array:
	var foe: String = game.foes(me)[0].id if not game.foes(me).is_empty() else ""
	if foe == "":
		for p in game.state.players:
			if p.id != me:
				foe = p.id
	var last: Array = game.state.duel.last.get(foe, [])
	var rounds := 0.0
	for role in game.state.roles:
		rounds += _habit(game, foe, "picked", role) / 2.0
	var likely := {}
	for role in game.state.roles:
		var base: float = 0.4 if last.is_empty() else (0.33 if role in last else 0.44)
		var often := _habit(game, foe, "picked", role) / maxf(1.0, rounds)
		likely[role] = base + 0.5 * (often - 0.4) * minf(1.0, rounds / 4.0)
	var pairs: Array = game.legal_pairs(me)
	var scores: Array = []
	var best := -100.0
	for pair in pairs:
		var score := 0.0
		for role in pair:
			score += VALUES.get(role, 3.0)
			if role == "contessa":
				score += 3.0 * (likely.get("assassin") - 0.3)
			if role in game.block_roles("steal"):
				score += 3.0 * (likely.get(game.captain_role()) - 0.3)
			if role == "assassin":
				score -= 3.0 * (likely.get("contessa") - 0.3)
		# Money plus a way to spend it, or a way to take plus a shield.
		if "assassin" in pair and game.duke_role() in pair:
			score += 1.0
		if game.captain_role() in pair and "contessa" in pair:
			score += 0.8
		scores.append(score)
		best = maxf(best, score)
	var total := 0.0
	for i in scores.size():
		scores[i] = exp((scores[i] - best) / 1.3)
		total += scores[i]
	var roll := randf() * total
	for i in scores.size():
		roll -= scores[i]
		if roll <= 0.0:
			return pairs[i]
	return pairs.back()


# ── Special card prompts ──────────────────────────────────────

static func _inspect(game: CoupGame) -> void:
	var insp: Dictionary = game.state.pending_inspect
	if insp.hand_index < 0:
		if _is_ai(game, insp.target_id):
			game.show_card(insp.target_id, _worst_index(game, insp.target_id))
		return
	if not _is_ai(game, insp.actor_id):
		return
	# Make them swap a card that hurts, leave them with one that does not.
	var me: String = insp.actor_id
	var card: String = insp.card_type
	var target: Dictionary = game.player(insp.target_id)
	var threat: float = VALUES.get(card, 4.0)
	if card == "contessa":
		threat = 7.0 if "assassin" in _hand(game, me) else 3.5
	elif card == "assassin":
		threat = 7.0 if target.coins >= game.thresholds().assassinate - 1 else 4.5
	elif card == game.captain_role() and game.player(me).coins >= 4:
		threat += 1.5
	game.resolve_inspect(me, threat >= 4.5)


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
			var coins: int = game.player(id).coins
			var th: Dictionary = game.thresholds()
			var worst := _worst_index(game, id)
			# A poor card can be traded away; a coin that unlocks a kill is kept.
			var poor: bool = _value(game, id, game.player(id).hand[worst].type) < 4.0
			if coins > 0 and not poor and coins != th.coup and coins != th.assassinate:
				game.share_choice(id, "coin")
			else:
				game.share_choice(id, "card", worst)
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
		var top := -100.0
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
			var claim: bool = "customsOfficer" in _hand(game, p.id)
			if not claim and _cards(game, p.id) > 1 and _unseen(game, p.id, "customsOfficer") > 1:
				var risk := _call_chance(game, p.id, "customsOfficer", rt.actor_id)
				claim = randf() < 0.3 * maxf(0.0, 1.0 - 2.0 * risk)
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

## What someone else's action gives them beyond cards and coins.
static func _nuisance(action: String, targeted: bool) -> float:
	match action:
		"exchange", "inquireExchange": return 0.02
		"inquireInspect": return 0.025 if targeted else 0.008
		"jesterDisorder": return 0.05 if targeted else 0.015
		"socialistShare", "taxAssignment": return 0.025
	return 0.0


## Weighs passing, calling, blocking and deflecting, then does one of them.
static func _respond(game: CoupGame, bot: Dictionary) -> void:
	var p: Dictionary = game.state.pending
	var me: String = bot.id
	var who: String = game.claimant_id()
	var stage: String = p.stage
	var role: String = p.block_role if stage == "block" else p.claim
	var actor: String = p.actor_id
	var target: String = p.target_id
	var challengeable: bool = role != "" and game.can_challenge(me)
	# Every copy is in sight: a certain lie.
	if challengeable and _known(game, me, who) != role and _unseen(game, me, role, who) == 0 \
			and game.challenge(me):
		return

	_read_tempo(game, me)
	var pos := _position(game)
	var nx := _next_id(game)
	var hand := _hand(game, me)
	var cost: int = game.thresholds().assassinate
	var options: Array = []
	# Someone else's chance to stop it, when it is not aimed at this bot.
	var other_block := 0.0
	if stage == "" and target != "" and target != me and not p.block_roles.is_empty():
		other_block = _block_chance(game, me, target, p.action)

	# What happens if nothing is said.
	var stay := _eval(game, pos, me, nx)
	var through := _eval(game, _effect(game, pos, p.action, actor, target,
		p.amount if p.action == "reactiveTax" else p.coins), me, nx) - _nuisance(p.action, target == me)
	var pass_value := stay
	var deflect_block := 0.0
	if stage == "":
		pass_value = other_block * stay + (1.0 - other_block) * through
	elif stage == "deflect":
		var dt: String = p.deflect_target_id
		deflect_block = 0.0 if dt == me and "contessa" not in hand else _block_chance(game, me, dt, "assassinate")
		if dt == me and "contessa" in hand:
			deflect_block = 1.0
		pass_value = deflect_block * stay + (1.0 - deflect_block) * _eval(game, _lose(pos, dt), me, nx)
	options.append({"kind": "pass", "v": pass_value})

	if challengeable:
		var truth := _belief(game, me, who, role)
		if truth < 0.999:
			truth = clampf(truth + randf_range(-0.04, 0.04), 0.0, 1.0)
			var hurt := _lose(pos, me)
			var caught := _lose(pos, who)
			var if_true := 0.0
			var if_lie := 0.0
			match stage:
				"block":
					if_true = _eval(game, hurt, me, nx)
					if_lie = _eval(game, _effect(game, caught, p.action, actor, target, p.amount), me, nx)
				"deflect":
					var dt: String = p.deflect_target_id
					if_true = deflect_block * _eval(game, hurt, me, nx) \
						+ (1.0 - deflect_block) * _eval(game, _lose(hurt, dt), me, nx)
					if_lie = _eval(game, _lose(caught, who), me, nx)
				_:
					if_true = _eval(game, _effect(game, hurt, p.action, actor, target,
						p.amount if p.action == "reactiveTax" else p.coins), me, nx) - _nuisance(p.action, target == me)
					if other_block > 0.0:
						if_true = other_block * _eval(game, hurt, me, nx) + (1.0 - other_block) * if_true
					# Losing the call still leaves a real block.
					if pos[me].x > 1 and (target == me or target == "") \
							and p.block_roles.any(func(r): return r in hand):
						if_true = maxf(if_true, _eval(game, hurt, me, nx))
					if p.action == "assassinate":
						caught = _add(caught, who, cost)
					elif p.action == "speculatorGamble":
						caught = _move(caught, who, me, caught[who].y)
					elif p.action == "taxAssignment":
						caught = _move(caught, who, me, 1)
					if_lie = _eval(game, caught, me, nx)
			# A small margin: do not risk a card on a coin flip.
			options.append({"kind": "challenge", "v": truth * if_true + (1.0 - truth) * if_lie - 0.008})

	if game.can_block(me):
		for r in p.block_roles:
			var real: bool = r in hand
			if not real and _unseen(game, me, r) == 0:
				continue
			var officers := _officers(game, me, r)
			if pos[me].y < officers.size():
				continue
			var paid := _pay_officers(pos, me, officers)
			var called := _call_chance(game, me, r, actor)
			var held := _eval(game, paid, me, nx)
			var if_called := 0.0
			if real:
				if_called = _eval(game, _lose(paid, actor), me, nx)
			else:
				if_called = _eval(game, _effect(game, _lose(paid, me), p.action, actor, target, p.amount), me, nx)
			var v := called * if_called + (1.0 - called) * held
			if not real:
				v += randf_range(-0.035, 0.035) - 0.006
				if _claimed(game, me).has(r):
					v += 0.015  # stick to the story
			options.append({"kind": "block", "role": r, "v": v})

	if game.can_deflect(me):
		var real: bool = "contessa" in hand
		var officers := _officers(game, me, "contessa")
		if pos[me].y >= CoupData.DEFLECT_COST + officers.size() and (real or _unseen(game, me, "contessa") > 0):
			var paid := _add(_pay_officers(pos, me, officers), me, -CoupData.DEFLECT_COST)
			for o in game.foes(me):
				if o.id == actor:
					continue
				var stopped := _block_chance(game, me, o.id, "assassinate")
				var hit := stopped * _eval(game, paid, me, nx) + (1.0 - stopped) * _eval(game, _lose(paid, o.id), me, nx)
				var called := _call_chance(game, me, "contessa", o.id)
				var v := 0.0
				if real:
					v = hit + called * maxf(0.0, _eval(game, _lose(paid, o.id), me, nx) - _eval(game, paid, me, nx))
				else:
					# Caught deflecting costs two cards.
					v = called * _eval(game, _lose(_lose(pos, me), me), me, nx) + (1.0 - called) * hit \
						+ randf_range(-0.035, 0.035) - 0.006
				options.append({"kind": "deflect", "target": o.id, "v": v})

	while not options.is_empty():
		var i := _pick(options)
		var choice: Dictionary = options[i]
		var done := false
		match choice.kind:
			"challenge": done = game.challenge(me)
			"block": done = game.block(me, choice.role)
			"deflect": done = game.deflect(me, choice.target)
			_: done = game.pass_response(me)
		if done:
			return
		options.remove_at(i)
	game.pass_response(me)


# ── Turns ─────────────────────────────────────────────────────

## Tax what the others say they have, the more claimants the better.
static func _tax_role(game: CoupGame, me: String) -> String:
	var best: String = game.state.roles.pick_random()
	var top := 0.0
	for role in game.state.roles:
		if role == "customsOfficer" or _revealed(game, role) >= 3:
			continue
		var score := 0.0
		for o in game.foes(me):
			score += _belief(game, me, o.id, role) + (0.5 if _claimed(game, o.id).has(role) else 0.0)
		if score > top:
			top = score
			best = role
	return best


## Value an action has that cards and coins do not show.
static func _perk(game: CoupGame, me: String, action: String, target: String) -> float:
	var hand := _hand(game, me)
	# 1 vs All: the solo's cards change when the turn ends, so neither trading
	# them nor looking at them is worth anything.
	if game.is_team() and ((me == game.solo_id() and action in ["exchange", "inquireExchange"])
			or (action == "inquireInspect" and target == game.solo_id())):
		return 0.0
	match action:
		"exchange", "inquireExchange":
			var weakest := 9.0
			for role in hand:
				weakest = minf(weakest, _value(game, me, role))
			var perk := clampf((5.0 - weakest) * 0.022, 0.0, 0.06)
			if hand.size() > 1 and hand[0] == hand[1]:
				perk += 0.03
			# A tangled story starts over with new cards.
			perk += 0.012 * maxi(0, _claimed(game, me).size() - hand.size())
			return perk
		"inquireInspect":
			return 0.025 if _known(game, me, target) == "" else 0.0
		"jesterDisorder":
			return 0.05 if _known(game, me, target) == "" else 0.02
		"socialistShare":
			return 0.02
		"taxAssignment":
			var active: bool = game.state.tax_assignments.any(func(t): return t.officer_id == me)
			return 0.005 if active else 0.05  # lasts all game
	return 0.0


## Every legal action and target, each with the winning chance it leads to.
static func _turn_options(game: CoupGame, bot: Dictionary) -> Array:
	var me: String = bot.id
	var pos := _position(game)
	var nx := _next_id(game)
	var hand := _hand(game, me)
	var th: Dictionary = game.thresholds()
	var foes: Array = game.foes(me)
	var claims := _claimed(game, me)
	var rich: bool = bot.coins >= th.coup
	var options: Array = []
	_read_tempo(game, me)
	var leader := _strongest(game, foes)
	var history: Array = _notes(game, me).get("history", [])
	for action in game.actions_in_play():
		if not game.can_start(action):
			continue
		var claim := game.claim_for(action)
		var price: int = th.coup if action == "coup" else (th.assassinate if action == "assassinate" else 0)
		var officers: Array = [] if claim == "" else _officers(game, me, claim)
		if bot.coins < price + officers.size():
			continue
		var real: bool = claim == "" or claim in hand
		if not real and _unseen(game, me, claim) == 0:
			continue  # anyone can see it would be a lie
		var base := _pay_officers(pos, me, officers)
		var paid := _add(base, me, -price)
		var nerve := randf()
		var targets: Array = foes.map(func(o): return o.id) if action in CoupData.TARGETED else [""]
		for t in targets:
			var takes: bool = action in ["steal", "invoice"]
			if takes and pos[t].y == 0:
				continue
			# With coins to strike, strike. Only stopping their strike comes first.
			if rich and action not in ["coup", "assassinate"] \
					and not (takes and pos[t].y >= th.coup and pos[t].y - 2 < th.coup):
				continue
			var stopped := 0.0
			if t != "":
				stopped = _block_chance(game, me, t, action)
			elif not game.block_roles(action).is_empty():
				var free := 1.0
				for o in foes:
					free *= 1.0 - _block_chance(game, me, o.id, action)
				stopped = 1.0 - free
			# Already blocked this: expect it again.
			var stops := 0
			for o in foes:
				if t == "" or o.id == t:
					stops += int(game.state.get("stops", {}).get("%s|%s|%s" % [me, action, o.id], 0))
			if stops > 0 and stopped > 0.0:
				stopped = maxf(stopped, minf(0.93, 0.55 + 0.2 * stops))
			var perk := _perk(game, me, action, t)
			var works := _eval(game, _effect(game, paid, action, me, t), me, nx) + perk
			var held := _eval(game, paid, me, nx)
			var v := stopped * held + (1.0 - stopped) * works
			if claim != "":
				var deadly: bool = action == "assassinate" and pos[t].x == 1
				var called := _call_chance(game, me, claim, t, deadly)
				var caller: String = t if t != "" else _strongest(game, foes)
				var if_called := 0.0
				if real:
					var beaten := _lose(paid, caller)
					var after := _eval(game, _effect(game, beaten, action, me, t), me, nx) + perk
					if_called = stopped * _eval(game, beaten, me, nx) + (1.0 - stopped) * after
				else:
					var caught := _lose(base, me)  # an assassin's fee comes back
					if action == "speculatorGamble":
						caught = _move(caught, me, caller, caught[me].y)
					elif action == "taxAssignment":
						caught = _move(caught, me, caller, 1)
					if_called = _eval(game, caught, me, nx)
				v = called * if_called + (1.0 - called) * v
				if not real:
					# Nerve: a bot that only tells the truth is easy to read.
					var fits: bool = claims.has(claim) or claims.size() < hand.size()
					# Bluff less into players who call, and do not loop one lie.
					v += 0.035 * nerve * clampf(1.0 - 1.6 * called, 0.0, 1.0)
					if not fits or hand.size() == 1:
						v -= 0.03
					v -= 0.02 * history.slice(-3).count(action + "|" + t)
			if action == "coup":
				v = v + 0.03 if v < 0.95 else 1.0
			if foes.size() > 1 and t == leader and action in ["steal", "invoice", "assassinate", "coup"]:
				v += 0.025
			options.append({"action": action, "target": t, "v": v})
	return options


static func _take_turn(game: CoupGame, bot: Dictionary) -> void:
	if game.foes(bot.id).is_empty():
		return
	var options := _turn_options(game, bot)
	while not options.is_empty():
		var i := _pick(options)
		var choice: Dictionary = options[i]
		var tax := _tax_role(game, bot.id) if choice.action == "taxAssignment" else ""
		if game.start_action(bot.id, choice.action, choice.target, tax):
			if not game.bot_memory.has(bot.id):
				game.bot_memory[bot.id] = {"seen": {}}
			var notes: Dictionary = game.bot_memory[bot.id]
			notes["history"] = notes.get("history", []) + [choice.action + "|" + choice.target]
			return
		options.remove_at(i)
	if not game.start_action(bot.id, "income"):
		game.start_action(bot.id, "coup", _strongest(game, game.foes(bot.id)))
