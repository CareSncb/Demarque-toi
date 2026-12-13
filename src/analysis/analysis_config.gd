class_name AnalysisConfig
extends RefCounted
## Thresholds of the child's analysis (`data/analysis_tuning.json`). No number
## of the analysis lives in the code.

const DEFAULT_PATH := "res://data/analysis_tuning.json"

var values: Dictionary = {}
## Multiplies every issue's grace (more time to react for beginners, see
## data/difficulty.json).
var grace_factor := 1.0


## Loads `data/analysis_tuning.json`.
static func load_default() -> AnalysisConfig:
	var text := FileAccess.get_file_as_string(DEFAULT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	var out := AnalysisConfig.new()
	if parsed is Dictionary:
		out.values = parsed
	else:
		push_error("AnalysisConfig: cannot read %s" % DEFAULT_PATH)
	return out


## A number; an error when the key is missing (never a silent default).
func t(key: String) -> float:
	if not values.has(key):
		push_error("AnalysisConfig: missing key '%s'" % key)
		return 0.0
	return float(values[key])


## The rule of one issue code: {level, grace, consequences}.
func issue(code: String) -> Dictionary:
	var issues: Dictionary = values.get("issues", {})
	if not issues.has(code):
		push_error("AnalysisConfig: unknown issue '%s'" % code)
		return {"level": 1, "grace": 2.0, "consequences": []}
	if is_equal_approx(grace_factor, 1.0):
		return issues[code]
	var rule: Dictionary = (issues[code] as Dictionary).duplicate()
	rule["grace"] = float(rule["grace"]) / grace_factor
	return rule
