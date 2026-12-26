class_name PlayersView
extends Node
## Everyone at the table with their ELO.

var _link := SupabaseLink.new()
var _modal: Modal
var _players: Array
var _match := ""
var _me := ""
var _rows := {}  # seat id -> Label


static func create(players: Array, match_id: String, me: String) -> Modal:
	var modal := Modal.new("اللاعبين", Rect2(220, 70, 520, 400))
	var view := PlayersView.new()
	view._modal = modal
	view._players = players
	view._match = match_id
	view._me = me
	modal.add_child(view)
	return modal


func _ready() -> void:
	add_child(_link)
	var list := _modal._scroll(Rect2(30, 62, 460, 320))
	for p: Dictionary in _players:
		var color := UIKit.BRASS if p.id == _me else UIKit.PARCHMENT
		_rows[p.id] = UIKit.rtl(_modal._line(list, "", 26, color))
		_write(p, "بوت" if p.get("is_ai", false) else "...")
	var ratings := {}
	if _match != "":
		var reply: Dictionary = await _link.call_function("koul_match_ratings", {"p_match": _match})
		if reply.ok and reply.data is Dictionary:
			for entry: Dictionary in reply.data.players:
				ratings[entry.seat] = entry.rating
	else:  # unrated game: only my own rating is known
		var reply: Dictionary = await _link.call_function("koul_me", {"p_code": Account.code()})
		if reply.ok and reply.data is Dictionary:
			ratings[_me] = reply.data.rating
	for p: Dictionary in _players:
		if not p.get("is_ai", false):
			_write(p, str(ratings.get(p.id, "—")))


func _write(p: Dictionary, rating: String) -> void:
	_rows[p.id].text = "%s  |  %s" % [UIKit.ltr(p.name), rating]
