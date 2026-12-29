extends Control
## Start screen. Pick one of the three game modes, set it up in the panel under
## the cards, then play it against bots or online. Joining by code sits apart,
## because the room decides the mode.

signal chosen(mode: String, player_name: String, bots: int, extended: bool, extended_points: bool)
signal online(mode: String, player_name: String, extended: bool, extended_points: bool)
signal join(player_name: String, extended: bool, extended_points: bool)
signal settings
signal how_to(mode: String, extended: bool, extended_points: bool)
signal cards(extended: bool, extended_points: bool)
signal account(player_name: String)

const SAVE := "user://menu.cfg"
const TeamView := preload("res://scripts/ui/team_view.gd")
const DuelView := preload("res://scripts/ui/duel_view.gd")
const Fx := preload("res://scripts/ui/fx.gd")
const CARD := Vector2(208, 326)
const CARD_Y := 18.0
const LIFT := 10.0  # how far the chosen card rises
const DOCK_Y := 352.0
## Right to left, the way the screen is read. "counts" are the bot numbers on
## offer, saved under "key"; 1v1 always has exactly one opponent.
const MODES := {
	"classic": {"x": 456.0, "name": "الكل ضد الكل", "about": "كل واحد على روحو", "players": "2 حتى 6 لاعبين",
		"color": UIKit.MINT, "key": "bots", "counts": [1, 2, 3, 4, 5]},
	"duel": {"x": 236.0, "name": DuelView.NAME, "about": "راس لراس، أحسن من 3", "players": "زوز لاعبين",
		"color": UIKit.CHECHIA, "key": "", "counts": []},
	"team": {"x": 16.0, "name": TeamView.NAME, "about": "واحد وحدو ضد الفريق", "players": "3 حتى 6 لاعبين",
		"color": TeamView.PLUM, "key": "team_bots", "counts": [2, 3, 4, 5]},
}
## Who stands in each card's doorway, back to front: [role, place, mirrored].
const ART := {
	"classic": [["assassin", Rect2(12, 50, 92, 92), false], ["ambassador", Rect2(104, 50, 92, 92), true],
		["captain", Rect2(6, 106, 100, 100), false], ["contessa", Rect2(102, 106, 100, 100), false],
		["duke", Rect2(44, 82, 120, 124), false]],
	"duel": [["captain", Rect2(2, 86, 120, 120), false], ["assassin", Rect2(86, 86, 120, 120), true]],
	"team": [["speculator", Rect2(36, 18, 136, 136), false], ["duke", Rect2(8, 130, 74, 76), false],
		["captain", Rect2(126, 130, 76, 76), true], ["contessa", Rect2(68, 136, 72, 70), false]],
}

var _settings := {"name": "", "mode": "classic", "bots": 5, "team_bots": 3, "extended": false, "extended_points": false}
var _picked := ""
var _cards := {}  # mode -> {face, shade, arch, art}
var _backdrop: ShaderMaterial
var _dock: Panel
var _notch := Polygon2D.new()  # ties the panel to the chosen card
var _fan := Control.new()  # the little hand of cards on the gallery button


func _ready() -> void:
	size = UIKit.CANVAS
	var file := ConfigFile.new()
	if file.load(SAVE) == OK:
		for key in _settings:
			_settings[key] = file.get_value("menu", key, _settings[key])
	if not MODES.has(_settings.mode):
		_settings.mode = "classic"

	_backdrop = UIKit.tiles(self, MODES[_settings.mode].color)
	_build_side()
	var order := 0
	for mode: String in MODES:
		_build_card(mode, 0.05 + 0.07 * order)
		order += 1
	_dock = UIKit.panel(self, Rect2(16, DOCK_Y, 648, 172))
	_notch.polygon = PackedVector2Array([Vector2(-16, 1), Vector2(0, -13), Vector2(16, 1)])
	_notch.position = Vector2(MODES[_settings.mode].x + CARD.x / 2.0, DOCK_Y)
	add_child(_notch)
	_select(_settings.mode)
	UIKit.enter(_dock, 0.18)


## The logo, my name, joining a room, the cards, and the small buttons.
func _build_side() -> void:
	var logo := TextureRect.new()
	logo.texture = AssetLibrary.ui("logo")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	logo.position = Vector2(684, 6)
	logo.size = Vector2(264, 242)
	var look := Fx.material("logo", {"box": logo.size})
	logo.material = look
	logo.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Haptics.play("select")
			logo.create_tween().tween_method(func(value: float): look.set_shader_parameter("poke", value), 1.0, 0.0, 0.7))
	add_child(logo)
	UIKit.enter(logo, 0.1, Vector2(0, -60))

	var name_box := LineEdit.new()
	name_box.position = Vector2(688, 256)
	name_box.size = Vector2(256, 46)
	name_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_box.placeholder_text = "اكتب اسمك"
	name_box.max_length = 12
	name_box.text = _settings.name
	name_box.text_changed.connect(func(text: String): _settings.name = text)
	name_box.focus_exited.connect(_save)
	add_child(name_box)

	UIKit.button(self, "عندك كود روم؟ ادخل", Rect2(688, 310, 256, 46), UIKit.SIDI_BLUE, func():
		var who: String = _settings.name.strip_edges()
		_leave(func(): join.emit(who, _settings.extended, _settings.extended_points)), 24)

	var gallery := UIKit.button(self, "", Rect2(688, 364, 256, 82), UIKit.WALNUT,
		func(): cards.emit(_settings.extended, _settings.extended_points))
	_fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gallery.add_child(_fan)
	UIKit.heading(UIKit.label(gallery, "الكوارط", Rect2(170, 0, 80, 76), 28, UIKit.BRASS))
	_draw_fan()

	UIKit.button(self, "كيفاش تلعب؟", Rect2(688, 454, 256, 34), UIKit.AMBER,
		func(): how_to.emit(_picked, _settings.extended, _settings.extended_points), 22)
	UIKit.button(self, "حسابي", Rect2(688, 494, 124, 34), UIKit.SLATE,
		func(): account.emit(_settings.name), 20)
	UIKit.button(self, "الإعدادات", Rect2(820, 494, 124, 34), UIKit.SLATE, settings.emit, 20)


## Five faces from the deck in play; with extra cards on they are a random five.
func _draw_fan() -> void:
	for child in _fan.get_children():
		child.hide()
		child.queue_free()
	var roles: Array = CoupData.CLASSIC_ROLES.duplicate()
	if _settings.extended:
		roles = CoupData.ROLE_SLOTS.map(func(slot: Array): return slot.pick_random())
	for i in roles.size():
		var icon := TextureRect.new()
		icon.texture = AssetLibrary.icon(roles[i])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(14 + 27 * i, 13 + absi(i - 2) * 3)
		icon.size = Vector2(46, 52)
		icon.pivot_offset = Vector2(23, 52)
		icon.rotation = (i - 2) * 0.1
		_fan.add_child(icon)


func _build_card(mode: String, delay: float) -> void:
	var info: Dictionary = MODES[mode]
	# the holder makes the entrance, so the card inside is free to rise when chosen
	var holder := Control.new()
	holder.position = Vector2(info.x, CARD_Y)
	holder.size = CARD
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var face := UIKit.button(holder, "", Rect2(Vector2.ZERO, CARD), UIKit.WALNUT, _select.bind(mode))

	var arch := ColorRect.new()
	arch.position = Vector2(8, 8)
	arch.size = Vector2(192, 200)
	arch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arch.material = Fx.material("arch", {"box": arch.size, "tint": info.color})
	face.add_child(arch)
	var art: Array = []
	for part: Array in ART[mode]:
		var actor := SheetPlayer.create(part[0] + "/idle", true, part[1])
		actor.flip_h = part[2]
		face.add_child(actor)
		art.append(actor)
	if mode == "duel":
		UIKit.heading(UIKit.label(face, "VS", Rect2(70, 36, 68, 48), 46, UIKit.BRASS))

	var title := UIKit.heading(UIKit.label(face, info.name, Rect2(4, 212, 200, 46), 38, UIKit.BRASS))
	UIKit.kawkab_size(title, 29)
	UIKit.rtl(UIKit.label(face, info.about, Rect2(4, 258, 200, 30), 22))
	UIKit.rtl(UIKit.label(face, info.players, Rect2(4, 288, 200, 26), 18, UIKit.PARCHMENT.darkened(0.2)))

	var shade := Panel.new()
	shade.size = CARD
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := UIKit.style(Color(UIKit.INK, 0.45), Color.TRANSPARENT, 0, 14)
	dim.shadow_size = 0
	shade.add_theme_stylebox_override("panel", dim)
	face.add_child(shade)
	UIKit.button(face, "؟", Rect2(8, 8, 34, 34), UIKit.SLATE,
		func(): how_to.emit(mode, _settings.extended, _settings.extended_points), 22)

	_cards[mode] = {"face": face, "shade": shade, "arch": arch.material, "art": art}
	UIKit.enter(holder, delay, Vector2(0, 40))


## Only the chosen card rises, lights up and comes alive.
func _select(mode: String) -> void:
	if mode == _picked:
		return
	_picked = mode
	_settings.mode = mode
	var color: Color = MODES[mode].color
	for key: String in _cards:
		var card: Dictionary = _cards[key]
		var on := key == mode
		var face: Button = card.face
		_frame(face, MODES[key].color, on)
		for actor: SheetPlayer in card.art:
			actor.set_process(on)
		(card.arch as ShaderMaterial).set_shader_parameter("lit", 1.0 if on else 0.0)
		var tween := face.create_tween().set_parallel()
		tween.tween_property(face, "position:y", -LIFT if on else 0.0, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(card.shade, "modulate:a", 0.0 if on else 1.0, 0.15)
	var from: Color = _backdrop.get_shader_parameter("tint")
	create_tween().tween_method(func(value: Color): _backdrop.set_shader_parameter("tint", value), from, color, 0.35)
	_notch.color = color.lightened(0.15)
	create_tween().tween_property(_notch, "position:x", float(MODES[mode].x) + CARD.x / 2.0, 0.2) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fill_dock()


func _frame(face: Button, color: Color, on: bool) -> void:
	var box := UIKit.style(UIKit.WALNUT, UIKit.BRASS if on else color.darkened(0.2), 6, 14)
	if on:
		box.set_border_width_all(4)
		box.border_width_bottom = 8
		box.shadow_color = Color(color.lightened(0.25), 0.6)
		box.shadow_size = 14
		box.shadow_offset = Vector2.ZERO
	var hover: StyleBoxFlat = box.duplicate()
	hover.border_color = UIKit.BRASS
	for state in ["normal", "pressed", "hover_pressed"]:
		face.add_theme_stylebox_override(state, box)
	face.add_theme_stylebox_override("hover", hover)


## The set-up for the chosen mode: opponents, extended points, extra cards, and play.
func _fill_dock() -> void:
	for child in _dock.get_children():
		child.hide()
		child.queue_free()
	var info: Dictionary = MODES[_picked]
	var color: Color = info.color
	_dock.add_theme_stylebox_override("panel", UIKit.style(UIKit.WALNUT, color, 2, 12))

	var counts: Array = info.counts
	UIKit.label(_dock, "الخصم" if counts.is_empty() else "عدد البوتات", Rect2(436, 5, 200, 26), 22)
	if counts.is_empty():
		UIKit.panel(_dock, Rect2(436, 34, 200, 42), UIKit.INK)
		UIKit.label(_dock, "لاعب واحد", Rect2(436, 34, 200, 42), 24)
	else:
		_stepper(info.key, counts)
	_points_switch()
	_card_switch()

	# online is the main way to play, so it gets the big button and the shine
	var play := UIKit.button(_dock, "العب اونلاين", Rect2(224, 88, 412, 70), UIKit.SIDI_BLUE, func():
		var mode := _picked
		var who: String = _settings.name.strip_edges()
		_leave(func(): online.emit(mode, who, _settings.extended, _settings.extended_points)), 40)
	play.material = Fx.material("glint")
	UIKit.button(_dock, "ضد بوت" if counts.is_empty() else "ضد البوتات",
		Rect2(12, 88, 200, 70), color, _play_bots, 32)


func _stepper(key: String, values: Array) -> void:
	if _settings[key] not in values:
		_settings[key] = values[-1]
	var shown := UIKit.heading(UIKit.label(_dock, str(_settings[key]), Rect2(486, 34, 100, 42), 36, UIKit.BRASS))
	var move := func(step: int):
		var i := clampi(values.find(_settings[key]) + step, 0, values.size() - 1)
		_settings[key] = values[i]
		shown.text = str(values[i])
	UIKit.button(_dock, "−", Rect2(436, 34, 48, 42), UIKit.EDGE, move.bind(-1), 28)
	UIKit.button(_dock, "+", Rect2(588, 34, 48, 42), UIKit.EDGE, move.bind(1), 28)


## Extended points: dearer coup and assassination, and ELO counts 1.33 times.
func _points_switch() -> void:
	UIKit.label(_dock, "طرح مطوّل", Rect2(224, 5, 200, 26), 22)
	var button := UIKit.button(_dock, "", Rect2(224, 34, 200, 42), UIKit.SLATE, Callable(), 24)
	var draw_state := func():
		var on: bool = _settings.extended_points
		button.text = "إيه ✓" if on else "لا"
		UIKit.paint(button, UIKit.MINT if on else UIKit.SLATE)
	draw_state.call()
	button.pressed.connect(func():
		_settings.extended_points = not _settings.extended_points
		Haptics.play("select")
		draw_state.call())


## Extra cards on: each place in the deck gets one of its family, picked per game.
func _card_switch() -> void:
	UIKit.label(_dock, "كوارط زايدة", Rect2(12, 5, 200, 26), 22)
	var button := UIKit.button(_dock, "", Rect2(12, 34, 200, 42), UIKit.SLATE, Callable(), 24)
	var draw_state := func():
		var on: bool = _settings.extended
		button.text = "إيه ✓" if on else "لا"
		UIKit.paint(button, UIKit.MINT if on else UIKit.SLATE)
	draw_state.call()
	button.pressed.connect(func():
		_settings.extended = not _settings.extended
		Haptics.play("select")
		draw_state.call()
		_draw_fan())


func _play_bots() -> void:
	var mode := _picked
	var key: String = MODES[mode].key
	var bots: int = 1 if key == "" else _settings[key]
	var who: String = _settings.name.strip_edges()
	_leave(func(): chosen.emit(mode, who if who else "إنت", bots, _settings.extended, _settings.extended_points))


func _save() -> void:
	var file := ConfigFile.new()
	for key in _settings:
		file.set_value("menu", key, _settings[key])
	file.save(SAVE)


## Fades out, then goes wherever was asked.
func _leave(then: Callable) -> void:
	_save()
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED  # no double starts
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.tween_callback(func():
		then.call()
		queue_free())
