class_name UIKit
extends RefCounted
## One look for every screen: colours, chunky pressable buttons, panels and labels.

const Fx := preload("res://scripts/ui/fx.gd")
const INK := Color("140c0a")
const WALNUT := Color("2a1a14")
const EDGE := Color("7a543a")
const BRASS := Color("f0b84a")
const PARCHMENT := Color("f4e4c1")
const CHECHIA := Color("b8322a")
const SIDI_BLUE := Color("2a6fb5")
const MINT := Color("37875a")
const AMBER := Color("c9751a")
const SLATE := Color("55606e")
## Sizes are written for Handjet. Kawkab Mono is much wider, so it is scaled down.
const FONT_SCALE := 0.68
## Every screen is laid out on a 960x540 canvas, centred on the display.
const CANVAS := Vector2(960, 540)
const FLOOR := Color8(12, 9, 10)  # the edge colour of the table art

static var margin := Vector2.ZERO  # display left over on each side of the canvas


static func full_screen(node: Control) -> void:
	node.position = -margin
	node.size = CANVAS + margin * 2.0
	if not node.is_in_group("full_screen"):
		node.add_to_group("full_screen")


## Floor colour out to the display's edges, behind a screen's table art.
static func floor_behind(parent: Node, tint := Color.WHITE) -> void:
	var node := ColorRect.new()
	node.color = FLOOR * tint
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_screen(node)
	parent.add_child(node)


## The tiled wall behind the menus, out to the display's edges. Returns its material.
static func tiles(parent: Node, tint: Color) -> ShaderMaterial:
	var node := ColorRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.material = Fx.material("zellige", {"tint": tint})
	full_screen(node)
	parent.add_child(node)
	return node.material


static func px(size: int) -> int:
	return maxi(10, roundi(size * FONT_SCALE)) if Haptics.kawkab else size


## Sets a font size that follows the font chosen in the settings.
static func size_text(node: Control, size: int) -> void:
	node.set_meta("text_size", size)
	if Haptics.kawkab:
		size = node.get_meta("kawkab_size", size)
	node.add_theme_font_size_override("font_size", px(size))


## For text whose box is too tight for Kawkab at its usual size.
static func kawkab_size(node: Control, size: int) -> void:
	node.set_meta("kawkab_size", size)
	size_text(node, node.get_meta("text_size"))


## Marks a title or a character name, which is set in bold.
static func heading(node: Label) -> Label:
	node.theme_type_variation = &"Heading"
	return node


## Sentences are Arabic even when they start with a Latin name.
static func rtl(node: Label) -> Label:
	node.text_direction = Control.TEXT_DIRECTION_RTL
	return node


## Keeps a Latin name (like "3ali") in one piece inside an Arabic sentence.
static func ltr(player_name: String) -> String:
	if player_name == "" or player_name.unicode_at(0) >= 0x590:
		return player_name
	return "\u200E%s\u200E" % player_name


## After a font change: new sizes first, then the boxes a frame later.
static func resize_text(node: Node) -> void:
	if node.has_meta("text_size"):
		size_text(node, node.get_meta("text_size"))
	for child in node.get_children():
		resize_text(child)


static func refit_text(node: Node) -> void:
	if node.has_meta("box"):
		node.size = node.get_meta("box")
	for child in node.get_children():
		refit_text(child)


static func style(fill: Color, border: Color, lip := 2, radius := 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(2)
	box.border_width_bottom = lip
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0, 0, 0, 0.35 * fill.a)
	box.shadow_size = 3
	box.shadow_offset = Vector2(0, 3)
	return box


static func panel(parent: Node, rect: Rect2, fill := WALNUT, border := EDGE) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.add_theme_stylebox_override("panel", style(fill, border))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


static func label(parent: Node, text: String, rect: Rect2, font_size := 22, color := PARCHMENT) -> Label:
	var node := Label.new()
	node.text = text
	size_text(node, font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_outline_color", INK)
	node.add_theme_constant_override("outline_size", 5 if color.get_luminance() > 0.45 else 0)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.position = rect.position
	node.size = rect.size
	if rect.size != Vector2.ZERO:
		node.set_meta("box", rect.size)
	parent.add_child(node)
	return node


static func paint(button: Button, color: Color) -> void:
	var down := style(color.darkened(0.15), color.darkened(0.4), 2)
	down.expand_margin_top = -4  # the face sinks into its lip
	down.content_margin_top = 8
	button.add_theme_stylebox_override("normal", style(color, color.darkened(0.4), 6))
	button.add_theme_stylebox_override("hover", style(color.lightened(0.1), BRASS, 6))
	button.add_theme_stylebox_override("pressed", down)
	button.add_theme_stylebox_override("hover_pressed", down)
	button.add_theme_stylebox_override("disabled", style(Color(color.darkened(0.45), 0.85), Color(INK, 0.6), 4))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func button(parent: Node, text: String, rect: Rect2, color: Color, on_press: Callable, font_size := 22) -> Button:
	var node := Button.new()
	node.text = text
	node.position = rect.position
	node.size = rect.size
	node.set_meta("box", rect.size)
	node.pivot_offset = rect.size / 2
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_text(node, font_size)
	node.add_theme_color_override("font_outline_color", Color(INK, 0.8))
	node.add_theme_constant_override("outline_size", 4)
	paint(node, color)
	if on_press.is_valid():
		node.pressed.connect(on_press)
	juice(node)
	parent.add_child(node)
	return node


## Squash on press, lift on hover, a small buzz under the finger.
static func juice(node: BaseButton) -> void:
	var to := func(amount: float):
		node.pivot_offset = node.size / 2
		node.create_tween().tween_property(node, "scale", Vector2.ONE * amount, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	node.button_down.connect(func():
		Haptics.play("tap")
		to.call(0.94))
	node.button_up.connect(to.bind(1.0))
	node.mouse_entered.connect(func():
		if not node.disabled:
			to.call(1.04))
	node.mouse_exited.connect(to.bind(1.0))


## Slides and fades a control into its place.
static func enter(node: Control, delay := 0.0, from := Vector2(0, 24)) -> void:
	var home := node.position
	node.position = home + from
	node.modulate.a = 0.0
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "position", home, 0.28).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 1.0, 0.16).set_delay(delay)


static func pop(node: Control, amount := 1.25) -> void:
	node.pivot_offset = node.size / 2
	node.scale = Vector2.ONE * amount
	node.create_tween().tween_property(node, "scale", Vector2.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func shake(node: Control) -> void:
	var x := node.position.x
	var tween := node.create_tween()
	for offset in [7.0, -6.0, 4.0, -2.0, 0.0]:
		tween.tween_property(node, "position:x", x + offset, 0.04)
