extends "res://tests/unit/unit_test.gd"
## Lot 27: the ball and the goal frame (posts and bar), plus rolling and
## bounces that the rest of the game relies on.


func _cfg() -> SimConfig:
	return SimConfig.load_default()


## Rolls a ball from `from` with velocity `vel` (and lift) for `seconds`.
func _fly(cfg: SimConfig, from: Vector2, vel: Vector2, lift := 0.0, height := 0.0, seconds := 1.0) -> BallPhysics:
	var b := BallPhysics.new()
	b.place(from)
	b.height = height
	b.vel = vel
	b.vz = lift
	for _i in int(seconds / cfg.t("fixed_dt")):
		b.step(cfg.t("fixed_dt"), cfg)
	return b


func test_a_shot_on_the_post_bounces_back_into_play() -> void:
	var cfg := _cfg()
	var post_y := cfg.goal_width * 0.5
	var b := _fly(cfg, Vector2(cfg.half_length - 6.0, post_y), Vector2(18.0, 0.0), 0.0, 0.0, 0.6)
	note("after the post: x %.2f, speed x %.1f" % [b.pos.x, b.vel.x])
	assert_eq(b.frame_hits, 1, "one hit on the frame")
	assert_eq(b.last_frame, "post", "the post")
	assert_true(b.vel.x < 0.0, "comes back out")
	assert_true(absf(b.pos.x) < cfg.half_length, "still in the pitch")


func test_a_glancing_post_hit_goes_in() -> void:
	var cfg := _cfg()
	# Ball centre passes just inside the post: it touches it and still crosses.
	var y := cfg.goal_width * 0.5 - 0.13
	var b := _fly(cfg, Vector2(cfg.half_length - 6.0, y + 6.0 / 18.0), Vector2(18.0, -1.0), 0.0, 0.0, 0.6)
	note("glancing: hits %d, x %.2f, y %.2f" % [b.frame_hits, b.pos.x, b.pos.y])
	assert_eq(b.frame_hits, 1, "touches the post")
	assert_true(b.pos.x > cfg.half_length, "crosses the line")
	assert_true(absf(b.pos.y) < cfg.goal_width * 0.5, "between the posts")


func test_the_bar_sends_a_high_shot_back_or_over() -> void:
	var cfg := _cfg()
	var start := Vector2(cfg.half_length - 5.0, 0.0)
	# A shot that reaches the line at the bar's height (gravity compensated).
	var lift := cfg.t("gravity") * (5.0 / 20.0) * 0.5
	var b := _fly(cfg, start, Vector2(20.0, 0.0), lift, cfg.goal_height, 0.5)
	note("bar: hits %d (%s), x %.2f, h %.2f" % [b.frame_hits, b.last_frame, b.pos.x, b.height])
	assert_eq(b.last_frame, "bar", "hits the bar")
	assert_true(b.vel.x < 0.0, "a ball hitting the bar head-on comes back")
	var over := _fly(cfg, start, Vector2(20.0, 0.0), lift, cfg.goal_height + 0.4, 0.5)
	assert_eq(over.frame_hits, 0, "a ball well above the bar flies over")


func test_a_ground_shot_between_the_posts_does_not_touch_the_frame() -> void:
	var cfg := _cfg()
	var b := _fly(cfg, Vector2(cfg.half_length - 8.0, 0.4), Vector2(15.0, 0.0), 0.0, 0.0, 0.8)
	assert_eq(b.frame_hits, 0, "nothing in the way")
	assert_true(b.pos.x > cfg.half_length, "goes in")


func test_the_prediction_sees_the_post() -> void:
	var cfg := _cfg()
	var b := BallPhysics.new()
	b.place(Vector2(cfg.half_length - 6.0, cfg.goal_width * 0.5))
	b.kick(Vector2.RIGHT, 18.0)
	var path := b.predict_path(cfg, 1.0)
	var furthest := -INF
	for point in path:
		furthest = maxf(furthest, point.x)
	assert_true(furthest < cfg.half_length, "the predicted ball never crosses the line")
	assert_true(path[-1].x < path[5].x, "and comes back")


func test_post_hits_are_logged_and_replayed() -> void:
	var m := MatchManager.new()
	m.setup(3, "", Difficulty.load_default().sim_config(2))
	var s := m.state
	s.restart = {}
	s.carrier_id = -1
	var sign := s.attack_sign(0)
	s.ball.place(Vector2(sign * (m.cfg.half_length - 5.0), m.cfg.goal_width * 0.5))
	s.ball.kick(Vector2(sign, 0.0), 18.0)
	s.last_touch_team = 0
	for p in s.players:
		p.pos.x = clampf(p.pos.x, -10.0, 10.0)
	var copy := MatchSnapshot.restore(MatchSnapshot.capture(m))
	m.run_seconds(1.0)
	copy.run_seconds(1.0)
	assert_eq(s.events_of("woodwork").size(), 1, "the post hit is an event")
	assert_eq(s.events_of("goal").size(), 0, "no goal")
	assert_eq(m.state.state_hash(), copy.state.state_hash(), "same after a snapshot")


func test_rolling_and_bounces_stay_credible() -> void:
	var cfg := _cfg()
	var b := BallPhysics.new()
	b.kick(Vector2.RIGHT, 10.0)
	var t := 0.0
	while b.speed() > 0.05 and t < 20.0:
		b.step(cfg.t("fixed_dt"), cfg)
		t += cfg.t("fixed_dt")
	note("10 m/s pass rolls %.1f m in %.1f s" % [b.pos.x, t])
	assert_true(b.pos.x > 15.0 and b.pos.x < 35.0, "a firm pass crosses most of a 5-a-side pitch")
	var chip := BallPhysics.new()
	chip.kick(Vector2.RIGHT, 10.0, 5.0)
	var peak := 0.0
	for _i in 90:
		chip.step(cfg.t("fixed_dt"), cfg)
		peak = maxf(peak, chip.height)
	note("chip peak %.2f m" % peak)
	assert_true(peak > 1.0 and peak < 1.5, "a chip rises about a metre and a quarter")


func test_a_curled_shot_bends_back_to_the_far_post() -> void:
	var m := MatchManager.new()
	m.setup(4, "", Difficulty.load_default().sim_config(2))
	var cfg := m.cfg
	var sign := m.state.attack_sign(0)
	var origin := Vector2(sign * (cfg.half_length - 10.0), 5.0)
	var aim := Vector2(sign * cfg.half_length, -1.0)
	var speed := cfg.t("shot_speed")
	var bend := m.actions.curl_for(origin, aim, speed, 1.0, 0.0)
	assert_true(bend != 0.0, "a wide shot to the far post can be curled")
	assert_eq(m.actions.curl_for(Vector2(origin.x, 0.5), aim, speed, 1.0, 0.0), 0.0, "not from the middle")
	assert_eq(m.actions.curl_for(origin, Vector2(aim.x, 1.0), speed, 1.0, 0.0), 0.0, "not to the near post")
	assert_eq(m.actions.curl_for(origin, aim, speed, 1.0, 0.99), 0.0, "not every time")
	var b := BallPhysics.new()
	b.place(origin)
	var dir := origin.direction_to(aim).rotated(-bend * origin.distance_to(aim) / speed * 0.5)
	b.kick(dir, speed, 0.0, bend)
	var widest := 0.0
	var line := origin.direction_to(aim)
	for _i in 40:
		b.step(cfg.t("fixed_dt"), cfg)
		var off := (b.pos - origin) - line * (b.pos - origin).dot(line)
		widest = maxf(widest, off.length())
		if absf(b.pos.x) >= cfg.half_length:
			break
	note("curl: arrives at y %.2f (aim %.2f), %.2f m off the straight line" % [b.pos.y, aim.y, widest])
	assert_true(absf(b.pos.y - aim.y) < 0.6, "arrives near the aim")
	assert_true(widest > 0.3, "the path is bent")
