extends "res://tests/unit/unit_test.gd"
## The screens build and run without errors (headless smoke checks).


func test_match_screen_builds_and_follows_the_simulation() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 4)
	tree.root.add_child(screen)
	assert_eq(screen.avatars.size(), 10, "ten footballers on screen")
	var me := screen.manager.human()
	assert_eq(me.role, "FWD", "the child plays the chosen position")
	screen.forced_stick = Vector2(0, -1)
	for _i in 120:
		screen._process(1.0 / 60.0)
	assert_true(screen.manager.state.clock > 1.9, "the match runs while the screen is shown")
	var avatar := screen.avatars[me.id]
	var shown := Vector2(avatar.position.x, avatar.position.z)
	var view := screen.buffer.sample(screen.view_time)
	assert_true(shown.distance_to((view["pos"] as PackedVector2Array)[me.id]) < 0.01, "the avatar stands where the simulation says")
	assert_true(screen.ring.position.distance_to(avatar.position) < 0.1, "the yellow ring is under the child's player")
	assert_true(screen.manager.controller.active, "the joystick took control of the child's player")
	screen.free()


func test_the_coach_draws_its_corrections_on_the_pitch() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 4)
	tree.root.add_child(screen)
	var ideal := Vector2(3.0, -6.0)
	screen.coach.hint_changed.emit({"ideal": ideal, "zone": 1.2, "code": "hidden", "level": 1, "mark_id": -1})
	screen.coach.message.emit("Démarque-toi !", 1, "prompt")
	for _i in 20:
		screen.render(1.0 / 30.0)
		screen.bubble._process(1.0 / 30.0)
	assert_true(screen.marker.is_showing(), "the circle is drawn")
	var circle: Node3D = screen.marker.get_node("IdealCircle")
	assert_true(Vector2(circle.global_position.x, circle.global_position.z).distance_to(ideal) < 0.01, "at the recommended place")
	assert_eq(screen.bubble.current_text(), "Démarque-toi !", "the prompt is shown")
	screen.coach.hint_changed.emit({})
	for _i in 30:
		screen.render(1.0 / 30.0)
	assert_false(screen.marker.is_showing(), "the circle goes away when the error is fixed")
	screen.free()


func test_the_card_pauses_the_game_until_understood() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 4)
	tree.root.add_child(screen)
	var record := {"kind": "position", "code": "man_free", "level": 3,
		"snapshot": screen.coach.snapshot(Vector2(-8, -4))}
	screen._open_card({"record": record, "text": "Ton adversaire est tout seul.", "consequence": "Et ton adversaire a pu tirer."})
	assert_true(tree.paused, "the game waits while the card is open")
	assert_true(screen.card.visible, "the card is shown")
	assert_eq(screen.card.diagram.label_better, GameData.text("coach.card_better"), "a placement error shows the better place")
	screen.card.understood_button().pressed.emit()
	assert_false(tree.paused, "J'ai compris goes back to the match")
	assert_false(screen.card.visible, "and closes the card")
	screen.free()


func test_home_screen_saves_the_choice() -> void:
	var home := HomeScreen.new()
	home.save.path = "user://test_home_profile.json"
	tree.root.add_child(home)
	var chosen := []
	home.play_requested.connect(func(child: String, role: String) -> void: chosen.append([child, role]))
	home.name_edit.text = "Noé"
	home.picker.select("DEF")
	home.play_button.pressed.emit()
	assert_eq(chosen.size(), 1, "JOUER starts a match")
	assert_eq(chosen[0], ["Noé", "DEF"], "with the typed name and the chosen position")
	assert_eq(home.save.load_profile()["role"], "DEF", "the choice is remembered")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(home.save.path))
	home.free()
