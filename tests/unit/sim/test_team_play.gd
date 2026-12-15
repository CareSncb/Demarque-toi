extends "res://tests/unit/unit_test.gd"
## Lot 26: collective play of the AI (forward line, runs, leading passes).


## Team 0 has the ball at `ball` with its DEF; everybody else idle.
func _attack(ball: Vector2, seed := 7) -> MatchManager:
	var m := MatchManager.new()
	m.setup(seed, "", Difficulty.load_default().sim_config(2))
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	var carrier: SimPlayer = null
	for p in s.outfield(0):
		if p.role == "DEF":
			carrier = p
	carrier.pos = ball
	s.carrier_id = carrier.id
	s.possession_team = 0
	s.ball.place(ball + Vector2(s.attack_sign(0) * 0.4, 0.0))
	m.brains[0].assign()
	m.brains[1].assign()
	return m


func _role(m: MatchManager, team: int, role: String) -> SimPlayer:
	for p in m.state.outfield(team):
		if p.role == role:
			return p
	return null


func test_forward_holds_the_high_line_while_the_team_builds_up() -> void:
	var m := MatchManager.new()
	m.setup(7, "", Difficulty.load_default().sim_config(2))
	var sign := m.state.attack_sign(0)
	for depth: float in [-14.0, -6.0, 0.0, 6.0]:
		m = _attack(Vector2(depth * sign, 2.0))
		var fwd := _role(m, 0, "FWD")
		fwd.job = "support"
		var aim: Dictionary = m.ai.target_for(fwd, m.brains[0], fwd.pos)
		var x: float = aim.point.x * sign
		note("ball at %.0f m: forward aims at %.1f m" % [depth, x])
		assert_true(x >= m.cfg.t("fwd_min_depth") - m.cfg.t("fwd_line_slack") - 0.01, "forward stays in the opposing half")
		assert_true(x >= depth + m.cfg.t("fwd_ahead") - m.cfg.t("fwd_line_slack") - 0.01 or x >= m.cfg.half_length - m.cfg.t("fwd_goal_gap") - 1.6, "forward ahead of the ball")


func test_child_forward_is_advised_to_stay_high() -> void:
	var m := MatchManager.new()
	m.setup(7, "FWD", Difficulty.load_default().sim_config(2), "manual")
	var sign := m.state.attack_sign(0)
	var child := m.human()
	m.state.restart = {}
	var carrier := _role(m, child.team, "DEF")
	carrier.pos = Vector2(-10.0 * sign, 0.0)
	m.state.carrier_id = carrier.id
	m.state.possession_team = child.team
	m.state.ball.place(carrier.pos)
	child.pos = Vector2(-4.0 * sign, 0.0)
	m.brains[child.team].assign()
	child.job = "support"
	var aim: Dictionary = m.ai.target_for(child, m.brains[child.team], child.pos)
	note("child forward advised at %.1f m" % (aim.point.x * sign))
	assert_true(aim.point.x * sign > 0.0, "the advice for a forward is in the opposing half")


func test_runner_picks_a_straight_or_diagonal_lane_and_keeps_it() -> void:
	var m := _attack(Vector2.ZERO)
	var sign := m.state.attack_sign(0)
	m = _attack(Vector2(-2.0 * sign, 0.0))
	var winger := _role(m, 0, "LEFT")
	winger.pos = Vector2(2.0 * sign, -6.0)
	var run := m.engine.run_point(winger, m.state.ball.pos)
	assert_false(run.is_empty(), "a line to run behind")
	assert_true(String(run.kind) in ["depth", "cross"], "run kind %s" % run.get("kind", ""))
	winger.run_lane = run.point.y
	winger.run_lane_until = m.state.clock + 2.0
	# Defenders move: the lane is kept, not recomputed every think.
	for o in m.state.outfield(1):
		o.pos.y += 3.0
	var again := m.engine.run_point(winger, m.state.ball.pos)
	assert_eq(String(again.kind), "held", "the chosen lane is held")
	assert_true(absf(again.point.y - run.point.y) < 0.01, "same lane")


func test_depth_runs_are_logged_and_both_kinds_happen() -> void:
	var kinds := {}
	for seed: int in [7, 21, 99]:
		var m := MatchManager.new()
		m.setup(seed, "", Difficulty.load_default().sim_config(2))
		m.run_seconds(150.0)
		for e in m.state.events_of("depth_run"):
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
	note("depth runs %s" % kinds)
	assert_true(int(kinds.get("depth", 0)) > 0, "straight runs")
	assert_true(int(kinds.get("cross", 0)) > 0, "diagonal runs")


func test_pass_is_judged_where_it_will_be_played() -> void:
	var m := _attack(Vector2(0.0, 0.0))
	var sign := m.state.attack_sign(0)
	var carrier := m.state.carrier()
	var mate := _role(m, 0, "RIGHT")
	mate.pos = Vector2(4.0 * sign, 8.0)
	mate.vel = Vector2(sign * 4.0, 0.0)
	carrier.traits = {}
	# A defender stands where the runner is now, the space ahead of him is free.
	var blocker := _role(m, 1, "LEFT")
	blocker.pos = carrier.pos.lerp(mate.pos, 0.6)
	var aim: Vector2 = m.actions.delivery(carrier, mate).aim
	note("ball aimed %.1f m ahead of the runner" % ((aim.x - mate.pos.x) * sign))
	assert_true((aim.x - mate.pos.x) * sign > 1.0, "played into his run")
	var options := m.ai.score_options(carrier)
	var value := -INF
	for o in options:
		if o.kind == "pass" and int(o.to) == mate.id:
			value = float(o.success)
	var lane_aim := m.engine.lane_safety(carrier.pos, aim, 0, m.engine.pass_speed_for(carrier.pos.distance_to(aim)))
	note("success %.2f, lane to the aim %.2f" % [value, lane_aim])
	assert_true(value <= lane_aim + 0.001, "the chance counts the lane to the aim")


func test_team_play_replays_identically() -> void:
	var a := MatchManager.new()
	a.setup(5, "", Difficulty.load_default().sim_config(2))
	a.run_seconds(20.0)
	var b := MatchSnapshot.restore(MatchSnapshot.capture(a))
	a.run_seconds(30.0)
	b.run_seconds(30.0)
	assert_eq(a.state.state_hash(), b.state.state_hash(), "same match after a snapshot")


func test_each_level_gives_the_opponent_a_known_style() -> void:
	var difficulty := Difficulty.load_default()
	var seen := {}
	for level in 5:
		for seed in 6:
			var m := MatchManager.new()
			m.setup(seed, "", difficulty.sim_config(level))
			var style: Dictionary = m.state.outfield(1)[0].style
			assert_true(m.cfg.tuning.team_styles.has(style.id), "known style %s" % style.id)
			assert_eq(String(m.state.outfield(0)[0].style.id), "equilibre", "the child's team plays balanced")
			for p in m.state.outfield(1):
				assert_eq(String(p.style.id), String(style.id), "one style per team")
			seen[style.id] = true
	note("styles seen " + str(seen.keys()))
	assert_true(seen.size() >= 4, "all styles appear across levels and seeds")


func test_a_block_team_waits_at_its_line() -> void:
	var m := _attack(Vector2.ZERO)
	var sign := m.state.attack_sign(0)
	m = _attack(Vector2(-12.0 * sign, 0.0))
	var presser := _role(m, 1, "FWD")
	presser.job = "press"
	for p in m.state.outfield(1):
		p.style = m.team_style(1, 0).duplicate()
		p.style.merge(m.cfg.tuning.team_styles.bloc, true)
	var carrier := m.state.carrier()
	var aim: Dictionary = m.ai.target_for(presser, m.brains[1], presser.pos)
	note("block: %.1f m from the carrier" % aim.point.distance_to(carrier.pos))
	assert_false(aim.sprint, "no sprint at a deep carrier")
	assert_true(aim.point.distance_to(carrier.pos) >= m.cfg.t("block_gap") - 0.6, "waits at a distance")
	for p in m.state.outfield(1):
		p.style = m.cfg.tuning.team_styles.pressing.duplicate()
	aim = m.ai.target_for(presser, m.brains[1], presser.pos)
	assert_true(aim.sprint, "a pressing team goes for the ball")


func test_wider_style_spreads_the_attack() -> void:
	var m := _attack(Vector2.ZERO)
	var winger := _role(m, 0, "LEFT")
	winger.style = m.cfg.tuning.team_styles.equilibre.duplicate()
	var normal := absf(m.engine.anchor(winger, "attack").y)
	winger.style = m.cfg.tuning.team_styles.possession.duplicate()
	var wide := absf(m.engine.anchor(winger, "attack").y)
	note("winger width %.1f m -> %.1f m" % [normal, wide])
	assert_true(wide > normal + 0.3, "possession plays wider")


func test_a_marker_stays_with_his_man() -> void:
	var m := MatchManager.new()
	m.setup(7, "", Difficulty.load_default().sim_config(2))
	m.run_seconds(40.0)
	var switches := 0
	var kept := 0
	var last := {}
	for _i in int(120.0 / m.cfg.t("fixed_dt")):
		m.step(m.cfg.t("fixed_dt"))
		for p in m.state.outfield(1):
			if p.job != "mark":
				last.erase(p.id)
				continue
			if last.has(p.id):
				if int(last[p.id]) != p.mark_id:
					switches += 1
				else:
					kept += 1
			last[p.id] = p.mark_id
	note("marking ticks kept %d, switches %d" % [kept, switches])
	assert_true(switches * 40 < kept, "markers rarely swap men")
