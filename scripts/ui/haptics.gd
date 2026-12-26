class_name Haptics
extends RefCounted
## Vibration patterns (phone and gamepad), plus the player's preferences.

const SAVE := "user://settings.cfg"
## [milliseconds, strength]; a strength of 0 is a gap.
const PATTERNS := {
	"tap": [[12, 0.35]], "select": [[22, 0.55]], "tick": [[14, 0.4]],
	"error": [[25, 0.7], [70, 0.0], [25, 0.7]],
	"turn": [[35, 0.6], [90, 0.0], [35, 0.6]],
	"impact": [[90, 1.0]],
	"lose": [[120, 1.0], [80, 0.0], [220, 1.0]],
	"win": [[30, 0.5], [70, 0.0], [30, 0.7], [70, 0.0], [110, 1.0]],
}

static var vibrate := true
static var shake := true
static var hide_cards := false
static var kawkab := false  # off: Handjet
static var crt := true
static var fullscreen := true  # desktop only
static var music_volume := 1.0  # 0 to 1
static var sfx_volume := 1.0
const KEYS := ["vibrate", "shake", "hide_cards", "kawkab", "crt", "fullscreen", "music_volume", "sfx_volume"]


static func load_prefs() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE) != OK:
		return
	var prefs: GDScript = Haptics
	for key in KEYS:
		prefs.set(key, file.get_value("prefs", key, prefs.get(key)))
	# Settings saved by the previous version only had on and off.
	if not file.get_value("prefs", "music", true):
		music_volume = 0.0
	if not file.get_value("prefs", "sound", true):
		sfx_volume = 0.0


static func save_prefs() -> void:
	var file := ConfigFile.new()
	var prefs: GDScript = Haptics
	for key in KEYS:
		file.set_value("prefs", key, prefs.get(key))
	file.save(SAVE)


## Fills the screen, or opens a 16:9 window that fits clear of the taskbar.
static func apply_window() -> void:
	if not OS.has_feature("pc"):
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var area := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size := Vector2i(Vector2(960, 540) * minf(area.size.x / 960.0, area.size.y / 540.0) * 0.8)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(area.position + (area.size - size) / 2)


static func play(pattern: String) -> void:
	if not vibrate:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var delay := 0.0
	for step in PATTERNS[pattern]:
		if step[1] > 0.0:
			if delay == 0.0:
				_pulse(step[0], step[1])
			else:
				tree.create_timer(delay).timeout.connect(_pulse.bind(step[0], step[1]))
		delay += step[0] / 1000.0


static func _pulse(ms: int, strength: float) -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		Input.vibrate_handheld(ms, strength)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, strength * 0.6, strength, ms / 1000.0)
