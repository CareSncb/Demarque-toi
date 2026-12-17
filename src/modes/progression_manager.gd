class_name ProgressionManager
extends RefCounted
## The child's level and progress, kept in the local profile:
## - the current level (0 = Débutant ... 4 = Expert), adapted after the
##   exercises from the stars obtained (Difficulty.adapt);
## - the best result of each lesson of the learning mode (a lesson opens when
##   the previous one is done with at least one star per situation on average);
## - the best challenge series.

var save: SaveSystem
var difficulty: Difficulty
var profile: Dictionary


func _init(save_system: SaveSystem = null, levels: Difficulty = null) -> void:
	save = save_system if save_system != null else SaveSystem.new()
	difficulty = levels if levels != null else Difficulty.load_default()
	profile = save.load_profile()


## Current level index.
func level_index() -> int:
	return difficulty.clamp_index(int(profile.get("fixed_level", profile.get("level", 0))))


## Records the stars of one exercise and adapts the level.
## Returns {from, to} (equal when the level did not change).
func record(stars: int) -> Dictionary:
	if profile.has("fixed_level"):
		profile["exercises"] = int(profile.get("exercises", 0)) + 1
		return {"from": level_index(), "to": level_index()}
	var recent: Array = profile.get("recent", [])
	recent.append(stars)
	var before := level_index()
	var after := difficulty.adapt(before, recent)
	if after != before:
		recent = []
	profile["recent"] = recent
	profile["level"] = after
	profile["exercises"] = int(profile.get("exercises", 0)) + 1
	return {"from": before, "to": after}


## Best total of stars of a lesson (-1 when never finished).
func lesson_best(lesson_id: String) -> int:
	return int((profile.get("lessons", {}) as Dictionary).get(lesson_id, -1))


## Keeps the best total of a finished lesson.
func finish_lesson(lesson_id: String, total: int) -> void:
	var lessons: Dictionary = profile.get("lessons", {})
	lessons[lesson_id] = maxi(total, int(lessons.get(lesson_id, -1)))
	profile["lessons"] = lessons


## True when lesson number `index` of `lessons` can be played.
func lesson_open(lessons: Array, index: int) -> bool:
	if index <= 0:
		return true
	var previous: Dictionary = lessons[index - 1]
	var count := (previous["situations"] as Array).size()
	return lesson_best(String(previous["id"])) >= count


## Keeps the best challenge series (total stars).
func finish_challenges(total: int) -> void:
	profile["challenge_best"] = maxi(total, int(profile.get("challenge_best", 0)))


## Keeps the day's challenge result (see DailyChallenge). Returns its status.
func finish_daily(date: String, total: int) -> Dictionary:
	return DailyChallenge.finish(profile, date, total, int(PlayerLook.rewards()["daily_stars_to_count"]))


## Writes the profile (keeps the other fields, such as the first name).
func save_now() -> void:
	var current := save.load_profile()
	for key: String in ["level", "recent", "exercises", "lessons", "challenge_best", "daily"]:
		if profile.has(key):
			current[key] = profile[key]
	save.save_profile(current)
	profile = current
