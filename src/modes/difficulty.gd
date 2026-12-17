class_name Difficulty
extends RefCounted
## The 5 levels (data/difficulty.json): Débutant, Débutant confirmé,
## Intermédiaire, Avancé, Expert. A level changes the opponents (skill, speed),
## the pressure in the situations, the speed of the whole game, the time the
## coach leaves before correcting, and the time to decide in the challenges.

const PATH := "res://data/difficulty.json"

var data: Dictionary = {}


static func load_default() -> Difficulty:
	var out := Difficulty.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		out.data = parsed
	else:
		push_error("Difficulty: cannot read %s" % PATH)
	return out


## Number of levels.
func count() -> int:
	return (data.get("levels", []) as Array).size()


## The settings of level `index` (0 = Débutant), clamped to the known levels.
func level(index: int) -> Dictionary:
	var levels: Array = data.get("levels", [])
	return levels[clampi(index, 0, levels.size() - 1)]


## Level index clamped to the known levels.
func clamp_index(index: int) -> int:
	return clampi(index, 0, count() - 1)


## A simulation configuration for this level (opponents' skill and speed).
func sim_config(index: int, base: SimConfig = null) -> SimConfig:
	var source := base if base != null else SimConfig.load_default()
	var tuning := source.tuning.duplicate()
	var settings := level(index)
	tuning["ai_level"] = clamp_index(index)
	tuning["team_skill_away"] = float(settings["opponent_skill"])
	tuning["team_speed_away"] = float(settings["opponent_speed"])
	if settings.has("styles"):
		tuning["away_styles"] = settings["styles"]
	return SimConfig.from_dictionaries(source.rules, tuning)


## An analysis configuration for this level (time before a correction).
func analysis_config(index: int, base: AnalysisConfig = null) -> AnalysisConfig:
	var out := AnalysisConfig.new()
	out.values = (base if base != null else AnalysisConfig.load_default()).values
	out.grace_factor = float(level(index)["grace_factor"])
	return out


## Next level from the last results (stars 0-3, newest last), or the same:
## up when the recent average is high, down when it is low. Only once there
## are `window` results since the last change.
func adapt(index: int, recent: Array) -> int:
	var rules: Dictionary = data.get("adapt", {})
	var window := int(rules.get("window", 4))
	if recent.size() < window:
		return index
	var total := 0.0
	for stars: Variant in recent.slice(recent.size() - window):
		total += float(stars)
	var average := total / window
	if average >= float(rules.get("up_average", 2.3)):
		return clamp_index(index + 1)
	if average <= float(rules.get("down_average", 1.0)):
		return clamp_index(index - 1)
	return index
