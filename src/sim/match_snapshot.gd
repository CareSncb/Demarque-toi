class_name MatchSnapshot
extends RefCounted
## A complete copy of a match at one instant, and a new match restored from it.
## The simulation is deterministic, so a restored match given the same child
## inputs plays exactly the same moments again: this is what the replay and
## "rejouer la situation" are built on.
##
## Every script variable of the players, the ball and the team brains is copied
## (found through the property list, so a new field is never forgotten). The
## event log is not copied: a restored match starts with an empty log.

const _STATE_FIELDS := ["carrier_id", "possession_team", "last_touch_team", "last_touch_id",
	"score", "clock", "half", "finished", "restart", "pending_pass", "pending_shot", "tick"]


## Copy of `manager` now (plain Variants: numbers, strings, vectors, arrays).
static func capture(manager: MatchManager) -> Dictionary:
	var state := manager.state
	var fields := {}
	for key: String in _STATE_FIELDS:
		var value: Variant = state.get(key)
		fields[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	var players: Array = []
	for p in state.players:
		players.append(_vars_of(p))
	var brains: Array = []
	for brain in manager.brains:
		brains.append(_vars_of(brain))
	return {
		"state": fields,
		"rules": manager.cfg.rules.duplicate(true), "tuning": manager.cfg.tuning.duplicate(true),
		"events_before": state.events_before + state.events.size(),
		"rng_seed": state.rng.seed,
		"rng_state": state.rng.state,
		"ball": _vars_of(state.ball),
		"players": players,
		"brains": brains,
		"human_id": manager.human_id,
		"assign_timer": manager._assign_timer,
		"controller": manager.controller.capture(),
	}


## A new match in the exact state of `snap`. `config` defaults to the game's.
static func restore(snap: Dictionary, config: SimConfig = null) -> MatchManager:
	var manager := MatchManager.new()
	if config == null and snap.has("rules") and snap.has("tuning"):
		config = SimConfig.from_dictionaries(snap["rules"].duplicate(true), snap["tuning"].duplicate(true))
	manager.cfg = config if config != null else SimConfig.load_default()
	var state := MatchState.new()
	state.cfg = manager.cfg
	manager.state = state
	manager.engine = TacticalEngine.new(state)
	manager.engine.child_input = manager.controller
	manager.actions = BallActions.new(state, manager.engine)
	manager.ai = AIPlayerController.new(state, manager.engine, manager.actions)
	manager.brains = [TeamBrain.new(0, state, manager.engine), TeamBrain.new(1, state, manager.engine)]
	manager.attach_duels()
	var fields: Dictionary = snap["state"]
	for key: String in fields:
		var value: Variant = fields[key]
		if key == "score":
			var score: Array[int] = []
			for s: int in value:
				score.append(s)
			state.score = score
		else:
			state.set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
	state.events_before = int(snap["events_before"])
	state.rng.seed = int(snap["rng_seed"])
	state.rng.state = int(snap["rng_state"])
	_set_vars(state.ball, snap["ball"])
	for data: Dictionary in snap["players"]:
		var p := SimPlayer.new()
		_set_vars(p, data)
		state.players.append(p)
	for i in manager.brains.size():
		_set_vars(manager.brains[i], snap["brains"][i])
	manager.human_id = int(snap["human_id"])
	manager._assign_timer = float(snap["assign_timer"])
	manager.controller.restore(snap["controller"])
	return manager


## Script variables of `object` that hold data (object references are skipped).
static func _vars_of(object: Object) -> Dictionary:
	var out := {}
	for prop in object.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var value: Variant = object.get(prop["name"])
		if value is Object:
			continue
		out[prop["name"]] = value.duplicate(true) if value is Dictionary or value is Array else value
	return out


static func _set_vars(object: Object, data: Dictionary) -> void:
	for key: String in data:
		var value: Variant = data[key]
		var current: Variant = object.get(key)
		if current is Array and value is Array:
			# Keep the typed array of the object, fill it with the saved values.
			(current as Array).clear()
			(current as Array).append_array(value)
		else:
			object.set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
