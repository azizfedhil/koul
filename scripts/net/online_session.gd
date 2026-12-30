class_name OnlineSession
extends Node
## Online play. The host runs the rules and is the only one who writes the room
## row. Everyone else sends moves and shows the snapshots the host sends back.

signal changed  # seats, presence, connection or a pending move
signal entered_lobby
signal started  # a game is ready to show
signal closed(reason: String)

const MAX_PLAYERS := 6  # the table has five opponent seats
const AWAY_SECONDS := 25.0  # then the host plays safe moves for a dropped player
const SYNC_SECONDS := 3.0
const SILENT_SECONDS := 8.0
const BOT_NAMES := ["سامي", "ياسين", "كريم", "مريم", "ليلى"]
const ROOM_CLOSED := "الروم تسكّرت."

var game: CoupGame  # set before adding to the tree
var link := SupabaseLink.new()
var code := ""
var my_id := ""
var my_name := ""
var is_host := false
var phase := "lobby"  # or "game"
var extended_cards := false  # host's choice for the next game
var extended_points := false  # host's choice for the next game
var want_duel := false  # a room made from this screen is 1v1
var duel := false  # the room I am in is 1v1
var want_team := false  # a room made from this screen is 1 vs All
var team := false  # the room I am in is 1 vs All
var seats: Array = []  # [{id, name, is_ai}]
var _kicked := {}  # player ids the host removed

var _session := _token(10)  # this run of the app
var _epoch := ""  # the host's run, so clients accept a restarted host
var _seq := 0
var _game_no := 0
var _acks := {}  # session -> last move number handled
var _events: Array = []  # [number, signal, args]: sounds and animations for clients
var _event_no := 0
var _clock := 0.0
var _status := ""
# Host only.
var _sessions := {}  # player id -> session
var _away := {}  # player id -> seconds unseen
var _gone := {}  # player ids who pressed leave
var _cover := 0.0
var _opened_at := 0.0
var _send_now := false
var _save_needed := false
var _saving := false
# Client only.
var _seated := false
var _outbox := {}
var _move_no := 0
var _waited := 0.0
var _resend := 0.0
var _age := 0.0  # seconds since the host was last heard
var _check := 0.0
var _seen_event := 0
var _shape := ""
# Ratings.
var _joined := ""  # match this account has entered
var _reported := ""
var _boosted := ""  # extended points match the server has been told about
var _rank_busy := false
var _rank_wait := 0.0
var _scored := ""  # match whose results are in _deltas
var _deltas := {}  # seat id -> ELO change


static func _token(length: int) -> String:
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var out := ""
	for i in length:
		out += chars[randi() % chars.length()]
	return out


## Two copies on one computer need different identities: run one with --profile=2.
static func _profile_path() -> String:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			return "user://online_%s.cfg" % arg.get_slice("=", 1)
	return "user://online.cfg"


static func last_room() -> String:
	var file := ConfigFile.new()
	file.load(_profile_path())
	return file.get_value("me", "room", "")


func _ready() -> void:
	add_child(link)
	link.joined.connect(_on_joined)
	link.message.connect(_on_message)
	link.presence_changed.connect(_on_presence)
	link.dropped.connect(changed.emit)
	game.changed.connect(_on_game_changed)
	game.blocked.connect(_on_blocked)
	game.challenged.connect(_on_challenged)
	game.targeted.connect(_on_targeted)
	game.resolved.connect(_on_resolved)
	game.action_played.connect(_on_action_played)


# ── Getting in and out ────────────────────────────────────────

## create() and join() return "" on success, or a message to show.
func create(player_name: String) -> String:
	_load_identity(player_name)
	duel = want_duel
	team = want_team
	for attempt in 3:
		var room := _token(6)
		var seat := {"id": my_id, "name": my_name, "is_ai": false}
		var reply: Dictionary = await link.rooms(HTTPClient.METHOD_POST, "", {
			"code": room, "host_id": my_id, "state": "lobby",
			"config": {"gameMode": "1v1" if duel else "1vall" if team else "coup", "lang": "tn", "client": "godot"},
			"word_obj": null, "players": [seat], "starter_player": null,
			"timer_end_at": null, "result": null})
		if reply.ok and not reply.rows.is_empty():
			code = room
			is_host = true
			seats = [seat]
			_enter()
			return ""
	return "خطأ في إنشاء الغرفة — جرب مجدداً"


func join(player_name: String, room: String) -> String:
	_load_identity(player_name)
	var reply: Dictionary = await link.rooms(HTTPClient.METHOD_GET, "?select=*&code=eq." + room.uri_encode())
	if not reply.ok:
		return "خطأ في الانضمام — جرب مجدداً"
	if reply.rows.is_empty():
		return "ما لقيناش الغرفة!"
	var row: Dictionary = reply.rows[0]
	var config: Variant = row.get("config")
	if not config is Dictionary or config.get("client") != "godot":
		return "هذي روم متاع نسخة الويب."
	var players: Array = row.get("players") if row.get("players") is Array else []
	var lowered := my_name.to_lower()
	var known := players.any(func(p): return p.id == my_id or p.name.to_lower() == lowered)
	is_host = row.get("host_id") == my_id
	duel = config.get("gameMode") == "1v1"
	team = config.get("gameMode") == "1vall"
	if is_host:
		_restore(row, players)
	elif row.get("state") != "lobby" and not known:
		return "اللعبة ديجا بدات"
	code = room
	_enter()
	return ""


## The host leaving deletes the room. Closing the app instead keeps it, so both
## host and players can come back with the same code.
func leave() -> void:
	if code == "":
		return
	var room := code
	link.send("closed" if is_host else "bye", {"id": my_id, "session": _session})
	_stop()
	if is_host:
		await link.rooms(HTTPClient.METHOD_DELETE, "?code=eq." + room)


func _enter() -> void:
	_save_identity()
	if is_host:
		_epoch = _session
	_opened_at = Time.get_unix_time_from_system()
	_track()
	if phase == "game":
		started.emit()
	else:
		entered_lobby.emit()


func _track() -> void:
	link.open(code, _session, {"id": my_id, "session": _session, "host": is_host, "at": _opened_at})


func _restore(row: Dictionary, players: Array) -> void:
	seats = players.map(func(p): return {"id": p.id, "name": p.name, "is_ai": p.get("is_ai", false)})
	var saved: Variant = row.get("word_obj")
	if row.get("state") == "coup" and saved is Dictionary and saved.has("game"):
		game.state = saved.game
		extended_points = game.state.get("extended", false)
		_game_no = saved.game_no
		_seq = saved.seq
		_acks = saved.acks
		_event_no = saved.event_no
		phase = "game"


func _stop() -> void:
	code = ""
	link.close()


func _end(reason: String) -> void:
	if code != "":
		_stop()
		closed.emit(reason)


func _load_identity(player_name: String) -> void:
	my_name = player_name
	var file := ConfigFile.new()
	file.load(_profile_path())
	my_id = file.get_value("me", "id", "")
	if my_id == "":
		my_id = "p_" + _token(10)


func _save_identity() -> void:
	var file := ConfigFile.new()
	file.set_value("me", "id", my_id)
	file.set_value("me", "room", code)
	file.save(_profile_path())


# ── Used by the UI ────────────────────────────────────────────

func is_online(id: String) -> bool:
	if id == my_id or id.begins_with("ai_"):
		return true
	return link.has("id", id) and not _gone.has(id)


## Only the host runs timers and bots, and not while it is cut off.
func may_run() -> bool:
	return is_host and code != "" and link.is_joined


func status() -> String:
	if not link.is_joined:
		return "نحاولو نرجعو الاتصال..."
	if not is_host and _age > SILENT_SECONDS:
		return "⏳ نستناو مولى الروم..."
	return ""


func waiting() -> bool:
	return not _outbox.is_empty()


func send(move: Array) -> void:
	if is_host:
		game.apply(my_id, move)
	elif _outbox.is_empty() and link.is_joined:
		_move_no += 1
		_outbox = {"from": my_id, "session": _session, "n": _move_no, "move": move}
		_waited = 0.0
		_resend = 0.0
		changed.emit()


func start_game(bots: int) -> void:
	if not may_run():
		return
	var table := seats.filter(func(s): return not s.is_ai and is_online(s.id))
	for i in clampi(0 if duel else bots, 0, MAX_PLAYERS - table.size()):
		table.append({"id": "ai_%d" % i, "name": BOT_NAMES[i], "is_ai": true})
	if table.size() < (CoupGame.TEAM_MIN if team else 2) or (duel and table.size() != 2):
		return
	seats = table
	_game_no += 1
	_events.clear()
	_away.clear()
	var roles: Array = [] if extended_cards else CoupData.CLASSIC_ROLES
	game.record = true
	if duel:
		game.start_duel(seats, extended_points, roles)
	elif team:
		game.start_team(seats, extended_points, roles)
	else:
		game.start(seats, extended_points, roles)
	# Only games between real people are rated. 1 vs All gives fixed points per
	# teammate, so there a single bot at the table leaves the whole game unrated.
	var humans := table.filter(func(s): return not s.is_ai).size()
	if humans >= 2 and (not team or humans == table.size()):
		game.state["match"] = Account.uuid()
	phase = "game"
	_touch()
	started.emit()


func back_to_lobby() -> void:
	if not is_host:
		return
	seats = seats.filter(func(s): return not s.is_ai)
	phase = "lobby"
	CoupAI.remember(game.state)
	game.close_record()
	game.state = {}
	_events.clear()
	_touch()
	entered_lobby.emit()


# ── Host lobby options ────────────────────────────────────────

func mode() -> String:
	return "1v1" if duel else "1vall" if team else "coup"


func set_mode(next: String) -> void:
	if not is_host or phase != "lobby" or (next == "1v1" and seats.size() > 2):
		return
	duel = next == "1v1"
	team = next == "1vall"
	_touch()
	changed.emit()


func set_extended_points(value: bool) -> void:
	if not is_host or phase != "lobby":
		return
	extended_points = value
	_touch()
	changed.emit()


func kick(id: String) -> void:
	if not is_host or phase != "lobby" or id == my_id:
		return
	_kicked[id] = true
	if _sessions.has(id):
		link.send("reject", {"session": _sessions[id], "reason": "مولى الروم خرّجك."})
	seats = seats.filter(func(s): return s.id != id)
	_touch()
	changed.emit()


# ── Every frame ───────────────────────────────────────────────

func _process(delta: float) -> void:
	if code == "":
		return
	_clock += delta
	_rank(delta)
	if is_host:
		if _send_now or _clock >= SYNC_SECONDS:
			_broadcast()
		if _save_needed and not _saving:
			_persist()
		if phase == "game" and link.presence_ready:
			_cover_absent(delta)
	else:
		_client_process(delta)
	if code != "" and status() != _status:
		_status = status()
		changed.emit()


# ── Ratings ───────────────────────────────────────────────────

## Everyone enters the match; the host reports the result. Failures are retried.
func _rank(delta: float) -> void:
	_rank_wait -= delta
	var match_id: String = game.state.get("match", "") if phase == "game" else ""
	if match_id == "" or _rank_busy or _rank_wait > 0.0:
		return
	var function := ""
	var args := {"p_match": match_id}
	if _joined != match_id:
		function = "koul_join"
		args.merge({"p_seat": my_id, "p_host": is_host, "p_name": my_name})
	elif is_host and game.state.extended and _boosted != match_id:
		function = "koul_extend"  # must land before the result does
	elif is_host and game.state.winner_id != "" and _reported != match_id:
		if game.state.has("team"):  # sides win, so there is no finishing order
			function = "koul_finish_1vall"
			args["p_solo"] = game.solo_id()
			args["p_solo_won"] = game.state.winner_id == game.solo_id()
		else:
			# A 1v1 match is reported once, when it is over, and counts 1.75 times.
			function = "koul_finish_1v1" if game.state.has("duel") else "koul_finish"
			var order: Array = game.state.out_order.duplicate()
			order.append(game.state.winner_id)
			order.reverse()
			args["p_order"] = order.filter(func(id): return not str(id).begins_with("ai_"))
	elif game.state.winner_id != "" and _scored != match_id and (not is_host or _reported == match_id):
		function = "koul_match_ratings"
	else:
		return
	if function != "koul_match_ratings":
		args["p_code"] = Account.code()
	_rank_busy = true
	var reply: Dictionary = await link.call_function(function, args)
	_rank_busy = false
	if not reply.ok:
		_rank_wait = 10.0
	elif function == "koul_join":
		_joined = match_id
	elif function == "koul_extend":
		_boosted = match_id
	elif function.begins_with("koul_finish"):
		_reported = match_id
	elif reply.data is Dictionary and reply.data.done:
		_scored = match_id
		_deltas = {}
		for entry: Dictionary in reply.data.players:
			if entry.delta != null:
				_deltas[entry.seat] = entry.delta
		changed.emit()
	else:
		_rank_wait = 2.0  # the host has not reported yet


## This player's ELO change in the finished match, or null when there is none.
func delta_of(id: String) -> Variant:
	return _deltas.get(id) if game.state.get("match", "") == _scored else null


# ── Host ──────────────────────────────────────────────────────

func _touch() -> void:
	_send_now = true
	_save_needed = true


func _broadcast() -> void:
	_send_now = false
	_clock = 0.0
	_seq += 1
	link.send("sync", {"epoch": _epoch, "seq": _seq, "phase": phase, "seats": seats,
		"game_no": _game_no, "acks": _acks, "events": _events,
		"mode": mode(), "extended": extended_cards, "points": extended_points,
		"game": game.state if phase == "game" else {}})


## One write at a time, so an older state can never land after a newer one.
func _persist() -> void:
	_saving = true
	_save_needed = false
	var saved: Variant = null
	if phase == "game":
		saved = {"seq": _seq, "game_no": _game_no, "acks": _acks, "event_no": _event_no, "game": game.state}
	var reply: Dictionary = await link.rooms(HTTPClient.METHOD_PATCH, "?code=eq." + code,
		{"state": "coup" if phase == "game" else "lobby", "players": seats, "word_obj": saved,
			"config": {"gameMode": mode(), "lang": "tn", "client": "godot"}})
	if code == "":
		return
	if not reply.ok:
		_save_needed = true
		await get_tree().create_timer(2.0).timeout
	elif reply.rows.is_empty():
		_end(ROOM_CLOSED)
	_saving = false


func _on_game_changed() -> void:
	if is_host and phase == "game":
		_touch()


func _record(event: String, args: Array) -> void:
	if not is_host:
		return
	_event_no += 1
	_events.append([_event_no, event, args])
	if _events.size() > 16:
		_events.pop_front()


func _on_blocked() -> void:
	_record("blocked", [])


func _on_challenged() -> void:
	_record("challenged", [])


func _on_targeted() -> void:
	_record("targeted", [])


func _on_resolved(action: String) -> void:
	_record("resolved", [action])


func _on_action_played(role: String, anim: String) -> void:
	_record("action_played", [role, anim])


func _on_presence() -> void:
	# If this room gets a newer host (the app was reopened), the old one steps aside.
	var newer := func(m): return m.get("host", false) and m.session != _session and m.at > _opened_at
	if is_host and link.present().any(newer):
		_end("الروم تحلّت في بلاصة أخرى. (زوز نسخ في نفس الحاسوب: --profile=2)")
		return
	if is_host:
		_send_now = true
	changed.emit()


func _seat(id: String) -> Dictionary:
	for s in seats:
		if s.id == id:
			return s
	return {}


func _welcome(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	var session := str(data.get("session", ""))
	var player_name := str(data.get("name", "")).strip_edges().left(12)
	if id == "" or session == "" or player_name == "":
		return
	if id == my_id:
		link.send("reject", {"session": session, "reason": "نفس اللاعب محلول في بلاصة أخرى."})
		return
	if _kicked.has(id):
		link.send("reject", {"session": session, "reason": "مولى الروم خرّجك."})
		return
	if _seat(id).is_empty():
		var same := seats.filter(func(s): return s.name.to_lower() == player_name.to_lower())
		var reason := ""
		if not same.is_empty():
			# Came back with a new identity: hand over the empty seat with that name.
			if not same[0].is_ai and not is_online(same[0].id):
				link.send("seat", {"session": session, "id": same[0].id})
				return
			reason = "الاسم مستعمل."
		elif phase != "lobby":
			reason = "اللعبة ديجا بدات"
		elif not data.get("points", false):
			reason = "لازمك تحدّث اللعبة باش تدخل."
		elif seats.size() >= (2 if duel else MAX_PLAYERS):
			reason = "الروم معبّية."
		if reason:
			link.send("reject", {"session": session, "reason": reason})
			return
		seats.append({"id": id, "name": player_name, "is_ai": false})
		_save_needed = true
	_sessions[id] = session
	_gone.erase(id)
	_away.erase(id)
	_send_now = true
	changed.emit()


func _take_move(data: Dictionary) -> void:
	var id := str(data.get("from", ""))
	var session := str(data.get("session", ""))
	var seat := _seat(id)
	if phase != "game" or seat.is_empty() or seat.is_ai or id == my_id \
			or _sessions.get(id, session) != session:
		return
	_sessions[id] = session
	var number := int(data.get("n", 0))
	# Clients resend until acknowledged, so the same move must only count once.
	if number > int(_acks.get(session, 0)):
		_acks[session] = number
		var move: Variant = data.get("move")
		if move is Array:
			game.apply(id, move)
		_save_needed = true
	_send_now = true


func _on_bye(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	if _sessions.get(id) != data.get("session"):
		return
	if phase == "lobby":
		seats = seats.filter(func(s): return s.id != id)
	else:
		_gone[id] = true
	_touch()
	changed.emit()


func _cover_absent(delta: float) -> void:
	for s in seats:
		if is_online(s.id):
			_away.erase(s.id)
		else:
			_away[s.id] = _away.get(s.id, 0.0) + delta
	_cover -= delta
	if _cover > 0.0:
		return
	_cover = 1.5
	for s in seats:
		if (_gone.has(s.id) or _away.get(s.id, 0.0) >= AWAY_SECONDS) and game.autoplay(s.id):
			return


# ── Client ────────────────────────────────────────────────────

func _on_joined() -> void:
	if is_host:
		_send_now = true
		_away.clear()
	else:
		_hello()
	changed.emit()


func _hello() -> void:
	_clock = 0.0
	# These flags tell the host what this version of the game knows.
	link.send("hello", {"id": my_id, "name": my_name, "session": _session, "duel": true, "team": true, "points": true})


func _on_message(event: String, data: Dictionary) -> void:
	if is_host:
		match event:
			"hello": _welcome(data)
			"intent": _take_move(data)
			"bye": _on_bye(data)
		return
	match event:
		"sync":
			_apply_sync(data)
		"closed":
			_end(ROOM_CLOSED)
		"reject":
			if data.get("session") == _session:
				_end(str(data.get("reason", "")))
		"seat":
			if data.get("session") == _session:
				my_id = data.id
				_save_identity()
				_track()  # presence carries the id; rejoining also says hello


func _client_process(delta: float) -> void:
	_age += delta
	# Count down for display only; the host decides when time is up.
	if phase == "game" and not game.state.is_empty() and game.state.winner_id == "":
		if not game.state.pending.is_empty():
			game.state.pending.time_left = maxf(0.0, game.state.pending.time_left - delta)
		elif not game.is_busy():
			game.state.turn_time_left = maxf(0.0, game.state.turn_time_left - delta)
		for key in ["pending_estate", "pending_reactive_tax"]:
			var offer: Dictionary = game.state.get(key, {})
			if not offer.is_empty():
				offer.time_left = maxf(0.0, offer.time_left - delta)
		if game.between_rounds():
			game.state.duel.time_left = maxf(0.0, game.state.duel.time_left - delta)
	if waiting():
		_waited += delta
		_resend -= delta
		if _waited > SILENT_SECONDS:
			_outbox = {}
			changed.emit()
		elif _resend <= 0.0:
			_resend = 1.5
			link.send("intent", _outbox)
	if link.is_joined and _clock >= 2.0 and (not _seated or _age > SILENT_SECONDS):
		_hello()
	# A missed "closed" message must not leave us waiting forever.
	_check -= delta
	if _age > SILENT_SECONDS and _check <= 0.0:
		_check = 10.0
		_check_room()


func _check_room() -> void:
	var reply: Dictionary = await link.rooms(HTTPClient.METHOD_GET, "?select=code&code=eq." + code)
	if reply.ok and reply.rows.is_empty():
		_end(ROOM_CLOSED)


func _apply_sync(data: Dictionary) -> void:
	if data.epoch == _epoch and data.seq <= _seq:
		return
	var new_host: bool = data.epoch != _epoch
	_epoch = data.epoch
	_seq = data.seq
	_age = 0.0
	if not data.seats.any(func(s): return s.id == my_id):
		if _seated:
			_end("ما عادش عندك بلاصة في الروم.")
		return
	_seated = true
	seats = data.seats
	if data.has("mode"):
		duel = data.mode == "1v1"
		team = data.mode == "1vall"
		extended_cards = data.extended
		extended_points = data.get("points", false)
	var acked: bool = waiting() and data.acks.get(_session, 0) >= _outbox.n
	if acked:
		_outbox = {}

	# Redraw only when something besides the clocks moved, so buttons stay put.
	var still: Dictionary = data.game.duplicate(true)
	still.erase("turn_time_left")
	if still.has("pending"):
		still.pending.erase("time_left")
	for key in ["pending_estate", "pending_reactive_tax"]:
		still.get(key, {}).erase("time_left")
	still.get("duel", {}).erase("time_left")
	var shape := JSON.stringify([data.phase, data.seats, still, data.get("mode"),
		data.get("extended"), data.get("points")])
	var moved := shape != _shape
	_shape = shape

	if data.phase == "lobby":
		if phase != "lobby":
			phase = "lobby"
			game.state = {}
			entered_lobby.emit()
		if moved or acked:
			changed.emit()
		return
	var new_game: bool = phase != "game" or data.game_no != _game_no
	if new_game or new_host:
		_seen_event = 0 if data.events.is_empty() else data.events.back()[0]
	game.state = data.game
	_game_no = data.game_no
	phase = "game"
	if new_game:
		started.emit()
	for e in data.events:
		if e[0] > _seen_event:
			_seen_event = e[0]
			game.callv("emit_signal", [e[1]] + e[2])  # same sounds and animations as the host
	if moved:
		game.changed.emit()
	if moved or acked:
		changed.emit()
