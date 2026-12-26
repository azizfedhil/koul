class_name HandCard
extends Control
## One of my cards. It can flip, lift, pulse and hide its face from neighbours.

const SIZE := Vector2(144, 172)
const HOLD := 0.18  # seconds before a press on a hidden card becomes a peek

const Fx := preload("res://scripts/ui/fx.gd")

signal tapped
signal peek(on: bool)

var role := ""
var lost := false
var covered := false
var _shown := ""  # what is drawn now
var _face := Control.new()
var _glow: Panel
var _choosing := false
var _selected := false
var _down := -1.0  # how long the press has lasted, -1 when not pressed
var _peeked := false
var _burn := false  # the card was just lost and has not burnt yet
var _hovered := false
var _tilt := Vector2.ZERO
var _lean := Fx.material("tilt")


func _init() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_glow = UIKit.panel(self, Rect2(-6, -6, SIZE.x + 12, SIZE.y + 12), Color.TRANSPARENT, Color("ff5a48"))
	_glow.hide()
	_face.size = SIZE
	_face.pivot_offset = SIZE / 2
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	_face.material = _lean
	mouse_entered.connect(func(): _hovered = true)
	mouse_exited.connect(func(): _hovered = false)
	mouse_entered.connect(_lift.bind(-14.0))
	mouse_exited.connect(_lift.bind(0.0))


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_down = 0.0
		_peeked = false
	elif _down >= 0.0:
		var was_peek := _peeked
		_release()
		if not was_peek:
			tapped.emit()


## Leaving the app mid-peek must not leave the cards showing.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release()


func _release() -> void:
	_down = -1.0
	if _peeked:
		_peeked = false
		peek.emit(false)


func _lift(to: float) -> void:
	if not _selected:
		_face.create_tween().tween_property(_face, "position:y", to, 0.15).set_trans(Tween.TRANS_SINE)


func update(new_role: String, is_lost: bool, choosing: bool, selected: bool, hidden_face: bool) -> void:
	_choosing = choosing and not is_lost
	_glow.visible = _choosing
	if selected != _selected:
		_selected = selected
		_face.create_tween().tween_property(_face, "position:y", -18.0 if selected else 0.0, 0.15)
		_glow.position.y = -24.0 if selected else -6.0
	covered = hidden_face
	var changed := new_role != role
	var look := "back" if covered and not is_lost else "%s/%s" % [new_role, is_lost]
	if look == _shown and not changed:
		return
	var first := role == ""
	_burn = is_lost and not lost and not first
	role = new_role
	lost = is_lost
	_shown = look
	if first:
		_build()
		return
	var tween := _face.create_tween()
	tween.tween_property(_face, "scale:x", 0.0, 0.12)
	tween.tween_callback(_build)
	tween.tween_property(_face, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build() -> void:
	for child in _face.get_children():
		child.hide()
		child.queue_free()
	_face.modulate = Color.WHITE
	if _shown == "back":
		UIKit.panel(_face, Rect2(Vector2.ZERO, SIZE), Color("641f1a"), UIKit.EDGE)
		UIKit.panel(_face, Rect2(10, 10, 124, 152), Color.TRANSPARENT, UIKit.BRASS)
		var title := UIKit.heading(UIKit.label(_face, "كول\nوبوّع", Rect2(0, 30, SIZE.x, 84), 40, UIKit.BRASS))
		UIKit.kawkab_size(title, 34)
		UIKit.label(_face, "شدّ باش تشوف", Rect2(0, 126, SIZE.x, 28), 18)
		Fx.share(_face)
		return
	UIKit.panel(_face, Rect2(Vector2.ZERO, SIZE), UIKit.PARCHMENT, UIKit.EDGE)
	UIKit.panel(_face, Rect2(8, 8, 128, 128), Color("10222c"), UIKit.BRASS)
	_face.add_child(SheetPlayer.create(role + "/idle", true, Rect2(8, 8, 128, 128)))
	UIKit.heading(UIKit.label(_face, CoupData.CARDS[role].name, Rect2(0, 138, SIZE.x, 30), 22, UIKit.WALNUT))
	if lost:
		var faded := Color(0.45, 0.4, 0.4)
		if not _burn:
			_face.modulate = faded
		var stamp := UIKit.heading(UIKit.label(_face, "طاحت", Rect2(12, 52, 120, 48), 40, Color("ff6a55")))
		stamp.pivot_offset = Vector2(60, 24)
		stamp.rotation = -0.25
	Fx.share(_face)
	if _burn:
		_burn = false
		Fx.once(_face, Rect2(Vector2.ZERO, SIZE), "burn", 1.2, {"box": SIZE})
		_face.create_tween().tween_property(_face, "modulate", Color(0.45, 0.4, 0.4), 0.4).set_delay(0.8)


func _process(delta: float) -> void:
	# lean toward the pointer while hovered or held; a finger leaves no hover behind
	var aim := Vector2.ZERO
	if not lost and (_down >= 0.0 or (_hovered and not DisplayServer.is_touchscreen_available())):
		aim = ((get_local_mouse_position() - SIZE / 2) / (SIZE / 2)).clamp(-Vector2.ONE, Vector2.ONE)
	_tilt = _tilt.lerp(aim, minf(1.0, delta * 12.0))
	if _tilt.length() < 0.01:
		_tilt = Vector2.ZERO
	_lean.set_shader_parameter("tilt", _tilt)
	_lean.set_shader_parameter("centre", _face.get_global_transform() * (SIZE / 2))
	if _down >= 0.0:
		_down += delta
		if covered and not lost and not _peeked and _down >= HOLD:
			_peeked = true
			Haptics.play("tap")
			peek.emit(true)
	if _choosing:
		_glow.modulate.a = 1.0 if _selected else 0.55 + 0.45 * sin(Time.get_ticks_msec() / 120.0)
