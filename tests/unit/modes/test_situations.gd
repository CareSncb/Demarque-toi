extends "res://tests/unit/unit_test.gd"
## Step 5: situations generated from the real game, stars from what happened,
## levels that adapt, lessons that open in order, and tactical challenges
## judged on the quality of the decision (not its speed).

const EXPECTED := {
	"build_up": ["build_up"], "teammate_attack": ["teammate_attack"], "counter_attack": ["counter_attack"],
	"ball_lost": ["ball_lost"], "defending": ["defending"], "loose_ball": ["loose_ball"], "on_ball": ["on_ball"],
}
## Starts that put the child in a poor place on purpose (he has something to fix).
const BAD_STARTS := ["hidden", "near_carrier", "crowd", "far", "forward", "deep", "wrong_side",
	"ball_watch", "nearest_far", "double_press", "keeper_off"]

var generator: SituationGenerator


func before_each() -> void:
	generator = SituationGenerator.new()


func _restore(made: Dictionary) -> MatchManager:
	return MatchSnapshot.restore(made["snapshot"], generator.difficulty.sim_config(int(made["level"])))


func test_every_situation_starts_as_designed() -> void:
	var acfg := AnalysisConfig.load_default()
	for entry: Dictionary in generator.data["situations"]:
		var id := String(entry["id"])
		var roles: Array = entry["roles"]
		var role := "LEFT" if "LEFT" in roles else String(roles[-1])
		var poor := 0
		for seed in [1, 2, 3]:
			var m := _restore(generator.generate(id, seed, role, 2))
			var child := m.human()
			var situation := SituationReader.read(m.state, m.brains[child.team], child)
			assert_true(situation in EXPECTED[String(entry["family"])],
				"%s seed %d: starts as %s (got %s)" % [id, seed, entry["family"], situation])
			assert_true(m.state.in_play(), "%s: the ball is in play at once" % id)
			var a := PositionAnalyzer.new(m, acfg).assess(child)
			if a["judged"] and float(a["quality"]) < acfg.t("quality_ok"):
				poor += 1
		if String(entry["child_start"]) in BAD_STARTS:
			assert_true(poor >= 2, "%s: the child starts with something to fix (%d of 3 seeds)" % [id, poor])


func test_a_seed_gives_its_own_situation() -> void:
	var a := _restore(generator.generate("B1", 4, "LEFT", 1)).state.state_hash()
	var again := _restore(generator.generate("B1", 4, "LEFT", 1)).state.state_hash()
	var other := _restore(generator.generate("B1", 5, "LEFT", 1)).state.state_hash()
	assert_eq(again, a, "the same seed gives the same start")
	assert_true(other != a, "another seed gives another start")
	var ids := generator.ids_for_role("LEFT")
	assert_true(ids.size() >= 12, "dozens of combinations: %d situations x seeds x roles x levels" % ids.size())
	assert_true(generator.ids_for_role("GK").size() >= 3, "the keeper has his own situations")


func test_levels_change_the_opponents_and_the_speed() -> void:
	var levels := Difficulty.load_default()
	var weak := _restore(generator.generate("E1", 3, "LEFT", 0))
	var strong := _restore(generator.generate("E1", 3, "LEFT", 4))
	var weak_skill := 0.0
	var strong_skill := 0.0
	for p in weak.state.team_players(1):
		weak_skill += p.skill
	for p in strong.state.team_players(1):
		strong_skill += p.skill
	assert_true(strong_skill > weak_skill + 1.0, "Expert opponents are clearly better than Débutant ones")
	assert_true(float(levels.level(0)["game_speed"]) < float(levels.level(4)["game_speed"]), "the game is slower for beginners")
	assert_true(levels.analysis_config(0).issue("hidden")["grace"] > levels.analysis_config(4).issue("hidden")["grace"],
		"beginners get more time before a correction")


## Plays a whole series; `style` "still" or "follower".
func _play_series(theme: String, style: String) -> ExerciseSession:
	var ids := ExerciseSession.ids_for(generator.data, "train", theme, "LEFT", 3)
	var session := ExerciseSession.new("train", theme, "LEFT", 2, ids, 3)
	session.prepare()
	while session.phase != "done":
		session.begin()
		var m := session.manager
		var dt := m.cfg.t("fixed_dt")
		while session.running():
			var child := m.human()
			if style == "follower" and m.state.carrier_id != child.id:
				var aim := m.ai.target_for(child, m.brains[0], child.target)
				var gap: Vector2 = aim.get("point", child.pos) - child.pos
				m.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
			elif style == "follower":
				m.controller.active = false
			else:
				m.controller.set_move(Vector2.ZERO)
			session.step(dt)
		assert_eq(session.phase, "result", "%s: each situation ends with a result" % theme)
		assert_false((session.last_result()["clip"] as Dictionary).is_empty(), "%s: the situation can be watched again" % theme)
		session.next()
	return session


func test_doing_what_the_team_needs_earns_more_stars() -> void:
	for theme: String in ["attack", "defence"]:
		var still := _play_series(theme, "still")
		var follower := _play_series(theme, "follower")
		note("%s: still %d stars, follower %d stars (of %d)" % [theme, still.total_stars(), follower.total_stars(), still.count() * 3])
		assert_true(follower.total_stars() > still.total_stars(), "%s: the follower earns more stars" % theme)
		assert_true(still.total_stars() < still.count() * 2, "%s: standing still is not rewarded" % theme)


func test_the_level_adapts_to_the_results() -> void:
	var levels := Difficulty.load_default()
	assert_eq(levels.adapt(0, [3, 3, 3]), 0, "not before enough results")
	assert_eq(levels.adapt(0, [3, 2, 3, 3]), 1, "good results: level up")
	assert_eq(levels.adapt(2, [1, 0, 1, 1]), 1, "poor results: level down")
	assert_eq(levels.adapt(2, [2, 1, 2, 2]), 2, "in between: same level")
	assert_eq(levels.adapt(4, [3, 3, 3, 3]), 4, "Expert is the top")
	assert_eq(levels.adapt(0, [0, 0, 0, 0]), 0, "Débutant is the bottom")
	var save := SaveSystem.new()
	save.path = "user://test_progress.json"
	if FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(save.path)
	save.save_profile({"first_name": "Léa", "role": "LEFT"})
	var progress := ProgressionManager.new(save, levels)
	var change := {}
	for stars in [3, 3, 2, 3]:
		change = progress.record(stars)
	assert_eq(change, {"from": 0, "to": 1}, "four good exercises: Débutant confirmé")
	progress.save_now()
	var again := ProgressionManager.new(save, levels)
	assert_eq(again.level_index(), 1, "the level is kept on the phone")
	assert_eq(String(save.load_profile()["first_name"]), "Léa", "the rest of the profile is kept")
	DirAccess.remove_absolute(save.path)


func test_lessons_open_one_after_the_other() -> void:
	var save := SaveSystem.new()
	save.path = "user://test_lessons.json"
	if FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(save.path)
	var progress := ProgressionManager.new(save)
	var lessons: Array = generator.data["lessons"]
	assert_true(progress.lesson_open(lessons, 0), "the first lesson is open")
	assert_false(progress.lesson_open(lessons, 1), "the second waits")
	progress.finish_lesson(String(lessons[0]["id"]), 2)
	assert_false(progress.lesson_open(lessons, 1), "too few stars: still closed")
	progress.finish_lesson(String(lessons[0]["id"]), 5)
	assert_true(progress.lesson_open(lessons, 1), "enough stars: the next lesson opens")
	progress.finish_lesson(String(lessons[0]["id"]), 1)
	assert_eq(progress.lesson_best(String(lessons[0]["id"])), 5, "the best result is kept")


## A challenge session frozen at its decision moment.
func _challenge_at_decision(id: String) -> ExerciseSession:
	var list: Array[String] = [id]
	var session := ExerciseSession.new("challenge", "", "LEFT", 2, list, 8)
	session.prepare()
	session.begin()
	var dt := session.manager.cfg.t("fixed_dt")
	while session.phase == "lead_in":
		session.manager.controller.set_move(Vector2.ZERO)
		session.step(dt)
	return session


## The worst of a few places around the pitch for the child now.
func _worst_point(session: ExerciseSession) -> Vector2:
	var child := session.manager.human()
	var worst := Vector2.ZERO
	var worst_q := INF
	for x: float in [-14.0, -7.0, 0.0, 7.0, 14.0]:
		for y: float in [-10.0, 0.0, 10.0]:
			var q := float(session.coach.positions.judge_point(child, Vector2(x, y))["quality"])
			if q < worst_q:
				worst_q = q
				worst = Vector2(x, y)
	return worst


func _finish(session: ExerciseSession) -> void:
	var dt := session.manager.cfg.t("fixed_dt")
	while session.running():
		session.step(dt)


func test_a_challenge_rewards_the_good_decision_not_the_fast_one() -> void:
	for id: String in ["A1", "E1", "B1"]:
		var good := _challenge_at_decision(id)
		assert_eq(good.phase, "decide", "%s: the game freezes for the decision" % id)
		var child := good.manager.human()
		var ideal: Vector2 = good.coach.positions.assess(child)["ideal"]
		good.tick_decision(good.decide_left - 0.2)
		good.decide(ideal)
		_finish(good)
		var bad := _challenge_at_decision(id)
		bad.decide(_worst_point(bad))
		_finish(bad)
		var late := _challenge_at_decision(id)
		late.tick_decision(late.decide_left + 0.1)
		_finish(late)
		note("%s: right place (thought long) %d stars, wrong place %d, too late %d" % [id,
			good.last_result()["stars"], bad.last_result()["stars"], late.last_result()["stars"]])
		assert_true(int(good.last_result()["stars"]) >= 2, "%s: the right place, even after thinking, earns stars" % id)
		assert_true(int(bad.last_result()["stars"]) < int(good.last_result()["stars"]), "%s: the wrong place earns fewer" % id)
		assert_eq(int(late.last_result()["stars"]), 0, "%s: too late earns none" % id)
		assert_eq(String(late.last_result()["message"]), "modes.too_late", "%s: and says it was too late" % id)


func test_a_pass_challenge_prefers_the_free_teammate() -> void:
	var session := _challenge_at_decision("O1")
	var m := session.manager
	var child := m.human()
	assert_eq(m.state.carrier_id, child.id, "the child has the ball")
	var best := -INF
	var worst := INF
	var best_mate := Vector2.ZERO
	var worst_mate := Vector2.ZERO
	for o in m.ai.score_options(child):
		if String(o["kind"]) == "pass":
			var pos := m.state.player(int(o["to"])).pos
			if float(o["value"]) > best:
				best = float(o["value"])
				best_mate = pos
			if float(o["value"]) < worst:
				worst = float(o["value"])
				worst_mate = pos
	var good := session.decision.duplicate()
	session.decide(best_mate)
	var good_quality := float(session.decision["quality"])
	var other := _challenge_at_decision("O1")
	other.decide(worst_mate)
	assert_true(good.is_empty(), "nothing decided before the touch")
	assert_true(good_quality > float(other.decision["quality"]), "passing to the best placed teammate is the better decision")


func test_training_uses_the_team_play_book() -> void:
	var seen := {}
	for entry: Dictionary in generator.data.situations:
		if not entry.has("combination"):
			continue
		var m := _restore(generator.generate(entry.id, 21, "LEFT", 2))
		var play := String(entry.combination)
		var plays: Dictionary = m.cfg.tuning.team_play.plays
		assert_true(plays.has(play), "training uses a known pattern")
		seen[play] = true
		if play in ["double_run", "overlap"]:
			assert_eq(m.human().run_kind, play, "the child makes the run")
		if play == "trap":
			assert_true(absf(m.state.ball.pos.y) >= m.cfg.half_width - float(plays.trap.edge), "the ball starts by the line")
	assert_eq(seen.size(), 7, "the seven patterns appear in training")
