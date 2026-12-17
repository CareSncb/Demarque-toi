class_name MatchManager
extends RefCounted
## Runs a 5-a-side match at a fixed time step, without any graphics.
## Order of one step: restarts, team jobs, individual thinking, movement,
## tackles, dribble touches, ball physics, ball contacts, possession, out of play.
## Deterministic for a given seed (one RandomNumberGenerator in MatchState).

var cfg: SimConfig
var state: MatchState
var engine: TacticalEngine
var actions: BallActions
var ai: AIPlayerController
var brains: Array[TeamBrain] = []
## The child's controller (used when a player is_human).
var controller := PlayerController.new()
var human_id := -1
var _assign_timer := 0.0
## Body contacts, falls, fouls and slide contacts (lot 24).
var duels: DuelPhysics
var moves: DribbleMoves


## Creates the 10 players and the kickoff. `human_role` ("" = all AI) is the
## role the child plays in team 0.
func setup(seed: int, human_role: String = "", config: SimConfig = null, control_mode: String = "") -> void:
	controller.manual = control_mode == "manual"
	controller.active = controller.manual
	controller.assist_idle = control_mode == "assisted"
	cfg = config if config != null else SimConfig.load_default()
	state = MatchState.new()
	state.cfg = cfg
	state.rng.seed = seed
	engine = TacticalEngine.new(state)
	engine.child_input = controller
	actions = BallActions.new(state, engine)
	ai = AIPlayerController.new(state, engine, actions)
	brains = [TeamBrain.new(0, state, engine), TeamBrain.new(1, state, engine)]
	attach_duels()
	var skills := [cfg.t("team_skill_home"), cfg.t("team_skill_away")]
	var speeds := [cfg.t("team_speed_home"), cfg.t("team_speed_away")]
	for team in 2:
		for role in cfg.roles:
			var p := SimPlayer.new()
			p.id = state.players.size()
			p.team = team
			p.role = role
			p.is_keeper = role == "GK"
			# Each child is a little different: skill +-0.1 around the team level.
			p.skill = clampf(skills[team] + state.rng.randf_range(-0.1, 0.1), 0.1, 1.0)
			p.max_speed = cfg.t("player_base_speed") * lerpf(0.88, 1.08, p.skill) * float(speeds[team])
			p.reaction = cfg.t("reaction_time") + cfg.t("reaction_spread") * (1.0 - p.skill)
			p.think_timer = state.rng.randf_range(0.0, cfg.t("think_interval"))
			if cfg.tuning.has("ai_level"):
				p.traits = cfg.tuning.team_play.profiles[p.id]
				p.reaction *= float(p.traits.reaction)
			if team == 0 and role == human_role:
				p.is_human = true
				human_id = p.id
			p.style = team_style(team, seed)
			state.players.append(p)
	_kickoff(0, true)


## Style of `team`: `team_style_home` / `team_style_away` when set, else one
## of the level's `away_styles`, chosen by the seed (same seed, same style).
func team_style(team: int, seed: int) -> Dictionary:
	var styles: Dictionary = cfg.tuning.get("team_styles", {})
	var key := String(cfg.tuning.get("team_style_home" if team == 0 else "team_style_away", ""))
	if key == "" and team == 1 and cfg.tuning.has("away_styles"):
		var pool: Array = cfg.tuning.away_styles
		key = String(pool[absi(seed) % pool.size()])
	var out: Dictionary = styles.get("equilibre", {}).duplicate()
	out.merge(styles.get(key, {}), true)
	out["id"] = key if styles.has(key) else "equilibre"
	return out


## Creates the contact rules for the current state (also after a restore).
func attach_duels() -> void:
	duels = DuelPhysics.new(state)
	actions.duels = duels
	moves = DribbleMoves.new(state, actions)
	actions.moves = moves


## The child's player, or null.
func human() -> SimPlayer:
	return state.player(human_id)


## Advances the match by `seconds` in fixed steps.
func run_seconds(seconds: float) -> void:
	var dt := cfg.t("fixed_dt")
	var steps := int(round(seconds / dt))
	for _i in steps:
		step(dt)
		if state.finished:
			return


## One fixed step of `dt` seconds.
func step(dt: float) -> void:
	if state.finished:
		return
	if controller.assist_idle and controller.active and controller.move.is_zero_approx():
		controller.idle_seconds += dt
		if controller.idle_seconds >= cfg.t("assist_idle_seconds"):
			controller.active = false
	state.tick += 1
	state.clock += dt
	for p in state.players:
		p.tick_timers(dt)
	duels.step(dt)
	if not state.restart.is_empty():
		_update_restart(dt)
		if state.restart.get("kind") == "kickoff":
			# No queued kick, movement or tactical assignment during the stoppage.
			controller.take_pass()
			controller.take_shot()
			controller.take_tackle()
			controller.take_slide()
			controller.take_call()
			_check_clock()
			return
	_assign_timer -= dt
	if _assign_timer <= 0.0:
		_assign_timer = cfg.t("assign_interval")
		var before: Array[String] = []
		for p in state.players:
			before.append(p.job)
		for brain in brains:
			brain.assign()
		# A new job is acted on after the player's own reaction time.
		for p in state.players:
			if p.job != before[p.id]:
				p.think_timer = minf(p.think_timer, p.reaction)
	_think(dt)
	if state.in_play():
		var owner := state.carrier()
		if owner != null:
			moves.consider(owner)
		moves.step()
	for p in state.players:
		if p.is_keeper and state.in_play():
			_guard_goal(p)
			if not (p.is_human and controller.active):
				_claim_cross(p)
		if _sliding(p):
			_slide_step(p, dt)
		elif duels.grounded(p):
			duels.ground_step(p, dt)
		else:
			p.steer(dt, cfg)
		if p.run_kind == "double_run":
			p.run_retreat = maxf(p.run_retreat, (p.run_origin.x - p.pos.x) * state.attack_sign(p.team))
			var turn := float(cfg.tuning.team_play.plays.double_run.turn)
			if p.job == "run" and state.clock - p.run_start < turn:
				p.think_timer = minf(p.think_timer, turn - (state.clock - p.run_start))
	_separate()
	_keep_in_bounds()
	if state.in_play():
		duels.evasions()
		_tackles()
		if _whistle_foul():
			_check_clock()
			return
		_carry_ball(dt)
		var carrier := state.carrier()
		if _guided(carrier):
			_guide_ball(carrier, dt)
		else:
			var hits := state.ball.frame_hits
			state.ball.step(dt, cfg)
			if state.ball.frame_hits != hits:
				state.log_event("woodwork", state.last_touch_team, state.last_touch_id, {"kind": state.ball.last_frame,
					"x": state.ball.pos.x, "y": state.ball.pos.y, "h": snappedf(state.ball.height, 0.01)})
		_contacts()
		duels.deflect_ball(_sliding)
		_check_possession()
		_check_out_of_play()
	else:
		var spot: Vector2 = state.restart["spot"]
		if state.restart.get("kind") == "free_kick":
			_bring_ball_back(spot, dt)
		else:
			state.ball.place(spot)
	_check_clock()


func _think(dt: float) -> void:
	if controller.take_call():
		var child := human()
		var owner := state.carrier()
		if child != null and owner != null and owner != child and owner.team == child.team and engine.guides_pass(child):
			child.call_until = state.clock + float(cfg.tuning.child_pass.call_window)
			owner.think_timer = 0.0
	for p in state.players:
		# The child takes over again once he has the ball: walking to a restart
		# spot is automatic, or the match would wait for him forever.
		if _sliding(p) or p.dives_until > state.clock or duels.grounded(p):
			if p.is_human:
				controller.take_slide()
				controller.take_tackle()
				controller.take_shot()
				if not p.has_gloves_on_ball:
					controller.take_pass()
			continue
		if p.is_human and controller.active and p.job != "take":
			_drive_human(p, dt)
			continue
		# An AI carrier finishes his move before thinking again.
		if moves.active(p) and not p.is_human:
			continue
		if _intended_child(p) and state.clock - float(state.pending_pass.time) < float(cfg.tuning.child_pass.prediction_seconds):
			# Autopilot brakes to meet the pass. Manual input above always wins.
			p.target = state.pending_pass.point
			p.desired_speed = minf(p.max_speed, p.pos.distance_to(p.target) / dt)
			p.wants_tackle = false
			continue
		if p.think_timer > 0.0:
			continue
		p.think_timer = cfg.t("think_interval") + p.reaction * 0.5
		if not p.traits.is_empty():
			p.think_timer /= float(p.traits.reading)
			if int(state.pending_pass.get("target_id", -1)) == p.id:
				p.scanned_until = state.clock + float(cfg.tuning.team_play.scan_seconds)
		ai.think(p, brains[p.team])
		if p.wants_slide:
			p.wants_slide = false
			if can_slide(p):
				_begin_slide(p)
				continue
		if not p.traits.is_empty() and not p.is_keeper:
			var tired := minf(1.0, state.clock / float(cfg.tuning.team_play.fatigue_seconds))
			p.desired_speed *= lerpf(1.0, float(p.traits.endurance), tired)
			if p.job == "mark" and state.rng.randf() < float(cfg.tuning.team_play.chase[cfg.tuning.ai_level]):
				p.target = state.ball.pos


func nearest_threat(p: SimPlayer) -> SimPlayer:
	var nearest: SimPlayer = null
	var distance := cfg.t("skill_range")
	for other in state.players:
		var gap := other.pos.distance_to(p.pos)
		if other.team != p.team and gap < distance:
			distance = gap
			nearest = other
	return nearest


# Read the flight once before committing. A keeper cannot redirect mid-dive.
func _guard_goal(p: SimPlayer) -> void:
	if p.dives_until > state.clock:
		p.target = p.save_target
		p.desired_speed = p.max_speed if state.clock - p.action_time < p.save_lead else 0.0
		p.vel = p.vel.limit_length(p.desired_speed)
		return
	var shot := state.pending_shot
	if shot.is_empty() or shot.team == p.team or not cfg.flag("keeper_hands_in_area"):
		return
	var sign := state.attack_sign(p.team)
	var ball := state.ball
	var speed := -ball.vel.x * sign
	if speed < 1.0 or not state.in_own_area(p.team, p.pos):
		return
	var eta := (ball.pos.x - p.pos.x) * sign / speed
	if eta < 0.0 or eta > cfg.t("keeper_commit") or state.clock - float(shot.time) < cfg.t("keeper_reflex") * (1.3 - p.skill):
		return
	var ghost := ball.copy()
	var dt := cfg.t("fixed_dt")
	for i in maxi(1, roundi(eta / dt)):
		ghost.step(dt, cfg)
	var gap := ghost.pos.y - p.pos.y
	if absf(gap) < cfg.t("keeper_set_reach") * 0.74 and ghost.height < 1.15:
		return
	if absf(gap) > cfg.t("keeper_reach") + eta * p.max_speed or ghost.height > cfg.t("keeper_high_reach") + 0.25:
		return
	p.save_target = Vector2(p.pos.x, ghost.pos.y)
	p.save_height = ghost.height
	p.save_lead = maxf(dt, eta)
	p.skill_side = 1.0 if gap >= 0.0 else -1.0
	p.dives_until = state.clock + cfg.t("keeper_recovery")
	p.facing = Vector2(sign, 0)
	p.vel = Vector2(0, clampf(gap * 0.48 / p.save_lead, -p.max_speed, p.max_speed))
	p.target = p.save_target
	p.desired_speed = p.vel.length()
	p.set_action("dive", state.clock)
	state.log_event("dive", p.team, p.id, {"high": ghost.height > 1.0, "side": p.skill_side})


# A high ball from the other team dropping into the keeper's zone: he comes
# for it when he can be there in time (read once, then committed).
func _claim_cross(p: SimPlayer) -> void:
	var ball := state.ball
	if p.dives_until > state.clock or not cfg.flag("keeper_hands_in_area"):
		return
	if state.carrier_id >= 0 or state.last_touch_team == p.team or state.last_touch_team < 0 or not ball.is_airborne():
		p.claim_until = -1.0
		return
	if p.claim_until > state.clock:
		p.target = p.claim_point
		p.desired_speed = p.max_speed
		return
	if not state.pending_shot.is_empty():
		return
	var goal := state.own_goal(p.team)
	var sample := cfg.t("fixed_dt") * 2.0
	var path := ball.predict_path(cfg, cfg.t("claim_horizon"), sample)
	for i in path.size():
		var point := path[i]
		var spot := Vector2(point.x, point.y)
		if point.z < cfg.t("claim_min_height") or point.z > cfg.t("keeper_high_reach"):
			continue
		if spot.distance_to(goal) > cfg.t("claim_range") or not state.in_own_area(p.team, spot):
			continue
		var t := (i + 1) * sample
		if p.pos.distance_to(spot) / p.max_speed + p.reaction * 0.5 <= t:
			p.claim_point = spot
			p.claim_until = state.clock + t + 0.35
			p.target = spot
			p.desired_speed = p.max_speed
			state.log_event("claim_go", p.team, p.id, {"x": spot.x, "y": spot.y})
			return


func _sliding(p: SimPlayer) -> bool:
	return state.clock - p.slide_started < cfg.t("slide_duration")


func can_slide(p: SimPlayer) -> bool:
	if not cfg.flag("slide_tackles") or not state.in_play() or p.tackle_cooldown > 0.0 or p.dives_until > state.clock or p.stun > 0.0:
		return false
	var c := state.carrier()
	if c != null and (c.team == p.team or c.has_gloves_on_ball or state.clock < c.settle_until):
		return false
	if c == null and state.pending_pass.get("team", -1) == p.team:
		return false
	return p.pos.distance_to(state.ball.pos) <= cfg.t("slide_range") and state.ball.height < 0.55


func _begin_slide(p: SimPlayer) -> void:
	var aim := duels.slide_aim(p)
	p.slide_dir = p.pos.direction_to(aim)
	if p.slide_dir.is_zero_approx():
		p.slide_dir = p.facing
	p.facing = p.slide_dir
	p.slide_started = state.clock
	p.slide_contact = false
	p.slide_ball_at = -100.0
	p.slide_body_hit = false
	p.challenge_until = -1.0
	p.wants_tackle = false
	p.tackle_cooldown = cfg.t("slide_cooldown")
	p.set_action("slide", state.clock)
	state.log_event("slide", p.team, p.id)
	duels.slide_started(p)


func _slide_step(p: SimPlayer, dt: float) -> void:
	# Integrate the decelerating skid exactly, then keep the body planted to rise.
	var age := state.clock - p.slide_started
	var drive := cfg.t("slide_drive")
	var start := clampf(age / drive, 0.0, 1.0)
	var end := clampf((age + dt) / drive, 0.0, 1.0)
	var travel := cfg.t("slide_distance") * (end - start) * (2.0 - start - end)
	p.vel = p.slide_dir * travel / dt
	p.pos += p.vel * dt
	p.target = p.pos
	p.desired_speed = 0.0


func _slide_ball(p: SimPlayer, c: SimPlayer) -> bool:
	return duels.slide_contacts(p, c)


func can_challenge(p: SimPlayer) -> bool:
	if not state.in_play() or not cfg.flag("standing_tackles") or p.tackle_cooldown > 0.0:
		return false
	var c := state.carrier()
	if c != null and (c.team == p.team or c.has_gloves_on_ball):
		return false
	var point := state.ball.pos if c == null else c.pos
	return p.pos.distance_to(point) <= cfg.t("tackle_approach")


func _drive_human(p: SimPlayer, dt: float) -> void:
	var move := controller.move
	var strength := move.length()
	var heading := move.normalized()
	var carrying := state.carrier_id == p.id
	if controller.take_slide() and can_slide(p):
		_begin_slide(p)
		controller.take_tackle()
		controller.take_pass()
		controller.take_shot()
		return
	controller.skill_left = maxf(0.0, controller.skill_left - dt) if carrying else 0.0
	controller.recovery = maxf(0.0, controller.recovery - dt)
	controller.held = controller.held + dt if strength >= cfg.t("run_threshold") else 0.0
	controller.flick_age += dt
	if strength >= cfg.t("run_threshold"):
		if carrying and not p.must_pass and controller.recovery <= 0.0 and controller.flick_age <= cfg.t("cut_window") and not controller.last_heading.is_zero_approx() and heading.dot(controller.last_heading) < cfg.t("cut_angle_cos"):
			p.vel = p.vel.lerp(heading * p.vel.length(), cfg.t("cut_grip"))
			controller.recovery = cfg.t("skill_recovery")
			controller.stride = 0.0
			p.skill_side = 1.0 if controller.last_heading.cross(heading) >= 0.0 else -1.0
			controller.protecting = false
			controller.skill_left = cfg.t("skill_duration")
			p.set_action("cutback" if controller.last_heading.dot(heading) < cfg.t("reverse_cos") else "elastico", state.clock)
			var cut_threat := nearest_threat(p)
			if cut_threat != null:
				state.log_event("skill", p.team, p.id, {"kind": p.action, "against": cut_threat.id})
				moves.child_move(p, cut_threat, p.action)
		controller.last_heading = heading
		controller.flick_age = 0.0
	var slider := _incoming_slide(p) if carrying else null
	if slider != null and controller.take_tackle():
		duels.evade(p, slider)
	elif carrying and not p.must_pass and controller.take_tackle() and controller.recovery <= 0.0:
		var threat := nearest_threat(p)
		if threat != null:
			controller.protecting = strength < cfg.t("run_threshold")
			controller.skill_left = cfg.t("skill_duration")
			controller.recovery = cfg.t("skill_recovery")
			var towards := p.pos.direction_to(threat.pos)
			var facing := p.facing if heading.is_zero_approx() else heading
			p.skill_side = -1.0 if facing.cross(towards) > 0.0 else 1.0
			var technique := "shield"
			if not controller.protecting:
				technique = "stepover" if heading.dot(towards) >= cfg.t("duel_front_cos") else "roulette"
				# Contextual nutmeg: a defender lunging straight in front, legs apart.
				var gap := p.pos.distance_to(threat.pos)
				if heading.dot(towards) >= cfg.t("duel_front_cos") and gap < moves.d("nutmeg_range") and absf(heading.cross(threat.pos - p.pos)) < moves.d("nutmeg_width") and moves.lunging(threat):
					technique = "nutmeg"
				var side := heading.orthogonal()
				if side.dot(threat.pos - p.pos) > 0.0:
					side = -side
				p.vel = (p.vel + side * cfg.t("skill_side_speed")).limit_length(p.max_speed)
				p.skill_side = signf(heading.cross(side))
			p.set_action(technique, state.clock)
			state.log_event("skill", p.team, p.id, {"kind": technique, "against": threat.id})
			if technique != "shield":
				moves.child_move(p, threat, technique)
	var shielding := controller.skill_left > 0.0 and controller.protecting
	var ramp := minf(1.0, controller.held / cfg.t("run_hold_seconds"))
	p.target = p.pos if carrying and p.must_pass else p.pos + heading * cfg.t("arrive_radius")
	p.desired_speed = strength * p.max_speed * lerpf(cfg.t("run_initial_speed"), 1.0, ramp)
	if shielding:
		p.desired_speed = 0.0
	p.dribble_dir = heading if carrying and not p.must_pass and not shielding and strength > 0.2 else Vector2.ZERO
	var point: Variant = controller.take_pass()
	# A pass to his own feet is no pass: he keeps the ball (it used to make
	# him tap the ball to himself, or send it back towards his own goal).
	if point != null and (point as Vector2).distance_to(p.pos) < cfg.t("min_pass_distance"):
		point = null
	if point != null and state.carrier_id == p.id:
		var target_point: Vector2 = point
		var receiver: SimPlayer = null
		for mate in state.teammates(p):
			if receiver == null or mate.pos.distance_to(target_point) < receiver.pos.distance_to(target_point):
				receiver = mate
		if receiver != null and receiver.pos.distance_to(target_point) < 3.0:
			actions.pass_to(p, receiver)
		else:
			actions.pass_to_point(p, target_point)
	if controller.take_shot():
		if state.carrier_id == p.id and not p.has_gloves_on_ball:
			actions.shoot(p, engine.shot_quality(p.pos, p.team)["aim"])
		elif can_finish_pass(p):
			state.pending_pass["shoot_on_arrival"] = true
	if controller.assist_idle and strength < 0.2 and can_finish_pass(p) and state.pending_pass.get("shoot_on_arrival", false):
		p.target = state.pending_pass.point
		p.desired_speed = minf(p.max_speed, p.pos.distance_to(p.target) / dt)
	# A press can precede the opponent's first touch. Only commit within reach.
	p.wants_tackle = false
	var pressed := controller.take_tackle()
	if not can_challenge(p):
		p.challenge_until = -1.0
		return
	if pressed:
		p.challenge_until = state.clock + cfg.t("tackle_buffer")
	if p.challenge_until > state.clock:
		var c := state.carrier()
		var challenge_target := state.ball.pos if c == null else c.pos
		if strength < 0.2 or heading.dot(p.pos.direction_to(challenge_target)) >= 0.0:
			p.target = challenge_target
			p.desired_speed = p.max_speed
			p.wants_tackle = c != null
		else:
			p.challenge_until = -1.0


# Several passes so a body pushed out of one overlap never ends inside
# another. Momentum is exchanged on the first pass only.
## An opponent sliding at `p` close enough to be hopped over, or null.
func _incoming_slide(p: SimPlayer) -> SimPlayer:
	for o in state.players:
		if o.team != p.team and _sliding(o) and not o.slide_contact and state.clock - o.slide_started <= cfg.t("slide_drive"):
			if o.pos.distance_to(p.pos) <= duels.d("evade_distance") * 1.4 and o.slide_dir.dot(o.pos.direction_to(p.pos)) > 0.5:
				return o
	return null


func _separate() -> void:
	var min_gap := cfg.t("player_radius") * 2.0
	var touch := min_gap + duels.d("lean_gap")
	var live := state.in_play()
	for pass_index in 3:
		var moved := false
		for i in state.players.size():
			for j in range(i + 1, state.players.size()):
				var a := state.players[i]
				var b := state.players[j]
				var delta := b.pos - a.pos
				var dist := delta.length()
				if dist >= touch:
					continue
				var rival := a.team != b.team and live and dist > 0.001
				if rival and pass_index == 0:
					duels.lean(a, b, delta / dist)
				if dist < min_gap:
					var push := (delta / dist if dist > 0.001 else Vector2(1, 0)) * (min_gap - dist) * 0.5
					a.pos -= push
					b.pos += push
					moved = true
					if rival and pass_index == 0:
						_shoulder_contact(a, b, delta / dist)
		if not moved:
			break


# Exchange momentum only along the contact normal. Preserve running along
# the touchline and never start a second collision response during a dive.
func _shoulder_contact(a: SimPlayer, b: SimPlayer, normal: Vector2) -> void:
	var closing := (a.vel - b.vel).dot(normal)
	if closing < cfg.t("shoulder_closing_speed"):
		return
	if state.clock - maxf(a.impact_at, b.impact_at) < cfg.t("shoulder_recovery"):
		return
	if _sliding(a) or _sliding(b) or maxf(a.dives_until, b.dives_until) > state.clock or duels.grounded(a) or duels.grounded(b):
		return
	if a.has_gloves_on_ball or b.has_gloves_on_ball:
		return
	var impulse := normal * closing * cfg.t("shoulder_transfer")
	a.vel -= impulse
	b.vel += impulse
	a.impact = -impulse
	b.impact = impulse
	a.impact_at = state.clock
	b.impact_at = state.clock
	duels.after_impulse(a, b, normal, impulse, closing)


func _keep_in_bounds() -> void:
	var margin := cfg.t("bounds_margin")
	for p in state.players:
		p.pos.x = clampf(p.pos.x, -cfg.half_length - margin, cfg.half_length + margin)
		p.pos.y = clampf(p.pos.y, -cfg.half_width - margin, cfg.half_width + margin)


## Restarts with a free kick when DuelPhysics whistled a foul this step.
func _whistle_foul() -> bool:
	if duels.whistle.is_empty():
		return false
	var call := duels.whistle
	duels.whistle = {}
	_start_restart("free_kick", int(call.team), call.spot)
	return true


func _tackles() -> void:
	var c := state.carrier()
	for player in state.players:
		if _sliding(player) and _slide_ball(player, c):
			return
	if c == null or c.has_gloves_on_ball or state.clock < c.settle_until:
		return
	for p in state.players:
		# The leg must be able to reach the ball, not only the carrier's body.
		if p.wants_tackle and p.team != c.team and p.pos.distance_to(c.pos) < cfg.t("tackle_range") and p.pos.distance_to(state.ball.pos) <= duels.d("tackle_ball_reach"):
			actions.tackle(p, c)
			return


## The carrier runs with the ball: close control when slow, small pushes ahead
## when running (the ball rolls free between touches and can be stolen).
func _guided(p: SimPlayer) -> bool:
	return p != null and not p.has_gloves_on_ball and p.is_human and controller.active and not p.must_pass and (
		not controller.move.is_zero_approx() or controller.skill_left > 0.0)


func _carry_ball(dt: float) -> void:
	var c := state.carrier()
	if c == null:
		return
	var ball := state.ball
	if c.has_gloves_on_ball:
		ball.place(c.pos + c.facing * 0.33)
		return
	if _guided(c):
		return
	if moves.active(c) and not c.move_released:
		moves.guide(c, dt)
		return
	var dist := c.pos.distance_to(ball.pos)
	if dist > cfg.t("touch_reach") + 0.4:
		return
	var dir := c.dribble_dir
	if dir.length() < 0.1 or c.vel.length() < cfg.t("close_control_speed"):
		var hold := c.pos + c.facing * cfg.t("hold_distance")
		ball.pos = ball.pos.move_toward(hold, 3.0 * dt)
		ball.vel = c.vel
		ball.height = 0.0
		ball.vz = 0.0
		return
	var ahead := (ball.pos - c.pos).dot(dir)
	if dist < cfg.t("touch_reach") and c.kick_cooldown <= 0.0 and (ahead < 0.45 or ball.speed() < c.vel.length()):
		actions.dribble_touch(c, dir)


## Controlled touches replace free rolling only during active possession.
func _guide_ball(p: SimPlayer, dt: float) -> void:
	var ball := state.ball
	var speed := clampf(p.vel.length() / p.max_speed, 0.0, 1.0)
	var dir := p.dribble_dir
	var offset := p.facing * cfg.t("carry_close")
	if dir.is_zero_approx():
		var threat := nearest_threat(p)
		if threat != null:
			offset = p.pos.direction_to(threat.pos) * -cfg.t("carry_close")
	else:
		var previous := controller.stride
		controller.stride = fmod(controller.stride + dt * lerpf(cfg.t("carry_walk_hz"), cfg.t("carry_run_hz"), speed), 2.0)
		# The ball reaches furthest out at 0.5 (left of the run) and 1.5 (right):
		# those are the touches, one foot after the other.
		for peak: float in [0.5, 1.5]:
			if (previous < peak and controller.stride >= peak) or (peak == 1.5 and previous > controller.stride and previous < peak):
				p.touch_foot = -1.0 if peak == 0.5 else 1.0
				# No touch shown while the ball is still coming round after a turn.
				var in_front := (ball.pos - p.pos).dot(dir) > moves.d("touch_front")
				if in_front and controller.skill_left <= 0.0 and not moves.active(p) and p.action in ["idle", "dribble", "run", "control", "miscontrol"] and state.clock - p.action_time > moves.d("child_touch_gap"):
					p.set_action("dribble", state.clock)
		var pulse := 0.5 - 0.5 * cos(TAU * controller.stride)
		var reach := lerpf(cfg.t("carry_close"), cfg.t("carry_extended"), pulse * speed)
		offset = dir * reach + dir.orthogonal() * sin(PI * controller.stride) * cfg.t("carry_side")
	if controller.skill_left > 0.0 and not dir.is_zero_approx() and p.action in ["stepover", "elastico", "cutback", "roulette"]:
		var t := 1.0 - controller.skill_left / cfg.t("skill_duration")
		var beat := sin(PI * t)
		var across := -cos(PI * t) if p.action == "elastico" else sin(PI * t)
		var depth := cfg.t("duel_touch_reach")
		if p.action in ["roulette", "cutback"]:
			depth *= 1.0 - beat
		var side := Vector2(-dir.y, dir.x) * p.skill_side
		offset = offset.lerp(dir * depth + side * across * cfg.t("duel_touch_side"), beat)
	var before := ball.pos
	ball.pos = before.move_toward(p.pos + offset, (p.vel.length() + cfg.t("carry_rate")) * dt)
	ball.vel = (ball.pos - before) / dt
	ball.height = 0.0
	ball.vz = 0.0


func _intended_child(p: SimPlayer) -> bool:
	return engine.guides_pass(p) and state.pending_pass.get("target_id", -1) == p.id and state.pending_pass.get("team", -1) == p.team


func can_finish_pass(p: SimPlayer) -> bool:
	var delivery := state.pending_pass
	if not state.in_play() or state.carrier_id >= 0 or p.is_keeper or delivery.get("target_id", -1) != p.id or delivery.get("team", -1) != p.team:
		return false
	var point: Vector2 = delivery.get("point", p.pos)
	return point.distance_to(state.opp_goal(p.team)) <= cfg.t("finish_range")


func _first_time(p: SimPlayer) -> bool:
	if not can_finish_pass(p) or not actions.can_kick(p) or state.ball.height > cfg.t("finish_height"):
		return false
	if state.ball.pos.distance_to(state.opp_goal(p.team)) > cfg.t("finish_range") + cfg.t("control_radius"):
		return false
	var delivery := state.pending_pass
	var shot := engine.shot_quality(state.ball.pos, p.team)
	if p.is_human and controller.active:
		if not delivery.get("shoot_on_arrival", false):
			return false
	elif not delivery.get("cross", false) or float(shot.quality) < cfg.t("finish_quality"):
		return false
	if not p.traits.is_empty():
		_link_play(p)
	p.run_kind = ""
	p.call_until = -1.0
	state.log_event("pass_complete", p.team, delivery.from, {"to": p.id})
	state.log_event("first_time", p.team, p.id, {"from": delivery.from, "height": state.ball.height})
	return actions.shoot(p, shot.aim, true)


func _contacts() -> void:
	var ball := state.ball
	# A ball under the carrier's control can only be won by a tackle.
	var c := state.carrier()
	if c != null and c.pos.distance_to(ball.pos) < cfg.t("touch_reach"):
		return
	var best: SimPlayer = null
	var best_dist := INF
	for p in state.players:
		if p.id == state.carrier_id or p.kick_cooldown > 0.0 or p.stun > 0.0 or _sliding(p):
			continue
		var reach := cfg.t("control_radius")
		if _intended_child(p) and ball.height <= cfg.t("carry_close"):
			reach = float(cfg.tuning.child_pass.control_reach)
		var max_height := 1.0
		var hands := p.is_keeper and cfg.flag("keeper_hands_in_area") and state.in_own_area(p.team, p.pos)
		if hands:
			reach = cfg.t("keeper_set_reach")
			max_height = 1.52
			if p.claim_until > state.clock:
				# Arms up for the high ball he came for.
				max_height = cfg.t("keeper_high_reach")
				reach = maxf(reach, cfg.t("claim_reach"))
			if p.dives_until > state.clock:
				var age := state.clock - p.action_time
				var extend := smoothstep(0.0, p.save_lead, age) * (1.0 - smoothstep(p.save_lead, p.save_lead + 0.30, age))
				if (ball.pos.y - p.pos.y) * p.skill_side >= -0.15:
					reach = lerpf(reach, cfg.t("keeper_reach"), extend)
					max_height = lerpf(max_height, cfg.t("keeper_high_reach"), extend)
				if absf(ball.pos.x - p.pos.x) > 0.65:
					continue
		var dist := p.pos.distance_to(ball.pos)
		if dist <= reach and ball.height <= max_height and dist < best_dist:
			best = p
			best_dist = dist
	if best == null:
		return
	if _first_time(best):
		return
	var relative := (ball.vel - best.vel).length()
	var hands := best.is_keeper and cfg.flag("keeper_hands_in_area") and state.in_own_area(best.team, best.pos)
	var shot_on: bool = not state.pending_shot.is_empty() and state.pending_shot["team"] != best.team
	var chance: float
	if hands:
		chance = clampf(cfg.t("save_base") - maxf(0.0, relative - 8.0) * cfg.t("save_speed_penalty") + best.skill * 0.15, 0.1, 0.98)
	else:
		var hard := maxf(0.0, relative - cfg.t("control_easy_speed")) / cfg.t("control_hard_range")
		chance = clampf(1.0 - hard * (1.25 - best.skill), 0.05, 1.0)
		if ball.height > 0.5:
			chance *= 0.7
	if not best.traits.is_empty() and not best.is_human and not shot_on and not state.pending_pass.is_empty() and best.team == state.pending_pass.team:
		chance *= 1.0 - float(cfg.tuning.team_play.heavy_touch[cfg.tuning.ai_level]) / float(best.traits.accuracy)
	if best.is_human and controller.active and not controller.move.is_zero_approx() and not shot_on:
		chance = maxf(chance, cfg.t("receive_assist"))
	if _intended_child(best):
		var rules: Dictionary = cfg.tuning.child_pass
		chance = 1.0 if engine.pressure_on(best) < float(rules.free_pressure) else maxf(chance, float(rules.control_floor))
	var aerial := hands and not shot_on and best.claim_until > state.clock and ball.height > cfg.t("claim_min_height") * 0.8
	if aerial:
		# A cross is easier to hold than a shot; he punches what he cannot hold.
		chance = clampf(cfg.t("claim_catch") + best.skill * 0.08 - maxf(0.0, relative - 10.0) * cfg.t("save_speed_penalty"), 0.5, 0.98)
	if state.rng.randf() < chance:
		_take_control(best, hands and (shot_on or aerial))
		best.claim_until = -1.0
	else:
		# Miscontrol or parried shot: the ball bounces off, weaker and deflected.
		var out := ball.vel * 0.35
		if out.length() < 0.5:
			out = (ball.pos - best.pos).normalized() * 1.5
		ball.vel = out.rotated(state.rng.randf_range(-1.1, 1.1)) + best.vel * 0.4
		ball.vz = maxf(ball.vz * 0.3, 0.0)
		best.kick_cooldown = cfg.t("kick_cooldown")
		state.last_touch_team = best.team
		state.last_touch_id = best.id
		if hands and shot_on:
			# The shot stays "pending": if the parry goes in, the shooter scored.
			# Push wide of goal, leaving a contested rebound in play.
			var flank := signf(ball.pos.y - best.pos.y)
			if flank == 0.0:
				flank = best.skill_side if best.skill_side != 0.0 else 1.0
			ball.vel = Vector2(state.attack_sign(best.team) * 0.65, flank).normalized() * clampf(relative * 0.42, 2.2, 7.0)
			if best.dives_until <= state.clock:
				best.set_action("save", state.clock)
			state.log_event("save", best.team, best.id, {"parried": true})
		elif aerial:
			var away := (ball.pos - state.own_goal(best.team)).normalized()
			ball.vel = away * cfg.t("punch_speed")
			ball.vz = cfg.t("punch_lift")
			best.claim_until = -1.0
			best.set_action("save", state.clock)
			state.log_event("punch", best.team, best.id)
		else:
			best.set_action("miscontrol", state.clock)
			state.log_event("miscontrol", best.team, best.id)


func _take_control(p: SimPlayer, saved_shot: bool) -> void:
	var ball := state.ball
	var previous_owner := state.possession_team
	p.settle_until = -1.0
	if _intended_child(p):
		if controller.assist_idle and state.pending_pass.get("requested", false):
			# The child asked for this ball. Give them the full idle delay to play it.
			controller.active = true
			controller.idle_seconds = 0.0
		p.settle_until = state.clock + float(cfg.tuning.child_pass.settle_seconds)
		p.call_until = -1.0
		# Cushion the first touch even if the child has released the stick.
		ball.pos = p.pos + p.pos.direction_to(ball.pos) * cfg.t("carry_close")
	p.assisted_by = -1
	if not p.traits.is_empty() and not state.pending_pass.is_empty() and state.pending_pass.team == p.team:
		_link_play(p)
	p.run_kind = ""
	ball.vel = p.vel
	ball.vz = 0.0
	ball.height = 0.0
	ball.spin = 0.0
	state.carrier_id = p.id
	state.last_touch_team = p.team
	state.last_touch_id = p.id
	state.possession_team = p.team
	p.hold_timer = 0.0
	p.think_timer = minf(p.think_timer, p.reaction)
	p.job = "carry"
	if p.is_human and controller.active and not saved_shot:
		controller.stride = 0.0
		p.dribble_dir = controller.move.normalized()
		if not p.dribble_dir.is_zero_approx():
			p.facing = p.dribble_dir
			ball.pos = p.pos + p.facing * cfg.t("carry_close")
	# Cushion a ball at the keeper's feet towards the pitch. A retreating
	# keeper should not keep steering the first touch into their own net.
	if p.is_keeper and not saved_shot and not (p.is_human and controller.active) and state.in_own_area(p.team, p.pos):
		var forward := Vector2(state.attack_sign(p.team), 0.0)
		if (p.pos - state.own_goal(p.team)).dot(forward) < cfg.t("backpass_overrun"):
			p.dribble_dir = Vector2.ZERO
			p.target = p.pos
			p.desired_speed = 0.0
			p.vel.x = forward.x * maxf(0.0, p.vel.dot(forward))
			p.facing = forward
			ball.place(p.pos + forward * cfg.t("hold_distance"))
	if saved_shot:
		p.has_gloves_on_ball = true
		p.caught_at = state.clock
		p.must_pass = true
		p.facing = Vector2(state.attack_sign(p.team), 0)
		p.dribble_dir = Vector2.ZERO
		ball.place(p.pos + p.facing * 0.33)
		if p.dives_until <= state.clock:
			p.set_action("save", state.clock)
		if state.pending_shot.is_empty():
			state.log_event("claim", p.team, p.id)
		else:
			state.log_event("save", p.team, p.id, {"parried": false})
	else:
		if p.action != "tackle" or state.clock - p.action_time > 0.20:
			p.set_action("control", state.clock)
		state.log_event("control", p.team, p.id)
	if not state.pending_pass.is_empty():
		var pass_team: int = state.pending_pass["team"]
		if pass_team == p.team:
			state.log_event("pass_complete", p.team, int(state.pending_pass["from"]), {"to": p.id})
		else:
			state.log_event("interception", p.team, p.id, {"from": int(state.pending_pass["from"])})
	elif not state.pending_shot.is_empty() and state.pending_shot["team"] != p.team and not saved_shot:
		state.log_event("block", p.team, p.id)
	elif previous_owner != p.team:
		state.log_event("recovery", p.team, p.id)
	if previous_owner != p.team:
		if human_id >= 0:
			human().call_until = -1.0
		state.log_event("possession_change", p.team, p.id)
	state.pending_pass = {}
	state.pending_shot = {}


## Only completed passes count. A change of possession breaks the chain.
func _link_play(p: SimPlayer) -> void:
	var passer := state.player(state.pending_pass.from)
	if passer == null or passer == p:
		return
	var plays: Dictionary = cfg.tuning.team_play.plays
	var kind := ""
	var first := state.player(passer.assisted_by)
	if p.completed_run(passer, state):
		kind = p.run_kind
	elif first != null and float(state.pending_pass.time) - passer.received_at <= float(plays.wall.window) and p == first:
		kind = "wall"
	elif passer.pos.y * p.pos.y < 0 and minf(absf(passer.pos.y), absf(p.pos.y)) >= float(plays.switch_play.width):
		kind = "switch_play"
	elif first != null and first != p and float(state.pending_pass.time) - passer.received_at <= float(plays.third.window) and (p.pos.x - passer.pos.x) * state.attack_sign(p.team) >= float(plays.third.forward):
		kind = "third"
	if kind != "":
		var participants := [passer.id, p.id]
		if kind == "third":
			participants.append(first.id)
		state.log_event("combination", p.team, p.id, {"kind": kind, "participants": participants})
	p.assisted_by = passer.id
	p.received_at = state.clock


func _check_possession() -> void:
	var c := state.carrier()
	if c != null and c.pos.distance_to(state.ball.pos) > cfg.t("possession_radius"):
		state.carrier_id = -1


func _check_out_of_play() -> void:
	var ball := state.ball
	var pos := ball.pos
	if absf(pos.x) > cfg.half_length + 0.11:
		var side := signf(pos.x)
		var defending := 0 if side < 0.0 else 1
		var attacking := 1 - defending
		if absf(pos.y) < cfg.goal_width * 0.5 and ball.height < cfg.goal_height:
			_goal(attacking)
			return
		if not state.pending_shot.is_empty():
			state.log_event("shot_missed", int(state.pending_shot["team"]), int(state.pending_shot["from"]))
		if state.last_touch_team == defending:
			var corner := Vector2(side * cfg.half_length, signf(pos.y) * cfg.half_width)
			_start_restart("corner", attacking, corner)
		else:
			var spot := Vector2(side * (cfg.half_length - 2.0), 0.0)
			_start_restart("goal_kick", defending, spot)
	elif absf(pos.y) > cfg.half_width + 0.11:
		var team := 1 - state.last_touch_team if state.last_touch_team >= 0 else 0
		var spot := Vector2(clampf(pos.x, -cfg.half_length + 0.5, cfg.half_length - 0.5), signf(pos.y) * cfg.half_width)
		_start_restart("kick_in", team, spot)


func _goal(team: int) -> void:
	state.score[team] += 1
	var scorer := int(state.pending_shot.get("from", state.last_touch_id))
	var own_goal := state.player(scorer) != null and state.player(scorer).team != team
	state.log_event("goal", team, scorer, {"score": "%d-%d" % [state.score[0], state.score[1]], "own_goal": own_goal})
	state.pending_shot = {}
	state.pending_pass = {}
	var crossing := Vector3(state.ball.pos.x, state.ball.height, state.ball.pos.y)
	_kickoff(1 - team, false)
	state.restart["crossing"] = crossing


func _start_restart(kind: String, team: int, spot: Vector2) -> void:
	if not state.pending_pass.is_empty():
		state.log_event("pass_out", int(state.pending_pass["team"]), int(state.pending_pass["from"]))
	state.pending_pass = {}
	state.pending_shot = {}
	state.carrier_id = -1
	# After a whistle the ball rolls on and is brought back: never a jump.
	if kind != "free_kick":
		state.ball.place(spot)
	for member in state.players:
		member.has_gloves_on_ball = false
		member.dives_until = -1.0
		member.claim_until = -1.0
		member.call_until = -1.0
		member.challenge_until = -1.0
		member.evade_at = -1.0
		if kind != "free_kick":
			member.slide_started = -100.0
		member.settle_until = -1.0
		member.assisted_by = -1
		member.run_kind = ""
	var taker: SimPlayer = null
	if kind == "kickoff":
		var role := "FWD"
		if (controller.manual or controller.assist_idle) and human() != null and human().team == team and human().role == role:
			role = "LEFT"
		for p in state.outfield(team):
			if p.role == role:
				taker = p
				break
	elif kind == "goal_kick" and not ((controller.manual or controller.assist_idle) and state.keeper(team).is_human):
		taker = state.keeper(team)
	else:
		for p in state.outfield(team):
			if p.is_human and (controller.manual or controller.assist_idle):
				continue
			if taker == null or p.pos.distance_to(spot) < taker.pos.distance_to(spot):
				taker = p
	var delay := cfg.t("kickoff_delay") if kind == "kickoff" else cfg.t("restart_delay")
	state.restart = {"kind": kind, "team": team, "spot": spot, "timer": delay, "taker": taker.id}
	state.possession_team = team
	state.log_event("restart", team, taker.id, {"kind": kind})
	_assign_timer = 0.0


func _update_restart(dt: float) -> void:
	var r := state.restart
	r["timer"] = float(r["timer"]) - dt
	if r.kind == "kickoff" and not r.lineup and float(r.timer) <= cfg.t("kickoff_delay"):
		_line_up()
	var spot: Vector2 = r["spot"]
	var team: int = r["team"]
	# Opponents step back to the minimum distance.
	var min_gap := cfg.rule("restart_min_distance")
	for p in state.players:
		if p.team != team and p.target.distance_to(spot) < min_gap:
			p.target = spot + (p.target - spot).normalized() * min_gap if p.target != spot else spot + Vector2(-state.attack_sign(team) * min_gap, 0.0)
	var taker := state.player(r["taker"])
	if float(r["timer"]) <= 0.0 and taker.pos.distance_to(spot) < 0.9 and state.ball.pos.distance_to(spot) < 0.05:
		var kind: String = r["kind"]
		if kind == "kickoff":
			for brain in brains:
				brain.begin_kickoff(team)
		state.restart = {}
		_assign_timer = 0.0
		state.carrier_id = taker.id
		state.possession_team = team
		state.last_touch_team = team
		state.last_touch_id = taker.id
		taker.job = "carry"
		taker.hold_timer = cfg.t("keeper_hold_time")
		taker.think_timer = 0.0
		taker.must_pass = kind == "kickoff" or kind == "goal_kick" or kind == "corner" or kind == "free_kick" or (kind == "kick_in" and not cfg.flag("kick_in_dribble_allowed"))
		if not taker.traits.is_empty() and kind in ["kick_in", "corner"]:
			# Face the field and stop the approach before playing from the line.
			taker.vel = Vector2.ZERO
			taker.facing = spot.direction_to(Vector2.ZERO)
			taker.scanned_until = state.clock + float(cfg.tuning.team_play.scan_seconds)
			taker.dribble_dir = Vector2.ZERO
			taker.kick_cooldown = 0.0
		state.ball.place(spot)


## Free kick: the ball finishes rolling, then is carried back to the spot,
## around the bodies (a fallen player is still lying on the turf).
func _bring_ball_back(spot: Vector2, dt: float) -> void:
	var ball := state.ball
	if ball.vel.length() > duels.d("ball_return_speed") or ball.height > 0.0:
		ball.step(dt, cfg)
		duels.deflect_ball(_sliding)
		return
	ball.vel = Vector2.ZERO
	ball.height = 0.0
	ball.vz = 0.0
	var step := duels.d("ball_return_speed") * dt
	if ball.pos.distance_to(spot) <= step:
		ball.pos = spot
		return
	var clear := duels.d("ball_return_clearance")
	var dir := ball.pos.direction_to(spot)
	for p in state.players:
		var rel := p.pos - ball.pos
		var near := clear + duels.d("ball_return_lookahead")
		if rel.length() >= near or rel.dot(dir) <= 0.0 or p.pos.distance_to(spot) < clear:
			continue
		var side := dir.orthogonal()
		if side.dot(rel) > 0.0:
			side = -side
		dir = (dir + side * 2.0 * (1.0 - rel.length() / near)).normalized()
	var next := ball.pos + dir * step
	for p in state.players:
		var rel := next - p.pos
		if rel.length() < clear and p.pos.distance_to(spot) >= clear and rel.length() > 0.001:
			next = p.pos + rel.normalized() * clear
	ball.pos = next


func _kickoff(team: int, immediate: bool) -> void:
	_start_restart("kickoff", team, Vector2.ZERO)
	state.restart.lineup = false
	controller.skill_left = 0.0
	controller.protecting = false
	controller.recovery = 0.0
	controller.held = 0.0
	controller.stride = 0.0
	controller.last_heading = Vector2.ZERO
	for p in state.players:
		p.vel = Vector2.ZERO
		p.desired_speed = 0.0
		p.dribble_dir = Vector2.ZERO
		p.wants_tackle = false
		p.must_pass = false
		p.mark_id = -1
		p.job = "shape"
		p.stun = 0.0
		p.balance_loss = 0.0
		p.down_until = -1.0
		p.rise_until = -1.0
		p.evade_until = -1.0
		p.kick_cooldown = 0.0
		p.tackle_cooldown = 0.0
		p.think_timer = 0.0
		p.hold_timer = 0.0
	if immediate:
		_line_up()
	else:
		state.restart.timer += cfg.t("goal_pause")


func _line_up() -> void:
	var r := state.restart
	r.lineup = true
	var taker := state.player(r.taker)
	for p in state.players:
		var spot := engine.anchor(p, "kickoff")
		if p == taker:
			spot = Vector2(-state.attack_sign(p.team) * 0.5, 0.0)
		elif p.team == taker.team and p.role == "FWD":
			spot = Vector2(-state.attack_sign(p.team) * cfg.t("kickoff_forward_depth"), 0.0)
		elif p.team != taker.team and spot.length() < cfg.rule("restart_min_distance"):
			spot = spot.normalized() * cfg.rule("restart_min_distance")
		p.pos = spot
		p.target = spot
		p.facing = Vector2(state.attack_sign(p.team), 0.0)
		p.job = "take" if p == taker else ("keeper" if p.is_keeper else "shape")


func _check_clock() -> void:
	var half_seconds := cfg.rule("half_seconds")
	if state.clock < half_seconds * state.half:
		return
	if state.half < int(cfg.rule("halves")):
		state.half += 1
		state.log_event("half_time", -1, -1, {"score": "%d-%d" % [state.score[0], state.score[1]]})
		_kickoff(1, true)
	else:
		state.finished = true
		state.log_event("full_time", -1, -1, {"score": "%d-%d" % [state.score[0], state.score[1]]})
