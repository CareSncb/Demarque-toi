extends "res://tests/unit/unit_test.gd"
## Step 5 on screen: the home screen opens the modes, an exercise series and a
## challenge run with their panels, and match mistakes are kept for later.

const PROFILE := "user://test_modes_profile.json"
const MOMENTS := "user://test_modes_moments.dat"


func before_each() -> void:
	for path: String in [PROFILE, MOMENTS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _screen(child_role: String, screen_mode: String, screen_option: String, match_seed: int) -> MatchScreen:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_view_trophies.json"
	screen.championship.path = "user://test_view_league.json"
	screen.configure("Léa", child_role, match_seed)
	screen.configure_mode(screen_mode, screen_option)
	screen.save.path = PROFILE
	screen.moments.path = MOMENTS
	tree.root.add_child(screen)
	return screen


## Runs frames until `done` says so (or `frames` have passed).
func _run(screen: MatchScreen, done: Callable, frames: int = 3000) -> bool:
	for _i in frames:
		if done.call():
			return true
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 30.0)
	return done.call()


func test_the_home_screen_opens_every_mode() -> void:
	var home := HomeScreen.new()
	home.save.path = PROFILE
	home.moments.path = MOMENTS
	tree.root.add_child(home)
	var asked := []
	home.mode_requested.connect(func(child: String, role: String, m: String, o: String) -> void: asked.append([child, role, m, o]))
	home.name_edit.text = "Noé"
	home.picker.select("LEFT")
	assert_true(home.level_label.text.contains("Débutant"), "a new player starts at Débutant")
	(home.mode_buttons["learn"] as Button).pressed.emit()
	assert_true(home.list_layer.visible, "Apprendre shows the lessons")
	assert_eq(home.list_buttons.size(), 6, "six lessons for a midfielder (the keeper lesson is for the keeper)")
	assert_false(home.list_buttons[0].disabled, "the first lesson is open")
	assert_true(home.list_buttons[1].disabled, "the next one waits for the first")
	home.list_buttons[0].pressed.emit()
	assert_eq(asked.back(), ["Noé", "LEFT", "learn", "free"], "a lesson starts with the name and the position")
	assert_false(home.list_layer.visible, "and the list closes")
	(home.mode_buttons["train"] as Button).pressed.emit()
	assert_eq(home.list_buttons.size(), 4, "four training themes for a midfielder")
	home.list_buttons[2].pressed.emit()
	assert_eq(asked.back()[2], "train", "a theme starts the training")
	(home.mode_buttons["challenge"] as Button).pressed.emit()
	assert_eq(home.list_buttons.size(), 2, "Défis: the day's challenge and free challenges")
	home.list_buttons[1].pressed.emit()
	assert_eq(asked.back(), ["Noé", "LEFT", "challenge", ""], "free challenges as before")
	(home.mode_buttons["challenge"] as Button).pressed.emit()
	home.list_buttons[0].pressed.emit()
	assert_eq(asked.back(), ["Noé", "LEFT", "challenge", "daily:" + DailyChallenge.today()], "the day's challenge")
	(home.mode_buttons["moments"] as Button).pressed.emit()
	assert_eq(home.list_buttons.size(), 0, "no mistake to watch before a match")
	home.picker.select("GK")
	(home.mode_buttons["learn"] as Button).pressed.emit()
	assert_eq(home.list_buttons.size(), 1, "the keeper has his own lesson")
	var profile := home.save.load_profile()
	assert_eq(String(profile["first_name"]), "Noé", "the name is kept")
	home.free()


func test_a_lesson_runs_with_its_panels_and_keeps_the_progress() -> void:
	var screen := _screen("LEFT", "learn", "back", 3)
	screen.time_scale = 1.0
	assert_eq(screen.panel.showing, "intro", "the objective comes first")
	assert_false(screen.controls.visible, "no joystick while reading")
	assert_eq(screen.session.count(), 3, "a lesson has three situations")
	screen.panel.start_pressed.emit()
	assert_eq(screen.session.phase, "play", "C'est parti ! starts the situation")
	assert_true(screen.controls.visible, "the child plays")
	assert_true(_run(screen, func() -> bool: return screen.panel.showing == "result"), "the situation ends with its stars")
	assert_true(screen.panel.buttons.has("watch") and screen.panel.buttons.has("solution"), "it can be watched again")
	(screen.panel.buttons["solution"] as Button).pressed.emit()
	assert_true(screen.replay != null, "La solution plays the moment again")
	assert_true(_run(screen, func() -> bool: return screen.replay == null and screen.panel.showing == "result"),
		"then back to the result")
	(screen.panel.buttons["again"] as Button).pressed.emit()
	assert_eq(screen.panel.showing, "intro", "Rejouer starts the same situation again")
	assert_eq(screen.session.index, 0, "the same one")
	for k in 3:
		if screen.panel.showing == "intro":
			screen.panel.start_pressed.emit()
		assert_true(_run(screen, func() -> bool: return screen.panel.showing == "result"), "situation %d is played" % (k + 1))
		(screen.panel.buttons["next"] as Button).pressed.emit()
	assert_eq(screen.panel.showing, "done", "the end of the lesson")
	var profile := screen.save.load_profile()
	assert_eq(int(profile.get("exercises", 0)), 3, "three exercises counted (a replay does not count twice)")
	assert_eq(int((profile.get("lessons", {}) as Dictionary).get("back", -1)), screen.session.total_stars(), "the lesson's stars are kept")
	note("lesson 'back': %d stars of 9" % screen.session.total_stars())
	screen.free()


func _answer_ideal(screen: MatchScreen) -> void:
	var m := screen.manager
	var child := m.human()
	var target: Vector2 = screen.coach.positions.assess(child)["ideal"]
	if m.state.carrier_id == child.id:
		var best := -INF
		for o in m.ai.score_options(child):
			if String(o["kind"]) == "pass" and float(o["value"]) > best:
				best = float(o["value"])
				target = m.state.player(int(o["to"])).pos
	# Touch the screen where that spot (or that teammate) is seen.
	var height := 0.9 if m.state.carrier_id == child.id else 0.0
	var on_screen := screen.camera.unproject_position(Vector3(target.x, height, target.y))
	screen.panel.point_chosen.emit(on_screen)


func test_a_challenge_is_answered_by_touching_the_pitch() -> void:
	var screen := _screen("LEFT", "challenge", "", 5)
	screen.panel.start_pressed.emit()
	assert_true(_run(screen, func() -> bool: return screen.panel.showing == "decide"), "the game freezes for the decision")
	var clock := screen.manager.state.clock
	for _i in 30:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 30.0)
	assert_eq(screen.manager.state.clock, clock, "nothing moves while the child thinks")
	assert_true(screen.session.decide_left < float(screen.progress.difficulty.level(0)["decision_seconds"]), "but the clock runs")
	_answer_ideal(screen)
	assert_eq(screen.session.phase, "outcome", "a touch answers")
	for _i in 10:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 30.0)
	assert_true(screen.marker.is_showing(), "the best place is shown")
	assert_true(_run(screen, func() -> bool: return screen.panel.showing == "result"), "then the result")
	var good := int(screen.session.last_result()["stars"])
	assert_true(good >= 2, "touching the best place earns stars (got %d)" % good)
	(screen.panel.buttons["next"] as Button).pressed.emit()
	screen.panel.start_pressed.emit()
	assert_true(_run(screen, func() -> bool: return screen.panel.showing == "decide"), "second challenge")
	assert_true(_run(screen, func() -> bool: return screen.panel.showing == "result", 600), "time runs out")
	assert_eq(int(screen.session.last_result()["stars"]), 0, "too late: no star")
	assert_eq(String(screen.session.last_result()["message"]), "modes.too_late", "and it says so")
	screen.free()


func test_match_mistakes_are_kept_and_can_be_watched_again() -> void:
	var manager := MatchManager.new()
	manager.setup(9, "LEFT")
	var recorder := ReplayRecorder.new(AnalysisConfig.load_default())
	var dt := manager.cfg.t("fixed_dt")
	for _i in int(10.0 / dt):
		recorder.before_step(manager)
		manager.step(dt)
	var clip := recorder.clip(3.0, 7.0)
	var record := {"kind": "position", "code": "hidden", "level": 2, "t": 6.0, "since": 4.0,
		"consequence": "", "ideal": [1.0, 2.0], "snapshot": {}, "clip": clip, "situation": "build_up"}
	var small := {"kind": "position", "code": "hidden", "level": 1, "t": 6.0, "clip": clip}
	var records: Array[Dictionary] = [record, small]
	var texts := func(key: String) -> String: return GameData.text(key)
	var store := MomentStore.new()
	store.path = MOMENTS
	var found := MomentStore.from_records(records, texts, "Léa", "LEFT")
	assert_eq(found.size(), 1, "only the important mistakes are kept")
	assert_eq(store.add(found), OK, "they are written on the phone")
	var loaded := store.load_moments()
	assert_eq(loaded.size(), 1, "and read back")
	var again: Dictionary = loaded[0]["card"]["record"]["clip"]
	assert_eq(MatchSnapshot.restore(again["start"]).state.state_hash(), MatchSnapshot.restore(clip["start"]).state.state_hash(),
		"the moment is exactly the same")
	store.keep = 3
	for _i in 4:
		store.add(found)
	assert_eq(store.load_moments().size(), 3, "only the newest are kept")

	var screen := _screen("LEFT", "moment", "0", 1)
	assert_true(screen.card.visible, "Revoir mes erreurs opens the card of that moment")
	var left := []
	screen.quit_requested.connect(func() -> void: left.append(true))
	screen.card.replay_requested.emit("watch")
	assert_true(screen.replay != null, "it can be watched again")
	assert_true(_run(screen, func() -> bool: return screen.replay == null, 2000), "to the end")
	assert_true(screen.card.visible, "then the card is back")
	screen.card.understood_button().pressed.emit()
	assert_eq(left.size(), 1, "J'ai compris goes back home")
	screen.free()


func test_starting_options_persist_and_do_not_erase_progress() -> void:
	var home := HomeScreen.new()
	home.save.path = PROFILE
	home.save.save_profile({"level": 2, "exercises": 6})
	tree.root.add_child(home)
	home.level_label.pressed.emit()
	assert_eq(home.list_buttons.size(), 6, "automatic and five fixed levels")
	home.list_buttons[5].pressed.emit()
	var prog := ProgressionManager.new(home.save)
	for i in 6:
		prog.record(0)
	prog.save_now()
	assert_eq(ProgressionManager.new(home.save).level_index(), 4, "manual selection stays fixed")
	home._pick("control", "manual")
	home._pick("home", "STA")
	home.open_list("away")
	assert_eq(home.list_buttons.size(), 17, "never play against yourself")
	home._pick("away", "AND")
	var m := _screen("FWD", "match", "", 4)
	assert_true(m.manager.controller.manual, "manual from the kickoff")
	assert_eq(m.level_index, 4, "selected level applied")
	assert_eq([m._home_short, m._away_short], ["STA", "AND"], "selected clubs")
	m.free()
	home._pick("level", "auto")
	assert_eq(ProgressionManager.new(home.save).level_index(), 2, "adaptive progress survives")
	home.free()


func test_gamepad_actions_and_dead_zone() -> void:
	assert_eq(MatchScreen.filter_pad(Vector2(0.03, 0.02)), Vector2.ZERO, "ignore small stick drift")
	assert_near(MatchScreen.filter_pad(Vector2.ONE).length(), 1.0, 0.001, "diagonal capped")
	var match_view := _screen("LEFT", "match", "", 17)
	var m := match_view.manager
	m.state.carrier_id = m.human_id
	match_view.pad_action(JOY_BUTTON_A)
	assert_true(m.controller.take_pass() is Vector2, "A requests a pass")
	match_view.pad_action(JOY_BUTTON_X)
	assert_true(m.controller.take_shot(), "X shoots")
	match_view.pad_action(JOY_BUTTON_B)
	assert_true(m.controller.take_tackle(), "B tackles")
	match_view.pad_action(JOY_BUTTON_Y)
	assert_true(m.controller.take_slide(), "Y slides")
	match_view.pad_action(JOY_BUTTON_START)
	assert_true(tree.paused and not match_view.pad_playing(), "pause suspends match buttons")
	match_view._set_paused(false)
	match_view.free()


func test_controller_can_confirm_a_menu_button() -> void:
	var target := Button.new()
	target.size = Vector2(90, 60)
	target.position = Vector2(12, 12)
	tree.root.add_child(target)
	var hits := []
	target.pressed.connect(func() -> void: hits.append(true))
	var pointer := preload("res://src/view/pad_navigation.gd").new()
	pointer.screen = func() -> Node: return target
	tree.root.add_child(pointer)
	pointer._dot.position = Vector2(40, 35)
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = pressed
		tree.root.push_input(event, true)
	assert_eq(hits.size(), 1, "one press confirms one visible menu choice")
	pointer.free()
	target.free()
