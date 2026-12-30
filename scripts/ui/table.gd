extends Control
## The table screen, laid out on the mockup's 960x540 canvas.

const BOTS := ["سامي", "ياسين", "كريم", "مريم", "ليلى"]
const StartMenu := preload("res://scripts/ui/start_menu.gd")
const OnlineMenu := preload("res://scripts/ui/online_menu.gd")
const LeaderboardView := preload("res://scripts/ui/leaderboard_view.gd")
## Which seats are used for 1 to 5 bots, so a small table stays balanced.
const SEAT_PICK := [[2], [1, 3], [0, 2, 4], [0, 1, 3, 4], [0, 1, 2, 3, 4]]
const Sfx := preload("res://scripts/ui/audio.gd")
## Coins from the bank are silent here: income, aid and tax have their own sounds.
const ACTION_SOUNDS := {"income": "income", "foreignAid": "aid", "tax": "duketax", "coup": "coup",
	"bureaucratTax": "duketax", "speculatorGamble": "coins"}
const SOUNDS := {"hand_take_coins": "coins",
	"hand_give_coin": "coin", "sword_swing": "blade", "card_draw": "card", "two_cards_draw": "card",
	"deck_pickup": "shuffle"}
const GOLD := UIKit.BRASS
const CREAM := UIKit.PARCHMENT
const PANEL := UIKit.WALNUT
const GREY := UIKit.SLATE
const RED := UIKit.CHECHIA
const BLUE := UIKit.SIDI_BLUE
const GREEN := UIKit.MINT
const ORANGE := UIKit.AMBER
## Where each of SEATS sits: the middle of its cards, its turn, its name plate.
const SEAT_CARDS := [Vector2(840, 248), Vector2(721, 114), Vector2(481, 114), Vector2(241, 114), Vector2(120, 248)]
const SEAT_TURN := [PI / 2, 0.0, 0.0, 0.0, -PI / 2]
const PLATES := [Vector2(820, 300), Vector2(657, 140), Vector2(417, 140), Vector2(177, 140), Vector2(12, 300)]
const PLATE := Vector2(128, 44)
const Fx := preload("res://scripts/ui/fx.gd")
const DuelView := preload("res://scripts/ui/duel_view.gd")
const TeamView := preload("res://scripts/ui/team_view.gd")
const DRAWER_HEIGHT := 216.0
const COLORS := {"tax": ORANGE, "assassinate": RED, "coup": RED, "steal": BLUE, "exchange": GREEN,
	"bureaucratTax": ORANGE, "speculatorGamble": ORANGE, "invoice": BLUE, "taxAssignment": BLUE,
	"inquireExchange": GREEN, "inquireInspect": GREEN, "jesterDisorder": GREEN, "socialistShare": GREEN}
const LABELS := {"income": "شهرية +1", "foreignAid": "اعانة +2", "tax": "الشلغمي +3",
	"assassinate": "اغتيال -{assassinate}", "steal": "اسرق", "exchange": "بدّل", "coup": "Coup -{coup}",
	"bureaucratTax": "الشيخ +2", "speculatorGamble": "قمّر", "invoice": "فاتورة", "taxAssignment": "خطية",
	"inquireExchange": "بدّل كارطة", "inquireInspect": "تنتس", "jesterDisorder": "خربقها", "socialistShare": "وزّع"}

var match_node := CoupMatch.new()
var game: CoupGame
var _me := "me"
var _online: OnlineSession  # null when playing against bots
var _mode_key := ""  # the turn and window _mode was chosen in
var _picked_key := ""
var _leaving := false
var _ui := Control.new()
var _stage := Control.new()
var _header: Label
var _mode := ""  # "", "deflect" or the action waiting for a target
var _picked: Array = []
var _queue: Array = []
var _playing := false
var _dirty := false
var _menu: Control
var _update_url := ""  # set while this build is too old to play
var _lock: Control  # the "update to keep playing" screen
var _player_name := "إنت"
var _bots := 5
var _extended_cards := false
var _extended_points := false
var _fx := Control.new()  # small effects; survives redraws
var _seen: Dictionary = {}  # coins and cards at the last look
var _exchanger := ""
var _glow: Control
var _audio := Sfx.new()
var _turn := ""  # whose turn (or win) was last announced
var _world := Control.new()  # everything that shakes together
var _seats := Control.new()
var _hud := Control.new()
var _hand := Control.new()
var _actions := Control.new()
var _over := Control.new()  # callouts, help and the win screen
var _plates: Dictionary = {}  # id -> {seat, box, name, coins, shown, note}
var _cards: Array = []
var _bar: ColorRect
var _log: Label
var _coins: Label
var _info: Label
var _claim: Control
var _help: Control
var _win: Control
var _built := false
var _controls_key := ""
var _controls_kind := ""
var _pending_key := ""
var _log_text := ""
var _my_coins := -1
var _last_second := -1
var _shake := 0.0
var _modal: Modal
var _eye: Button
var _pool: Button  # only in games with extra cards
var _crt := CanvasLayer.new()
var _danger := ColorRect.new()
var _nudged_turn := -1  # the last turn that got the chime: never more than one a turn
const Ambience := preload("res://scripts/ui/ambience.gd")
var _lamp := Ambience.new()
var _glint: ShaderMaterial = Fx.material("glint")
var _drawer: Control  # the drop-down menu
var _drawer_toggle: Button
var _drawer_open := false
var _drawer_tween: Tween
var _covered := false  # my cards are face down
var _peeking := false
var _loss_pick := -1  # the card I am about to lose, show or hand over
var _history: Array = []  # [text, kind]
var _seen_challenge := ""
var _hold_until := 0  # bots and the win screen wait for a reveal
# 1v1 only.
var _duel := false  # the offline game is 1v1
var _want_duel := false  # the online screen makes 1v1 rooms
var _joining := false  # the online screen asks for a code instead of making a room
var _duel_view := DuelView.new()
var _table_round := 0  # the round the table was built for
var _dealt_round := 0  # the last pick screen announced
var _ended_round := 0  # the last result held back for the cards to fall
var _cheered_round := 0
var _read_round := 0  # the last result I dismissed, against a bot
# 1 vs All only.
var _team := false  # the offline game is 1 vs All
var _want_team := false  # the online screen makes 1 vs All rooms
var _team_bots := 3
var _drawn := false  # the draw has been announced for this game


func _ready() -> void:
	Haptics.load_prefs()
	Haptics.apply_window()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_centre()
	get_viewport().size_changed.connect(_centre)
	get_tree().quit_on_go_back = false  # Android's back button is handled in _back
	add_child(_audio)  # first, so it hears every button being added
	theme = Theme.new()
	_build_crt()
	theme.set_type_variation("Heading", "Label")
	_apply_font()
	theme.set_stylebox("normal", "LineEdit", UIKit.style(UIKit.INK, UIKit.EDGE, 4))
	theme.set_stylebox("focus", "LineEdit", UIKit.style(Color.TRANSPARENT, UIKit.BRASS, 4))
	theme.set_color("font_color", "LineEdit", CREAM)
	theme.set_stylebox("slider", "HSlider", _track(UIKit.INK))
	theme.set_stylebox("grabber_area", "HSlider", _track(GOLD))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _track(GOLD))
	var knob := GradientTexture2D.new()
	knob.width = 26
	knob.height = 36
	knob.gradient = Gradient.new()
	knob.gradient.colors = PackedColorArray([CREAM, CREAM])
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]:
		theme.set_icon(icon, "HSlider", knob)
	UIKit.floor_behind(self)
	_world.size = Vector2(960, 540)
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_world)
	UIKit.full_screen(_danger)
	_danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger.material = Fx.material("danger")
	add_child(_danger)
	var background := TextureRect.new()
	background.texture = AssetLibrary.texture("res://assets/ui/table_clean.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.size = Vector2(960, 540)
	_world.add_child(background)
	Ambience.steam(_world)
	for layer in [_seats, _ui, _hud, _hand, _actions, _stage, _fx, _over]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_world.add_child(layer)
	# above the table and seats, under everything that has to stay easy to read
	_world.add_child(_lamp)
	_world.move_child(_lamp, _seats.get_index() + 1)
	_light_whole_screen()
	_world.add_child(_duel_view)
	_duel_view.changed.connect(func(): _dirty = true)
	_duel_view.picked.connect(func(pair: Array): _move(["pick", pair, game.state.duel.round]))
	_duel_view.first_chosen.connect(func(id: String): _move(["first", id, game.state.duel.round]))
	_duel_view.read.connect(func():
		_read_round = game.state.duel.round
		_dirty = true)
	_duel_view.leave.connect(_on_menu_button)
	_duel_view.help.connect(_open_how_to)
	add_child(match_node)
	game = match_node.game
	var upload := MatchUpload.new()
	add_child(upload)
	game.recorded.connect(upload.add)
	game.blocked.connect(func():
		_audio.play("block")
		_callout("سكّرها!", BLUE))
	game.challenged.connect(func():
		_audio.play("challenge")
		_callout("تكذب!", Color("ff4a38")))
	game.targeted.connect(func(): _audio.play("player_targeted"))
	game.resolved.connect(func(action: String):
		if ACTION_SOUNDS.has(action):
			_audio.play(ACTION_SOUNDS[action]))
	game.changed.connect(func(): _dirty = true)
	game.event_logged.connect(_remember)
	game.resolved.connect(func(action: String):
		if action == "coup":
			_callout("Coup!", Color("ff4a38")))
	game.action_played.connect(func(role, anim): _queue.append(role + "/" + anim))
	var watch := InviteWatch.new()
	watch.on_menu = func(): return _update_url == "" and is_instance_valid(_menu) and (_online == null or _online.code == "")
	watch.free_to_ask = func(): return _modal == null
	watch.invited.connect(_on_invited)
	add_child(watch)
	var updates := UpdateCheck.new()
	updates.changed.connect(func(url: String):
		_update_url = url
		if url == "" and _lock:  # the announcement was withdrawn
			_lock.queue_free()
			_lock = null)
	add_child(updates)
	_open_menu()


## Keeps the 960x540 table in the middle of wider or taller screens.
func _centre() -> void:
	size = UIKit.CANVAS
	UIKit.margin = ((get_viewport_rect().size - UIKit.CANVAS) / 2.0).max(Vector2.ZERO)
	position = UIKit.margin
	for node: Control in get_tree().get_nodes_in_group("full_screen"):
		UIKit.full_screen(node)
	if _lamp.is_inside_tree():
		_light_whole_screen()


func _light_whole_screen() -> void:
	UIKit.full_screen(_lamp)
	(_lamp.material as ShaderMaterial).set_shader_parameter("margin", UIKit.margin)


## A screen filter on its own top layer, so it covers menus and windows too.
func _build_crt() -> void:
	var filter := ColorRect.new()
	filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = load("res://assets/shaders/crt.gdshader")
	filter.material = look
	_crt.layer = 100
	_crt.visible = Haptics.crt
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_crt.add_child(copy)
	_crt.add_child(filter)
	add_child(_crt)


## Kawkab Mono: Bold for buttons, headings and names, Regular for the rest.
func _apply_font() -> void:
	var regular := FontVariation.new()
	var bold := FontVariation.new()
	if not Haptics.kawkab:
		for font: FontVariation in [regular, bold]:
			font.base_font = load("res://assets/fonts/Handjet.ttf")
			font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	else:
		regular.base_font = load("res://assets/fonts/KawkabMono-Regular.ttf")
		bold.base_font = load("res://assets/fonts/KawkabMono-Bold.ttf")
		# Kawkab's lines are very tall; tighten them so text stays in its boxes
		for font: FontVariation in [regular, bold]:
			font.spacing_top = -3
			font.spacing_bottom = -2
	theme.default_font = regular
	theme.default_font_size = UIKit.px(22)
	theme.set_font("font", "Button", bold)
	theme.set_font("font", "Heading", bold)


func _change_font() -> void:
	_apply_font()
	UIKit.resize_text(self)
	await get_tree().process_frame
	UIKit.refit_text(self)


func _track(color: Color) -> StyleBoxFlat:
	var box := UIKit.style(color, UIKit.EDGE, 2, 5)
	box.content_margin_top = 7
	box.content_margin_bottom = 7
	return box


func _show_modal(modal: Modal) -> void:
	if _modal:
		_modal.queue_free()
	_modal = modal
	_set_drawer(false)
	modal.z_index = 2  # above the drop-down menu
	add_child(modal)
	modal.closed.connect(func():
		_modal = null
		_dirty = true)


func _open_settings() -> void:
	_close_help()
	_show_modal(Modal.settings(func(key: String):
		if key == "kawkab":
			_change_font()
		elif key == "fullscreen":
			Haptics.apply_window()
		elif key == "crt":
			_crt.visible = Haptics.crt
		elif key == "music_volume":
			_audio.refresh()
		elif key == "sfx_volume_done":
			_audio.play("coins")
		elif key == "hide_cards":
			_covered = Haptics.hide_cards
			_dirty = true))


func _open_log() -> void:
	_close_help()
	_show_modal(Modal.history(_history))


func _open_how_to() -> void:
	_close_help()
	_show_modal(Modal.how_to(game.state.get("roles", CoupData.CLASSIC_ROLES),
		DuelView.RULES if game.state.has("duel") else TeamView.RULES if game.is_team() else [],
		game.state.get("extended", false)))


func _open_pool() -> void:
	_close_help()
	_show_modal(Modal.pool(game.state.roles, game.state.extended))


func _open_players() -> void:
	_close_help()
	_show_modal(PlayersView.create(game.state.players, game.state.get("match", ""), _me))


func _on_invited(from: String, room: String) -> void:
	var modal := Modal.new("انفيتي", Rect2(250, 160, 460, 210))
	var who := UIKit.ltr(from if from else "صاحبك")
	UIKit.rtl(UIKit.label(modal.panel, "%s يحبك تلعب معاه" % who, Rect2(20, 62, 420, 50), 28))
	UIKit.button(modal.panel, "ادخل", Rect2(240, 128, 190, 60), GREEN, func():
		modal.close()
		_join_invite(room), 28)
	UIKit.button(modal.panel, "لا", Rect2(30, 128, 190, 60), RED, modal.close, 28)
	_show_modal(modal)
	_audio.play("player_targeted")


## With no name typed yet, the online screen asks for one and keeps the room code.
func _join_invite(room: String) -> void:
	if not is_instance_valid(_menu):
		return
	var who: String = _menu.get("player_name") if _online else _menu.get("_settings").name
	_joining = true
	_want_duel = false  # the room decides the mode
	_want_team = false
	_open_online(who.strip_edges(), "", room)


## One step back: close a window, cancel a choice, or ask about leaving.
func _back(may_quit := false) -> void:
	if _lock:
		if may_quit:
			get_tree().quit()
	elif _modal:
		var top := _modal
		for child in _modal.get_children():  # a window opened from this one, like the friends list
			if child is Modal and not child.is_queued_for_deletion():
				top = child
		top.close()
	elif is_instance_valid(_menu):
		# only Android's button leaves from a menu; Escape does nothing there
		if may_quit and _online:
			_leave_online()
		elif may_quit:
			get_tree().quit()
	elif _drawer_open:
		_set_drawer(false)
	elif _mode != "":
		_mode = ""
		_dirty = true
	else:
		_on_menu_button()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back(true)


func _clear_view() -> void:
	match_node.set_process(false)
	if _menu:
		_menu.queue_free()
		_menu = null
	_dirty = false
	_clear_table()
	if _modal:
		_modal.queue_free()
		_modal = null
	_history.clear()
	_seen_challenge = ""
	_hold_until = 0
	_duel_view.reset()
	_table_round = 0
	_dealt_round = 0
	_ended_round = 0
	_cheered_round = 0
	_read_round = 0
	_drawn = false


## Everything drawn for one deal.
func _clear_table() -> void:
	_queue.clear()
	_playing = false
	_header = null
	_lamp.aim(Ambience.CENTRE, 0.0)
	(_danger.material as ShaderMaterial).set_shader_parameter("strength", 0.0)
	_mode = ""
	_drawer_open = false
	_picked.clear()
	_seen = {}
	_nudged_turn = -1
	_exchanger = ""
	_turn = ""
	for layer in [_seats, _ui, _hud, _hand, _actions, _stage, _fx, _over]:
		for child in layer.get_children():
			child.set_process(false)
			child.hide()
			child.queue_free()
	_plates.clear()
	_cards.clear()
	_built = false
	_bar = null
	_claim = null
	_help = null
	_win = null
	_eye = null
	_peeking = false
	_loss_pick = -1
	_controls_key = ""
	_controls_kind = ""
	_pending_key = ""
	_log_text = ""
	_my_coins = -1
	_shake = 0.0
	_world.position = Vector2.ZERO


func _open_menu() -> void:
	_clear_view()
	if _online:
		_online.queue_free()
		_online = null
	_me = "me"
	game.close_record()
	game.state = {}
	var menu := StartMenu.new()
	_menu = menu
	menu.chosen.connect(func(mode: String, player_name: String, bots: int, extended: bool, extended_points: bool):
		_menu = null
		_duel = mode == "duel"
		_team = mode == "team"
		if _team:
			_team_bots = bots
		else:
			_bots = bots
		_extended_cards = extended
		_player_name = player_name
		_extended_points = extended_points
		_new_game())
	menu.online.connect(func(mode: String, player_name: String, extended: bool, extended_points: bool):
		_menu = null
		_joining = false
		_want_duel = mode == "duel"
		_want_team = mode == "team"
		_extended_cards = extended
		_extended_points = extended_points
		_open_online(player_name))
	menu.join.connect(func(player_name: String, extended: bool, extended_points: bool):
		_menu = null
		_joining = true
		_want_duel = false  # the room decides the mode
		_want_team = false
		_extended_cards = extended
		_extended_points = extended_points
		_open_online(player_name))
	menu.settings.connect(_open_settings)
	menu.cards.connect(func(extended: bool, extended_points: bool): _show_modal(Modal.gallery(extended, extended_points)))
	menu.account.connect(func(player_name: String): _show_modal(AccountView.create(player_name)))
	menu.how_to.connect(func(mode: String, extended: bool, extended_points: bool):
		var roles: Array = CoupData.CLASSIC_ROLES
		if extended:
			roles = []
			for slot: Array in CoupData.ROLE_SLOTS:
				roles.append_array(slot)
		var rules: Array = []
		if mode == "duel":
			rules = DuelView.RULES + [DuelView.RATING]
		elif mode == "team":
			rules = TeamView.RULES + [TeamView.RATING]
		_show_modal(Modal.how_to(roles, rules, extended_points)))
	add_child(menu)
	_fade()  # after the menu, so the cut from black is over it


## A newer release locks the game. Only an online match under way is left to
## finish first, so that nobody else loses it.
func _enforce_update() -> void:
	if _update_url == "":
		return
	if _lock == null:
		if _online and not game.state.is_empty() and game.state.winner_id == "":
			return
		_close_help()
		if _modal:
			_modal.queue_free()
			_modal = null
		if _online == null:
			if not _menu is StartMenu:
				_open_menu()  # ends a game against bots
		elif game.state.is_empty():
			_leave_online()  # don't keep a lobby waiting
		# after a finished online match the session stays, to report the rating
		get_viewport().gui_release_focus()
		_lock = Modal.update_lock(_update_url)
		_lock.z_index = 4
		add_child(_lock)
	_lock.move_to_front()  # nothing added later may take its taps


func _open_online(player_name: String, message := "", invite_room := "") -> void:
	_clear_view()
	if _online:
		_online.queue_free()
	game.close_record()
	game.state = {}
	_online = OnlineSession.new()
	_online.game = game
	_online.extended_cards = _extended_cards
	_online.extended_points = _extended_points
	_online.want_duel = _want_duel
	_online.want_team = _want_team
	add_child(_online)
	_online.changed.connect(func(): _dirty = true)
	_online.entered_lobby.connect(func(): _show_lobby(player_name, ""))
	_online.started.connect(func():
		_clear_view()
		_me = _online.my_id
		_dirty = true)
	_online.closed.connect(func(reason: String):
		_joining = not _online.is_host  # a guest goes back to the code box
		_open_online(player_name, reason))
	_show_lobby(player_name, message, invite_room)


func _show_lobby(player_name: String, message: String, invite_room := "") -> void:
	_clear_view()
	var menu := OnlineMenu.new()
	menu.session = _online
	menu.player_name = player_name
	menu.message = message
	menu.joining = _joining
	menu.invite_room = invite_room
	menu.invite.connect(func(): _show_modal(FriendsView.create(_online.code)))
	menu.leaderboard.connect(func(): _show_modal(LeaderboardView.create()))
	menu.back.connect(_leave_online)
	menu.settings.connect(_open_settings)
	_menu = menu
	add_child(menu)


func _leave_online() -> void:
	if _leaving:
		return
	_leaving = true
	var session := _online
	if _menu:
		_menu.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	await session.leave()
	_leaving = false
	if session == _online:
		_open_menu()


## Leaving a game in progress asks first.
func _on_menu_button() -> void:
	if game.state.is_empty() or game.state.winner_id != "":
		_leave_game()
		return
	_close_help()
	Haptics.play("select")
	_show_modal(Modal.confirm("تخرج من الطرح؟", "إيه، اخرج", _leave_game))


func _leave_game() -> void:
	if _online:
		_leave_online()
	else:
		_open_menu()


func _new_game() -> void:
	_clear_view()
	_fade()
	game.record = true
	var roles: Array = [] if _extended_cards else CoupData.CLASSIC_ROLES
	if _duel:
		game.start_duel([{"id": _me, "name": _player_name}, {"id": "bot0", "name": BOTS[0], "is_ai": true}], _extended_points, roles)
		return
	var players: Array = [{"id": _me, "name": _player_name}]
	for i in _team_bots if _team else _bots:
		players.append({"id": "bot%d" % i, "name": BOTS[i], "is_ai": true})
	if _team:
		game.start_team(players, _extended_points, roles)
		return
	game.start(players, _extended_points, roles)


func _process(_delta: float) -> void:
	_enforce_update()
	if _menu:
		return
	if not _playing and not _queue.is_empty():
		_play(_queue.pop_front())
	# Bots and timers wait for animations; online, only the host runs them.
	match_node.set_process(not _playing and Time.get_ticks_msec() >= _hold_until and not _bot_waits() \
		and (_modal == null if _online == null else _online.may_run()))
	if _dirty:
		_dirty = false
		_redraw()
		# Effects wait for the big animation, so the two never overlap.
		if not _playing and _queue.is_empty():
			_animate_changes()
	_duel_view.tick(game.state)
	if _header:
		_header.text = _headline()
		_tick_timer()
		_nudge()
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - _delta * 30.0)
		var reach := _shake if Haptics.shake else 0.0
		_world.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * reach
	if is_instance_valid(_glow):
		_glow.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 180.0)


## One soft chime when an opponent's move waits for players and made no sound of its own.
func _nudge() -> void:
	var s: Dictionary = game.state
	if s.is_empty() or s.winner_id != "" or not game.is_alive(_me) or s.turn_no == _nudged_turn:
		return
	var p: Dictionary = s.pending
	if _card_prompt() in ["show", "give"] and not _playing:
		_nudged_turn = s.turn_no
		_audio.play("nudge")
		return
	if p.is_empty() or not game.may_respond(_me):
		return
	if _playing or Time.get_ticks_msec() < _hold_until:  # chime once the animation is over
		return
	# Blocks and deflections have their own sound, and so does aiming at someone
	# (steal, assassinate). The customs officer's claim has a target but is silent.
	if p.stage != "" or (p.target_id != "" and p.action != "reactiveTax"):
		return
	_nudged_turn = s.turn_no
	_audio.play("nudge")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()


func _tick_timer() -> void:
	var s: Dictionary = game.state
	var fraction := 0.0
	var left := 0.0
	var mine := false
	if s.winner_id == "" and not s.pending.is_empty():
		left = s.pending.time_left
		fraction = left / CoupData.RESPONSE_SECONDS
		mine = game.can_challenge(_me) and _me not in s.pending.passes
	elif s.winner_id == "" and not (s.pending_estate.is_empty() and s.pending_reactive_tax.is_empty()):
		var offer: Dictionary = s.pending_estate if not s.pending_estate.is_empty() else s.pending_reactive_tax
		left = offer.time_left
		fraction = left / CoupData.RESPONSE_SECONDS
		mine = game.is_alive(_me) and _me not in offer.passed and _me != offer.get("actor_id", "") \
			and not game.same_side(_me, offer.get("actor_id", ""))
	elif s.winner_id == "" and not game.is_busy():
		left = s.turn_time_left
		fraction = left / s.turn_seconds
		mine = game.current_player().id == _me
	_bar.size.x = 440.0 * clampf(fraction, 0.0, 1.0)
	var urgent := mine and left < 6.0
	var edge := 0.45 * clampf(1.0 - left / 6.0, 0.0, 1.0) if urgent else 0.0
	(_danger.material as ShaderMaterial).set_shader_parameter("strength", edge)
	_bar.color = Color("ff5a48") if urgent else GOLD
	if urgent and ceili(left) != _last_second:
		_last_second = ceili(left)
		Haptics.play("tick")
		UIKit.pop(_header, 1.08)


func _play(key: String) -> void:
	# No art for this one yet: carry on instead of showing a stand-in portrait.
	if not AssetLibrary.sheet(key):
		return
	_playing = true
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	UIKit.full_screen(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.modulate.a = 0.0
	shade.create_tween().tween_property(shade, "modulate:a", 1.0, 0.2)
	_stage.add_child(shade)
	# Wide sheets (with an opponent in frame) get a wider box, so the character stays as big.
	var info: Array = AssetLibrary.ANIMS.get(key, [1, 1, 6.0])
	var cell := AssetLibrary.sheet(key).get_size() / Vector2(info[0], info[1])
	var width := maxf(300.0, 280.0 * cell.x / cell.y)
	var player := SheetPlayer.create(key, false, Rect2(480.0 - width / 2.0, 130, width, 280))
	_stage.add_child(player)
	UIKit.pop(player, 0.5)
	if key == "common/coup" or key == "assassin/assassinate":
		_shake = 10.0
		Haptics.play("impact")
	player.finished.connect(func():
		shade.queue_free()
		player.queue_free()
		_playing = false
		_dirty = true)
	_dirty = true


func _name(id: String) -> String:
	return UIKit.ltr(game.player(id).get("name", ""))


## Engine messages carry raw names.
func _marked(text: String) -> String:
	for p in game.state.get("players", []):
		text = text.replace(p.name, UIKit.ltr(p.name))
	return text


func _headline() -> String:
	var s: Dictionary = game.state
	if s.winner_id != "":
		if s.has("team"):
			return "🏆 %s غلب الكل!" % _name(s.winner_id) if s.winner_id == game.solo_id() else "🏆 الفريق ربح!"
		return "🏆 %s ربح %s!" % [_name(s.winner_id), "الماتش" if s.has("duel") else "الطرح"]
	if game.duel_phase() == "order":
		return "%s يختار شكون يبدا" % _name(s.duel.loser)
	if not s.pending.is_empty():
		var p: Dictionary = s.pending
		var who: String = game.claimant_id()
		var role: String = p.block_role if p.stage == "block" else p.claim
		var what: String = "«%s»" % CoupData.CARDS[role].name if role else CoupData.ACTION_NAMES.get(p.action, p.action)
		var on := ""
		if p.target_id and p.stage == "":
			on = "، عليك إنت" if p.target_id == _me else "، على %s" % _name(p.target_id)
		return "%s: %s%s" % [_name(who), what, on]
	if not s.pending_loss.is_empty():
		return "%s يختار كارتة يخسرها" % _name(s.pending_loss.player_id)
	if s.pending_exchange:
		return "%s يبدّل كوارطو" % _name(s.pending_exchange.player_id)
	if not s.pending_estate.is_empty():
		return "ميراث %s: شكون يدعي الكبران؟" % _name(s.pending_estate.eliminated_id)
	if not s.pending_reactive_tax.is_empty():
		return "شكون يدعي سي فلان على %s؟" % _name(s.pending_reactive_tax.actor_id)
	if not s.pending_inspect.is_empty():
		if s.pending_inspect.hand_index < 0:
			return "%s يختار كارطة يورّيها" % _name(s.pending_inspect.target_id)
		return "%s يشوف في الكارطة" % _name(s.pending_inspect.actor_id)
	if not s.pending_jester.is_empty():
		return "%s يخربق في الكوارط" % _name(s.pending_jester.actor_id)
	if not s.pending_share.is_empty():
		if game.share_ready():
			return "%s يختار شنوة يبقى معاه" % _name(s.pending_share.actor_id)
		return "%s يوزّع: نستناو الباقي" % _name(s.pending_share.actor_id)
	if _mode == "taxRole":
		return "على شكون الخطية؟"
	if game.current_player().id == _me:
		return "إختار الهدف" if _mode else "دورك، إختار حركة"
	return "دور %s" % _name(game.current_player().id)


# ── Drawing ───────────────────────────────────────────────────

func _redraw() -> void:
	var s: Dictionary = game.state
	if s.is_empty():
		return
	var duel: Dictionary = s.get("duel", {})
	if not duel.is_empty():
		if duel.phase == "pick":
			_draw_pick_screen()
			return
		if duel.phase == "play":
			_duel_view.clear()
		if _built and _table_round != duel.round:
			_clear_table()
		_table_round = duel.round
	if not _built:
		_build()
	if s.has("team") and not _drawn:
		_drawn = true
		if s.turn_no == 0 and s.winner_id == "":  # not when coming back mid-game
			_show_draw()
	_pool.visible = s.get("mixed", false)
	for child in _ui.get_children():
		child.hide()
		child.queue_free()
	if _mode != "" and _mode_key != _moment():
		_mode = ""
	var prompt: String = s.pending_exchange.get("id", "")
	if not s.pending_jester.is_empty():
		prompt = "jester%d" % s.turn_no
	elif game.share_ready():
		prompt = "share%d" % s.turn_no
	if prompt != _picked_key:
		_picked_key = prompt
		_picked.clear()
		if prompt.begins_with("share"):  # start from keeping my own cards
			_picked = range(game.live_indices(game.player(s.pending_share.actor_id)).size())

	for i in mini(10, ceili(s.bank / 4.0)):
		_pixel("coin_side", Vector2(292 + 39 * (i / 7), 336 - 6 * (i % 7))).material = _glint
	UIKit.label(_ui, "البنك %d" % s.bank, Rect2(262, 354, 130, 26), 20)
	for i in mini(3, s.deck.size()):
		_pixel("deck_card", Vector2(587 - 5 * i, 308 - 5 * i))
	UIKit.label(_ui, "الدكّة %d" % s.deck.size(), Rect2(544, 354, 110, 26), 20)
	if _online and _online.status() != "":
		UIKit.panel(_ui, Rect2(250, 8, 460, 34), RED, CREAM)
		UIKit.rtl(UIKit.label(_ui, _online.status(), Rect2(250, 8, 460, 34), 20))

	if _card_prompt() == "":
		_loss_pick = -1
	var taxes: Array = s.tax_assignments.map(func(t):
		return "خطية +1 على %s (%s)" % [CoupData.CARDS[t.role].name, _name(t.officer_id)])
	for i in taxes.size():
		UIKit.rtl(UIKit.label(_ui, taxes[i], Rect2(186, 262 + 22 * i, 232, 22), 17, GOLD))
	var challenge: Dictionary = s.get("last_challenge", {})
	if not challenge.is_empty() and str(challenge.id) != _seen_challenge:
		_seen_challenge = str(challenge.id)
		_reveal_challenge(challenge)
	_draw_claim()
	_update_seats()
	_update_hand()
	_update_info()
	_update_log()
	_draw_controls()
	_draw_win()
	_show_deltas()
	if not duel.is_empty() and duel.phase != "play":
		_draw_round_result()

	# the glowing frame follows whoever we are waiting on
	_glow = null
	_lamp.aim(Ambience.CENTRE, 0.0)
	if s.winner_id == "" and not game.between_rounds():
		var turn: String = game.current_player().id
		_lamp.aim(Vector2(480, 440) if turn == _me else SEAT_CARDS[_seat_index(turn)])
		var rect := Rect2(12, 404, 200, 128)
		if turn != _me:
			rect = Rect2(PLATES[_seat_index(turn)], PLATE)
		_glow = UIKit.panel(_ui, rect.grow(4), Color.TRANSPARENT, GOLD)


## 1 vs All: who was drawn. Bots and timers wait until it is gone.
func _show_draw() -> void:
	_hold_until = Time.get_ticks_msec() + int(TeamView.INTRO_SECONDS * 1000.0)
	_over.add_child(TeamView.intro(game, _me, func():
		_hold_until = 0
		_dirty = true))
	get_tree().create_timer(TeamView.INTRO_SECONDS + 0.3).timeout.connect(func(): _dirty = true)


## 1v1, before a round: the table stays empty while both choose.
func _draw_pick_screen() -> void:
	if _built:
		_clear_table()
	_queue.clear()
	if _dealt_round != game.state.duel.round:
		_dealt_round = game.state.duel.round
		_audio.play("shuffle")
	_duel_view.show_pick(game, _me, _online != null and _online.waiting(),
		_online.status() if _online else "")


## 1v1, after a round: both pairs, the score and who starts next.
func _draw_round_result() -> void:
	var duel: Dictionary = game.state.duel
	if _ended_round != duel.round:  # let the last card fall before covering the table
		_ended_round = duel.round
		_hold_until = maxi(_hold_until, Time.get_ticks_msec() + 1400)
		get_tree().create_timer((_hold_until - Time.get_ticks_msec()) / 1000.0 + 0.05).timeout.connect(
			func(): _dirty = true)
	if _playing or not _queue.is_empty() or Time.get_ticks_msec() < _hold_until:
		_duel_view.clear()
		return
	_close_help()
	if duel.phase == "order" and _cheered_round != duel.round:  # the match has its own sound
		_cheered_round = duel.round
		var won: bool = duel.loser != _me
		_audio.play("win" if won else "lose")
		Haptics.play("win" if won else "lose")
	_duel_view.show_result(game, _me, _online != null and _online.waiting(), _bot_waits(),
		_online.delta_of(_me) if _online else null)


## Against a bot that lost the round: it waits until I have seen the result.
func _bot_waits() -> bool:
	return _online == null and game.duel_phase() == "order" and game.state.duel.loser != _me \
		and _read_round != game.state.duel.round


## The parts that live as long as the table does.
func _build() -> void:
	_built = true
	# a resumed online game must not replay an old reveal
	_seen_challenge = str(game.state.get("last_challenge", {}).get("id", ""))
	_build_drawer()
	_pool = UIKit.button(_hud, "كوارط الطرح", Rect2(848, 8, 104, 36), GREY, _open_pool, 18)
	_covered = Haptics.hide_cards
	_eye = UIKit.button(_hud, "", Rect2(652, 298, 112, 30), GREY, _toggle_cover, 18)
	UIKit.panel(_hud, Rect2(210, 186, 540, 42), PANEL)
	_header = UIKit.heading(UIKit.label(_hud, "", Rect2(210, 186, 540, 40), 28))
	UIKit.kawkab_size(_header, 24)
	UIKit.rtl(_header)
	var track := ColorRect.new()
	track.color = Color(UIKit.INK, 0.7)
	track.position = Vector2(260, 229)
	track.size = Vector2(440, 6)
	_hud.add_child(track)
	_bar = ColorRect.new()
	_bar.position = track.position
	_bar.size = track.size
	_hud.add_child(_bar)
	_log = UIKit.label(_hud, "", Rect2(190, 236, 580, 26), 19)
	_log.autowrap_mode = TextServer.AUTOWRAP_OFF
	_log.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_log.clip_text = true
	UIKit.rtl(_log)
	UIKit.panel(_hud, Rect2(12, 404, 200, 128), PANEL)
	_coins = UIKit.heading(UIKit.label(_hud, "", Rect2(12, 410, 200, 44), 34, GOLD))
	UIKit.kawkab_size(_coins, 30)
	_info = UIKit.label(_hud, "", Rect2(18, 458, 188, 66), 19)

	var others := _others()
	for i in others.size():
		var p: Dictionary = others[i]
		var at: int = SEAT_PICK[others.size() - 1][i]
		var seat := Seat.create(SEAT_CARDS[at], SEAT_TURN[at], p.hand.size())
		_seats.add_child(seat)
		var box := Control.new()
		box.position = PLATES[at]
		box.size = PLATE
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_seats.add_child(box)
		UIKit.panel(box, Rect2(Vector2.ZERO, PLATE), Color(PANEL, 0.95))
		var title := UIKit.heading(UIKit.label(box, p.name, Rect2(0, 0, PLATE.x, 24), 20))
		var coins := UIKit.label(box, "", Rect2(0, 20, PLATE.x, 22), 20, GOLD)
		var note := UIKit.label(box, "", Rect2(PLATE.x - 30, -10, 40, 24), 22, Color("8df0a8"))
		if game.is_team():  # who is with me and who I am up against
			if p.id == game.solo_id():
				_tag(box, "وحدو", Rect2(-8, -11, 58, 20), RED)
			elif game.same_side(_me, p.id):
				_tag(box, "صاحبك", Rect2(-8, -11, 58, 20), GREEN)
		_plates[p.id] = {"seat": seat, "box": box, "name": title, "coins": coins, "shown": p.coins, "note": note}
		UIKit.enter(box, 0.08 * i, Vector2(0, -30))

	var three: bool = game.player(_me).hand.size() == 3  # 1v1: smaller, to fit side by side
	for i in game.player(_me).hand.size():
		var card := HandCard.new()
		card.position = Vector2.ZERO if three else Vector2(792 - 156 * i, 354 + 8 * i)
		card.tapped.connect(_on_card.bind(i))
		card.peek.connect(func(on: bool):
			_peeking = on
			_update_hand())
		if three:
			# scaled by a holder, because the card animates its own scale
			var slot := Control.new()
			slot.position = Vector2(842 - 111 * i, 402)
			slot.scale = Vector2.ONE * 0.74
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_hand.add_child(slot)
			slot.add_child(card)
		else:
			_hand.add_child(card)
		_cards.append(card)
		UIKit.enter(card, 0.3 + 0.15 * i, Vector2(0, 200))

	if game.is_team():
		var alone: bool = _me == game.solo_id()
		_tag(_hud, "إنت وحدك" if alone else "في الفريق", Rect2(62, 394, 100, 21), RED if alone else GREEN)


func _tag(parent: Control, text: String, rect: Rect2, color: Color) -> void:
	UIKit.panel(parent, rect, color, UIKit.INK)
	UIKit.rtl(UIKit.label(parent, text, rect, 16))


## The top buttons, tucked into one menu that drops down and folds away.
func _build_drawer() -> void:
	_drawer_open = false
	_drawer_toggle = UIKit.button(_hud, "القائمة", Rect2(8, 8, 96, 36), GREY, func(): _set_drawer(not _drawer_open), 20)
	_drawer = Control.new()
	_drawer.position = Vector2(4, 48)
	_drawer.size = Vector2(112, 0)
	_drawer.clip_contents = true
	_drawer.z_index = 1  # above the speech bubbles
	_drawer.visible = false
	_hud.add_child(_drawer)
	UIKit.panel(_drawer, Rect2(0, 0, 112, DRAWER_HEIGHT), PANEL)
	var items := [
		["إعدادات", GREY, _open_settings],
		["السجل", GREY, _open_log],
		["كيفاش؟", GREY, _open_how_to],
		["اللاعبين", GREY, _open_players],
		["اخرج", RED, _on_menu_button],
	]
	for i in items.size():
		var action: Callable = items[i][2]
		UIKit.button(_drawer, items[i][0], Rect2(8, 6 + 42 * i, 96, 34), items[i][1], func():
			_set_drawer(false)
			action.call(), 20)


func _set_drawer(open: bool) -> void:
	if not is_instance_valid(_drawer) or open == _drawer_open:
		return
	_drawer_open = open
	UIKit.paint(_drawer_toggle, ORANGE if open else GREY)
	if _drawer_tween:
		_drawer_tween.kill()
	_drawer.visible = true
	_drawer_tween = _drawer.create_tween()
	_drawer_tween.tween_property(_drawer, "size:y", DRAWER_HEIGHT if open else 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not open:
		_drawer_tween.tween_callback(_drawer.hide)


## A tap anywhere else folds the menu, and still does what it was meant to do.
func _input(event: InputEvent) -> void:
	# F11 or Alt+Enter swaps between fullscreen and a window
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed)):
		Haptics.fullscreen = not Haptics.fullscreen
		Haptics.save_prefs()
		Haptics.apply_window()
		get_viewport().set_input_as_handled()
		return
	if _lock and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()  # nothing under the lock can be keyed
		return
	if not (_drawer_open and event is InputEventMouseButton and event.pressed):
		return
	for part: Control in [_drawer, _drawer_toggle]:
		if part.get_global_rect().has_point(event.position):
			return
	_set_drawer(false)


func _toggle_cover() -> void:
	_covered = not _covered
	_peeking = false
	_close_help()  # it may be describing a card
	Haptics.play("select")
	_dirty = true


func _update_seats() -> void:
	var pending: Dictionary = game.state.pending
	for p in _others():
		var plate: Dictionary = _plates[p.id]
		if plate.seat.show_hand(p.hand):
			Haptics.play("select")
		var alive := game.is_alive(p.id)
		var away: bool = _online != null and not _online.is_online(p.id)
		plate.coins.text = "%d فلوس" % p.coins if alive else "خرج"
		plate.name.text = UIKit.ltr(p.name) + " (مقطوع)" if away else p.name
		plate.name.text_direction = Control.TEXT_DIRECTION_RTL if away else Control.TEXT_DIRECTION_AUTO
		plate.box.modulate = Color.WHITE if alive else Color(0.6, 0.55, 0.55)
		if p.coins != plate.shown:
			UIKit.pop(plate.coins, 1.6)
			_float("%+d" % (p.coins - plate.shown), plate.box.position + Vector2(PLATE.x / 2, 44))
			plate.shown = p.coins
		plate.note.text = "✓" if not pending.is_empty() and p.id in pending.passes else ""
		var target: bool = _mode != "" and _mode != "taxRole" and alive and not game.same_side(_me, p.id)
		if _mode == "deflect":
			target = target and p.id != pending.get("actor_id", "")
		plate.seat.set_target(target)
		if not alive and plate.box.material == null:
			plate.box.material = Fx.material("grey")
			Fx.share(plate.box)
		if target:
			var area := Rect2(plate.box.position - Vector2(6, 96), Vector2(140, 146))
			if plate.box.position.y > 200:
				area = Rect2(plate.box.position - Vector2(6, 150), Vector2(140, 198))
			var pick := UIKit.button(_ui, "", area, RED, _on_target.bind(p.id))
			# the glow on the player does the pointing; this is only the tap area
			var ring := UIKit.style(Color(1, 0.3, 0.2, 0.1), Color(1, 0.42, 0.33, 0.6), 2, 12)
			for state in ["normal", "pressed", "hover_pressed"]:
				pick.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			pick.add_theme_stylebox_override("hover", ring)


func _update_hand() -> void:
	var hand: Array = game.player(_me).hand
	var choosing := _card_prompt() != ""
	for i in mini(hand.size(), _cards.size()):
		var card: HandCard = _cards[i]
		if hand[i].lost and not card.lost and card.role != "":
			_shake = 14.0
			Haptics.play("lose")
			_flash(RED)
		card.update(hand[i].type, hand[i].lost, choosing, choosing and i == _loss_pick, _covered and not _peeking)
	_eye.text = "وري الكوارط" if _covered else "خبي الكوارط"
	UIKit.paint(_eye, ORANGE if _covered else GREY)


func _update_info() -> void:
	var s: Dictionary = game.state
	var coins: int = game.player(_me).coins
	_coins.text = "عندك %d فلوس" % coins
	if _my_coins >= 0 and coins != _my_coins:
		UIKit.pop(_coins, 1.35)
		_float("%+d" % (coins - _my_coins), Vector2(112, 380))
		Haptics.play("select")
	_my_coins = coins
	_coins.material = _glint if coins >= game.thresholds().coup else null  # enough for a coup
	var index: int = s.turn_index
	for n in s.players.size():
		index = (index + 1) % s.players.size()
		if game.is_alive(s.players[index].id):
			break
	var lost := 0
	for p in s.players:
		lost += p.hand.filter(func(c): return c.lost).size()
	var next: String = "إنت" if s.players[index].id == _me else UIKit.ltr(s.players[index].name)
	_info.text = "" if s.winner_id else "بعدك: %s\nكوارط طاحو: %d" % [next, lost]
	if s.has("team") and s.winner_id == "":  # how much of the team is left
		var mates: Array = s.players.filter(func(p): return p.id != game.solo_id())
		var standing := mates.filter(func(p): return game.is_alive(p.id)).size()
		UIKit.rtl(_info)
		_info.text = "بعدك: %s\n%s: %d من %d" % [next,
			"الفريق" if _me == game.solo_id() else "فريقك", standing, mates.size()]
	if s.has("duel"):  # with one opponent "next" says nothing; the score does
		var foe: Dictionary = _others()[0]
		UIKit.rtl(_info)
		_info.text = "الجولة %d من 3\nإنت %d | %s %d" % [
			s.duel.round, s.duel.wins[_me], UIKit.ltr(foe.name), s.duel.wins[foe.id]]


func _update_log() -> void:
	if game.state.log == _log_text:
		return
	_log_text = game.state.log
	_remember(_log_text)  # online players only get the latest line
	_log.text = _marked(_log_text)
	UIKit.enter(_log, 0.0, Vector2(0, 10))


## The claimed role on the table, and the claimant saying it out loud.
func _draw_claim() -> void:
	var p: Dictionary = game.state.pending
	var key := "" if p.is_empty() or _playing else str(p.id)
	if key == _pending_key:
		return
	_pending_key = key
	if _claim:
		_claim.hide()
		_claim.queue_free()
		_claim = null
	if key == "":
		return
	var role: String = p.block_role if p.stage == "block" else p.claim
	var who: String = game.claimant_id()
	_claim = Control.new()
	_claim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_claim)
	if role:
		Ambience.aura(_claim, Rect2(422, 264, 116, 134))
		var card := Control.new()
		card.position = Vector2(422, 264)
		card.size = Vector2(116, 134)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_claim.add_child(card)
		UIKit.panel(card, Rect2(Vector2.ZERO, card.size), CREAM, UIKit.EDGE)
		card.add_child(SheetPlayer.create(role + "/idle", true, Rect2(8, 4, 100, 100)))
		UIKit.heading(UIKit.label(card, CoupData.CARDS[role].name, Rect2(0, 104, 116, 26), 18, PANEL))
		UIKit.pop(card, 1.6)
		card.rotation = -0.04
	var words: String = "عندي %s!" % CoupData.CARDS[role].name if role else CoupData.ACTION_NAMES.get(p.action, p.action)
	var at := Vector2(112, 372)
	if who != _me:
		var spot: Vector2 = PLATES[_seat_index(who)]
		# over the speaker's head, clear of the headline and my cards
		at = Vector2(clampf(spot.x + PLATE.x / 2, 90, 870), 78 if spot.y < 200 else 156)
	var bubble := Control.new()
	bubble.position = at - Vector2(86, 17)
	bubble.size = Vector2(172, 34)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_claim.add_child(bubble)
	UIKit.panel(bubble, Rect2(Vector2.ZERO, bubble.size), CREAM, UIKit.INK)
	UIKit.heading(UIKit.label(bubble, words, Rect2(Vector2.ZERO, bubble.size), 20, PANEL))
	UIKit.pop(bubble, 0.3)


func _draw_win() -> void:
	var winner: String = game.state.winner_id
	if winner == "" or _win or _playing or Time.get_ticks_msec() < _hold_until or game.state.has("duel"):
		return
	_win = Control.new()
	_over.add_child(_win)
	_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if game.is_team():
		_draw_team_win()
		return
	var won := winner == _me
	UIKit.panel(_win, Rect2(270, 150, 420, 220), PANEL, GOLD if won else RED)
	var result := UIKit.heading(UIKit.label(_win, "ربحت الطرح!" if won else "%s ربح الطرح" % _name(winner), Rect2(270, 172, 420, 70), 52, GOLD))
	UIKit.kawkab_size(result, 38)
	UIKit.rtl(result)
	var hand: Array = game.player(winner).hand
	var shown := 0
	for card in hand:
		if not card.lost:
			_win.add_child(SheetPlayer.create(card.type + "/idle", true, Rect2(400 + 90 * shown, 244, 80, 80)))
			shown += 1
	UIKit.label(_win, "كارتة الرابح" if shown == 1 else "كوارط الرابح", Rect2(270, 326, 420, 30), 20)
	UIKit.enter(_win, 0.2, Vector2(0, -80))
	Haptics.play("win" if won else "lose")
	if won:
		_rain_coins()


## 1 vs All: the winning side and the cards it has left.
func _draw_team_win() -> void:
	var solo := game.solo_id()
	var solo_won: bool = game.state.winner_id == solo
	var won := game.won(_me)
	UIKit.panel(_win, Rect2(250, 150, 460, 220), PANEL, GOLD if won else RED)
	var title := "الفريق ربح!"
	if solo_won:
		title = "غلبت الكل!" if _me == solo else "%s غلب الكل" % _name(solo)
	elif _me == solo:
		title = "الفريق غلبك"
	elif won:
		title = "ربحتو!"
	var result := UIKit.heading(UIKit.label(_win, title, Rect2(250, 164, 460, 70), 52, GOLD))
	UIKit.kawkab_size(result, 38)
	UIKit.rtl(result)
	var cards: Array = []  # [role, owner]
	for p: Dictionary in game.state.players:
		if (p.id == solo) == solo_won:
			for i in game.live_indices(p):
				cards.append([p.hand[i].type, p.id])
	var left := 480.0 - (86.0 * cards.size() - 6.0) / 2.0
	for i in cards.size():
		var x := left + 86.0 * i
		_win.add_child(SheetPlayer.create(cards[i][0] + "/idle", true, Rect2(x, 240, 80, 80)))
		var owner: String = "إنت" if cards[i][1] == _me else _name(cards[i][1])
		var caption := UIKit.label(_win, owner, Rect2(x - 3, 322, 86, 24), 17)
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.clip_text = true
		caption.size.x = 86
	UIKit.enter(_win, 0.2, Vector2(0, -80))
	Haptics.play("win" if won else "lose")
	if won:
		_rain_coins()


func _rain_coins() -> void:
	for i in 40:
		var coin := _coin(Vector2(randf_range(40, 920), randf_range(-200, -20)))
		var fall := coin.create_tween()
		fall.tween_interval(randf() * 0.8)
		fall.tween_property(coin, "position:y", 560.0, randf_range(0.9, 1.6)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_callback(coin.queue_free)


## Each player's ELO change by their name, once the server has worked it out.
func _show_deltas() -> void:
	if _win == null or _online == null or _win.has_meta("deltas"):
		return
	for p: Dictionary in game.state.players:
		var delta: Variant = _online.delta_of(p.id)
		if delta == null:
			continue
		_win.set_meta("deltas", true)
		var at := Vector2(62, 368)  # above my coins
		if p.id != _me:
			at = PLATES[_seat_index(p.id)] + Vector2(14, -32)
		var box := Rect2(at, Vector2(100, 28))
		UIKit.panel(_win, box, PANEL)
		var line := UIKit.label(_win, "%+d ELO" % delta, box, 22, AccountView.GOOD if delta >= 0 else AccountView.BAD)
		line.text_direction = Control.TEXT_DIRECTION_LTR


## A sprite in the table layer, at the same pixel size as the seats.
func _pixel(sprite: String, at: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = AssetLibrary.ui(sprite)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.size = node.texture.get_size() * Seat.PIXEL
	node.position = at
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(node)
	return node


func _coin(at: Vector2) -> TextureRect:
	var coin := TextureRect.new()
	coin.texture = AssetLibrary.ui("coin")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.size = Vector2(24, 24)
	coin.position = at
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.add_child(coin)
	return coin


## Coins that hop from one spot to another, one after the other.
func _toss(from: Vector2, to: Vector2, count: int) -> void:
	for i in mini(count, 7):
		var coin := _coin(from)
		coin.visible = false
		var arc := func(t: float):
			coin.position = from.lerp(to, t) + Vector2(-12, -12 - sin(t * PI) * 70.0)
		var tween := coin.create_tween()
		tween.tween_interval(0.08 * i)
		tween.tween_callback(coin.show)
		tween.tween_method(arc, 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(coin.queue_free)


func _float(text: String, at: Vector2) -> void:
	var label := UIKit.heading(UIKit.label(_fx, text, Rect2(at - Vector2(40, 16), Vector2(80, 32)), 32,
		Color("8df0a8") if text.begins_with("+") else Color("ff8a75")))
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 34, 0.9)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.3).set_delay(0.6)
	tween.tween_callback(label.queue_free)


func _flash(color: Color) -> void:
	var rect := ColorRect.new()
	rect.color = Color(color, 0.45)
	UIKit.full_screen(rect)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(rect)
	var tween := rect.create_tween()
	tween.tween_property(rect, "modulate:a", 0.0, 0.5)
	tween.tween_callback(rect.queue_free)


## The big shout that slams onto the table.
func _callout(text: String, color: Color) -> void:
	if _menu or not _built:
		return
	var label := UIKit.heading(UIKit.label(_over, text, Rect2(230, 222, 500, 130), 110, color))
	label.add_theme_color_override("font_outline_color", CREAM)
	label.add_theme_constant_override("outline_size", 18)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.pivot_offset = label.size / 2
	label.rotation = -0.12
	label.scale = Vector2.ONE * 3.0
	label.modulate.a = 0.0
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(label, "modulate:a", 1.0, 0.15)
	tween.tween_callback(func():
		_shake = 12.0
		Haptics.play("impact")
		_ripple(label))
	tween.tween_interval(0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(label.queue_free)


## A ripple under the shout. It needs its own copy of the screen to bend.
func _ripple(above: Control) -> void:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_over.add_child(copy)
	_over.move_child(copy, above.get_index())
	var wave := Fx.once(_over, Rect2(-20, -20, 1000, 580), "shockwave", 0.45)
	_over.move_child(wave, above.get_index())
	wave.tree_exited.connect(copy.queue_free)


# ── Effects ───────────────────────────────────────────────────

const BANK := Vector2(340, 300)
const DECK := Vector2(600, 300)


func _remember(text: String, kind := "notice") -> void:
	text = _marked(text)
	if not _history.is_empty() and _history.back()[0] == text:
		return
	_history.append([text, kind])
	if _history.size() > 60:
		_history.pop_front()


## A soft cut between screens.
func _fade() -> void:
	var black := ColorRect.new()
	black.color = UIKit.INK
	UIKit.full_screen(black)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	var tween := black.create_tween()
	tween.tween_property(black, "modulate:a", 0.0, 0.35)
	tween.tween_callback(black.queue_free)


## After the shout, the claimed card turns over: was it a bluff?
func _reveal_challenge(challenge: Dictionary) -> void:
	var honest: bool = challenge.honest
	var hold := 3300 if honest else 4700  # a caught bluff gets longer on screen
	_hold_until = Time.get_ticks_msec() + hold
	get_tree().create_timer((hold + 100) / 1000.0).timeout.connect(func(): _dirty = true)
	var loser: String = challenge.challenger if honest else challenge.claimant
	var who := func(id: String) -> String: return "إنت" if id == _me else _name(id)
	# Good or bad for me. Watching others, catching a bluff is the good one.
	var good: bool = loser != _me if _me in [challenge.challenger, challenge.claimant] else not honest
	if game.is_team():  # my side losing a card is bad news even when it is not mine
		good = loser != _me and not game.same_side(_me, loser)
	var headline := "طلع صادق!" if honest else "كان يبوّع!"
	if challenge.challenger == _me:
		headline = "غلطت!" if honest else "شدّيتو يبوّع!"
	elif challenge.claimant == _me:
		headline = "طلعت صادق!" if honest else "شدّوك تبوّع!"
	var box := Control.new()
	box.size = Vector2(960, 540)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	_over.add_child(box)
	var panel := UIKit.panel(box, Rect2(290, 92, 380, 302), PANEL, GOLD)
	UIKit.rtl(UIKit.heading(UIKit.label(box, "%s كذّب: %s" % [who.call(challenge.challenger), who.call(challenge.claimant)],
		Rect2(290, 100, 380, 36), 26)))
	var card := Control.new()
	card.position = Vector2(418, 142)
	card.size = Vector2(124, 154)
	card.pivot_offset = card.size / 2
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(card)
	UIKit.panel(card, Rect2(Vector2.ZERO, card.size), Color("641f1a"), UIKit.BRASS)
	UIKit.heading(UIKit.label(card, "؟", Rect2(Vector2.ZERO, card.size), 80, GOLD))
	var flip := func():
		for child in card.get_children():
			child.hide()
		UIKit.panel(card, Rect2(Vector2.ZERO, card.size), CREAM, GREEN if good else RED)
		card.add_child(SheetPlayer.create(challenge.role + "/idle", true, Rect2(8, 6, 108, 112)))
		UIKit.heading(UIKit.label(card, CoupData.CARDS[challenge.role].name, Rect2(0, 120, 124, 28), 20, PANEL))
		if not honest:
			UIKit.heading(UIKit.label(card, "✗", Rect2(0, 0, 124, 124), 120, Color("ff3a28")))
		Fx.once(card, Rect2(Vector2.ZERO, card.size), "sweep", 0.7,
			{"tint": Color("ffd970") if good else Color("ff5a48")})
	var verdict := func():
		var title := UIKit.heading(UIKit.label(box, headline, Rect2(290, 302, 380, 44),
			40, Color("9be8b4") if good else Color("ff8a75")))
		UIKit.pop(title, 1.8)
		var line := "إنت تخسر كارتة" if loser == _me else "%s يخسر كارتة" % _name(loser)
		UIKit.rtl(UIKit.label(box, line, Rect2(290, 348, 380, 34), 24))
		panel.add_theme_stylebox_override("panel",
			UIKit.style(Color("173a2a") if good else Color("4a1512"), GOLD if good else Color("ff3a28"), 6))
		if good:
			_celebrate(box, card)
		else:
			_sting(box, card)
	var tween := box.create_tween()
	tween.tween_interval(0.9)
	tween.tween_property(box, "modulate:a", 1.0, 0.15)
	tween.tween_interval(0.45)
	tween.tween_property(card, "scale:x", 0.0, 0.14)
	tween.tween_callback(flip)
	tween.tween_property(card, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if honest:
		tween.tween_callback(verdict)
		tween.tween_interval(1.4)
	else:
		tween.tween_interval(0.35)  # a look at the crossed-out card first
		tween.tween_callback(_caught.bind(box, challenge, headline, good))
		tween.tween_interval(2.4)
	tween.tween_property(box, "modulate:a", 0.0, 0.25)
	tween.tween_callback(box.queue_free)


## The moment the game is named for: a caught bluff takes over the whole screen.
## A tap skips it, and nothing underneath can be pressed by accident meanwhile.
func _caught(box: Control, challenge: Dictionary, headline: String, good: bool) -> void:
	var mine: bool = challenge.claimant == _me
	var burst := ColorRect.new()
	burst.position = -UIKit.margin - Vector2(30, 30)  # spare edge for the shake
	burst.size = UIKit.CANVAS + UIKit.margin * 2.0 + Vector2(60, 60)
	burst.material = Fx.material("caught",
		{"centre": Vector2(480, 185) - burst.position, "tint": Color("1f6b45") if good else RED})
	burst.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			box.queue_free())
	box.add_child(burst)
	Fx.animate(burst, 0.22)

	# coins and cards come flying back up
	for kind: String in ["coin", "card_back"]:
		var spew := CPUParticles2D.new()
		spew.texture = AssetLibrary.ui(kind)
		spew.position = Vector2(480, 250)
		spew.one_shot = true
		spew.explosiveness = 0.85
		spew.amount = 45 if kind == "coin" else 16
		spew.lifetime = 1.8
		spew.direction = Vector2.UP
		spew.spread = 75.0
		spew.initial_velocity_min = 320.0
		spew.initial_velocity_max = 680.0
		spew.gravity = Vector2(0, 900)
		spew.angular_velocity_min = -360.0
		spew.angular_velocity_max = 360.0
		spew.scale_amount_min = 2.0
		spew.scale_amount_max = 4.0
		box.add_child(spew)
		spew.emitting = true

	# the card they claimed, struck out
	var claimed := TextureRect.new()
	claimed.texture = AssetLibrary.icon(challenge.role)
	claimed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	claimed.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	claimed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	claimed.position = Vector2(66, 110)
	claimed.size = Vector2(128, 146)
	claimed.pivot_offset = claimed.size / 2
	claimed.rotation = -0.16
	box.add_child(claimed)
	UIKit.heading(UIKit.label(claimed, "✗", Rect2(0, 0, 128, 146), 150, Color("ff3a28")))

	var word := UIKit.heading(UIKit.label(box, "بوّع!", Rect2(180, 50, 600, 260), 210, GOLD))
	word.add_theme_color_override("font_outline_color", UIKit.INK)
	word.add_theme_constant_override("outline_size", 28)
	word.add_theme_color_override("font_shadow_color", RED)
	word.add_theme_constant_override("shadow_offset_x", 9)
	word.add_theme_constant_override("shadow_offset_y", 11)
	word.add_theme_constant_override("shadow_outline_size", 28)
	word.pivot_offset = word.size / 2
	word.rotation = -0.08
	word.scale = Vector2.ONE * 4.0
	var slam := word.create_tween()
	slam.tween_property(word, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	slam.tween_callback(func():
		_shake = 22.0
		_audio.play("caught")
		Haptics.play("win" if good else "lose"))
	# it heaves, as the name says
	for squash: Vector2 in [Vector2(1.22, 0.8), Vector2(0.88, 1.15), Vector2(1.1, 0.92), Vector2.ONE]:
		slam.tween_property(word, "scale", squash, 0.12).set_trans(Tween.TRANS_SINE)

	var banner := UIKit.panel(box, Rect2(-80, 316, 1120, 84), CREAM, UIKit.INK)
	banner.pivot_offset = banner.size / 2
	banner.rotation = -0.035
	var shame := "تڨبضت تبوّع!" if mine else "%s تڨبض يبوّع!" % UIKit.ltr(_name(challenge.claimant))
	var line := UIKit.rtl(UIKit.heading(UIKit.label(banner, shame, Rect2(80, 0, 960, 82), 62, UIKit.INK)))
	UIKit.kawkab_size(line, 52)
	banner.position.x = -1200.0
	banner.create_tween().tween_property(banner, "position:x", -80.0, 0.25).set_delay(0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var card_name: String = CoupData.CARDS[challenge.role].name
	var detail := "قلت عندك %s وما عندكش: تخسر كارتة" % card_name if mine \
		else "قال عندو %s وما عندوش: يخسر كارتة" % card_name
	UIKit.rtl(UIKit.label(box, detail, Rect2(80, 420, 800, 44), 32))
	UIKit.rtl(UIKit.label(box, headline, Rect2(80, 466, 800, 40), 28, GOLD))


## A challenge that went my way: the card jumps and gold bursts out of it.
func _celebrate(box: Control, card: Control) -> void:
	_audio.play("win")
	Haptics.play("win")
	UIKit.pop(card, 1.35)
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	colors.colors = PackedColorArray([GOLD, CREAM, Color("9be8b4")])
	var burst := CPUParticles2D.new()
	burst.position = card.position + card.size / 2
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = 70
	burst.lifetime = 1.3
	burst.direction = Vector2.UP
	burst.spread = 80.0
	burst.initial_velocity_min = 220.0
	burst.initial_velocity_max = 460.0
	burst.gravity = Vector2(0, 560)
	burst.scale_amount_min = 4.0
	burst.scale_amount_max = 9.0
	burst.color_initial_ramp = colors
	box.add_child(burst)
	burst.emitting = true


## A challenge that went against me: red edges, a hard shake and the card sags.
func _sting(box: Control, card: Control) -> void:
	_audio.play("lose")
	Haptics.play("lose")
	_shake = 18.0
	UIKit.shake(box)
	var edge := ColorRect.new()
	edge.size = box.size
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := Fx.material("danger")
	edge.material = look
	box.add_child(edge)
	box.move_child(edge, 0)
	edge.create_tween().tween_method(
		func(value: float): look.set_shader_parameter("strength", value), 1.0, 0.45, 1.0)
	var sag := card.create_tween().set_parallel()
	sag.tween_property(card, "rotation", 0.16, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	sag.tween_property(card, "position:y", card.position.y + 6.0, 0.35)
	sag.tween_property(card, "modulate", Color(0.65, 0.55, 0.55), 0.35)


## Everyone but me, in turn order starting after me.
func _others() -> Array:
	var list: Array = game.state.players
	var mine := 0
	for i in list.size():
		if list[i].id == _me:
			mine = i
	var out: Array = []
	for n in range(1, list.size()):
		out.append(list[(mine + n) % list.size()])
	return out


func _seat_index(id: String) -> int:
	var others := _others()
	for i in others.size():
		if others[i].id == id:
			return SEAT_PICK[others.size() - 1][i]
	return 2


## Where an effect lands for a player: by their seat, or by my coins or cards.
func _point(id: String, cards := false) -> Vector2:
	if id == _me:
		return Vector2(790, 345) if cards else Vector2(112, 380)
	return SEAT_CARDS[_seat_index(id)]


func _fly(anim: String, from: Vector2, to: Vector2) -> void:
	var box := Vector2(125, 100)
	var effect := SheetPlayer.create("fx/" + anim, false, Rect2(from - box / 2, box))
	_fx.add_child(effect)
	if SOUNDS.has(anim):
		_audio.play(SOUNDS[anim])
	effect.finished.connect(effect.queue_free)
	effect.create_tween().tween_property(effect, "position", to - box / 2, 0.5).set_trans(Tween.TRANS_SINE)


## Compares the table with the last look and animates whatever moved.
func _animate_changes() -> void:
	if not _built:
		return
	var now := {}
	for p in game.state.players:
		now[p.id] = {"coins": p.coins, "live": game.live_indices(p).size(),
			"cards": p.hand.map(func(c): return c.type)}
	var exchanger: String = game.state.pending_exchange.get("player_id", "")
	if _seen.is_empty():
		for id in now:
			_toss(BANK, _point(id), now[id].coins if game.state.has("duel") or game.is_team() else 2)
			_fly("card_draw" if now[id].cards.size() == 1 else "two_cards_draw", DECK, _point(id, true))
	else:
		var gained: Array = []
		var paid: Array = []
		for id in now:
			var change: int = now[id].coins - _seen[id].coins
			if change > 0:
				gained.append([id, change])
			elif change < 0:
				paid.append(id)
			if now[id].live < _seen[id].live:
				_fly("sword_swing", _point(id, true), _point(id, true))
			elif now[id].cards != _seen[id].cards and id != _exchanger:
				_fly("card_draw", DECK, _point(id, true))
		for gain in gained:
			_toss(_point(paid[0]) if not paid.is_empty() else BANK, _point(gain[0]), gain[1])
			if paid.is_empty():
				_fly("coins_pickup" if gain[1] == 1 else "coin_stack_collect", BANK, _point(gain[0]))
			else:
				_fly("hand_take_coins", _point(paid[0]), _point(gain[0]))
		if gained.is_empty():
			for id in paid:
				_fly("hand_give_coin", _point(id), BANK)
		if exchanger != "" and exchanger != _exchanger:
			_fly("deck_pickup", DECK, _point(exchanger, true))
	_seen = now
	_exchanger = exchanger
	var winner: String = game.state.winner_id
	var turn: String = winner + "!" if winner else game.current_player().id
	if turn != _turn:
		_turn = turn
		if winner:
			_audio.play("win" if game.won(_me) else "lose")
		elif turn == _me:
			_audio.play("turn")
			Haptics.play("turn")
			UIKit.pop(_header, 1.3)


# ── Controls ──────────────────────────────────────────────────

## Rebuilt only when the choices change, so a tap is never swallowed by a redraw.
func _draw_controls() -> void:
	var s: Dictionary = game.state
	var kind := "wait"
	if s.winner_id != "":
		kind = "over"
	elif game.between_rounds():
		kind = "between"  # the round result covers the table
	elif _playing or not game.is_alive(_me) or (_online and _online.waiting()):
		kind = "wait"
	elif s.pending_exchange.get("player_id", "") == _me:
		kind = "exchange"
	elif _card_prompt() != "":
		kind = _card_prompt()
	elif s.pending_inspect.get("actor_id", "") == _me and s.pending_inspect.hand_index >= 0:
		kind = "inspect"
	elif s.pending_jester.get("actor_id", "") == _me:
		kind = "jester"
	elif s.pending_share.get("actor_id", "") == _me and game.share_ready():
		kind = "share"
	elif not s.pending_estate.is_empty() and _me not in s.pending_estate.passed:
		kind = "estate"
	elif not s.pending_reactive_tax.is_empty() and s.pending_reactive_tax.actor_id != _me \
			and _me not in s.pending_reactive_tax.passed and not game.same_side(_me, s.pending_reactive_tax.actor_id):
		kind = "reactive"
	elif _mode == "taxRole":
		kind = "taxRole"
	elif _mode != "":
		kind = "target"
	elif not s.pending.is_empty():
		kind = "respond"
	elif not game.is_busy() and game.current_player().id == _me:
		kind = "act"
	var key := str([kind, _mode, _picked, s.turn_no, s.pending.get("id", ""), s.pending.get("passes", []),
		game.player(_me).coins, game.player(_me).hand, _covered, _loss_pick, _online != null and _online.is_host,
		s.pending_inspect.get("hand_index", -1), s.pending_share.get("choices", {}).size(),
		s.pending_estate.get("eliminated_id", ""), s.pending_reactive_tax.get("actor_id", "")])
	if key == _controls_key:
		return
	var fresh := kind != _controls_kind
	_controls_key = key
	_controls_kind = kind
	_close_help()
	for child in _actions.get_children():
		child.hide()
		child.queue_free()
	match kind:
		"over":
			if _online == null:
				_button("لعبة جديدة", Rect2(224, 440, 388, 70), GREEN, _new_game, 34)
			elif _online.is_host:
				_button("عاود انده", Rect2(224, 440, 388, 70), GREEN, _online.back_to_lobby, 34)
			else:
				_notice("⏳ نستناو مولى الروم...")
		"wait":
			var out := "إنت خرجت، تفرّج"
			if game.is_team() and _me != game.solo_id():
				out = "خرجت، فريقك مازال يلعب"
			_notice(out if not game.is_alive(_me) else "استنّى...")
		"exchange":
			_draw_exchange()
		"loss", "show", "give":
			_draw_pick(kind)
			if fresh:
				Haptics.play("error" if kind == "loss" else "turn")
		"inspect":
			_draw_inspect()
		"jester":
			_draw_jester()
		"share":
			_draw_share()
		"estate":
			_draw_estate()
		"reactive":
			_draw_reactive()
		"taxRole":
			_draw_tax_roles()
		"target":
			_notice("انزل على لاعب", ORANGE)
			_button("بطّل", Rect2(224, 476, 388, 56), GREY, func():
				_mode = ""
				_dirty = true)
		"respond":
			_draw_responses()
		"act":
			_draw_actions()
	if fresh:
		var i := 0
		for child in _actions.get_children():
			if child is Button and kind not in ["exchange", "inspect", "jester", "share"]:
				UIKit.enter(child, 0.03 * i)
				i += 1


func _button(text: String, rect: Rect2, color: Color, on_press: Callable, font_size := 22) -> Button:
	return UIKit.button(_actions, text, rect, color, on_press, font_size)


func _notice(text: String, fill := PANEL) -> void:
	UIKit.panel(_actions, Rect2(224, 420, 388, 48), fill)
	UIKit.heading(UIKit.label(_actions, text, Rect2(224, 420, 388, 46), 28))


## Actions that can't be used still answer a tap with the reason, and holding
## any action explains it. A tag says whether using it would be a bluff.
func _draw_actions() -> void:
	var order: Array = game.actions_in_play()  # depends on the cards in this game
	order.erase("assassinate")
	order.insert(3, "assassinate")
	var mine: Array = game.player(_me).hand.filter(func(c): return not c.lost).map(func(c): return c.type)
	for i in order.size():
		var action: String = order[i]
		var box := Rect2(521 - 99 * (i % 4), 408 + 66 * (i / 4), 91, 58)
		if action == "coup" and order.size() == 7:  # the Inquisitor's two actions fill that space
			box = Rect2(224, 474, 190, 58)
		var usable := game.can_start(action)
		var color: Color = COLORS.get(action, GREY)
		var text: String = LABELS[action].format(game.thresholds())
		if action == "speculatorGamble":
			text += " +%d" % mini(game.player(_me).coins, 5)
		var button := _button(text, box, color if usable else color.darkened(0.55), Callable())
		if not usable:
			button.add_theme_color_override("font_color", Color(CREAM, 0.45))
		var claim := game.claim_for(action)
		if claim != "" and usable:
			_bluff_tag(button, claim in mine)
		var held := [false]
		button.button_down.connect(func():
			held[0] = false
			get_tree().create_timer(0.45).timeout.connect(func():
				if is_instance_valid(button) and button.button_pressed:
					held[0] = true
					Haptics.play("select")
					_show_help(action)))
		button.button_up.connect(_close_help)
		button.pressed.connect(func():
			if held[0]:
				return
			if usable:
				_on_action(action)
				return
			Haptics.play("error")
			UIKit.shake(button)
			var th := game.thresholds()
			var why := "عندك برشا فلوس: لازم Coup!"
			if game.player(_me).coins < th.must_coup:
				why = "يلزمك %d فلوس" % th[action]
			_float_note(why))


## Marks a claim button as true or a bluff, unless my cards are face down.
func _bluff_tag(button: Button, honest: bool) -> void:
	if _covered:
		return
	var tag := Rect2(button.size.x - 40, -9, 44, 18)
	UIKit.panel(button, tag, GREEN if honest else Color("5b2a7a"), UIKit.INK)
	UIKit.label(button, "عندك" if honest else "تبويع", tag, 15)


func _holds(role: String) -> bool:
	var hand: Array = game.player(_me).hand
	return hand.any(func(c): return not c.lost and c.type == role)


## Which of my cards the table is waiting for: "loss", "show", "give" or "".
func _card_prompt() -> String:
	var s: Dictionary = game.state
	if s.is_empty() or s.winner_id != "" or not game.is_alive(_me):
		return ""
	if s.pending_loss.get("player_id", "") == _me:
		return "loss"
	if s.pending_inspect.get("target_id", "") == _me and s.pending_inspect.hand_index < 0:
		return "show"
	if not s.pending_share.is_empty() and _me in s.pending_share.opponents and not s.pending_share.choices.has(_me):
		return "give"
	return ""


## Choosing a card takes two taps, so a slip of the finger cannot lose the game.
## The Socialist's victims may pay a coin instead.
func _draw_pick(kind: String) -> void:
	var color := RED if kind == "loss" else ORANGE
	var ask: String = {"loss": "اختار كارتة تخسرها", "show": "اختار كارتة تورّيها",
		"give": "أعطي فلوس ولا كارتة"}[kind]
	var pay: bool = kind == "give" and game.player(_me).coins > 0
	_notice(ask if _loss_pick < 0 else "متأكد؟ تنجم تبدّل اختيارك", color)
	if _loss_pick < 0:
		if pay:
			_button("أعطي 1 فلوس", Rect2(224, 476, 388, 56), GREEN, func():
				_move(["give", "coin", -1, game.state.turn_no]), 28)
		return
	var card_name: String = CoupData.CARDS[game.player(_me).hand[_loss_pick].type].name
	if _covered:
		card_name = "اليمين" if _loss_pick == 0 else "اليسار"
		if game.player(_me).hand.size() == 3:
			card_name = ["اليمين", "الوسط", "اليسار"][_loss_pick]
	var verb: String = {"loss": "خسّر", "show": "ورّي", "give": "أعطي"}[kind]
	var confirm := func():
		if _playing or (_online and _online.waiting()):
			return
		var index := _loss_pick
		_loss_pick = -1
		if kind == "loss":
			_move(["loss", index, game.state.pending_loss.id])
		elif kind == "show":
			_move(["show", index, game.state.turn_no])
		else:
			_move(["give", "card", index, game.state.turn_no])
	_button("%s: %s" % [verb, card_name], Rect2(224, 476, 190 if pay else 388, 56), ORANGE, confirm, 26)
	if pay:
		_button("أعطي فلوس", Rect2(422, 476, 190, 56), GREEN, func():
			_loss_pick = -1
			_move(["give", "coin", -1, game.state.turn_no]), 24)


func _draw_estate() -> void:
	var estate: Dictionary = game.state.pending_estate
	_notice("ميراث: %d فلوس، وتخسر كارتة" % estate.coins)
	var claim := _button("ادعي الكبران", Rect2(224, 476, 190, 56), ORANGE, func():
		_move(["estate", true, game.state.turn_no]), 24)
	_bluff_tag(claim, _holds("lawyer"))
	_button("خليه", Rect2(422, 476, 190, 56), GREY, func():
		_move(["estate", false, game.state.turn_no]), 24)


func _draw_reactive() -> void:
	var offer: Dictionary = game.state.pending_reactive_tax
	_notice("سي فلان: +%d من %s" % [offer.amount, _name(offer.actor_id)])
	var claim := _button("ادعي سي فلان", Rect2(224, 476, 190, 56), ORANGE, func():
		_move(["reactive", true, game.state.turn_no]), 24)
	_bluff_tag(claim, _holds("customsOfficer"))
	_button("خليه", Rect2(422, 476, 190, 56), GREY, func():
		_move(["reactive", false, game.state.turn_no]), 24)


## The Customs Officer picks which of this game's cards to tax.
func _draw_tax_roles() -> void:
	var roles: Array = game.state.roles
	var width := (388.0 - 6 * (roles.size() - 1)) / roles.size()
	for i in roles.size():
		var role: String = roles[i]
		_button(CoupData.CARDS[role].name, Rect2(224 + i * (width + 6), 408, width, 58), ORANGE, func():
			_mode = ""
			_move(["tax", role, game.state.turn_no]), 18)
	_button("بطّل", Rect2(224, 476, 388, 56), GREY, func():
		_mode = ""
		_dirty = true)


func _float_note(text: String) -> void:
	var note := UIKit.label(_over, text, Rect2(224, 368, 388, 34), 28, Color("ffb0a0"))
	var tween := note.create_tween()
	tween.tween_interval(1.0)
	tween.tween_property(note, "modulate:a", 0.0, 0.3)
	tween.tween_callback(note.queue_free)


func _show_help(action: String) -> void:
	_close_help()
	_help = Control.new()
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(_help)
	var data: Dictionary = CoupData.ACTION_HELP[action]
	UIKit.panel(_help, Rect2(170, 192, 620, 198), PANEL, GOLD)
	UIKit.heading(UIKit.label(_help, data.title.format(game.thresholds()), Rect2(170, 198, 620, 36), 28, GOLD))
	UIKit.label(_help, data.text.format(game.thresholds()), Rect2(184, 234, 592, 150), 18)
	UIKit.enter(_help, 0.0, Vector2(0, 14))


func _close_help() -> void:
	if is_instance_valid(_help):
		_help.hide()
		_help.queue_free()
	_help = null


func _draw_responses() -> void:
	var p: Dictionary = game.state.pending
	var options: Array = []
	if _me not in p.passes and game.may_respond(_me):
		options.append(["خليه", GREY, _move.bind(["pass", p.id])])
	if game.can_block(_me):
		for role in p.block_roles:
			options.append(["نسكّرها ب%s" % CoupData.CARDS[role].name, BLUE, _move.bind(["block", role, p.id])])
	if game.can_deflect(_me):
		options.append(["حوّلها (%d)" % CoupData.DEFLECT_COST, GREEN, func():
			_mode = "deflect"
			_mode_key = _moment()
			_dirty = true])
	if game.can_challenge(_me):
		_button("تكذب!", Rect2(224, 408, 388, 60), RED, _move.bind(["challenge", p.id]), 40)
	if options.is_empty():
		var who := game.claimant_id()
		_notice("صاحبك يلعب، استنّى" if game.same_side(_me, who) else "استنّى...")
	var width := (388.0 - 8 * (options.size() - 1)) / maxi(1, options.size())
	for i in options.size():
		_button(options[i][0], Rect2(224 + i * (width + 8), 476, width, 56), options[i][1], options[i][2], 20)


## A spread of cards in the middle of the table. marks are captions under cards.
func _draw_spread(title: String, roles: Array, selected: Array, marks: Dictionary, on_tap: Callable,
		hold_at := Rect2(646, 376, 150, 64)) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.82)
	UIKit.full_screen(shade)
	_actions.add_child(shade)
	UIKit.rtl(UIKit.heading(UIKit.label(_actions, title, Rect2(100, 92, 760, 50), 32, GOLD)))
	var left: float = 480.0 - roles.size() * 68.0
	var faces: Array = []
	for i in roles.size():
		var role: String = roles[i]
		var on: bool = i in selected
		var card := _button("", Rect2(left + 136 * i + 6, 164 if on else 184, 124, 164),
			GREEN if on else PANEL, on_tap.bind(i))
		var face := Control.new()
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(SheetPlayer.create(role + "/idle", true, Rect2(8, 8, 108, 118)))
		UIKit.heading(UIKit.label(face, CoupData.CARDS[role].name, Rect2(0, 128, 124, 28), 22))
		face.visible = not _covered
		card.add_child(face)
		var back := UIKit.heading(UIKit.label(card, "؟", Rect2(0, 0, 124, 164), 72, GOLD))
		back.visible = _covered
		faces.append([face, back])
		if marks.has(i):
			UIKit.rtl(UIKit.label(_actions, marks[i], Rect2(left + 136 * i, 350, 136, 24), 18))
	if _covered:
		var look := _button("شدّ باش تشوف", hold_at, GREY, Callable(), 22)
		var reveal := func(on: bool):
			for pair in faces:
				pair[0].visible = on
				pair[1].visible = not on
		look.button_down.connect(reveal.bind(true))
		look.button_up.connect(reveal.bind(false))


## Ambassador and Inquisitor: keep as many cards as I had.
func _draw_exchange() -> void:
	var ex: Dictionary = game.state.pending_exchange
	_draw_spread("اختار %d تخليهم معاك" % ex.keep, ex.pool, _picked, {}, _toggle_pick.bind(ex.keep))
	var confirm := _button("خلّي %d" % ex.keep, Rect2(330, 376, 300, 64), ORANGE, func():
		var chosen := _picked.duplicate()
		_picked.clear()
		_move(["exchange", chosen, ex.id]), 32)
	confirm.disabled = _picked.size() != ex.keep


## Inquisitor: see the card the target chose, then leave it or make them swap it.
func _draw_inspect() -> void:
	var insp: Dictionary = game.state.pending_inspect
	var nothing := func(_i: int): pass  # only one card, nothing to choose
	_draw_spread("كارطة %s" % _name(insp.target_id), [insp.card_type], [], {}, nothing, Rect2(730, 376, 150, 64))
	_button("خلّيها", Rect2(250, 376, 220, 64), GREY, func():
		_move(["inspect", false, game.state.turn_no]), 30)
	_button("بدّلهالو", Rect2(490, 376, 220, 64), ORANGE, func():
		_move(["inspect", true, game.state.turn_no]), 30)


## Jester: one card goes to the target, one to the deck, I keep the rest.
func _draw_jester() -> void:
	var jester: Dictionary = game.state.pending_jester
	var hand: Array = game.player(_me).hand
	var pool: Array = game.live_indices(game.player(_me)).map(func(i): return hand[i].type) + jester.temps
	var marks := {}
	if _picked.size() > 0:
		marks[_picked[0]] = "لـ%s" % _name(jester.target_id)
	if _picked.size() > 1:
		marks[_picked[1]] = "للدكّة"
	var title: String = "الكارطة الي ترجع لـ%s" % _name(jester.target_id) if _picked.is_empty() else "الكارطة الي ترجع للدكّة"
	_draw_spread(title, pool, _picked, marks, _toggle_pick.bind(2))
	var confirm := _button("أكّد", Rect2(330, 376, 300, 64), ORANGE, func():
		var chosen := _picked.duplicate()
		_picked.clear()
		_move(["jester", chosen[0], chosen[1], game.state.turn_no]), 32)
	confirm.disabled = _picked.size() != 2


## Socialist: keep as many as I had, at most one of them from the collected cards.
func _draw_share() -> void:
	var share: Dictionary = game.state.pending_share
	var hand: Array = game.player(_me).hand
	var own: Array = game.live_indices(game.player(_me))
	var givers: Array = share.opponents.filter(func(o): return share.choices[o].take == "card")
	var coins: int = share.opponents.size() - givers.size()
	if givers.is_empty():
		_notice("الكل أعطاوك فلوس")
		_button("خوذ %d فلوس" % coins, Rect2(224, 476, 388, 56), ORANGE, func():
			_move(["share", own, [], game.state.turn_no]), 28)
		return
	var pool: Array = own.map(func(i): return hand[i].type)
	var marks := {}
	for giver in givers:
		marks[pool.size()] = "من %s" % _name(giver)
		pool.append(game.player(giver).hand[share.choices[giver].index].type)
	_draw_spread("خلّي %d، وحدة بالأكثر من الي تلمّو" % own.size(), pool, _picked, marks,
		_toggle_pick.bind(own.size(), own.size()))
	var confirm := _button("أكّد", Rect2(330, 376, 300, 64), ORANGE, func():
		var keep: Array = []
		var from: Array = []
		for i in _picked:
			if i < own.size():
				keep.append(own[i])
			else:
				from.append(givers[i - own.size()])
		_picked.clear()
		_move(["share", keep, from, game.state.turn_no]), 32)
	confirm.disabled = _picked.size() != own.size()


# ── Input ─────────────────────────────────────────────────────

func _on_card(index: int) -> void:
	if _card_prompt() != "" and index in game.live_indices(game.player(_me)):
		_loss_pick = index
		Haptics.play("select")
		_dirty = true
		return
	if _covered and not _cards[index].lost:
		_float_note("شدّ على الكارتة باش تشوفها")
		return
	var card: HandCard = _cards[index]
	Haptics.play("tap")
	UIKit.pop(card, 1.08)
	var data: Dictionary = CoupData.CARDS[card.role]
	_close_help()
	_help = Control.new()
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(_help)
	UIKit.panel(_help, Rect2(380, 150, 550, 194), PANEL, GOLD)
	UIKit.label(_help, ("%s\n%s" % [data.attack, data.defense]).format(game.thresholds()), Rect2(394, 156, 522, 182), 18)
	UIKit.enter(_help, 0.0, Vector2(0, 14))
	var shown := _help
	get_tree().create_timer(maxf(3.5, (data.attack + data.defense).length() * 0.05)).timeout.connect(func():
		if is_instance_valid(shown) and shown == _help:
			_close_help())


## Cards from index collected_from on are limited to one of them (Socialist).
func _toggle_pick(index: int, keep: int, collected_from := 1000) -> void:
	if index in _picked:
		_picked.erase(index)
		Haptics.play("select")
		_dirty = true
		return
	if index >= collected_from:
		_picked = _picked.filter(func(i): return i < collected_from)
	if _picked.size() < keep:
		_picked.append(index)
	else:
		_picked.pop_front()  # a full hand swaps the oldest pick
		_picked.append(index)
	Haptics.play("select")
	_dirty = true


func _on_action(action: String) -> void:
	if action == "taxAssignment":
		_mode = "taxRole"
		_mode_key = _moment()
		_dirty = true
	elif action in CoupData.TARGETED:
		_mode = action
		_mode_key = _moment()
		_dirty = true
	else:
		_move(["action", action, "", game.state.turn_no])


func _on_target(id: String) -> void:
	var mode := _mode
	_mode = ""
	_dirty = true
	Haptics.play("select")
	if mode == "deflect":
		_move(["deflect", id, game.state.pending.get("id", "")])
	else:
		_move(["action", mode, id, game.state.turn_no])


func _move(move: Array) -> void:
	if _online:
		_online.send(move)
	else:
		game.apply(_me, move)
	_dirty = true


func _moment() -> String:
	return "%d/%s" % [game.state.turn_no, game.state.pending.get("id", "")]
