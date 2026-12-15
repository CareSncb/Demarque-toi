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


# A scheduled restart is not a turnover. Start with a settled shape.
func begin_kickoff(owner: int) -> void:
	presser_id = -1
	runner_id = -1
	won_ball_at = -100.0
	lost_ball_at = -100.0
	_last_possession = owner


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
	if carrier.has_gloves_on_ball:
		# Three options underneath the forward, with no stale runs from the save.
		runner_id = -1
		for mate in mates:
			mate.job = "support"
			mate.run_kind = ""
			mate.mark_id = -1
		return
	if engine.wide_attack(carrier.pos, team) and not carrier.is_keeper:
		# The striker attacks the near post, the opposite winger the far post.
		runner_id = -1
		var far_role := "RIGHT" if carrier.pos.y < 0.0 else "LEFT"
		for mate in mates:
			if mate == carrier:
				continue
			mate.run_kind = ""
			mate.mark_id = -1
			mate.job = "support"
			if mate.role == far_role or (carrier.role == far_role and mate.role == "FWD"):
				mate.job = "run"
				runner_id = mate.id
				runner_until = state.clock + cfg.t("assign_interval")
		return
	var previous := state.player(runner_id)
	if previous != null and previous.run_kind != "" and previous.run_pivot != carrier.id:
		previous.run_kind = ""
		runner_id = -1
	if runner_id >= 0 and (state.clock > runner_until or runner_id == carrier.id):
		previous.run_kind = ""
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
			var runner := state.player(runner_id)
			var chosen := engine.run_point(runner, carrier.pos)
			if not chosen.is_empty():
				runner.run_lane = chosen.point.y
				runner.run_lane_until = runner_until
				state.log_event("depth_run", team, runner.id, {"kind": chosen.kind})
	for m in mates:
		if m.id == carrier.id:
			continue
		m.mark_id = -1
		m.job = "run" if m.id == runner_id else "support"


## Start moving while the first pass travels. Keep one runner on a fixed route.
func _prepare_run(pivot: SimPlayer, mates: Array[SimPlayer], base: Vector2) -> void:
	if pivot == null or pivot.is_keeper or pivot.traits.is_empty():
		return
	var current := state.player(runner_id)
	if current != null and current.run_kind != "" and state.clock < runner_until and (current == pivot or current.run_pivot == pivot.id):
		return
	var plays: Dictionary = cfg.tuning.team_play.plays
	var chosen: SimPlayer = null
	var kind := ""
	var best := INF
	var forward := state.attack_sign(team)
	if base.x * forward > cfg.half_length - float(plays.overlap.forward):
		return
	for mate in mates:
		if mate == pivot:
			continue
		var gap := mate.pos.distance_to(base)
		var ahead := (mate.pos.x - base.x) * forward
		var wing := absf(base.y) >= float(plays.overlap.width) and absf(base.y) + float(plays.overlap.outside) < cfg.half_width - 0.8
		if wing and mate.pos.y * base.y > 0.0 and ahead <= 0.0 and ahead >= -float(plays.overlap.start_depth) and gap <= float(plays.overlap.max_gap):
			chosen = mate
			kind = "overlap"
			break
		if mate.role != "DEF" and gap < best and gap <= float(plays.double_run.max_gap) and ahead >= 0.0 and mate.pos.x * forward + float(plays.double_run.forward) < cfg.half_length:
			chosen = mate
			kind = "double_run"
			best = gap
	if chosen == null:
		return
	if current != null and current != chosen:
		current.run_kind = ""
	chosen.begin_run(kind, pivot, base, state.clock)
	state.log_event("run_started", team, chosen.id, {"kind": kind, "pivot": pivot.id})
	runner_id = chosen.id
	runner_until = state.clock + float(plays[kind].duration)


func _assign_defence(carrier: SimPlayer, mates: Array[SimPlayer]) -> void:
	for m in mates:
		m.run_kind = ""
	runner_id = -1
	var goal := state.own_goal(team)
	var goal_side := engine.pressure_point(carrier, team)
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
	var keep := cfg.t("mark_keep_margin")
	for o in threats:
		if rest.is_empty():
			break
		var nearest: SimPlayer = rest[0]
		for m in rest:
			if m.pos.distance_to(o.pos) < nearest.pos.distance_to(o.pos):
				nearest = m
		# Stay with the same man: switch only if another mate is clearly closer.
		for m in rest:
			if m.mark_id == o.id and m.pos.distance_to(o.pos) < nearest.pos.distance_to(o.pos) + keep:
				nearest = m
		nearest.job = "mark"
		nearest.mark_id = o.id
		rest.erase(nearest)
	for m in rest:
		m.job = "shape"
		m.mark_id = -1


# Read the flight, never the opposing controller's intended recipient.
# One chaser attacks the ball. Keep one spare and pair up to two markers
# with the most dangerous runs. Reassign only if the total route improves.
func _guard_pass(mates: Array[SimPlayer], chaser: SimPlayer) -> void:
	var goal := state.own_goal(team)
	var lane: Vector2 = engine.intercept(chaser)["point"]
	var threats: Array[SimPlayer] = []
	for opponent in state.outfield(1 - team):
		var read := engine.defensive_read(opponent)
		if read.distance_to(goal) > cfg.t("pass_guard_depth"):
			continue
		if read.distance_to(lane) < cfg.t("pass_guard_lane"):
			continue
		threats.append(opponent)
	# Compare the possible pairs together so a marker does not cross the
	# whole box and abandon a nearby runner for a marginally closer threat.
	var routes: Array[Dictionary] = []
	for mate in mates:
		if mate == chaser:
			continue
		for opponent in threats:
			routes.append({"mate": mate, "rival": opponent, "cost": _guard_cost(mate, opponent)})
	var marks := {}
	var best := INF
	var pair := threats.size() >= 2 and mates.size() - int(not chaser.is_keeper) >= 3
	for i in routes.size():
		var a := routes[i]
		if not pair:
			if a.cost < best:
				best = a.cost
				marks = {a.mate.id: a.rival.id}
			continue
		for j in range(i + 1, routes.size()):
			var b := routes[j]
			if a.mate == b.mate or a.rival == b.rival:
				continue
			var total: float = a.cost + b.cost
			if total < best:
				best = total
				marks = {a.mate.id: a.rival.id, b.mate.id: b.rival.id}
	for mate in mates:
		mate.mark_id = marks.get(mate.id, -1)
		mate.job = "chase" if mate == chaser else "shape"
		if mate.mark_id >= 0:
			mate.job = "mark"
	if chaser.is_keeper:
		chaser.job = "chase"


func _guard_cost(mate: SimPlayer, opponent: SimPlayer) -> float:
	var read := engine.defensive_read(opponent)
	var goal_side := read + read.direction_to(state.own_goal(team)) * cfg.t("mark_distance")
	var continuity := cfg.t("pass_guard_switch_cost") if mate.mark_id == opponent.id else 0.0
	return mate.pos.distance_to(goal_side) + read.distance_to(state.own_goal(team)) * cfg.t("pass_guard_goal_weight") - continuity


func _assign_loose(mates: Array[SimPlayer], keeper: SimPlayer) -> void:
	presser_id = -1
	var candidates: Array[SimPlayer] = mates.duplicate()
	if keeper != null and state.pending_shot.is_empty() and state.in_own_area(team, state.ball.pos):
		candidates.append(keeper)
	var chaser: SimPlayer = null
	var best_time := INF
	var target_id: int = int(state.pending_pass.get("target_id", -1)) if state.pending_pass.get("team", -1) == team else -1
	if target_id >= 0 and state.clock - float(state.pending_pass.time) <= cfg.t("assign_interval"):
		_prepare_run(state.player(target_id), mates, state.pending_pass.point)
	for m in candidates:
		var time: float = engine.intercept(m)["time"]
		if m.id == target_id:
			time -= 0.4
		if time < best_time:
			best_time = time
			chaser = m
	var intended := state.player(target_id)
	if intended != null and engine.guides_pass(intended) and state.clock - float(state.pending_pass.time) < float(cfg.tuning.child_pass.prediction_seconds):
		chaser = intended
	if chaser != null and state.pending_pass.get("team", -1) == 1 - team and state.ball.speed() >= cfg.t("pass_guard_min_speed"):
		_guard_pass(mates, chaser)
		return
	var others_phase := shape_phase()
	for m in mates:
		m.mark_id = -1
		if m == chaser:
			m.job = "receive" if m.id == target_id else "chase"
		elif m.id == runner_id and m.run_kind != "" and m.run_pivot == target_id and state.clock < runner_until:
			m.job = "run"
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
