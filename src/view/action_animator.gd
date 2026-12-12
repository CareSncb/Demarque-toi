class_name ActionAnimator
extends RefCounted
## Decides which animation clip shows a simulation action, and when to start
## it so the ball contact in the clip matches the moment of the action.
## A pass never plays the shot clip: each action has its own clip.

## Simulation action -> rig state and optional specific clip.
const CLIPS := {
	"pass": {"state": "pass", "clip": ""},
	"shot": {"state": "shot", "clip": ""},
	"control": {"state": "control", "clip": ""},
	"miscontrol": {"state": "control", "clip": ""},
	"tackle": {"state": "tackle", "clip": ""},
	"save": {"state": "save", "clip": "tech_save_catch"},
	"dive": {"state": "save", "clip": "tech_save_dive"},
	"beaten": {"state": "react_hit", "clip": ""},
	"feint": {"state": "technique", "clip": "skill_cruyff"},
	"celebrate": {"state": "celebrate", "clip": ""},
	"dejected": {"state": "dejected", "clip": ""},
}

## Natural clip length and contact fraction by clip name (filled from the rig's
## animation library; defaults for tests).
var clip_info: Dictionary = {}
var view_delay := 0.15
var min_speedup := 0.55


## True when `action` has an animation.
static func has_clip(action: String) -> bool:
	return CLIPS.has(action)


## Clip name used for `action`.
static func clip_for(action: String) -> String:
	var entry: Dictionary = CLIPS.get(action, {})
	var clip := String(entry.get("clip", ""))
	return clip if not clip.is_empty() else String(entry.get("state", ""))


## Plan for an action that happened at sim time `action_time`:
## {state, clip, start, duration}. The clip is shortened (down to min_speedup
## of its length) so its contact comes no later than view_delay after start.
func plan(action: String, action_time: float) -> Dictionary:
	var entry: Dictionary = CLIPS.get(action, {})
	var clip := clip_for(action)
	var info: Dictionary = clip_info.get(clip, {"length": 0.5, "contact": 0.5})
	var length := float(info.get("length", 0.5))
	var contact := float(info.get("contact", 0.5))
	var duration := length
	if contact > 0.0 and length * contact > view_delay:
		duration = maxf(view_delay / contact, length * min_speedup)
	var lead := duration * contact
	return {"state": String(entry.get("state", "")), "clip": String(entry.get("clip", "")),
		"start": action_time - lead, "duration": duration}
