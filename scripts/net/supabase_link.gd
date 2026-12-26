class_name SupabaseLink
extends Node
## The part of supabase-js this game needs: the `rooms` table over REST, and one
## Realtime channel (broadcast + presence) over a websocket. Same project as the web game.

signal joined
signal dropped
signal message(event: String, data: Dictionary)
signal presence_changed

const URL := "https://rcxaxblhgpauodmcfetb.supabase.co"
const KEY := "sb_publishable_3xg9qkdYGUoaRdflCW58rg_xRdqg6ox"  # publishable: meant to ship in clients
const HEARTBEAT := 20.0
const CONNECT_TIMEOUT := 10.0

var is_joined := false
var presence_ready := false
var _ws: WebSocketPeer
var _topic := ""
var _key := ""
var _meta := {}
var _present := {}  # phx_ref -> what that connection tracked
var _ref := 0
var _join_ref := ""
var _beat := 0.0
var _beat_ref := ""
var _retry := 0.0


## JSON has only floats. Turn whole ones back into ints, or card indices,
## coin counts and `in` checks break after a trip over the network.
static func clean(value: Variant) -> Variant:
	if value is float and value == floorf(value) and absf(value) < 1e9:
		return int(value)
	if value is Array:
		for i in value.size():
			value[i] = clean(value[i])
	elif value is Dictionary:
		for key in value:
			value[key] = clean(value[key])
	return value


# ── Rooms table ───────────────────────────────────────────────

## Returns {"ok": bool, "rows": Array}.
func rooms(method: int, query: String, body: Variant = null) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var headers := PackedStringArray(["apikey: " + KEY, "Content-Type: application/json",
		"Prefer: return=representation"])
	var error := http.request(URL + "/rest/v1/rooms" + query, headers, method,
		"" if body == null else JSON.stringify(body))
	if error != OK:
		http.queue_free()
		return {"ok": false, "rows": []}
	var reply: Array = await http.request_completed
	http.queue_free()
	var ok: bool = reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] >= 200 and reply[1] < 300
	var text: String = reply[3].get_string_from_utf8()
	var data: Variant = JSON.parse_string(text) if text != "" else null
	if not ok:
		push_warning("Supabase rooms request failed (%d): %s" % [reply[1], text])
	return {"ok": ok, "rows": clean(data) if ok and data is Array else []}


## Calls a database function. Returns {"ok": bool, "data": Variant}.
func call_function(function: String, args: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var headers := PackedStringArray(["apikey: " + KEY, "Content-Type: application/json"])
	if http.request(URL + "/rest/v1/rpc/" + function, headers, HTTPClient.METHOD_POST,
			JSON.stringify(args)) != OK:
		http.queue_free()
		return {"ok": false, "data": null}
	var reply: Array = await http.request_completed
	http.queue_free()
	var ok: bool = reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] >= 200 and reply[1] < 300
	var text: String = reply[3].get_string_from_utf8()
	if not ok:
		push_warning("Supabase %s failed (%d): %s" % [function, reply[1], text])
	return {"ok": ok, "data": clean(JSON.parse_string(text)) if ok and text != "" else null}


# ── Realtime channel ──────────────────────────────────────────

## Stays connected (and reconnects) until close().
func open(room: String, key: String, meta: Dictionary) -> void:
	close()
	_topic = "realtime:room:" + room
	_key = key
	_meta = meta
	_retry = 0.0


func close() -> void:
	_topic = ""
	if _ws:
		_ws.close()
	_ws = null
	_reset()


func send(event: String, data: Dictionary) -> void:
	if is_joined:
		_push(_topic, "broadcast", {"type": "broadcast", "event": event, "payload": data})


func present() -> Array:
	return _present.values()


func has(field: String, value: Variant) -> bool:
	return present().any(func(meta): return meta.get(field) == value)


func _process(delta: float) -> void:
	if _topic == "":
		return
	if _ws == null:
		_retry -= delta
		if _retry <= 0.0:
			_ws = WebSocketPeer.new()
			_ws.inbound_buffer_size = 1 << 20
			_ws.outbound_buffer_size = 1 << 20
			var url := URL.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=%s&vsn=1.0.0" % KEY
			if _ws.connect_to_url(url) != OK:
				_drop()
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_beat += delta
			if _beat > CONNECT_TIMEOUT:
				_drop()
		WebSocketPeer.STATE_OPEN:
			if _join_ref == "":
				_beat = 0.0
				_join_ref = str(_ref + 1)
				_push(_topic, "phx_join", {"config": {"broadcast": {"ack": false, "self": false},
					"presence": {"key": _key, "enabled": true}, "postgres_changes": [], "private": false}})
			# A handler may close the link while we are still reading.
			while _ws and _ws.get_available_packet_count() > 0:
				_receive(_ws.get_packet().get_string_from_utf8())
			if _ws == null:
				return
			_beat += delta
			if _beat >= HEARTBEAT:
				_beat = 0.0
				if _beat_ref != "":  # the last one was never answered
					_drop()
					return
				_beat_ref = _push("phoenix", "heartbeat", {})
		WebSocketPeer.STATE_CLOSED:
			_drop()


func _push(topic: String, event: String, payload: Dictionary) -> String:
	_ref += 1
	_ws.send_text(JSON.stringify({"topic": topic, "event": event, "payload": payload,
		"ref": str(_ref), "join_ref": null if topic == "phoenix" else _join_ref}))
	return str(_ref)


func _receive(text: String) -> void:
	var m: Variant = JSON.parse_string(text)
	if not m is Dictionary:
		return
	if m.get("topic") == "phoenix":
		if str(m.get("ref")) == _beat_ref:
			_beat_ref = ""
		return
	if m.get("topic") != _topic:
		return
	var payload: Dictionary = clean(m.get("payload", {}))
	match m.get("event"):
		"phx_reply":
			if str(m.get("ref")) != _join_ref:
				return
			if payload.get("status") != "ok":
				push_warning("Realtime join refused: " + text)
				_drop()
				return
			is_joined = true
			_push(_topic, "presence", {"type": "presence", "event": "track", "payload": _meta})
			joined.emit()
		"phx_error", "phx_close":
			_drop()
		"broadcast":
			var data: Variant = payload.get("payload")
			if data is Dictionary:
				message.emit(str(payload.get("event")), data)
		"presence_state":
			_present.clear()
			_add_presence(payload)
			presence_ready = true
			presence_changed.emit()
		"presence_diff":
			for entry in payload.get("leaves", {}).values():
				for meta in entry.metas:
					_present.erase(meta.phx_ref)
			_add_presence(payload.get("joins", {}))
			presence_changed.emit()


func _add_presence(entries: Dictionary) -> void:
	for entry in entries.values():
		for meta in entry.metas:
			_present[meta.phx_ref] = meta


func _drop() -> void:
	var was := is_joined
	if _ws:
		_ws.close()
	_ws = null
	_reset()
	_retry = 2.0
	if was:
		dropped.emit()


func _reset() -> void:
	is_joined = false
	presence_ready = false
	_present.clear()
	_join_ref = ""
	_beat = 0.0
	_beat_ref = ""
