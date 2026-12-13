class_name ReplayRecorder
extends RefCounted
## Keeps the last seconds of a match so any moment can be watched again or
## replayed: a full MatchSnapshot every `state_interval` seconds, and the
## child's inputs at every step. From a snapshot, the recorded inputs replay
## exactly what happened (the simulation is deterministic).
##
## Each error the coach records gets its clip a little after it happened
## (attach_clips), so the card, the replay mode and the parent area can show it.

var cfg: AnalysisConfig
## Full snapshots, oldest first.
var states: Array[Dictionary] = []
## {tick, controller} for every step, oldest first: the controller as it was
## just before that step.
var inputs: Array[Dictionary] = []

var _last_state_at := -INF


func _init(config: AnalysisConfig = null) -> void:
	cfg = config if config != null else AnalysisConfig.load_default()


## Call just BEFORE every MatchManager.step(dt).
func before_step(manager: MatchManager) -> void:
	var state := manager.state
	if state.clock - _last_state_at >= cfg.t("replay_state_interval") - 0.0001:
		_last_state_at = state.clock
		states.append(MatchSnapshot.capture(manager))
	inputs.append({"tick": state.tick + 1, "clock": state.clock, "controller": manager.controller.capture()})
	var keep := cfg.t("replay_keep_seconds")
	while states.size() > 1 and state.clock - float(states[1]["state"]["clock"]) > keep:
		states.pop_front()
	var first_tick := int(states[0]["state"]["tick"]) if not states.is_empty() else 0
	while not inputs.is_empty() and int(inputs[0]["tick"]) <= first_tick:
		inputs.pop_front()


## What is needed to play the match again from `t_from` (or the nearest earlier
## snapshot) to `t_to`: {start, inputs, t_from, t_to}. Empty if too old.
func clip(t_from: float, t_to: float) -> Dictionary:
	var start: Dictionary = {}
	for snap in states:
		if float(snap["state"]["clock"]) <= t_from + 0.0001:
			start = snap
		else:
			break
	if start.is_empty():
		return {}
	var start_tick := int(start["state"]["tick"])
	var list: Array[Dictionary] = []
	for entry in inputs:
		if int(entry["tick"]) > start_tick and float(entry["clock"]) <= t_to:
			list.append(entry["controller"])
	return {"start": start, "inputs": list, "t_from": float(start["state"]["clock"]), "t_to": t_to}


## The clip to show for a coach record: from a little before the bad moment
## began to a little after the error (or its consequence).
func clip_for(record: Dictionary) -> Dictionary:
	if not record.has("t"):
		return {}
	var t := float(record["t"])
	var since := float(record.get("since", t - cfg.t("replay_decision_lead")))
	var from := maxf(since - cfg.t("replay_lead"), t - cfg.t("replay_max_before"))
	var to := maxf(t, float(record.get("consequence_t", t))) + cfg.t("replay_tail")
	return clip(from, to)


## Gives each error record its clip once nothing more can change it.
func attach_clips(records: Array[Dictionary], now: float) -> void:
	var settle := cfg.t("consequence_window") + cfg.t("replay_tail")
	for record in records:
		if record.has("clip") or not (String(record["kind"]) in ["position", "decision"]):
			continue
		if now - float(record["t"]) >= settle:
			record["clip"] = clip_for(record)
