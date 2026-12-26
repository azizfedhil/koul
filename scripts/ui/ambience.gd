extends ColorRect
## The lamp over the table (with its spotlight), plus the steam and claim shimmer.

const Fx := preload("res://scripts/ui/fx.gd")
const CENTRE := Vector2(480, 270)
const GLASSES := [Vector2(273, 366), Vector2(770, 331)]  # the tea in table_clean.png

var _spot := CENTRE
var _goal := CENTRE
var _focus := 0.0
var _focus_goal := 0.0


func _init() -> void:
	size = Vector2(960, 540)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = Fx.material("lamp")


func aim(at: Vector2, focus := 1.0) -> void:
	_goal = at
	_focus_goal = focus


func _process(delta: float) -> void:
	var step := minf(1.0, delta * 5.0)
	_spot = _spot.lerp(_goal, step)
	_focus = lerpf(_focus, _focus_goal, step)
	(material as ShaderMaterial).set_shader_parameter("spot", _spot)
	(material as ShaderMaterial).set_shader_parameter("focus", _focus)


static func _patch(parent: Node, rect: Rect2, shader: String, params := {}) -> ColorRect:
	var node := ColorRect.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.material = Fx.material(shader, params)
	parent.add_child(node)
	return node


static func steam(parent: Node) -> void:
	for glass: Vector2 in GLASSES:
		_patch(parent, Rect2(glass - Vector2(21, 64), Vector2(42, 66)), "steam")


static func aura(parent: Node, card: Rect2) -> void:
	var rect := card.grow(16)
	_patch(parent, rect, "aura", {"box": rect.size})
