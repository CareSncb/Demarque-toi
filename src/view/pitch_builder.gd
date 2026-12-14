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
	_boards(root, cfg)
	_trees(root, cfg)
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
	sky_material.sky_top_color = Color("#3d8fe0")
	sky_material.sky_horizon_color = Color("#bfe2ff")
	sky_material.ground_horizon_color = Color("#bfe2ff")
	sky_material.ground_bottom_color = Color("#3b6b35")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = GameData.quality()["sun_shadows"]
	sun.directional_shadow_max_distance = 60.0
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
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.rotation_degrees = rotation_degrees
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _boards(root: Node3D, cfg: SimConfig) -> void:
	var gap := GameData.view("board_distance")
	var height := GameData.view("board_height")
	var colors := [Color("#2f7de1"), Color("#ffffff"), Color("#f2c230"), Color("#e2453c")]
	var half_x := cfg.half_length + gap
	var half_z := cfg.half_width + gap
	var segment := 3.5
	var index := 0
	# Long sides (the near one is left open so the camera sees the game).
	var x := -half_x
	while x < half_x - 0.01:
		var length := minf(segment, half_x - x)
		root.add_child(_board(Vector3(x + length * 0.5, height * 0.5, -half_z), Vector3(length, height, 0.08), colors[index % colors.size()]))
		index += 1
		x += length
	for side: float in [-1.0, 1.0]:
		var z := -half_z
		while z < half_z - 0.01:
			var length := minf(segment, half_z - z)
			root.add_child(_board(Vector3(side * half_x, height * 0.5, z + length * 0.5), Vector3(0.08, height, length), colors[index % colors.size()]))
			index += 1
			z += length


static func _board(at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	var node := MeshInstance3D.new()
	node.mesh = box
	node.material_override = material
	node.position = at
	return node


static func _trees(root: Node3D, cfg: SimConfig) -> void:
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color("#6b4a2b")
	var leaf_material := StandardMaterial3D.new()
	leaf_material.albedo_color = Color("#2f6b33")
	var far_z := -(cfg.half_width + 7.0)
	var x := -cfg.half_length - 8.0
	var step := 4.6
	var i := 0
	while x <= cfg.half_length + 8.0:
		var tree := Node3D.new()
		tree.position = Vector3(x, 0.0, far_z - float(i % 3) * 1.4)
		var trunk := CylinderMesh.new()
		trunk.radial_segments = 7
		trunk.top_radius = 0.18
		trunk.bottom_radius = 0.25
		trunk.height = 2.0
		var trunk_node := MeshInstance3D.new()
		trunk_node.mesh = trunk
		trunk_node.material_override = trunk_material
		trunk_node.position.y = 1.0
		tree.add_child(trunk_node)
		var crown := SphereMesh.new()
		crown.radial_segments = 10
		crown.rings = 5
		var size := 1.8 + float((i * 7) % 5) * 0.25
		crown.radius = size
		crown.height = size * 2.2
		var crown_node := MeshInstance3D.new()
		crown_node.mesh = crown
		crown_node.material_override = leaf_material
		crown_node.position.y = 2.0 + size
		tree.add_child(crown_node)
		root.add_child(tree)
		x += step
		i += 1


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
