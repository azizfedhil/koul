extends RefCounted
## Small helpers for the shaders in assets/shaders.


static func material(shader: String, params := {}) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = load("res://assets/shaders/%s.gdshader" % shader)
	for key in params:
		look.set_shader_parameter(key, params[key])
	return look


## Runs a shader's "progress" from 0 to 1 over a rectangle, then removes it.
static func once(parent: Node, rect: Rect2, shader: String, time: float, params := {}) -> ColorRect:
	var node := ColorRect.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.material = material(shader, params)
	parent.add_child(node)
	var tween := animate(node, time)
	tween.tween_callback(node.queue_free)
	return node


static func animate(node: CanvasItem, time: float) -> Tween:
	var tween := node.create_tween()
	var look: ShaderMaterial = node.material
	tween.tween_method(func(value: float): look.set_shader_parameter("progress", value), 0.0, 1.0, time)
	return tween


## Makes everything under a node draw with that node's material.
static func share(root: Node) -> void:
	for child in root.get_children():
		if child is CanvasItem and child.material == null:
			child.use_parent_material = true
		share(child)
