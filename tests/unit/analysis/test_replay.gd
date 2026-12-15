extends "res://tests/unit/unit_test.gd"
## Replay: a saved instant gives back exactly the same match, the recorded
## inputs replay exactly what the child did, and playing a situation again
## tells a fixed error from the same error.

const Fx := preload("res://tests/unit/analysis/analysis_fixtures.gd")


## The child's stick for step `i`: a fixed zig-zag, so the run is reproducible.
func _stick(i: int) -> Vector2:
	return Vector2(cos(i * 0.05), sin(i * 0.031)) * (0.4 + 0.6 * float(i % 90) / 90.0)


func test_a_saved_instant_plays_exactly_the_same_match() -> void:
	var m := MatchManager.new()
	m.setup(7, "LEFT")
	m.run_seconds(20.0)
	var snap := MatchSnapshot.capture(m)
	var copy := MatchSnapshot.restore(snap)
	assert_eq(copy.state.state_hash(), m.state.state_hash(), "same positions right after restoring")
	m.run_seconds(15.0)
	copy.run_seconds(15.0)
	assert_eq(copy.state.state_hash(), m.state.state_hash(), "15 s later both matches are still identical")
	assert_eq(copy.state.score, m.state.score, "same score")
	assert_true(copy.state.clock > 34.9, "the copy really played")


func test_recorded_inputs_replay_what_the_child_did() -> void:
	var m := MatchManager.new()
	m.setup(11, "LEFT")
	var recorder := ReplayRecorder.new()
	var dt := m.cfg.t("fixed_dt")
	var hashes := {}
	for i in int(30.0 / dt):
		m.controller.set_move(_stick(i))
		if i % 97 == 0:
			m.controller.request_tackle()
		recorder.before_step(m)
		m.step(dt)
		hashes[m.state.tick] = m.state.state_hash()
	var clip := recorder.clip(18.0, 26.0)
	assert_false(clip.is_empty(), "the last seconds are kept")
	assert_true(float(clip["t_from"]) <= 18.0 and float(clip["t_from"]) > 17.0, "starts at the snapshot just before")
	var session := ReplaySession.new(clip, "watch", {"kind": "position", "code": "hidden", "t": 22.0})
	while not session.finished():
		session.step(dt)
	assert_true(session.manager.state.clock >= 25.9, "plays to the end of the clip")
	assert_eq(session.manager.state.state_hash(), hashes[session.manager.state.tick], "the replay is exactly what happened")


func test_old_moments_are_forgotten() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var recorder := ReplayRecorder.new()
	var dt := m.cfg.t("fixed_dt")
	var keep := recorder.cfg.t("replay_keep_seconds")
	for _i in int((keep + 20.0) / dt):
		recorder.before_step(m)
		m.step(dt)
	assert_true(recorder.clip(5.0, 10.0).is_empty(), "a moment older than %d s is gone" % int(keep))
	assert_true(float(recorder.states[0]["state"]["clock"]) >= m.state.clock - keep - 1.0, "memory stays bounded")
	assert_false(recorder.clip(m.state.clock - 10.0, m.state.clock - 4.0).is_empty(), "recent moments are kept")


## A still child in a real match until the coach records a placement error;
## returns {manager, coach, recorder, record}.
func _first_error(seed: int) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "LEFT")
	var made := Fx.coach(m)
	var coach: EducationalFeedback = made["coach"]
	var recorder := ReplayRecorder.new()
	var dt := m.cfg.t("fixed_dt")
	# Match the four-minute team simulations. Placement errors depend on
	# possession and the child can spend the opening minutes on the ball.
	for _i in int(240.0 / dt):
		m.controller.active = true
		m.controller.set_move(Vector2.ZERO)
		recorder.before_step(m)
		m.step(dt)
		coach.step(dt)
		for r in coach.records:
			if String(r["kind"]) == "position" and m.state.clock - float(r["t"]) > 3.0:
				return {"manager": m, "coach": coach, "recorder": recorder, "record": r}
	return {}


## Plays the record again; `style` "still" or "follower" (runs to the ideal).
func _play_again(found: Dictionary, style: String) -> Dictionary:
	var recorder: ReplayRecorder = found["recorder"]
	var record: Dictionary = found["record"]
	var session := ReplaySession.new(recorder.clip_for(record), "play", record)
	var m := session.manager
	var dt := m.cfg.t("fixed_dt")
	while not session.finished():
		var child := m.human()
		if style == "follower":
			var aim := m.ai.target_for(child, m.brains[0], child.target)
			var gap: Vector2 = aim.get("point", child.pos) - child.pos
			m.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
		else:
			m.controller.set_move(Vector2.ZERO)
		session.step(dt)
	return session.result()


func test_playing_the_situation_again_tells_fixed_from_repeated() -> void:
	for seed: int in [5, 17]:
		var found := _first_error(seed)
		assert_false(found.is_empty(), "seed %d: a still child gets a placement error" % seed)
		if found.is_empty():
			continue
		var record: Dictionary = found["record"]
		var still := _play_again(found, "still")
		var follower := _play_again(found, "follower")
		note("seed %d %s at %.1fs: still %s (%.0f%%), follower %s (%.0f%%)" % [seed, record["code"], float(record["t"]),
			still["success"], float(still["good_ratio"]) * 100.0, follower["success"], float(follower["good_ratio"]) * 100.0])
		assert_false(still["success"], "seed %d: doing the same thing again is not a success" % seed)
		assert_true(follower["success"], "seed %d: going to the right place fixes it" % seed)


func test_the_solution_puts_the_child_where_the_coach_says() -> void:
	var found := _first_error(5)
	if found.is_empty():
		assert_true(false, "no error to show")
		return
	var recorder: ReplayRecorder = found["recorder"]
	var record: Dictionary = found["record"]
	var good := {}
	for mode: String in ["watch", "solution"]:
		var session := ReplaySession.new(recorder.clip_for(record), mode, record)
		var guides: Array[Dictionary] = []
		session.guide_changed.connect(func(g: Dictionary) -> void: guides.append(g))
		var dt := session.manager.cfg.t("fixed_dt")
		var ok := 0
		var judged := 0
		while not session.finished():
			session.step(dt)
			if session.manager.state.tick % 6 == 0:
				var a := session.coach.positions.assess(session.manager.human())
				if a["judged"]:
					judged += 1
					if float(a["quality"]) >= session.cfg.t("quality_ok"):
						ok += 1
		good[mode] = float(ok) / maxf(judged, 1.0)
		assert_false(guides.is_empty(), "%s: the better place is shown on the ground" % mode)
	note("well placed: watch %.0f%%, solution %.0f%%" % [good["watch"] * 100.0, good["solution"] * 100.0])
	assert_true(good["solution"] > good["watch"] + 0.2, "the solution is clearly better placed than what happened")


func test_controls_and_difficulty_survive_a_saved_match() -> void:
	var m := MatchManager.new()
	m.setup(21, "FWD", Difficulty.load_default().sim_config(4), "manual")
	assert_true(m.state.restart["taker"] != m.human_id, "a teammate kicks off")
	var start := m.human().pos
	m.run_seconds(0.4)
	assert_eq(m.human().pos, start, "no automatic run")
	for kind: String in ["corner", "kick_in", "goal_kick"]:
		m._start_restart(kind, 0, m.human().pos)
		assert_true(m.state.restart["taker"] != m.human_id, "manual restart " + kind)
	var assisted := MatchManager.new()
	assisted.setup(7, "LEFT", Difficulty.load_default().sim_config(4), "assisted")
	assisted.controller.set_move(Vector2.RIGHT)
	assisted.controller.set_move(Vector2.ZERO)
	assisted.run_seconds(1.0)
	var copy := MatchSnapshot.restore(MatchSnapshot.capture(assisted))
	assert_true(copy.controller.active, "the child still has control")
	for game: MatchManager in [assisted, copy]:
		game.run_seconds(3.0)
	assert_false(copy.controller.active, "idle assistance resumed")
	assert_eq(MatchSnapshot.capture(copy), MatchSnapshot.capture(assisted), "same full state including timers, RNG and rules")


## Lot 25: a moment that starts during a throw-in or a corner is not over after
## one second, and a replay where nothing was judged is not a success.
func test_a_replay_starting_on_a_restart_is_played_out() -> void:
	var checked := 0
	for seed: int in [1, 7]:
		var found := _first_error(seed)
		if found.is_empty():
			continue
		var recorder: ReplayRecorder = found["recorder"]
		var session := ReplaySession.new(recorder.clip_for(found["record"]), "play", found["record"])
		var m := session.manager
		var started_out := not m.state.in_play()
		var dt := m.cfg.t("fixed_dt")
		while not session.finished():
			m.controller.set_move(Vector2.ZERO)
			session.step(dt)
		var result := session.result()
		note("seed %d: started out of play %s, ended at %.1f s (window %.1f–%.1f), judged %.1f s" % [seed, started_out, m.state.clock, session.t_from, session.t_end, float(result["judged"])])
		if started_out:
			checked += 1
		assert_true(m.state.clock >= float(found["record"]["t"]), "seed %d: played at least until the moment of the error" % seed)
		if float(result["judged"]) <= 0.0:
			assert_false(result["success"], "seed %d: nothing judged is not a success" % seed)
	assert_true(checked >= 1, "at least one moment starts on a restart")
