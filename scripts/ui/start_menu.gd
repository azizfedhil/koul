extends Control
## Start screen: your name, table size, turn timer and a peek at the five roles.

signal chosen(player_name: String, bots: int, seconds: float, extended: bool)
signal online(player_name: String, seconds: float, extended: bool)
signal settings
signal how_to(extended: bool)
signal details(role: String)
signal account(player_name: String)

const SAVE := "user://menu.cfg"
const GOLD := Color("ffc94a")
const CREAM := Color("f3e3c0")
const PANEL := Color("2a1d18")
const EDGE := Color("6b4a36")
const GREEN := Color("3a9a63")
const ROLES := ["duke", "assassin", "captain", "contessa", "ambassador"]

var _settings := {"name": "", "bots": 5, "seconds": 60, "extended": false}
var _gallery := Control.new()  # the cards along the bottom
var _help: Label
var _full: Button  # desktop only


func _ready() -> void:
	size = Vector2(960, 540)
	var file := ConfigFile.new()
	if file.load(SAVE) == OK:
		for key in _settings:
			_settings[key] = file.get_value("menu", key, _settings[key])

	UIKit.floor_behind(self, Color(0.5, 0.5, 0.5))
	var background := TextureRect.new()
	background.texture = AssetLibrary.table()
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.size = size
	background.modulate = Color(0.5, 0.5, 0.5)
	add_child(background)

	var logo := TextureRect.new()
	logo.texture = AssetLibrary.ui("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	logo.position = Vector2(540, -300)
	logo.size = Vector2(380, 288)
	add_child(logo)
	logo.pivot_offset = logo.size / 2
	var intro := logo.create_tween()
	intro.tween_property(logo, "position:y", 14.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	intro.tween_callback(func():
		var bob := logo.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		bob.tween_property(logo, "position:y", 22.0, 1.8)
		bob.tween_property(logo, "position:y", 14.0, 1.8))

	var panel := Panel.new()
	panel.position = Vector2(60, 24)
	panel.size = Vector2(440, 318)
	panel.add_theme_stylebox_override("panel", _style(PANEL, EDGE))
	add_child(panel)

	_label(panel, "اسمك", Rect2(280, 12, 130, 48), 26, CREAM)
	var name_box := LineEdit.new()
	name_box.position = Vector2(32, 12)
	name_box.size = Vector2(230, 48)
	name_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_box.placeholder_text = "إنت"
	name_box.max_length = 12
	name_box.text = _settings.name
	name_box.text_changed.connect(func(text: String): _settings.name = text)
	panel.add_child(name_box)
	_stepper(panel, "الخصوم", "bots", [1, 2, 3, 4, 5], 66)
	_stepper(panel, "وقت الدور", "seconds", [30, 60, 90], 120)
	_card_switch(panel, 174)
	UIKit.size_text(_button(panel, "انافا", Rect2(32, 236, 232, 68), GREEN, _start.bind(false)), 40)
	UIKit.size_text(_button(panel, "اونلاين", Rect2(276, 236, 132, 68), Color("2f7fd1"), _start.bind(true)), 30)

	UIKit.enter(panel, 0.05, Vector2(-60, 0))
	var desktop := OS.has_feature("pc")
	UIKit.button(self, "حسابي", Rect2(856, 8, 96, 34), UIKit.SLATE, func(): account.emit(_settings.name), 20)
	UIKit.button(self, "الإعدادات", Rect2(528, 310, 120, 38) if desktop else Rect2(562, 310, 150, 38),
		UIKit.SLATE, settings.emit, 22)
	UIKit.button(self, "كيفاش تلعب؟", Rect2(792, 310, 142, 38) if desktop else Rect2(724, 310, 176, 38),
		UIKit.AMBER, func(): how_to.emit(_settings.extended), 22)
	if desktop:
		_full = UIKit.button(self, "", Rect2(658, 310, 124, 38), UIKit.MINT, func():
			Haptics.fullscreen = not Haptics.fullscreen
			Haptics.save_prefs()
			Haptics.apply_window(), 20)

	_help = _label(self, "", Rect2(20, 494, 920, 44), 18, CREAM)
	_gallery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gallery)
	_draw_gallery()


## Follows the setting, which F11 and the settings window can change too.
func _process(_delta: float) -> void:
	if _full:
		_full.text = "صغّر الشاشة" if Haptics.fullscreen else "شاشة كاملة"


## Extra cards on: each place in the deck gets one of its column, picked per game.
func _card_switch(panel: Control, y: float) -> void:
	_label(panel, "كوارط زايدة", Rect2(280, y, 130, 48), 24, CREAM)
	var button := _button(panel, "", Rect2(32, y, 230, 48), EDGE, Callable())
	var draw_state := func():
		var on: bool = _settings.extended
		button.text = "إيه ✓" if on else "لا"
		UIKit.paint(button, GREEN if on else UIKit.SLATE)
	draw_state.call()
	button.pressed.connect(func():
		_settings.extended = not _settings.extended
		Haptics.play("select")
		draw_state.call()
		_draw_gallery())


func _draw_gallery() -> void:
	for child in _gallery.get_children():
		child.hide()
		child.queue_free()
	if _settings.extended:
		_help.text = "كل طرح فيه 5 كوارط: وحدة من كل مجموعة. اسحب باش تشوف الكل، وانزل على كارتة باش تعرفها"
		_draw_all_cards()
		return
	_help.text = "انزل على كارتة باش تعرف شنوة تعمل"
	for i in ROLES.size():
		var card := _role_card(_gallery, ROLES[i])
		card.position = Vector2(112 + 150 * i, 354)
		# Cards are dealt in one after another.
		card.modulate.a = 0.0
		var tween := card.create_tween()
		tween.tween_interval(0.25 + 0.08 * i)
		tween.tween_property(card, "modulate:a", 1.0, 0.2)
		tween.parallel().tween_property(card, "position:y", 354.0, 0.3).from(420.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Every card at full size in a sideways strip, grouped by the place it can fill.
func _draw_all_cards() -> void:
	var scroll := ScrollContainer.new()
	scroll.layout_direction = Control.LAYOUT_DIRECTION_LTR
	scroll.position = Vector2(75, 350)
	scroll.size = Vector2(810, 152)  # cuts a card in half, so it reads as scrollable
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12  # a small wobble is still a tap
	var bar := scroll.get_h_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UIKit.style(Color(UIKit.INK, 0.8), Color.TRANSPARENT, 0, 4))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UIKit.style(UIKit.EDGE, UIKit.BRASS, 2, 4))
	_gallery.add_child(scroll)
	var pad := MarginContainer.new()
	for side in ["left", "top", "right"]:
		pad.add_theme_constant_override("margin_" + side, 4)
	scroll.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	pad.add_child(row)
	for slot: Array in CoupData.ROLE_SLOTS:
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 8)
		row.add_child(group)
		for role: String in slot:
			var card := _role_card(group, role)
			card.custom_minimum_size = card.size
			card.mouse_filter = Control.MOUSE_FILTER_PASS  # so a finger can drag the strip


func _explain(role: String) -> void:
	Haptics.play("select")
	if _settings.extended:  # these need more room than the line at the bottom
		details.emit(role)
		return
	var data: Dictionary = CoupData.CARDS[role]
	_help.text = "%s: %s\n%s" % [data.name, data.attack, data.defense]


func _role_card(parent: Control, role: String) -> Button:
	var card := _button(parent, "", Rect2(0, 0, 136, 136), PANEL, _explain.bind(role))
	card.add_child(SheetPlayer.create(role + "/idle", true, Rect2(14, 4, 108, 104)))
	UIKit.heading(_label(card, CoupData.CARDS[role].name, Rect2(0, 106, 136, 28), 20, GOLD))
	return card


func _stepper(panel: Control, title: String, key: String, values: Array, y: float) -> void:
	_label(panel, title, Rect2(280, y, 130, 48), 26, CREAM)
	var shown := UIKit.heading(_label(panel, str(_settings[key]), Rect2(96, y, 102, 48), 34, GOLD))
	for step in [-1, 1]:
		_button(panel, "−" if step < 0 else "+", Rect2(32 if step < 0 else 206, y, 56, 48), EDGE, func():
			var i := clampi(values.find(_settings[key]) + step, 0, values.size() - 1)
			_settings[key] = values[i]
			shown.text = str(values[i]))


func _start(over_network: bool) -> void:
	var file := ConfigFile.new()
	for key in _settings:
		file.set_value("menu", key, _settings[key])
	file.save(SAVE)
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED  # no double starts
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func():
		var player_name: String = _settings.name.strip_edges()
		if over_network:
			online.emit(player_name, float(_settings.seconds), _settings.extended)
		else:
			chosen.emit(player_name if player_name else "إنت", _settings.bots, float(_settings.seconds), _settings.extended)
		queue_free())


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	return UIKit.style(fill, border, 2, 10)


func _label(parent: Control, text: String, rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	UIKit.size_text(label, font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = rect.position
	label.size = rect.size
	label.set_meta("box", rect.size)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, rect: Rect2, color: Color, on_press: Callable) -> Button:
	return UIKit.button(parent, text, rect, color, on_press)
