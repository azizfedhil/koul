class_name UpdateCheck
extends Node
## Asks the repo whether a release newer than this build has been announced. The
## answer is remembered, so going offline does not unlock an old build.

signal changed(url: String)  # the release to move to, or "" when this build may play

const REPO := "azizfedhil/koul"  # this game's GitHub repo
const SAVE := "user://update.cfg"
const EVERY := 300.0  # seconds between checks while the game stays open

var _http: HTTPRequest


func _ready() -> void:
	if OS.has_feature("web"):
		return  # the browser loads the newest build
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)
	_http.request_completed.connect(_on_reply)
	var timer := Timer.new()
	timer.wait_time = EVERY
	timer.autostart = true
	timer.timeout.connect(_check)
	add_child(timer)
	var file := ConfigFile.new()
	if file.load(SAVE) == OK:
		_apply(str(file.get_value("update", "required", "")))
	_check()


func _notification(what: int) -> void:
	# a phone can keep the game asleep for days
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_check()


func _check() -> void:
	if _http:  # a request already on its way makes this one a no-op
		if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_http.request("https://raw.githubusercontent.com/%s/main/update.json" % REPO)


func _on_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return  # keep what we last heard
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	var tag := str(data.get("current", "")) if data.get("available") == true else ""
	var file := ConfigFile.new()
	file.set_value("update", "required", tag)
	file.save(SAVE)
	_apply(tag)


func _apply(tag: String) -> void:
	var installed := str(ProjectSettings.get_setting("application/config/version", ""))
	var old := _number(tag) > _number(installed)
	changed.emit("https://github.com/%s/releases/tag/%s" % [REPO, tag.uri_encode()] if old else "")


## "v1.2.3" or "1.2.3" as one number that sorts in version order.
static func _number(tag: String) -> int:
	var parts := tag.trim_prefix("v").split(".")
	var total := 0
	for i in 3:
		total = total * 10000 + (parts[i].to_int() if i < parts.size() else 0)
	return total
