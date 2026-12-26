class_name CoupMatch
extends Node
## Drives a CoupGame: runs its timers and paces the bots. Add it to your scene.
##
##   var match_node := CoupMatch.new()
##   add_child(match_node)
##   match_node.game.changed.connect(_redraw)
##   match_node.game.start([{"id": "me", "name": "Me"}, {"id": "bot", "name": "Bot", "is_ai": true}])
##   match_node.game.start_action("me", "income")  # when it's "me"'s turn

var game := CoupGame.new()
var _bot_delay := 2.0


func _ready() -> void:
	game.changed.connect(_reset_bot_delay)


func _process(delta: float) -> void:
	game.tick(delta)
	_bot_delay -= delta
	if _bot_delay <= 0.0:
		_reset_bot_delay()
		CoupAI.step(game)


func _reset_bot_delay() -> void:
	_bot_delay = randf_range(1.5, 3.0)
