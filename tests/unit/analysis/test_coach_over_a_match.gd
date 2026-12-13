extends "res://tests/unit/unit_test.gd"
## Over real matches: the analysis must agree with good football (a child who
## does what the team needs is judged better than one who stands still), and
## the coach must keep the rhythm of the game whatever the child does.

const Fx := preload("res://tests/unit/analysis/analysis_fixtures.gd")
const SECONDS := 120.0


## Plays SECONDS of a match with the child as `LEFT`. `style`:
## "still" never moves; "follower" runs where the team needs him (the AI's
## target for his job) and lets the autopilot play when he has the ball.
func _play(seed: int, style: String) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "LEFT")
	var made := Fx.coach(m)
	var coach: EducationalFeedback = made["coach"]
	var dt := m.cfg.t("fixed_dt")
	var child := m.human()
	for _i in int(SECONDS / dt):
		if style == "follower":
			if m.state.carrier_id == child.id or not m.state.in_play():
				m.controller.active = false
			else:
				m.controller.active = true
				var aim := m.ai.target_for(child, m.brains[0], child.target)
				var point: Vector2 = aim.get("point", child.pos)
				var gap := point - child.pos
				var strength := 1.0 if aim.get("sprint", false) or gap.length() > 2.0 else gap.length() / 2.0
				m.controller.set_move(gap.normalized() * strength if gap.length() > 0.2 else Vector2.ZERO)
		else:
			m.controller.active = true
			m.controller.set_move(Vector2.ZERO)
		m.step(dt)
		coach.step(dt)
	var log: Dictionary = made["log"]
	var explains := 0
	var prompts := 0
	for message: Dictionary in log["messages"]:
		if message["kind"] == "explain":
			explains += 1
		elif message["kind"] == "prompt":
			prompts += 1
	var errors: Dictionary = coach.stats["errors"]
	return {"zone": coach.time_in_zone(), "errors": int(errors["1"]) + int(errors["2"]) + int(errors["3"]),
		"level3": int(errors["3"]), "explains": explains, "prompts": prompts,
		"cards": (log["cards"] as Array).size(), "judged": float(coach.stats["judged_seconds"]),
		"good_moves": int(coach.stats["good_moves"])}


func test_a_child_who_helps_his_team_is_judged_better_than_one_who_stands_still() -> void:
	for seed: int in [5, 17]:
		var still := _play(seed, "still")
		var follower := _play(seed, "follower")
		note("seed %d still:    zone %.0f%%, %d errors (%d level 3), %d sentences, %d prompts, %d cards, judged %.0fs" % [
			seed, still["zone"] * 100.0, still["errors"], still["level3"], still["explains"], still["prompts"], still["cards"], still["judged"]])
		note("seed %d follower: zone %.0f%%, %d errors (%d level 3), %d sentences, %d prompts, %d cards, judged %.0fs, %d good moves" % [
			seed, follower["zone"] * 100.0, follower["errors"], follower["level3"], follower["explains"], follower["prompts"], follower["cards"], follower["judged"], follower["good_moves"]])
		assert_true(follower["zone"] > still["zone"] + 0.2, "seed %d: the follower spends clearly more time well placed" % seed)
		assert_true(follower["errors"] < still["errors"], "seed %d: the follower makes fewer errors" % seed)
		assert_true(follower["zone"] > 0.7, "seed %d: doing what the team needs is judged good most of the time" % seed)
		assert_true(still["errors"] > 0, "seed %d: a child who never moves is corrected" % seed)


func test_the_coach_never_talks_all_the_time() -> void:
	var cfg := AnalysisConfig.load_default()
	for style: String in ["still", "follower"]:
		var r := _play(9, style)
		var max_sentences := int(SECONDS / cfg.t("text_min_gap")) * 2 + 1
		assert_true(int(r["explains"]) <= max_sentences, "%s: at most %d sentences in %d s (got %d)" % [style, max_sentences, int(SECONDS), r["explains"]])
		assert_true(int(r["cards"]) <= int(SECONDS / cfg.t("card_min_gap")) + 1, "%s: the game is rarely stopped (%d cards)" % [style, r["cards"]])
		assert_true(int(r["prompts"]) + int(r["explains"]) <= int(SECONDS / 4.0), "%s: at most one message every 4 s on average" % style)
