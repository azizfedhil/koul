class_name UpdateCheck
extends Node
## Asks the repo once whether a release newer than this build has been announced.

signal found(url: String)

const REPO := "azizfedhil/koul"  # this game's GitHub repo


func _ready() -> void:
	if OS.has_feature("web"):
		return  # the browser always loads the newest build
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(_on_reply)
	http.request("https://raw.githubusercontent.com/%s/main/update.json" % REPO)


func _on_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or data.get("available") != true:
		return
	var tag := str(data.get("current", ""))
	if _number(tag) > _number(str(ProjectSettings.get_setting("application/config/version", ""))):
		found.emit("https://github.com/%s/releases/tag/%s" % [REPO, tag.uri_encode()])


## "v1.2.3" or "1.2.3" as one number that sorts in version order.
static func _number(tag: String) -> int:
	var parts := tag.trim_prefix("v").split(".")
	var total := 0
	for i in 3:
		total = total * 10000 + (parts[i].to_int() if i < parts.size() else 0)
	return total
