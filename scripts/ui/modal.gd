class_name Modal
extends Control
## A window over a dimmed screen. Tapping outside it, or "سكّر", closes it.

signal closed

var panel: Panel


func _init(title: String, box: Rect2) -> void:
	size = Vector2(960, 540)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	UIKit.full_screen(shade)
	shade.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(shade)
	panel = UIKit.panel(self, box, UIKit.WALNUT, UIKit.BRASS)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UIKit.heading(UIKit.label(panel, title, Rect2(0, 8, box.size.x, 42), 36, UIKit.BRASS))
	UIKit.button(panel, "سكّر", Rect2(12, 12, 72, 34), UIKit.SLATE, close, 20)


func _ready() -> void:
	UIKit.enter(panel, 0.0, Vector2(0, 30))


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	hide()
	queue_free()


## on_change is called with the name of the preference that moved.
static func settings(on_change: Callable) -> Modal:
	var modal := Modal.new("الإعدادات", Rect2(220, 12, 520, 516 if OS.has_feature("pc") else 466))
	modal._volume("الموسيقى", "music_volume", 58, on_change)
	modal._volume("الأصوات", "sfx_volume", 112, on_change)
	modal._switch("الاهتزاز", "vibrate", 170, on_change)
	modal._switch("رجّة الشاشة", "shake", 220, on_change)
	modal._switch("خبّي كوارطي من الأول", "hide_cards", 270, on_change)
	modal._switch("تأثير الشاشة القديمة", "crt", 320, on_change)
	modal._font_choice(370, on_change)
	UIKit.label(modal.panel, "كي الكوارط مخبية: شدّ على كارتة باش تشوفها", Rect2(20, 422, 480, 34), 19)
	if OS.has_feature("pc"):
		modal._switch("شاشة كاملة (F11)", "fullscreen", 462, on_change)
	return modal


func _volume(title: String, key: String, y: float, on_change: Callable) -> void:
	var prefs: GDScript = Haptics
	UIKit.label(panel, title, Rect2(350, y, 150, 48), 28)
	var slider := HSlider.new()
	slider.position = Vector2(110, y)
	slider.size = Vector2(230, 48)
	slider.max_value = 100
	slider.step = 5
	slider.value = roundf(prefs.get(key) * 100.0)
	panel.add_child(slider)
	var shown := UIKit.label(panel, "%d%%" % slider.value, Rect2(24, y, 74, 48), 26, UIKit.BRASS)
	slider.value_changed.connect(func(value: float):
		prefs.set(key, value / 100.0)
		shown.text = "%d%%" % value
		Haptics.save_prefs()
		on_change.call(key))
	slider.drag_ended.connect(func(_changed: bool): on_change.call(key + "_done"))


func _switch(title: String, key: String, y: float, on_change: Callable) -> void:
	var prefs: GDScript = Haptics
	UIKit.label(panel, title, Rect2(180, y, 320, 44), 26)
	var button := UIKit.button(panel, "", Rect2(40, y, 120, 42), UIKit.SLATE, Callable())
	var draw_state := func():
		var on: bool = prefs.get(key)
		button.text = "إيه ✓" if on else "لا"
		UIKit.paint(button, UIKit.MINT if on else UIKit.SLATE)
	draw_state.call()
	button.pressed.connect(func():
		prefs.set(key, not prefs.get(key))
		Haptics.save_prefs()
		Haptics.play("select")
		draw_state.call()
		on_change.call(key))


## The button shows the name of the font in use; tapping it swaps to the other.
func _font_choice(y: float, on_change: Callable) -> void:
	UIKit.label(panel, "نوع الخط", Rect2(230, y, 270, 44), 26)
	var button := UIKit.button(panel, "", Rect2(30, y, 180, 42), UIKit.SLATE, Callable())
	var draw_state := func(): button.text = "Kawkab Mono" if Haptics.kawkab else "Handjet"
	draw_state.call()
	button.pressed.connect(func():
		Haptics.kawkab = not Haptics.kawkab
		Haptics.save_prefs()
		Haptics.play("select")
		draw_state.call()
		on_change.call("kawkab"))


## Covers everything and cannot be closed: this build is too old to play.
static func update_lock(url: String) -> Control:
	var lock := Control.new()
	lock.size = UIKit.CANVAS
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.95)
	UIKit.full_screen(shade)
	lock.add_child(shade)
	var box := UIKit.panel(lock, Rect2(250, 145, 460, 250), UIKit.WALNUT, UIKit.BRASS)
	UIKit.heading(UIKit.label(box, "تحديث لازم", Rect2(0, 12, 460, 46), 36, UIKit.BRASS))
	UIKit.rtl(UIKit.label(box, "فمّا نسخة جديدة. لازمك تحدّث اللعبة باش تكمّل تلعب.", Rect2(20, 68, 420, 76), 26))
	UIKit.button(lock, "نزّلها", Rect2(370, 308, 220, 60), UIKit.MINT, func(): OS.shell_open(url), 30)
	return lock


static func history(entries: Array) -> Modal:
	var modal := Modal.new("السجل", Rect2(180, 40, 600, 460))
	var list := modal._scroll(Rect2(20, 60, 560, 386))
	for i in range(entries.size() - 1, -1, -1):
		var color := UIKit.PARCHMENT
		if entries[i][1] == "bad":
			color = Color("ff9a88")
		elif entries[i][1] == "good":
			color = Color("9be8b4")
		UIKit.rtl(_line(list, entries[i][0], 20, color))
	return modal


## extra: rules of a game mode, listed first.
static func how_to(roles: Array = CoupData.CLASSIC_ROLES, extra: Array = [], extended_points := false) -> Modal:
	var prices := CoupData.prices(extended_points)
	var modal := Modal.new("كيفاش تلعب", Rect2(160, 30, 640, 480))
	var list := modal._scroll(Rect2(20, 60, 600, 406))
	for rule: String in extra:
		UIKit.rtl(_line(list, rule, 22, UIKit.BRASS))
	for rule in ["تبقى آخر واحد عندو كوارط: هكاكا تربح.",
			"في دورك اختار حركة. تنجم تبوّع وتقول عندك كارتة ما عندكش.",
			"كان واحد قالك «تكذب!» وعندك الكارتة، هو يخسر كارتة. كان ما عندكش، إنت تخسر.",
			"كي يوصلو عندك {must_coup} فلوس، لازمك تعمل Coup.",
			"شدّ على أي حركة باش تعرف شنوة تعمل."]:
		_line(list, rule.format(prices), 22, UIKit.PARCHMENT)
	if extended_points:
		UIKit.rtl(_line(list, "طرح مطوّل: Coup بـ{coup}، الاغتيال بـ{assassinate}، والـELO مضروب في 1.33.".format(prices), 22, UIKit.BRASS))
	var shown: Array = []
	for slot: Array in CoupData.ROLE_SLOTS:
		shown.append_array(slot.filter(func(r): return r in roles))
	for role in shown:
		var data: Dictionary = CoupData.CARDS[role]
		UIKit.heading(_line(list, data.name, 30, UIKit.BRASS))
		_line(list, ("%s\n%s" % [data.attack, data.defense]).format(prices), 20, UIKit.PARCHMENT)
	return modal


## Every card in the deck, each family in its own colour. Tapping one explains it.
static func gallery(extended: bool, extended_points := false) -> Modal:
	var modal := Modal.new("الكوارط", Rect2(60, 18, 840, 504))
	var list := modal._scroll(Rect2(20, 376, 800, 118))
	var colors := [UIKit.AMBER, UIKit.SLATE, UIKit.SIDI_BLUE, UIKit.CHECHIA, UIKit.MINT]  # by place in the deck
	var cards: Array = []  # [role, colour]
	for place: int in [0, 2, 4, 1, 3]:  # this order keeps each family on one row of six
		for role: String in CoupData.ROLE_SLOTS[place]:
			if extended or role in CoupData.CLASSIC_ROLES:
				cards.append([role, colors[place]])

	var buttons: Array = []
	var explain := func(picked: int):
		for i in buttons.size():
			var color: Color = cards[i][1]
			var button: Button = buttons[i]
			UIKit.paint(button, color if i == picked else color.darkened(0.5))
			if i == picked:
				for state in ["normal", "hover"]:
					button.add_theme_stylebox_override(state, UIKit.style(color, UIKit.BRASS, 6))
		for line in list.get_children():
			line.hide()
			line.queue_free()
		var role: String = cards[picked][0]
		UIKit.heading(_line(list, CoupData.CARDS[role].name, 28, UIKit.BRASS))
		_describe(list, role, extended_points)

	var per_row := 6 if extended else cards.size()
	var left := (840.0 - (per_row * 136 - 8)) / 2.0
	var top := 58.0 if extended else 131.0
	for i in cards.size():
		var role: String = cards[i][0]
		var column := per_row - 1 - i % per_row  # the first card is on the right
		var card := UIKit.button(modal.panel, "", Rect2(left + 136 * column, top + 146 * (i / per_row), 128, 140),
			UIKit.WALNUT, explain.bind(i))
		var icon := TextureRect.new()
		icon.texture = AssetLibrary.icon(role)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(20, 6)
		icon.size = Vector2(88, 101)
		card.add_child(icon)
		UIKit.label(card, CoupData.CARDS[role].name, Rect2(0, 108, 128, 26), 20)
		buttons.append(card)
	if extended:
		UIKit.rtl(UIKit.label(modal.panel, "نفس اللون = نفس البلاصة: كل طرح فيه كارتة واحدة من كل لون",
			Rect2(20, 348, 800, 24), 19, UIKit.BRASS))
	explain.call(0)
	return modal


## The five cards of the game in progress. Tapping one explains it.
static func pool(roles: Array, extended_points := false) -> Modal:
	var modal := Modal.new("كوارط الطرح", Rect2(80, 40, 800, 460))
	var list := modal._scroll(Rect2(30, 210, 740, 236))
	UIKit.rtl(_line(list, "انزل على كارتة باش تعرف شنوة تعمل", 22, UIKit.PARCHMENT))
	var shown: Array = []
	for slot: Array in CoupData.ROLE_SLOTS:
		shown.append_array(slot.filter(func(r): return r in roles))
	var buttons: Array = []
	for i in shown.size():
		var role: String = shown[i]
		var card := UIKit.button(modal.panel, "", Rect2(32 + 150 * i, 62, 136, 136), UIKit.WALNUT, Callable())
		card.add_child(SheetPlayer.create(role + "/idle", true, Rect2(14, 4, 108, 104)))
		UIKit.heading(UIKit.label(card, CoupData.CARDS[role].name, Rect2(0, 106, 136, 28), 20, UIKit.BRASS))
		buttons.append(card)
		card.pressed.connect(func():
			for other: Button in buttons:
				UIKit.paint(other, UIKit.MINT if other == card else UIKit.WALNUT)
			for line in list.get_children():
				line.hide()
				line.queue_free()
			UIKit.heading(_line(list, CoupData.CARDS[role].name, 28, UIKit.BRASS))
			_describe(list, role, extended_points))
	return modal


static func _describe(list: VBoxContainer, role: String, extended_points: bool) -> void:
	for slot: Array in CoupData.ROLE_SLOTS:
		if role in slot and role != slot[0]:
			UIKit.rtl(_line(list, "تجي في بلاصة %s" % CoupData.CARDS[slot[0]].name, 20, UIKit.BRASS))
	var data: Dictionary = CoupData.CARDS[role]
	for text: String in [data.attack, data.defense]:
		UIKit.rtl(_line(list, text.format(CoupData.prices(extended_points)), 22, UIKit.PARCHMENT))


static func confirm(title: String, yes: String, on_yes: Callable) -> Modal:
	var modal := Modal.new(title, Rect2(260, 180, 440, 170))
	UIKit.button(modal.panel, yes, Rect2(30, 84, 180, 60), UIKit.CHECHIA, func():
		modal.close()
		on_yes.call(), 28)
	UIKit.button(modal.panel, "لا، كمّل", Rect2(230, 84, 180, 60), UIKit.MINT, modal.close, 28)
	return modal


func _scroll(box: Rect2) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.position = box.position
	scroll.size = box.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	return list


static func _line(list: VBoxContainer, text: String, font_size: int, color: Color) -> Label:
	var label := UIKit.label(list, text, Rect2(), font_size, color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_PASS  # so a finger can drag the list
	return label
