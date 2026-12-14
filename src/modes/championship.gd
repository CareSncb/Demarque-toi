class_name Championship
extends RefCounted
## Championships (data/championship.json): the child's team and 5 other teams
## meet once each (5 rounds). The child plays his match; the other matches of
## the round are really simulated, AI against AI, with each team's level and
## speed. The table, the final ranking and the titles come from those results.
## Saved in user://championship.json: {seasons: {cup: season}, best: {cup: rank}}.
## No display here: the match screen runs the matches, the screens show them.

const PATH := "res://data/championship.json"

## Where the seasons are stored (tests point it elsewhere).
var path := "user://championship.json"
var data: Dictionary = {}
var state: Dictionary = {}
var selected_club := ""
var friendly_club := ""


func _init(store_path: String = "") -> void:
	if not store_path.is_empty():
		path = store_path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	data = parsed if parsed is Dictionary else {}
	load_now()
	choose_clubs(SaveSystem.new().load_profile())


static func clubs() -> Array:
	return GameData.read("clubs.json")["clubs"]


static func club(code: String) -> Dictionary:
	for item: Dictionary in clubs():
		if item["short"] == code:
			return item
	return {}


func choose_clubs(profile: Dictionary) -> void:
	var defaults := GameData.read("clubs.json")
	selected_club = String(profile.get("club", ""))
	friendly_club = String(profile.get("rival", ""))
	if club(selected_club).is_empty():
		selected_club = defaults["home"]
	if club(friendly_club).is_empty() or friendly_club == selected_club:
		friendly_club = defaults["home"] if selected_club == defaults["away"] else defaults["away"]


# Keep the season's club even if the child changes friendly teams.
func home_code(cup_id: String) -> String:
	return String(season(cup_id).get("club", selected_club))



func load_now() -> void:
	state = SaveSystem.read_json(path)
	if not state.has("seasons"):
		state["seasons"] = {}
	if not state.has("best"):
		state["best"] = {}


func save_now() -> Error:
	return SaveSystem.write_json(path, state)


func child_id() -> String:
	return String(data["child_team"]["id"])


func cups() -> Array:
	return data["cups"]


func cup(cup_id: String) -> Dictionary:
	for c: Dictionary in cups():
		if String(c["id"]) == cup_id:
			return c
	return {}


## True when the cup can be played: the first one always, the next ones once
## the child finished in the first `unlock_rank` of the cup before.
func cup_open(cup_id: String) -> bool:
	var list := cups()
	for i in list.size():
		if String(list[i]["id"]) == cup_id:
			if i == 0:
				return true
			var before := int((state["best"] as Dictionary).get(String(list[i - 1]["id"]), 0))
			return before >= 1 and before <= int(data["unlock_rank"])
	return false


## Best final rank in a cup (0 = never finished).
func best_rank(cup_id: String) -> int:
	return int((state["best"] as Dictionary).get(cup_id, 0))


## A team of `cup_id` (the child's team included): {id, name, short, skill, speed, kit}.
func team(cup_id: String, team_id: String) -> Dictionary:
	if team_id == child_id():
		var home := club(home_code(cup_id))
		return {"id": team_id, "name": home["name"], "short": home["short"],
			"skill": float(data["child_team"]["skill"]), "speed": float(data["child_team"]["speed"])}
	for t: Dictionary in cup(cup_id).get("teams", []):
		if String(t["id"]) == team_id:
			var result := t.duplicate()
			var code := String(t["club"])
			result.merge(club(GameData.read("clubs.json")["home"] if code == home_code(cup_id) else code), true)
			return result
	return {}


## The season of `cup_id` in progress or finished ({} when none).
func season(cup_id: String) -> Dictionary:
	return (state["seasons"] as Dictionary).get(cup_id, {})


## Starts (or starts again) a season of `cup_id`.
func start_season(cup_id: String, seed: int) -> Dictionary:
	var ids: Array = [child_id()]
	for t: Dictionary in cup(cup_id)["teams"]:
		ids.append(String(t["id"]))
	var table := {}
	for id: String in ids:
		table[id] = {"played": 0, "won": 0, "drawn": 0, "lost": 0, "for": 0, "against": 0}
	var s := {"club": selected_club, "cup": cup_id, "seed": seed, "round": 0, "schedule": schedule(ids, seed), "table": table,
		"results": [], "players": {}, "child": {"placement": [], "team": []}, "done": false, "rank": 0,
		"titles": []}
	state["seasons"][cup_id] = s
	save_now()
	return s


## Round-robin (circle method): every team meets every other team once, one
## match per team per round. The order of the teams comes from the seed.
static func schedule(ids: Array, seed: int) -> Array:
	var order := ids.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = order[i]
		order[i] = order[j]
		order[j] = swap
	if order.size() % 2 == 1:
		order.append("")
	var n := order.size()
	var rounds: Array = []
	for r in n - 1:
		var fixtures: Array = []
		for i in n / 2:
			var a: String = order[i]
			var b: String = order[n - 1 - i]
			if not a.is_empty() and not b.is_empty():
				fixtures.append([a, b] if (r + i) % 2 == 0 else [b, a])
		rounds.append(fixtures)
		# Keep the first team, turn the others.
		order.insert(1, order.pop_back())
	return rounds


## The child's opponent in the current round ("" when the season is over).
func opponent(s: Dictionary) -> String:
	if bool(s["done"]):
		return ""
	for f: Array in s["schedule"][int(s["round"])]:
		if child_id() in f:
			return String(f[1]) if String(f[0]) == child_id() else String(f[0])
	return ""


## The other matches of the current round: [[home, away], ...].
func other_fixtures(s: Dictionary) -> Array:
	var out: Array = []
	for f: Array in s["schedule"][int(s["round"])]:
		if not child_id() in f:
			out.append(f)
	return out


## The seed of the child's match of the current round (the same round gives
## the same match when it is played again).
func match_seed(s: Dictionary) -> int:
	return int(s["seed"]) * 31 + int(s["round"]) * 7 + 1


## A simulation configuration for `home` (team 0) against `away` (team 1):
## each team's level and speed, and the championship's half length.
func sim_config_for(cup_id: String, home: String, away: String, base: SimConfig = null) -> SimConfig:
	var source := base if base != null else SimConfig.load_default()
	var tuning := source.tuning.duplicate()
	var rules := source.rules.duplicate()
	var a := team(cup_id, home)
	var b := team(cup_id, away)
	tuning["ai_level"] = clampi(roundi((float(b["skill"]) - 0.32) * 10.0), 0, 4)
	tuning["team_skill_home"] = float(a["skill"])
	tuning["team_speed_home"] = float(a["speed"])
	tuning["team_skill_away"] = float(b["skill"])
	tuning["team_speed_away"] = float(b["speed"])
	rules["half_seconds"] = float(data["half_seconds"])
	return SimConfig.from_dictionaries(rules, tuning)


## The jobs to simulate for the other matches of the current round.
func other_jobs(s: Dictionary) -> Array:
	var jobs: Array = []
	var fixtures := other_fixtures(s)
	for i in fixtures.size():
		var f: Array = fixtures[i]
		jobs.append({"home": f[0], "away": f[1], "seed": match_seed(s) + 100 + i,
			"cfg": sim_config_for(String(s["cup"]), String(f[0]), String(f[1]))})
	return jobs


## Plays the jobs to the end, AI against AI (safe in a thread: no display,
## each match has its own state). `cancel["stop"] = true` stops early (the
## results are then incomplete and must be thrown away).
static func simulate_all(jobs: Array, cancel: Dictionary = {}) -> Array:
	var results: Array = []
	for job: Dictionary in jobs:
		var m := MatchManager.new()
		m.setup(int(job["seed"]), "", job["cfg"])
		var dt := m.cfg.t("fixed_dt")
		var steps := 0
		while not m.state.finished:
			m.step(dt)
			steps += 1
			if steps % 300 == 0 and bool(cancel.get("stop", false)):
				return []
		results.append({"home": job["home"], "away": job["away"], "score": [int(m.state.score[0]), int(m.state.score[1])],
			"players": player_counts(m.state, {0: String(job["home"]), 1: String(job["away"])})})
	return results


## Completed passes and balls won by every player of a match, read from the
## match log: {"team_id:ROLE": {passes_ok, wins}}. `skip` = a player id left out.
static func player_counts(match_state: MatchState, team_ids: Dictionary, skip: int = -1) -> Dictionary:
	var out := {}
	for p in match_state.players:
		if p.id != skip:
			out["%s:%s" % [team_ids[p.team], p.role]] = {"passes_ok": 0, "wins": 0}
	for e: Dictionary in match_state.events:
		var who := int(e.get("player", -1))
		var p := match_state.player(who)
		if p == null or p.id == skip:
			continue
		var key := "%s:%s" % [team_ids[p.team], p.role]
		match String(e["type"]):
			"pass_complete":
				out[key]["passes_ok"] = int(out[key]["passes_ok"]) + 1
			"interception", "recovery", "tackle_won":
				out[key]["wins"] = int(out[key]["wins"]) + 1
	return out


## Records the current round: the child's match (`score` = [child's team,
## opponent], `players` = player_counts of his match plus "child" for him,
## `tactical` = his tactical scores, {} if not judged) and the other matches
## (simulate_all). Returns {season_done, rank, titles}.
func record_round(cup_id: String, score: Array, players: Dictionary, tactical: Dictionary, others: Array) -> Dictionary:
	var s := season(cup_id)
	var opp := opponent(s)
	var round_results: Array = [{"home": child_id(), "away": opp, "score": [int(score[0]), int(score[1])]}]
	_add_result(s, child_id(), opp, int(score[0]), int(score[1]))
	_add_players(s, players)
	for key: String in ["placement", "team"]:
		var value := int(tactical.get(key, -1))
		if value >= 0:
			s["child"][key].append(value)
	for r: Dictionary in others:
		_add_result(s, String(r["home"]), String(r["away"]), int(r["score"][0]), int(r["score"][1]))
		_add_players(s, r["players"])
		round_results.append({"home": r["home"], "away": r["away"], "score": r["score"]})
	s["results"].append(round_results)
	s["round"] = int(s["round"]) + 1
	var out := {"season_done": false, "rank": 0, "titles": []}
	if int(s["round"]) >= (s["schedule"] as Array).size():
		s["done"] = true
		s["rank"] = rank_of(s, child_id())
		s["titles"] = titles(s)
		var best := best_rank(cup_id)
		if best == 0 or int(s["rank"]) < best:
			state["best"][cup_id] = int(s["rank"])
		out = {"season_done": true, "rank": s["rank"], "titles": s["titles"]}
	save_now()
	return out


## The table, best first: points, then goal difference, then goals scored.
func standings(s: Dictionary) -> Array:
	var points: Dictionary = data["points"]
	var rows: Array = []
	for id: String in s["table"]:
		var t: Dictionary = s["table"][id]
		var row := t.duplicate()
		row["id"] = id
		row["points"] = int(t["won"]) * int(points["win"]) + int(t["drawn"]) * int(points["draw"]) + int(t["lost"]) * int(points["loss"])
		row["difference"] = int(t["for"]) - int(t["against"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if int(a["difference"]) != int(b["difference"]):
			return int(a["difference"]) > int(b["difference"])
		if int(a["for"]) != int(b["for"]):
			return int(a["for"]) > int(b["for"])
		return String(a["id"]) < String(b["id"]))
	return rows


## Place of `team_id` in the table (1 = first).
func rank_of(s: Dictionary, team_id: String) -> int:
	var rows := standings(s)
	for i in rows.size():
		if String(rows[i]["id"]) == team_id:
			return i + 1
	return 0


## Titles of a finished season:
## - best passer / best defender: the child has the most completed passes /
##   balls won of all the players of the championship (at least one);
## - best placement / best team player: his average score over the season,
##   when he was judged in enough matches (only the child is judged by the coach).
func titles(s: Dictionary) -> Array:
	var out: Array = []
	var players: Dictionary = s["players"]
	var mine: Dictionary = players.get("child", {"passes_ok": 0, "wins": 0})
	for pair: Array in [["passes_ok", "title_passer"], ["wins", "title_defender"]]:
		var stat: String = pair[0]
		var best_other := 0
		for key: String in players:
			if key != "child":
				best_other = maxi(best_other, int(players[key][stat]))
		if int(mine[stat]) >= 1 and int(mine[stat]) >= best_other:
			out.append(pair[1])
	var rules: Dictionary = data["titles"]
	for pair: Array in [["placement", "title_placement", "placement_average"], ["team", "title_team", "team_average"]]:
		var values: Array = s["child"][pair[0]]
		if values.size() >= int(rules["min_matches_played"]):
			var total := 0.0
			for v: Variant in values:
				total += float(v)
			if total / values.size() >= float(rules[pair[2]]):
				out.append(pair[1])
	return out


func _add_result(s: Dictionary, home: String, away: String, home_goals: int, away_goals: int) -> void:
	var table: Dictionary = s["table"]
	for side: Array in [[home, home_goals, away_goals], [away, away_goals, home_goals]]:
		var t: Dictionary = table[side[0]]
		t["played"] = int(t["played"]) + 1
		t["for"] = int(t["for"]) + int(side[1])
		t["against"] = int(t["against"]) + int(side[2])
		if int(side[1]) > int(side[2]):
			t["won"] = int(t["won"]) + 1
		elif int(side[1]) == int(side[2]):
			t["drawn"] = int(t["drawn"]) + 1
		else:
			t["lost"] = int(t["lost"]) + 1


func _add_players(s: Dictionary, counts: Dictionary) -> void:
	var players: Dictionary = s["players"]
	for key: String in counts:
		var total: Dictionary = players.get(key, {"passes_ok": 0, "wins": 0})
		total["passes_ok"] = int(total["passes_ok"]) + int(counts[key]["passes_ok"])
		total["wins"] = int(total["wins"]) + int(counts[key]["wins"])
		players[key] = total
