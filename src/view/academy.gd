extends RefCounted
## Static club scenery. Bake the simple shapes into a single coloured mesh.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _box := BoxMesh.new()
var _round := SphereMesh.new()
var _rng := RandomNumberGenerator.new()
var _shapes: Array = []


func _piece(at: Vector3, size: Vector3, tint: String, rounded := false, roll := 0.0) -> void:
	var shape: Array = _shapes[int(rounded)]
	var vertices: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	var start := _points.size()
	var rotation := Basis(Vector3.BACK, roll)
	var color := Color(tint).srgb_to_linear()
	for i in vertices.size():
		_points.append(at + rotation * (vertices[i] * size))
		_normals.append(rotation * (normals[i] / size).normalized())
		_colors.append(color)
	for i in indices:
		_indices.append(start + i)


func _tree(x: float, z: float, s: float) -> void:
	var base := Vector3(x, 0, z)
	_piece(base + Vector3.UP * 1.4 * s, Vector3(0.38, 2.8, 0.38) * s, "79503b")
	var orientation := -1.0 if _rng.randf() > 0.5 else 1.0
	for j in 3:
		var tint: String = ["196455", "298559", "74a846"][j]
		var at := Vector3(orientation * float(j - 1) * 0.81, 2.7 + j * _rng.randf_range(0.52, 0.8), j * -0.22)
		_piece(base + at * s, Vector3(3.2, 3.4, 3.0) * s, tint, true)
	_piece(base + Vector3(0.8, 0.02, 0.45), Vector3(4.5, 0.04, 2.1) * s, "345f49", true)


func _parent(x: float, z: float, i: int) -> void:
	var base := Vector3(x, 0, z)
	var shirt: String = ["ed7149", "2c526b", "ffbc45", "fff0cf", "388999"][i % 5]
	var skin: String = ["9e6044", "e1a071", "f9c298"][i % 3]
	var h := _rng.randf_range(0.92, 1.07)
	for side: float in [-1.0, 1.0]:
		_piece(base + Vector3(side * 0.079, 1.62 * h, 0.205), Vector3(0.036, 0.047, 0.028), "2e303d")
	for side: float in [-1.0, 1.0]:
		_piece(base + Vector3(side * 0.11, 0.38, 0), Vector3(0.16, 0.76, 0.22), "28405a")
		var wave := side > 0 and i % 3 == 0
		_piece(base + Vector3(side * 0.31, (1.45 if wave else 1.0) * h, 0), Vector3(0.115, 0.57, 0.14), skin, false, -0.5 if wave else side * 0.17)
	_piece(base + Vector3.UP * 1.06 * h, Vector3(0.51, 0.76, 0.33), shirt)
	_piece(base + Vector3.UP * 1.62 * h, Vector3(0.41, 0.47, 0.42), skin, true)
	_piece(base + Vector3(0, 1.78 * h, -0.025), Vector3(0.46, 0.24, 0.46), "44333a" if i % 2 else "874b2c", true)


func _dugout(x: float, z: float, color: String) -> void:
	_piece(Vector3(x, 0.78, z - 0.49), Vector3(4.7, 1.56, 0.12), "173a4b")
	for side: float in [-1.0, 1.0]:
		_piece(Vector3(x + side * 2.32, 1.0, z), Vector3(0.1, 2.0, 1.15), "305869")
	for i in 6:
		_piece(Vector3(x + (i - 2.5) * 0.72, 0.65, z), Vector3(0.62, 0.56, 0.56), color)
	_piece(Vector3(x, 2.05, z), Vector3(5.2, 0.18, 1.95), color)
	_piece(Vector3(x, 1.91, z + 0.92), Vector3(5.15, 0.14, 0.15), "fff2cd")


func build(cfg: SimConfig) -> MeshInstance3D:
	_rng.seed = 271
	_round.radial_segments = 7
	_round.rings = 3
	_shapes = [_box.surface_get_arrays(0), _round.surface_get_arrays(0)]
	var x := cfg.half_length + GameData.view("board_distance")
	var z := cfg.half_width + GameData.view("board_distance")
	var h := GameData.view("board_height")
	for i in 23:
		_tree(_rng.randf_range(-32.0, 32.0), -z - _rng.randf_range(6.5, 13.0), _rng.randf_range(0.8, 1.6))
	for side: float in [-1.0, 1.0]:
		for i in 8:
			_tree(side * (x + _rng.randf_range(6.5, 9.0)), i * 4.0 - z, _rng.randf_range(0.7, 1.15))
		# High catch nets behind the goals.
		for i in 5:
			_piece(Vector3(side * (x + 1.3), 2.0, (i - 2) * 3.5), Vector3(0.08, 4, 0.08), "285363")
		for i in 13:
			_piece(Vector3(side * (x + 1.3), 0.92 + i * 0.25, 0), Vector3(0.018, 0.018, 14), "6a877c")
		for i in 40:
			_piece(Vector3(side * (x + 1.3), 2.2, i * 0.35 - 7), Vector3(0.018, 3.46, 0.018), "6a877c")
		_piece(Vector3(side * x, h * 0.5, 0), Vector3(0.12, h, z * 2.0), "245565")
		_piece(Vector3(side * x, h, 0), Vector3(0.16, 0.06, z * 2.0), "ffe7a4")
		_dugout(side * 5.2, -z - 1.5, "21a5b1" if side < 0 else "f07048")
		for i in 9:
			_parent(side * (8.9 + i * 0.91), -z - _rng.randf_range(0.5, 1.7), i + int(side + 1))
		for i in 5:
			var px := side * (2.0 + i * 4.0)
			_piece(Vector3(px, 1.36, -z - 2.9), Vector3(0.055, 2.72, 0.055), "466270")
			_piece(Vector3(px + 0.38, 2.43, -z - 2.9), Vector3(0.75, 0.46, 0.06), "ffb93d" if i % 2 == 0 else "e86543", false, -0.1)
		for end: float in [-1.0, 1.0]:
			var corner := Vector3(side * (cfg.half_length + 0.12), 0, end * (cfg.half_width + 0.12))
			_piece(corner + Vector3.UP * 0.59, Vector3(0.045, 1.18, 0.045), "fff2ca")
			_piece(corner + Vector3(side * 0.21, 1.04, 0), Vector3(0.42, 0.29, 0.04), "ff6b35", false, -0.12)
	# Deep turquoise rails with a repeating golden sunrise motif.
	_piece(Vector3(0, h * 0.5, -z), Vector3(x * 2, h, 0.15), "135064")
	_piece(Vector3(0, h, -z), Vector3(x * 2, 0.06, 0.18), "ffe6a0")
	for i in 11:
		var at := Vector3(x * (i - 5) / 5.6, h * 0.25, -z + 0.09)
		_piece(at, Vector3(0.43, 0.43, 0.06), "ffbe33", true)
		for k in 5:
			var angle := (k - 2) * 0.66
			_piece(at + Vector3(-sin(angle), cos(angle), 0) * 0.32, Vector3(0.06, 0.13, 0.045), "ffcf55", false, angle)
		for s: float in [-1.0, 1.0]:
			_piece(at + Vector3(s, 0.1, 0), Vector3(0.86, 0.09, 0.04), "4fb6af")
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var node := MeshInstance3D.new()
	node.name = "Academy"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
