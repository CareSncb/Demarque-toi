extends "res://tests/unit/unit_test.gd"
## Lot 25: dribble touches, one-against-one moves and defender reactions.


## AI carrier (id 6) running at goal; defender id 2 `gap` metres in front,
## facing him when `facing`. Everybody else far away and idle.
func _stage(gap: float, facing := true, seed := 7) -> MatchManager:
	var m := MatchManager.new()
	m.setup(seed, "", Difficulty.load_default().sim_config(2))
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	var c := s.player(6)
	var o := s.player(2)
	for other in s.players:
		if other != c and other != o:
			other.pos = Vector2(-10.0 + other.id, 8.0 * (1.0 if other.id % 2 == 0 else -1.0))
			other.target = other.pos
			other.think_timer = 99.0
	var dir := Vector2(s.attack_sign(c.team), 0.0)
	c.pos = -dir * 2.0
	c.facing = dir
	c.vel = dir * 2.0
	c.dribble_dir = dir
	c.job = "carry"
	c.think_timer = 99.0
	c.target = c.pos + dir * 20.0
	c.desired_speed = c.max_speed * 0.7
	s.carrier_id = c.id
	s.ball.place(c.pos + dir * 0.4)
	o.pos = c.pos + dir * gap
	o.facing = -dir if facing else dir
	o.vel = Vector2.ZERO
	o.think_timer = 99.0
	o.target = o.pos
	m._assign_timer = 99.0
	return m


## Forces the defender's read: 1 always reads, 0 never.
func _reading(m: MatchManager, value: float) -> void:
	var rules: Dictionary = m.cfg.tuning.dribble_moves
	rules["read_min"] = value
	rules["read_max"] = value


func test_touches_alternate_feet_and_keep_the_ball_in_front() -> void:
	var m := _stage(30.0, true)
	var c := m.state.player(6)
	c.desired_speed = c.max_speed * 0.5
	var dt := m.cfg.t("fixed_dt")
	var feet: Array[float] = []
	var behind := 0
	for _i in int(4.5 / dt):
		m.step(dt)
		if c.action == "dribble" and is_equal_approx(c.action_time, m.state.clock):
			feet.append(c.touch_foot)
			if (m.state.ball.pos - c.pos).dot(c.dribble_dir) < 0.0:
				behind += 1
	var alternate := 0
	for i in range(1, feet.size()):
		alternate += int(feet[i] != feet[i - 1])
	note("touches %d, alternating %d" % [feet.size(), alternate])
	assert_true(feet.size() >= 4, "a run with several touches")
	assert_true(alternate >= (feet.size() - 1) * 0.75, "one foot after the other")
	assert_eq(behind, 0, "the ball stays in front of the runner")
	assert_eq(m.state.carrier_id, c.id, "still in possession")


func test_sprint_into_space_pushes_further_than_close_control() -> void:
	var m := _stage(30.0)
	var c := m.state.player(6)
	var dir := c.dribble_dir
	c.vel = dir * 4.0
	var free := m.moves.touch_push(c, dir)
	m.state.player(2).pos = c.pos + dir * 1.5
	var tight := m.moves.touch_push(c, dir)
	note("push in space %.2f, close to a defender %.2f" % [free, tight])
	assert_true(free > m.cfg.t("touch_push"), "long push into space")
	assert_true(tight < m.cfg.t("touch_push"), "short touches near a defender")


func test_ai_move_wrong_foots_a_defender_who_does_not_read_it() -> void:
	var m := _stage(1.8)
	_reading(m, 0.0)
	var c := m.state.player(6)
	var o := m.state.player(2)
	m.moves.start(c, o, "stepover")
	assert_eq(c.action, "stepover", "move shown")
	m.run_seconds(0.7)
	var beats := m.state.events_of("dribble_beat")
	assert_eq(beats.size(), 1, "defender beaten")
	if not beats.is_empty():
		assert_eq(String(beats[0].kind), "stepover", "by the step-over")
	assert_eq(o.action, "beaten", "defender wrong-footed")
	assert_eq(m.state.carrier_id, c.id, "carrier keeps the ball")
	assert_true(c.dribble_dir.dot(c.move_exit) > 0.9, "carrier leaves on the other side")
	assert_eq(m.state.events_of("tackle_won").size(), 0, "no tackle during the move")


func test_a_facing_defender_can_read_the_move() -> void:
	var m := _stage(1.8)
	_reading(m, 1.0)
	var c := m.state.player(6)
	var o := m.state.player(2)
	m.moves.start(c, o, "body_feint")
	m.run_seconds(0.4)
	assert_eq(m.state.events_of("skill_read").size(), 1, "the feint is read")
	assert_eq(m.state.events_of("dribble_beat").size(), 0, "nobody beaten")
	assert_true(o.action != "beaten", "defender stays balanced")


func test_defender_back_turned_never_reads() -> void:
	var m := _stage(1.8, false)
	_reading(m, 1.0)
	var c := m.state.player(6)
	var o := m.state.player(2)
	var spec := m.moves.spec("hook_in")
	assert_false(m.moves.reads(o, c, spec), "cannot read what he does not see")


func test_nutmeg_goes_between_the_legs_and_the_carrier_collects() -> void:
	var m := _stage(1.0)
	_reading(m, 0.0)
	var s := m.state
	var c := s.player(6)
	var o := s.player(2)
	o.vel = -c.dribble_dir * 3.0
	assert_true(m.moves.lunging(o), "defender charges in")
	m.moves.start(c, o, "nutmeg")
	var dt := m.cfg.t("fixed_dt")
	var regained := false
	var beyond := false
	for _i in int(2.0 / dt):
		m.step(dt)
		if (s.ball.pos - o.pos).dot(c.facing if c.facing.x != 0.0 else Vector2.RIGHT) > 0.3:
			beyond = true
		if s.carrier_id == c.id and s.events_of("nutmeg").size() == 1:
			regained = true
			break
	assert_eq(s.events_of("nutmeg").size(), 1, "nutmeg")
	assert_eq(s.events_of("deflection").size(), 0, "the ball is not stopped by the legs")
	assert_true(beyond, "the ball went past the defender")
	assert_true(regained, "the carrier picks it up behind him")


func test_read_nutmeg_is_stopped_by_the_defender() -> void:
	var m := _stage(1.0)
	_reading(m, 1.0)
	var s := m.state
	var c := s.player(6)
	var o := s.player(2)
	o.vel = -c.dribble_dir * 3.0
	m.moves.start(c, o, "nutmeg")
	m.run_seconds(1.0)
	assert_eq(s.events_of("nutmeg").size(), 0, "no nutmeg against a defender who closes his legs")
	var c2 := s.carrier()
	assert_true(c2 == null or c2.team == o.team, "the defender gets the ball or it is loose")


func test_defender_waits_during_the_set_up_of_a_move() -> void:
	var m := _stage(1.0)
	var c := m.state.player(6)
	var o := m.state.player(2)
	o.job = "press"
	m.moves.start(c, o, "hook_in")
	for seed_roll in 20:
		m.state.rng.seed = seed_roll
		o.wants_tackle = false
		o.tackle_cooldown = 0.0
		m.ai.think(o, m.brains[o.team])
		assert_false(o.wants_tackle, "no dive-in while the ball is at the carrier's feet")


func test_child_nutmegs_a_lunging_defender() -> void:
	var m := MatchManager.new()
	m.setup(7, "FWD", Difficulty.load_default().sim_config(2), "manual")
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	var p := m.human()
	var o: SimPlayer = null
	for q in s.players:
		if q.team != p.team and not q.is_keeper:
			o = q
			break
	for q in s.players:
		if q != p and q != o:
			q.pos = Vector2(-10.0 + q.id, 8.0)
			q.target = q.pos
	var dir := Vector2(s.attack_sign(p.team), 0.0)
	p.pos = Vector2.ZERO
	p.facing = dir
	s.carrier_id = p.id
	s.ball.place(p.pos + dir * 0.35)
	o.pos = p.pos + dir * 1.0
	o.facing = -dir
	o.wants_tackle = true
	m.controller.set_move(dir)
	m.controller.request_tackle()
	m._drive_human(p, m.cfg.t("fixed_dt"))
	assert_eq(p.action, "nutmeg", "the skill button nutmegs a defender lunging straight in")


func test_moves_replay_identically() -> void:
	var a := _stage(1.8, true, 11)
	a.moves.start(a.state.player(6), a.state.player(2), "roulette")
	a.run_seconds(0.2)
	var b := MatchSnapshot.restore(MatchSnapshot.capture(a))
	a.run_seconds(2.0)
	b.run_seconds(2.0)
	assert_eq(a.state.state_hash(), b.state.state_hash(), "same result after a snapshot mid-move")
