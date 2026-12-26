class_name CoupAI
extends RefCounted
## The web version's random bot. step() makes at most one bot move.


static func step(game: CoupGame) -> void:
	var s: Dictionary = game.state
	if s.is_empty() or s.winner_id != "":
		return
	if not s.pending_loss.is_empty():
		if _is_ai(game, s.pending_loss.player_id):
			var id: String = s.pending_loss.player_id
			game.choose_loss(id, game.live_indices(game.player(id)).pick_random())
	elif not s.pending_exchange.is_empty():
		if _is_ai(game, s.pending_exchange.player_id):
			game.choose_exchange(s.pending_exchange.player_id, range(s.pending_exchange.keep))
	elif not s.pending_reactive_tax.is_empty():
		var rt: Dictionary = s.pending_reactive_tax
		for p in game.alive_players():
			if p.is_ai and p.id != rt.actor_id and p.id not in rt.passed:
				game.respond_reactive_tax(p.id, randf() < 0.4)
				return
	elif not s.pending_estate.is_empty():
		var bots: Array = game.alive_players().filter(func(p): return p.is_ai and p.id not in s.pending_estate.passed)
		if not bots.is_empty():
			var bot: Dictionary = bots.pick_random()
			if randf() < 0.5:
				game.claim_estate(bot.id)
			else:
				game.skip_estate(bot.id)
	elif not s.pending_inspect.is_empty():
		var insp: Dictionary = s.pending_inspect
		if insp.hand_index < 0:
			if _is_ai(game, insp.target_id):
				game.show_card(insp.target_id, game.live_indices(game.player(insp.target_id)).pick_random())
		elif _is_ai(game, insp.actor_id):
			game.resolve_inspect(s.pending_inspect.actor_id, randf() < 0.4)
	elif not s.pending_jester.is_empty():
		var id: String = s.pending_jester.actor_id
		if _is_ai(game, id):
			var order: Array = range(game.live_indices(game.player(id)).size() + 2)
			order.shuffle()
			game.resolve_jester(id, order[0], order[1])
	elif not s.pending_share.is_empty():
		_share(game)
	elif not s.pending.is_empty():
		for p in game.responders():
			if p.is_ai and p.id not in s.pending.passes:
				_respond(game, p)
				return
	elif game.current_player().is_ai:
		_take_turn(game, game.current_player())


static func _is_ai(game: CoupGame, id: String) -> bool:
	return game.player(id).get("is_ai", false)


static func _share(game: CoupGame) -> void:
	var share: Dictionary = game.state.pending_share
	for id in share.opponents:
		if _is_ai(game, id) and not share.choices.has(id):
			if game.player(id).coins > 0:
				game.share_choice(id, "coin")
			else:
				game.share_choice(id, "card", game.live_indices(game.player(id)).pick_random())
			return
	var actor_id: String = share.actor_id
	if not game.share_ready() or not _is_ai(game, actor_id):
		return
	# Sometimes swap one of its own cards for a collected one.
	var own: Array = game.live_indices(game.player(actor_id))
	var givers: Array = share.opponents.filter(func(o): return share.choices[o].take == "card")
	var from: Array = []
	if not givers.is_empty() and randf() < 0.5:
		own.erase(own.pick_random())
		from.append(givers.pick_random())
	game.resolve_share(actor_id, own, from)


static func _respond(game: CoupGame, bot: Dictionary) -> void:
	var p: Dictionary = game.state.pending
	var roll := randf()
	if game.can_deflect(bot.id) and roll < 0.3:
		var others: Array = game.alive_players().filter(func(o): return o.id != bot.id and o.id != p.actor_id)
		if not others.is_empty() and game.deflect(bot.id, others.pick_random().id):
			return
	if p.stage == "deflect":
		if roll < (0.4 if p.deflect_target_id == bot.id else 0.1) and game.challenge(bot.id):
			return
	elif p.stage == "block":
		if roll < 0.15 and game.challenge(bot.id):
			return
	else:
		var chance := 0.15 if p.action == "foreignAid" else 0.3
		if roll < chance and game.block(bot.id):
			return
		if roll < 0.1 and game.challenge(bot.id):
			return
	game.pass_response(bot.id)


static func _take_turn(game: CoupGame, bot: Dictionary) -> void:
	var others: Array = game.alive_players().filter(func(o): return o.id != bot.id)
	if others.is_empty():
		return
	var weights := {"income": 10, "foreignAid": 15, "tax": 25, "bureaucratTax": 20, "speculatorGamble": 20,
		"steal": 20, "invoice": 20, "taxAssignment": 15, "assassinate": 15, "exchange": 5,
		"inquireExchange": 5, "inquireInspect": 5, "jesterDisorder": 15, "socialistShare": 20, "coup": 10}
	var pool: Array = []
	for action in game.actions_in_play():
		if weights.has(action) and game.can_start(action):
			for n in weights[action]:
				pool.append(action)
	var action: String = pool.pick_random()
	var target: Dictionary = others.pick_random()
	if action == "steal":
		var rich: Array = others.filter(func(o): return o.coins > 0)
		if not rich.is_empty():
			target = rich.pick_random()
	var tax_role: String = game.state.roles.pick_random() if action == "taxAssignment" else ""
	game.start_action(bot.id, action, target.id, tax_role)
