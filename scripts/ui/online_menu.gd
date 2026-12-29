extends Control
## Online screen: make or join a room, then wait in the lobby.

signal back
signal settings
signal invite
signal leaderboard

const TeamView := preload("res://scripts/ui/team_view.gd")
const GOLD := Color("ffc94a")
const CREAM := Color("f3e3c0")
const PANEL := Color("2a1d18")
const EDGE := Color("6b4a36")
const GREEN := Color("3a9a63")
const BLUE := Color("2f7fd1")

var session: OnlineSession
var player_name := ""
var seconds := 60.0
var message := ""
var invite_room := ""  # set when I accepted an invite
var joining := false  # ask for a code, rather than make a room
var _code := ""
var _bots := 0
var _busy := false


func _ready() -> void:
	size = Vector2(960, 540)
	_code = invite_room if invite_room else OnlineSession.last_room()
	session.changed.connect(_draw_menu)
	_draw_menu()
	if invite_room:
		_enter(false)


func _draw_menu() -> void:
	for child in get_children():
		child.queue_free()
	var tint := _mode_color()
	UIKit.tiles(self, tint)
	var panel := Panel.new()
	panel.position = Vector2(230, 20)
	panel.size = Vector2(500, 500)
	panel.add_theme_stylebox_override("panel", _style(PANEL, tint))
	add_child(panel)
	_button("الإعدادات", Rect2(820, 12, 128, 38), UIKit.SLATE, settings.emit)
	UIKit.button(self, "Leaderboard", Rect2(820, 58, 128, 38), UIKit.AMBER, leaderboard.emit, 18)
	if session.code == "":
		_draw_entry()
	else:
		_draw_options()
		_draw_lobby()


## The colour of the mode, as on the start menu; blue until a code's room is known.
func _mode_color() -> Color:
	var in_room := session.code != ""
	if not in_room and joining:
		return UIKit.SIDI_BLUE
	if session.team if in_room else session.want_team:
		return TeamView.PLUM
	if session.duel if in_room else session.want_duel:
		return UIKit.CHECHIA
	return UIKit.MINT


func _draw_entry() -> void:
	var title := "ادخل روم"
	if not joining:
		var mode := "الكل ضد الكل"
		if session.want_team:
			mode = TeamView.NAME
		elif session.want_duel:
			mode = "\u200E1v1\u200E"
		title = "%s اونلاين" % mode
	UIKit.rtl(UIKit.heading(_label(title, 40, 52, GOLD)))
	var name_box := _field(player_name, "اسمك", 124, 12)
	name_box.text_changed.connect(func(text: String): player_name = text)
	if joining:
		var code_box := _field(_code, "كود الغرفة", 190, 6)
		code_box.text_changed.connect(func(text: String): _code = text)
		_button("ادخل", Rect2(330, 262, 300, 72), BLUE, _enter.bind(false)).disabled = _busy
	else:
		_button("اعمل روم", Rect2(330, 200, 300, 96), GREEN, _enter.bind(true)).disabled = _busy
		var to_join := func():
			joining = true
			message = ""
			_draw_menu()
		_button("عندي كود روم", Rect2(380, 312, 200, 40), BLUE, to_join).disabled = _busy
	_label("استنّى..." if _busy else message, 366, 56, CREAM)
	_button("ارجع", Rect2(380, 440, 200, 56), EDGE, back.emit).disabled = _busy


func _draw_lobby() -> void:
	UIKit.heading(_label(session.code, 30, 56, GOLD))
	var copy := _button("انسخ", Rect2(620, 36, 90, 44), EDGE, Callable())
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(session.code)
		copy.text = "تنسخ ✓"
		Haptics.play("select"))
	_button("انفيتي", Rect2(250, 36, 90, 44), BLUE, invite.emit)
	var y := 100.0
	for s in session.seats:
		var note := "" if session.is_online(s.id) else "  (مقطوع)"
		UIKit.rtl(UIKit.heading(_label(UIKit.ltr(s.name) + note, y, 32, GOLD if s.id == session.my_id else CREAM)))
		if session.is_host and s.id != session.my_id:
			_button("✕", Rect2(250, y + 2, 44, 30), EDGE, session.kick.bind(s.id))
		y += 34
	if session.seats.is_empty():
		_label("نحاولو ندخلو...", y, 32, CREAM)
	UIKit.rtl(_label(session.status(), 310, 30, CREAM))
	if session.duel:
		_draw_duel_lobby()
		return
	if session.team:
		_draw_team_lobby()
		return
	if session.is_host:
		var humans := session.seats.filter(func(s): return session.is_online(s.id)).size()
		_bots = clampi(_bots, 0, OnlineSession.MAX_PLAYERS - humans)
		_label("بوتات: %d" % _bots, 350, 44, CREAM)
		for step in [-1, 1]:
			_button("−" if step < 0 else "+", Rect2(350 if step < 0 else 554, 350, 56, 44), EDGE, func():
				_bots += step
				_draw_menu())
		_cards_switch()
		var start := _button("انافا", Rect2(280, 406, 270, 64), GREEN, func(): session.start_game(_bots, seconds))
		start.disabled = humans + _bots < 2 or not session.may_run()
		_button("سكّر الروم", Rect2(564, 406, 130, 64), EDGE, back.emit)
	else:
		_label("⏳ نستناو مولى الروم...", 360, 40, CREAM)
		_button("اخرج", Rect2(380, 420, 200, 56), EDGE, back.emit)


## Left column: the mode and turn time. The host taps to change, guests read.
func _draw_options() -> void:
	if session.turn_seconds == 0.0:
		session.turn_seconds = seconds
	seconds = session.turn_seconds
	var y := 100.0
	for entry in [["coup", "الكل ضد الكل", UIKit.MINT], ["1v1", "\u200E1v1\u200E", UIKit.CHECHIA],
			["1vall", TeamView.NAME, TeamView.PLUM]]:
		var picked: bool = session.mode() == entry[0]
		var button := _button(entry[1], Rect2(30, y, 180, 50), entry[2] if picked else UIKit.SLATE,
			session.set_mode.bind(entry[0]))
		button.disabled = not session.is_host or (entry[0] == "1v1" and session.seats.size() > 2)
		y += 58
	var next := 30.0 if seconds >= 90.0 else seconds + 30.0
	_button("الدور: %d ثانية" % int(seconds), Rect2(30, y + 16, 180, 44), EDGE,
		session.set_turn_seconds.bind(next)).disabled = not session.is_host


## Host only: each place in the deck gets a random card of its family.
func _cards_switch() -> void:
	var on := session.extended_cards
	_button("كوارط زايدة: %s" % ("إيه ✓" if on else "لا"), Rect2(280, 474, 414, 40), GREEN if on else UIKit.SLATE, func():
		session.extended_cards = not session.extended_cards
		_draw_menu())


## Two players only: no bots.
func _draw_duel_lobby() -> void:
	UIKit.rtl(UIKit.heading(_label("\u200E1v1\u200E: أحسن من 3 جولات", 200, 44, GOLD)))
	if not session.is_host:
		_label("⏳ نستناو مولى الروم...", 360, 40, CREAM)
		_button("اخرج", Rect2(380, 420, 200, 56), EDGE, back.emit)
		return
	var humans := session.seats.filter(func(s): return session.is_online(s.id)).size()
	if humans < 2:
		_label("نستناو الخصم...", 350, 44, CREAM)
	var start := _button("انافا", Rect2(280, 406, 270, 64), GREEN, func(): session.start_game(0, seconds))
	start.disabled = humans != 2 or not session.may_run()
	_button("سكّر الروم", Rect2(564, 406, 130, 64), EDGE, back.emit)
	_cards_switch()


## 3 to 6 players, bots allowed. Who plays alone is drawn when the game starts.
func _draw_team_lobby() -> void:
	if not session.is_host:
		UIKit.rtl(UIKit.heading(_label("%s: الوحيد بالقرعة" % TeamView.NAME, 462, 30, GOLD)))
		_label("⏳ نستناو مولى الروم...", 360, 40, CREAM)
		_button("اخرج", Rect2(380, 410, 200, 50), EDGE, back.emit)
		return
	var humans := session.seats.filter(func(s): return session.is_online(s.id)).size()
	_bots = clampi(_bots, 0, OnlineSession.MAX_PLAYERS - humans)
	_label("بوتات: %d" % _bots, 342, 44, CREAM)
	for step in [-1, 1]:
		_button("−" if step < 0 else "+", Rect2(350 if step < 0 else 554, 342, 56, 44), EDGE, func():
			_bots += step
			_draw_menu())
	var enough := humans + _bots >= CoupGame.TEAM_MIN
	var note := "لازم 3 لاعبين على الأقل"
	if enough:
		note = "مع بوتات الـELO ما يتحسبش" if _bots > 0 or humans < 2 else "طرح بالـELO"
	UIKit.rtl(_label("%s: %s" % [TeamView.NAME, note], 449, 24, GOLD))
	var start := _button("انافا", Rect2(280, 390, 270, 58), GREEN, func(): session.start_game(_bots, seconds))
	start.disabled = not enough or not session.may_run()
	_button("سكّر الروم", Rect2(564, 390, 130, 58), EDGE, back.emit)
	_cards_switch()


func _enter(make: bool) -> void:
	player_name = player_name.strip_edges()
	_code = _code.strip_edges().to_upper()
	if player_name == "":
		message = "لازم تحط اسمك!"
	elif not make and _code.length() < 4:
		message = "أدخل كود الغرفة!"
	else:
		_busy = true
		_draw_menu()
		if make:
			message = await session.create(player_name)
		else:
			message = await session.join(player_name, _code)
		_busy = false
	if not is_queued_for_deletion():
		_draw_menu()


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	return UIKit.style(fill, border, 2, 10)


func _label(text: String, y: float, height: float, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	UIKit.size_text(label, int(minf(height * 0.75, 40.0)))
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2(230, y)
	label.size = Vector2(500, height)
	label.set_meta("box", label.size)
	add_child(label)
	return label


func _field(text: String, hint: String, y: float, max_length: int) -> LineEdit:
	var box := LineEdit.new()
	box.position = Vector2(330, y)
	box.size = Vector2(300, 52)
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.placeholder_text = hint
	box.max_length = max_length
	box.text = text
	add_child(box)
	return box


func _button(text: String, rect: Rect2, color: Color, on_press: Callable) -> Button:
	return UIKit.button(self, text, rect, color, on_press)
