class_name AccountView
extends Node
## The account window: rating, recent online games and the code that restores it.

const GOOD := Color("7fd19b")
const BAD := Color("ff8a80")

var _link := SupabaseLink.new()
var _modal: Modal
var _player := ""
var _rating: Label
var _summary: Label
var _list: VBoxContainer
var _code: LineEdit


static func create(player_name: String) -> Modal:
	var modal := Modal.new("حسابي", Rect2(170, 30, 620, 480))
	var view := AccountView.new()
	view._modal = modal
	view._player = player_name
	modal.add_child(view)
	return modal


func _ready() -> void:
	add_child(_link)
	var panel := _modal.panel
	UIKit.button(panel, "الأصحاب", Rect2(508, 12, 100, 34), UIKit.MINT, func():
		_modal.add_child(FriendsView.create()), 20)
	_rating = UIKit.heading(UIKit.label(panel, "...", Rect2(0, 52, 620, 58), 52, UIKit.BRASS))
	_summary = UIKit.label(panel, "", Rect2(20, 108, 580, 30), 22)
	_list = _modal._scroll(Rect2(40, 144, 540, 146))
	UIKit.label(panel, "كود حسابك (احفظو، وما تعطيه لحتى واحد)", Rect2(20, 298, 580, 30), 20)
	_code = _field(Rect2(130, 332, 470, 38), "")
	_code.editable = false
	_code.text = Account.code()
	UIKit.button(panel, "انسخ", Rect2(20, 332, 100, 38), UIKit.SLATE, func():
		DisplayServer.clipboard_set(_code.text), 20)
	var other := _field(Rect2(230, 392, 370, 38), "كود حساب آخر")
	UIKit.button(panel, "الصق", Rect2(125, 392, 95, 38), UIKit.SLATE, func():
		other.text = DisplayServer.clipboard_get().strip_edges(), 20)
	UIKit.button(panel, "رجّعو", Rect2(20, 392, 95, 38), UIKit.MINT, func():
		_load(other.text.strip_edges().to_lower(), false), 20)
	UIKit.label(panel, "كي ترجّع حساب آخر، الحساب هذا يتنحّى من الجهاز", Rect2(20, 438, 580, 30), 18)
	_load(_code.text, true)


## create is false when restoring, so a mistyped code never makes an empty account.
func _load(code: String, create_new: bool) -> void:
	if not Account.is_valid(code):
		_summary.text = "الكود هذا غالط"
		return
	_summary.text = "استنّى..."
	var reply: Dictionary = await _link.call_function("koul_me",
		{"p_code": code, "p_name": _player if create_new else "", "p_create": create_new})
	if not reply.ok:
		_summary.text = "ما نجمناش نوصلو للسيرفر"
		return
	if not reply.data is Dictionary:
		_summary.text = "ما لقيناش الحساب"
		return
	if not create_new:
		Account.save(code)
		_code.text = code
	var data: Dictionary = reply.data
	_rating.text = str(data.rating)
	_summary.text = "الماتشات: %d  |  ربحت: %d" % [data.games, data.wins]
	for line in _list.get_children():
		line.queue_free()
	if data.history.is_empty():
		UIKit.rtl(_modal._line(_list, "ما عندك حتى ماتش. العب اونلاين مع أصحابك.", 20, UIKit.PARCHMENT))
	for game in data.history:
		var text := "%s  |  المرتبة %d من %d  |  %s  |  %s" % [UIKit.ltr("%+d" % game.delta),
			game.place, game.players, UIKit.ltr(str(game.rating)), UIKit.ltr(str(game.day))]
		UIKit.rtl(_modal._line(_list, text, 20, GOOD if game.delta >= 0 else BAD))


func _field(box: Rect2, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.position = box.position
	field.size = box.size
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.placeholder_text = hint
	field.add_theme_font_size_override("font_size", 14)
	_modal.panel.add_child(field)
	return field
