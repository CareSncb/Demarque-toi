extends "res://tests/unit/unit_test.gd"
## Lot 30: after a goal, the goal again in slow motion from behind the goal;
## the live match waits untouched and resumes at its kickoff.

const PROFILE := "user://test_goal_replay_profile.json"
const MOMENTS := "user://test_goal_replay_moments.dat"


func _screen(seed: int) -> MatchScreen:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_goal_replay_trophies.json"
	screen.history.path = "user://test_goal_replay_history.json"
	screen.configure("Léa", "FWD", seed)
	screen.save.path = PROFILE
	screen.moments.path = MOMENTS
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	screen.follow_team = true
	return screen


func test_a_goal_is_shown_again_in_slow_motion() -> void:
	var screen: MatchScreen = null
	var started := false
	for seed: int in [3, 2, 6]:
		screen = _screen(seed)
		for _i in 90 * 30:
			if screen.bubble.waiting:
				screen.resume_correction()
			screen._process(1.0 / 30.0)
			if screen.replay != null and screen.replay.mode == "goal":
				started = true
				break
		if started:
			break
		screen.free()
	assert_true(started, "a goal replay starts after a goal")
	if not started:
		return
	var live: MatchManager = screen._live
	var clock := live.state.clock
	var hash := live.state.state_hash()
	var goal_t := float(screen.replay.record.t)
	note("goal at %.1f s, replay from %.1f s at speed %.2f" % [goal_t, screen.replay.t_from, screen.replay.speed()])
	assert_true(screen.replay.t_from < goal_t and screen.replay.t_end > goal_t, "the replay contains the goal")
	assert_true(screen.replay.speed() < 1.0, "in slow motion")
	assert_true(screen._skip_button.visible, "it can be skipped")
	var frames := 0
	var replay_goals := 0
	while screen.replay != null and frames < 30 * 30:
		screen._process(1.0 / 30.0)
		frames += 1
		if screen.replay != null:
			replay_goals = screen.replay.manager.state.events_of("goal").size()
			# Broadcast angle: the camera sits behind the goal line.
			if frames == 20:
				assert_true(absf(screen.camera.position.x) > live.cfg.half_length, "camera behind the goal line (x %.1f)" % screen.camera.position.x)
	note("replay lasted %.1f s on screen" % (frames / 30.0))
	assert_true(screen.replay == null, "the replay ends by itself")
	assert_eq(replay_goals, 1, "the replay shows the same goal")
	assert_eq(screen.manager, live, "back to the live match")
	assert_eq(live.state.clock, clock, "the live match waited")
	assert_eq(live.state.state_hash(), hash, "untouched")
	assert_false(screen.card.visible, "no coach card after a goal replay")
	for _i in 60:
		screen._process(1.0 / 30.0)
	assert_true(live.state.clock > clock, "and goes on")
	screen.free()


func test_the_match_opens_with_a_wide_shot_and_the_two_teams() -> void:
	var screen := _screen(7)
	screen._process(1.0 / 30.0)
	assert_true(screen.camera.in_intro(), "the opening shot runs at the kickoff")
	assert_true(screen._banner.text.contains(Championship.club(screen._home_short).get("name", "?")), "the home club is named: %s" % screen._banner.text)
	var high := screen.camera.position.y
	var clock := 0.0
	for _i in 90:
		screen._process(1.0 / 30.0)
		if screen.camera.in_intro():
			clock = screen.manager.state.clock
	note("opening shot from %.1f m high, over at clock %.2f s" % [high, clock])
	assert_false(screen.camera.in_intro(), "then the usual camera")
	assert_true(high > GameData.view("camera_height") + 3.0, "it starts higher than the play camera")
	assert_true(screen.camera.position.y < high, "and comes down")
	assert_true(clock <= screen.manager.cfg.t("kickoff_delay") + 0.3, "it is over by the kickoff")
	screen.free()
