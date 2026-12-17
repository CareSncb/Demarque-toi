extends RefCounted
## Analytic two-link leg solve in the local space of the Quaternius skeleton.
## +Z faces the opponent, +X is the player's left. No simulation writes.

var sk: Skeleton3D
var bones := {}
var originals := {}
var _look := 0.0
var _plants := {}
var _phase := 0.0
var support_fraction := 0.0


func setup(skeleton: Skeleton3D) -> void:
	sk = skeleton
	for i in sk.get_bone_count():
		bones[String(sk.get_bone_name(i))] = i


func reset() -> void:
	_plants.clear()
	_phase = 0.0
	_look = 0.0
	undo()


# Remove the previous procedural layer before advancing the base clip.
func undo() -> void:
	for i: int in originals:
		sk.set_bone_pose(i, originals[i])
	originals.clear()


func _place(i: int, pose: Transform3D, weight: float) -> void:
	if not originals.has(i):
		originals[i] = sk.get_bone_pose(i)
	var current := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, current.interpolate_with(pose, weight))


func _turn(name: String, axis: Vector3, angle: float, weight: float) -> void:
	var i := int(bones[name])
	var pose := sk.get_bone_global_pose(i)
	pose.basis = Basis(axis, angle) * pose.basis
	_place(i, pose, weight)


func _aim(i: int, child: int, target: Vector3, weight: float) -> void:
	var pose := sk.get_bone_global_pose(i)
	var from := sk.get_bone_global_pose(child).origin - pose.origin
	var to := target - pose.origin
	if to.length_squared() < 0.000001:
		return
	pose.basis = Basis(Quaternion(from.normalized(), to.normalized())) * pose.basis
	_place(i, pose, weight)


func _leg(side: String, toe: Vector3, yaw: float, weight: float, pitch := 0.0) -> void:
	var hip := int(bones["thigh_" + side])
	var knee := int(bones["calf_" + side])
	var ankle := int(bones["foot_" + side])
	var tip := int(bones["ball_" + side])
	var root := sk.get_bone_global_pose(hip).origin
	var length_a := sk.get_bone_rest(knee).origin.length()
	var length_b := sk.get_bone_rest(ankle).origin.length()
	var sole := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * sk.get_bone_global_rest(ankle).basis
	var target := toe - sole * sk.get_bone_rest(tip).origin
	var axis := root.direction_to(target)
	var d := clampf(root.distance_to(target), absf(length_a - length_b) + 0.001, length_a + length_b - 0.001)
	var along := (length_a * length_a - length_b * length_b + d * d) / (2.0 * d)
	var bend := Vector3.BACK.rotated(Vector3.UP, yaw * 0.55).slide(axis).normalized()
	var joint := root + axis * along + bend * sqrt(maxf(0.0, length_a * length_a - along * along))
	_aim(hip, knee, joint, weight)
	_aim(knee, ankle, target, weight)
	_place(ankle, Transform3D(sole, sk.get_bone_global_pose(ankle).origin), weight)


func gaze(world_target: Vector3, dt: float, lean: float) -> void:
	var local := sk.to_local(world_target)
	var limit := GameData.view("head_turn_limit")
	var yaw := clampf(atan2(local.x, local.z), -limit, limit)
	_look = lerpf(_look, yaw, 1.0 - exp(-dt * GameData.view("gaze_response")))
	_turn("spine_01", Vector3.BACK, lean, 1.0)
	_turn("Head", Vector3.UP, _look, 1.0)


func stride(direction: Vector2, speed: float, dt: float, hz: float, plant_weight := 1.0) -> void:
	_phase = fposmod(_phase + dt * hz, 1.0)
	if speed < 0.15:
		_plants.clear()
		return
	var run := smoothstep(0.9, 5.2, speed)
	var amount := smoothstep(0.15, 0.8, speed)
	var distance := speed / (hz * sk.global_basis.y.length())
	var hold := lerpf(0.51, GameData.view("stance_fraction"), run)
	# Shorten ground contact as stride length exceeds the leg's reach.
	var lateral := absf(direction.x)
	var limit := lerpf(GameData.view("max_step_reach"), 0.225, lateral)
	support_fraction = minf(hold, 2.0 * limit / distance)
	hold = support_fraction
	var reach := distance * hold * 0.5
	var travel := Vector3(-direction.x, 0, direction.y) * reach
	# Two compressions per cycle, centred between touchdown and toe-off.
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	var bounce := 0.5 - 0.5 * cos(2.0 * TAU * (_phase - hold * 0.5))
	hips.origin.y = 0.875 - 0.060 * run - 0.065 * lateral + bounce * lerpf(0.025, 0.061, run)
	_place(pelvis, hips, amount)
	for side: String in ["l", "r"]:
		var t := fposmod(_phase + (0.5 if side == "r" else 0.0), 1.0)
		var offset := (0.118 + lateral * 0.157) * (1.0 if side == "l" else -1.0)
		var toe := Vector3(offset, 0.017, 0.075)
		var roll := 0.0
		if t < hold:
			roll = 0.46 * smoothstep(0.5, 1.0, t / hold)
			var contact := toe + travel * (1.0 - 2.0 * t / hold)
			if not _plants.has(side) or plant_weight <= 0.0:
				_plants[side] = sk.to_global(contact)
			elif plant_weight < 1.0:
				_plants[side] = sk.to_global(contact).lerp(_plants[side], plant_weight)
			toe = sk.to_local(_plants[side])
		else:
			var u := (t - hold) / (1.0 - hold)
			_plants.erase(side)
			# Match the ground velocity at both ends of the airborne arc.
			var arc := smoothstep(0.0, 1.0, u)
			var recovery := (arc - u) * (1.0 - hold) / hold
			# Limit backswing and avoid crossing boots during defensive shuffles.
			var clearance := lerpf(0.27, 0.08, lateral)
			toe += travel * (2.0 * arc - 1.0 + clearance * tanh(2.0 * recovery / clearance))
			# Heel rises first, then the knee drives forward and the sole flattens.
			roll = 0.46 * (1.0 - smoothstep(0.16, 0.77, u)) + run * 0.43 * sin(PI * minf(u * 1.6, 1.0))
			toe.y += sin(PI * u) * lerpf(0.09, 0.32, run) * (1.0 + 0.32 * cos(PI * u))
		_leg(side, toe, 0.0, amount, roll * amount)


# The opposite shoulder travels with the leading foot. Leave the leg
# chains alone so a planted boot stays fixed throughout the rotation.
func balance(direction: Vector2, speed_ratio: float, drive: float, clock: float, stance: float, signal_weight: float) -> void:
	var running := smoothstep(0.04, 0.88, speed_ratio)
	var wave := cos(TAU * (_phase + 0.25 - support_fraction * 0.5))
	var swing := wave * running * direction.y
	var breath := sin(clock * 2.65) * 0.021 * (1.0 - running)
	var tilt := (running * 0.105 + drive * 0.014) * direction.y + breath
	_turn("spine_01", Vector3.RIGHT, tilt, 1.0)
	_turn("spine_02", Vector3.UP, -swing * 0.14 - direction.x * running * 0.08, 1.0)
	_turn("Head", Vector3.RIGHT, -tilt * 0.72, 1.0)
	_turn("Head", Vector3.UP, swing * 0.095, 1.0)
	var weight := smoothstep(0.035, 0.23, speed_ratio) * 0.91 * (1.0 - stance) * (1.0 - signal_weight)
	if weight < 0.01:
		return
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		var forward := -x * swing
		var palm := Vector3(x * (0.3 - forward * 0.065), 0.86 + 0.14 * running + 0.19 * forward + 0.10 * forward * forward, 0.09 + 0.08 * running + 0.34 * forward)
		_reach_arm(side, palm, weight)


# Anchor once in pitch coordinates. Let the heel rise as the hips pass over it.
func _brace(side: String, origin: Vector3, weight: float, roll: float) -> void:
	if weight <= 0.0:
		_plants.erase("brace")
		return
	if not _plants.has("brace"):
		_plants["brace"] = sk.to_global(origin)
	var fixed := sk.to_local(_plants["brace"])
	_leg(side, fixed, 0.0, weight, roll)


func challenge(plan: Dictionary, elapsed: float, ball: Vector3) -> void:
	var side := 1.0 if plan.foot == "left" else -1.0
	var load_up := smoothstep(-0.15, -0.035, elapsed)
	var release := smoothstep(0.04, 0.32, elapsed)
	var weight := load_up * (1.0 - release)
	var extension := smoothstep(-0.115, 0.0, elapsed) * (1.0 - release)
	# Lunge when the ball is beyond a standing leg's reach: the hips travel.
	if elapsed <= 0.0 or not _plants.has("lunge"):
		_plants["lunge"] = clampf((sk.to_local(ball).length() - 0.62) / 0.45, 0.0, 1.0)
	var lunge: float = _plants["lunge"]
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin = Vector3(-side * 0.07, 0.78 - (0.09 + 0.13 * lunge) * extension, (0.10 + 0.30 * lunge) * extension)
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, 0.32, weight)
	_turn("spine_02", Vector3.UP, -side * 0.31, weight)
	_turn("Head", Vector3.RIGHT, -0.22, weight)
	# Stop tracking at impact so a deflected ball never pulls the leg backwards.
	if elapsed <= 0.0 or not _plants.has("poke"):
		var local := sk.to_local(ball)
		var reach := clampf(local.z - 0.07, 0.31, 0.84 + 0.36 * lunge)
		_plants["poke"] = Vector3(side * clampf(side * local.x, 0.04, 0.30), clampf(local.y - 0.02, 0.07, 0.16), reach)
	var toe := Vector3(side * 0.15, 0.055, 0.12).lerp(_plants["poke"], extension)
	toe.y += 0.09 * sin(extension * PI)
	_leg("l" if side > 0 else "r", toe, -side * 0.46, weight, -0.12 * extension)
	_brace("r" if side > 0 else "l", Vector3(-side * 0.22, 0.025, 0.21 + 0.18 * lunge), weight, release * 0.52)
	# Arms balance the lunge: the poking side's arm swings back, the other forward.
	_reach_arm("r" if side > 0 else "l", Vector3(-side * 0.50, 0.95, 0.30), weight * 0.7)
	_reach_arm("l" if side > 0 else "r", Vector3(side * 0.55, 0.92, -0.12), weight * 0.7)


## Dribble touch over the running clip: the boot of `foot` meets the ball at
## the touch (age 0) with the inside of the foot, then lets it go.
func touch(age: float, foot: String, ball: Vector3, contact_at: float) -> void:
	var lead := GameData.view("touch_lead")
	var follow := GameData.view("touch_follow")
	var weight := smoothstep(-lead, -lead * 0.25, age) * (1.0 - smoothstep(0.0, follow, age))
	if weight <= 0.0:
		return
	var side := 1.0 if foot == "left" else -1.0
	# Track the ball until the touch, then keep the boot where it met it.
	if age <= 0.0 or not is_equal_approx(float(_plants.get("touch_at", -1.0)), contact_at):
		var local := sk.to_local(ball)
		# Body still turning, ball behind it: no reach backwards.
		if local.z < GameData.view("touch_min_ahead"):
			_plants["touch_at"] = -1.0
			return
		# The inside of the boot meets the ball's near side, not its centre.
		var near := Vector2(local.x, local.z).normalized() * GameData.view("touch_surface")
		_plants["touch_toe"] = Vector3(clampf(local.x - near.x + side * 0.03, -0.32, 0.32), clampf(local.y, 0.06, 0.16), clampf(local.z - near.y, 0.12, 0.86))
		_plants["touch_at"] = contact_at
	if not _plants.has("touch_toe") or not is_equal_approx(float(_plants.get("touch_at", -1.0)), contact_at):
		return
	var toe: Vector3 = _plants["touch_toe"]
	_leg("l" if side > 0 else "r", toe, -side * 0.42, weight)
	_turn("spine_02", Vector3.UP, -side * 0.12, weight)


## The base clip supplies the turn and steps. Align the free boot to the
## live ball in skeleton space, leaving the planted leg on the original clip.
func duel(move: String, exit_side: float, t: float, ball: Vector3) -> void:
	var spec: Dictionary = GameData.read("view_tuning.json").duel_variants[move]
	var weight := smoothstep(0.0, 0.21, t) * (1.0 - smoothstep(0.71, 1.0, t))
	var side := -exit_side
	var fake := sin(TAU * t)
	var lean := -side * float(spec.lean) * fake
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y = 0.84 - 0.045 * sin(t * PI)
	hips.origin.x = lean * 0.21
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.BACK, lean, weight)
	_turn("spine_02", Vector3.UP, -side * fake * 0.36, weight)
	_turn("Head", Vector3.BACK, -lean * 0.55, weight)
	if move == "roulette":
		# Keep the original root rotation, including the switch between the soles.
		_turn("spine_01", Vector3.RIGHT, 0.23, weight)
		return
	if move == "body_feint":
		# Shoulder dropped to the fake side, weight shifted, the ball untouched.
		_turn("spine_02", Vector3.BACK, lean * 0.8, weight)
		_brace("r" if side > 0 else "l", Vector3(-side * 0.30, 0.025, 0.18), weight * sin(t * PI), 0.3)
		return
	var arm := "r" if side > 0 else "l"
	var upper := int(bones["upperarm_" + arm])
	var outward := Vector3(-side, -0.5, 0.35 * fake)
	_aim(upper, bones["lowerarm_" + arm], sk.get_bone_global_pose(upper).origin + outward, weight * 0.8)
	if move == "shield":
		_turn("spine_02", Vector3.UP, side * 0.65, weight)
		return
	var local := sk.to_local(ball)
	var toe := Vector3(clampf(local.x, -0.22, 0.22), 0.07, clampf(local.z, 0.04, 0.52))
	var sweep := smoothstep(0.14, 0.70, t)
	var arc := sin(sweep * PI)
	var yaw := 0.0
	match move:
		"nutmeg":
			# Poke with the toe, low, straight through the defender's legs.
			toe.z = lerpf(0.18, 0.62, sweep)
			toe.y = 0.06 + 0.03 * arc
			toe.x *= 1.0 - sweep
			yaw = 0.0
		"stepover":
			toe.x += side * lerpf(-0.15, 0.32, sweep)
			toe.y += 0.30 * arc
			toe.z += 0.14 * arc
			yaw = side * arc * 0.56
		"elastico", "hook_out":
			toe.x += side * 0.14 * cos(sweep * PI)
			toe.y += 0.05 * arc
			toe.z -= 0.09
			yaw = side * (0.50 - sweep)
		"cutback", "hook_in":
			toe.z = lerpf(0.48, -0.19, sweep)
			toe.y += 0.19 * arc
			toe.x = side * (0.18 + arc * 0.13)
			yaw = side * 0.78 * arc
	_leg("l" if side > 0 else "r", toe, yaw, weight)
	# Plant the other foot during the sweep. Release before the next running step.
	var brace := smoothstep(0.13, 0.29, t) * (1.0 - smoothstep(0.48, 0.68, t))
	_brace(arm, Vector3(-side * 0.17, 0.025, 0.36), brace, 0.48 * smoothstep(0.37, 0.61, t))


# Shared by the boot target and the displayed ball, in skeleton space.
func volley_retraction(height: float) -> float:
	return height * 0.23


func cushion(plan: Dictionary, elapsed: float) -> float:
	var incoming: Vector3 = plan.incoming
	var velocity: Vector2 = plan.velocity
	var pace := (Vector2(incoming.x, incoming.z) - velocity).length()
	var depth := lerpf(0.045, 0.15, smoothstep(1.0, 12.0, pace))
	# Offer the inside of the boot, then absorb the pass with a bent knee.
	return depth * sin(clampf(elapsed / 0.105, -1.0, 1.0) * PI * 0.5)


func strike(plan: Dictionary, elapsed: float) -> void:
	var style: Dictionary = GameData.read("view_tuning.json")["strike_variants"][plan["variant"]]
	var left: bool = plan["foot"] == "left"
	var sign_x := 1.0 if left else -1.0
	var prepare := GameData.view("kick_prepare")
	var shooting: bool = plan.action == "shot"
	var follow := GameData.view("shot_follow" if shooting else "kick_follow")
	var factor := smoothstep(-prepare, -prepare * 0.25, elapsed) * (1.0 - smoothstep(follow * 0.48, follow, elapsed))
	var swing := sin(clampf(elapsed / prepare, -1.0, 1.0) * PI * 0.5)
	var control: bool = plan["action"] == "control"
	var reach := float(style["reach"]) + float(style["swing"]) * swing * (-1.0 if control else 0.65)
	var lift := float(style["lift"]) + swing * swing * float(style["swing"]) * 0.55
	var toe := Vector3(sign_x * (0.17 + float(style["open"]) * 0.085), lift, reach)
	var wind := 1.0 - smoothstep(-prepare * 0.65, 0.0, elapsed)
	var finish := sin(PI * clampf(elapsed / follow, 0.0, 1.0))
	if shooting:
		# Swing through impact, peak before mid-recovery, then fold the knee.
		var phase := clampf(elapsed / follow, 0.0, 1.0)
		finish = sin(PI * (1.0 - pow(1.0 - phase, 1.65)))
		var drive: bool = plan.variant == "power"
		var curl: bool = plan.variant == "curve"
		# Accelerate through the ball. Match the forward speed of the
		# backswing arc at impact, then let the knee fold on recovery.
		var arc := 1.15 if drive else 0.85
		var draw := prepare * 0.74
		var loading := sin(PI * 0.5 * clampf(-elapsed / draw, 0.0, 1.0))
		var speed := arc * PI * 0.5 / draw
		var extension := 0.26 * (1.0 - exp(-speed * maxf(elapsed, 0.0) / 0.26))
		toe.z = float(style.reach) - arc * loading + extension
		toe.y = float(style.lift) + wind * 0.34 + finish * (0.58 if drive else 0.38)
		toe.x += sign_x * (wind * 0.08 - finish * (0.48 if curl else 0.18))
		if plan.get("first_time", false):
			var height := float(plan.strike_height)
			toe.y += height * (1.0 - 0.85 * finish) * (1.0 - 0.45 * wind)
			toe.z += loading * 0.24 - volley_retraction(height)
			_turn("spine_02", Vector3.RIGHT, -height * 0.25, factor)
		var recover := smoothstep(0.39, 0.91, phase)
		toe = toe.lerp(Vector3(sign_x * 0.16, 0.04, 0.32), recover)
		_turn("Head", Vector3.RIGHT, 0.17 * wind - 0.10 * finish, factor)
	elif control:
		toe.z = float(style.reach) - cushion(plan, elapsed)
		toe.y = float(style.lift) + 0.045 * wind
	else:
		# A pass has a shorter, lower follow-through than a shot.
		var contact_phase := clampf(elapsed / (prepare * 0.54), -1.0, 1.0)
		var pass_swing := sin(PI * 0.5 * contact_phase)
		toe.z = float(style.reach) + float(style.swing) * 0.72 * pass_swing
		toe.y = float(style.lift) + float(style.swing) * 0.35 * pass_swing * pass_swing
		var settle := smoothstep(0.35, 0.95, elapsed / follow)
		toe = toe.lerp(Vector3(sign_x * 0.16, 0.04, 0.24), settle)
	var pelvis := int(bones["pelvis"])
	var pose := sk.get_bone_global_pose(pelvis)
	pose.origin = Vector3(-sign_x * 0.04, 0.865, 0.02)
	if shooting:
		pose.origin.y += -0.055 * wind + 0.055 * finish
		pose.basis = Basis(Vector3.UP, sign_x * (finish * 0.43 - wind * 0.30)) * pose.basis
	_place(pelvis, pose, factor)
	if shooting:
		_turn("spine_01", Vector3.RIGHT, 0.30 * finish - 0.16 * wind, factor)
	_turn("spine_01", Vector3.BACK, sign_x * float(style["lean"]), factor)
	_turn("spine_02", Vector3.UP, sign_x * (0.23 + swing * 0.26), factor)
	for arm: String in ["l", "r"]:
		var i := int(bones["upperarm_" + arm])
		var outward := 1.0 if arm == "l" else -1.0
		var counter := outward != sign_x
		var dir := Vector3(outward * (0.95 if counter else 0.48), -0.55, (0.3 if counter else -0.45))
		if shooting:
			dir.y += (0.48 if counter else 0.20) * (wind + finish)
			dir.z += (1.0 if counter else -1.0) * (wind - finish)
		_aim(i, bones["lowerarm_" + arm], sk.get_bone_global_pose(i).origin + dir, factor)
		if shooting:
			var elbow := int(bones["lowerarm_" + arm])
			var hand := int(bones["hand_" + arm])
			var forearm := Vector3(outward * 0.42, -0.66 + 0.28 * finish, dir.z + 0.60)
			_aim(elbow, hand, sk.get_bone_global_pose(elbow).origin + forearm, factor * 0.72)
	var pitch := (0.76 * wind + 0.24 * finish) if shooting else 0.0
	_leg("l" if left else "r", toe, sign_x * float(style["open"]), factor, pitch)
	var support := Vector3(-sign_x * 0.17, 0.017, 0.09)
	var window := GameData.view("plant_window")
	support -= sk.global_basis.inverse() * Vector3(plan["velocity"].x, 0, plan["velocity"].y) * clampf(elapsed, -window, window)
	var release := smoothstep(window * 0.4, follow * 0.72, elapsed)
	var stance := "r" if left else "l"
	if shooting:
		# Transfer the pivot to a recovery step before the old anchor goes out of reach.
		if not _plants.has("brace"):
			_plants["brace"] = sk.to_global(support)
		var anchor := sk.to_local(_plants["brace"])
		anchor.z = clampf(anchor.z, -0.29, 0.43)
		anchor.x = clampf(anchor.x, -0.34, 0.34)
		var landing := Vector3(-sign_x * 0.16, 0.024, 0.14)
		support = anchor.lerp(landing, release)
		support.y += 0.065 * sin(PI * release)
		_leg(stance, support, 0.0, factor, 0.28 * sin(PI * release))
	else:
		_brace(stance, support, factor, release * 0.32)


# Both hands aim in skeleton coordinates, with elbows slightly outside the torso.
func _reach_arm(side: String, target: Vector3, weight: float) -> void:
	var arm := int(bones["upperarm_" + side])
	var elbow := int(bones["lowerarm_" + side])
	var hand := int(bones["hand_" + side])
	var shoulder := sk.get_bone_global_pose(arm).origin
	var bend := Vector3(0.11 if side == "l" else -0.11, -0.15, 0)
	var flex := 1.0 - smoothstep(0.28, 0.65, shoulder.distance_to(target))
	_aim(arm, elbow, shoulder.lerp(target, 0.5) + bend * flex, weight)
	_aim(elbow, hand, target, weight)


# A defender stays half turned, with one foot ahead, arms near the sides.
func jockey(weight: float, across: float) -> void:
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y -= 0.052
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, 0.14, weight)
	_turn("spine_02", Vector3.UP, 0.19 * across, weight)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_reach_arm(side, Vector3(x * 0.42, 0.87, 0.08 - x * across * 0.15), weight * 0.7)
		_leg(side, Vector3(x * 0.19, 0.02, 0.07 + x * 0.16), x * 0.12, weight)


# Bring the shoulder in on a side challenge, without shifting the root.
func set_shoulder(side: float, weight: float) -> void:
	var turn := side * weight
	_turn("spine_01", Vector3.BACK, -0.26 * turn, 1.0)
	_turn("spine_02", Vector3.UP, -0.22 * turn, 1.0)
	_turn("Head", Vector3.BACK, 0.18 * turn, 1.0)
	var arm := "l" if side > 0 else "r"
	_reach_arm(arm, Vector3(signf(side) * 0.29, 0.96, 0.3), absf(turn))


# Torso gives with the impact while the feet remain on their planted targets.
func absorb(push: Vector2) -> void:
	var force := push.limit_length(4.0)
	_turn("spine_01", Vector3.BACK, -force.x * 0.085, 1.0)
	_turn("spine_02", Vector3.RIGHT, force.y * 0.061, 1.0)
	_turn("Head", Vector3.BACK, force.x * 0.04, 1.0)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_reach_arm(side, Vector3(x * 0.65, 1.04, 0.22), force.length() * 0.22)


func gather(plan: Dictionary, clock: float, caught: bool) -> void:
	var age := clock - float(plan.contact_at)
	var reach := smoothstep(-0.15, 0.0, age)
	var tuck := smoothstep(0.0, 0.24, age)
	var height := float(plan.get("catch_height", 0.95)) / sk.global_basis.y.length()
	var low := 1.0 - smoothstep(0.32, 1.08, height)
	var weight := reach * (1.0 - tuck)
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y -= 0.32 * low
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, 0.72 * low, weight)
	_turn("Head", Vector3.RIGHT, -0.37 * low, weight)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_leg(side, Vector3(x * 0.24, 0.02, 0.08 + x * 0.19), x * 0.12, weight)
		_reach_arm(side, Vector3(x * 0.10, maxf(0.18, height), 0.54), weight)
	if caught:
		cradle(tuck)


func ready_stance(weight: float) -> void:
	if weight <= 0.0:
		return
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y -= 0.07
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, 0.18, weight)
	_turn("Head", Vector3.RIGHT, -0.14, weight)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_reach_arm(side, Vector3(x * 0.51, 0.86, 0.25), weight * 0.82)
		_leg(side, Vector3(x * 0.21, 0.022, 0.11 + x * 0.07), x * 0.16, weight)


# Keep the wrists around a caught ball even when the elbows fold.
func _keeper_arm(side: String, target: Vector3, weight: float) -> void:
	var arm := int(bones["upperarm_" + side])
	var elbow := int(bones["lowerarm_" + side])
	var hand := int(bones["hand_" + side])
	var shoulder := sk.get_bone_global_pose(arm).origin
	var upper := sk.get_bone_rest(elbow).origin.length()
	var lower := sk.get_bone_rest(hand).origin.length()
	var axis := shoulder.direction_to(target)
	var d := clampf(shoulder.distance_to(target), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var along := (upper * upper - lower * lower + d * d) / (2.0 * d)
	var bend := Vector3(0.65 if side == "l" else -0.65, -1.0, -0.42).slide(axis).normalized()
	var joint := shoulder + axis * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	_aim(arm, elbow, joint, weight)
	_aim(elbow, hand, target, weight)


# Project the ball centre into both arms' reach before solving each elbow.
# Clamping each wrist independently can pull the grip apart at full stretch.
func _grip_centre(target: Vector3, offset: Vector3) -> Vector3:
	var centre := target
	for limb: String in ["l", "r"]:
		var shoulder := sk.get_bone_global_pose(bones["upperarm_" + limb]).origin
		var reach := sk.get_bone_rest(bones["lowerarm_" + limb]).origin.length()
		reach += sk.get_bone_rest(bones["hand_" + limb]).origin.length()
		var base := shoulder - offset * (1.0 if limb == "l" else -1.0)
		centre = base + (centre - base).limit_length(reach - 0.005)
	return centre


func cradle(weight: float) -> void:
	var offset := Vector3(0.115, 0, 0)
	var centre := _grip_centre(Vector3(0, 1.04, 0.43), offset)
	_keeper_arm("l", centre + offset, weight)
	_keeper_arm("r", centre - offset, weight)


func distribute(age: float) -> void:
	var swing := smoothstep(-0.15, 0.03, age)
	var recover := smoothstep(0.05, 0.28, age)
	var weight := 1.0 - recover
	_turn("spine_01", Vector3.RIGHT, 0.76 * swing, weight)
	_turn("spine_02", Vector3.UP, 0.36 - 0.65 * swing, weight)
	_reach_arm("r", Vector3(-0.24, 1.0 - swing * 0.86, 0.34 + 0.28 * swing), weight)
	_reach_arm("l", Vector3(0.68, 0.94, 0.36), weight)
	_leg("l", Vector3(0.19, 0.02, 0.43), 0.0, weight)
	_leg("r", Vector3(-0.19, 0.04, -0.25), 0.0, weight, 0.35)


func dive(plan: Dictionary, clock: float, caught: bool, ball: Vector3, saved_at: float) -> void:
	var side := float(plan.side)
	var high := float(plan.high)
	var lead := maxf(0.03, float(plan.contact_at) - float(plan.start))
	var age := clock - float(plan.start)
	# A confirmed touch can precede the predicted crossing of the goal line.
	if saved_at >= float(plan.start) and saved_at < float(plan.contact_at):
		lead = maxf(0.03, saved_at - float(plan.start))
	var flight := smoothstep(0.0, lead, age)
	var landing := lead + lerpf(0.135, 0.265, high)
	var land := smoothstep(lead, landing, age)
	var phase := clampf((age - landing) / maxf(0.1, float(plan.duration) - landing), 0.0, 1.0)
	var kneel := smoothstep(0.0, 0.55, phase)
	var recover := smoothstep(0.34, 1.0, phase)
	var brace := land * (1.0 - recover)
	var power := flight * (1.0 - smoothstep(0.62, 1.0, phase))
	var tilt := lerpf(1.32, 0.42, high) * float(plan.lateral)
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	var height := lerpf(0.35, 1.46, high) + 0.10 * sin(PI * flight)
	var angle := lerpf(tilt, 1.27 * float(plan.lateral), land)
	angle *= 1.0 - 0.68 * kneel - 0.32 * recover
	var rise := 0.30 + 0.21 * kneel + 0.36 * recover
	hips.origin = Vector3(side * lerpf(0.29, 0.13, land) * float(plan.lateral) * (1.0 - kneel), lerpf(height, rise, land), 0.06)
	hips.basis = Basis(Vector3.BACK, -side * angle) * sk.get_bone_global_rest(pelvis).basis
	_place(pelvis, hips, power)
	_turn("Head", Vector3.BACK, side * angle * 0.47, power)
	var hands := Vector3(side * float(plan.lateral) * 1.04, lerpf(0.13, 2.12, high), 0.47)
	# Follow the approaching ball until the save, never chase a deflection.
	var local := sk.to_local(ball)
	if (not caught or absf(clock - saved_at) < 0.001) and age <= lead and local.z > 0.0:
		_plants["gloves"] = Vector3(clampf(local.x, -1.26, 1.26),
			clampf(local.y, 0.14, 2.25), clampf(local.z, 0.28, 0.68))
	if _plants.has("gloves"):
		hands = hands.lerp(_plants["gloves"], smoothstep(0.32, 0.83, flight))
	hands = hands.lerp(Vector3(0.51 * side, 0.36, 0.41), land)
	hands = hands.lerp(Vector3(0.16 * side, 0.73, 0.45), kneel)
	hands = hands.lerp(Vector3(0, 1.04, 0.43), recover)
	# Roll onto the hip, draw the inside knee up and use the free palm to rise.
	_turn("spine_02", Vector3.UP, -side * 0.23, brace)
	var offset := Vector3(0.115, 0, 0).rotated(Vector3.BACK, -side * angle)
	if caught:
		hands = _grip_centre(hands, offset)
	for limb: String in ["l", "r"]:
		var x := 1.0 if limb == "l" else -1.0
		var glove := hands + offset * x
		if not caught and x == side:
			glove = glove.lerp(Vector3(0.52 * side, 0.06, 0.24), brace)
		_keeper_arm(limb, glove, flight if caught else flight * (1.0 - recover))
		var toe := Vector3(-side * angle * 0.49 + x * 0.14, 0.10 + high * (1.0 - land) * 0.35, -0.23 + x * 0.13)
		if x == side:
			toe = toe.lerp(Vector3(-0.18 * side, 0.045, 0.35), brace)
		var step := Vector3(x * 0.20, 0.024, 0.33 if x == side else -0.34)
		toe = toe.lerp(step, kneel)
		toe = toe.lerp(Vector3(x * 0.2, 0.024, 0.15), recover)
		_leg(limb, toe, 0.0, power, 0.45 * power * (1.0 - recover))
	if not caught:
		ready_stance(recover)


func signal_pass(weight: float, clock: float) -> void:
	_reach_arm("l", Vector3(0.55 + 0.09 * sin(clock * 8.0), 1.91, 0.16), weight)


# Four phases timed on the simulation: push-off, glide with the lead boot on
# the ball, braking (heel and trail hand on the turf), then knee and stand.
func slide(plan: Dictionary, clock: float, ball: Vector3) -> void:
	var age := clock - float(plan.start)
	var duration := float(plan.duration)
	var drive := float(plan.get("drive", 0.47))
	var lead_left: bool = plan.get("foot", "right") == "left"
	var s := 1.0 if lead_left else -1.0
	var lead := "l" if lead_left else "r"
	var trail := "r" if lead_left else "l"
	var drop := smoothstep(0.0, 0.11, age)
	var brake := smoothstep(drive - 0.14, drive + 0.04, age)
	var gather := smoothstep(drive + 0.02, drive + 0.21, age)
	var stand := smoothstep(drive + 0.19, duration, age)
	var weight := drop * (1.0 - stand)
	if weight <= 0.0:
		_plants.erase("slide_toe")
		return
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin = Vector3(s * 0.04 * (1.0 - gather), lerpf(0.21, 0.50, gather), lerpf(-0.07, 0.0, gather))
	hips.basis = Basis(Vector3.RIGHT, lerpf(-0.70, 0.12, gather)) * Basis(Vector3.BACK, s * 0.30 * (1.0 - gather)) * sk.get_bone_global_rest(pelvis).basis
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, lerpf(0.30, 0.22, gather), weight)
	_turn("Head", Vector3.RIGHT, 0.38 - gather * 0.5, weight)
	# The lead boot follows the ball until the confirmed touch, then stays put.
	var touch := maxf(0.07, float(plan.contact_at) - float(plan.start))
	if age <= touch or not _plants.has("slide_toe"):
		var local := sk.to_local(ball)
		_plants["slide_toe"] = Vector3(clampf(local.x, -0.40, 0.40), clampf(local.y, 0.06, 0.22), clampf(local.z, 0.40, 1.08))
	var extend := smoothstep(0.0, touch, age)
	var toe := Vector3(s * 0.12, 0.10, 0.28).lerp(_plants["slide_toe"], extend)
	toe = toe.lerp(Vector3(s * 0.16, 0.02, 0.26), gather)
	_leg(lead, toe, -s * 0.16 * (1.0 - gather), weight, -0.45 * (1.0 - gather))
	# Trail leg folded under, heel digging in to brake, then the knee goes down.
	var heel := Vector3(-s * 0.26, 0.055, lerpf(0.38, 0.05, brake))
	heel = heel.lerp(Vector3(-s * 0.19, 0.035, -0.40), gather)
	_leg(trail, heel, s * 0.48 * (1.0 - gather), weight, lerpf(0.0, -0.55, brake) * (1.0 - gather) + 0.85 * gather)
	var palm := Vector3(-s * 0.40, 0.055, lerpf(-0.39, -0.08, brake))
	palm = palm.lerp(Vector3(-s * 0.30, 0.06, 0.12), gather)
	_reach_arm(trail, palm, weight)
	_reach_arm(lead, Vector3(s * 0.62, lerpf(0.71, 0.62, gather), 0.35), weight)


## Shoulder to shoulder: weight goes into the opponent, the near arm stays
## close to the body, the far arm opens for balance. `contact` is local
## (x towards the left shoulder, y forward).
func shoulder_duel(contact: Vector2, weight: float, clock: float) -> void:
	if weight <= 0.01:
		return
	var side := 1.0 if contact.x >= 0.0 else -1.0
	var across := clampf(absf(contact.x) * 1.4, 0.0, 1.0)
	var jostle := sin(clock * 7.3) * 0.25
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.x += side * 0.045 * across
	hips.origin.y -= 0.035
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.BACK, -side * (0.19 + 0.05 * jostle) * across, weight)
	_turn("spine_02", Vector3.UP, side * 0.12 * across, weight)
	_turn("Head", Vector3.BACK, side * 0.11 * across, weight)
	var near := "l" if side > 0.0 else "r"
	var far := "r" if side > 0.0 else "l"
	_reach_arm(near, Vector3(side * 0.24, 0.86, 0.18), weight * 0.85)
	_reach_arm(far, Vector3(-side * 0.64, 1.02 + 0.04 * jostle, 0.04), weight * 0.8)


## Catching steps after a push: the trunk is thrown along the push and pulled
## back over the feet, both arms open. Legs keep the running cycle.
func stumble(push: Vector2, t: float, severity: float) -> void:
	var weight := smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.55, 1.0, t)) * severity
	if weight <= 0.0:
		return
	var jolt := sin(PI * clampf(t / 0.5, 0.0, 1.0))
	var wobble := sin(TAU * t * 1.7) * (1.0 - t)
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y -= 0.065 * jolt
	hips.origin.x += push.x * 0.07 * jolt
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.BACK, -push.x * 0.36 * jolt + wobble * 0.07, weight)
	_turn("spine_01", Vector3.RIGHT, push.y * 0.32 * jolt, weight)
	_turn("Head", Vector3.RIGHT, -push.y * 0.22 * jolt, weight)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		var away := 0.16 if x * push.x < 0.0 else 0.0
		_reach_arm(side, Vector3(x * (0.52 + 0.17 * jolt), 1.0 + (0.24 + away) * jolt, 0.12 - push.y * 0.16), weight)


## Hop over a sliding opponent's legs: knees tucked, arms up, land on the run.
func hurdle(t: float, side: float) -> void:
	var weight := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.78, 1.0, t))
	if weight <= 0.0:
		return
	var hop := sin(PI * clampf((t - 0.05) / 0.72, 0.0, 1.0))
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	hips.origin.y = 0.86 + 0.27 * hop
	_place(pelvis, hips, weight)
	_turn("spine_01", Vector3.RIGHT, 0.18 * hop, weight)
	_turn("spine_01", Vector3.BACK, side * 0.12 * hop, weight)
	_leg("l", Vector3(0.12, 0.02 + 0.40 * hop, 0.04 + 0.26 * hop), 0.0, weight, 0.5 * hop)
	_leg("r", Vector3(-0.12, 0.02 + 0.30 * hop, 0.04 - 0.22 * hop), 0.0, weight, 0.7 * hop)
	_reach_arm("l", Vector3(0.50, 1.02 + 0.30 * hop, 0.16), weight)
	_reach_arm("r", Vector3(-0.50, 1.02 + 0.30 * hop, 0.16), weight)


## A soft fall and a natural recovery. Pushed forward: hands and knees, then a
## lunge. Otherwise: sit down with a hand behind, then roll onto one knee.
func fall(plan: Dictionary, clock: float) -> void:
	var age := clock - float(plan.start)
	var ground := float(plan.ground)
	var duration := float(plan.duration)
	var push: Vector2 = plan.push_local
	var topple := smoothstep(0.0, 0.30, age)
	var kneel := smoothstep(ground, ground + 0.30, age)
	var stand := smoothstep(ground + 0.24, duration, age)
	var weight := topple * (1.0 - stand)
	if weight <= 0.0:
		return
	var side := 1.0 if push.x >= 0.0 else -1.0
	var pelvis := int(bones["pelvis"])
	var hips := sk.get_bone_global_pose(pelvis)
	var rest := sk.get_bone_global_rest(pelvis).basis
	if push.y > 0.35:
		hips.origin = Vector3(0.0, lerpf(0.50, 0.58, kneel), lerpf(-0.06, 0.0, kneel))
		hips.basis = Basis(Vector3.RIGHT, 0.35 * (1.0 - kneel)) * rest
		_place(pelvis, hips, weight)
		_turn("spine_01", Vector3.RIGHT, lerpf(0.78, 0.18, kneel), weight)
		_turn("Head", Vector3.RIGHT, lerpf(-0.58, -0.10, kneel), weight)
		for limb: String in ["l", "r"]:
			var x := 1.0 if limb == "l" else -1.0
			var knee_down := Vector3(x * 0.15, 0.035, -0.44)
			var toe := knee_down
			if limb == "l":
				toe = knee_down.lerp(Vector3(0.16, 0.02, 0.30), kneel)
			_leg(limb, toe, 0.0, weight, 0.85 * (1.0 - kneel) if limb == "l" else 0.85)
			var palm := Vector3(x * 0.24, 0.05, 0.42)
			palm = palm.lerp(Vector3(x * 0.20, 0.52, 0.30) if limb == "l" else Vector3(x * 0.34, 0.06, 0.10), kneel)
			_reach_arm(limb, palm, weight)
	else:
		hips.origin = Vector3(side * 0.06 * (1.0 - kneel), lerpf(0.21, 0.50, kneel), lerpf(-0.12, 0.0, kneel))
		hips.basis = Basis(Vector3.RIGHT, -0.25 * (1.0 - kneel)) * Basis(Vector3.BACK, -side * 0.18 * (1.0 - kneel)) * rest
		_place(pelvis, hips, weight)
		_turn("spine_01", Vector3.RIGHT, lerpf(-0.12, 0.24, kneel), weight)
		_turn("Head", Vector3.RIGHT, lerpf(0.10, -0.08, kneel), weight)
		var down := "l" if side > 0.0 else "r"
		for limb: String in ["l", "r"]:
			var x := 1.0 if limb == "l" else -1.0
			var seated := Vector3(x * 0.17, 0.06, 0.50)
			var toe := seated.lerp(Vector3(x * 0.19, 0.035, -0.40) if limb == down else Vector3(x * 0.16, 0.02, 0.26), kneel)
			_leg(limb, toe, 0.0, weight, 0.85 * kneel if limb == down else 0.0)
			var palm := Vector3(x * 0.30, 0.05, -0.20) if limb == down else Vector3(x * 0.20, 0.42, 0.40)
			palm = palm.lerp(Vector3(x * 0.30, 0.06, 0.08) if limb == down else Vector3(x * 0.20, 0.55, 0.30), kneel)
			_reach_arm(limb, palm, weight)
