extends Node3D
## Presentation only. Timings follow the same clock as the displayed ball.
var shot_at := -100.0
var goal_at := -100.0
var _goal_side := 1.0
var _goal_pause := 0.8
var _goal_hit := Vector3.ZERO
var _trail := MeshInstance3D.new()
var _dust := CPUParticles3D.new()
var _impact_at := -100.0
var _impact := Vector3.ZERO
var _nets: Array[ShaderMaterial] = []
var _previous := Vector3.ZERO
## Crowd (lot 29): excitement 0..1 drives the spectators' jumps.
var _crowd: ShaderMaterial
var _coaches: Array[Node3D] = []
var _ooh_at := -100.0
var _cheer_at := -100.0
var excitement := 0.0


func setup(ground: Node3D) -> void:
	var academy := ground.get_node_or_null("Academy") as MeshInstance3D
	if academy != null:
		_crowd = academy.mesh.surface_get_material(1) as ShaderMaterial
	for name: String in ["CoachLeft", "CoachRight"]:
		var coach := ground.get_node_or_null(name) as Node3D
		if coach != null:
			_coaches.append(coach)
	for goal: String in ["GoalLeft", "GoalRight"]:
		var panel := ground.get_node(goal).get_child(3) as MeshInstance3D
		_nets.append(panel.material_override as ShaderMaterial)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.075
	cone.bottom_radius = 0.01
	cone.height = 1.0
	cone.radial_segments = 7
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.64, 0.36)
	cone.material = mat
	_trail.mesh = cone
	_trail.visible = false
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	var chip := BoxMesh.new()
	chip.size = Vector3(0.06, 0.032, 0.105)
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color("#d5bd62")
	chip.material = turf
	_dust.mesh = chip
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 12
	_dust.lifetime = 0.43
	_dust.explosiveness = 0.98
	_dust.direction = Vector3.UP
	_dust.spread = 65
	_dust.initial_velocity_min = 1.3
	_dust.initial_velocity_max = 2.4
	_dust.gravity = Vector3.DOWN * 9.8
	add_child(_dust)


func reset() -> void:
	shot_at = -100.0
	goal_at = -100.0
	_cheer_at = -100.0
	_ooh_at = -100.0
	_impact_at = -100.0
	_trail.visible = false
	_dust.emitting = false
	_previous = Vector3.ZERO
	for net in _nets:
		net.set_shader_parameter("ripple", 0.0)


func record(event: Dictionary, state: MatchState) -> void:
	match String(event.type):
		"shot":
			shot_at = event.t
		"tackle_won", "dribble_beat":
			var p := state.player(event.player)
			if p != null:
				_impact_at = event.t
				_impact = Vector3(p.pos.x, 0.05, p.pos.y)
		"shot_missed":
			_ooh_at = event.t
		"woodwork":
			_ooh_at = event.t
			# A puff where the ball met the post or the bar.
			_impact_at = event.t
			_impact = Vector3(float(event.x), float(event.get("h", 0.0)) + 0.05, float(event.y))
		"goal":
			_cheer_at = event.t
			shot_at = -100.0
			goal_at = event.t
			_goal_pause = state.cfg.t("goal_pause")
			_goal_side = state.attack_sign(event.team)
			_goal_hit = Vector3(_goal_side * (state.cfg.half_length + 0.78), 0.45, 0.0)


## Crowd excitement at `clock`: a long cheer after a goal, a short rise on
## near misses, otherwise calm.
func crowd_excitement(clock: float) -> float:
	var goal := 1.0 - smoothstep(1.5, 4.0, clock - _cheer_at) if clock >= _cheer_at else 0.0
	var ooh := 0.45 * (1.0 - smoothstep(0.3, 1.4, clock - _ooh_at)) if clock >= _ooh_at else 0.0
	return clampf(maxf(goal, ooh), 0.0, 1.0)


## Coaches step along their bench and turn toward the ball.
func _move_coaches(ball: Vector3, dt: float) -> void:
	for coach in _coaches:
		var home: Vector3 = coach.get_meta("home")
		var wanted := Vector3(home.x + clampf((ball.x - home.x) * 0.25, -1.4, 1.4), home.y, home.z)
		coach.position = coach.position.move_toward(wanted, 0.9 * dt)
		var to_ball := ball - coach.position
		var yaw := atan2(to_ball.x, to_ball.z)
		coach.rotation.y = lerp_angle(coach.rotation.y, yaw, minf(1.0, dt * 4.0))


func goal_focus(clock: float) -> float:
	var t := clock - goal_at
	return smoothstep(-0.15, 0.15, t) * (1.0 - smoothstep(0.52, 1.05, t))


func display(ball: Vector3, clock: float, dt: float) -> Vector3:
	excitement = crowd_excitement(clock)
	if _crowd != null:
		_crowd.set_shader_parameter("excitement", excitement)
	_move_coaches(ball, dt)
	if clock >= _impact_at and clock - _impact_at < 0.15:
		_dust.position = _impact
		_dust.restart()
		_dust.emitting = true
		_impact_at = -100.0
	var age := clock - goal_at
	if age > 1.15 and goal_at > -100.0:
		_nets[int(_goal_side > 0.0)].set_shader_parameter("ripple", 0.0)
		goal_at = -100.0
	if age >= 0.0 and age < 1.15:
		var net := _nets[int(_goal_side > 0.0)]
		net.set_shader_parameter("ripple", _goal_side * 0.44 * sin(age * 19.0) * exp(-age * 5.2))
		if age < _goal_pause:
			if absf(_previous.x) > absf(_goal_hit.x) - 1.6 and _previous.x * _goal_side > 0.0 and age < 0.05:
				_goal_hit.z = _previous.z
				_goal_hit.y = _previous.y
			ball = _goal_hit
			ball.y = maxf(GameData.view("ball_radius"), ball.y - 4.9 * age * age)
	var travel := ball - _previous
	var speed := travel.length() / maxf(0.001, dt)
	_trail.visible = clock >= shot_at and clock - shot_at < 1.1 and speed > 5.0 and travel.length() < 1.5 and age > 1.1
	if _trail.visible:
		var length := clampf(speed * 0.072, 0.15, 1.15)
		var axis := travel.normalized()
		var right := axis.cross(Vector3.BACK if absf(axis.z) < 0.95 else Vector3.RIGHT).normalized()
		_trail.transform = Transform3D(Basis(right, axis * length, right.cross(axis)), ball - axis * length * 0.5)
	_previous = ball
	return ball


func celebrate(panel: Control) -> void:
	var paper := CPUParticles2D.new()
	paper.emitting = false
	paper.one_shot = true
	paper.amount = 72
	paper.lifetime = 2.6
	paper.explosiveness = 0.88
	paper.position = Vector2(panel.size.x * 0.5, -12.0)
	paper.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	paper.emission_rect_extents = Vector2(panel.size.x * 0.52, 12.0)
	paper.direction = Vector2.DOWN
	paper.spread = 45.0
	paper.gravity = Vector2(0, 360)
	paper.initial_velocity_min = 70
	paper.initial_velocity_max = 220
	paper.angular_velocity_max = 480
	paper.scale_amount_min = 4
	paper.scale_amount_max = 9
	paper.color = Color("#ffb833")
	paper.hue_variation_min = -0.5
	paper.hue_variation_max = 0.5
	panel.add_child(paper)
	paper.finished.connect(paper.queue_free)
	paper.emitting = true
