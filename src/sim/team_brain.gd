class_name TeamBrain
extends RefCounted
## Gives every player of one team a job, so the team acts together instead of
## everyone chasing the ball:
## - with the ball: one carrier, at most one depth runner, the others support;
## - without it: ONE presser, one cover behind him, the others mark or hold zone;
## - loose ball: ONE chaser (the fastest to the ball's path), the others keep shape.
## The child's player gets a job too: it is the "recommended job" the analyzers
## compare him with.

var team := 0
var state: MatchState
var engine: TacticalEngine
var cfg: SimConfig
## attack, defend, transition_attack, transition_defend, loose.
var phase := "loose"
var presser_id := -1
var runner_id := -1
var runner_until := 0.0
var won_ball_at := -100.0
var lost_ball_at := -100.0
var _last_possession := -1


func _init(team_index: int, match_state: MatchState, tactical: TacticalEngine) -> void:
	team = team_index
	state = match_state
	engine = tactical
	cfg = match_state.cfg


## Recomputes the phase and every player's job.
func assign() -> void:
	var carrier := state.carrier()
	_update_phase(carrier)
	var keeper := state.keeper(team)
	var mates := state.outfield(team)
	if keeper != null:
		keeper.job = "keeper"
		keeper.mark_id = -1
	if not state.restart.is_empty():
		_assign_restart(mates)
		return
	if carrier != null and carrier.team == team:
		_assign_attack(carrier, mates)
	elif carrier != null:
		_assign_defence(carrier, mates)
	else:
		_assign_loose(mates, keeper)


## Shape phase name for anchors: "attack" or "defend".
func shape_phase() -> String:
	return "attack" if state.possession_team == team else "defend"


func _update_phase(carrier: SimPlayer) -> void:
	var owner := state.possession_team
	if owner != _last_possession:
		if owner == team:
			won_ball_at = state.clock
		elif _last_possession == team:
			lost_ball_at = state.clock
		_last_possession = owner
	var window := cfg.t("transition_window")
	if carrier == null:
		phase = "loose"
	elif carrier.team == team:
		phase = "transition_attack" if state.clock - won_ball_at < window else "attack"
	else:
		phase = "transition_defend" if state.clock - lost_ball_at < window else "defend"


func _assign_attack(carrier: SimPlayer, mates: Array[SimPlayer]) -> void:
	presser_id = -1
	carrier.job = "carry"
	carrier.mark_id = -1
	if runner_id >= 0 and (state.clock > runner_until or runner_id == carrier.id):
		runner_id = -1
	if runner_id < 0:
		var best_gain := cfg.t("run_margin")
		for m in mates:
			if m.id == carrier.id or m.role == "DEF":
				continue
			var run := engine.run_point(m, carrier.pos)
			if run.is_empty():
				continue
			var stay := engine.support_value(m, m.pos, carrier.pos, engine.anchor(m, "attack"))
			var gain: float = run["score"] - stay["score"]
			if gain > best_gain:
				best_gain = gain
				runner_id = m.id
		if runner_id >= 0:
			runner_until = state.clock + cfg.t("run_duration")
	for m in mates:
		if m.id == carrier.id:
			continue
		m.mark_id = -1
		m.job = "run" if m.id == runner_id else "support"
		if not m.traits.is_empty() and m.job == "run" and (m.run_kind == "" or state.clock - m.run_start > cfg.t("run_duration")):
			var plays: Dictionary = cfg.tuning.team_play.plays
			m.run_kind = "overlap" if absf(carrier.pos.y) >= float(plays.overlap.width) and m.pos.y * carrier.pos.y >= 0 else "double_run"
			m.run_start = state.clock
			m.run_origin = m.pos


func _assign_defence(carrier: SimPlayer, mates: Array[SimPlayer]) -> void:
	runner_id = -1
	var goal := state.own_goal(team)
	var goal_side := carrier.pos + (goal - carrier.pos).normalized() * cfg.t("press_distance")
	var ordered := mates.duplicate()
	ordered.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return engine.time_to_reach(a, goal_side) < engine.time_to_reach(b, goal_side))
	if ordered.is_empty():
		return
	var presser: SimPlayer = ordered[0]
	var current := state.player(presser_id)
	if current != null and current.team == team and not current.is_keeper and current != presser:
		if engine.time_to_reach(current, goal_side) - engine.time_to_reach(presser, goal_side) < cfg.t("press_switch_margin"):
			presser = current
	presser_id = presser.id
	presser.job = "press"
	presser.mark_id = carrier.id
	var rest: Array[SimPlayer] = []
	for m in ordered:
		if m != presser:
			rest.append(m)
	if rest.is_empty():
		return
	# Cover: the one closest to the spot behind the presser.
	var cover_spot := carrier.pos + (goal - carrier.pos).normalized() * cfg.t("cover_distance")
	rest.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return a.pos.distance_to(cover_spot) < b.pos.distance_to(cover_spot))
	var cover: SimPlayer = rest[0]
	cover.job = "cover"
	cover.mark_id = -1
	if not cover.traits.is_empty():
		var plays: Dictionary = cfg.tuning.team_play.plays
		var kind := "trap" if absf(carrier.pos.y) >= cfg.half_width - float(plays.trap.edge) else "press_pair"
		var rule: Dictionary = plays[kind]
		if presser.pos.distance_to(carrier.pos) < cfg.t("tackle_range") and cover.pos.distance_to(carrier.pos) < float(rule.range) and state.clock - carrier.press_logged > float(plays.press_pair.trigger):
			carrier.press_logged = state.clock
			state.log_event("combination", team, presser.id, {"kind": kind, "participants": [presser.id, cover.id]})
	rest.remove_at(0)
	# Markers: the most dangerous free opponents first (closest to our goal).
	var threats: Array[SimPlayer] = []
	for o in state.outfield(1 - team):
		if o.id != carrier.id:
			threats.append(o)
	threats.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return a.pos.distance_to(goal) < b.pos.distance_to(goal))
	for o in threats:
		if rest.is_empty():
			break
		var nearest: SimPlayer = rest[0]
		for m in rest:
			if m.pos.distance_to(o.pos) < nearest.pos.distance_to(o.pos):
				nearest = m
		nearest.job = "mark"
		nearest.mark_id = o.id
		rest.erase(nearest)
	for m in rest:
		m.job = "shape"
		m.mark_id = -1


func _assign_loose(mates: Array[SimPlayer], keeper: SimPlayer) -> void:
	presser_id = -1
	var candidates: Array[SimPlayer] = mates.duplicate()
	if keeper != null and state.in_own_area(team, state.ball.pos):
		candidates.append(keeper)
	var chaser: SimPlayer = null
	var best_time := INF
	var target_id: int = int(state.pending_pass.get("target_id", -1)) if state.pending_pass.get("team", -1) == team else -1
	for m in candidates:
		var time: float = engine.intercept(m)["time"]
		if m.id == target_id:
			time -= 0.4
		if time < best_time:
			best_time = time
			chaser = m
	var others_phase := shape_phase()
	for m in mates:
		m.mark_id = -1
		if m == chaser:
			m.job = "receive" if m.id == target_id else "chase"
		else:
			m.job = "support" if others_phase == "attack" else "shape"
	if chaser != null and chaser.is_keeper:
		chaser.job = "chase"


func _assign_restart(mates: Array[SimPlayer]) -> void:
	presser_id = -1
	runner_id = -1
	var taker_id: int = state.restart.get("taker", -1)
	for m in mates:
		m.mark_id = -1
		m.job = "take" if m.id == taker_id else "shape"
	var keeper := state.keeper(team)
	if keeper != null and keeper.id == taker_id:
		keeper.job = "take"
