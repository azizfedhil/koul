class_name InviteWatch
extends Node
## While I'm on a menu: tells the server I'm available and asks for lobby invites.

signal invited(from: String, room: String)

const EVERY := 5.0

var on_menu: Callable
var free_to_ask: Callable  # false while another window is open
var _link := SupabaseLink.new()
var _wait := 0.0
var _busy := false


func _ready() -> void:
	add_child(_link)


func _process(delta: float) -> void:
	_wait -= delta
	if _busy or _wait > 0.0 or not on_menu.call():
		return
	_busy = true
	_wait = EVERY
	var reply: Dictionary = await _link.call_function("koul_inbox",
		{"p_code": Account.code(), "p_take": free_to_ask.call()})
	_busy = false
	if not reply.ok:
		_wait = 60.0  # offline, or invites.sql has not been run
	elif reply.data is Dictionary and on_menu.call() and free_to_ask.call():
		invited.emit(str(reply.data.name), str(reply.data.room))
