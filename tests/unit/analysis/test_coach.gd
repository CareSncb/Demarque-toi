extends "res://tests/unit/unit_test.gd"
## DecisionAnalyzer and EducationalFeedback: risks are not errors, the coach
## waits, escalates only on real consequences, praises fixes, keeps the rhythm.

const Fx := preload("res://tests/unit/analysis/analysis_fixtures.gd")

const CHILD := 2


## The child (LEFT) has the ball; FWD is behind an opponent, RIGHT is free.
func _on_ball_scene() -> MatchManager:
	return Fx.scene([
		Vector2(-16.5, 0), Vector2(-10, 0), Vector2(-4, -5), Vector2(-2, 7), Vector2(6, -5),
		Vector2(16.5, 0), Vector2(9, 4), Vector2(1, -5), Vector2(6, 9), Vector2(-1, -2),
	], CHILD)


func _event(m: MatchManager, data: Dictionary) -> Dictionary:
	var e := {"t": m.state.clock}
	e.merge(data)
	return e


func test_a_blocked_pass_is_an_error_only_when_it_is_intercepted() -> void:
	var m := _on_ball_scene()
	var decisions := DecisionAnalyzer.new(m, AnalysisConfig.load_default())
	var child := m.state.player(CHILD)
	decisions.watch_carrier(child)
	var risky := _event(m, {"type": "pass", "team": 0, "player": CHILD, "to": 4, "x": 6.0, "y": -5.0, "lane": 0.1})
	assert_eq(decisions.on_event(risky, child).size(), 0, "no verdict before we know what happened")
	var verdicts := decisions.on_event(_event(m, {"type": "interception", "team": 1, "player": 7, "from": CHILD}), child)
	assert_eq(verdicts.size(), 1, "one verdict once the pass is intercepted")
	assert_eq(verdicts[0]["kind"], "error", "an intercepted pass into a closed lane is an error")
	assert_eq(verdicts[0]["code"], "pass_blocked", "error code")
	assert_true((verdicts[0]["ideal"] as Vector2).distance_to(m.state.player(3).pos) < 0.01, "the better option was the free teammate")
	# The same risky pass that gets through is a justified risk.
	decisions.watch_carrier(child)
	decisions.on_event(risky, child)
	var lucky := decisions.on_event(_event(m, {"type": "pass_complete", "team": 0, "player": CHILD, "to": 4}), child)
	assert_eq(lucky.size(), 1, "a verdict when the pass arrives")
	assert_eq(lucky[0]["kind"], "risk", "a risk that worked is not an error")


func test_a_safe_pass_to_the_free_teammate_is_a_good_decision() -> void:
	var m := _on_ball_scene()
	var decisions := DecisionAnalyzer.new(m, AnalysisConfig.load_default())
	var child := m.state.player(CHILD)
	decisions.watch_carrier(child)
	var mate := m.state.player(3)
	decisions.on_event(_event(m, {"type": "pass", "team": 0, "player": CHILD, "to": 3, "x": mate.pos.x, "y": mate.pos.y, "lane": 0.95}), child)
	var verdicts := decisions.on_event(_event(m, {"type": "pass_complete", "team": 0, "player": CHILD, "to": 3}), child)
	assert_eq(verdicts.size(), 1, "one verdict")
	assert_eq(verdicts[0]["kind"], "good", "a safe pass to the best option is praised")


func test_losing_the_ball_with_a_free_teammate_is_keep_too_long() -> void:
	var m := _on_ball_scene()
	var child := m.state.player(CHILD)
	m.state.player(9).pos = child.pos + Vector2(1.2, 0.4)  # an opponent on him
	var decisions := DecisionAnalyzer.new(m, AnalysisConfig.load_default())
	decisions.watch_carrier(child)
	var verdicts := decisions.on_event(_event(m, {"type": "tackle_won", "team": 1, "player": 9, "against": CHILD}), child)
	assert_eq(verdicts.size(), 1, "the loss is judged")
	assert_eq(verdicts[0]["code"], "keep_too_long", "a teammate was free and an opponent was on him")
	# Without pressure, losing the ball is not judged as keeping it too long.
	m.state.player(9).pos = Vector2(-1, -12)
	m.state.player(7).pos = Vector2(8, -11)
	decisions.watch_carrier(child)
	var calm := decisions.on_event(_event(m, {"type": "tackle_won", "team": 1, "player": 9, "against": CHILD}), child)
	assert_eq(calm.size(), 0, "no pressure, no reproach")


func test_the_coach_waits_then_shows_the_place_then_praises_the_fix() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	var made := Fx.coach(m)
	var coach: EducationalFeedback = made["coach"]
	var log: Dictionary = made["log"]
	Fx.think(m, coach, 2.0)
	assert_eq((log["hints"] as Array).size(), 0, "no correction during the first two seconds: the child may react alone")
	Fx.think(m, coach, 2.0)
	var hints: Array = log["hints"]
	assert_true(hints.size() >= 1 and not (hints[0] as Dictionary).is_empty(), "then a circle shows the right place")
	assert_eq(hints[0]["code"], "hidden", "the right error is shown")
	assert_eq(int(hints[0]["level"]), 1, "a placement error is level 1")
	var messages: Array = log["messages"]
	assert_true(messages.size() == 1 and messages[0]["kind"] == "prompt", "level 1 the first time: a short prompt, not a speech")
	assert_eq(messages[0]["text"], GameData.text("coach.issues.hidden.short"), "the prompt is the short text")
	# The child runs to the place shown.
	var child := m.state.player(CHILD)
	child.pos = hints[hints.size() - 1]["ideal"]
	child.vel = Vector2(3, 0)
	Fx.think(m, coach, 0.4)
	assert_true((log["hints"] as Array).back().is_empty(), "the circle disappears once he is there")
	assert_eq(messages.back()["kind"], "praise", "and he is praised")
	assert_eq(int(coach.stats["good_moves"]), 1, "a relevant move is counted")


func test_no_judgement_while_the_child_has_not_taken_control() -> void:
	var m := Fx.scene(Fx.build_up_positions(), 1)
	m.controller.active = false
	var made := Fx.coach(m)
	Fx.think(m, made["coach"], 6.0)
	assert_eq((made["log"]["hints"] as Array).size(), 0, "the autopilot's choices are not the child's")
	assert_eq(float(made["coach"].stats["judged_seconds"]), 0.0, "and they are not counted")


func test_level_3_when_the_free_man_shoots_then_a_card_at_the_next_stoppage() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(0, 4)
	positions[7] = Vector2(-8, -6)
	positions[CHILD] = Vector2(4, -10)
	var m := Fx.scene(positions, 9)
	var child := m.state.player(CHILD)
	child.job = "mark"
	child.mark_id = 7
	var made := Fx.coach(m)
	var coach: EducationalFeedback = made["coach"]
	var log: Dictionary = made["log"]
	Fx.think(m, coach, 3.5)
	assert_eq(int(coach.stats["errors"]["2"]), 1, "leaving his man free is a level 2 error")
	assert_eq((log["messages"] as Array).back()["kind"], "explain", "level 2 comes with the full sentence")
	m.state.log_event("shot", 1, 7, {"x": -8.0, "y": -6.0})
	Fx.think(m, coach, 0.2)
	assert_eq(int(coach.stats["errors"]["3"]), 1, "his man shot: the error becomes level 3")
	assert_eq((log["cards"] as Array).size(), 0, "no interruption while the ball is in play")
	m.state.restart = {"kind": "goal_kick"}
	Fx.think(m, coach, 0.2)
	var cards: Array = log["cards"]
	assert_eq(cards.size(), 1, "a card at the next stoppage")
	assert_eq(cards[0]["consequence"], GameData.text("coach.consequences.man_shot"), "it says what the error caused")
	var snap: Dictionary = cards[0]["record"]["snapshot"]
	assert_eq((snap["players"] as Array).size(), 10, "the card can draw everyone where they were")


func test_an_error_without_consequence_stays_at_its_level() -> void:
	var positions := Fx.build_up_positions()
	positions[9] = Vector2(0, 4)
	positions[7] = Vector2(-8, -6)
	positions[CHILD] = Vector2(4, -10)
	var m := Fx.scene(positions, 9)
	var child := m.state.player(CHILD)
	child.job = "mark"
	child.mark_id = 7
	var made := Fx.coach(m)
	var coach: EducationalFeedback = made["coach"]
	Fx.think(m, coach, 3.5)
	m.state.log_event("shot", 1, 8, {"x": 2.0, "y": 9.0})  # another opponent shoots
	Fx.think(m, coach, 0.2)
	assert_eq(int(coach.stats["errors"]["3"]), 0, "his man did not shoot: no level 3")


func test_every_error_has_its_texts() -> void:
	var cfg := AnalysisConfig.load_default()
	var issues: Dictionary = cfg.values["issues"]
	for code: String in issues:
		for part: String in ["short", "long"]:
			var key := "coach.issues.%s.%s" % [code, part]
			assert_true(GameData.text(key) != key and not GameData.text(key).is_empty(), "text %s" % key)
		for consequence: String in issues[code]["consequences"]:
			var ckey := "coach.consequences." + consequence
			assert_true(GameData.text(ckey) != ckey, "text %s" % ckey)
