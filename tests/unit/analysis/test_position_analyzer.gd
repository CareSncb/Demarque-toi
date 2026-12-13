extends "res://tests/unit/unit_test.gd"
## PositionAnalyzer: real errors are found, defensible choices are not punished.

const Fx := preload("res://tests/unit/analysis/analysis_fixtures.gd")

const CHILD := 2  # our LEFT


func _analyzer(manager: MatchManager) -> PositionAnalyzer:
	return PositionAnalyzer.new(manager, AnalysisConfig.load_default())


func test_situations_are_read_from_the_match() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	var child := m.state.player(CHILD)
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "build_up", "A: our defender has the ball")
	Fx.give(m, 4, true)
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "teammate_attack", "C: a teammate carries it further up")
	Fx.give(m, 9, true)
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "defending", "E: an opponent comes with the ball")
	Fx.give(m, 1, false)
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "counter_attack", "D: we have just won it back")
	Fx.give(m, 9, false)
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "ball_lost", "B: we have just lost it")
	Fx.give(m, -1, false, Vector2(0, 0))
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "loose_ball", "nobody has the ball")
	m.state.restart = {"kind": "kick_in"}
	assert_eq(SituationReader.read(m.state, m.brains[0], child), "restart", "the ball is out of play")


func test_hiding_behind_an_opponent_is_found_and_the_ideal_is_open() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	var a := _analyzer(m).assess(m.state.player(CHILD))
	assert_true(a["judged"], "a support position is judged")
	assert_eq(a["issue"], "hidden", "the child is hidden behind the opponent between him and the ball")
	var details: Dictionary = a["details"]
	assert_true(float(details["best"]["open"]) > 0.6, "the recommended spot has an open passing lane")
	assert_true(float(details["mine"]["open"]) < 0.35, "his own lane is closed")
	assert_true((a["ideal"] as Vector2).distance_to(m.state.player(CHILD).pos) > 1.5, "the recommended spot is elsewhere")


func test_a_different_spot_that_is_nearly_as_good_is_not_an_error() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	var analyzer := _analyzer(m)
	var child := m.state.player(CHILD)
	var a := analyzer.assess(child)
	var ideal: Vector2 = a["ideal"]
	var from := m.state.carrier().pos
	var home := m.engine.anchor(child, "attack")
	var best: float = m.engine.support_value(child, ideal, from, home)["score"]
	var tolerance := AnalysisConfig.load_default().t("support_gap_ok")
	var other := Vector2.INF
	for ix in range(-6, 7):
		for iy in range(-6, 7):
			var point := ideal + Vector2(ix, iy)
			if point.distance_to(ideal) < 3.0 or absf(point.y) > 11.5:
				continue
			if best - float(m.engine.support_value(child, point, from, home)["score"]) < tolerance * 0.8:
				other = point
				break
		if other != Vector2.INF:
			break
	assert_true(other != Vector2.INF, "there is another good spot at least 3 m from the ideal one")
	child.pos = other
	var b := analyzer.assess(child)
	assert_eq(b["issue"], "", "a spot nearly as good as the ideal one is accepted (judged by value, not distance)")


func test_standing_next_to_the_carrier_is_found() -> void:
	var positions := Fx.build_up_positions()
	positions[CHILD] = Vector2(-9, -1.5)
	var m := Fx.scene(positions, 1)
	var a := _analyzer(m).assess(m.state.player(CHILD))
	assert_eq(a["issue"], "too_close_carrier", "too close to the teammate with the ball")


func test_counter_attack_asks_to_go_forward_quickly() -> void:
	var positions := Fx.build_up_positions()
	positions[3] = Vector2(0, 6)
	positions[CHILD] = Vector2(-13, -8)
	var m := Fx.scene(positions, 3, "LEFT", false)
	var child := m.state.player(CHILD)
	var a := _analyzer(m).assess(child)
	assert_eq(a["situation"], "counter_attack", "we have just won the ball")
	assert_eq(a["issue"], "no_counter", "staying behind during a counter-attack is an error")
	child.vel = Vector2(4.5, 0)
	var b := _analyzer(m).assess(child)
	assert_true(b["issue"] != "no_counter", "sprinting forward is the right reaction")


func test_after_losing_the_ball_staying_up_front_is_an_error_but_running_back_is_not() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(0, 0)
	positions[CHILD] = Vector2(8, -5)
	var m := Fx.scene(positions, 1, "LEFT", true)
	Fx.give(m, 9, false)
	var child := m.state.player(CHILD)
	var analyzer := _analyzer(m)
	var a := analyzer.assess(child)
	assert_eq(a["situation"], "ball_lost", "situation B")
	assert_true(child.job != "press", "the defender is the presser here")
	assert_eq(a["issue"], "no_recovery", "staying in front of the ball after losing it")
	child.vel = Vector2(-4.5, 0)
	var b := analyzer.assess(child)
	assert_true(b["issue"] != "no_recovery", "running back is the right reaction")


func test_marking_on_the_wrong_side_leaving_the_man_free_and_marking_well() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(0, 4)   # carrier, close enough to make the man dangerous
	positions[7] = Vector2(-8, -6)  # the child's man, near our goal
	var m := Fx.scene(positions, 9)
	var child := m.state.player(CHILD)
	child.job = "mark"
	child.mark_id = 7
	var analyzer := _analyzer(m)
	child.pos = Vector2(-5, -6)
	assert_eq(analyzer.assess(child)["issue"], "wrong_side", "close to his man but on the wrong side")
	child.pos = Vector2(4, -10)
	assert_eq(analyzer.assess(child)["issue"], "man_free", "far from his man")
	child.pos = Vector2(-10, -5.4)
	assert_eq(analyzer.assess(child)["issue"], "", "close, between his man and our goal")


func test_marking_another_free_opponent_is_accepted() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(4, 6)
	positions[7] = Vector2(-8, -6)
	positions[8] = Vector2(-6, 9)
	var m := Fx.scene(positions, 9)
	var child := m.state.player(CHILD)
	child.job = "mark"
	child.mark_id = 7
	m.state.player(3).pos = Vector2(2, -10)  # nobody else near opponent 8
	child.pos = Vector2(-8, 8.5)
	var a := _analyzer(m).assess(child)
	assert_eq(a["issue"], "", "marking another dangerous opponent that nobody marks is defensible")
	assert_eq(a["alt_job"], "mark", "the analyzer says which other choice it accepted")


func test_two_players_on_the_ball_is_found() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(-3, 0)
	positions[1] = Vector2(-4.4, 0)
	positions[CHILD] = Vector2(-2.6, 1.0)
	var m := Fx.scene(positions, 9)
	m.state.player(1).job = "press"
	var child := m.state.player(CHILD)
	child.job = "cover"
	assert_eq(_analyzer(m).assess(child)["issue"], "double_press", "the teammate presses already: cover instead")


func test_keeper_out_of_position() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(-8, 3)
	var m := Fx.scene(positions, 9, "GK")
	var keeper := m.state.player(0)
	keeper.pos = Vector2(-11, 7)
	var analyzer := _analyzer(m)
	var a := analyzer.assess(keeper)
	assert_eq(a["issue"], "keeper_place", "the keeper left his goal open")
	keeper.pos = a["ideal"]
	assert_eq(analyzer.assess(keeper)["issue"], "", "on the line between ball and goal is right")


func test_nothing_is_judged_when_the_ball_is_out_of_play() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	m.state.restart = {"kind": "kick_in"}
	assert_false(_analyzer(m).assess(m.state.player(CHILD))["judged"], "restarts are not judged")
