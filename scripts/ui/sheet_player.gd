class_name SheetPlayer
extends TextureRect
## Plays one AssetLibrary animation. Falls back to the portrait, gently pulsing.

signal finished

var _atlas: AtlasTexture
var _columns := 1
var _count := 1
var _fps := 6.0
var _loop := true
var _time := 0.0


static func create(key: String, loop: bool, box: Rect2) -> SheetPlayer:
	var node := SheetPlayer.new()
	node.position = box.position
	node.size = box.size
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node._loop = loop
	var info: Array = AssetLibrary.ANIMS.get(key, [1, 1, 6.0])
	var sheet := AssetLibrary.sheet(key)
	if sheet:
		node._columns = info[0]
		node._count = info[0] * info[1]
		node._fps = info[2]
		node._atlas = AtlasTexture.new()
		node._atlas.atlas = sheet
		node._atlas.filter_clip = true  # no bleed from the neighbouring frame
		node._atlas.region = Rect2(Vector2.ZERO, sheet.get_size() / Vector2(info[0], info[1]))
		node.texture = node._atlas
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		node.texture = AssetLibrary.portrait(key.get_slice("/", 0))
		node._count = 0
	return node


func _process(delta: float) -> void:
	_time += delta
	if _count == 0:
		modulate.a = 0.85 + 0.15 * sin(_time * 6.0)
		if not _loop and _time > 1.2:
			_done()
		return
	# Loops follow the global clock so a UI redraw does not restart them.
	var frame := int((Time.get_ticks_msec() / 1000.0 if _loop else _time) * _fps)
	if not _loop and frame >= _count:
		_done()
		return
	var cell := _atlas.region.size
	_atlas.region.position = Vector2(frame % _count % _columns, frame % _count / _columns) * cell


func _done() -> void:
	set_process(false)
	finished.emit()
