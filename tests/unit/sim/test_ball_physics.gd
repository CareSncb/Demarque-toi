extends "res://tests/unit/unit_test.gd"
## BallPhysics: friction, bounces, curl, prediction.

var cfg: SimConfig


func before_each() -> void:
	cfg = SimConfig.load_default()


func _roll(ball: BallPhysics, seconds: float) -> float:
	var top := ball.height
	var steps := int(seconds / cfg.t("fixed_dt"))
	for _i in steps:
		ball.step(cfg.t("fixed_dt"), cfg)
		top = maxf(top, ball.height)
	return top


func test_rolling_ball_slows_and_stops() -> void:
	var ball := BallPhysics.new()
	ball.kick(Vector2.RIGHT, 8.0)
	_roll(ball, 12.0)
	assert_near(ball.speed(), 0.0, 0.001, "a rolling ball stops on grass")
	note("8 m/s ground pass rolls %.1f m" % ball.pos.x)
	assert_true(ball.pos.x > 8.0 and ball.pos.x < 25.0, "an 8 m/s pass rolls a plausible distance")


func test_lofted_ball_bounces_lower_each_time() -> void:
	var ball := BallPhysics.new()
	ball.kick(Vector2.RIGHT, 6.0, 6.0)
	var peaks: Array[float] = []
	var rising := true
	var last := 0.0
	for _i in 300:
		ball.step(cfg.t("fixed_dt"), cfg)
		if rising and ball.height < last:
			peaks.append(last)
			rising = false
		elif not rising and ball.height > last:
			rising = true
		last = ball.height
	assert_true(peaks.size() >= 2, "a lofted ball bounces at least once")
	if peaks.size() >= 2:
		assert_near(peaks[0], 36.0 / (2.0 * 9.81), 0.2, "first peak follows v^2 / 2g")
		assert_true(peaks[1] < peaks[0] * 0.5, "the bounce is lower than the first flight")
	assert_false(ball.is_airborne(), "the ball ends on the ground")


func test_spin_curls_the_ball() -> void:
	var ball := BallPhysics.new()
	ball.kick(Vector2.RIGHT, 12.0, 0.0, 0.5)
	_roll(ball, 1.0)
	assert_true(ball.pos.y > 0.5, "positive spin bends the ball toward +y")


func test_prediction_matches_simulation() -> void:
	var ball := BallPhysics.new()
	ball.kick(Vector2(1, 0.3), 10.0, 3.0)
	var path := ball.predict_path(cfg, 1.0, 0.1)
	var ghost := ball.copy()
	for _i in 30:
		ghost.step(0.1 / 3.0, cfg)
	var predicted := path[path.size() - 1]
	assert_near(predicted.x, ghost.pos.x, 0.001, "predicted x after 1 s")
	assert_near(predicted.y, ghost.pos.y, 0.001, "predicted y after 1 s")
	assert_eq(ball.pos, Vector2.ZERO, "predicting does not move the real ball")
