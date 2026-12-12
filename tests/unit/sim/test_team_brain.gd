extends "res://tests/unit/unit_test.gd"
## TeamBrain: one presser, one cover, one chaser; never the whole team on the ball.

const Fx := preload("res://tests/unit/sim/sim_fixtures.gd")


func _five_v_five() -> MatchState:
	return Fx.state_with([
		{"team": 0, "role": "GK", "pos": Vector2(-17, 0)},
		{"team": 0, "role": "DEF", "pos": Vector2(-10, 0)},
		{"team": 0, "role": "LEFT", "pos": Vector2(-4, -6)},
		{"team": 0, "role": "RIGHT", "pos": Vector2(-4, 6)},
		{"team": 0, "role": "FWD", "pos": Vector2(2, 0)},
		{"team": 1, "role": "GK", "pos": Vector2(17, 0)},
		{"team": 1, "role": "DEF", "pos": Vector2(10, 0)},
		{"team": 1, "role": "LEFT", "pos": Vector2(-2, 6)},
		{"team": 1, "role": "RIGHT", "pos": Vector2(4, -6)},
		{"team": 1, "role": "FWD", "pos": Vector2(-6, 1)},
	])


func _jobs(state: MatchState, team: int) -> Dictionary:
	var count := {}
	for p in state.team_players(team):
		count[p.job] = int(count.get(p.job, 0)) + 1
	return count


func test_defending_team_sends_one_presser_and_one_cover() -> void:
	var state := _five_v_five()
	var engine := TacticalEngine.new(state)
	state.carrier_id = 9
	state.possession_team = 1
	state.ball.place(Vector2(-6, 1))
	var brain := TeamBrain.new(0, state, engine)
	brain.assign()
	var jobs := _jobs(state, 0)
	assert_eq(jobs.get("press", 0), 1, "exactly one presser")
	assert_eq(jobs.get("cover", 0), 1, "exactly one cover")
	assert_eq(jobs.get("keeper", 0), 1, "the keeper stays keeper")
	assert_eq(int(jobs.get("mark", 0)) + int(jobs.get("shape", 0)), 2, "the others mark or hold their zone")
	var presser: SimPlayer = state.player(brain.presser_id)
	assert_true(presser.role == "DEF" or presser.role == "LEFT" or presser.role == "RIGHT", "the presser is a nearby defender")


func test_loose_ball_has_a_single_chaser_per_team() -> void:
	var state := _five_v_five()
	var engine := TacticalEngine.new(state)
	state.carrier_id = -1
	state.ball.place(Vector2(0, 0))
	for team in 2:
		TeamBrain.new(team, state, engine).assign()
		var jobs := _jobs(state, team)
		assert_eq(int(jobs.get("chase", 0)) + int(jobs.get("receive", 0)), 1, "team %d sends one player to the loose ball" % team)


func test_attacking_team_has_one_carrier_and_supports() -> void:
	var state := _five_v_five()
	var engine := TacticalEngine.new(state)
	state.carrier_id = 1
	state.possession_team = 0
	state.ball.place(Vector2(-10, 0))
	TeamBrain.new(0, state, engine).assign()
	var jobs := _jobs(state, 0)
	assert_eq(jobs.get("carry", 0), 1, "one carrier")
	assert_true(int(jobs.get("run", 0)) <= 1, "at most one depth runner")
	assert_eq(int(jobs.get("support", 0)) + int(jobs.get("run", 0)), 3, "the three others offer solutions")
