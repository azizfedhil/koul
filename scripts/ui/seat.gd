class_name Seat
extends Node2D
## One opponent at the table: silhouette, two cards and the hands holding them.
## Drawn facing down the screen and rotated for the side seats.
## The node's position is the middle of the two cards.

const Fx := preload("res://scripts/ui/fx.gd")
const PIXEL := 3.0  # screen pixels per art pixel
const ANCHOR := Vector2(36, 37.5)  # the cards' middle in silhouette.png and hands.png
const SHADOW := Color(0, 0, 0, 0.35)
const ICON := 39.0  # width of a lost card's icon, in screen pixels
const FADED := Color(0.62, 0.54, 0.54)  # a lost card is dimmed, like mine in the hand

var _body: Sprite2D
var _hands: Sprite2D
var _cards: Array = []
var _card_shadows: Array = []
var _lost: Array = [false, false]
var _phase := randf() * TAU
var _out := false
var _targeted := false


static func create(at: Vector2, angle: float) -> Seat:
	var seat := Seat.new()
	seat.position = at
	seat.rotation = angle
	seat.scale = Vector2(PIXEL, PIXEL)
	seat._build()
	return seat


func _build() -> void:
	# Shadows always fall down and to the right, however the seat is turned.
	var fall := Vector2(1.3, 1.3).rotated(-rotation)
	_add(AssetLibrary.ui("silhouette"), -ANCHOR + fall, false).modulate = SHADOW
	_body = _add(AssetLibrary.ui("silhouette"), -ANCHOR, false)
	for x in [-5.0, 5.0]:
		var shadow := _add(AssetLibrary.ui("card_back"), Vector2(x, 0) + fall, true)
		shadow.modulate = SHADOW
		_card_shadows.append(shadow)
	for x in [-5.0, 5.0]:
		_cards.append(_add(AssetLibrary.ui("card_back"), Vector2(x, 0), true))
	_hands = _add(AssetLibrary.ui("hands"), -ANCHOR, false)


func _add(texture: Texture2D, at: Vector2, centered: bool) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = centered
	sprite.position = at
	add_child(sprite)
	return sprite


## A slow breath, so nobody at the table looks frozen.
func _process(_delta: float) -> void:
	if _hands.visible:
		var breath := roundf(sin(Time.get_ticks_msec() / 700.0 + _phase))
		_body.position = -ANCHOR + Vector2(0, breath * 0.34)


## Turns newly lost cards into their role icons. Returns true if any card flipped.
func show_hand(hand: Array) -> bool:
	var flipped := false
	for i in mini(hand.size(), _cards.size()):
		if hand[i].lost and not _lost[i]:
			_lost[i] = true
			flipped = true
			var card: Sprite2D = _cards[i]
			card.material = Fx.material("dissolve")
			_card_shadows[i].create_tween().tween_property(_card_shadows[i], "modulate:a", 0.0, 0.6)
			var tween := Fx.animate(card, 0.6)
			tween.tween_callback(_expose.bind(i, hand[i].type))
	if false not in _lost:
		_hands.hide()
		_body.modulate = Color(1, 1, 1, 0.45)
		if not _out:
			_out = true
			_body.material = null
			for part: CanvasItem in get_children():
				if part.material == null:  # a card still crumbling keeps its own
					part.material = Fx.material("grey")
	return flipped


func set_target(on: bool) -> void:
	if _out or on == _targeted:
		return
	_targeted = on
	_body.material = Fx.material("outline") if on else null


## The lost card turns face up where it lay, dimmed and stamped like my own lost cards.
func _expose(index: int, role: String) -> void:
	_cards[index].hide()
	_card_shadows[index].hide()
	# Side seats stack their two cards, so the taller-than-wide icons need more room there.
	var apart := 7.0 if is_zero_approx(rotation) else 8.0
	var mark := Node2D.new()
	mark.position = Vector2(-apart if index == 0 else apart, 1.5)
	mark.rotation = -rotation  # upright on the side seats too
	mark.scale = Vector2(0.0, 1.0 / PIXEL)  # inside, one unit is one screen pixel
	add_child(mark)

	var icon := Sprite2D.new()
	icon.texture = AssetLibrary.icon(role)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.scale = Vector2.ONE * (ICON / icon.texture.get_width())
	icon.modulate = FADED
	if _out:
		icon.material = Fx.material("grey")
	mark.add_child(icon)

	var stamp := UIKit.heading(UIKit.label(mark, "طاحت", Rect2(-24, 0, 48, 20), 14, Color("ff6a55")))
	stamp.pivot_offset = Vector2(24, 10)
	stamp.rotation = -0.25

	mark.create_tween().tween_property(mark, "scale:x", 1.0 / PIXEL, 0.18)
