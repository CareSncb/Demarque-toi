extends "res://tests/unit/unit_test.gd"
## Lot 28: keepers close the angle and come for high balls.

const Measure := preload("res://tools/measure_keepers.gd")


func _match(seed := 7) -> MatchManager:
	var m := MatchManager.new()
	m.setup(seed, "", Difficulty.load_default().sim_config(2))
	m.state.restart = {}
	return m


func test_the_keeper_comes_off_his_line_to_close_the_angle() -> void:
	var m := _match()
	var cfg := m.cfg
	var last := INF
	for distance: float in [3.0, 6.0, 9.0, 14.0, 25.0]:
		var depth := m.ai.keeper_depth(distance)
		note("ball at %.0f m: keeper %.2f m off the line" % [distance, depth])
		assert_true(depth >= cfg.t("keeper_min_depth") - 0.001 and depth <= cfg.t("keeper_max_depth") + 0.001, "within limits")
		assert_true(depth <= distance * cfg.t("keeper_depth_share") + 0.001 or depth <= cfg.t("keeper_min_depth") + 0.001, "never too far out")
	# From 8 m in front, his reach now covers more of the goal than before.
	var goal := m.state.own_goal(1)
	var sign := m.state.attack_sign(1)
	var ball := goal + Vector2(sign * 8.0, 0.0)
	var keeper := goal + Vector2(sign * m.ai.keeper_depth(8.0), 0.0)
	var old := goal + Vector2(sign * clampf(2.5 - 8.0 * 0.08, 0.65, 2.0), 0.0)
	var open_now := Measure.open_fraction(ball, goal, cfg.goal_width * 0.5, keeper, cfg.t("keeper_set_reach"))
	var open_old := Measure.open_fraction(ball, goal, cfg.goal_width * 0.5, old, cfg.t("keeper_set_reach"))
	note("goal left open from 8 m: %.0f%% (was %.0f%%)" % [100.0 * open_now, 100.0 * open_old])
	assert_true(open_now < open_old, "less of the goal is open")


func test_the_open_goal_measure() -> void:
	var goal := Vector2(17.5, 0.0)
	assert_true(absf(Measure.open_fraction(Vector2(7.5, 0.0), goal, 1.5, Vector2(30.0, 9.0), 0.78) - 1.0) < 0.01, "no keeper: all open")
	assert_true(Measure.open_fraction(Vector2(16.0, 0.0), goal, 1.5, Vector2(16.5, 0.0), 0.78) < 0.01, "keeper in front at close range: closed")
	var left := Measure.open_fraction(Vector2(-7.5, 0.0), Vector2(-17.5, 0.0), 1.5, Vector2(-16.5, 0.0), 0.78)
	var right := Measure.open_fraction(Vector2(7.5, 0.0), goal, 1.5, Vector2(16.5, 0.0), 0.78)
	assert_true(absf(left - right) < 0.01, "same at both ends (%.2f / %.2f)" % [left, right])


func test_the_keeper_claims_a_cross_into_his_area() -> void:
	var m := _match(11)
	var s := m.state
	var keeper := s.keeper(1)
	var goal := s.own_goal(1)
	var sign := s.attack_sign(1)
	keeper.pos = goal + Vector2(sign * 0.8, 0.0)
	# Everyone else far away: only the keeper can reach the ball.
	for p in s.outfield(0) + s.outfield(1):
		p.pos = Vector2(-sign * 2.0, -8.0 + p.id)
	var start := goal + Vector2(sign * 9.0, 7.0)
	s.ball.place(start)
	var target := goal + Vector2(sign * 2.8, 0.5)
	var travel := 0.85
	s.ball.vel = (target - start) / travel
	s.ball.vz = 0.5 * m.cfg.t("gravity") * travel + 1.4 / travel
	s.last_touch_team = 0
	s.last_touch_id = s.outfield(0)[1].id
	s.carrier_id = -1
	m.run_seconds(1.6)
	var went := s.events_of("claim_go").size()
	var claimed := s.events_of("claim").size()
	note("claim_go %d, claim %d, keeper has it: %s" % [went, claimed, keeper.has_gloves_on_ball])
	assert_true(went >= 1, "the keeper comes for it")
	var punched := s.events_of("punch").size()
	assert_eq(claimed + punched, 1, "and catches or punches it")
	if claimed == 1:
		assert_true(keeper.has_gloves_on_ball, "in his gloves")
	else:
		assert_true(s.ball.pos.distance_to(goal) > 4.0, "punched away from goal")


func test_keepers_hold_most_crosses_they_come_for() -> void:
	var held := 0
	for seed in 20:
		var m := _match(100 + seed)
		var s := m.state
		var keeper := s.keeper(1)
		var goal := s.own_goal(1)
		var sign := s.attack_sign(1)
		keeper.pos = goal + Vector2(sign * 0.8, 0.0)
		for p in s.outfield(0) + s.outfield(1):
			p.pos = Vector2(-sign * 2.0, -8.0 + p.id)
		var start := goal + Vector2(sign * 9.0, 7.0)
		s.ball.place(start)
		s.ball.vel = (goal + Vector2(sign * 2.8, 0.5) - start) / 0.85
		s.ball.vz = 0.5 * m.cfg.t("gravity") * 0.85 + 1.4 / 0.85
		s.last_touch_team = 0
		s.carrier_id = -1
		m.run_seconds(1.6)
		held += s.events_of("claim").size()
	note("held %d of 20" % held)
	assert_true(held >= 14, "most are caught")


func test_the_keeper_stays_home_for_a_ball_he_cannot_reach() -> void:
	var m := _match(11)
	var s := m.state
	var keeper := s.keeper(1)
	var goal := s.own_goal(1)
	var sign := s.attack_sign(1)
	keeper.pos = goal + Vector2(sign * 0.8, 0.0)
	var start := goal + Vector2(sign * 14.0, 8.0)
	s.ball.place(start)
	var target := goal + Vector2(sign * 5.5, -5.5)
	s.ball.vel = (target - start) / 0.7
	s.ball.vz = 0.5 * m.cfg.t("gravity") * 0.7 + 1.5 / 0.7
	s.last_touch_team = 0
	s.carrier_id = -1
	m.run_seconds(0.5)
	assert_eq(s.events_of("claim_go").size(), 0, "too far: he does not leave his goal")


func test_claims_replay_identically() -> void:
	var a := MatchManager.new()
	a.setup(57, "", Difficulty.load_default().sim_config(2))
	a.run_seconds(30.0)
	var b := MatchSnapshot.restore(MatchSnapshot.capture(a))
	a.run_seconds(60.0)
	b.run_seconds(60.0)
	assert_eq(a.state.state_hash(), b.state.state_hash(), "same match after a snapshot")
