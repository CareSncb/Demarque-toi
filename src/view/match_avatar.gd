class_name MatchAvatar
extends Node3D
## One footballer on screen: a MangaRig placed and animated from the simulation.
## It does not decide anything; MatchScreen gives it a position, a facing, a
## speed and the actions to play. During a gesture (pass, shot...) the body
## keeps the direction of that gesture.

var sim_id := -1
var rig: MangaRig
var max_speed := 5.0
var pose := preload("res://src/characters/football_pose.gd").new()
var gesture: Dictionary = {}
var _time := -1.0
var _speed := 0.0
var _lean := 0.0
var _heading := Vector2.ZERO
var _local := Vector2.ZERO
var _hz := 1.0
var _dt := 0.0
var _pending: Array[Dictionary] = []
var _busy_until := -1.0
var _gesture_facing := Vector2.ZERO
var _signal_weight := 0.0
var _brace_at := -100.0
var _brace_normal := Vector2.ZERO
var _save_time := -100.0
var _parry := false
var _keeper := false
var _stance := 0.0
var _blink_period := 4.0
var _rhythm := 0.0
var _drive := 0.0
var _stride_velocity := Vector2.ZERO
var _stride_initialized := false
var _plant_weight := 1.0
## Lot 24: a reaction layered on the running cycle (stumble, hurdle).
## Gestures over which a dribble touch is still shown.
const TOUCH_OVER: Array[String] = ["control", "miscontrol", "shield", "feint"]

var reaction: Dictionary = {}
var _reaction_local := Vector2.ZERO
var _lean_weight := 0.0
var _lean_local := Vector2.ZERO


## Builds the look of `player` in `team`'s kit.
func setup(id: int, player: PlayerData, team: TeamData, top_speed: float) -> void:
	sim_id = id
	_rhythm = fposmod(float(id) * 0.618034, 1.0)
	_blink_period = GameData.view("blink_seconds") + _rhythm
	_keeper = player != null and player.slot == "gk"
	max_speed = top_speed
	scale = Vector3.ONE * GameData.view("player_scale")
	rig = MangaRig.new()
	add_child(rig)
	rig.apply_look(player, team)
	pose.setup(rig.skeleton)
	rig.play_state("idle", 0.0)


## Places the avatar (field coordinates) and blends idle/jog/sprint by speed.
func show_motion(field_pos: Vector2, facing: Vector2, velocity: Vector2, watch: Vector2 = Vector2.ZERO) -> void:
	position = Vector3(field_pos.x, 0.0, field_pos.y)
	var look := velocity if velocity.length() > 0.4 else facing
	if not watch.is_zero_approx() and velocity.length() < max_speed * 0.82:
		look = watch
	var striking := not gesture.is_empty() and not _gesture_facing.is_zero_approx()
	if striking:
		look = _gesture_facing
	elif not reaction.is_empty() and reaction.has("facing"):
		look = reaction.facing
	if look.length() > 0.01:
		var wanted := look.normalized()
		if _heading.is_zero_approx():
			_heading = wanted
		var turn := _heading.angle_to(wanted)
		var gain := 1.0 - exp(-_dt * GameData.view("turn_response"))
		if striking:
			gain = maxf(gain, smoothstep(-GameData.view("kick_prepare"), -0.02, _time - float(gesture["contact_at"])))
		var rotation_step := turn * gain
		if not striking:
			var limit := _dt * GameData.view("pivot_radians_per_second")
			rotation_step = clampf(rotation_step, -limit, limit)
		_heading = _heading.rotated(rotation_step)
		_lean = lerpf(_lean, clampf(turn * velocity.length() / max_speed, -0.22, 0.22), gain)
		basis = Basis.looking_at(Vector3(_heading.x, 0.0, _heading.y), Vector3.UP).scaled(scale)
	var next_speed := velocity.length()
	if _dt > 0.0:
		var accel := clampf((next_speed - _speed) / _dt, -9.0, 9.0)
		_drive = lerpf(_drive, accel, 1.0 - exp(-_dt * 8.0))
	_speed = next_speed
	var forward := Vector2(-basis.z.x, -basis.z.z).normalized()
	var desired := Vector2(forward.cross(velocity), forward.dot(velocity))
	# Keep the simulation position immediate. Only the body needs time to
	# collect its trailing foot, transfer weight and push off again.
	if not _stride_initialized or not gesture.is_empty():
		_stride_velocity = desired
		_stride_initialized = true
	else:
		var step := max_speed * _dt / GameData.view("stride_transfer_seconds")
		_stride_velocity = _stride_velocity.move_toward(desired, step)
	# Release the old support when the pitch is moving against the
	# animated step. Otherwise a reversal stretches the planted leg.
	_plant_weight = 1.0 - smoothstep(0.08, 0.42, desired.distance_to(_stride_velocity) / max_speed)
	_local = _stride_velocity.normalized()
	var stride_speed := _stride_velocity.length()
	var ratio := clampf(stride_speed / max_speed, 0.0, 1.0)
	_hz = lerpf(0.82, GameData.view("gait_hz"), ratio)
	rig.stride(_local * ratio, _hz * lerpf(1.33, 0.67, ratio))


## Queues an animation plan from ActionAnimator.plan() (optional "facing").
func queue_action(plan: Dictionary) -> void:
	_pending.append(plan)


## Starts every queued action whose start time has been reached on screen.
func update_actions(view_time: float) -> void:
	pose.undo()
	_dt = clampf(view_time - _time, 0.0, 0.1) if _time >= 0.0 else 0.0
	_time = view_time
	var still: Array[Dictionary] = []
	for plan in _pending:
		if view_time >= float(plan["start"]) and plan.get("overlay", false):
			if view_time < float(plan["start"]) + float(plan["duration"]):
				reaction = plan
				_reaction_local = Vector2.ZERO
				# The carrier stops shielding to play the ball on: back to running.
				if plan["action"] == "dribble" and gesture.get("action", "") == "shield":
					_busy_until = view_time
		elif view_time >= float(plan["start"]):
			if view_time < float(plan["start"]) + float(plan["duration"]):
				gesture = plan
				pose.reset()
				rig.sample_gesture(plan, view_time - float(plan["start"]))
				var expression := String({"celebrate":"joy", "dejected":"sad", "shot":"fierce"}.get(plan["action"], "focused"))
				if rig.expression != expression:
					rig.set_expression(expression)
				_busy_until = float(plan["start"]) + float(plan["duration"])
				_gesture_facing = plan.get("facing", Vector2.ZERO)
		else:
			still.append(plan)
	_pending = still
	if not reaction.is_empty() and view_time >= float(reaction.start) + float(reaction.duration):
		reaction = {}
	if _busy_until > 0.0 and view_time >= _busy_until:
		_busy_until = -1.0
		_gesture_facing = Vector2.ZERO
		rig.play_state("run", 0.1)
		gesture = {}
		rig.set_expression("neutral")


# The simulation confirmed the touch of a slide or a standing tackle at `at`.
# The boot is timed on it, and the shown ball meets the boot there.
func register_contact(at: float) -> void:
	for plan in _pending + [gesture]:
		if plan.get("action", "") in ["slide", "tackle"] and absf(float(plan.contact_at) - at) < 0.6:
			plan["contact_at"] = at
			plan["won"] = true


## Shown ball near a confirmed tackle contact: drawn onto the tackling boot.
func tackle_contact(ball: Vector3) -> Vector3:
	if gesture.is_empty() or not gesture.get("won", false) or not gesture.action in ["slide", "tackle"]:
		return ball
	var age := _time - float(gesture.contact_at)
	var window := GameData.view("tackle_contact_window")
	if absf(age) >= window:
		return ball
	var boot := rig.anchor_position(str(gesture.foot) + "_foot")
	var radius := GameData.view("ball_radius")
	var meet := boot + (ball - boot).normalized() * (radius + GameData.view("boot_contact_offset"))
	meet.y = maxf(meet.y, radius)
	if meet.distance_to(ball) > GameData.view("tackle_contact_reach"):
		return ball
	return ball.lerp(meet, 1.0 - smoothstep(0.0, window, absf(age)))


# The delayed view lets a runner set the shoulder just before impact.
func prepare_contact(at: float, impulse: Vector2) -> void:
	_brace_at = at
	_brace_normal = -impulse.normalized()


# The simulation has already resolved the catch before this delayed frame.
# Blend only around a confirmed contact. Missed shots keep their exact path.
func register_save(at: float, parried: bool) -> void:
	_save_time = at
	_parry = parried


func save_contact(ball: Vector3) -> Vector3:
	var age := _time - _save_time
	var window := 0.075 if age < 0.0 else 0.052
	if absf(age) >= window or (age > 0.0 and not _parry):
		return ball
	var meet := gloves()
	if _parry:
		var left := rig._bone_world("hand_l")
		var right := rig._bone_world("hand_r")
		var palm := left if ball.distance_squared_to(left) < ball.distance_squared_to(right) else right
		meet = palm + Vector3(_heading.x, 0.0, _heading.y) * GameData.view("ball_radius")
		meet.y = maxf(meet.y, GameData.view("ball_radius"))
	return ball.lerp(meet, 1.0 - smoothstep(0.0, window, absf(age)))


func gloves() -> Vector3:
	var centre := (rig._bone_world("hand_l") + rig._bone_world("hand_r")) * 0.5
	if gesture.get("action", "") == "roll_out":
		centre = rig._bone_world("hand_r")
	centre.y = maxf(centre.y, GameData.view("ball_radius"))
	return centre


func animate(ball: Vector3, defending := false, holding := false, calling := false, impact := Vector2.ZERO, lean := Vector2.ZERO) -> void:
	rig.animation_tree.advance(_dt)
	var cycle := fposmod(_time + _rhythm * _blink_period, _blink_period)
	rig.blink(gesture.is_empty() and cycle > _blink_period - 0.105)
	var target := ball
	if not gesture.is_empty() and gesture.has("aim"):
		target = gesture["aim"]
	pose.gaze(target, _dt, _lean)
	_signal_weight = move_toward(_signal_weight, 1.0 if calling else 0.0, _dt * 6.0)
	# Shoulder to shoulder: ease in and out, never snap.
	if not lean.is_zero_approx():
		_lean_local = Vector2(-_heading.cross(lean), _heading.dot(lean))
	_lean_weight = move_toward(_lean_weight, clampf(lean.length(), 0.0, 1.0), _dt * 5.0)
	if gesture.is_empty():
		var ready := 1.0 - smoothstep(0.45, 0.90, _speed / max_speed) if defending and not holding else 0.0
		_stance = lerpf(_stance, ready, 1.0 - exp(-_dt * 14.0))
		if _stance > 0.01:
			if _keeper:
				pose.ready_stance(_stance)
			else:
				pose.jockey(_stance, _local.x)
		pose.stride(_local, _stride_velocity.length(), _dt, _hz, _plant_weight)
		if not holding:
			pose.balance(_local, _stride_velocity.length() / max_speed, _drive, _time + _rhythm * 3.0, _stance, _signal_weight)
		if _lean_weight > 0.01 and not holding and not _keeper:
			pose.shoulder_duel(_lean_local, _lean_weight, _time)
		if not reaction.is_empty():
			var dir: Vector2 = reaction.get("dir", Vector2.ZERO)
			if _reaction_local.is_zero_approx():
				_reaction_local = Vector2(-_heading.cross(dir), _heading.dot(dir))
			var t := clampf((_time - float(reaction.start)) / float(reaction.duration), 0.0, 1.0)
			if reaction.action == "stumble":
				pose.stumble(_reaction_local, t, float(reaction.get("severity", 1.0)))
			elif reaction.action == "hurdle":
				pose.hurdle(t, float(reaction.get("side", 1.0)))
			elif reaction.action == "dribble":
				pose.touch(_time - float(reaction.contact_at), String(reaction.foot), ball, float(reaction.contact_at))
		var age := _time - _brace_at
		if age >= -0.115 and age < 0.075 and not holding:
			var brace := smoothstep(-0.115, -0.01, age) * (1.0 - smoothstep(0.0, 0.075, age))
			pose.set_shoulder(-_heading.cross(_brace_normal), brace)
		if not impact.is_zero_approx() and not holding:
			pose.absorb(Vector2(-_heading.cross(impact), _heading.dot(impact)))
		if holding:
			pose.cradle(1.0)
		elif _signal_weight > 0.0:
			pose.signal_pass(_signal_weight, _time)
	elif gesture.action == "dive":
		pose.dive(gesture, _time, holding, ball, _save_time)
	elif gesture.action == "roll_out":
		pose.distribute(_time - float(gesture.contact_at))
	elif gesture.action == "save":
		pose.gather(gesture, _time, holding)
	elif gesture.has("move"):
		var progress := clampf((_time - float(gesture.start)) / float(gesture.duration), 0.0, 1.0)
		pose.duel(gesture.move, float(gesture.get("side", 1.0)), progress, ball)
	elif gesture.action == "slide":
		pose.slide(gesture, _time, ball)
	elif gesture.action == "fall":
		if not gesture.has("push_local"):
			var dir: Vector2 = gesture.get("dir", Vector2.ZERO)
			gesture["push_local"] = Vector2(-_heading.cross(dir), _heading.dot(dir))
		pose.fall(gesture, _time)
	elif gesture.action == "tackle":
		pose.challenge(gesture, _time - float(gesture.contact_at), ball)
	elif gesture["variant"] != "":
		pose.strike(gesture, _time - float(gesture["contact_at"]))
	# A touch while a reception, a shield or a feint is still on screen:
	# the boot still goes to the ball.
	if not gesture.is_empty() and reaction.get("action", "") == "dribble" and String(gesture.get("action", "")) in TOUCH_OVER:
		pose.touch(_time - float(reaction.contact_at), String(reaction.foot), ball, float(reaction.contact_at))


# Match the strike pose in the horizontal plane. The right boot is
# towards +Z when facing +X. Height and width scale independently.
func strike_point(origin: Vector2, dir: Vector2, foot: String, style: Dictionary, strike_height := 0.0) -> Vector2:
	var axes := rig.skeleton.global_basis
	var side := 1.0 if foot == "right" else -1.0
	var reach := (float(style.reach) - pose.volley_retraction(strike_height)) * axes.z.length() + GameData.view("ball_radius") + GameData.view("boot_contact_offset")
	var lateral := side * axes.x.length() * (0.17 + float(style.open) * 0.085)
	return origin + dir * reach + Vector2(-dir.y, dir.x) * lateral


func touch_ball(ball: Vector3) -> Vector3:
	if gesture.is_empty() or gesture["variant"] == "":
		return ball
	var age := _time - float(gesture["contact_at"])
	var weight := 1.0 - smoothstep(0.0, GameData.view("kick_prepare"), absf(age))
	var departure: Vector3 = gesture["ball_velocity"] if age >= 0.0 and gesture["action"] != "control" else Vector3.ZERO
	if age < 0.0 and (gesture["action"] == "control" or gesture.get("first_time", false)):
		departure = gesture["incoming"]
	var rest: Vector3 = gesture["rest"]
	# Keep the arrival independent of the moving boot. The volley changes
	# direction only at impact, while a trap gives with the ball.
	if age >= 0.0 and gesture.action == "control":
		var give := pose.cushion(gesture, age) * rig.skeleton.global_basis.z.length()
		rest -= Vector3(_gesture_facing.x, 0, _gesture_facing.y) * give
		return ball + (rest - gesture.at_impact) * weight
	var target := rest + departure * age
	target.y = maxf(target.y, GameData.view("ball_radius"))
	return ball.lerp(target, weight)


## True while a gesture is playing.
func is_busy() -> bool:
	return _busy_until > 0.0


## Forgets queued and playing gestures (the shown time jumps: replay).
func clear_actions() -> void:
	_pending.clear()
	reaction = {}
	_lean_weight = 0.0
	_save_time = -100.0
	_brace_at = -100.0
	pose.reset()
	_heading = Vector2.ZERO
	_signal_weight = 0.0
	_stance = 0.0
	_drive = 0.0
	_stride_initialized = false
	_stride_velocity = Vector2.ZERO
	_speed = 0.0
	_lean = 0.0
	_time = -1.0
	gesture = {}
	rig.set_expression("neutral")
	_busy_until = -1.0
	_gesture_facing = Vector2.ZERO
	rig.play_state("run", 0.05)


## Pending plans (tests).
func pending_count() -> int:
	return _pending.size()
