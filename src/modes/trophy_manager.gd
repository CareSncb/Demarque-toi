class_name TrophyManager
extends RefCounted
## Trophies, medals, badges and titles (data/trophies.json), kept in
## user://trophies.json with the career totals they are counted from.
## Everything comes from real results: the matches the child played himself
## (MatchHistory entries), his profile (level, lessons, challenges) and the
## final ranking of a championship. Nothing is given for free.

const PATH := "res://data/trophies.json"
const KINDS: Array[String] = ["trophy", "medal", "badge", "title"]
const CAREER_STATS: Array[String] = ["matches", "good_moves", "interceptions", "runs", "defence_good",
	"passes_ok", "goals", "replays_fixed"]

## Where the trophies are stored (tests point it elsewhere).
var path := "user://trophies.json"
var definitions: Array = []
var settings: Dictionary = {}
## {earned: {id: {date, count}}, career: {stat: total}}.
var data: Dictionary = {}


func _init(store_path: String = "") -> void:
	if not store_path.is_empty():
		path = store_path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	settings = parsed if parsed is Dictionary else {}
	definitions = settings.get("trophies", [])
	load_now()


## Reads the stored trophies (fresh when none).
func load_now() -> void:
	data = SaveSystem.read_json(path)
	if not data.has("earned"):
		data["earned"] = {}
	if not data.has("career"):
		data["career"] = {}
	for stat in CAREER_STATS:
		data["career"][stat] = int(data["career"].get(stat, 0))


func save_now() -> Error:
	return SaveSystem.write_json(path, data)


## The definition of trophy `id` ({} when unknown).
func definition(id: String) -> Dictionary:
	for d: Dictionary in definitions:
		if String(d["id"]) == id:
			return d
	return {}


func is_earned(id: String) -> bool:
	return (data["earned"] as Dictionary).has(id)


## How many times trophy `id` was won (cups and titles can be won again).
func count(id: String) -> int:
	return int((data["earned"] as Dictionary).get(id, {}).get("count", 0))


func career(stat: String) -> int:
	return int(data["career"].get(stat, 0))


## A match the child played (a MatchHistory entry, already kept in the
## history). `previous_overall`: the overall score of the match before it
## (-1 when none). Returns the trophies won now.
func on_match(entry: Dictionary, previous_overall: int = -1) -> Array[String]:
	var c: Dictionary = entry["counts"]
	var k: Dictionary = entry["coach"]
	var add := {
		"matches": 1, "good_moves": int(k["good_moves"]), "interceptions": int(c["interceptions"]),
		"runs": int(c["runs"]), "passes_ok": int(c["passes_ok"]), "goals": int(c["goals"]),
		"replays_fixed": int(k.get("replays_fixed", 0)),
		"defence_good": int(k.get("good_moves_defence", 0)) + int(c["interceptions"]) + int(c["recoveries"]) + int(c["tackles"]),
	}
	for stat: String in add:
		data["career"][stat] = career(stat) + int(add[stat])
	var won: Array[String] = []
	for d: Dictionary in definitions:
		var test := String(d["test"])
		if test == "career" and career(String(d["stat"])) >= int(d["goal"]):
			_earn(d, won)
		elif test == "match" and _match_passes(d, entry, previous_overall):
			_earn(d, won)
	save_now()
	return won


## The profile after an exercise or a level change. Returns the trophies won now.
func on_profile(profile: Dictionary) -> Array[String]:
	var won: Array[String] = []
	for d: Dictionary in definitions:
		if String(d["test"]) == "profile" and profile_value(profile, String(d["stat"])) >= int(d["goal"]):
			_earn(d, won)
	if not won.is_empty():
		save_now()
	return won


## The end of a championship: final `rank` in cup `cup_id` and the titles won.
func on_season(cup_id: String, rank: int, titles: Array) -> Array[String]:
	var won: Array[String] = []
	for d: Dictionary in definitions:
		var test := String(d["test"])
		if test == "cup" and String(d["cup"]) == cup_id and rank >= 1 and rank <= int(d["rank"]):
			_earn(d, won, true)
		elif test == "title" and String(d["id"]) in titles:
			_earn(d, won, true)
	save_now()
	return won


## A profile number used by "profile" trophies.
static func profile_value(profile: Dictionary, stat: String) -> int:
	match stat:
		"level":
			return int(profile.get("level", 0))
		"challenge_best":
			return int(profile.get("challenge_best", 0))
		"lessons_done":
			var done := 0
			for value: Variant in (profile.get("lessons", {}) as Dictionary).values():
				if int(value) >= 0:
					done += 1
			return done
	return 0


## Where the child stands for trophy `id`: {value, goal} (goal 0: no counter).
func progress(id: String, profile: Dictionary) -> Dictionary:
	var d := definition(id)
	match String(d.get("test", "")):
		"career":
			return {"value": mini(career(String(d["stat"])), int(d["goal"])), "goal": int(d["goal"])}
		"profile":
			return {"value": mini(profile_value(profile, String(d["stat"])), int(d["goal"])), "goal": int(d["goal"])}
	return {"value": 0, "goal": 0}


func _match_passes(d: Dictionary, entry: Dictionary, previous_overall: int) -> bool:
	var judged := float(entry["coach"]["judged_seconds"])
	if judged < float(settings.get("match_min_judged_seconds", 60.0)):
		return false
	match String(d["check"]):
		"no_major_errors":
			for e: Dictionary in entry.get("errors", []):
				if int(e["level"]) >= 2:
					return false
			return true
		"axis":
			return int(entry["tactical"].get(String(d["axis"]), -1)) >= int(d["goal"])
		"improved":
			var now := int(entry.get("overall", -1))
			return now >= 0 and previous_overall >= 0 and now >= previous_overall + int(d["goal"])
	return false


## Marks `d` as won (again when `repeat`: cups and titles count each win).
func _earn(d: Dictionary, won: Array[String], repeat: bool = false) -> void:
	var id := String(d["id"])
	var earned: Dictionary = data["earned"]
	if earned.has(id) and not repeat:
		return
	var record: Dictionary = earned.get(id, {"count": 0})
	record["count"] = int(record["count"]) + 1
	record["date"] = Time.get_date_string_from_system()
	earned[id] = record
	won.append(id)
