extends RefCounted
## Static club scenery. Bake the simple shapes into a single coloured mesh.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
## While building a spectator: his own phase (UV.x), marked UV.y = 1.
var _phase := -1.0
var _indices := PackedInt32Array()
var _shadow_indices := PackedInt32Array()
var _box := BoxMesh.new()
var _round := SphereMesh.new()
var _rng := RandomNumberGenerator.new()
var _shapes: Array = []
const CROWD_SHADER := preload("res://src/shaders/crowd.gdshader")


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
		_uvs.append(Vector2(_phase, 1.0) if _phase >= 0.0 else Vector2.ZERO)
	# Keep roofs, boards, benches, poles and terraces in the shadow pass.
	# Tiny crowd features and distant foliage never reach the playing area.
	var casts := not rounded and maxf(size.x, maxf(size.y, size.z)) >= 1.0
	for i in indices:
		_indices.append(start + i)
		if casts:
			_shadow_indices.append(start + i)


func _tree(x: float, z: float, s: float) -> void:
	var base := Vector3(x, 0, z)
	_piece(base + Vector3.UP * 1.4 * s, Vector3(0.38, 2.8, 0.38) * s, "79503b")
	var orientation := -1.0 if _rng.randf() > 0.5 else 1.0
	for j in 7:
		var tint: String = ["1f4438", "33583d", "57783e", "41683a", "628548", "385839", "72934c"][j]
		var at := Vector3(orientation * float(j - 1) * 0.81, 2.7 + j * _rng.randf_range(0.52, 0.8), j * -0.22)
		if j > 2:
			at = Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(3.1, 4.6), _rng.randf_range(-1.2, 1.2))
		var roll := _rng.randf_range(-0.55, 0.55)
		if j < 5 or GameData.quality()["outline"]:
			_piece(base + at * s, Vector3(2.45, 2.8, 2.5) * s, tint, true, roll)
	if not GameData.quality()["sun_shadows"]:
		_piece(base + Vector3(0.8, 0.02, 0.45), Vector3(4.5, 0.04, 2.1) * s, "345f49", true)


func _parent(x: float, z: float, i: int, floor_y: float) -> void:
	var base := Vector3(x, floor_y, z)
	var shirt: String = ["ed7149", "2c526b", "ffbc45", "fff0cf", "388999"][i % 5]
	var skin: String = ["9e6044", "e1a071", "f9c298"][i % 3]
	var h := _rng.randf_range(0.92, 1.07)
	# Phase from the seat position (no random draw: the scenery stays the same).
	_phase = fposmod(x * 0.371 + z * 0.613 + floor_y * 1.7, 1.0)
	for side: float in [-1.0, 1.0]:
		_piece(base + Vector3(side * 0.079, 1.62 * h, 0.16), Vector3(0.036, 0.047, 0.028), "2e303d")
	for side: float in [-1.0, 1.0]:
		_piece(base + Vector3(side * 0.11, 0.38, 0), Vector3(0.16, 0.76, 0.22), "28405a")
		var wave := side > 0 and i % 3 == 0
		_piece(base + Vector3(side * 0.31, (1.45 if wave else 1.0) * h, 0), Vector3(0.115, 0.57, 0.14), skin, false, -0.5 if wave else side * 0.17)
	_piece(base + Vector3.UP * 1.06 * h, Vector3(0.51, 0.76, 0.33), shirt)
	_piece(base + Vector3.UP * 1.62 * h, Vector3(0.33, 0.38, 0.35), skin, true)
	_piece(base + Vector3(0, 1.78 * h, -0.025), Vector3(0.36, 0.19, 0.39), "44333a" if i % 2 else "874b2c", true)
	_phase = -1.0


func _stand(x: float, z: float) -> void:
	# Two raked terraces separated by steps. All parts share the stadium mesh.
	for row in 3:
		var y := 0.16 + row * 0.46
		var depth := z - row * 0.94
		_piece(Vector3(x, y * 0.5, depth), Vector3(12, y, 0.96), "88929a")
		for i in 14:
			var seat := x + (i - 6.5) * 0.77 + (0.36 if i >= 7 else -0.36)
			_piece(Vector3(seat, y + 0.49, depth - 0.31), Vector3(0.65, 0.68, 0.15), "164961")
			if _rng.randf() > 0.12:
				_parent(seat + _rng.randf_range(-0.06, 0.06), depth, _rng.randi_range(0, 100), y)
		_piece(Vector3(x, y + 0.11, depth - 0.22), Vector3(0.75, 0.22, 0.46), "d9c697")
	for i in 5:
		var post := x + (i - 2) * 2.96
		_piece(Vector3(post, 1.94, z - 2.39), Vector3(0.12, 3.88, 0.12), "294659")
		_piece(Vector3(post, 3.61, z - 0.96), Vector3(0.095, 0.15, 3.82), "aab4bb")
		_piece(Vector3(post, 0.62, z + 0.48), Vector3(0.054, 1.24, 0.054), "b7ced2")
	_piece(Vector3(x, 1.22, z + 0.48), Vector3(12, 0.055, 0.055), "d4d8da")
	_piece(Vector3(x, 3.8, z - 0.95), Vector3(12.1, 0.21, 3.9), "23465a")
	_piece(Vector3(x, 3.75, z + 1.02), Vector3(12.1, 0.075, 0.06), "ffbf49")
	for i in 30:
		_piece(Vector3(x + (i - 14.5) * 0.4, 3.92, z - 0.95), Vector3(0.05, 0.05, 3.9), "487284")


func _floodlights(x: float, z: float) -> void:
	_piece(Vector3(x, 4.1, z), Vector3(0.17, 8.2, 0.17), "536474")
	_piece(Vector3(x, 8.2, z), Vector3(2.45, 1.07, 0.21), "26394d")
	for i in 6:
		for j in 2:
			_piece(Vector3(x + (i - 2.5) * 0.39, 8.0 + j * 0.42, z + 0.13), Vector3(0.33, 0.33, 0.08), "fff7d9")


func _dugout(x: float, z: float, color: String) -> void:
	_piece(Vector3(x, 0.78, z - 0.49), Vector3(4.7, 1.56, 0.12), "173a4b")
	for side: float in [-1.0, 1.0]:
		_piece(Vector3(x + side * 2.32, 1.0, z), Vector3(0.1, 2.0, 1.15), "305869")
	for i in 6:
		_piece(Vector3(x + (i - 2.5) * 0.72, 0.65, z), Vector3(0.62, 0.56, 0.56), color)
	_piece(Vector3(x, 2.05, z), Vector3(5.2, 0.18, 1.95), color)
	_piece(Vector3(x, 1.91, z + 0.92), Vector3(5.15, 0.14, 0.15), "fff2cd")


## A coach standing by his bench (lot 29): adult proportions, tracksuit in
## the bench colour, a cap. Built at the origin, facing +z; the view turns
## him toward the ball.
func coach(tint: String, skin: String) -> MeshInstance3D:
	_points.clear()
	_normals.clear()
	_colors.clear()
	_uvs.clear()
	_indices.clear()
	_shadow_indices.clear()
	_round.radial_segments = 8
	_round.rings = 4
	_shapes = [_box.surface_get_arrays(0), _round.surface_get_arrays(0)]
	for side: float in [-1.0, 1.0]:
		_piece(Vector3(side * 0.12, 0.45, 0.0), Vector3(0.17, 0.9, 0.2), "1d2b38")
		_piece(Vector3(side * 0.12, 0.05, 0.05), Vector3(0.15, 0.1, 0.3), "f4f1e8")
		_piece(Vector3(side * 0.34, 1.12, 0.03), Vector3(0.12, 0.62, 0.15), tint, false, side * 0.12)
		_piece(Vector3(side * 0.37, 0.8, 0.05), Vector3(0.09, 0.1, 0.09), skin, true)
	_piece(Vector3(0, 1.16, 0), Vector3(0.52, 0.66, 0.3), tint)
	_piece(Vector3(0, 1.36, 0.155), Vector3(0.36, 0.05, 0.02), "fff2cd")
	_piece(Vector3(0, 1.62, 0), Vector3(0.27, 0.31, 0.29), skin, true)
	_piece(Vector3(0, 1.76, -0.01), Vector3(0.3, 0.1, 0.31), "263445", true)
	_piece(Vector3(0, 1.74, 0.15), Vector3(0.24, 0.03, 0.14), "263445")
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _plain()
	return node


## The scenery material: vertex colours as albedo, matte.
static func _plain() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	return mat


func build(cfg: SimConfig) -> MeshInstance3D:
	_rng.seed = 271
	var high := bool(GameData.quality()["outline"])
	_round.radial_segments = 7 if high else 6
	_round.rings = 3 if high else 2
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
		_stand(side * 14.1, -z - 1.5)
		_floodlights(side * 20.7, -z - 1.1)
		for i in 2:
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
	# Surface 0: the still scenery (plain material). Surface 1: the
	# spectators, whose shader makes them sway and jump.
	var still := PackedInt32Array()
	var crowd := PackedInt32Array()
	for t in range(0, _indices.size(), 3):
		var target := crowd if _uvs[_indices[t]].y > 0.5 else still
		target.append_array([_indices[t], _indices[t + 1], _indices[t + 2]])
	var mesh := ArrayMesh.new()
	for part: PackedInt32Array in [still, crowd]:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_INDEX] = part
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _plain())
	var mat := ShaderMaterial.new()
	mat.shader = CROWD_SHADER
	mesh.surface_set_material(1, mat)
	var node := MeshInstance3D.new()
	node.name = "Academy"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if GameData.quality()["sun_shadows"]:
		var proxy := MeshInstance3D.new()
		proxy.name = "StandShadows"
		var proxy_mesh := ArrayMesh.new()
		var shadow := []
		shadow.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		for index in _shadow_indices:
			points.append(_points[index])
		shadow[Mesh.ARRAY_VERTEX] = points
		proxy_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shadow)
		proxy.mesh = proxy_mesh
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		node.add_child(proxy)
	return node
