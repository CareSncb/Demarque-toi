extends "res://tests/unit/unit_test.gd"
## Step 7: championships whose other matches are really played, a table and
## titles from those results, and trophies earned only from real results.

const LEAGUE := "user://test_league.json"
const TROPHIES := "user://test_trophies.json"
const PROFILE := "user://test_league_profile.json"
const HISTORY := "user://test_league_history.json"
const MOMENTS := "user://test_league_moments.dat"


func before_each() -> void:
	for path: String in [LEAGUE, TROPHIES, PROFILE, HISTORY, MOMENTS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_every_team_meets_every_other_once() -> void:
	var ids := ["bleus", "a", "b", "c", "d", "e"]
	var rounds := Championship.schedule(ids, 42)
	assert_eq(rounds.size(), 5, "6 teams: 5 rounds")
	var pairs := {}
	for fixtures: Array in rounds:
		assert_eq(fixtures.size(), 3, "3 matches a round")
		var playing := {}
		for f: Array in fixtures:
			assert_false(playing.has(f[0]) or playing.has(f[1]), "nobody plays twice in a round")
			playing[f[0]] = true
			playing[f[1]] = true
			var key := ",".join(PackedStringArray([f[0], f[1]] if String(f[0]) < String(f[1]) else [f[1], f[0]]))
			assert_false(pairs.has(key), "%s meet only once" % key)
			pairs[key] = true
	assert_eq(pairs.size(), 15, "all 15 pairs meet")
	assert_eq(Championship.schedule(ids, 42), rounds, "the same seed gives the same calendar")


func _fake_players(child_passes: int, other_best: int) -> Dictionary:
	return {"child": {"passes_ok": child_passes, "wins": 0}, "bleus:DEF": {"passes_ok": other_best, "wins": 3}}


func test_table_ranking_titles_and_the_next_cup() -> void:
	var league := Championship.new(LEAGUE)
	assert_true(league.cup_open("bronze"), "the first cup is open")
	assert_false(league.cup_open("argent"), "the next one is locked")
	var s := league.start_season("bronze", 5)
	var first := league.opponent(s)
	assert_true(first != "" and first != "bleus", "a first opponent")
	# Round 1: the Bleus win 3-1; the other matches end 2-0 for the home team.
	var others: Array = []
	for f: Array in league.other_fixtures(s):
		others.append({"home": f[0], "away": f[1], "score": [2, 0], "players": {}})
	var info := league.record_round("bronze", [3, 1], _fake_players(4, 2), {"placement": 85, "team": 70}, others)
	assert_false(bool(info["season_done"]), "4 rounds still to play")
	s = league.season("bronze")
	var rows := league.standings(s)
	assert_eq(String(rows[0]["id"]), "bleus", "3-1 is the biggest win: the Bleus lead")
	assert_eq(int(rows[0]["points"]), 3, "3 points for a win")
	assert_eq(int(rows[0]["difference"]), 2, "goal difference +2")
	assert_eq(int(rows[-1]["points"]), 0, "the losers have 0 points")
	# The other 4 rounds: the Bleus always win 1-0.
	for _r in 4:
		s = league.season("bronze")
		others = []
		for f: Array in league.other_fixtures(s):
			others.append({"home": f[0], "away": f[1], "score": [1, 1], "players": {}})
		info = league.record_round("bronze", [1, 0], _fake_players(3, 2), {"placement": 82, "team": 60}, others)
	assert_true(bool(info["season_done"]), "5 rounds: the season is over")
	assert_eq(int(info["rank"]), 1, "5 wins: first")
	assert_true("title_passer" in info["titles"], "most completed passes of the championship: best passer")
	assert_false("title_defender" in info["titles"], "no ball won: not best defender")
	assert_true("title_placement" in info["titles"], "placement 82+ on average: best placement")
	assert_false("title_team" in info["titles"], "team play 62 on average: no title")
	assert_true(league.cup_open("argent"), "first of the Bronze cup: the Silver cup opens")
	var reloaded := Championship.new(LEAGUE)
	assert_eq(reloaded.best_rank("bronze"), 1, "the best rank is saved")


func _short_config(league: Championship, cup: String, away: String, half: float) -> SimConfig:
	var cfg := league.sim_config_for(cup, "bleus", away)
	var rules := cfg.rules.duplicate()
	rules["half_seconds"] = half
	return SimConfig.from_dictionaries(rules, cfg.tuning)


func test_the_other_matches_are_really_played() -> void:
	var league := Championship.new(LEAGUE)
	var job := {"home": "bleus", "away": "renards", "seed": 9, "cfg": _short_config(league, "bronze", "renards", 30.0)}
	var a := Championship.simulate_all([job])
	var b := Championship.simulate_all([job])
	assert_eq(a.size(), 1, "one result")
	assert_eq(a[0]["score"], b[0]["score"], "the same seed gives the same result")
	var m := MatchManager.new()
	m.setup(9, "", job["cfg"])
	while not m.state.finished:
		m.step(m.cfg.t("fixed_dt"))
	assert_eq(a[0]["score"], [int(m.state.score[0]), int(m.state.score[1])], "the result is the match's real score")
	var passes := 0
	for key: String in a[0]["players"]:
		passes += int(a[0]["players"][key]["passes_ok"])
	assert_eq(passes, m.state.events_of("pass_complete").size(), "every completed pass is counted for its player")
	assert_eq(Championship.simulate_all([job], {"stop": true}), [], "a stopped simulation gives nothing")
	# A weak team and a strong team: the Bleus do better against the weak one.
	var points := {"renards": 0, "tigres": 0}
	for seed in range(1, 7):
		for pair: Array in [["bronze", "renards"], ["or", "tigres"]]:
			var r: Dictionary = Championship.simulate_all([{"home": "bleus", "away": pair[1], "seed": seed,
				"cfg": _short_config(league, pair[0], pair[1], 90.0)}])[0]
			points[pair[1]] += 3 if r["score"][0] > r["score"][1] else (1 if r["score"][0] == r["score"][1] else 0)
	note("Bleus' points over 6 matches: against Renards %d, against Tigres %d" % [points["renards"], points["tigres"]])
	assert_true(int(points["renards"]) > int(points["tigres"]), "the level of a team matters")


func _entry(judged: float, errors: Array, tactical: Dictionary, overall: int, counts := {}) -> Dictionary:
	var c := MatchStatistics.new().counts.duplicate()
	c.merge(counts, true)
	return {"counts": c, "coach": {"judged_seconds": judged, "good_moves": 4, "replays_fixed": 1, "good_moves_defence": 2},
		"errors": errors, "tactical": tactical, "overall": overall}


func test_trophies_come_from_real_results_only() -> void:
	var t := TrophyManager.new(TROPHIES)
	var won := t.on_match(_entry(30.0, [], {"placement": 90}, 90))
	assert_true("first_match" in won, "the first match played: badge")
	assert_false("placement_80" in won, "only 30 s judged: no match medal")
	assert_false("clean_match" in won, "nor 'no big mistake'")
	won = t.on_match(_entry(90.0, [{"level": 1}], {"placement": 84, "team": 60}, 70), 60)
	assert_true("placement_80" in won, "placement 84 in a judged match")
	assert_true("clean_match" in won, "only a small mistake: no big mistake")
	assert_true("improved" in won, "70 after 60: in progress")
	assert_false("team_80" in won, "team play 60: no medal")
	won = t.on_match(_entry(90.0, [{"level": 2}], {"placement": 95}, 95), 70)
	assert_false("placement_80" in won, "a medal is won once")
	assert_eq(t.career("matches"), 3, "3 matches counted")
	assert_eq(t.career("good_moves"), 12, "good moves add up")
	assert_eq(t.progress("moves_10", {})["value"], 10, "progress is capped at the goal")
	assert_true(t.is_earned("moves_10"), "12 good moves: badge")
	assert_eq(t.progress("passes_20", {}), {"value": 0, "goal": 20}, "no pass yet: 0 / 20")
	won = t.on_profile({"level": 2, "lessons": {"free": 12, "wide": -1}})
	assert_true("level_2" in won, "level Intermediate reached")
	assert_false("lessons_all" in won, "one lesson finished out of 6")
	won = t.on_season("bronze", 2, [])
	assert_eq(won, ["podium_bronze"] as Array[String], "second: the podium medal, not the cup")
	won = t.on_season("bronze", 1, ["title_defender"])
	assert_true("cup_bronze" in won and "title_defender" in won, "first: the cup, and the title")
	assert_eq(t.count("podium_bronze"), 2, "a podium can be won again")
	var reloaded := TrophyManager.new(TROPHIES)
	assert_true(reloaded.is_earned("cup_bronze"), "kept on the phone")


func test_championship_and_showcase_screens() -> void:
	var screen := ChampionshipScreen.new()
	screen.championship = Championship.new(LEAGUE)
	tree.root.add_child(screen)
	assert_eq(screen.cup_id, "bronze", "the open cup is shown")
	assert_true(screen.buttons.has("start"), "no season yet: Commencer")
	screen.buttons["start"].pressed.emit()
	assert_eq(screen.table_ids.size(), 6, "the table has the 6 teams")
	assert_true(screen.buttons.has("play"), "and a button for the next match")
	var asked := []
	screen.play_requested.connect(func(cup: String) -> void: asked.append(cup))
	screen.buttons["play"].pressed.emit()
	assert_eq(asked, ["bronze"], "JOUER asks for the Bronze cup match")
	screen.buttons["cup_argent"].pressed.emit()
	assert_false(screen.buttons.has("start"), "the Silver cup is locked")
	screen.free()

	var t := TrophyManager.new(TROPHIES)
	t.on_match(_entry(30.0, [], {}, -1))
	var showcase := ShowcaseScreen.new()
	showcase.trophies = TrophyManager.new(TROPHIES)
	showcase.save.path = PROFILE
	tree.root.add_child(showcase)
	assert_eq(showcase.cards.size(), showcase.trophies.definitions.size(), "every trophy has its card")
	assert_true(bool(showcase.cards["first_match"]["earned"]), "the first match is won")
	assert_eq(String(showcase.cards["moves_10"]["status"]), "4 / 10", "4 good moves out of 10")
	assert_false(bool(showcase.cards["cup_or"]["earned"]), "the Gold cup is not")
	showcase.free()


func test_a_championship_match_plays_the_round() -> void:
	var league := Championship.new(LEAGUE)
	league.start_season("bronze", 3)
	var opponent := league.opponent(league.season("bronze"))
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 1)
	screen.configure_mode("league", "bronze")
	screen.save.path = PROFILE
	screen.moments.path = MOMENTS
	screen.history.path = HISTORY
	screen.trophies.path = TROPHIES
	screen.championship.path = LEAGUE
	tree.root.add_child(screen)
	assert_eq(screen.opponent_id, opponent, "the round's opponent")
	var kit: Dictionary = league.team("bronze", opponent)["kit"]
	assert_eq(screen._teams()[1].kit["main"], Color(String(kit["main"])), "the opponents wear their kit")
	screen.time_scale = 1.0
	for _i in 60:
		screen._process(1.0 / 30.0)
	# Jump to the last seconds of the second half, then play to the whistle.
	screen.manager.state.half = 2
	screen.manager.state.clock = screen.manager.cfg.rule("half_seconds") * 2.0 - 2.0
	for _i in 300:
		screen._process(1.0 / 30.0)
		if screen.summary.visible:
			break
	assert_true(screen.manager.state.finished, "the match is over")
	assert_true(screen.summary.visible, "the end panel opens by itself after the whistle")
	var lines := screen.summary.extra.text.split("\n")
	assert_true(lines[0].begins_with("Journée 1"), "it tells the round's result: %s" % lines[0])
	assert_eq(screen.summary.home_button.text, "Classement", "and leads back to the table")
	tree.paused = false
	var s := Championship.new(LEAGUE).season("bronze")
	assert_eq(int(s["round"]), 1, "the round is recorded")
	var played := 0
	for id: String in s["table"]:
		played += int(s["table"][id]["played"])
	assert_eq(played, 6, "the 3 matches of the round count (6 teams have played)")
	screen.free()


func test_all_belgian_clubs_can_play_without_duplicates() -> void:
	var league := Championship.new(LEAGUE)
	assert_eq(Championship.clubs().size(), 18, "18 Belgian clubs")
	for item: Dictionary in Championship.clubs():
		league.choose_clubs({"club": item["short"], "rival": item["short"]})
		assert_true(league.selected_club != league.friendly_club, "different friendly opponent")
		var used := [league.selected_club]
		for cup: Dictionary in league.cups():
			for slot: Dictionary in cup["teams"]:
				var code := String(league.team(cup["id"], slot["id"])["short"])
				assert_false(code in used, "unique opponent " + code)
				used.append(code)
	league.choose_clubs({"club": "AND"})
	league.start_season("bronze", 53)
	league.choose_clubs({"club": "STA"})
	assert_eq(league.home_code("bronze"), "AND", "season keeps its starting club")
