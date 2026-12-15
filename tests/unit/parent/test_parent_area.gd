extends "res://tests/unit/unit_test.gd"
## Step 8: the parent / coach area. The PIN (default 0000, changed, never kept
## in clear, shut after too many tries), the automatic summary built from the
## saved matches only, mistakes kept with everybody's position, and the screens.

const GATE := "user://test_parent_gate.json"
const HISTORY := "user://test_parent_history.json"
const MOMENTS := "user://test_parent_moments.dat"


func before_each() -> void:
	for path: String in [GATE, HISTORY, MOMENTS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _gate() -> ParentGate:
	var gate := ParentGate.new()
	gate.path = GATE
	return gate


func test_pin_default_change_and_lock() -> void:
	var gate := _gate()
	var tune := gate.tuning
	assert_true(gate.is_default(), "no file yet: the default code")
	assert_true(bool(gate.check(String(tune["default_pin"]), 0.0)["ok"]), "0000 opens at first")
	var wrong := gate.check("1234", 1.0)
	assert_false(bool(wrong["ok"]), "a wrong code does not open")
	assert_eq(int(wrong["left"]), int(tune["max_failures"]) - 1, "one try less")
	assert_false(bool(gate.check("12", 1.0)["ok"]), "too short does not open")
	for i in int(tune["max_failures"]) - 2:
		gate.check("9999", 2.0)
	assert_near(gate.locked_for(2.0), float(tune["lock_seconds"]), 0.01, "too many tries: shut for a while")
	var again := _gate()
	assert_true(again.locked_for(10.0) > 0.0, "still shut after a restart")
	assert_false(bool(again.check("0000", 10.0)["ok"]), "even the right code waits")
	assert_true(bool(again.check("0000", 2.0 + float(tune["lock_seconds"]) + 0.1)["ok"]), "after the wait it opens")

	assert_eq(again.change("12a4"), ERR_INVALID_PARAMETER, "a code is made of 4 digits")
	assert_eq(again.change("2468"), OK, "the code is changed")
	var after := _gate()
	assert_false(after.is_default(), "no longer the default code")
	assert_false(bool(after.check("0000", 100.0)["ok"]), "0000 no longer opens")
	assert_true(bool(after.check("2468", 100.0)["ok"]), "the new code opens")
	# The random salt and the fingerprint are hex text and may contain the
	# digits "2468" by chance: check the stored values, not the raw text.
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GATE))
	for key: String in saved:
		assert_true(str(saved[key]) != "2468", "the code is not kept in clear (%s)" % key)
	assert_eq(String(saved.get("hash", "")), (String(saved.get("salt", "")) + ":2468").sha256_text(), "only its salted fingerprint")


## A saved match as MatchHistory keeps it (only the parts the report reads).
func _entry(date: String, by_situation: Dictionary, defence: Array, attack: Array, tactical: Dictionary,
		overall: int, errors: Array = []) -> Dictionary:
	return {"date": date, "result": "draw", "score": [1, 1], "played_seconds": 180.0, "overall": overall,
		"tactical": tactical, "counts": {"passes": 4, "passes_ok": 3},
		"coach": {"by_situation": by_situation, "good_seconds": 100.0, "judged_seconds": 150.0,
			"good_moves": 5, "replays": 1, "replays_fixed": 1, "position_errors": {"1": 1, "2": 0, "3": 0}},
		"transitions": {"attack": attack, "defence": defence, "reaction_total": 6.0, "reactions": 2},
		"heat": [], "heat_cols": 12, "heat_rows": 8, "errors": errors}


func _error(x: float, y: float, sign: float, code: String, level := 1, t := 30.0) -> Dictionary:
	return {"kind": "position", "code": code, "level": level, "t": t, "situation": "defending",
		"x": x, "y": y, "sign": sign, "ideal": [x - 2.0, y],
		"snapshot": {"t": t, "ball": [x + 3.0, y], "attack_sign": sign, "ideal": [x - 2.0, y],
			"players": [{"id": 2, "team": 0, "x": x, "y": y, "human": true, "keeper": false},
				{"id": 7, "team": 1, "x": x + 1.0, "y": y, "human": false, "keeper": false}]}}


func _three_matches() -> Array:
	var situations := {"build_up": [60.0, 50.0], "teammate_attack": [40.0, 32.0],
		"ball_lost": [30.0, 9.0], "defending": [50.0, 20.0]}
	var tactical := {"placement": 60, "vision": -1, "defence": 50, "off_ball": 80, "quick": 70, "team": 76}
	# Mistakes near our own goal on the left side, one of them seen after the
	# change of ends (sign -1: written at x = +14, turned to -14).
	var errors := [_error(-14.0, -9.0, 1.0, "man_free"), _error(14.0, 9.0, -1.0, "man_free", 3, 50.0),
		_error(-13.0, -8.0, 1.0, "left_zone", 2, 70.0)]
	return [
		_entry("2026-11-23", situations, [3, 0], [2, 2], tactical, 60, errors),
		_entry("2026-12-02", situations, [2, 1], [2, 2], tactical.merged({"vision": 90}, true), 62),
		_entry("2026-12-13", situations, [2, 0], [2, 1], tactical, 72),
	]


func test_report_from_the_saved_matches() -> void:
	var report := ParentReport.new()
	var one := report.build(_three_matches().slice(0, 1), 35.0, 25.0)
	assert_false(bool(one["enough"]), "one match is not enough for a summary")
	assert_eq((one["lines"] as Array).size(), 1, "it only says so")

	var r := report.build(_three_matches(), 35.0, 25.0)
	var lines: Array = r["lines"]
	note("summary: %s" % " | ".join(PackedStringArray(lines)))
	assert_eq(String(lines[0]), "Ton enfant comprend bien les déplacements offensifs, mais doit encore progresser dans son travail défensif.",
		"well placed in attack, badly in defence: said as in the spec's example")
	assert_eq(int(r["axes"]["vision"]), 90, "vision: only the match that measured it")
	assert_eq(int(r["axes"]["defence"]), 50, "defence: the average")
	assert_true("off_ball" in (r["strengths"] as Array), "80 is a strength")
	assert_true("defence" in (r["weaknesses"] as Array), "50 is a weakness")
	assert_eq(String((r["situations"] as Array)[0]["id"]), "ball_lost", "worst situation first")
	assert_eq(r["reactions"]["defence"], [7, 1], "7 balls lost, 1 reaction on time")
	assert_true(lines.any(func(l: String) -> bool: return l.contains("souvent trop tard")), "late after losing the ball: said")
	var point: Dictionary = (r["points"] as Array).filter(func(p: Dictionary) -> bool: return int(p["level"]) == 3)[0]
	assert_near(float(point["x"]), -14.0, 0.001, "a mistake after the change of ends is turned round")
	assert_near(float(point["y"]), -9.0, 0.001, "left stays left")
	assert_eq(int((r["points"] as Array)[0]["level"]), 2, "newest mistake first")
	assert_true(lines.has("Les erreurs de placement arrivent surtout près de notre but, côté gauche."), "the zone of the mistakes")
	assert_true(lines.has("Erreur de placement la plus fréquente : « Suis ton adversaire ! » (2 fois)."), "the most frequent mistake")
	assert_eq(ParentReport.week_start("2026-12-13"), "2026-12-07", "a Sunday belongs to the week of Monday 7")
	assert_eq((r["weeks"] as Array).size(), 3, "three different weeks")
	assert_true(lines.has("Le score tactique monte : de 60 à 72 sur 3 semaines."), "the trend over the weeks")
	assert_true(lines.has("Après une erreur, ton enfant a rejoué la situation 3 fois et l'a corrigée 3 fois."), "the replays")


func test_mistakes_keep_everybody_in_the_history() -> void:
	var m := MatchManager.new()
	m.setup(5, "LEFT")
	var coach := EducationalFeedback.new(m)
	var stats := MatchStatistics.new()
	m.controller.active = true
	var dt := m.cfg.t("fixed_dt")
	var errors: Array = []
	for i in int(240.0 / dt):
		m.controller.set_move(Vector2.ZERO)
		m.step(dt)
		coach.step(dt)
		stats.watch(m, coach)
		if i % 300 == 0 and not stats.summary(coach)["errors"].is_empty():
			errors = stats.summary(coach)["errors"]
			break
	if errors.is_empty():
		errors = stats.summary(coach)["errors"]
	assert_false(errors.is_empty(), "a child standing still makes mistakes")
	if errors.is_empty():
		return
	var e: Dictionary = errors[0]
	var snap: Dictionary = e["snapshot"]
	assert_eq((snap["players"] as Array).size(), 10, "the 10 players are kept")
	assert_eq((e["ideal"] as Array).size(), 2, "and the better place")
	assert_true(float(e["sign"]) in [1.0, -1.0], "and which way the team attacked")
	var human: Array = (snap["players"] as Array).filter(func(p: Dictionary) -> bool: return bool(p["human"]))
	assert_eq(human.size(), 1, "the child is marked")
	var text := JSON.stringify(snap)
	assert_true(text.length() < 1200, "small enough for 100 matches (%d characters)" % text.length())
	var turned := ParentScreen.turned({"attack_sign": -1.0, "ball": [2.0, 3.0], "ideal": [1.0, -1.0],
		"players": [{"id": 0, "team": 0, "x": 5.0, "y": 4.0}]})
	assert_eq(turned["ball"], [-2.0, -3.0], "the picture is turned so the team attacks to the right")
	assert_eq(float(turned["players"][0]["x"]), -5.0, "players too")


func test_pin_and_parent_screens() -> void:
	var pin := PinScreen.new()
	pin.gate = _gate()
	pin.clock = func() -> float: return 1000.0
	tree.root.add_child(pin)
	var opened := []
	pin.unlocked.connect(func() -> void: opened.append(true))
	for digit in "1111":
		pin.pad.press(digit)
	assert_true(opened.is_empty(), "a wrong code keeps it shut")
	assert_eq(pin.message.text, GameData.text("parent.pin_wrong") % 4, "and says how many tries are left")
	for digit in "0000":
		pin.pad.press(digit)
	assert_eq(opened.size(), 1, "0000 opens the parent area")
	pin.free()

	var history := MatchHistory.new()
	history.path = HISTORY
	for entry: Dictionary in _three_matches():
		history.add(entry)
	var moments := MomentStore.new()
	moments.path = MOMENTS
	moments.add([{"card": {"record": {"code": "man_free", "t": 50.0, "kind": "position", "level": 3, "clip": {"frames": [1]}},
		"text": "", "consequence": ""}, "date": "2026-11-23", "first_name": "Léa", "role": "LEFT"}])

	var screen := ParentScreen.new()
	screen.history = history
	screen.moments = moments
	screen.gate = _gate()
	tree.root.add_child(screen)
	assert_eq(screen.tab, "report", "the summary first")
	assert_eq(screen.matches.size(), 3, "the saved matches")
	screen.show_tab("maps")
	screen.show_tab("errors")
	assert_eq(screen.list_buttons.size(), 3, "one line per mistake")
	# Newest first: the one at 70 s, then the one at 50 s (which has its clip).
	screen.list_buttons[0].pressed.emit()
	assert_true(screen.diagram != null, "a mistake shows everybody's position")
	assert_true(screen.replay_button == null, "no clip kept for this one")
	screen.show_tab("errors")
	screen.list_buttons[1].pressed.emit()
	assert_true(screen.replay_button != null, "its clip is kept: Revoir en 3D")
	var asked := []
	screen.moment_requested.connect(func(index: int) -> void: asked.append(index))
	if screen.replay_button != null:
		screen.replay_button.pressed.emit()
	assert_eq(asked, [0], "it asks for that kept moment")
	screen.show_tab("matches")
	assert_eq(screen.list_buttons.size(), 3, "one line per match")
	screen.list_buttons[2].pressed.emit()
	assert_eq(screen.list_buttons.size(), 3, "the oldest match lists its 3 mistakes")

	screen.show_tab("code")
	for digit in "13571358":
		screen.code_pad.press(digit)
	assert_true(screen.gate.is_default(), "two different codes: nothing changed")
	for digit in "24682468":
		screen.code_pad.press(digit)
	assert_eq(screen.code_message.text, GameData.text("parent.code_done"), "the same code twice: changed")
	assert_true(bool(_gate().check("2468", 0.0)["ok"]), "the new code opens next time")
	screen.free()
