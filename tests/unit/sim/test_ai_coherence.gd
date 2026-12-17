extends "res://tests/unit/unit_test.gd"
## Plays whole AI-only matches and checks that the ten players stay coherent:
## no swarm on the ball, spread out, keepers home, the ball circulates.
## Thresholds describe credible youth 5-a-side, not a perfect team.

const Fx := preload("res://tests/unit/sim/sim_fixtures.gd")
const SECONDS := 240.0
const SEEDS: Array[int] = [7, 21, 99]


## Plays `SECONDS` and returns measured values.
func _measure(seed: int) -> Dictionary:
	var m := Fx.match(seed)
	var cfg := m.cfg
	var dt := cfg.t("fixed_dt")
	var steps := int(SECONDS / dt)
	var live := 0
	var swarm := 0
	var near_sum := 0
	var spacing_sum := 0.0
	var spacing_n := 0
	var keeper_home := 0
	var out_of_bounds := 0
	var nan_found := false
	var stuck := 0
	var last_ball := m.state.ball.pos
	for _i in steps:
		m.step(dt)
		var s := m.state
		for p in s.players:
			if is_nan(p.pos.x) or is_nan(p.pos.y):
				nan_found = true
			if absf(p.pos.x) > cfg.half_length + 1.01 or absf(p.pos.y) > cfg.half_width + 1.01:
				out_of_bounds += 1
		if is_nan(s.ball.pos.x):
			nan_found = true
		if not s.in_play():
			continue
		live += 1
		for team in 2:
			var near := 0
			var field := s.outfield(team)
			for p in field:
				if p.pos.distance_to(s.ball.pos) < 4.0:
					near += 1
				var nearest := INF
				for q in field:
					if q != p:
						nearest = minf(nearest, q.pos.distance_to(p.pos))
				spacing_sum += nearest
				spacing_n += 1
			near_sum += near
			if near >= 3:
				swarm += 1
			var k := s.keeper(team)
			if k.pos.distance_to(s.own_goal(team)) < 8.0:
				keeper_home += 1
		if s.ball.pos.distance_to(last_ball) < 0.01:
			stuck += 1
		last_ball = s.ball.pos
	var st := m.state
	return {
		"live": live,
		"avg_near": float(near_sum) / maxf(1.0, live * 2.0),
		"swarm": float(swarm) / maxf(1.0, live * 2.0),
		"spacing": spacing_sum / maxf(1.0, spacing_n),
		"keeper_home": float(keeper_home) / maxf(1.0, live * 2.0),
		"out": out_of_bounds,
		"nan": nan_found,
		"stuck": float(stuck) / maxf(1.0, live),
		"passes": st.events_of("pass").size(),
		"completed": st.events_of("pass_complete").size(),
		"interceptions": st.events_of("interception").size(),
		"tackles": st.events_of("tackle_won").size(),
		"changes": st.events_of("possession_change").size(),
		"shots": st.events_of("shot").size(),
		"goals": st.score[0] + st.score[1],
		"saves": st.events_of("save").size(),
		"missed": st.events_of("shot_missed").size(),
		"blocks": st.events_of("block").size(),
		"dribbles": st.events_of("dribble_beat").size(),
		"restarts": st.events_of("restart").size(),
		"hash": st.state_hash(),
	}


func test_ten_players_stay_coherent_over_whole_matches() -> void:
	for seed in SEEDS:
		var r := _measure(seed)
		note("seed %d: near %.2f swarm %.1f%% spacing %.1fm keeper %.0f%% stuck %.0f%% | passes %d (%d ok) int %d tackles %d changes %d shots %d goals %d restarts %d" % [
			seed, r["avg_near"], r["swarm"] * 100.0, r["spacing"], r["keeper_home"] * 100.0, r["stuck"] * 100.0,
			r["passes"], r["completed"], r["interceptions"], r["tackles"], r["changes"], r["shots"], r["goals"], r["restarts"]])
		note("         shots: %d saves, %d missed, %d blocked; %d dribbles past a defender" % [r["saves"], r["missed"], r["blocks"], r["dribbles"]])
		assert_false(r["nan"], "seed %d: no NaN positions" % seed)
		assert_eq(r["out"], 0, "seed %d: nobody leaves the pitch surroundings" % seed)
		assert_true(r["live"] > int(SECONDS / 0.0333333 * 0.5), "seed %d: the ball is in play most of the time" % seed)
		assert_true(r["avg_near"] <= 1.6, "seed %d: on average at most 1.6 players per team near the ball" % seed)
		assert_true(r["swarm"] < 0.08, "seed %d: three or more teammates on the ball under 8%% of the time" % seed)
		assert_true(r["spacing"] >= 5.0, "seed %d: teammates keep about 5 m apart" % seed)
		assert_true(r["keeper_home"] > 0.85, "seed %d: keepers stay near their goal" % seed)
		assert_true(r["passes"] >= 25, "seed %d: the ball circulates by passing" % seed)
		assert_true(float(r["completed"]) / maxf(1.0, r["passes"]) > 0.45, "seed %d: about half the passes arrive" % seed)
		assert_true(r["changes"] >= 6, "seed %d: possession changes hands" % seed)
		assert_true(r["shots"] >= 2, "seed %d: teams create shots" % seed)
		assert_true(r["stuck"] < 0.25, "seed %d: the game does not freeze" % seed)


func test_same_seed_same_match() -> void:
	var a := Fx.match(5)
	var b := Fx.match(5)
	var c := Fx.match(6)
	a.run_seconds(30.0)
	b.run_seconds(30.0)
	c.run_seconds(30.0)
	assert_eq(a.state.state_hash(), b.state.state_hash(), "the same seed replays the same match")
	assert_true(a.state.state_hash() != c.state.state_hash(), "another seed plays another match")


func test_human_player_obeys_the_controller() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var me := m.human()
	assert_true(me != null and me.is_human, "the child's player exists")
	m.run_seconds(3.0)
	var start := me.pos
	m.controller.set_move(Vector2(0, 1))
	m.run_seconds(1.0)
	assert_true(me.pos.y - start.y > 2.0, "the child's player runs where the controller points")
	assert_false(me.job.is_empty(), "the child still gets a recommended job")


func test_child_carry_cut_and_replay() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var p := m.human()
	var dt := m.cfg.t("fixed_dt")
	m.state.carrier_id = p.id
	m.state.ball.place(p.pos)
	m.controller.set_move(Vector2.RIGHT)
	m._drive_human(p, dt)
	var initial := p.desired_speed
	for i in 20:
		m._drive_human(p, dt)
	assert_true(p.desired_speed > initial, "holding the stick accelerates")
	p.vel = Vector2.RIGHT * p.max_speed
	var high := 0.0
	var low := INF
	for i in 30:
		m._guide_ball(p, dt)
		var gap := p.pos.distance_to(m.state.ball.pos)
		high = maxf(high, gap)
		low = minf(low, gap)
	assert_true(high - low > 0.25 and high < m.cfg.t("touch_reach"), "rhythmic touches stay close")
	m.controller.set_move(Vector2.DOWN)
	var saved := m.controller.capture()
	m._drive_human(p, dt)
	var cut := p.vel
	assert_true(cut.y > cut.x, "a quick change cuts inside")
	m.controller.restore(saved)
	p.vel = Vector2.RIGHT * p.max_speed
	m._drive_human(p, dt)
	assert_eq(p.vel, cut, "same inputs reproduce the cut")


func test_directed_reception_and_protection() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var p := m.human()
	m.controller.set_move(Vector2.UP)
	m._take_control(p, false)
	assert_true(m.state.ball.pos.y < p.pos.y, "first touch follows the stick")
	m.state.team_players(1)[0].pos = p.pos + Vector2.RIGHT
	m.controller.set_move(Vector2.ZERO)
	m.controller.request_tackle()
	m._drive_human(p, m.cfg.t("fixed_dt"))
	assert_eq(p.action, "shield", "protect when standing")
	for i in 5:
		m._guide_ball(p, m.cfg.t("fixed_dt"))
	assert_true(m.state.ball.pos.x < p.pos.x, "body between ball and defender")


func test_single_short_outlet_under_pressure() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var p := m.human()
	m.state.carrier_id = p.id
	p.pos = Vector2.ZERO
	p.dribble_dir = Vector2.RIGHT
	m.state.team_players(1)[0].pos = Vector2.RIGHT
	var count := 0
	for mate in m.state.teammates(p):
		if not mate.is_keeper:
			mate.job = "support"
	for mate in m.state.teammates(p):
		if mate.job == "support" and m.ai._offer_outlet(mate, p):
			count += 1
			var target := m.ai.target_for(mate, m.brains[0], mate.pos)
			var point: Vector2 = target["point"]
			assert_true(point.x < p.pos.x and absf(point.y) > 3.0, "diagonal behind the child")
	assert_eq(count, 1, "only one teammate comes short")


func test_team_play_scan_and_snapshot() -> void:
	var m := MatchManager.new()
	m.setup(21, "", Difficulty.load_default().sim_config(2))
	var p := m.state.players[2]
	var behind := p.pos - p.facing * 8.0
	assert_false(p.sees(behind, m.state.clock, m.cfg.tuning.team_play), "blind side")
	p.scanned_until = m.state.clock + 1.0
	assert_true(p.sees(behind, m.state.clock, m.cfg.tuning.team_play), "look over shoulder")
	m.run_seconds(16.0)
	var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
	m.run_seconds(12.0)
	other.run_seconds(12.0)
	assert_eq(m.state.state_hash(), other.state.state_hash(), "team play survives replay")


func test_team_play_six_minutes() -> void:
	for level in [0, 4]:
		var good := 0
		var attempted := 0
		# Six matches: with physical duels three were too few to read a rate.
		for seed in SEEDS + [1, 2, 3]:
			var m := MatchManager.new()
			m.setup(seed, "", Difficulty.load_default().sim_config(level))
			m.run_seconds(360.0)
			var kinds := {}
			for e in m.state.events:
				if e.type == "combination":
					kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
				if e.team == 1:
					attempted += int(e.type == "pass")
					good += int(e.type == "pass_complete")
			note("team play %d seed %d: %s" % [level, seed, kinds])
			assert_true(kinds.size() >= 3, "at least three patterns in six minutes")
		var rate := float(good) / maxi(1, attempted)
		note("opponent level %d: %d/%d" % [level, good, attempted])
		assert_true(absf(rate - (0.65 if level == 0 else 0.80)) < 0.1, "level pass accuracy")


func test_run_has_to_be_made_before_the_pass_counts() -> void:
	var m := MatchManager.new()
	m.setup(7, "", Difficulty.load_default().sim_config(2))
	for team in 2:
		var mates := m.state.outfield(team)
		var pivot := mates[0]
		var runner := mates[1]
		var forward := Vector2(m.state.attack_sign(team), 0.0)
		pivot.pos = Vector2(0, 5)
		runner.pos = pivot.pos - forward * 2.0
		runner.begin_run("overlap", pivot, pivot.pos, m.state.clock)
		runner.pos += forward * 4.0
		assert_false(runner.completed_run(pivot, m.state), "inside is not an overlap")
		runner.pos.y += 1.0
		assert_true(runner.completed_run(pivot, m.state), "passed the winger on the outside")
		assert_false(runner.completed_run(mates[2], m.state), "wrong pivot")
		runner.begin_run("double_run", pivot, pivot.pos, m.state.clock)
		runner.pos += forward
		assert_false(runner.completed_run(pivot, m.state), "a straight run is not a double run")
		runner.run_retreat = 1.0
		assert_true(runner.completed_run(pivot, m.state), "retreat then advance")
		m.state.clock += 5.0
		assert_false(runner.completed_run(pivot, m.state), "expired calls cannot earn praise")


func test_pass_in_flight_prepares_one_runner_and_replays() -> void:
	var m := MatchManager.new()
	m.setup(21, "", Difficulty.load_default().sim_config(2))
	var mates := m.state.outfield(0)
	var winger := mates[1]
	winger.pos = Vector2(0, -5)
	mates[0].pos = Vector2(-2, -6)
	m.state.restart = {}
	m.state.pending_pass = {"from": mates[2].id, "team": 0, "target_id": winger.id, "point": winger.pos, "time": m.state.clock}
	m.state.ball.place(Vector2(-4, 0))
	m.state.ball.kick(m.state.ball.pos.direction_to(winger.pos), 8.0)
	m.brains[0].assign()
	assert_eq(mates[0].run_kind, "overlap", "prepare the run during the pass")
	assert_eq(m.state.events_of("run_started").size(), 1, "one runner")
	assert_eq(m.state.events_of("combination").size(), 0, "no credit before control")
	var restored := MatchSnapshot.restore(MatchSnapshot.capture(m))
	m.run_seconds(6.0)
	restored.run_seconds(6.0)
	assert_eq(m.state.state_hash(), restored.state.state_hash(), "replay an active run")


func test_duel_selects_a_move_and_keeps_the_ball_close() -> void:
	for kind: String in ["stepover", "roulette", "elastico", "cutback"]:
		var m := MatchManager.new()
		m.setup(7, "FWD", Difficulty.load_default().sim_config(0), "manual")
		var p := m.human()
		var dt := m.cfg.t("fixed_dt")
		m.state.restart = {}
		p.pos = Vector2.ZERO
		p.facing = Vector2.RIGHT
		m.state.carrier_id = p.id
		m.state.ball.place(Vector2.RIGHT * 0.35)
		for opponent in m.state.team_players(1):
			opponent.pos = Vector2(10.0, 5.0)
		m.state.players[6].pos = Vector2(0, -1.5) if kind == "roulette" else Vector2(1.7, -0.4)
		m.controller.set_move(Vector2.RIGHT)
		m._drive_human(p, dt)
		if kind in ["stepover", "roulette"]:
			m.controller.request_tackle()
		else:
			m.controller.set_move(Vector2.DOWN if kind == "elastico" else Vector2.LEFT)
		m._drive_human(p, dt)
		assert_eq(p.action, kind, "direction selects the gesture")
		var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
		for i in 16:
			for game in [m, other]:
				var child: SimPlayer = game.human()
				game._drive_human(child, dt)
				child.steer(dt, game.cfg)
				game._guide_ball(child, dt)
			assert_true(p.pos.distance_to(m.state.ball.pos) <= m.cfg.t("touch_reach"), "controlled through the move")
			assert_eq(m.state.ball.pos, other.state.ball.pos, "same path in replay")


func test_counterpress_after_loose_ball() -> void:
	var m := MatchManager.new()
	m.setup(7, "FWD", Difficulty.load_default().sim_config(0), "manual")
	var p := m.human()
	var c := m.state.players[6]
	var dt := m.cfg.t("fixed_dt")
	m.state.restart = {}
	m.state.carrier_id = -1
	p.pos = Vector2.ZERO
	m.state.ball.place(Vector2.RIGHT * 1.5)
	m.controller.recovery = 0.8
	m.controller.request_tackle()
	m._drive_human(p, dt)
	assert_true(p.desired_speed > 0.0, "approach loose ball during feint recovery")
	var copy := MatchSnapshot.restore(MatchSnapshot.capture(m))
	for game: MatchManager in [m, copy]:
		var child := game.human()
		var rival := game.state.players[c.id]
		game.state.carrier_id = rival.id
		rival.pos = Vector2.RIGHT * 1.5
		game._drive_human(child, dt)
		game._tackles()
		assert_eq(child.tackle_cooldown, 0.0, "no remote tackle")
		rival.pos = Vector2.RIGHT
		# A standing tackle needs the ball within leg reach (lot 24).
		game.state.ball.place(Vector2.RIGHT * 0.75)
		game._drive_human(child, dt)
		game._tackles()
		assert_eq(child.action, "tackle", "press survives possession change")
		assert_true(not game.can_challenge(child), "cooldown")
	p.tackle_cooldown = 0.0
	m.state.carrier_id = c.id
	m.controller.request_tackle()
	m._drive_human(p, dt)
	m.state.clock += 1.0
	m._drive_human(p, dt)
	assert_true(not p.wants_tackle, "no delayed challenge")
	m.state.carrier_id = p.id
	assert_true(not m.can_challenge(p), "no tackle in possession")


func test_goal_restores_both_shapes_before_the_first_pass() -> void:
	for team in 2:
		var m := MatchManager.new()
		m.setup(21, "FWD", Difficulty.load_default().sim_config(0), "manual")
		var dt := m.cfg.t("fixed_dt")
		m._kickoff(team, true)
		var initial := PackedVector2Array()
		for p in m.state.players:
			initial.append(p.pos)
			p.pos = Vector2(12, 1)
			p.vel = Vector2.RIGHT
		m.state.last_touch_id = 1
		m._goal(1 - team)
		m.controller.set_move(Vector2.RIGHT)
		m.controller.request_shot()
		m.run_seconds(m.cfg.t("goal_pause") + 0.4)
		assert_eq(m.state.restart.team, team, "conceding team restarts")
		assert_eq(m.state.ball.pos, Vector2.ZERO, "centre spot")
		for p in m.state.players:
			assert_eq(p.pos, initial[p.id], "every player takes the starting slot")
			assert_eq(p.vel, Vector2.ZERO, "no early run")
			assert_true(p.pos.x * m.state.attack_sign(p.team) < 0, "own half")
			if p.team != team:
				assert_true(p.pos.length() >= m.cfg.rule("restart_min_distance"), "clear the circle")
		for tick in 90:
			m.step(dt)
			if m.state.in_play():
				break
		assert_true(m.state.in_play(), "kickoff released")
		assert_eq(m.state.last_touch_team, team, "first touch")
		assert_eq(m.brains[team].phase, "attack", "planned restart is not a counter")
		assert_true(not m.state.pending_pass.is_empty(), "kickoff pass")


func test_defenders_read_moving_opponents() -> void:
	var m := MatchManager.new()
	m.setup(7)
	var runner := m.state.players[6]
	runner.pos = Vector2.ZERO
	runner.vel = Vector2(0, 5)
	var press := m.engine.pressure_point(runner, 0)
	assert_true(press.y > 0 and press.x < 0, "close the run from the goal side")
	var marker := m.state.players[2]
	marker.mark_id = runner.id
	assert_true(m.ai.mark_spot(marker).y > 0, "track the runner ahead of the pass")


func test_both_keepers_commit_before_contact_and_recover() -> void:
	for team in 2:
		var m := MatchManager.new()
		m.setup(7)
		var s := m.state
		var p := s.keeper(team)
		var sign := s.attack_sign(team)
		s.restart = {}
		s.clock = 1.0
		p.pos = s.own_goal(team) + Vector2(sign, 0)
		s.ball.place(p.pos + Vector2(3.0 * sign, sign * 1.15))
		s.ball.kick(Vector2(-sign, 0), 13.0, 5.7)
		s.pending_shot = {"team": 1 - team, "from": 4, "time": 0.8}
		m._guard_goal(p)
		assert_eq(p.action, "dive", "committed before contact")
		assert_true(p.save_height > 0.8 and p.save_lead > 0.1, "tracks height and timing")
		assert_true(p.vel.y * sign > 0.0, "correct side")
		var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
		for game: MatchManager in [m, other]:
			game.run_seconds(1.0)
		assert_true(p.dives_until < s.clock, "recovers")
		assert_eq(MatchSnapshot.capture(m), MatchSnapshot.capture(other), "replay of dive")


func test_keeper_catches_and_rolls_to_a_teammate() -> void:
	var m := MatchManager.new()
	m.setup(7)
	var s := m.state
	s.restart = {}
	var p := s.keeper(0)
	var mate := s.player(1)
	mate.pos = p.pos + Vector2(6.0, 2.0)
	s.pending_shot = {"team": 1, "from": 9, "time": 0.0}
	m._take_control(p, true)
	assert_true(p.has_gloves_on_ball, "secured")
	assert_true(m.actions.pass_to(p, mate), "short release")
	assert_eq(p.action, "roll_out", "hand distribution")
	assert_true(not p.has_gloves_on_ball and not s.ball.is_airborne(), "rolling ball")


func test_far_post_and_one_on_one() -> void:
	var m := MatchManager.new()
	m.setup(7)
	var s := m.state
	s.restart = {}
	var runner := s.player(3)
	runner.job = "run"
	s.ball.place(s.opp_goal(0) + Vector2(-4, 5))
	var target: Vector2 = m.ai.target_for(runner, m.brains[0], runner.pos).point
	assert_true(target.y < 0.0, "far post")
	var keeper := s.keeper(1)
	s.carrier_id = runner.id
	runner.pos = s.own_goal(1) + Vector2(-4, 0)
	for other in s.outfield(1):
		other.pos = Vector2.ZERO
	var exit: Dictionary = m.ai.keeper_target(keeper)
	assert_true(exit.sprint and exit.point.distance_to(s.own_goal(1)) > 2.0, "close the angle")


func test_keeper_second_save_after_rebound() -> void:
	var m := MatchManager.new()
	m.setup(21)
	var s := m.state
	s.restart = {}
	s.clock = 5.0
	var p := s.keeper(1)
	p.pos = s.own_goal(1) - Vector2.RIGHT
	s.ball.place(p.pos + Vector2(-0.2, 0.1))
	s.ball.kick(Vector2.RIGHT, 24.0)
	s.pending_shot = {"team": 0, "from": 4, "time": 4.7}
	s.rng.seed = 16
	m._contacts()
	var saves := s.events_of("save")
	assert_true(saves.size() == 1 and saves[0].parried, "fast shot pushed away")
	assert_true(s.ball.vel.x < 0 and absf(s.ball.vel.y) > 0, "wide rebound")
	p.tick_timers(m.cfg.t("kick_cooldown") + 0.1)
	s.clock += 0.5
	s.ball.place(p.pos + Vector2(-0.25, 0.0))
	s.ball.kick(Vector2.RIGHT, 5.0)
	s.pending_shot = {"team": 0, "from": 4, "time": 5.4}
	m._contacts()
	assert_eq(s.events_of("save").size(), 2, "second attempt after recovery")


func _keeper_under_pressure(team: int) -> MatchManager:
	var m := MatchManager.new()
	m.setup(21)
	var s := m.state
	s.restart = {}
	s.clock = 10.0
	var keeper := s.keeper(team)
	var sign := s.attack_sign(team)
	for rival in s.outfield(1 - team):
		rival.pos = Vector2(0, 0)
	var mates := s.outfield(team)
	for mate in mates:
		mate.pos = Vector2(0, 0)
	mates[0].pos = keeper.pos + Vector2(6 * sign, 0)
	mates[1].pos = keeper.pos + Vector2(5 * sign, -6)
	s.outfield(1 - team)[0].pos = keeper.pos + Vector2(3 * sign, 0)
	m._take_control(keeper, true)
	m.brains[team].assign()
	s.clock += m.cfg.t("keeper_hold_time") + 0.1
	return m


func test_keeper_outlets_on_both_sides() -> void:
	for team in 2:
		var m := _keeper_under_pressure(team)
		var s := m.state
		var keeper := s.keeper(team)
		var mates := s.outfield(team)
		var left := m.ai.target_for(mates[1], m.brains[team], mates[1].pos)
		var right := m.ai.target_for(mates[2], m.brains[team], mates[2].pos)
		assert_true(left.point.y < 0 and right.point.y > 0, "wide options")
		mates[0].call_until = s.clock + 1.0
		m.ai.think(keeper, m.brains[team])
		assert_eq(s.pending_pass.get("target_id", -1), mates[1].id, "avoid the covered central call")
		assert_eq(keeper.action, "roll_out", "release by hand")
		assert_true(not s.ball.is_airborne(), "ground pass")


func test_keeper_waits_then_clears_a_closed_press() -> void:
	var m := _keeper_under_pressure(0)
	var s := m.state
	var keeper := s.keeper(0)
	s.outfield(1)[1].pos = keeper.pos + Vector2(2.5, -3)
	m.ai.think(keeper, m.brains[0])
	assert_true(keeper.has_gloves_on_ball and s.pending_pass.is_empty(), "wait for movement")
	var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
	for game: MatchManager in [m, other]:
		game.state.clock += game.cfg.t("keeper_max_hold")
		game.ai.think(game.state.keeper(0), game.brains[0])
	assert_true(s.ball.is_airborne() and not keeper.has_gloves_on_ball, "clear over the press")
	assert_true(s.ball.vel.x > 0 and absf(s.ball.vel.y) > 1, "wide and forward")
	assert_eq(MatchSnapshot.capture(m), MatchSnapshot.capture(other), "reproducible restart")


func _cross_scene(mode: String) -> MatchManager:
	var m := MatchManager.new()
	m.setup(7, "FWD", Difficulty.load_default().sim_config(0), mode)
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	for p in s.players:
		p.think_timer = 3.0
		p.vel = Vector2.ZERO
		p.desired_speed = 0.0
		if p.team == 1 and not p.is_keeper:
			p.pos = Vector2(-4.0, p.id)
	m._assign_timer = 2.0
	var winger := s.player(2)
	winger.pos = Vector2(13.0, -6.0)
	var child := m.human()
	child.pos = Vector2(13.0, 0.0)
	s.ball.place(winger.pos)
	s.carrier_id = winger.id
	s.possession_team = winger.team
	m.actions.pass_to(winger, child)
	return m


func test_cross_and_first_time_finish() -> void:
	for mode: String in ["manual", "assisted"]:
		var m := _cross_scene(mode)
		assert_true(m.state.pending_pass.get("cross", false), "wide delivery")
		assert_true(m.can_finish_pass(m.human()), "shot offered on the pass")
		m.controller.request_shot()
		m.step(m.cfg.t("fixed_dt"))
		var copy := MatchSnapshot.restore(MatchSnapshot.capture(m))
		for game: MatchManager in [m, copy]:
			game.run_seconds(0.8)
		assert_eq(m.state.events_of("first_time").size(), 1, "one strike")
		assert_eq(m.state.events_of("pass_complete").size(), 1, "one assist")
		assert_eq(m.state.events_of("shot").size(), 1, "shot counted once")
		assert_eq(MatchSnapshot.capture(m), MatchSnapshot.capture(copy), "same finish on replay")


func test_no_automatic_child_shot_or_stale_request() -> void:
	var m := _cross_scene("manual")
	m.run_seconds(0.8)
	assert_true(m.state.events_of("shot").is_empty(), "child can choose control")
	m = _cross_scene("manual")
	m.controller.request_shot()
	m.step(m.cfg.t("fixed_dt"))
	m._take_control(m.state.player(6), false)
	assert_false(m.can_finish_pass(m.human()), "interception cancels shot")
	m._take_control(m.human(), false)
	m.step(m.cfg.t("fixed_dt"))
	assert_true(m.state.events_of("shot").is_empty(), "no delayed shot")


func test_box_runs_split_the_posts() -> void:
	for team in 2:
		var m := MatchManager.new()
		m.setup(21)
		var s := m.state
		s.restart = {}
		var wing := s.outfield(team)[1]
		wing.pos = s.opp_goal(team) - Vector2(s.attack_sign(team) * 4.0, 6.0)
		s.ball.place(wing.pos)
		s.carrier_id = wing.id
		s.possession_team = team
		m.brains[team].assign()
		var striker := s.outfield(team)[3]
		var far := s.outfield(team)[2]
		var near_spot: Vector2 = m.ai.target_for(striker, m.brains[team], striker.pos).point
		var far_spot: Vector2 = m.ai.target_for(far, m.brains[team], far.pos).point
		assert_true(near_spot.y < 0.0 and far_spot.y > 0.0, "near and far posts")


func test_ai_first_time_only_on_an_open_cross() -> void:
	var m := _cross_scene("")
	var s := m.state
	var target := m.human()
	m.controller.active = false
	s.ball.place(target.pos)
	s.ball.height = 0.72
	assert_false(m._first_time(target), "too high to hit with the boot")
	s.ball.height = 0.24
	s.keeper(1).pos = Vector2.ZERO
	assert_true(m._first_time(target), "open goal and playable cross")
	assert_true(s.pending_pass.is_empty() and s.pending_shot.get("first_time", false), "pass becomes a shot")


func test_striker_stays_central_for_every_restart() -> void:
	for mode: String in ["manual", "assisted"]:
		var m := MatchManager.new()
		m.setup(7, "FWD", Difficulty.load_default().sim_config(0), mode)
		var p := m.human()
		for team in [0, 1, 0]:
			assert_eq(p.role, "FWD", "striker retained")
			assert_true(absf(p.pos.y) < 0.01 and p.pos.x > -3.1, "starts centrally")
			assert_true(p.id != m.state.restart.taker, "team-mate kicks off")
			m._goal(team)
			m.run_seconds(1.0)


func test_sliding_tackle_commits_and_recovers() -> void:
	var m := MatchManager.new()
	m.setup(7, "DEF", Difficulty.load_default().sim_config(0), "manual")
	var p := m.human()
	var c := m.state.player(6)
	m.state.restart = {}
	m.state.clock = 3.0
	p.pos = Vector2.ZERO
	c.pos = Vector2(2.2, 0)
	c.think_timer = 4.0
	c.facing = Vector2.LEFT
	# Too slow to react: this test is about the slider, not the evasion.
	c.reaction = 99.0
	m._assign_timer = 3.0
	m.state.carrier_id = c.id
	m.state.ball.place(Vector2(1.8, 0))
	m.controller.request_slide()
	var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
	for game: MatchManager in [m, other]:
		game.run_seconds(0.10)
		assert_eq(game.human().action, "slide", "dive toward ball")
		game.controller.set_move(Vector2.DOWN)
		game.run_seconds(0.42)
		assert_true(absf(game.human().pos.y) < 0.01, "cannot steer on ground")
		assert_false(game.can_slide(game.human()), "no repeated slide")
	assert_eq(m.state.events_of("tackle_won").size(), 1, "single contact")
	assert_eq(MatchSnapshot.capture(m), MatchSnapshot.capture(other), "replay")
	m.run_seconds(0.65)
	assert_true(p.pos.y > 0.0, "can move after getting up")


func test_guard_diagonal_without_reading_receiver() -> void:
	for team in [0, 1]:
		var m := MatchManager.new()
		m.setup(7, "", Difficulty.load_default().sim_config(2))
		var s := m.state
		var sign_x := s.attack_sign(team)
		var defenders := s.outfield(team)
		var rivals := s.outfield(1 - team)
		var positions := [Vector2(-11, 1), Vector2(-9, -5), Vector2(-8, 6), Vector2(-3, 1),
			Vector2(-2, 7), Vector2(-11, -7), Vector2(-10, 5), Vector2(-9, 0)]
		for i in 4:
			defenders[i].pos = positions[i] * Vector2(sign_x, 1)
			rivals[i].pos = positions[i + 4] * Vector2(sign_x, 1)
		s.restart = {}
		s.clock = 3.0
		s.carrier_id = -1
		s.possession_team = 1 - team
		s.ball.place(Vector2(-3 * sign_x, 6))
		s.ball.kick(s.ball.pos.direction_to(rivals[1].pos), 10.5)
		s.pending_pass = {"team": 1 - team, "from": rivals[0].id, "target_id": rivals[1].id, "time": s.clock, "point": rivals[1].pos}
		for target in [1, 3]:
			s.pending_pass.target_id = rivals[target].id
			s.pending_pass.point = rivals[target].pos
			m.brains[team].assign()
			var jobs: Array[String] = []
			for p in defenders:
				jobs.append(p.job)
			assert_eq(jobs.count("chase"), 1, "one interceptor")
			assert_eq(jobs.count("shape"), 1, "one spare")
			assert_eq(defenders[0].mark_id, rivals[3].id, "screen the centre")
			assert_eq(defenders[2].mark_id, rivals[2].id, "follow the far runner")
		s.pending_pass = {}
		m.brains[team].assign()
		for p in defenders:
			assert_eq(p.mark_id, -1, "release after deflection")


func test_backpass_and_keeper_first_touch_on_both_sides() -> void:
	for team in [0, 1]:
		var m := Fx.match(7)
		var s := m.state
		s.restart = {}
		var forward := Vector2(s.attack_sign(team), 0)
		var goal := s.own_goal(team)
		s.ball.place(goal + forward * 8.0)
		assert_true(m.ai.risks_own_goal(team, goal + forward), "do not play into goal")
		assert_false(m.ai.risks_own_goal(team, goal + forward + Vector2.UP * 5), "wide return is safe")
		assert_false(m.ai.risks_own_goal(team, goal + forward * 6), "short pass can stay central")
		var k := s.keeper(team)
		k.pos = goal + forward * 0.15
		k.vel = -forward * 2.0
		k.facing = -forward
		s.ball.place(k.pos)
		m._take_control(k, false)
		assert_false(k.has_gloves_on_ball, "backpass at feet")
		assert_true((s.ball.pos - k.pos).dot(forward) > 0.0, "touch toward pitch")
		assert_true(k.vel.dot(forward) >= 0.0, "stop retreating")
		m.run_seconds(0.35)
		assert_eq(s.events_of("goal").size(), 0, "no automatic own goal")


func test_shot_direction_starts_at_the_ball() -> void:
	for team in [0, 1]:
		var m := Fx.match(7)
		var s := m.state
		var p := s.outfield(team)[3]
		s.restart = {}
		s.carrier_id = p.id
		p.pos = s.opp_goal(team) - Vector2(s.attack_sign(team) * 4.0, 0)
		s.ball.place(p.pos + Vector2.UP * 0.4)
		m.cfg.tuning.shot_error = 0.0
		var aim := s.opp_goal(team) + Vector2.DOWN
		assert_true(m.actions.shoot(p, aim), "shot from a lateral touch")
		assert_true(s.ball.vel.normalized().is_equal_approx(s.ball.pos.direction_to(aim)), "direction from ball to goal")


func test_shoulder_collision_keeps_tangent_and_replays() -> void:
	var m := Fx.match(7)
	var s := m.state
	s.restart = {}
	s.clock = 4.0
	var a := s.player(1)
	var b := s.player(6)
	a.pos = Vector2.ZERO
	b.pos = Vector2(0.61, 0)
	a.vel = Vector2(3, 2)
	b.vel = Vector2(-2, 1)
	var total := a.vel + b.vel
	var energy := a.vel.length_squared() + b.vel.length_squared()
	m._separate()
	assert_true(is_equal_approx(a.pos.distance_to(b.pos), m.cfg.t("player_radius") * 2.0), "no overlap")
	assert_true((a.vel + b.vel).is_equal_approx(total), "equal and opposite impulse")
	assert_true(a.vel.length_squared() + b.vel.length_squared() < energy, "absorb impact")
	assert_eq(a.vel.y, 2.0, "running along the contact is preserved")
	assert_eq(a.impact, -b.impact, "opposite reactions")
	assert_eq(a.impact_at, s.clock, "timestamp")
	var other := MatchSnapshot.restore(MatchSnapshot.capture(m))
	m.run_seconds(0.5)
	other.run_seconds(0.5)
	assert_eq(MatchSnapshot.capture(m), MatchSnapshot.capture(other), "replay contact")
	b.dives_until = s.clock + 0.4
	a.vel = Vector2.RIGHT * 4
	b.vel = Vector2.LEFT * 2
	m._shoulder_contact(a, b, Vector2.RIGHT)
	assert_eq(b.vel, Vector2.LEFT * 2, "do not redirect a dive")
	b.dives_until = -1.0
	m._shoulder_contact(a, b, Vector2.LEFT)
	assert_eq(a.vel, Vector2.RIGHT * 4, "no impulse when separating")
