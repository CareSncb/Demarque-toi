class_name PitchBuilder
extends RefCounted
## Builds the 3D 5-a-side ground from the match rules: grass with painted lines,
## two goals with nets, low boards around the pitch, trees, sky and sun.
## World axes: x = sim x (goal to goal), z = sim y (across), y = up.

const PITCH_SHADER := preload("res://src/shaders/pitch_5v5.gdshader")
const NET_SHADER := preload("res://src/shaders/goal_net.gdshader")
const BALL_SHADER := preload("res://src/shaders/ball.gdshader")
const OUTLINE_SHADER := preload("res://src/shaders/toon_outline.gdshader")


## A Node3D holding the whole ground for `cfg`.
static func build(cfg: SimConfig) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	_environment(root)
	_grass(root, cfg)
	for side: float in [-1.0, 1.0]:
		root.add_child(_goal(cfg, side))
	var academy := preload("res://src/view/academy.gd")
	root.add_child(academy.new().build(cfg))
	# One coach in his technical area, between the touchline and the boards,
	# in front of his bench (benches at x = +-5.2, behind the boards).
	var z := cfg.half_width + GameData.view("board_distance") * 0.55
	for side: float in [-1.0, 1.0]:
		var coach: MeshInstance3D = academy.new().coach("21a5b1" if side < 0 else "f07048", "e1a071" if side < 0 else "9e6044")
		coach.name = "CoachLeft" if side < 0 else "CoachRight"
		coach.position = Vector3(side * 5.2, 0.0, -z)
		coach.set_meta("home", coach.position)
		root.add_child(coach)
	return root


## The match ball mesh (radius from data/view_tuning.json).
static func ball() -> MeshInstance3D:
	var radius := GameData.view("ball_radius")
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var node := MeshInstance3D.new()
	node.name = "Ball"
	node.mesh = sphere
	var material := ShaderMaterial.new()
	material.shader = BALL_SHADER
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	material.next_pass = outline
	node.material_override = material
	return node


static func _environment(root: Node3D) -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#56a7cd")
	sky_material.sky_horizon_color = Color("#ffdbb0")
	sky_material.ground_horizon_color = Color("#ffdbb0")
	sky_material.ground_bottom_color = Color("#3b6b35")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_energy = 0.42
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d0e2ff")
	env.glow_enabled = float(GameData.quality().get("glow", 0.0)) > 0.0
	env.glow_intensity = float(GameData.quality().get("glow", 0.0))
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The web renderer lights in another colour space: bring the colours
		# back towards the mobile renderer's (measured side by side).
		var fix: Dictionary = GameData.read("view_tuning.json")["compatibility_colour"]
		env.adjustment_enabled = true
		env.adjustment_brightness = float(fix["brightness"])
		env.adjustment_contrast = float(fix["contrast"])
		env.adjustment_saturation = float(fix["saturation"])
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-36.0, -127.0, 0.0)
	sun.light_color = Color("#ffe4b9")
	sun.light_energy = 1.08
	sun.shadow_enabled = GameData.quality()["sun_shadows"]
	if not GameData.quality()["outline"]:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 0.7
	sun.directional_shadow_max_distance = 48.0
	root.add_child(sun)


static func _grass(root: Node3D, cfg: SimConfig) -> void:
	var size := GameData.view("ground_size")
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var material := ShaderMaterial.new()
	material.shader = PITCH_SHADER
	material.set_shader_parameter("half_length", cfg.half_length)
	material.set_shader_parameter("half_width", cfg.half_width)
	material.set_shader_parameter("area_depth", cfg.area_depth)
	material.set_shader_parameter("area_half_width", cfg.area_width * 0.5)
	var node := MeshInstance3D.new()
	node.name = "Grass"
	node.mesh = plane
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


static func _goal(cfg: SimConfig, side: float) -> Node3D:
	var goal := Node3D.new()
	goal.name = "GoalRight" if side > 0.0 else "GoalLeft"
	goal.position = Vector3(side * cfg.half_length, 0.0, 0.0)
	var half_width := cfg.goal_width * 0.5
	var height := cfg.goal_height
	var depth := 1.0
	var white := StandardMaterial3D.new()
	white.albedo_color = Color.WHITE
	for z: float in [-half_width, half_width]:
		goal.add_child(_bar(Vector3(0.0, height * 0.5, z), Vector3(0.0, 0.0, 0.0), height, white))
	goal.add_child(_bar(Vector3(0.0, height, 0.0), Vector3(90.0, 0.0, 0.0), cfg.goal_width + 0.1, white))
	# Net: back, two sides and top, outside the goal line.
	var net := ShaderMaterial.new()
	net.shader = NET_SHADER
	goal.add_child(_net_panel(Vector3(side * depth, height * 0.5, 0.0), Vector3(0.0, 90.0, 0.0), Vector2(cfg.goal_width, height), net))
	for z: float in [-half_width, half_width]:
		goal.add_child(_net_panel(Vector3(side * depth * 0.5, height * 0.5, z), Vector3.ZERO, Vector2(depth, height), net))
	goal.add_child(_net_panel(Vector3(side * depth * 0.5, height, 0.0), Vector3(90.0, 0.0, 0.0), Vector2(depth, cfg.goal_width), net))
	return goal


static func _bar(at: Vector3, rotation_degrees: Vector3, length: float, material: Material) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.05
	cylinder.bottom_radius = 0.05
	cylinder.height = length
	cylinder.radial_segments = 10
	var node := MeshInstance3D.new()
	node.mesh = cylinder
	node.material_override = material
	node.position = at
	node.rotation_degrees = rotation_degrees
	return node


static func _net_panel(at: Vector3, rotation_degrees: Vector3, size: Vector2, material: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	if rotation_degrees.y != 0.0:
		quad.subdivide_width = 9
		quad.subdivide_depth = 5
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.rotation_degrees = rotation_degrees
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func contact_shadows(count: int) -> MultiMeshInstance3D:
	var marks := MultiMeshInstance3D.new()
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 0.72)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/shaders/ground_contact.gdshader")
	plane.material = mat
	marks.multimesh = MultiMesh.new()
	marks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	marks.multimesh.mesh = plane
	marks.multimesh.instance_count = count
	return marks
