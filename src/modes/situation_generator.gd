class_name SituationGenerator
extends RefCounted
## Builds the starting instant of a situation (data/situations.json) from the
## real game, never from fixed coordinates:
## 1. the ball is put in a zone drawn at random for this seed;
## 2. the ten players take the place the team AI gives them for that ball
##    (TacticalEngine.anchor), with a little random variation;
## 3. the carrier, the pressure and the child's starting spot are set from the
##    situation's rule (hidden behind an opponent, left up front after losing
##    the ball, on the wrong side of his man...);
## 4. the team brains are told whether the ball was just won or lost.
## Then the simulation plays on by itself: the same situation is different for
## every seed, and evolves with what the child and the nine others do.

const PATH := "res://data/situations.json"

var data: Dictionary = {}
var difficulty: Difficulty


func _init(levels: Difficulty = null) -> void:
	difficulty = levels if levels != null else Difficulty.load_default()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("SituationGenerator: cannot read %s" % PATH)


## The rule of situation `id`, or {}.
func spec(id: String) -> Dictionary:
	for entry: Dictionary in data.get("situations", []):
		if String(entry["id"]) == id:
			return entry
	return {}


## Situation ids playable by a child in `role`.
func ids_for_role(role: String) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in data.get("situations", []):
		if role in (entry["roles"] as Array):
			out.append(String(entry["id"]))
	return out


## A number from data/situations.json > placement.
func place(key: String) -> float:
	return float(data["placement"][key])


## The starting instant of situation `id` for this seed, child role and level:
## {id, spec, seed, role, level, duration, snapshot}.
func generate(id: String, seed: int, role: String, level_index: int) -> Dictionary:
	var rule := spec(id)
	if rule.is_empty():
		push_error("SituationGenerator: unknown situation %s" % id)
		return {}
	var m := MatchManager.new()
	m.setup(seed, role, difficulty.sim_config(level_index))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%s" % [id, seed, role])
	var state := m.state
	var engine := m.engine
	var level := difficulty.level(level_index)
	state.restart = {}
	state.pending_pass = {}
	state.pending_shot = {}
	state.clock = 30.0
	var child := m.human()
	var carrier_rule: Dictionary = rule["carrier"]
	var carrier_team := int(carrier_rule["team"])
	var attack_team := carrier_team if carrier_team >= 0 else 0
	var sign := state.attack_sign(attack_team)

	# 1. The ball, in the zone of this situation (left or right at random).
	var progress := rng.randf_range(float(rule["progress"][0]), float(rule["progress"][1]))
	var lateral := rng.randf_range(float(rule["lateral"][0]), float(rule["lateral"][1]))
	if rng.randf() < 0.5:
		lateral = -lateral
	var ball := Vector2(sign * (-m.cfg.half_length + progress * m.cfg.length), lateral * m.cfg.half_width * 0.85)
	var play := String(rule.get("combination", ""))
	var plays: Dictionary = m.cfg.tuning.team_play.plays
	var flank := 1.0 if ball.y >= 0.0 else -1.0
	if play == "trap":
		ball.y = flank * (m.cfg.half_width - float(plays.trap.edge) * 0.5)
	elif play in ["switch_play", "overlap"]:
		ball.y = flank * (float(plays[play].width) + 1.0)
	state.ball.place(ball)
	state.possession_team = attack_team

	# 2. Everybody where the team AI puts them for that ball.
	var jitter := place("jitter")
	for p in state.players:
		var phase := "attack" if p.team == attack_team else "defend"
		var spot := engine.anchor(p, phase)
		if not p.is_keeper:
			spot += Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))
		else:
			spot = m.ai.keeper_target(p).get("point", spot)
		p.pos = engine.clamp_to_pitch(spot, 0.8)
		p.vel = Vector2.ZERO
		p.facing = Vector2(state.attack_sign(p.team), 0.0)
		p.job = "shape"

	# 3. The carrier and the pressure on him.
	var carrier := _pick_carrier(state, carrier_rule, child)
	if carrier != null:
		carrier.pos = engine.clamp_to_pitch(ball - Vector2(sign * 0.45, 0.0), 0.6)
		carrier.facing = Vector2(sign, 0.0)
		state.ball.place(carrier.pos + carrier.facing * m.cfg.t("hold_distance"))
		state.carrier_id = carrier.id
		state.last_touch_team = carrier.team
		state.last_touch_id = carrier.id
		carrier.job = "carry"
		var presser := _nearest(state.outfield(1 - carrier.team), carrier.pos, child if carrier.team == child.team else null)
		if presser != null:
			var gap := 3.0 * float(level["pressure"]) * place("pressure_scale")
			if rule.get("pressure", false):
				gap = 1.9 * float(level["pressure"])
			presser.pos = engine.clamp_to_pitch(carrier.pos + Vector2(sign, 0.0).rotated(rng.randf_range(-0.6, 0.6)) * gap, 0.6)
			presser.facing = (carrier.pos - presser.pos).normalized()
	_place_child(m, rule, child, carrier, rng)

	# 4. Was the ball just won or just lost?
	for brain in m.brains:
		brain._last_possession = attack_team
		brain.won_ball_at = -100.0
		brain.lost_ball_at = -100.0
	match String(rule["possession"]):
		"won":
			m.brains[attack_team].won_ball_at = state.clock - 0.3
			m.brains[1 - attack_team].lost_ball_at = state.clock - 0.3
			_set_moving(state, 1 - attack_team, place("moving_speed"))
		"lost":
			m.brains[attack_team].won_ball_at = state.clock - 0.3
			m.brains[1 - attack_team].lost_ball_at = state.clock - 0.3
			_set_moving(state, 1 - attack_team, place("moving_speed"))
	if play == "third" and carrier != null:
		var pivot := _nearest(state.outfield(child.team), ball, carrier)
		if pivot != null and pivot != child:
			pivot.pos = engine.clamp_to_pitch(ball + Vector2(4.0, -flank * 3.0), 0.8)
	elif play == "wall" and carrier != null:
		carrier.facing = carrier.pos.direction_to(child.pos)
		carrier.scanned_until = state.clock + float(m.cfg.tuning.team_play.scan_seconds)
	if play in ["overlap", "double_run"]:
		var attack := m.brains[child.team]
		attack.runner_id = child.id
		attack.runner_until = state.clock + float(plays[play].duration)
		if play == "overlap":
			var offset := Vector2(-sign * float(plays.overlap.start_depth), flank * float(plays.overlap.outside))
			child.pos = engine.clamp_to_pitch(carrier.pos + offset, 0.8)
		child.begin_run(play, carrier, carrier.pos, state.clock)
	elif play == "press_pair":
		m.brains[child.team].presser_id = child.id
	m._separate()
	for brain in m.brains:
		brain.assign()
	for p in state.players:
		p.target = p.pos
		p.think_timer = rng.randf_range(0.0, 0.15)
	m._assign_timer = m.cfg.t("assign_interval")
	m.controller.restore({"move": Vector2.ZERO, "active": true, "pass": null, "shoot": false, "tackle": false})
	return {"id": id, "spec": rule, "seed": seed, "role": role, "level": level_index,
		"duration": float(rule["duration"]) + float(level["duration_bonus"]),
		"snapshot": MatchSnapshot.capture(m)}


func _pick_carrier(state: MatchState, carrier_rule: Dictionary, child: SimPlayer) -> SimPlayer:
	var team := int(carrier_rule["team"])
	if team < 0:
		return null
	for role: String in carrier_rule["roles"]:
		if role == "child":
			return child
		for p in state.team_players(team):
			if p.role == role and p.id != child.id:
				return p
	for p in state.outfield(team):
		if p.id != child.id:
			return p
	return null


func _nearest(list: Array[SimPlayer], point: Vector2, skip: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	for p in list:
		if skip != null and p.id == skip.id:
			continue
		if best == null or p.pos.distance_to(point) < best.pos.distance_to(point):
			best = p
	return best


## Two teammates of the child take the presser's and the cover's places.
func _others_press_and_cover(state: MatchState, carrier: SimPlayer, child: SimPlayer) -> void:
	if carrier == null:
		return
	var goal := state.own_goal(child.team)
	var toward_goal := (goal - carrier.pos).normalized()
	var spots := [carrier.pos + toward_goal * 1.4, carrier.pos + toward_goal * place("cover_gap")]
	var used: Array[int] = [child.id]
	for spot: Vector2 in spots:
		var best: SimPlayer = null
		for p in state.outfield(child.team):
			if p.id in used:
				continue
			if best == null or p.pos.distance_to(spot) < best.pos.distance_to(spot):
				best = p
		if best != null:
			best.pos = spot
			used.append(best.id)


## The opponent (not the carrier) farthest from the ball: the one left to mark.
func _farthest_from_ball(state: MatchState, child_team: int, carrier: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	for o in state.outfield(1 - child_team):
		if carrier != null and o.id == carrier.id:
			continue
		if best == null or o.pos.distance_to(state.ball.pos) > best.pos.distance_to(state.ball.pos):
			best = o
	return best


## Players of `team` running forward (they were attacking a moment ago).
func _set_moving(state: MatchState, team: int, speed: float) -> void:
	for p in state.outfield(team):
		if p.id != state.carrier_id:
			p.vel = Vector2(state.attack_sign(team) * speed, 0.0)
			p.facing = p.vel.normalized()


func _place_child(m: MatchManager, rule: Dictionary, child: SimPlayer, carrier: SimPlayer, rng: RandomNumberGenerator) -> void:
	var state := m.state
	var engine := m.engine
	var own := state.attack_sign(child.team)
	var ball := state.ball.pos
	var spot := child.pos
	match String(rule["child_start"]):
		"hidden":
			# Behind the opponent nearest to his place, as seen from the carrier.
			var o := _nearest(state.outfield(1 - child.team), child.pos, carrier)
			if o != null and carrier != null:
				spot = o.pos + (o.pos - carrier.pos).normalized() * place("hidden_gap")
		"near_carrier":
			if carrier != null:
				var side := Vector2(0.0, -signf(carrier.pos.y) if absf(carrier.pos.y) > 0.5 else 1.0)
				spot = carrier.pos + side * place("near_carrier") + Vector2(own * 0.5, 0.0)
		"crowd":
			# In the same zone as another teammate.
			var mate: SimPlayer = null
			for p in state.outfield(child.team):
				if p.id != child.id and (carrier == null or p.id != carrier.id):
					if mate == null or p.pos.distance_to(ball) < mate.pos.distance_to(ball):
						mate = p
			if mate != null:
				spot = mate.pos + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * place("crowd_gap")
		"far":
			if carrier != null:
				var away := Vector2(-own * 0.55, -signf(carrier.pos.y) if absf(carrier.pos.y) > 0.5 else 1.0).normalized()
				spot = carrier.pos + away * place("far_distance")
		"forward":
			spot = Vector2(own * (-m.cfg.half_length + place("forward_progress") * m.cfg.length), child.pos.y)
		"deep":
			spot = ball - Vector2(own * place("deep_behind"), rng.randf_range(-3.0, 3.0))
		"flat":
			# Level with the opponents' last defender: not running behind him.
			var deepest := -INF
			for o in state.outfield(1 - child.team):
				deepest = maxf(deepest, o.pos.x * own)
			spot = Vector2(own * (deepest - 0.6), child.pos.y)
		"wrong_side":
			# Two teammates press and cover: the child has a man to mark, and stands
			# on the wrong side of him (further from our goal than his man).
			_others_press_and_cover(state, carrier, child)
			var man := _farthest_from_ball(state, child.team, carrier)
			if man != null:
				var goal := state.own_goal(child.team)
				spot = man.pos + (man.pos - goal).normalized() * place("wrong_side_gap")
		"ball_watch":
			# Watching the ball: drawn toward it while two teammates already press
			# and cover, his man left alone.
			_others_press_and_cover(state, carrier, child)
			spot = child.pos.lerp(ball, 0.6)
			if carrier != null and spot.distance_to(carrier.pos) < 5.0:
				spot = carrier.pos + (spot - carrier.pos).normalized() * 5.0
		"nearest_far":
			if carrier != null:
				var goal := state.own_goal(child.team)
				spot = carrier.pos + (goal - carrier.pos).normalized().rotated(rng.randf_range(-0.5, 0.5)) * 7.0
				for p in state.outfield(child.team):
					if p.id != child.id and p.pos.distance_to(carrier.pos) < 9.0:
						p.pos = carrier.pos + (p.pos - carrier.pos).normalized() * 9.0
		"double_press":
			if carrier != null:
				var goal := state.own_goal(child.team)
				var mate := _nearest(state.outfield(child.team), carrier.pos, child)
				if mate != null:
					mate.pos = carrier.pos + (goal - carrier.pos).normalized() * 1.4
				spot = carrier.pos + Vector2(own * 1.7, signf(carrier.pos.y) * 0.4)
		"loose_near":
			var dir := Vector2(1.0, 0.0).rotated(rng.randf_range(-PI, PI))
			spot = ball + dir * place("loose_child")
			var o := _nearest(state.outfield(1 - child.team), ball, null)
			if o != null:
				o.pos = engine.clamp_to_pitch(ball - dir.rotated(rng.randf_range(-0.7, 0.7)) * place("loose_opponent"), 0.8)
			state.carrier_id = -1
			state.ball.vel = dir.orthogonal() * place("loose_speed") * (1.0 if rng.randf() < 0.5 else -1.0)
		"keeper_off":
			var goal := state.own_goal(child.team)
			spot = goal + Vector2(own * 1.2, -signf(ball.y if absf(ball.y) > 0.5 else 1.0) * place("keeper_off"))
		"carrier", "anchor":
			pass
	if child.id != state.carrier_id:
		child.pos = engine.clamp_to_pitch(spot, 0.8)
		child.facing = (ball - child.pos).normalized() if child.pos.distance_to(ball) > 0.1 else child.facing
