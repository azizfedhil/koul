extends Node
## Every account, best ELO first.


static func create() -> Modal:
	var modal := Modal.new("Leaderboard", Rect2(220, 40, 520, 460))
	var view: Node = load("res://scripts/ui/leaderboard_view.gd").new()
	modal.add_child(view)
	view._load(modal._scroll(Rect2(30, 62, 460, 380)), modal)
	return modal


func _load(list: Node, modal: Modal) -> void:
	if not is_inside_tree():
		await ready
	var link := SupabaseLink.new()
	add_child(link)
	var status: Label = UIKit.rtl(modal._line(list, "استنّى...", 24, UIKit.PARCHMENT))
	var reply: Dictionary = await link.call_function("koul_leaderboard", {"p_code": Account.code()})
	if not reply.ok or not reply.data is Array:
		status.text = "ما نجمناش نجيبو الـ Leaderboard."
		return
	status.text = "رتبة | اسم | ELO | ربح من ماتشات"
	for p: Dictionary in reply.data:
		UIKit.rtl(modal._line(list, "%d. %s  |  %d  |  %d/%d" % [p.rank, UIKit.ltr(p.name), p.rating, p.wins, p.games],
			24, UIKit.BRASS if p.me else UIKit.PARCHMENT))
