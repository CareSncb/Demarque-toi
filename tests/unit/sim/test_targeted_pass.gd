extends "res://tests/unit/unit_test.gd"
## Play from the ball, including a lateral offset from the boot. Isolate
## reception from other play while keeping real deceleration and control.

func _scene(mode: String, seed: int, distance: float) -> MatchManager:
	var m := MatchManager.new()
	m.setup(seed, "LEFT", Difficulty.load_default().sim_config(0), mode)
	var passer := m.state.players[1]
	m.state.restart = {}
	m.state.carrier_id = passer.id
	m.state.possession_team = passer.team
	for p in m.state.players:
		p.pos = Vector2(-15.0, 10.0)
		p.vel = Vector2.ZERO
	passer.pos = Vector2(-8.0, 0.0)
	passer.facing = Vector2.RIGHT
	passer.job = "carry"
	m.human().pos = passer.pos + Vector2(distance, 0)
	m.state.ball.place(passer.pos + Vector2(0.35, 0.2))
	return m


func test_pass_follows_the_stick_at_release() -> void:
	for mode: String in ["manual", "assisted"]:
		for distance: float in [5.0, 9.0, 13.0]:
			for kind: String in ["still", "cross", "forward", "stop", "cut"]:
				for seed in 4:
					var m := _scene(mode, seed, distance)
					var child := m.human()
					var initial := Vector2.DOWN
					if kind == "still":
						initial = Vector2.ZERO
					elif kind == "forward":
						initial = Vector2.RIGHT
					child.vel = initial * child.max_speed
					m.controller.set_move(initial)
					m.controller.held = 1.0
					if kind == "stop":
						m.controller.set_move(Vector2.ZERO)
					if kind == "cut":
						m.controller.set_move(Vector2.RIGHT)
					var dt := m.cfg.t("fixed_dt")
					var from := m.state.ball.pos
					var before := child.pos
					m.actions.pass_to(m.state.carrier(), child)
					assert_eq(child.pos, before, "prediction never moves the receiver")
					assert_eq(m.state.ball.pos, from, "the pass starts at the ball")
					for i in 90:
						m._drive_human(child, dt)
						child.steer(dt, m.cfg)
						m.state.ball.step(dt, m.cfg)
						m._contacts()
						if m.state.carrier_id >= 0:
							break
					assert_eq(m.state.carrier_id, child.id, "%s %s %.0f m" % [mode, kind, distance])


func test_call_respects_defenders_and_control_mode() -> void:
	var m := _scene("manual", 12, 9.0)
	var child := m.human()
	var passer := m.state.carrier()
	var opponent := m.state.players[6]
	opponent.pos = passer.pos.lerp(child.pos, 0.5)
	child.call_until = m.state.clock + 1.0
	for option in m.ai.score_options(passer):
		assert_false(option.get("to", -1) == child.id, "no forced pass through a defender")
	m.actions.pass_to(passer, child)
	var dt := m.cfg.t("fixed_dt")
	for i in 45:
		m.state.ball.step(dt, m.cfg)
		m._contacts()
		if m.state.carrier_id >= 0:
			break
	assert_true(m.state.carrier_id != child.id, "a defender can still stop the pass")


func test_call_and_reception_replay_exactly() -> void:
	var m := _scene("assisted", 21, 8.0)
	m.controller.ask_for_ball()
	var replay := MatchSnapshot.restore(MatchSnapshot.capture(m))
	var dt := m.cfg.t("fixed_dt")
	m._think(dt)
	replay._think(dt)
	assert_eq(m.state.pending_pass.get("target_id", -1), m.human_id, "a safe call gets the pass")
	assert_eq(replay.state.pending_pass, m.state.pending_pass, "replay keeps the request")
	for i in 55:
		m.step(dt)
		replay.step(dt)
		if m.state.carrier_id == m.human_id:
			break
	assert_eq(m.state.carrier_id, m.human_id, "the child takes control")
	assert_true(m.human().settle_until > m.state.clock, "brief cushion after a teammate's pass")
	assert_true(m.controller.active and replay.controller.active, "the receiver gets time to decide")
	assert_eq(m.state.state_hash(), replay.state.state_hash(), "deterministic first touch")
	m.run_seconds(0.25)
	assert_eq(m.state.carrier_id, m.human_id, "autopilot does not immediately pass the requested ball away")
