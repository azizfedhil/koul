extends RefCounted
## What only 1 vs All has: its rules and the draw that opens a game.
## The game itself is played on the ordinary table.

const NAME := "1 ضد الكل"
const PLUM := Color("6d3a8c")  # this mode's colour, like the red of 1v1
const INTRO_SECONDS := 6.0
const RULES := [
	"من 3 حتى 6 لاعبين، طرح واحد. القرعة تختار واحد يلعب وحدو ضد الباقي.",
	"الوحيد عندو زوز كوارط وفلوس واحد. كل واحد في الفريق عندو كارطة وحدة وزوز فلوس.",
	"الوحيد يبدا، ومن بعد كل واحد يلعب في دورو بالترتيب.",
	"بعد كل دور، كوارط الوحيد الحيّة ترجع للدكّة، تتخلّط، ويجبد كوارط جدد.",
	"الفريق ما يقولش شنوة عندو، وما يتقاسمش كوارط ولا فلوس. ويهجم، يسكّر ويكذّب كان على الوحيد.",
	"الوحيد يربح كي يخرّج الفريق الكل. الفريق يربح كي الوحيد يخسر كوارطو الزوز.",
	"مع كوارط زايدة: القرعة تختار كارتة من كل مجموعة. التوزيع، الخطية والميراث ما يمشيوش بين أصحاب الفريق.",
]
const RATING := "اونلاين (الـELO): كان الوحيد ربح ياخو +10 على كل واحد من الفريق، وكل واحد منهم -10. كان الفريق ربح، كل واحد +3 والوحيد -3 على كل واحد. مع بوتات ما يتحسبش."


## Who was drawn, and what that means for me. Fades by itself; the button skips it.
static func intro(game: CoupGame, me: String, on_skip: Callable) -> Control:
	var solo := game.solo_id()
	var alone := me == solo
	var solo_name := UIKit.ltr(game.player(solo).name)
	var mates: Array = game.state.players.filter(func(p): return p.id != solo)

	var box := Control.new()
	box.size = UIKit.CANVAS
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.8)
	UIKit.full_screen(shade)
	box.add_child(shade)
	UIKit.panel(box, Rect2(180, 78, 600, 384), UIKit.WALNUT, UIKit.CHECHIA if alone else UIKit.MINT)
	UIKit.rtl(UIKit.label(box, "%s: القرعة خرجت" % NAME, Rect2(180, 88, 600, 32), 22, UIKit.BRASS))
	var title := UIKit.heading(UIKit.label(box, "إنت وحدك!" if alone else "%s وحدو!" % solo_name,
		Rect2(190, 122, 580, 66), 56, UIKit.BRASS))
	UIKit.kawkab_size(title, 40)
	UIKit.rtl(title)

	var lines: Array = [
		"عندك زوز كوارط وفلوس واحد، وإنت تبدا.",
		"بعد كل دور كوارطك تتبدّل من الدكّة.",
		"خرّجهم الكل باش تربح.",
	] if alone else [
		"إنت في الفريق: كارطة وحدة وزوز فلوس.",
		"ما تقولش شنوة عندك، وما فيها حتى تقسيم.",
		"طيّحو كوارط %s الزوز باش تربحو." % solo_name,
	]
	for i in lines.size():
		UIKit.rtl(UIKit.label(box, lines[i], Rect2(200, 198 + 34 * i, 560, 32), 23))

	var names := "، ".join(mates.map(func(p): return "إنت" if p.id == me else UIKit.ltr(p.name)))
	UIKit.panel(box, Rect2(210, 306, 540, 58))
	UIKit.rtl(UIKit.label(box, "الفريق: %s" % names, Rect2(218, 307, 524, 56), 20, Color("8df0a8")))
	UIKit.button(box, "يلا!", Rect2(380, 382, 200, 62), UIKit.AMBER, func():
		box.hide()
		box.queue_free()
		on_skip.call(), 34)

	# a tween belongs to the box, so it dies with it if the table is cleared first
	var tween := box.create_tween()
	tween.tween_interval(INTRO_SECONDS)
	tween.tween_property(box, "modulate:a", 0.0, 0.25)
	tween.tween_callback(box.queue_free)
	return box
