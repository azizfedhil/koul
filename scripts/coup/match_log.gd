class_name MatchLog
extends RefCounted
## One match as data for training the bots: every move, with what its player
## could see just before it. Players are seat numbers: no names and no ids.

const FORMAT := 1
## What a pending window says, all of it public.
const WINDOW := ["action", "actor_id", "target_id", "stage", "claim", "block_role",
	"blocker_id", "deflector_id", "deflect_target_id", "amount", "coins"]

var id := Account.uuid()
var _moves: Array = []
var _round_winners: Array = []
var _human := false  # a person chose at least one move


## The moment before a move. Nothing is kept until add().
func view(game: CoupGame, player_id: String, move: Array, auto: bool) -> Dictionary:
	var s: Dictionary = game.state
	var hands: Array = s.players.map(func(p): return game.live_indices(p).map(func(i): return p.hand[i].type))
	var seat := _seat(s, player_id)
	var out := {"seat": seat, "turn": s.turn_no, "auto": auto, "move": _anon(s, move),
		"coins": s.players.map(func(p): return p.coins),
		"cards": hands.map(func(h): return h.size()),
		"lost": s.players.map(func(p): return p.hand.filter(func(c): return c.lost).map(func(c): return c.type)),
		"tax": _anon(s, s.tax_assignments),
		"hand": hands[seat],
		"prompt": _anon(s, _prompt(game, player_id)),
		# Never a model input: the player could not see this. Good for labels.
		"all_hands": hands}
	if s.has("duel"):
		out.merge({"round": s.duel.round, "wins": _anon(s, s.duel.wins), "last_picks": _anon(s, s.duel.last)})
	return out


func add(seen: Dictionary, game: CoupGame) -> void:
	_moves.append(seen)
	if not seen.auto and not game.state.players[seen.seat].is_ai:
		_human = true


func round_won(game: CoupGame, winner_id: String) -> void:
	_round_winners.append(_seat(game.state, winner_id))


## The whole match, finished or left early. Empty when there is nothing to learn
## from: no person played, or the state is no longer this match.
func finish(game: CoupGame) -> Dictionary:
	var s: Dictionary = game.state
	if not _human or s.get("record_id", "") != id:
		return {}
	var winners: Array = []
	for i in s.players.size():
		if game.won(s.players[i].id):
			winners.append(i)
	return {"v": FORMAT, "id": id, "at": Time.get_datetime_string_from_system(true),
		"app": str(ProjectSettings.get_setting("application/config/version", "")),
		"mode": "1v1" if s.has("duel") else "1vall" if game.is_team() else "coup",
		"extended": s.extended, "roles": s.roles.duplicate(),
		"players": s.players.map(func(p): return {"bot": p.is_ai}),
		"solo": _anon(s, game.solo_id()), "finished": s.winner_id != "", "winners": winners,
		# In 1v1 this is the last round only; see round_winners.
		"out_order": _anon(s, s.out_order), "round_winners": _round_winners,
		"moves": _moves}


static func _seat(s: Dictionary, player_id: String) -> int:
	for i in s.players.size():
		if s.players[i].id == player_id:
			return i
	return -1


## A copy with every player id turned into its seat number.
static func _anon(s: Dictionary, value: Variant) -> Variant:
	if value is String:
		var seat := _seat(s, value)
		return value if seat < 0 else seat
	if value is Array:
		return value.map(func(v): return _anon(s, v))
	if value is Dictionary:
		var out := {}
		for key in value:
			out[_anon(s, key)] = _anon(s, value[key])
		return out
	return value


## What this player is being asked about, limited to what they are shown.
static func _prompt(game: CoupGame, me: String) -> Dictionary:
	var s: Dictionary = game.state
	var out := {}
	for key in WINDOW:
		if s.pending.has(key):
			out[key] = s.pending[key]
	if s.pending_exchange.get("player_id", "") == me:
		out.pool = s.pending_exchange.pool
	var insp: Dictionary = s.pending_inspect
	if not insp.is_empty():
		out.inspect = {"actor_id": insp.actor_id, "target_id": insp.target_id}
		if insp.actor_id == me:
			out.inspect.card = insp.card_type
	var jester: Dictionary = s.pending_jester
	if jester.get("actor_id", "") == me:
		out.jester = {"target_id": jester.target_id, "cards": jester.temps}
	var share: Dictionary = s.pending_share
	if not share.is_empty():
		out.share = {"actor_id": share.actor_id}
		if share.actor_id == me:
			var given := {}
			for other in share.choices:
				var choice: Dictionary = share.choices[other]
				given[other] = game.player(other).hand[choice.index].type if choice.take == "card" else "coin"
			out.share.given = given
	if not s.pending_estate.is_empty():
		out.estate = {"eliminated_id": s.pending_estate.eliminated_id, "coins": s.pending_estate.coins}
	if not s.pending_reactive_tax.is_empty():
		out.reactive = {"actor_id": s.pending_reactive_tax.actor_id, "amount": s.pending_reactive_tax.amount}
	return out
