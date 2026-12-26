class_name FriendsView
extends Node
## Friends: your shareable code, requests waiting for you and your friends' ratings.

const REPLIES := {"sent": "تبعث الطلب", "accepted": "وليتو أصحاب", "already": "صاحبك من قبل",
	"self": "هذا الكود متاعك", "not_found": "ما لقيناش الكود هذا"}

var _link := SupabaseLink.new()
var _modal: Modal
var _mine: Label
var _status: Label
var _list: VBoxContainer
var _busy := false
var _room := ""  # set when the window is for inviting into this room
var _sent := {}  # friend codes already invited


static func create(room := "") -> Modal:
	var modal := Modal.new("انفيتي" if room else "الأصحاب", Rect2(170, 30, 620, 480))
	var view := FriendsView.new()
	view._modal = modal
	view._room = room
	modal.add_child(view)
	return modal


func _ready() -> void:
	add_child(_link)
	var panel := _modal.panel
	if _room != "":
		_status = UIKit.label(panel, "", Rect2(20, 52, 580, 28), 20)
		_list = _modal._scroll(Rect2(30, 90, 560, 374))
		var timer := Timer.new()  # who is available changes while the window is open
		timer.wait_time = 5.0
		timer.autostart = true
		timer.timeout.connect(_show_invitable)
		add_child(timer)
		_show_invitable()
		return
	UIKit.label(panel, "كود الأصحاب متاعك (أعطيه لأصحابك)", Rect2(20, 52, 580, 28), 20)
	_mine = UIKit.heading(UIKit.label(panel, "...", Rect2(180, 82, 260, 44), 36, UIKit.BRASS))
	UIKit.button(panel, "انسخ", Rect2(60, 85, 100, 38), UIKit.SLATE, func():
		DisplayServer.clipboard_set(_mine.text), 20)
	var other := LineEdit.new()
	other.position = Vector2(230, 140)
	other.size = Vector2(370, 40)
	other.alignment = HORIZONTAL_ALIGNMENT_CENTER
	other.placeholder_text = "كود صاحبك"
	other.max_length = 6
	panel.add_child(other)
	UIKit.button(panel, "الصق", Rect2(125, 140, 95, 40), UIKit.SLATE, func():
		other.text = DisplayServer.clipboard_get().strip_edges(), 20)
	UIKit.button(panel, "زيد", Rect2(20, 140, 95, 40), UIKit.MINT, _add.bind(other))
	_status = UIKit.label(panel, "", Rect2(20, 184, 580, 28), 20)
	_list = _modal._scroll(Rect2(30, 216, 560, 248))
	_refresh()


## Returns null when the server cannot be reached.
func _ask(function: String, args := {}) -> Variant:
	_busy = true
	args["p_code"] = Account.code()
	var reply: Dictionary = await _link.call_function(function, args)
	_busy = false
	if not reply.ok:
		_status.text = "ما نجمناش نوصلو للسيرفر"
		return null
	return reply.data


func _refresh() -> void:
	var data: Variant = await _ask("koul_friend_list")
	if not data is Dictionary:
		return
	_mine.text = str(data.friend_code)
	for row in _list.get_children():
		row.hide()
		row.queue_free()
	for person: Dictionary in data.requests:
		var row := _row()
		_action(row, "لا", UIKit.SLATE, _answer.bind(person.code, false))
		_action(row, "قبول", UIKit.MINT, _answer.bind(person.code, true))
		_who(row, person, "  (طلب صداقة)", UIKit.BRASS)
	for person: Dictionary in data.friends:
		var row := _row()
		var remove := _action(row, "امسح", UIKit.SLATE, Callable())
		remove.pressed.connect(func():
			if remove.text == "متأكد؟":  # a second tap, so nobody is removed by accident
				_answer(person.code, false)
			else:
				remove.text = "متأكد؟")
		_who(row, person, "", UIKit.PARCHMENT)
	if data.requests.is_empty() and data.friends.is_empty():
		var row := _row()
		_who(row, {}, "ما عندك حتى صاحب توّا", UIKit.PARCHMENT)


func _show_invitable() -> void:
	if _busy:
		return
	var data: Variant = await _ask("koul_invite_list")
	if not data is Array:
		return
	for row in _list.get_children():
		row.hide()
		row.queue_free()
	for person: Dictionary in data:
		var row := _row()
		var sent: bool = person.code in _sent
		var button := _action(row, "تبعث ✓" if sent else "انفيتي", UIKit.MINT, _invite.bind(person.code))
		button.disabled = sent or not person.online
		_who(row, person, "  (متوفر)" if person.online else "  (غايب)", UIKit.PARCHMENT)
	if data.is_empty():
		_who(_row(), {}, "ما عندك حتى صاحب توّا", UIKit.PARCHMENT)


func _invite(friend: String) -> void:
	_sent[friend] = true
	var result: Variant = await _ask("koul_invite", {"p_friend": friend, "p_room": _room})
	if result is bool and result:
		_status.text = "تبعث الانفيتي"
	else:
		_sent.erase(friend)
	_show_invitable()


func _add(field: LineEdit) -> void:
	var friend := field.text.strip_edges().to_upper()
	if _busy:
		return
	if friend.length() != 6:
		_status.text = "الكود فيه 6 حروف وأرقام"
		return
	var result: Variant = await _ask("koul_friend_add", {"p_friend": friend})
	if result == null:
		return
	_status.text = REPLIES.get(result, "")
	if result != "not_found":
		field.text = ""
	_refresh()


func _answer(friend: String, accept: bool) -> void:
	if _busy:
		return
	if await _ask("koul_friend_answer", {"p_friend": friend, "p_accept": accept}) != null:
		_status.text = ""
		_refresh()


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR  # buttons left, Arabic name right
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	_list.add_child(row)
	return row


## A person's name and rating, or just the note when there is nobody.
func _who(row: HBoxContainer, person: Dictionary, note: String, color: Color) -> void:
	var text := note
	if not person.is_empty():
		var shown: String = person.name if person.name else "بلا اسم"
		text = "%s  |  %d%s" % [UIKit.ltr(shown), person.rating, note]
	var line := UIKit.rtl(UIKit.label(row, text, Rect2(), 22, color))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_PASS


func _action(row: HBoxContainer, text: String, color: Color, on_press: Callable) -> Button:
	var button := UIKit.button(row, text, Rect2(0, 0, 90, 36), color, on_press, 20)
	button.custom_minimum_size = Vector2(90, 36)
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	return button
