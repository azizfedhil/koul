class_name MatchUpload
extends Node
## Sends match records to Supabase. Each one is saved on the device first and
## deleted once the server has it, so playing offline only delays it.

const DIR := "user://matches"
const KEEP := 50  # waiting at most; the oldest are dropped

var link := SupabaseLink.new()
var _busy := false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	add_child(link)
	_send()


func add(record: Dictionary) -> void:
	var file := FileAccess.open("%s/%s.json" % [DIR, record.id], FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(record))
	file.close()
	var waiting := _waiting()
	for i in waiting.size() - KEEP:
		DirAccess.remove_absolute(waiting[i])
	_send()


## Paths of the saved records, oldest first.
func _waiting() -> Array:
	var paths: Array = []
	for file_name in DirAccess.get_files_at(DIR):
		paths.append(DIR + "/" + file_name)
	paths.sort_custom(func(a, b): return FileAccess.get_modified_time(a) < FileAccess.get_modified_time(b))
	return paths


func _send() -> void:
	if _busy:
		return
	_busy = true
	while not _waiting().is_empty():
		var path: String = _waiting()[0]
		var record: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if record is Dictionary:
			record = SupabaseLink.clean(record)
			var reply: Dictionary = await link.call_function("koul_log_match",
				{"p_id": record.id, "p_data": record})
			if not reply.ok:
				break  # try again after the next match or the next start
		DirAccess.remove_absolute(path)
	_busy = false
