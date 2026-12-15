class_name TeammateCalls
extends RefCounted
## What the child's teammates shout, decided from the match events (view
## side only: nothing here changes the simulation). Each call is
## {t, type: "call", call, pitch}: queued with the other sounds, it plays
## when the view reaches `t`. One call at a time (`call_gap`), some with
## their own cooldown, so the pitch is not a crowd of voices.

var tuning: Dictionary
## Calls decided, oldest first (tests read it).
var made: Array[Dictionary] = []

var _last_t := -INF
var _last_of := {}
var _child_pass_to := -1


func _init(audio_tuning: Dictionary = {}) -> void:
	tuning = audio_tuning if not audio_tuning.is_empty() else GameData.read("audio.json")


## The calls one event brings (often none). `child_id` -1: no child playing.
func react(e: Dictionary, state: MatchState, child_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var child := state.player(child_id) if child_id >= 0 else null
	if child == null:
		return out
	var t := float(e.get("t", state.clock))
	var who := int(e.get("player", -1))
	match String(e.get("type", "")):
		"depth_run":
			# A teammate starts a run: he asks for the ball.
			if int(e["team"]) == child.team and who != child_id:
				var key := "ici"
				if state.carrier_id == child_id:
					key = "devant" if String(e.get("kind", "")) == "depth" else "seul"
				_add(out, key, t, who)
		"pass":
			_child_pass_to = int(e.get("to", -1)) if who == child_id else -1
		"control":
			if who == child_id:
				_on_child_ball(out, child, state, t)
			elif who == _child_pass_to and _child_pass_to >= 0:
				_add(out, "bravo", t + 0.2, who)
			_child_pass_to = -1
		"goal":
			var mate := _nearest_mate(child, state)
			if int(e["team"]) == child.team:
				_add(out, "ouais", t + 0.4, mate)
			else:
				_add(out, "pas_grave", t + 1.6, mate)
		"restart":
			if String(e.get("kind", "")) == "kickoff" and int(e["team"]) == child.team:
				_add(out, "allez", t + 0.3, _nearest_mate(child, state))
	return out


## The child just got the ball: shoot when close, or watch out behind.
func _on_child_ball(out: Array[Dictionary], child: SimPlayer, state: MatchState, t: float) -> void:
	var mate := _nearest_mate(child, state)
	if child.pos.distance_to(state.opp_goal(child.team)) < float(tuning.get("shoot_call_range", 11.0)):
		_add(out, "tire", t + 0.15, mate)
		return
	for p in state.players:
		if p.team == child.team:
			continue
		var to := p.pos - child.pos
		if to.length() < 2.5 and child.facing.dot(to.normalized()) < -0.3:
			_add(out, "derriere", t + 0.1, mate)
			return


func _nearest_mate(child: SimPlayer, state: MatchState) -> int:
	var best := -1
	var best_d := INF
	for p in state.players:
		if p.team == child.team and p.id != child.id and p.role != "GK":
			var d := p.pos.distance_to(child.pos)
			if d < best_d:
				best_d = d
				best = p.id
	return best


func _add(out: Array[Dictionary], key: String, t: float, speaker: int) -> void:
	if speaker < 0 or t - _last_t < float(tuning["call_gap"]):
		return
	var cooldown := float(tuning["call_cooldown"].get(key, 0.0))
	if t - float(_last_of.get(key, -INF)) < cooldown:
		return
	_last_t = t
	_last_of[key] = t
	var pitches: Array = tuning["call_pitches"]
	var call := {"t": t, "type": "call", "call": key, "pitch": float(pitches[speaker % pitches.size()])}
	out.append(call)
	made.append(call)
