extends "res://tests/unit/unit_test.gd"
## Step 6: statistics from what really happened, a tactical score that is never
## made up, a history kept on the phone, and the screens that show them.

const HISTORY := "user://test_stats_history.json"
const PROFILE := "user://test_stats_profile.json"
const MOMENTS := "user://test_stats_moments.dat"
const TROPHIES := "user://test_stats_trophies.json"


func before_each() -> void:
	for path: String in [HISTORY, PROFILE, MOMENTS, TROPHIES]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_counts_come_from_the_match_log_while_the_child_plays() -> void:
	var m := MatchManager.new()
	m.setup(3, "LEFT")
	var coach := EducationalFeedback.new(m)
	var stats := MatchStatistics.new()
	var me := m.human()
	var mate := m.state.teammates(me)[0]
	# On autopilot: his player's actions are the AI's, not his.
	m.controller.active = false
	m.state.log_event("pass", me.team, me.id, {"to": mate.id})
	stats.watch(m, coach)
	assert_eq(int(stats.counts["passes"]), 0, "nothing counted on autopilot")
	m.controller.active = true
	m.state.log_event("pass", me.team, me.id, {"to": mate.id})
	m.state.log_event("pass_complete", me.team, me.id, {"to": mate.id})
	m.state.log_event("pass", me.team, me.id, {"to": mate.id})
	m.state.log_event("interception", me.team, me.id, {"from": 7})
	m.state.log_event("recovery", me.team, me.id)
	m.state.log_event("shot", me.team, mate.id)
	me.vel = Vector2.ZERO
	m.state.log_event("dribble_beat", me.team, me.id, {"against": 6})
	stats.watch(m, coach)
	me.vel = Vector2(3.0, 0.0)
	m.state.log_event("dribble_beat", me.team, me.id, {"against": 6})
	stats.watch(m, coach)
	assert_eq(int(stats.counts["passes"]), 2, "two passes")
	assert_eq(int(stats.counts["passes_ok"]), 1, "one arrived")
	assert_eq(int(stats.counts["interceptions"]), 1, "one interception")
	assert_eq(int(stats.counts["recoveries"]), 1, "one ball won back")
	assert_eq(int(stats.counts["shots"]), 0, "a teammate's shot is not his")
	assert_eq(int(stats.counts["dribbles"]), 1, "shielding standing still is not a dribble, running past is")


func test_no_score_is_made_up_without_enough_observations() -> void:
	var tuning: Dictionary = MatchStatistics.new().tuning
	var empty := {
		"counts": MatchStatistics.new().counts.duplicate(),
		"coach": {"judged_seconds": 0.0, "good_seconds": 0.0, "by_situation": {}, "good_moves": 0,
			"decisions_good": 0, "risks_ok": 0, "decision_errors": 0, "crowd_errors": 0},
		"transitions": {"attack": [0, 0], "defence": [0, 0]},
	}
	var scores := MatchStatistics.tactical(empty, tuning)
	for axis: String in MatchStatistics.AXES:
		assert_eq(int(scores[axis]), -1, "%s: not enough seen, no score" % axis)
	assert_eq(MatchStatistics.overall(scores), -1, "and no overall score")
	var seen := empty.duplicate(true)
	seen["coach"]["judged_seconds"] = 100.0
	seen["coach"]["good_seconds"] = 75.0
	seen["coach"]["by_situation"] = {"defending": [40.0, 20.0], "teammate_attack": [60.0, 54.0]}
	seen["counts"]["passes"] = 4
	seen["counts"]["passes_ok"] = 3
	seen["counts"]["interceptions"] = 2
	seen["transitions"] = {"attack": [2, 2], "defence": [2, 0]}
	scores = MatchStatistics.tactical(seen, tuning)
	assert_eq(int(scores["placement"]), 75, "placement = time well placed")
	assert_eq(int(scores["vision"]), 75, "vision = passes that arrive (no choice judged)")
	assert_eq(int(scores["defence"]), 58, "defence = well placed when defending (50) + 2 balls won")
	assert_eq(int(scores["off_ball"]), 90, "without the ball = well placed in attack")
	assert_eq(int(scores["quick"]), 50, "quick = reactions in time after the ball is won or lost")
	assert_eq(int(scores["team"]), 83, "team = passes that arrive and being a solution")


## A 3-minute match with a child who stays still, or who does what the team needs.
func _play(seed: int, style: String) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "LEFT")
	var coach := EducationalFeedback.new(m)
	var stats := MatchStatistics.new()
	m.controller.active = true
	var dt := m.cfg.t("fixed_dt")
	for i in int(180.0 / dt):
		var me := m.human()
		if style == "follower" and m.state.carrier_id != me.id:
			var aim := m.ai.target_for(me, m.brains[0], me.target)
			var gap: Vector2 = aim.get("point", me.pos) - me.pos
			m.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
		elif style == "follower" and i % 20 == 0:
			var best := -INF
			var target := me.pos
			for o in m.ai.score_options(me):
				if String(o["kind"]) == "pass" and float(o["value"]) > best:
					best = float(o["value"])
					target = m.state.player(int(o["to"])).pos
			m.controller.request_pass(target)
		elif style == "still":
			m.controller.set_move(Vector2.ZERO)
		m.step(dt)
		coach.step(dt)
		stats.watch(m, coach)
	return stats.summary(coach)


func test_playing_for_the_team_shows_in_the_tactical_score() -> void:
	var still := _play(5, "still")
	var good := _play(5, "follower")
	note("still: %d %s" % [still["overall"], still["tactical"]])
	note("follower: %d %s" % [good["overall"], good["tactical"]])
	assert_true(int(good["overall"]) >= int(still["overall"]) + 30, "the child who plays for the team scores much higher")
	assert_true(int(good["tactical"]["placement"]) > int(still["tactical"]["placement"]), "better placement")
	assert_true(int(good["tactical"]["off_ball"]) > int(still["tactical"]["off_ball"]), "better moves without the ball")
	assert_true(int(good["counts"]["passes_ok"]) > int(still["counts"]["passes_ok"]), "more passes that arrive")
	var heat_total := 0
	for cell: int in good["heat"]:
		heat_total += cell
	# Every 0.5 s while the ball is in play (not during restarts): about 2 a second.
	assert_true(heat_total > 250, "where he stood is recorded (%d samples)" % heat_total)


func test_the_history_keeps_the_matches() -> void:
	var history := MatchHistory.new()
	history.path = HISTORY
	var m := MatchManager.new()
	m.setup(1, "FWD")
	m.state.score = [2, 1]
	var stats := MatchStatistics.new()
	var entry := MatchHistory.entry_for(stats.summary(EducationalFeedback.new(m)), m.state, 0, "FWD", "debutant", "Léa")
	assert_eq(String(entry["result"]), "win", "2-1: won")
	assert_eq(history.add(entry), OK, "written on the phone")
	var loaded := history.load_all()
	assert_eq(loaded.size(), 1, "read back")
	assert_eq(String(loaded[0]["role"]), "FWD", "with the position")
	history.keep = 3
	for _i in 4:
		history.add(entry)
	assert_eq(history.load_all().size(), 3, "only the newest are kept")


func test_the_end_of_a_match_shows_the_statistics_and_keeps_them() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 6)
	screen.save.path = PROFILE
	screen.moments.path = MOMENTS
	screen.history.path = HISTORY
	screen.trophies.path = TROPHIES
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	screen.follow_team = true
	for _i in 30 * 30:
		screen._process(1.0 / 30.0)
	var left := []
	screen.quit_requested.connect(func() -> void: left.append(true))
	screen._quit()
	assert_eq(left.size(), 1, "a match left after 30 s goes straight home (too short)")
	assert_eq(screen.history.load_all().size(), 0, "and is not kept")
	screen.free()

	screen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 6)
	screen.save.path = PROFILE
	screen.moments.path = MOMENTS
	screen.history.path = HISTORY
	screen.trophies.path = TROPHIES
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	screen.follow_team = true
	# Play until he has more than a minute of live play (restarts do not count).
	for _i in 150 * 30:
		screen._process(1.0 / 30.0)
		if screen.statistics.played_seconds >= 62.0:
			break
	left.clear()
	screen.quit_requested.connect(func() -> void: left.append(true))
	screen._quit()
	assert_true(screen.statistics.played_seconds >= 60.0, "he played more than a minute himself (%.0f s)" % screen.statistics.played_seconds)
	assert_true(screen.summary.visible, "leaving then shows the match's statistics")
	assert_eq(left.size(), 0, "before going home")
	assert_true(screen.summary.shown.has("passes") and screen.summary.shown.has("zone"), "passes and time well placed are shown")
	var kept := screen.history.load_all()
	assert_eq(kept.size(), 1, "the match is kept in the history")
	screen.summary.home_button.pressed.emit()
	assert_eq(left.size(), 1, "Accueil goes home")
	screen.free()

	var progress := ProgressScreen.new()
	progress.history.path = HISTORY
	tree.root.add_child(progress)
	assert_eq(progress.match_lines.size(), 1, "Mes progrès lists the match")
	assert_eq(progress.chart.values.size(), 1, "and draws its score")
	progress.free()
