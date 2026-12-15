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
	"slide": {"state": "tackle", "clip": "idle"},
	"tackle": {"state": "tackle", "clip": ""},
	"roll_out": {"state": "save", "clip": "tech_save_catch"},
	"save": {"state": "save", "clip": "tech_save_catch"},
	"dive": {"state": "save", "clip": "tech_save_dive"},
	"beaten": {"state": "tackle", "clip": ""},
	"fall": {"state": "react_hit", "clip": "idle"},
	"stumble": {"state": "react_hit", "clip": "idle"},
	"hurdle": {"state": "react_hit", "clip": "idle"},
	"feint": {"state": "technique", "clip": "skill_elastico"},
	# Dribble touch: a procedural overlay on the running clip (see MatchScreen).
	"dribble": {"state": "run", "clip": "idle"},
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
	return CLIPS.has(action) or GameData.read("view_tuning.json").duel_variants.has(action)


## Clip name used for `action`.
static func clip_for(action: String) -> String:
	var moves: Dictionary = GameData.read("view_tuning.json").duel_variants
	if moves.has(action):
		return moves[action].clip
	var entry: Dictionary = CLIPS.get(action, {})
	var clip := String(entry.get("clip", ""))
	return clip if not clip.is_empty() else String(entry.get("state", ""))


## Plan for an action that happened at sim time `action_time`:
## {state, clip, start, duration}. The clip is shortened (down to min_speedup
## of its length) so its contact comes no later than view_delay after start.
func plan(action: String, action_time: float, variant: String = "", foot: String = "right") -> Dictionary:
	var moves: Dictionary = GameData.read("view_tuning.json").duel_variants
	var move := "elastico" if action == "feint" else action
	if moves.has(move):
		var spec: Dictionary = moves[move]
		var prep := minf(view_delay, float(spec.lead))
		return {"state": "technique", "clip": spec.clip, "action": action, "move": move,
			"foot": foot, "variant": "", "contact_at": action_time, "skip": 0.0,
			"start": action_time - prep, "duration": spec.duration, "full_duration": spec.duration}
	var entry: Dictionary = CLIPS.get(action, {})
	var clip := clip_for(action)
	var style: Dictionary = GameData.read("view_tuning.json")["strike_variants"].get(variant, {})
	if not style.is_empty():
		clip = style["clip"]
	var info: Dictionary = clip_info.get(clip, {"length": 0.5, "contact": 0.5})
	var length := float(info.get("length", 0.5))
	var contact := float(info.get("contact", 0.5))
	if action in ["celebrate", "dejected"]:
		contact = 0.0
	var duration := length
	if contact > 0.0 and length * contact > view_delay:
		duration = maxf(view_delay / contact, length * min_speedup)
	if action == "shot" and not style.is_empty():
		# Preserve a full follow-through, even when the wind-up starts before the buffer.
		duration = GameData.view("shot_follow") / maxf(0.1, 1.0 - contact)
	var lead := duration * contact
	# When the clip needs more lead than the buffer contains, seek past its
	# first frames. The remaining frames still play at the capped speed.
	var skip := maxf(lead - view_delay, 0.0)
	return {"state": String(entry.get("state", "")), "clip": clip, "action": action,
		"foot": foot, "variant": variant, "contact_at": action_time, "skip": skip,
		"start": action_time - lead + skip, "duration": duration - skip, "full_duration": duration}


static func choose(action: String, distance: float, alignment: float, speed: float, space: bool) -> String:
	if action == "shot":
		return "power" if speed >= GameData.view("power_speed") or distance >= GameData.view("power_distance") else "placed"
	if action == "control":
		return "receive"
	if action != "pass":
		return ""
	if space:
		return "through"
	if distance >= GameData.view("long_pass_metres"):
		return "long"
	return "lateral" if absf(alignment) < GameData.view("lateral_cosine") else "inside"


static func shot_style(distance: float, speed: float, direction: Vector2) -> String:
	if absf(direction.normalized().y) >= GameData.view("shot_curve_angle"):
		return "curve"
	return choose("shot", distance, 1.0, speed, false)


static func kicking_foot(direction: Vector2, offset: Vector2, preferred: String = "right") -> String:
	var side := direction.cross(offset)
	if absf(side) < GameData.view("foot_preference_margin"):
		return preferred
	return "right" if side > 0 else "left"
