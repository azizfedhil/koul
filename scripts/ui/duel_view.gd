extends Control
## The screens only 1v1 has: choosing a pair, and the result of a round or match.
## The rounds themselves are played on the ordinary table.

signal changed  # redraw me
signal picked(pair: Array)
signal first_chosen(id: String)
signal read  # vs a bot: the result has been seen, so the bot may go on
signal leave
signal help

const NAME := "\u200E1v1\u200E"  # stays "1v1" inside Arabic text
const RULES := [
	"لاعب ضد لاعب، أحسن من 3 جولات.",
	"كل واحد عندو 5 كوارط متاعو: يختار زوز في السر، والثالثة تجيه عشوائية.",
	"3 أرواح لكل لاعب. الأول يبدا بفلوس واحد والثاني بزوز.",
	"ما تنجمش تاخو نفس الزوز جولتين ورا بعضهم.",
	"بعد كل جولة تبان اختيارات الزوز، والخاسر يختار شكون يبدا الجاية.",
	"مع كوارط زايدة: القرعة تختار كارتة من كل مجموعة، وتبقى هي ذاتها الماتش الكل.",
]
const RATING := "اونلاين: الـELO يتحسب مرة على الماتش، مضروب في 1.75."

var _key := ""
var _entered := ""  # the result that has already slid in
var _choice: Array = []  # my pair, before it is sent
var _round := 0
var _bar: ColorRect


func _init() -> void:
	size = UIKit.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func clear() -> void:
	_key = ""
	_bar = null
	for child in get_children():
		child.hide()
		child.queue_free()


## A new match: forget the choices made in the last one.
func reset() -> void:
	clear()
	_entered = ""
	_choice.clear()
	_round = 0


func tick(s: Dictionary) -> void:
	if is_instance_valid(_bar) and s.has("duel"):
		_bar.size.x = 440.0 * clampf(s.duel.time_left / CoupGame.DUEL_SECONDS, 0.0, 1.0)


# ── Choosing a pair ───────────────────────────────────────────

func show_pick(game: CoupGame, me: String, waiting: bool, status: String) -> void:
	var duel: Dictionary = game.state.duel
	if duel.round != _round:
		_round = duel.round
		_choice.clear()
	var foe := _foe(game, me)
	var locked: bool = waiting or duel.picks.has(me)
	if not _fresh(str(["pick", duel.round, duel.first, duel.picks.keys(), _choice, locked, status])):
		return
	_shade()
	UIKit.button(self, "اخرج", Rect2(8, 8, 96, 36), UIKit.CHECHIA, leave.emit, 20)
	UIKit.button(self, "كيفاش؟", Rect2(112, 8, 96, 36), UIKit.SLATE, help.emit, 20)
	_score(game, me, Rect2(652, 8, 300, 36))
	UIKit.rtl(UIKit.heading(UIKit.label(self, "%s: الجولة %d من 3" % [NAME, duel.round], Rect2(180, 48, 600, 44), 36, UIKit.BRASS)))
	var order: String = "إنت تبدا وعندك فلوس واحد، و%s عندو زوز." % _name(game, foe) if duel.first == me \
		else "%s يبدا وعندو فلوس واحد، وإنت عندك زوز." % _name(game, foe)
	UIKit.rtl(UIKit.label(self, order, Rect2(100, 94, 760, 30), 22))
	UIKit.rtl(UIKit.label(self, "اختار زوز كوارط في السر، والثالثة تجيك عشوائية", Rect2(100, 124, 760, 28), 20))

	var chosen: Array = duel.picks.get(me, _choice)
	var mine: Array = duel.last.get(me, [])
	var roles: Array = game.state.roles
	for i in roles.size():
		var role: String = roles[i]
		var on: bool = role in chosen
		var at: int = 146 + 136 * i
		var card := UIKit.button(self, "", Rect2(at, 160 if on else 174, 124, 164),
			UIKit.MINT if on else UIKit.WALNUT, Callable() if locked else _toggle.bind(role))
		card.add_child(SheetPlayer.create(role + "/idle", true, Rect2(8, 8, 108, 118)))
		UIKit.heading(UIKit.label(card, CoupData.CARDS[role].name, Rect2(0, 128, 124, 28), 22))
		if locked:
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not on:
				card.modulate = Color(0.55, 0.5, 0.5)
		if role in mine:
			UIKit.label(self, "آخر مرة", Rect2(at, 340, 124, 22), 17, UIKit.BRASS)

	# last round's pairs are public
	if not duel.last.is_empty():
		UIKit.panel(self, Rect2(116, 366, 728, 32))
		UIKit.rtl(UIKit.label(self, "إنت خذيت: %s" % _pair(mine), Rect2(482, 366, 358, 30), 19))
		UIKit.rtl(UIKit.label(self, "%s خذا: %s" % [_name(game, foe), _pair(duel.last.get(foe, []))],
			Rect2(120, 366, 358, 30), 19))
	_timer(406)

	if locked:
		UIKit.panel(self, Rect2(266, 422, 428, 52))
		UIKit.rtl(UIKit.heading(UIKit.label(self, "نستناو %s يختار..." % _name(game, foe), Rect2(266, 422, 428, 50), 26)))
	else:
		var repeat: bool = _choice.size() == 2 and game.is_repeat(me, _choice)
		var text := "أكّد"
		if _choice.size() < 2:
			text = "اختار زوز" if _choice.is_empty() else "زيد وحدة"
		elif repeat:
			text = "نفس الزوز متاع المرة الي فاتت"
		var confirm := UIKit.button(self, text, Rect2(290, 420, 380, 62), UIKit.AMBER,
			func(): picked.emit(_choice.duplicate()), 22 if repeat else 32)
		confirm.disabled = _choice.size() != 2 or repeat
		if duel.picks.has(foe):
			UIKit.rtl(UIKit.label(self, "✓ %s اختار" % _name(game, foe), Rect2(266, 490, 428, 28), 20, Color("8df0a8")))
	if status != "":
		UIKit.panel(self, Rect2(250, 8, 390, 36), UIKit.CHECHIA, UIKit.PARCHMENT)
		UIKit.rtl(UIKit.label(self, status, Rect2(250, 8, 390, 36), 19))


func _toggle(role: String) -> void:
	if role in _choice:
		_choice.erase(role)
	else:
		if _choice.size() == 2:
			_choice.pop_front()  # a full pair swaps the older card
		_choice.append(role)
	Haptics.play("select")
	changed.emit()


# ── Results ───────────────────────────────────────────────────

## After a round the loser chooses who starts. After the match the table's own
## buttons sit underneath, so nothing here may cover them.
func show_result(game: CoupGame, me: String, waiting: bool, ask_next: bool, delta: Variant) -> void:
	var duel: Dictionary = game.state.duel
	var done: bool = duel.phase == "done"
	if not _fresh(str(["result", duel.round, duel.phase, waiting, ask_next, delta])):
		return
	var foe := _foe(game, me)
	var won: bool = game.state.winner_id == me if done else duel.loser != me
	if not done:
		_shade()
	var box := Control.new()
	box.size = UIKit.CANVAS
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	# shorter at the end of a match, to stay clear of my cards
	UIKit.panel(box, Rect2(210, 24, 540, 372 if done else 396), UIKit.WALNUT, UIKit.BRASS if won else UIKit.CHECHIA)
	var title := "ربحت الماتش!" if done else "ربحت الجولة!"
	if not won:
		title = "خسرت الماتش" if done else "خسرت الجولة"
	UIKit.rtl(UIKit.heading(UIKit.label(box, title, Rect2(296, 30, 368, 56), 44, UIKit.BRASS)))
	_score(game, me, Rect2(300, 90, 360, 32), box)
	UIKit.rtl(UIKit.label(box, "كل واحد شنوة خذا في الجولة هاذي", Rect2(210, 126, 540, 26), 19))
	for side in [[me, 496], [foe, 262]]:
		var id: String = side[0]
		var x: int = side[1]
		UIKit.rtl(UIKit.heading(UIKit.label(box, "إنت" if id == me else _name(game, id), Rect2(x, 154, 202, 26), 22)))
		var pair: Array = duel.last.get(id, [])
		for k in pair.size():
			_mini_card(box, pair[k], Vector2(x + 106 * k, 182))

	if done:
		if delta != null:
			var line := UIKit.label(box, "%+d ELO" % delta, Rect2(380, 320, 200, 44), 36,
				AccountView.GOOD if delta >= 0 else AccountView.BAD)
			line.text_direction = Control.TEXT_DIRECTION_LTR
	elif duel.loser == me:
		UIKit.button(box, "اخرج", Rect2(222, 36, 72, 34), UIKit.SLATE, leave.emit, 20)
		UIKit.rtl(UIKit.label(box, "شكون يبدا الجولة الجاية؟", Rect2(210, 306, 540, 32), 24))
		var mine := UIKit.button(box, "أنا نبدا (فلوس واحد)", Rect2(490, 342, 244, 60), UIKit.MINT,
			func(): first_chosen.emit(me), 22)
		var theirs := UIKit.button(box, "%s يبدا (أنا ناخو 2)" % _name(game, foe), Rect2(226, 342, 244, 60), UIKit.AMBER,
			func(): first_chosen.emit(foe), 22)
		for button: Button in [mine, theirs]:
			button.text_direction = Control.TEXT_DIRECTION_RTL
			button.disabled = waiting
		_timer(410, box)
	else:
		UIKit.button(box, "اخرج", Rect2(222, 36, 72, 34), UIKit.SLATE, leave.emit, 20)
		UIKit.rtl(UIKit.label(box, "%s يختار شكون يبدا الجولة الجاية" % _name(game, foe), Rect2(210, 308, 540, 32), 24))
		if ask_next:
			UIKit.button(box, "كمّل", Rect2(380, 344, 200, 58), UIKit.MINT, read.emit, 30)

	var moment := "%d/%s" % [duel.round, duel.phase]
	if moment != _entered:
		_entered = moment
		UIKit.enter(box, 0.0, Vector2(0, -60))


func _mini_card(parent: Control, role: String, at: Vector2) -> void:
	var card := Control.new()
	card.position = at
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(card)
	UIKit.panel(card, Rect2(0, 0, 96, 114), UIKit.PARCHMENT, UIKit.EDGE)
	card.add_child(SheetPlayer.create(role + "/idle", true, Rect2(8, 6, 80, 80)))
	var caption := UIKit.heading(UIKit.label(card, CoupData.CARDS[role].name, Rect2(0, 86, 96, 26), 17, UIKit.WALNUT))
	UIKit.kawkab_size(caption, 15)


# ── Parts ─────────────────────────────────────────────────────

## Rebuilt only when something shown changes, so a tap is never swallowed.
func _fresh(key: String) -> bool:
	if key == _key:
		return false
	clear()
	_key = key
	return true


func _shade() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	UIKit.full_screen(shade)
	add_child(shade)


func _timer(y: float, parent: Control = null) -> void:
	if parent == null:
		parent = self
	var track := ColorRect.new()
	track.color = Color(UIKit.INK, 0.7)
	track.position = Vector2(260, y)
	track.size = Vector2(440, 6)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(track)
	_bar = ColorRect.new()
	_bar.color = UIKit.BRASS
	_bar.position = track.position
	_bar.size = track.size
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_bar)


func _score(game: CoupGame, me: String, rect: Rect2, parent: Control = null) -> void:
	if parent == null:
		parent = self
	var foe := _foe(game, me)
	var wins: Dictionary = game.state.duel.wins
	UIKit.panel(parent, rect)
	UIKit.rtl(UIKit.heading(UIKit.label(parent, "إنت: %d  |  %s: %d" % [wins[me], _name(game, foe), wins[foe]], rect, 22, UIKit.BRASS)))


func _foe(game: CoupGame, me: String) -> String:
	for p in game.state.players:
		if p.id != me:
			return p.id
	return ""


func _name(game: CoupGame, id: String) -> String:
	return UIKit.ltr(game.player(id).get("name", ""))


func _pair(roles: Array) -> String:
	return " + ".join(roles.map(func(role): return CoupData.CARDS[role].name))
