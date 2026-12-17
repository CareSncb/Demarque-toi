extends RefCounted
class_name KitMesh
## Prepares a Universal Base Characters body mesh for the kit shader
## (src/shaders/toon_body.gdshader): every vertex gets its rest position
## (UV2 = normalised x, y in metres; COLOR.a = 1 on the back) and its kit region
## (COLOR.r = region / 8), so one shared mesh can wear any kit.
##
## Regions come from the rest (T-pose) position, measured on the male body and
## scaled for other bodies:
##   y < 0.115            boots
##   y < 0.47             socks
##   y < 0.60             knees (skin)
##   y < 1.02             shorts
##   y < 1.53, |x| < 0.36 shirt (short sleeves, collar)
##   y >= 1.58            head
##   anything else        skin (forearms, hands, neck)

const REGION_BOOTS: int = 0
const REGION_SOCKS: int = 1
const REGION_SHORTS: int = 2
const REGION_SHIRT: int = 3
const REGION_SKIN: int = 4
const REGION_HEAD: int = 6
## Head-bone height of the male body, the reference for every threshold.
const REFERENCE_HEAD_HEIGHT: float = 1.5998
## Hand reach of the male body (max |x| in T-pose).
const REFERENCE_ARM_SPAN: float = 0.929

static var _cache: Dictionary = {}
static var _numbers: Texture2D


# One shared atlas. All kit numbers reuse these ten original outlines.
static func numbers() -> Texture2D:
	if _numbers != null:
		return _numbers
	var paths := [
		"M29 17H51Q64 17 64 31V96Q64 111 51 111H29Q16 111 16 96V31Q16 17 29 17Z",
		"M21 34L43 17V111M23 111H63",
		"M16 36V29Q16 17 30 17H50Q64 17 64 30V42Q64 50 55 58L16 94V111H65",
		"M16 28Q16 17 31 17H49Q64 17 64 30V46Q64 63 47 63H30M47 63Q64 63 64 79V97Q64 111 49 111H30Q16 111 16 98",
		"M53 111V17H44L13 75V81H68",
		"M63 17H17V61H46Q64 61 64 76V97Q64 111 50 111H30Q16 111 16 99",
		"M61 25Q60 17 48 17H32Q16 17 16 33V95Q16 111 31 111H49Q64 111 64 96V75Q64 60 49 60H33Q16 60 16 74",
		"M13 17H65V26L30 111",
		"M31 63Q16 63 16 47V32Q16 17 31 17H49Q64 17 64 32V47Q64 63 49 63H31Q16 63 16 79V96Q16 111 31 111H49Q64 111 64 96V79Q64 63 49 63",
		"M18 101Q18 111 32 111H48Q64 111 64 94V33Q64 17 49 17H31Q16 17 16 32V52Q16 67 31 67H49Q64 67 64 52"]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="800" height="128">'
	for i in paths.size():
		svg += '<path transform="translate(%d 0)" d="%s" stroke="#ffffff" fill="none" stroke-width="16" stroke-linecap="square" stroke-linejoin="round"/>' % [80 * i, paths[i]]
	var image := Image.new()
	if image.load_svg_from_string(svg + "</svg>") != OK:
		push_error("Cannot rasterise kit numbers")
		return null
	image.generate_mipmaps()
	_numbers = ImageTexture.create_from_image(image)
	return _numbers

## Region of a rest-pose vertex already normalised to the male body.
static func region_for(rest: Vector3) -> int:
	var y := rest.y
	var ax := absf(rest.x)
	if y < 0.115:
		return REGION_BOOTS
	if y < 0.47:
		return REGION_SOCKS
	if y < 0.60:
		return REGION_SKIN
	if y < 1.02 and ax < 0.3:
		return REGION_SHORTS
	if y >= 1.58:
		return REGION_HEAD
	if ax < 0.36 and (y < 1.53 or ax > 0.108):
		return REGION_SHIRT
	return REGION_SKIN

## Passes of neighbour averaging applied to the normals: removes the small
## muscle detail of the base body, which cel shading would turn into stripes.
const SMOOTHING_PASSES: int = 4
## Retain the sculpted brows, cheekbones and nose under directional light.
const HEAD_ROUNDING: float = 0.29

## Copy of `mesh` (surface 0) with the kit data in ARRAY_COLOR and softened
## normals. Cached per source mesh, so every player of a body type shares one
## mesh. `head_height` and `arm_span` describe the body (see the reference
## constants); `head_center` and `head_radii` give its head ellipsoid.
static func prepare(mesh: Mesh, head_height: float, arm_span: float, head_center: Vector3, head_radii: Vector3) -> ArrayMesh:
	if _cache.has(mesh):
		return _cache[mesh]
	var y_scale := REFERENCE_HEAD_HEIGHT / maxf(head_height, 0.01)
	var x_scale := REFERENCE_ARM_SPAN / maxf(arm_span, 0.01)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	var regions := PackedInt32Array()
	regions.resize(vertices.size())
	for index in range(vertices.size()):
		var rest := Vector3(vertices[index].x * x_scale, vertices[index].y * y_scale, vertices[index].z)
		regions[index] = region_for(rest)
		colors[index] = Color(
			float(regions[index]) / 8.0,
			clampf(rest.x * 0.5 + 0.5, 0.0, 1.0),
			clampf(rest.y * 0.5, 0.0, 1.0),
			1.0 if rest.z < -0.01 else 0.0)
	arrays[Mesh.ARRAY_COLOR] = colors
	# Full-precision rest position for the shader, which recomputes the region
	# per pixel so kit borders are clean lines (see toon_body.gdshader).
	var rest_xy := PackedVector2Array()
	rest_xy.resize(vertices.size())
	for index in range(vertices.size()):
		rest_xy[index] = Vector2(vertices[index].x * x_scale, vertices[index].y * y_scale)
	arrays[Mesh.ARRAY_TEX_UV2] = rest_xy
	# Custom channels (unused) would need their format flags: drop them.
	for channel in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arrays[channel] = null
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	arrays[Mesh.ARRAY_NORMAL] = soften_normals(vertices, arrays[Mesh.ARRAY_NORMAL], indices, regions, head_center, head_radii)
	var baked := ArrayMesh.new()
	# Select the most detailed imported index list within the mobile budget.
	var lods := lods_of(mesh, vertices.size())
	var budget := int(GameData.quality()["body_faces"])
	var best := 0
	for indices_lod: PackedInt32Array in lods.values():
		if indices_lod.size() > best and indices_lod.size() <= budget * 3:
			arrays[Mesh.ARRAY_INDEX] = indices_lod
			best = indices_lod.size()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[mesh] = baked
	return baked

## The levels of detail of surface 0 of `mesh`, as add_surface_from_arrays
## expects them: {edge length: index array}. Empty when the mesh has none.
static func lods_of(mesh: Mesh, vertex_count: int) -> Dictionary:
	var result := {}
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	# The engine stores indices on 16 bits when the vertices fit, else 32.
	var wide := vertex_count > 65535
	for lod: Variant in surface.get("lods", []):
		var data: PackedByteArray = lod.get("index_data", PackedByteArray())
		var indices := data.to_int32_array() if wide else PackedInt32Array()
		if not wide:
			indices.resize(data.size() / 2)
			for index in range(indices.size()):
				indices[index] = data.decode_u16(index * 2)
		if not indices.is_empty():
			result[float(lod.get("edge_length", 0.0))] = indices
	return result

## Smoothed normals: vertices sharing a position are merged, every normal is
## averaged with its neighbours SMOOTHING_PASSES times, then head normals lean
## towards the ellipsoid normal by HEAD_ROUNDING.
static func soften_normals(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, regions: PackedInt32Array, head_center: Vector3, head_radii: Vector3) -> PackedVector3Array:
	var group_of := PackedInt32Array()
	group_of.resize(vertices.size())
	var groups: Dictionary = {}
	for index in range(vertices.size()):
		var key := Vector3i((vertices[index] * 20000.0).round())
		if not groups.has(key):
			groups[key] = groups.size()
		group_of[index] = groups[key]
	var count := groups.size()
	var smooth := PackedVector3Array()
	smooth.resize(count)
	for index in range(vertices.size()):
		smooth[group_of[index]] += normals[index]
	var neighbours: Array[PackedInt32Array] = []
	neighbours.resize(count)
	for triangle in range(0, indices.size(), 3):
		for corner in range(3):
			var a := group_of[indices[triangle + corner]]
			var b := group_of[indices[triangle + (corner + 1) % 3]]
			if not neighbours[a].has(b):
				neighbours[a].append(b)
				neighbours[b].append(a)
	for index in range(count):
		smooth[index] = smooth[index].normalized()
	for _pass in range(SMOOTHING_PASSES):
		var next := PackedVector3Array()
		next.resize(count)
		for index in range(count):
			var sum := smooth[index]
			for other in neighbours[index]:
				sum += smooth[other]
			next[index] = sum.normalized()
		smooth = next
	var result := PackedVector3Array()
	result.resize(vertices.size())
	for index in range(vertices.size()):
		var normal := smooth[group_of[index]]
		if regions[index] == REGION_HEAD:
			var local := (vertices[index] - head_center) / head_radii
			var ellipsoid := Vector3(local.x / head_radii.x, local.y / head_radii.y, local.z / head_radii.z).normalized()
			normal = normal.lerp(normals[index], 0.55).lerp(ellipsoid, HEAD_ROUNDING).normalized()
		result[index] = normal
	return result
