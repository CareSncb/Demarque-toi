extends "res://tests/unit/unit_test.gd"
## TacticalEngine: control, pass lanes, support spots, shots.

const Fx := preload("res://tests/unit/sim/sim_fixtures.gd")


func test_control_belongs_to_the_nearest_team() -> void:
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(0, 0)},
		{"team": 1, "pos": Vector2(10, 0)},
	])
	var engine := TacticalEngine.new(state)
	assert_true(engine.control(Vector2(1, 0), 0) > 0.9, "a point next to our player is ours")
	assert_true(engine.control(Vector2(9, 0), 0) < 0.1, "a point next to an opponent is theirs")
	assert_near(engine.control(Vector2(5, 0), 0), 0.5, 0.05, "the midpoint is contested")


func test_an_opponent_in_the_lane_blocks_the_pass() -> void:
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(0, 0)},
		{"team": 0, "pos": Vector2(10, 0)},
		{"team": 1, "pos": Vector2(5, 0.3)},
		{"team": 1, "pos": Vector2(5, 10)},
	])
	var engine := TacticalEngine.new(state)
	var blocked := engine.lane_safety(Vector2(0, 0), Vector2(10, 0), 0, 9.0)
	var open := engine.lane_safety(Vector2(0, 0), Vector2(0, -10), 0, 9.0)
	note("blocked lane %.2f, open lane %.2f" % [blocked, open])
	assert_true(blocked < 0.2, "an opponent standing in the lane intercepts")
	assert_true(open > 0.9, "a lane with nobody near it is open")


func test_hiding_behind_an_opponent_is_a_worse_support_spot() -> void:
	# Carrier at (0,0); opponent at (6,0). The spot (9,0) is hidden behind him,
	# the spot (6,-6) is the same distance but visible.
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(0, 0)},
		{"team": 0, "pos": Vector2(8, -2)},
		{"team": 1, "pos": Vector2(6, 0)},
	])
	var engine := TacticalEngine.new(state)
	var me := state.players[1]
	var hidden := engine.support_value(me, Vector2(9, 0), Vector2.ZERO, Vector2(8, -2))
	var visible := engine.support_value(me, Vector2(6.4, -6.4), Vector2.ZERO, Vector2(8, -2))
	note("hidden %.2f (open %.2f) vs visible %.2f (open %.2f)" % [hidden["score"], hidden["open"], visible["score"], visible["open"]])
	assert_true(visible["score"] > hidden["score"], "an open spot beats a spot hidden behind an opponent")
	assert_true(hidden["open"] < 0.3, "the hidden spot's lane is reported as closed")


func test_standing_next_to_a_teammate_is_penalised() -> void:
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(0, 0)},
		{"team": 0, "pos": Vector2(8, 5)},
		{"team": 0, "pos": Vector2(8, -5)},
	])
	var engine := TacticalEngine.new(state)
	var me := state.players[2]
	var crowded := engine.support_value(me, Vector2(8, 4), Vector2.ZERO, Vector2(8, -5))
	var spread := engine.support_value(me, Vector2(8, -5), Vector2.ZERO, Vector2(8, -5))
	assert_true(crowded["crowd"] > 0.5, "the crowding part sees the teammate")
	assert_true(spread["score"] > crowded["score"], "spreading out beats standing in a teammate's zone")


func test_best_support_point_leaves_the_shadow_of_a_marker() -> void:
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(-5, 0)},
		{"team": 0, "pos": Vector2(5, 0)},
		{"team": 1, "pos": Vector2(1, 0)},
	])
	var engine := TacticalEngine.new(state)
	var me := state.players[1]
	var best := engine.best_support_point(me, Vector2(-5, 0), me.pos, me.pos)
	var point: Vector2 = best["point"]
	note("moved from (5,0) to (%.1f,%.1f)" % [point.x, point.y])
	assert_true(absf(point.y) > 1.5, "the receiver steps out of the opponent's shadow")
	assert_true(best["parts"]["open"] > 0.5, "the chosen spot has an open lane")


func test_central_close_shots_are_better() -> void:
	var state := Fx.state_with([
		{"team": 0, "pos": Vector2(0, 0)},
		{"team": 1, "role": "GK", "pos": Vector2(17, 0)},
	])
	var engine := TacticalEngine.new(state)
	var close: float = engine.shot_quality(Vector2(11, 0), 0)["quality"]
	var wide: float = engine.shot_quality(Vector2(14, 10), 0)["quality"]
	var far: float = engine.shot_quality(Vector2(-5, 0), 0)["quality"]
	assert_true(close > wide, "central beats a tight angle")
	assert_eq(far, 0.0, "out of range has no shot value")
