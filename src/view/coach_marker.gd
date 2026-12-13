class_name CoachMarker
extends Node3D
## The correction drawn on the grass: a pulsing circle where the child should
## be and an arrow from him to it. Colour by level: green (small placement
## error), orange (wrong decision), red (it cost the team).

const LEVEL_COLORS := [Color("#3ddc84"), Color("#3ddc84"), Color("#ff9f1c"), Color("#ff4d4d")]
const HEAD_LENGTH := 0.9
const HEAD_WIDTH := 1.0
const SHAFT_WIDTH := 0.5

var _circle: MeshInstance3D
var _shaft: MeshInstance3D
var _head: MeshInstance3D
var _material: StandardMaterial3D
var _ideal := Vector2.ZERO
var _radius := 1.0
var _alpha := 0.0
var _wanted := false
var _time := 0.0


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = false
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	_circle = _part(torus)
	_circle.name = "IdealCircle"
	var shaft := PlaneMesh.new()
	shaft.size = Vector2(SHAFT_WIDTH, 1.0)
	_shaft = _part(shaft)
	_head = _part(_head_mesh())
	visible = false


func _part(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Flat triangle pointing along -Z, its base at z = 0.
func _head_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array([
		Vector3(-HEAD_WIDTH * 0.5, 0, 0), Vector3(HEAD_WIDTH * 0.5, 0, 0), Vector3(0, 0, -HEAD_LENGTH)])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Shows a hint from EducationalFeedback ({} hides it).
func show_hint(hint: Dictionary) -> void:
	if hint.is_empty():
		_wanted = false
		return
	_wanted = true
	_ideal = hint["ideal"]
	_radius = maxf(float(hint.get("zone", 1.0)), 0.8)
	var level := clampi(int(hint.get("level", 1)), 0, 3)
	var color: Color = LEVEL_COLORS[level]
	_material.albedo_color = Color(color, _material.albedo_color.a)


## Where the circle is (field coordinates).
func ideal() -> Vector2:
	return _ideal


## True while something is drawn.
func is_showing() -> bool:
	return visible and _alpha > 0.01


## Places the circle and the arrow from the child's displayed position.
func follow(child_pos: Vector2, delta: float) -> void:
	_time += delta
	_alpha = move_toward(_alpha, 1.0 if _wanted else 0.0, delta * 4.0)
	visible = _alpha > 0.01
	if not visible:
		return
	var pulse := 1.0 + 0.08 * sin(_time * 6.0)
	_circle.position = Vector3(_ideal.x, 0.04, _ideal.y)
	_circle.scale = Vector3(_radius * pulse, 0.2, _radius * pulse)
	var color := _material.albedo_color
	_material.albedo_color = Color(color.r, color.g, color.b, 0.85 * _alpha)
	var to_ideal := _ideal - child_pos
	var length := to_ideal.length() - _radius - 0.6
	var show_arrow := length > 0.6
	_shaft.visible = show_arrow
	_head.visible = show_arrow
	if not show_arrow:
		return
	var dir := to_ideal.normalized()
	var start := child_pos + dir * 0.6
	var shaft_length := maxf(length - HEAD_LENGTH, 0.1)
	var basis := Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP)
	var mid := start + dir * shaft_length * 0.5
	_shaft.transform = Transform3D(basis * Basis.from_scale(Vector3(1, 1, shaft_length)), Vector3(mid.x, 0.05, mid.y))
	var tip_base := start + dir * shaft_length
	_head.transform = Transform3D(basis, Vector3(tip_base.x, 0.05, tip_base.y))
