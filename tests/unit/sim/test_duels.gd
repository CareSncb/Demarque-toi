extends "res://tests/unit/unit_test.gd"
## Lot 24: physical duels, sliding tackles and contact reactions.
## Staged situations use the same layout as tools/measure_duels.gd.

const Fx := preload("res://tests/unit/sim/sim_fixtures.gd")


## A manual match with the child (DEF) and one opponent carrier alone in midfield.
## `angle` is where the child stands around the carrier (0 = in front).
func _stage(angle: float, gap: float, speed: float, seed := 7) -> MatchManager:
	var m := MatchManager.new()
	m.setup(seed, "DEF", Difficulty.load_default().sim_config(2), "manual")
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	var p := m.human()
	var c := s.player(6)
	for other in s.players:
		if other != p and other != c:
			other.pos = Vector2(-10.0 + other.id, 8.0)
			other.target = other.pos
	c.pos = Vector2(1.0, 0.0)
	c.facing = Vector2.LEFT
	c.vel = Vector2.LEFT * speed
	c.target = Vector2(-12, 0)
	c.desired_speed = speed
	c.dribble_dir = Vector2.LEFT
	c.think_timer = 5.0
	c.job = "carry"
	s.carrier_id = c.id
	s.ball.place(c.pos + Vector2.LEFT * 0.45)
	p.pos = c.pos + Vector2.LEFT.rotated(angle) * gap
	p.facing = p.pos.direction_to(c.pos)
	m._assign_timer = 5.0
	for _w in 3:
		m.step(m.cfg.t("fixed_dt"))
	return m


func _types(m: MatchManager) -> Array[String]:
	var list: Array[String] = []
	for e in m.state.events:
		list.append(String(e.type))
	return list


func test_bodies_never_overlap_during_a_match() -> void:
	var m := Fx.match(21)
	var dt := m.cfg.t("fixed_dt")
	var min_gap := m.cfg.t("player_radius") * 2.0
	var closest := INF
	var last := {}
	var worst_step := 0.0
	for _i in int(90.0 / dt):
		m.step(dt)
		var live := m.state.in_play()
		for i in m.state.players.size():
			var a := m.state.players[i]
			if live and last.has(a.id):
				worst_step = maxf(worst_step, a.pos.distance_to(last[a.id]))
			last[a.id] = a.pos
			for j in range(i + 1, m.state.players.size()):
				if live:
					closest = minf(closest, a.pos.distance_to(m.state.players[j].pos))
	note("closest bodies %.3f m (min %.3f), largest step %.3f m" % [closest, min_gap, worst_step])
	assert_true(closest >= min_gap - 0.005, "no player passes through another")
	assert_true(worst_step < 0.35, "no visible teleport")


func test_shoulder_charge_unbalances_the_weaker_side() -> void:
	var m := _stage(PI * 0.5, 0.5, 2.0)
	var p := m.human()
	var c := m.state.player(6)
	var duels := m.duels
	# Shoulder to shoulder, the child arrives fast from the carrier's side.
	duels.after_impulse(p, c, p.pos.direction_to(c.pos), p.pos.direction_to(c.pos) * 2.5, 3.0)
	assert_true(c.balance_loss > 0.0, "carrier loses some balance")
	assert_true(p.balance_loss > 0.0, "the charger is shaken too")
	var front := duels.brace(c, 1.0)
	var behind := duels.brace(c, -1.0)
	assert_true(behind > front, "a contact from behind is harder to absorb than one faced")
	var balance := c.balance_loss
	m.run_seconds(1.0)
	assert_true(c.balance_loss < balance, "balance comes back with time")


func test_slide_from_behind_is_a_foul_and_a_free_kick() -> void:
	var m := _stage(PI, 1.7, 1.3)
	var c := m.state.player(6)
	m.controller.request_slide()
	m.run_seconds(1.0)
	var fouls := m.state.events_of("foul")
	assert_eq(fouls.size(), 1, "one foul whistled")
	if fouls.is_empty():
		return
	assert_eq(String(fouls[0].kind), "slide", "foul kind")
	assert_eq(int(fouls[0].against), c.id, "against the carrier")
	assert_eq(m.state.events_of("tackle_won").size(), 0, "a foul never wins the ball")
	assert_true(m.state.events_of("fall").size() >= 1, "the carrier falls")
	assert_eq(String(m.state.restart.get("kind", "")), "free_kick", "free kick restart")
	assert_eq(int(m.state.restart.get("team", -1)), c.team, "for the fouled team")


func test_clean_slide_takes_the_ball_first() -> void:
	var m := _stage(0.0, 2.4, 3.0)
	var c := m.state.player(6)
	# Too slow to react: this test is about the slide, not the evasion.
	c.reaction = 99.0
	m.controller.request_slide()
	var dt := m.cfg.t("fixed_dt")
	var contact_gap := -1.0
	for _i in int(1.0 / dt):
		m.step(dt)
		var p := m.human()
		if p.slide_ball_at == m.state.clock:
			contact_gap = (m.state.ball.pos - p.pos).dot(p.slide_dir)
	assert_eq(m.state.events_of("tackle_won").size(), 1, "ball won")
	assert_eq(m.state.events_of("foul").size(), 0, "no foul")
	note("ball met %.2f m along the slide (leg %.2f m)" % [contact_gap, m.cfg.t("slide_reach")])
	assert_true(contact_gap > 0.0 and contact_gap <= m.cfg.t("slide_reach") + m.duels.d("slide_ball_far"), "ball met where the leg is")
	assert_true(m.state.carrier_id != c.id, "carrier lost it")


func test_carrier_can_hurdle_a_slide() -> void:
	var m := _stage(0.0, 1.2, 3.0)
	var p := m.human()
	var c := m.state.player(6)
	m.controller.request_slide()
	m.step(m.cfg.t("fixed_dt"))
	assert_eq(p.action, "slide", "sliding")
	var before := m.state.ball.vel
	m.duels.evade(c, p)
	assert_eq(c.action, "hurdle", "carrier hops")
	assert_eq(m.state.events_of("evade").size(), 1, "evasion logged")
	var side := p.slide_dir.orthogonal()
	var knock := m.state.ball.vel
	assert_true(absf(knock.normalized().dot(side)) > 0.5, "ball pushed round the legs, not into them")
	assert_true(knock.length() > before.length(), "ball knocked on")
	m.run_seconds(0.8)
	assert_eq(m.state.events_of("tackle_won").size(), 0, "slide misses after a hurdle")


func test_free_ball_bounces_off_a_fallen_body() -> void:
	var m := _stage(PI * 0.5, 5.0, 0.0)
	var s := m.state
	var q := s.player(7)
	q.pos = Vector2(0.0, 3.0)
	q.vel = Vector2.ZERO
	m.duels.fall(q, Vector2.RIGHT)
	s.carrier_id = -1
	s.ball.place(Vector2(-2.0, 3.0))
	s.ball.kick(Vector2.RIGHT, 5.0)
	s.last_touch_id = -1
	var dt := m.cfg.t("fixed_dt")
	var through := false
	for _i in int(0.8 / dt):
		m.step(dt)
		if s.ball.height < 0.3 and s.ball.pos.distance_to(q.pos) < m.duels.d("body_radius") - 0.02:
			through = true
	assert_false(through, "the ball does not roll through a body on the ground")
	assert_true(s.events_of("deflection").size() >= 1, "it bounces off")


func test_standing_tackle_needs_the_ball_in_reach() -> void:
	var m := _stage(0.0, 0.7, 0.0)
	var p := m.human()
	var s := m.state
	s.ball.place(s.player(6).pos + Vector2.RIGHT * 0.6)
	p.wants_tackle = true
	m._tackles()
	assert_true(p.action != "tackle", "no tackle through the carrier's body")
	s.ball.place(p.pos + Vector2.RIGHT * 0.5)
	p.wants_tackle = true
	m._tackles()
	assert_eq(p.action, "tackle", "tackle when the ball is within the leg's reach")


func test_free_kick_ball_rolls_back_without_jump() -> void:
	var m := _stage(PI, 1.7, 1.3)
	m.controller.request_slide()
	var dt := m.cfg.t("fixed_dt")
	var biggest := 0.0
	var last := m.state.ball.pos
	var taken := false
	var closest_down := INF
	for _i in int(8.0 / dt):
		m.step(dt)
		# While the free kick is being set up (the kick itself may be fast).
		if not m.state.restart.is_empty():
			biggest = maxf(biggest, m.state.ball.pos.distance_to(last))
			if m.state.ball.vel.is_zero_approx():
				for q in m.state.players:
					if m.duels.grounded(q):
						closest_down = minf(closest_down, m.state.ball.pos.distance_to(q.pos))
		last = m.state.ball.pos
		if m.state.restart.is_empty() and not m.state.events_of("foul").is_empty():
			taken = true
			break
	note("largest ball step %.3f m, closest to a fallen body %.2f m" % [biggest, closest_down])
	assert_true(closest_down >= m.duels.d("ball_return_clearance") - 0.01, "ball carried round the fallen player")
	assert_true(taken, "free kick taken")
	assert_true(biggest < 0.3, "ball never jumps to the spot")


func test_duels_replay_identically() -> void:
	var a := _stage(PI, 1.7, 1.3, 11)
	a.controller.request_slide()
	a.run_seconds(0.3)
	var b := MatchSnapshot.restore(MatchSnapshot.capture(a))
	var before := a.state.events.size()
	a.run_seconds(3.0)
	b.run_seconds(3.0)
	assert_eq(a.state.state_hash(), b.state.state_hash(), "same result after a snapshot mid-duel")
	assert_eq(_types(a).slice(before), _types(b).slice(b.state.events.size() - (a.state.events.size() - before)), "same events")
	assert_true(_types(a).has("foul"), "the duel was under way")
