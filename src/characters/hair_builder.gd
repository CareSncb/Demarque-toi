extends RefCounted
class_name HairBuilder
## Builds chunky manga hair meshes (spikes, locks, curls, braids) around a head
## ellipsoid, in the character's rest space (y up, facing +Z, +X = the
## character's left). Surface 0 is hair; surface 1, when present, is a band
## (headband) coloured separately by the rig.
##
## Every style is built from three primitives: a scalp cap that follows the
## hairline, tapered locks with a diamond cross-section, and round blobs.

const STYLES: Array[String] = ["spiky", "swept", "buzz", "side_part", "curly", "braids", "tied_back", "long_band", "mohawk"]
## Styles drawn with a headband (surface 1).
const BANDED: Array[String] = ["long_band"]

static var _cache: Dictionary = {}
## Reference point inside the primitive being built (see _triangle).
static var _inside: Vector3 = Vector3.ZERO

## Hair mesh for `style` around the head ellipsoid (`center`, `radii`).
## `with_band` adds the headband surface (accessory "headband").
static func build(style: String, center: Vector3, radii: Vector3, with_band: bool = false) -> ArrayMesh:
	var key := "%s|%s|%s|%s" % [style, center, radii, with_band]
	if _cache.has(key):
		return _cache[key]
	var head := Head.new(center, radii)
	var hair := SurfaceTool.new()
	hair.begin(Mesh.PRIMITIVE_TRIANGLES)
	match style:
		"spiky":
			_spiky(hair, head)
		"swept":
			_swept(hair, head)
		"buzz":
			_cap(hair, head, 0.006, 0.42)
		"side_part":
			_side_part(hair, head)
		"curly":
			_curly(hair, head)
		"braids":
			_braids(hair, head)
		"tied_back":
			_tied_back(hair, head)
		"long_band":
			_long(hair, head)
		"mohawk":
			_mohawk(hair, head)
		_:
			_cap(hair, head, 0.01, 0.3)
	hair.generate_normals()
	var mesh := hair.commit()
	if with_band or BANDED.has(style):
		var band := SurfaceTool.new()
		band.begin(Mesh.PRIMITIVE_TRIANGLES)
		_headband(band, head)
		band.generate_normals()
		band.commit(mesh)
	_cache[key] = mesh
	return mesh

## Head ellipsoid helper: points and normals from a unit direction.
class Head:
	var center: Vector3
	var radii: Vector3

	func _init(head_center: Vector3, head_radii: Vector3) -> void:
		center = head_center
		radii = head_radii

	## Surface point in direction `direction`, pushed out by `offset` metres.
	func point(direction: Vector3, offset: float = 0.0) -> Vector3:
		var unit := direction.normalized()
		return center + unit * radii + normal(unit) * offset

	## Outward normal of the ellipsoid at direction `direction`.
	func normal(direction: Vector3) -> Vector3:
		var unit := direction.normalized()
		return Vector3(unit.x / radii.x, unit.y / radii.y, unit.z / radii.z).normalized()

## Direction from spherical angles: `yaw` around Y (0 = front, PI/2 = left),
## `pitch` from the equator (PI/2 = top).
static func _direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))

## True when direction `d` is inside the hairline. `front_limit` is the lowest
## height (unit-sphere y) the hair reaches on the forehead.
static func _in_hairline(d: Vector3, front_limit: float) -> bool:
	var frontness := smoothstep(-0.3, 0.65, d.z)
	return d.y > lerpf(-0.5, front_limit, frontness)

# A continuous hairline around the temples. The first ring turns into
# the head so a low camera cannot see through the edge of the cap.
static func _cap(st: SurfaceTool, head: Head, offset: float, front_limit: float) -> void:
	_inside = head.center
	var previous := PackedVector3Array()
	var columns := 26
	for row in range(-1, 8):
		var ring := PackedVector3Array()
		for col in columns:
			var yaw := TAU * float(col) / columns
			var front := smoothstep(-0.4, 0.67, cos(yaw))
			var line := lerpf(-0.57, front_limit - 0.09, front) + 0.025 * sin(yaw * 5.0)
			# Leave the ears visible, with shorter sides on the close crop.
			var temple := 1.0 - smoothstep(0.0, 0.54, absf(cos(yaw)))
			line += 0.16 * temple
			var pitch := lerpf(asin(line), PI * 0.5, maxf(0.0, row / 7.0))
			var depth := -0.015 if row < 0 else offset * (0.88 + 0.12 * sin(yaw * 9.0 + pitch * 2.0))
			var point := head.point(_direction(yaw, pitch), depth)
			var taper := 1.0 - smoothstep(0.0, 5.0, float(row))
			point.x = lerpf(point.x, head.center.x, temple * taper * 0.17)
			ring.append(point)
		if row >= 0:
			for col in columns:
				var next := (col + 1) % columns
				_triangle(st, previous[col], previous[next], ring[next])
				if row < 7:
					_triangle(st, previous[col], ring[next], ring[col])
		previous = ring


## One tapered lock from `root` along `direction`, `length` long, bending by
## `bend` (added in full at the tip). `side` sets the flat axis of the lock.
static func _lock(st: SurfaceTool, root: Vector3, direction: Vector3, length: float, width: float, thickness: float, bend: Vector3, side: Vector3) -> void:
	var segments := 4
	var rings: Array[PackedVector3Array] = []
	var forward := direction.normalized()
	for index in range(segments):
		var t := float(index) / segments
		var center := root + forward * length * t + bend * t * t
		var tangent := (forward * length + bend * 2.0 * t).normalized()
		var across := (side - tangent * side.dot(tangent)).normalized()
		var depth := tangent.cross(across).normalized()
		var taper := pow(1.0 - t, 0.85)
		var ring := PackedVector3Array([
			center + across * width * taper,
			center + depth * thickness * taper,
			center - across * width * taper,
			center - depth * thickness * taper])
		rings.append(ring)
	var tip := root + forward * length + bend
	for index in range(segments - 1):
		var r0 := rings[index]
		var r1 := rings[index + 1]
		_inside = (_ring_center(r0) + _ring_center(r1)) * 0.5
		for corner in range(4):
			var next := (corner + 1) % 4
			_quad(st, r0[corner], r0[next], r1[next], r1[corner])
	var last := rings[segments - 1]
	_inside = _ring_center(last) * 0.6 + tip * 0.4
	for corner in range(4):
		_triangle(st, last[corner], last[(corner + 1) % 4], tip)
	var first := rings[0]
	_inside = _ring_center(first) + (_ring_center(rings[1]) - _ring_center(first)) * 0.5
	_triangle(st, first[0], first[2], first[1])
	_triangle(st, first[0], first[3], first[2])

static func _ring_center(ring: PackedVector3Array) -> Vector3:
	return (ring[0] + ring[1] + ring[2] + ring[3]) * 0.25

## Lock rooted on the head at spherical angles, growing along `direction`.
static func _head_lock(st: SurfaceTool, head: Head, yaw: float, pitch: float, direction: Vector3, length: float, width: float, bend: Vector3, side: Vector3 = Vector3.ZERO, thickness_ratio: float = 0.45) -> void:
	var d := _direction(yaw, pitch)
	var root := head.point(d, -0.012)
	var flat := side
	if flat == Vector3.ZERO:
		flat = Vector3.UP.cross(head.normal(d))
		if flat.length() < 0.1:
			flat = Vector3.RIGHT
	_lock(st, root, direction, length, width, width * thickness_ratio, bend, flat)

## Round blob (low-poly ellipsoid) at `center`.
static func _blob(st: SurfaceTool, center: Vector3, radius: Vector3) -> void:
	_inside = center
	var rows := 5
	var columns := 8
	for row in range(rows):
		for column in range(columns):
			var p0 := -PI * 0.5 + PI * float(row) / rows
			var p1 := -PI * 0.5 + PI * float(row + 1) / rows
			var y0 := TAU * float(column) / columns
			var y1 := TAU * float(column + 1) / columns
			_quad(st,
				center + _direction(y0, p0) * radius,
				center + _direction(y1, p0) * radius,
				center + _direction(y1, p1) * radius,
				center + _direction(y0, p1) * radius)

## Fringe: `count` locks along the front hairline, falling over the forehead.
static func _fringe(st: SurfaceTool, head: Head, count: int, spread: float, length: float, sweep: float) -> void:
	for index in range(count):
		var u := 0.0 if count == 1 else float(index) / (count - 1) * 2.0 - 1.0
		var yaw := u * spread
		var d := _direction(yaw, 0.62)
		var direction := Vector3(sin(yaw) * 0.25 + sweep, -0.55, 0.8).normalized()
		_head_lock(st, head, yaw, 0.62, direction, length * (1.0 - absf(u) * 0.25), 0.03, Vector3(sweep * 0.02, -0.012, 0.0) - head.normal(d) * 0.004)

static func _spiky(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.012, 0.4)
	var rings := [[0.15, 7, 0.028], [0.55, 6, 0.041], [0.95, 3, 0.048]]
	for ring: Array in rings:
		var pitch: float = ring[0]
		var count: int = ring[1]
		var length: float = ring[2]
		for index in range(count):
			var yaw := PI * 0.42 + (PI * 1.16) * float(index) / maxf(count - 1, 1) if pitch < 0.9 else -0.5 + float(index) * 0.5
			var d := _direction(yaw, pitch)
			var direction := (head.normal(d) + Vector3(0, 0.75, -0.35)).normalized()
			_head_lock(st, head, yaw, pitch, direction, length, 0.042, Vector3(0, 0.01, -0.02))
	# Big crown spikes and side spikes over the ears.
	for yaw: float in [-0.35, 0.35, 0.0]:
		var d := _direction(yaw, 1.0)
		_head_lock(st, head, yaw, 1.0, (head.normal(d) + Vector3(0, 0.6, 0.35)).normalized(), 0.052, 0.041, Vector3(0.012, -0.01, 0.012))
	for sign: float in [-1.0, 1.0]:
		var yaw := sign * 1.45
		var d := _direction(yaw, 0.15)
		_head_lock(st, head, yaw, 0.15, (head.normal(d) + Vector3(0, 0.2, -0.3)).normalized(), 0.028, 0.025, Vector3.ZERO)
	_fringe(st, head, 5, 0.66, 0.044, 0.34)

static func _swept(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.012, 0.38)
	for row in range(3):
		var pitch := 0.4 + 0.35 * row
		for index in range(7):
			var yaw := -1.1 + 2.2 * float(index) / 6.0
			var d := _direction(yaw, pitch)
			var direction := (Vector3(sin(yaw) * 0.3, 0.25, -1.0) + head.normal(d) * 0.4).normalized()
			_head_lock(st, head, yaw, pitch, direction, 0.097, 0.038, Vector3(0, -0.025, -0.01) - head.normal(d) * 0.02)
	for index in range(5):
		var yaw := -0.6 + 0.3 * index
		var d := _direction(yaw, 0.65)
		_head_lock(st, head, yaw, 0.65, Vector3(-0.75, -0.35, 0.55).normalized(), 0.063, 0.032, Vector3(-0.01, -0.01, 0) - head.normal(d) * 0.004)

static func _side_part(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.014, 0.42)
	for index in range(9):
		var yaw := -PI * 0.75 + PI * 1.5 * float(index) / 8.0
		var pitch := 0.95
		var d := _direction(yaw, pitch)
		var outward := Vector3(sin(yaw), -0.6, cos(yaw) * 0.6).normalized()
		_head_lock(st, head, yaw, pitch, outward, 0.078, 0.038, -head.normal(d) * 0.025, Vector3.ZERO, 0.35)
	for index in range(4):
		var yaw := 0.15 + 0.22 * index
		var d := _direction(yaw, 0.7)
		_head_lock(st, head, yaw, 0.7, Vector3(0.65, -0.45, 0.6).normalized(), 0.051, 0.034, -head.normal(d) * 0.006)

static func _curly(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.012, 0.42)
	var golden := PI * (3.0 - sqrt(5.0))
	for index in range(70):
		var y := 1.0 - 1.6 * float(index) / 69.0
		var radius := sqrt(maxf(0.0, 1.0 - y * y))
		var angle := golden * index
		var d := Vector3(cos(angle) * radius, y, sin(angle) * radius)
		if not _in_hairline(d, 0.45):
			continue
		var size := 0.026 + 0.008 * sin(index * 1.7)
		_blob(st, head.point(d, 0.012), Vector3(size, size * 0.9, size))

static func _braids(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.007, 0.45)
	# Cornrow ridges from front to back.
	for index in range(5):
		var yaw := -0.6 + 0.3 * index
		for step in range(9):
			var pitch := 0.75 - 0.2 * step
			var d := _direction(yaw + PI * 0.0, 1.2 - 0.22 * step)
			d = Vector3(d.x + sin(yaw) * 0.35, d.y, d.z - 0.15 * step)
			if not _in_hairline(d.normalized(), 0.45) or pitch < -1.1:
				continue
			_blob(st, head.point(d, 0.008), Vector3(0.016, 0.016, 0.018))
	for sign: float in [-1.0, 1.0]:
		var start := head.point(Vector3(sign * 0.55, -0.15, -0.8), 0.0)
		for step in range(8):
			var center := start + Vector3(sign * 0.006 * step, -0.034 * step, -0.004 * step)
			var size := 0.022 - 0.0012 * step
			_blob(st, center, Vector3(size, size * 1.15, size))

static func _tied_back(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.012, 0.4)
	var knot := head.point(Vector3(0, 0.45, -0.9), 0.01)
	_blob(st, knot, Vector3(0.035, 0.035, 0.03))
	_lock(st, knot + Vector3(0, -0.01, -0.01), Vector3(0, -0.55, -0.85), 0.2, 0.045, 0.035, Vector3(0, -0.09, 0.03), Vector3.RIGHT)
	_fringe(st, head, 3, 0.4, 0.075, 0.25)
	for sign: float in [-1.0, 1.0]:
		var yaw := sign * 1.05
		_head_lock(st, head, yaw, 0.2, Vector3(sign * 0.2, -1.0, 0.25).normalized(), 0.09, 0.026, Vector3.ZERO)

static func _long(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.014, 0.4)
	for index in range(11):
		var yaw := PI * 0.4 + PI * 1.2 * float(index) / 10.0
		var d := _direction(yaw, 0.35)
		var outward := Vector3(sin(yaw) * 0.35, -1.0, cos(yaw) * 0.35).normalized()
		_head_lock(st, head, yaw, 0.35, outward, 0.21, 0.05, Vector3(sin(yaw) * 0.03, -0.02, cos(yaw) * 0.03), Vector3.ZERO, 0.4)
	for index in range(7):
		var yaw := PI * 0.5 + PI * float(index) / 6.0
		var d := _direction(yaw, 0.85)
		_head_lock(st, head, yaw, 0.85, (Vector3(sin(yaw), -0.4, cos(yaw))).normalized(), 0.12, 0.045, -head.normal(d) * 0.03)
	_fringe(st, head, 5, 0.6, 0.095, 0.0)

static func _mohawk(st: SurfaceTool, head: Head) -> void:
	_cap(st, head, 0.004, 0.45)
	for index in range(8):
		var pitch := PI * 0.5 - 1.6 * float(index) / 7.0 + 0.45
		var yaw := 0.0
		if pitch > PI * 0.5:
			pitch = PI - pitch
			yaw = PI
		var d := _direction(yaw, pitch)
		var direction := (head.normal(d) * 0.8 + Vector3(0, 0.55, -0.35)).normalized()
		_head_lock(st, head, yaw, pitch, direction, 0.085 + 0.02 * sin(float(index) / 7.0 * PI), 0.04, Vector3(0, 0.0, -0.02), Vector3(0, 0, 1), 0.3)

static func _headband(st: SurfaceTool, head: Head) -> void:
	_inside = head.center
	var columns := 32
	var half_height := 0.013
	for column in range(columns):
		var a0 := TAU * float(column) / columns
		var a1 := TAU * float(column + 1) / columns
		var p0 := _band_point(head, a0)
		var p1 := _band_point(head, a1)
		_quad(st, p0 + Vector3(0, -half_height, 0), p1 + Vector3(0, -half_height, 0), p1 + Vector3(0, half_height, 0), p0 + Vector3(0, half_height, 0))

static func _band_point(head: Head, angle: float) -> Vector3:
	# Tilted ring: high on the forehead, lower at the back.
	var pitch := lerpf(0.05, 0.5, (cos(angle) + 1.0) * 0.5)
	return head.point(_direction(angle, pitch), 0.016)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(st, a, b, c)
	_triangle(st, a, c, d)

## Adds a triangle wound clockwise as seen from outside, Godot's front-face
## convention, "outside" meaning away from `_inside`, the axis or centre of the
## primitive being built. Consistent winding gives outward normals and lets the
## outline pass cull front faces.
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var face := (b - a).cross(c - a)
	var outward := (a + b + c) / 3.0 - _inside
	if face.dot(outward) > 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
