class_name SimConfig
extends RefCounted
## Match rules and simulation tuning, read from the JSON files in data/.
## Every gameplay number of the simulation comes from here (no hardcoded values).

const RULES_PATH := "res://data/rules_5v5.json"
const TUNING_PATH := "res://data/sim_tuning.json"

## Raw rules dictionary (data/rules_5v5.json).
var rules: Dictionary = {}
## Raw tuning dictionary (data/sim_tuning.json).
var tuning: Dictionary = {}

## Pitch length along x (goal to goal), in metres.
var length := 35.0
## Pitch width along y, in metres.
var width := 25.0
## Half the pitch length.
var half_length := 17.5
## Half the pitch width.
var half_width := 12.5
## Goal mouth width and crossbar height.
var goal_width := 3.0
var goal_height := 2.0
## Keeper area (hands allowed): depth from the goal line and width.
var area_depth := 6.0
var area_width := 12.0
## Role names in formation order; index 0 is the keeper.
var roles: Array[String] = []


## Builds a configuration from the default data files.
static func load_default() -> SimConfig:
	return from_dictionaries(_read_json(RULES_PATH), _read_json(TUNING_PATH))


## Builds a configuration from already parsed dictionaries (used by tests).
static func from_dictionaries(rules_data: Dictionary, tuning_data: Dictionary) -> SimConfig:
	var cfg := SimConfig.new()
	cfg.rules = rules_data
	cfg.tuning = tuning_data
	cfg.length = float(rules_data.get("pitch_length", 35.0))
	cfg.width = float(rules_data.get("pitch_width", 25.0))
	cfg.half_length = cfg.length * 0.5
	cfg.half_width = cfg.width * 0.5
	cfg.goal_width = float(rules_data.get("goal_width", 3.0))
	cfg.goal_height = float(rules_data.get("goal_height", 2.0))
	cfg.area_depth = float(rules_data.get("area_depth", 6.0))
	cfg.area_width = float(rules_data.get("area_width", 12.0))
	for role: Variant in rules_data.get("roles", []):
		cfg.roles.append(String(role))
	return cfg


static func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimConfig: cannot read %s" % path)
		return {}
	return parsed


## A tuning number. A missing key is a data error and is reported loudly.
func t(key: String) -> float:
	if not tuning.has(key):
		push_error("SimConfig: missing tuning key '%s'" % key)
		return 0.0
	return float(tuning[key])


## A rules flag (true/false).
func flag(key: String) -> bool:
	return bool(rules.get(key, false))


## A rules number.
func rule(key: String) -> float:
	return float(rules.get(key, 0.0))


## Formation slot of a role for a phase ("attack", "defend", "kickoff"):
## x = fraction of the length from the own goal line, y = fraction of half width.
func formation_slot(phase: String, role: String) -> Vector2:
	var table: Dictionary = rules.get("formation", {}).get(phase, {})
	var slot: Array = table.get(role, [0.5, 0.0])
	return Vector2(float(slot[0]), float(slot[1]))
