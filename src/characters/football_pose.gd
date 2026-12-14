extends RefCounted
## Analytic two-link leg solve in the local space of the Quaternius skeleton.
## +Z faces the opponent, +X is the player's left. No simulation writes.

var sk: Skeleton3D
var bones := {}
var originals := {}
var _look := 0.0
var _plants := {}
var _phase := 0.0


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


func _leg(side: String, toe: Vector3, yaw: float, weight: float) -> void:
	var hip := int(bones["thigh_" + side])
	var knee := int(bones["calf_" + side])
	var ankle := int(bones["foot_" + side])
	var tip := int(bones["ball_" + side])
	var root := sk.get_bone_global_pose(hip).origin
	var length_a := sk.get_bone_rest(knee).origin.length()
	var length_b := sk.get_bone_rest(ankle).origin.length()
	var sole := Basis(Vector3.UP, yaw) * sk.get_bone_global_rest(ankle).basis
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


func stride(direction: Vector2, speed: float, dt: float, hz: float) -> void:
	_phase = fposmod(_phase + dt * hz, 1.0)
	if speed < 0.15:
		_plants.clear()
		return
	var hold := GameData.view("stance_fraction")
	var amount := smoothstep(0.15, 1.15, speed)
	for side: String in ["l", "r"]:
		var t := fposmod(_phase + (0.5 if side == "r" else 0.0), 1.0)
		var offset := 0.13 if side == "l" else -0.13
		var reach := minf(GameData.view("max_step_reach"), speed * hold / (2.0 * hz * sk.global_basis.y.length()))
		var travel := Vector3(-direction.x, 0, direction.y) * reach
		var toe := Vector3(offset, 0.017, 0.045)
		if t < hold:
			if not _plants.has(side):
				_plants[side] = sk.to_global(toe + travel * (1.0 - 2.0 * t / hold))
			toe = sk.to_local(_plants[side])
		else:
			var u := (t - hold) / (1.0 - hold)
			var start: Vector3 = sk.to_local(_plants[side]) if _plants.has(side) else toe - travel
			if u >= 0.22:
				_plants.erase(side)
			start = start.lerp(toe - travel, smoothstep(0.0, 0.22, u))
			toe = start.lerp(toe + travel, smoothstep(0.0, 1.0, u))
			toe.y += sin(PI * u) * lerpf(0.09, 0.30, minf(speed / 5.0, 1.0))
		_leg(side, toe, 0.0, amount)


func strike(plan: Dictionary, elapsed: float) -> void:
	var style: Dictionary = GameData.read("view_tuning.json")["strike_variants"][plan["variant"]]
	var left: bool = plan["foot"] == "left"
	var sign_x := 1.0 if left else -1.0
	var prepare := GameData.view("kick_prepare")
	var follow := GameData.view("kick_follow")
	var factor := smoothstep(-prepare, -prepare * 0.25, elapsed) * (1.0 - smoothstep(follow * 0.48, follow, elapsed))
	var swing := sin(clampf(elapsed / prepare, -1.0, 1.0) * PI * 0.5)
	var control: bool = plan["action"] == "control"
	var reach := float(style["reach"]) + float(style["swing"]) * swing * (-1.0 if control else 0.65)
	var lift := float(style["lift"]) + swing * swing * float(style["swing"]) * 0.55
	var toe := Vector3(sign_x * (0.17 + float(style["open"]) * 0.085), lift, reach)
	var pelvis := int(bones["pelvis"])
	var pose := sk.get_bone_global_pose(pelvis)
	pose.origin = Vector3(-sign_x * 0.04, 0.865, 0.02)
	_place(pelvis, pose, factor)
	_turn("spine_01", Vector3.BACK, sign_x * float(style["lean"]), factor)
	_turn("spine_02", Vector3.UP, sign_x * (0.23 + swing * 0.26), factor)
	for arm: String in ["l", "r"]:
		var i := int(bones["upperarm_" + arm])
		var outward := 1.0 if arm == "l" else -1.0
		var counter := outward != sign_x
		var dir := Vector3(outward * (0.95 if counter else 0.48), -0.55, (0.3 if counter else -0.45))
		_aim(i, bones["lowerarm_" + arm], sk.get_bone_global_pose(i).origin + dir, factor)
	_leg("l" if left else "r", toe, sign_x * float(style["open"]), factor)
	var support := Vector3(-sign_x * 0.17, 0.017, 0.09)
	var window := GameData.view("plant_window")
	support -= sk.global_basis.inverse() * Vector3(plan["velocity"].x, 0, plan["velocity"].y) * clampf(elapsed, -window, window)
	_leg("r" if left else "l", support, 0.0, factor)
	_plants.clear()
