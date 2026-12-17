class_name BallActions
extends RefCounted
## The touches a player can make on the ball: pass, shot, dribble touch,
## standing tackle. Shared by the AI and the child's controller so both obey
## the same physics and the same error model.

var state: MatchState
var cfg: SimConfig
var engine: TacticalEngine
## Body contacts (set by MatchManager): fouls and balance after a tackle.
var duels: DuelPhysics
var moves: DribbleMoves


func _init(match_state: MatchState, tactical: TacticalEngine) -> void:
	state = match_state
	cfg = match_state.cfg
	engine = tactical


## True when `p` is close enough to strike the ball.
func can_kick(p: SimPlayer) -> bool:
	return p.kick_cooldown <= 0.0 and p.pos.distance_to(state.ball.pos) <= cfg.t("kick_reach") \
		and state.ball.height < 0.6


## Angular error of a strike: worse with low skill and with pressure.
func _strike_error(p: SimPlayer, base: float) -> float:
	var pressure := engine.pressure_on(p)
	return state.rng.randfn(0.0, base * (1.5 - p.skill) * (1.0 + pressure))


## Passes to `receiver`, leading him if he runs. Returns false if not possible.
func pass_to(p: SimPlayer, receiver: SimPlayer) -> bool:
	if not can_kick(p):
		return false
	var plan := delivery(p, receiver)
	_send(p, plan.aim, plan.speed, receiver.id, plan.guided)
	return true


# Evaluate the same lead that will actually be played, including a child's stick.
func delivery(p: SimPlayer, receiver: SimPlayer) -> Dictionary:
	if not p.is_human and engine.guides_pass(receiver):
		var guided := engine.child_pass_plan(receiver)
		guided["guided"] = true
		return guided
	var lead := receiver.pos
	var speed := engine.pass_speed_for(p.pos.distance_to(lead))
	for _i in 2:
		var travel := p.pos.distance_to(lead) / speed
		var projected := receiver.lead_on_route(state, travel) if receiver.run_ready(p, state) else receiver.pos + receiver.vel * travel
		lead = engine.clamp_to_pitch(projected, 0.5)
		speed = engine.pass_speed_for(p.pos.distance_to(lead))
	return {"aim": lead, "speed": speed, "guided": false, "reachable": true}


## Passes into the space at `point` (no named receiver).
func pass_to_point(p: SimPlayer, point: Vector2) -> bool:
	if not can_kick(p):
		return false
	_send(p, point, engine.pass_speed_for(p.pos.distance_to(point)), -1)
	return true


func clear_wide(p: SimPlayer, point: Vector2) -> void:
	if p.has_gloves_on_ball and can_kick(p):
		_send(p, point, cfg.t("pass_speed_max"), -1, false, true)


func _send(p: SimPlayer, point: Vector2, speed: float, receiver_id: int, guided := false, clearance := false) -> void:
	var dist := p.pos.distance_to(point)
	var by_hand := not clearance and p.has_gloves_on_ball and dist <= cfg.t("keeper_roll_range")
	var crossing := receiver_id >= 0 and not p.is_keeper and engine.is_cross(p.pos, point, p.team)
	var lift := 0.0
	if crossing and not guided:
		speed = maxf(speed, cfg.t("cross_speed"))
	var lane := engine.lane_safety(p.pos, point, p.team, speed)
	if crossing:
		# A driven cross should descend towards the boot as the receiver arrives.
		var travel := state.ball.pos.distance_to(point) / speed
		lift = minf(cfg.t("chip_lift"), cfg.t("cross_height") / maxf(0.1, travel) + 0.5 * cfg.t("gravity") * travel)
	elif clearance:
		lift = cfg.t("keeper_clear_lift")
	elif not by_hand and not guided and dist > cfg.t("chip_distance") and lane < 0.4:
		lift = cfg.t("chip_lift")
		speed *= 0.85
	var spread := cfg.t("pass_error")
	if not guided and not p.traits.is_empty() and not p.is_human:
		var book: Dictionary = cfg.tuning.team_play
		spread = float(book.pass_error[cfg.tuning.ai_level]) / float(p.traits.accuracy)
		if p.facing.cross(point - p.pos) * float(p.traits.foot) < 0:
			spread *= 1.1
		speed *= 1.0 + state.rng.randf_range(0.0, spread)
		if receiver_id >= 0:
			state.player(receiver_id).scanned_until = state.clock + float(book.scan_seconds)
	var dir: Vector2
	var requested := false
	if guided:
		# Angular noise grows with range. Limit the lateral error in metres instead.
		var rules: Dictionary = cfg.tuning.child_pass
		var axis := state.ball.pos.direction_to(point)
		var cap := float(rules.max_error_m)
		var miss := clampf(_strike_error(p, float(rules.aim_sigma_m)), -cap, cap)
		dir = state.ball.pos.direction_to(point + axis.orthogonal() * miss)
		requested = state.player(receiver_id).call_until > state.clock
		state.player(receiver_id).call_until = -1.0
	else:
		dir = (point - p.pos).normalized().rotated(_strike_error(p, spread))
	p.facing = dir
	state.ball.kick(dir, speed, lift)
	_after_strike(p)
	state.pending_pass = {"from": p.id, "team": p.team, "target_id": receiver_id,
		"time": state.clock, "point": point}
	if crossing:
		state.pending_pass["cross"] = true
		state.log_event("cross", p.team, p.id, {"to": receiver_id})
	if requested:
		state.pending_pass["requested"] = true
	state.pending_shot = {}
	p.set_action("roll_out" if by_hand else "pass", state.clock)
	state.log_event("pass", p.team, p.id, {"to": receiver_id, "x": point.x, "y": point.y,
		"lane": snappedf(lane, 0.01)})


## Curl (rad/s) of a shot from `origin` to `aim`: from a wide angle toward
## the far side, a skilled player may bend it (chance `curl_chance` x skill,
## drawn with `roll`). Sign chosen so the ball starts outside the target and
## turns back in. 0 for a straight shot.
func curl_for(origin: Vector2, aim: Vector2, speed: float, skill: float, roll: float) -> float:
	if absf(origin.y) < cfg.t("curl_min_width") or absf(aim.y) < 0.3 or signf(aim.y) == signf(origin.y):
		return 0.0
	if roll > cfg.t("curl_chance") * skill:
		return 0.0
	var dir := origin.direction_to(aim)
	var amount := cfg.t("curl_amount")
	var half := amount * origin.distance_to(aim) / speed * 0.5
	for sign: float in [1.0, -1.0]:
		var start := dir.rotated(-sign * half)
		if signf(start.y - dir.y) == signf(aim.y):
			return sign * amount
	return 0.0


## Shoots at `aim` (a point on the goal line).
func shoot(p: SimPlayer, aim: Vector2, first_time := false) -> bool:
	if not can_kick(p):
		return false
	var origin := state.ball.pos
	var dir := origin.direction_to(aim).rotated(_strike_error(p, cfg.t("shot_error")))
	var speed := cfg.t("shot_speed") * lerpf(0.8, 1.1, p.skill)
	var lift := state.rng.randf_range(0.0, cfg.t("shot_lift_max"))
	if first_time:
		lift *= 0.52
	var curl := state.rng.randf_range(-0.25, 0.25)
	var bend := curl_for(origin, aim, speed, p.skill, state.rng.randf())
	if bend != 0.0:
		# Enroulée: start outside the far post and let the spin bring it back.
		curl = bend
		dir = dir.rotated(-bend * origin.distance_to(aim) / speed * 0.5)
	p.facing = dir
	state.ball.kick(dir, speed, lift, curl)
	_after_strike(p)
	state.pending_shot = {"from": p.id, "team": p.team, "time": state.clock, "curl": bend != 0.0}
	if first_time:
		state.pending_shot["first_time"] = true
	state.pending_pass = {}
	p.set_action("shot", state.clock)
	state.log_event("shot", p.team, p.id, {"x": p.pos.x, "y": p.pos.y, "curl": bend != 0.0})
	return true


## A push ahead while running with the ball, with the foot on the ball's side
## (alternating). `exit` is the touch that ends a move: no new visible action.
func dribble_touch(p: SimPlayer, direction: Vector2, exit := false) -> void:
	var push := cfg.t("touch_push")
	var dir := direction
	if moves != null:
		p.touch_foot = moves.next_foot(p, direction)
		p.touch_at = state.clock
		push = moves.touch_push(p, direction)
		if not exit:
			dir = moves.touch_direction(p, direction, p.touch_foot)
	var speed := maxf(p.vel.length(), 1.5) + push
	state.ball.kick(dir, speed)
	p.kick_cooldown = cfg.t("touch_cooldown")
	if exit:
		return
	if (p.action != "feint" or p.action_time < state.clock) and not (moves != null and moves.active(p)):
		p.set_action("dribble", state.clock)


## Standing tackle on the carrier. Returns true when the ball is won.
func tackle(defender: SimPlayer, carrier: SimPlayer) -> bool:
	defender.tackle_cooldown = cfg.t("tackle_cooldown")
	defender.wants_tackle = false
	defender.challenge_until = -1.0
	var shielding := carrier.dribble_dir.length() < 0.1
	var chance := cfg.t("tackle_base") + (1.0 - carrier.skill) * 0.3 + (defender.skill - 0.5) * 0.2
	if shielding:
		chance -= 0.15
	# Coming from behind rarely works.
	var from_front := carrier.facing.dot((defender.pos - carrier.pos).normalized())
	if from_front < -0.3:
		chance -= 0.2
	if state.rng.randf() < clampf(chance, 0.05, 0.9):
		var away := (defender.pos - carrier.pos).normalized().rotated(state.rng.randf_range(-0.9, 0.9))
		state.ball.kick(away, state.rng.randf_range(2.5, 4.5))
		state.carrier_id = -1
		state.last_touch_team = defender.team
		state.last_touch_id = defender.id
		carrier.stun = cfg.t("tackle_stun") * 0.6
		defender.set_action("tackle", state.clock)
		state.log_event("tackle_won", defender.team, defender.id, {"against": carrier.id})
		if duels != null:
			duels.after_tackle(defender, carrier, true)
		return true
	# A missed tackle from behind usually clips the carrier's heels.
	if duels != null and from_front < duels.d("tackle_foul_cos") and state.rng.randf() < duels.d("foul_behind_chance"):
		defender.stun = cfg.t("beaten_stun")
		defender.set_action("tackle", state.clock)
		duels.foul(defender, carrier, "tackle")
		return false
	defender.stun = cfg.t("beaten_stun")
	defender.set_action("tackle" if defender.is_human else "beaten", state.clock)
	# Keep a move already started by the child through the missed challenge.
	if carrier.action not in ["stepover", "elastico", "cutback", "roulette", "shield"] or state.clock - carrier.action_time >= cfg.t("skill_duration"):
		carrier.skill_side = -1.0 if carrier.facing.cross(defender.pos - carrier.pos) > 0.0 else 1.0
		carrier.set_action("feint", state.clock)
	state.log_event("dribble_beat", carrier.team, carrier.id, {"against": defender.id})
	return false


func _after_strike(p: SimPlayer) -> void:
	p.has_gloves_on_ball = false
	p.kick_cooldown = cfg.t("kick_cooldown")
	state.carrier_id = -1
	state.last_touch_team = p.team
	state.last_touch_id = p.id
	p.must_pass = false
