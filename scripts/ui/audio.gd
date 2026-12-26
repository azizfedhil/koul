extends Node
## Background music and sound effects. Replace any WAV in assets/audio/sfx to change a sound.

const MUSIC := "res://assets/audio/coup_background_music.mp3"
const MUSIC_DB := 0.0  # the track is quiet, so up to +12 is still safe from clipping
const SFX_DB := -6.0
## Extra dB per sound, to even out files recorded at different levels.
const TRIM := {"income": 6.0, "duketax": 3.0, "button_click": -2.0, "player_targeted": -3.0, "coup": -6.0}

var _players: Array = []
var _next := 0
var _last: Dictionary = {}
var _music: AudioStreamPlayer
var _fade: Tween


func _ready() -> void:
	for i in 8:
		var player := AudioStreamPlayer.new()
		player.volume_db = SFX_DB
		add_child(player)
		_players.append(player)
	if ResourceLoader.exists(MUSIC):
		var stream: AudioStreamMP3 = load(MUSIC)
		stream.loop = true
		var music := AudioStreamPlayer.new()
		_music = music
		music.stream = stream
		music.volume_db = -60.0
		add_child(music)
		music.play()
		if Haptics.music_volume > 0.0:
			_fade = music.create_tween()
			_fade.tween_property(music, "volume_db", _music_db(), 2.0)
		else:
			music.stream_paused = true
	else:
		push_warning("Music not found: " + MUSIC)
	# Every button clicks, including ones created later.
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(play.bind("button_click"))


func refresh() -> void:
	if not _music:
		return
	if _fade:
		_fade.kill()
	_music.stream_paused = Haptics.music_volume <= 0.0
	if Haptics.music_volume > 0.0:
		_music.volume_db = _music_db()


## Squared, so the slider feels even to the ear.
func _music_db() -> float:
	return MUSIC_DB + linear_to_db(Haptics.music_volume * Haptics.music_volume)


func play(sound: String) -> void:
	if Haptics.sfx_volume <= 0.0:
		return
	# The same sound fired several times at once (the deal) plays only once.
	var now := Time.get_ticks_msec()
	if now - _last.get(sound, -1000) < 80:
		return
	_last[sound] = now
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.volume_db = SFX_DB + TRIM.get(sound, 0.0) + linear_to_db(Haptics.sfx_volume * Haptics.sfx_volume)
	player.stream = load("res://assets/audio/sfx/%s.wav" % sound)
	player.play()
