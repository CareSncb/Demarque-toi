extends "res://tests/unit/unit_test.gd"
## Lot 32: the day's challenge (local, the same all day, a series of days)
## and the child's own player (choices, rewards that open with trophies and
## daily challenges, the same look in the match).

const PROFILE := "user://test_look_profile.json"
const TROPHIES := "user://test_look_trophies.json"


func before_each() -> void:
	for path: String in [PROFILE, TROPHIES]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_the_day_gives_the_series() -> void:
	assert_eq(DailyChallenge.seed_for("2026-12-15"), 20261215, "seed from the date")
	assert_eq(DailyChallenge.yesterday("2026-03-01"), "2026-02-28", "the day before")
	assert_eq(DailyChallenge.yesterday("2027-01-01"), "2026-12-31", "across the year")
	var data := GameData.read("situations.json")
	var a := ExerciseSession.ids_for(data, "challenge", "", "LEFT", DailyChallenge.seed_for("2026-12-15"))
	var b := ExerciseSession.ids_for(data, "challenge", "", "LEFT", DailyChallenge.seed_for("2026-12-15"))
	var c := ExerciseSession.ids_for(data, "challenge", "", "LEFT", DailyChallenge.seed_for("2026-12-16"))
	assert_eq(a, b, "the same situations all day")
	note("15/12: %s / 16/12: %s" % [str(a.slice(0, 3)), str(c.slice(0, 3))])
	assert_true(a.slice(0, 3) != c.slice(0, 3), "another series the next day")


func test_a_series_of_days() -> void:
	var profile := {}
	var need := int(PlayerLook.rewards()["daily_stars_to_count"])
	var s := DailyChallenge.finish(profile, "2026-12-14", need - 1, need)
	assert_eq(int(s["done"]), 0, "not enough stars: not counted")
	assert_true(bool(s["done_today"]), "but played")
	s = DailyChallenge.finish(profile, "2026-12-14", need, need)
	assert_eq([int(s["done"]), int(s["streak"])], [1, 1], "played again with enough stars")
	s = DailyChallenge.finish(profile, "2026-12-14", 9, need)
	assert_eq(int(s["done"]), 1, "once a day only")
	assert_eq(int(s["stars_today"]), 9, "the best of the day is kept")
	s = DailyChallenge.finish(profile, "2026-12-15", need, need)
	assert_eq(int(s["streak"]), 2, "the next day: a series of 2")
	assert_eq(int(DailyChallenge.status(profile, "2026-12-16")["streak"]), 2, "still running the day after")
	assert_eq(int(DailyChallenge.status(profile, "2026-12-17")["streak"]), 0, "a missed day breaks it")
	s = DailyChallenge.finish(profile, "2026-12-18", need, need)
	assert_eq([int(s["streak"]), int(s["best_streak"]), int(s["done"])], [1, 2, 3], "a new series, the best kept")


func test_rewards_open_with_trophies_and_days() -> void:
	assert_true(PlayerLook.is_open("accessory", "headband", 0, 0), "a headband from the start")
	assert_false(PlayerLook.is_open("accessory", "captain_band", 3, 0), "the captain's band needs more trophies")
	assert_true(PlayerLook.is_open("accessory", "captain_band", 4, 0), "and opens with them")
	assert_false(PlayerLook.is_open("hair_color", "#d6ff42", 99, 6), "special hair colours need daily challenges")
	assert_true(PlayerLook.is_open("hair_color", "#d6ff42", 0, 7), "and open with them")
	var base := {"hair": "spiky", "skin": 1}
	var chosen := {"look": {"hair": "curly", "skin": 3, "accessory": "captain_band", "hair_color": "#2a1f33", "x": 1}}
	var look := PlayerLook.merged(base, chosen, 0, 0)
	assert_eq(look["hair"], "curly", "his hair")
	assert_eq(look["skin"], 3, "his skin")
	assert_false(look.has("accessory"), "a locked accessory is not worn")
	assert_false(look.has("x"), "unknown choices are ignored")
	assert_eq(PlayerLook.merged(base, {"look": {"hair": "nope"}}, 0, 0)["hair"], "spiky", "a wrong value keeps the base")


func test_the_player_screen_dresses_and_saves() -> void:
	var screen := PlayerScreen.new()
	screen.save.path = PROFILE
	screen.trophies.path = TROPHIES
	tree.root.add_child(screen)
	assert_eq((screen.buttons["hair"] as Dictionary).size(), PlayerData.HAIR_STYLES.size(), "every haircut")
	assert_true((screen.buttons["accessory"]["captain_band"] as Button).disabled, "locked without trophies")
	screen.choose("hair", "braids")
	screen.choose("skin", 2)
	screen.choose("accessory", "captain_band")
	var saved: Dictionary = SaveSystem.read_json(PROFILE)
	var kept: Dictionary = saved["look"]
	assert_eq([kept.get("hair"), int(kept.get("skin", -1)), kept.has("accessory")], ["braids", 2, false],
		"kept in the profile, the locked one refused")
	assert_eq(screen.shown_look()["hair"], "braids", "shown")
	screen.free()


func test_the_match_shows_his_own_player() -> void:
	var save := SaveSystem.new()
	save.path = PROFILE
	save.save_profile({"first_name": "Léa", "role": "LEFT", "look": {"hair": "mohawk", "hair_color": "#a8692e", "skin": 3}})
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.save.path = PROFILE
	screen.trophies.path = TROPHIES
	screen.championship.path = "user://test_look_league.json"
	screen.history.path = "user://test_look_history.json"
	screen.moments.path = "user://test_look_moments.dat"
	screen.configure("Léa", "LEFT", 4)
	tree.root.add_child(screen)
	var child := screen.manager.human()
	var look: Dictionary = screen.avatars[child.id].rig._look
	assert_eq([look.get("hair"), look.get("hair_color"), look.get("skin")], ["mohawk", "#a8692e", 3], "his choices on the pitch")
	screen.free()


func test_the_daily_challenge_is_three_situations_of_the_day() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.save.path = PROFILE
	screen.trophies.path = TROPHIES
	screen.moments.path = "user://test_look_moments.dat"
	screen.configure("Léa", "LEFT", 123)
	screen.configure_mode("challenge", "daily:2026-12-15")
	tree.root.add_child(screen)
	var data := GameData.read("situations.json")
	assert_true(screen.is_daily(), "the day's challenge")
	assert_eq(screen.session.count(), int(data["daily_length"]), "a short series")
	var expected := ExerciseSession.ids_for(data, "challenge", "", "LEFT", 20261215).slice(0, int(data["daily_length"]))
	assert_eq(Array(screen.session.ids), expected, "the situations of that day, whatever the match seed")
	screen.free()


## The pad's pointer presses the control under it (A pressed and released).
func _pad_press(screen: Node, control: Control) -> void:
	var pointer := preload("res://src/view/pad_navigation.gd").new()
	pointer.screen = func() -> Node: return screen
	tree.root.add_child(pointer)
	pointer._dot.position = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = pressed
		tree.root.push_input(event, true)
	pointer.free()


func test_the_new_screens_work_with_the_pad() -> void:
	var home := HomeScreen.new()
	home.save.path = PROFILE
	tree.root.add_child(home)
	var asked := []
	home.player_requested.connect(func() -> void: asked.append("player"))
	await tree.process_frame
	_pad_press(home, home.player_button)
	assert_eq(asked, ["player"], "the pad opens Mon joueur")
	_pad_press(home, home.mode_buttons["challenge"])
	assert_eq(home.list_buttons.size(), 2, "and the challenges list")
	home.free()
	var screen := PlayerScreen.new()
	screen.save.path = PROFILE
	screen.trophies.path = TROPHIES
	tree.root.add_child(screen)
	await tree.process_frame
	_pad_press(screen, screen.buttons["hair"]["mohawk"])
	assert_eq(screen.shown_look()["hair"], "mohawk", "a haircut chosen with the pad")
	screen.free()


func test_the_other_league_matches_end_the_same_frame_by_frame() -> void:
	var cfg := Difficulty.load_default().sim_config(0)
	var jobs := [{"seed": 11, "home": "a", "away": "b", "cfg": cfg}, {"seed": 12, "home": "c", "away": "d", "cfg": cfg}]
	var at_once := Championship.simulate_all(jobs)
	var stepped := OtherMatches.new(jobs)
	for clock in range(0, 1300, 10):
		stepped.advance_to(float(clock), 2)
	var later := stepped.finish()
	assert_eq(later.size(), 2, "both results")
	for i in 2:
		assert_eq(later[i]["score"], at_once[i]["score"], "same score frame by frame as in a thread")
		assert_eq(later[i]["players"], at_once[i]["players"], "same player counts")


func test_the_turn_card_only_asks_in_a_web_page() -> void:
	ScreenOrientation.wanted = DisplayServer.SCREEN_LANDSCAPE
	assert_false(ScreenOrientation.wrong_way(Vector2(390, 844)), "outside a web page nothing is asked")
	ScreenOrientation.wanted = DisplayServer.SCREEN_PORTRAIT
