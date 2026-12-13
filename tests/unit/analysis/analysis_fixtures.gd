extends RefCounted
## Factories for analysis tests: a real match with the ten players placed by
## hand. Ids: team 0 (attacks +x) = 0 GK, 1 DEF, 2 LEFT, 3 RIGHT, 4 FWD;
## team 1 = 5 GK, 6 DEF, 7 LEFT, 8 RIGHT, 9 FWD.


## A match where the child plays `role`, with the ten `positions` and the ball
## at the feet of `carrier_id` (-1 = loose ball at `ball`). `settled` = the
## possession is old (no transition phase).
static func scene(positions: Array, carrier_id: int, child_role: String = "LEFT",
		settled: bool = true, ball: Vector2 = Vector2.ZERO) -> MatchManager:
	var manager := MatchManager.new()
	manager.setup(3, child_role)
	var state := manager.state
	state.restart = {}
	state.clock = 10.0
	for i in 10:
		var p: SimPlayer = state.players[i]
		p.pos = positions[i]
		p.vel = Vector2.ZERO
		p.target = p.pos
	give(manager, carrier_id, settled, ball)
	manager.controller.active = true
	return manager


## Gives the ball to `carrier_id` and lets both teams pick their jobs.
static func give(manager: MatchManager, carrier_id: int, settled: bool, ball: Vector2 = Vector2.ZERO) -> void:
	var state := manager.state
	state.carrier_id = carrier_id
	if carrier_id >= 0:
		var c: SimPlayer = state.players[carrier_id]
		state.possession_team = c.team
		state.ball.place(c.pos + Vector2(0.3 * state.attack_sign(c.team), 0.0))
	else:
		state.ball.place(ball)
	for brain in manager.brains:
		brain.assign()
	if settled:
		state.clock += 3.0
		for brain in manager.brains:
			brain.assign()


## The usual line-up: our DEF on the ball deep, opponents in their shape.
static func build_up_positions() -> Array:
	return [
		Vector2(-16.5, 0), Vector2(-10, 0), Vector2(-1, -6), Vector2(-4, 7), Vector2(6, 2),
		Vector2(16.5, 0), Vector2(8, 0), Vector2(-5.5, -3), Vector2(2, 6), Vector2(-3, 3),
	]


## A coach for `manager` that records what it emits.
static func coach(manager: MatchManager) -> Dictionary:
	var feedback := EducationalFeedback.new(manager)
	feedback.texts = func(key: String) -> String: return GameData.text(key)
	var log := {"hints": [], "messages": [], "cards": []}
	feedback.hint_changed.connect(func(h: Dictionary) -> void: (log["hints"] as Array).append(h))
	feedback.message.connect(func(text: String, level: int, kind: String) -> void:
		(log["messages"] as Array).append({"text": text, "level": level, "kind": kind}))
	feedback.card_requested.connect(func(card: Dictionary) -> void: (log["cards"] as Array).append(card))
	return {"coach": feedback, "log": log}


## Runs the coach for `seconds` without moving anybody (the clock advances).
static func think(manager: MatchManager, feedback: EducationalFeedback, seconds: float) -> void:
	var dt := 0.1
	for _i in int(round(seconds / dt)):
		manager.state.clock += dt
		feedback.step(dt)
