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
