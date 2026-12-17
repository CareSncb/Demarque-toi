extends CharacterRig
class_name MangaRig
## The manga footballer: a Quaternius Universal Base Character (CC0) drawn with
## cel shading and an ink outline, wearing the team kit painted by
## toon_body.gdshader, a procedural manga haircut (HairBuilder), a painted
## face that changes with the expression (FacePainter) and the football
## animation library (tools/dev/build_animation_library.gd).
##
## Animation: an AnimationTree blends idle/walk/jog/sprint by speed and plays
## every action as a one-shot, stretched to the duration PlayerCharacter asks.

const BODY_SCENES: Dictionary = {
	"male": "res://assets/characters/quaternius/body/Superhero_Male_FullBody.gltf",
	"female": "res://assets/characters/quaternius/body/Superhero_Female_FullBody.gltf"
}
const LIBRARY_PATH: String = "res://assets/characters/animations/football_library.res"
const BODY_SHADER: Shader = preload("res://src/shaders/toon_body.gdshader")
const OUTLINE_SHADER: Shader = preload("res://src/shaders/toon_outline.gdshader")
const HAIR_SHADER: Shader = preload("res://src/shaders/toon_hair.gdshader")
## Skin tones 0-3, the same palette as the profile screen (tactical_rules.gd).
const SKIN_TONES: Array[Color] = [Color("#f1c8a4"), Color("#d9a078"), Color("#aa704e"), Color("#714733")]
## Width multiplier of the body for each build.
const BUILD_WIDTH: Dictionary = {"slim": 0.94, "athletic": 1.0, "sturdy": 1.07}
## Kid-like manga proportions: a bigger head on the adult base body.
const HEAD_SCALE: float = 1.22
## Default clip for each PlayerCharacter state; idle and run use locomotion.
const STATE_CLIPS: Dictionary = {
	"turn": "turn", "control": "control", "pass": "pass", "shot": "shot", "header": "header",
	"tackle": "tackle", "save": "save", "react_hit": "react_hit", "celebrate": "celebrate",
	"dejected": "dejected", "technique": "tech_shot_power"
}
## Locomotion blend points: clip -> speed ratio.
const LOCOMOTION_POINTS: Dictionary = {"idle": 0.0, "walk": 0.3, "jog": 0.62, "sprint": 1.0}
const KIT_PATTERNS: Dictionary = {"plain": 0, "sash": 1, "stripes": 2, "hoops": 3}
## Visual layer of the hair, kept out of the face decal's projection.
const HAIR_LAYER: int = 2

var body_type: String = "male"
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var animation_tree: AnimationTree
var body_material: ShaderMaterial
var face_decal: Decal
var hair_instance: MeshInstance3D
var expression: String = "neutral"
var _blink_face: Texture2D
var _open_face: Texture2D
var blinking := false
var current_clip: String = ""
## Seconds of fade between locomotion and actions.
var fade_seconds: float = 0.12

var _look: Dictionary = {}
var _body_root: Node3D
var _scene_root: Node3D
var _action_node: AnimationNodeAnimation
var _one_shot: AnimationNodeOneShot
var _library: AnimationLibrary
var _bone_cache: Dictionary = {}
var _head_bounds: AABB

## Build the character for `player` wearing `team`'s kit. Safe to call again
## to restyle the same rig.
func apply_look(player: PlayerData, team: TeamData) -> void:
	_look = player.look.duplicate() if player != null else {}
	if player != null:
		var variant := absi(player.id.hash() + player.number)
		if not _look.has("eyes"):
			_look.eyes = PlayerData.EYES[variant % PlayerData.EYES.size()]
		if not _look.has("brows"):
			_look.brows = PlayerData.BROWS[(variant >> 2) % PlayerData.BROWS.size()]
		if not _look.has("eye_color"):
			_look.eye_color = ["#634228", "#405054", "#4d382b", "#61603e"][(variant >> 4) % 4]
	var wanted := String(_look.get("body", "male"))
	if not BODY_SCENES.has(wanted):
		wanted = "male"
	if _scene_root == null or wanted != body_type:
		body_type = wanted
		_build_body()
	var height := float(_look.get("height", 1.0))
	var width := float(BUILD_WIDTH.get(String(_look.get("build", "athletic")), 1.0))
	_body_root.scale = Vector3(width, 0.94, width) * height
	_apply_kit(player, team)
	_build_hair(player, team)
	_build_accessories(player, team)
	_blink_face = FacePainter.texture_for(_look, "blink")
	set_expression(expression)

func _build_body() -> void:
	if _body_root != null:
		_body_root.queue_free()
	_bone_cache.clear()
	_body_root = Node3D.new()
	_body_root.name = "Body"
	# The base characters face +Z; PlayerCharacter faces -Z.
	_body_root.rotation.y = PI
	add_child(_body_root)
	_scene_root = (load(BODY_SCENES[body_type]) as PackedScene).instantiate()
	_body_root.add_child(_scene_root)
	skeleton = _scene_root.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.find_bone("Head")
	skeleton.set_bone_pose_scale(head, Vector3.ONE * HEAD_SCALE)
	_head_bounds = _head_box()
	var head_box := _head_bounds
	for mesh_instance: MeshInstance3D in _scene_root.find_children("*", "MeshInstance3D", true, false):
		var lowered := String(mesh_instance.name).to_lower()
		if lowered.contains("eye"):
			# Realistic eyes and brows give way to the painted manga face.
			mesh_instance.visible = false
			continue
		var head_height := skeleton.get_bone_global_rest(head).origin.y
		var arm_span := mesh_instance.mesh.get_aabb().end.x
		mesh_instance.mesh = KitMesh.prepare(mesh_instance.mesh, head_height, arm_span, head_box.get_center(), head_box.size * 0.5)
		body_material = ShaderMaterial.new()
		body_material.shader = BODY_SHADER
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		if GameData.quality()["outline"]:
			body_material.next_pass = outline
		mesh_instance.material_override = body_material
		mesh_instance.layers = 1
	_build_face(head_box)
	_build_animation()

## Bounding box of the head vertices in rest space (above the head bone).
func _head_box() -> AABB:
	var head_y := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin.y
	var box := AABB()
	var first := true
	for mesh_instance: MeshInstance3D in _scene_root.find_children("*", "MeshInstance3D", true, false):
		if String(mesh_instance.name).to_lower().contains("eye"):
			continue
		var vertices: PackedVector3Array = mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if vertex.y > head_y + 0.01 and absf(vertex.x) < 0.12:
				if first:
					box = AABB(vertex, Vector3.ZERO)
					first = false
				else:
					box = box.expand(vertex)
	# The nose sticks out of the skull: keep the ellipsoid on the skull.
	box.size.z -= 0.02
	return box

## Node under the bone `bone_name` whose local space is the character's rest
## space, so geometry built in rest space follows that bone.
func _rest_space_on_bone(bone_name: String) -> Node3D:
	if _bone_cache.has(bone_name):
		return _bone_cache[bone_name]
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone_name
	skeleton.add_child(attachment)
	var space := Node3D.new()
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(bone_name))
	space.transform = rest.affine_inverse()
	attachment.add_child(space)
	_bone_cache[bone_name] = space
	return space

func _build_face(head_box: AABB) -> void:
	var eyes_box := AABB()
	for mesh_instance: MeshInstance3D in _scene_root.find_children("*", "MeshInstance3D", true, false):
		if String(mesh_instance.name) == "Eyes":
			eyes_box = mesh_instance.mesh.get_aabb()
	if eyes_box.size == Vector3.ZERO:
		eyes_box = AABB(head_box.get_center() + Vector3(-0.05, -0.01, 0.05), Vector3(0.1, 0.03, 0.03))
	var canvas := 0.144
	face_decal = Decal.new()
	face_decal.name = "Face"
	face_decal.size = Vector3(canvas, 0.11, canvas)
	var eye_center := eyes_box.get_center()
	# Eyes sit at y = 72 of the 256 px canvas (FacePainter).
	var canvas_center_y := eye_center.y - (128.0 - 72.0) / 256.0 * canvas
	face_decal.position = Vector3(0.0, canvas_center_y, head_box.end.z - 0.02)
	face_decal.rotation.x = PI * 0.5
	face_decal.upper_fade = 0.02
	face_decal.lower_fade = 0.02
	face_decal.normal_fade = 0.25
	face_decal.cull_mask = 1
	_rest_space_on_bone("Head").add_child(face_decal)

func _build_animation() -> void:
	_library = load(LIBRARY_PATH)
	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	_scene_root.add_child(animation_player)
	animation_player.root_node = NodePath("..")
	animation_player.add_animation_library("", _library)
	var root := AnimationNodeBlendTree.new()
	var locomotion := AnimationNodeBlendSpace2D.new()
	for direction: int in [-1, 0, 1]:
		for clip: String in LOCOMOTION_POINTS:
			var ratio := float(LOCOMOTION_POINTS[clip])
			if direction != 0 and is_zero_approx(ratio):
				continue
			var point := AnimationNodeAnimation.new()
			point.animation = clip
			if direction < 0:
				point.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
			var pos := Vector2(direction * ratio, ratio if direction == 0 else 0.0)
			locomotion.add_blend_point(point, pos, -1, StringName(clip + str(direction + 1)))
	# Reverse gait while running backwards, plus diagonal backpedals.
	for x in [-0.65, 0.0, 0.65]:
		var back := AnimationNodeAnimation.new()
		back.animation = "jog"
		back.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
		locomotion.add_blend_point(back, Vector2(x, -1.0), -1, StringName("back" + str(locomotion.get_blend_point_count())))
	locomotion.sync = true
	root.add_node("locomotion", locomotion)
	root.add_node("cadence", AnimationNodeTimeScale.new())
	root.connect_node("cadence", 0, "locomotion")
	_action_node = AnimationNodeAnimation.new()
	_action_node.animation = "shot"
	root.add_node("action", _action_node)
	root.add_node("action_speed", AnimationNodeTimeScale.new())
	root.add_node("action_seek", AnimationNodeTimeSeek.new())
	_one_shot = AnimationNodeOneShot.new()
	_one_shot.fadein_time = fade_seconds
	_one_shot.fadeout_time = fade_seconds * 1.5
	root.add_node("one_shot", _one_shot)
	root.connect_node("action_seek", 0, "action")
	root.connect_node("action_speed", 0, "action_seek")
	root.connect_node("one_shot", 0, "cadence")
	root.connect_node("one_shot", 1, "action_speed")
	root.connect_node("output", 0, "one_shot")
	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	_scene_root.add_child(animation_tree)
	animation_tree.root_node = NodePath("..")
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = root
	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation_tree.active = true
	animation_tree.set("parameters/action_speed/scale", 1.0)
	animation_tree.set("parameters/locomotion/blend_position", Vector2.ZERO)

func _apply_kit(player: PlayerData, team: TeamData) -> void:
	var kit: Dictionary = team.kit if team != null else {}
	var main: Color = kit.get("main", Color("#d75236"))
	var secondary: Color = kit.get("secondary", Color("#ffd66b"))
	var keeper := player != null and player.slot == "gk"
	if keeper:
		main = kit.get("keeper", main)
		secondary = kit.get("keeper_secondary", secondary)
	body_material.set_shader_parameter("digits", KitMesh.numbers())
	body_material.set_shader_parameter("shirt_main", main)
	body_material.set_shader_parameter("shirt_secondary", secondary)
	body_material.set_shader_parameter("shorts_color", kit.get("shorts", Color("#1d2638")))
	body_material.set_shader_parameter("socks_color", main if keeper else kit.get("socks", main))
	var pattern := "plain" if keeper else String(kit.get("pattern", "plain"))
	body_material.set_shader_parameter("pattern", int(KIT_PATTERNS.get(pattern, 0)))
	body_material.set_shader_parameter("shirt_number", player.number if player != null else 10)
	var skin := clampi(int(_look.get("skin", 1)), 0, SKIN_TONES.size() - 1)
	body_material.set_shader_parameter("skin_color", SKIN_TONES[skin])
	body_material.set_shader_parameter("keeper_gloves", String(_look.get("accessory", "")) == "gloves")

func _build_hair(_player: PlayerData, team: TeamData) -> void:
	if hair_instance != null:
		hair_instance.queue_free()
	var box := _head_bounds
	var style := String(_look.get("hair", "spiky"))
	var with_band := String(_look.get("accessory", "")) == "headband"
	var mesh := HairBuilder.build(style, box.get_center(), box.size * 0.5, with_band)
	hair_instance = MeshInstance3D.new()
	hair_instance.name = "Hair"
	hair_instance.mesh = mesh
	hair_instance.layers = 1 << (HAIR_LAYER - 1)
	var hair_material := ShaderMaterial.new()
	hair_material.shader = HAIR_SHADER
	hair_material.set_shader_parameter("hair_color", Color(String(_look.get("hair_color", "#2a1f33"))))
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	hair_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hair_instance.set_surface_override_material(0, hair_material)
	if mesh.get_surface_count() > 1:
		var band := ShaderMaterial.new()
		band.shader = HAIR_SHADER
		var kit: Dictionary = team.kit if team != null else {}
		band.set_shader_parameter("hair_color", kit.get("secondary", Color.WHITE))
		band.set_shader_parameter("highlight_strength", 0.0)
		band.next_pass = outline
		hair_instance.set_surface_override_material(1, band)
	_rest_space_on_bone("Head").add_child(hair_instance)

## Wristbands, captain armband.
func _build_accessories(player: PlayerData, team: TeamData) -> void:
	for node in find_children("*", "", true, false):
		if node.is_in_group("manga_accessory"):
			node.queue_free()
	var accessory := String(_look.get("accessory", ""))
	var kit: Dictionary = team.kit if team != null else {}
	if accessory == "wristbands":
		for side: String in ["l", "r"]:
			_add_band("lowerarm_" + side, "hand_" + side, 0.82, 0.042, 0.03, kit.get("secondary", Color.WHITE))
	if accessory == "captain_band" or (player != null and player.captain):
		_add_band("upperarm_l", "lowerarm_l", 0.55, 0.062, 0.045, Color("#ffd23f"))

## Ring around the segment from bone `from_bone` to `to_bone`, at fraction `at`.
func _add_band(from_bone: String, to_bone: String, at: float, radius: float, half_width: float, color: Color) -> void:
	var start := skeleton.get_bone_global_rest(skeleton.find_bone(from_bone)).origin
	var finish := skeleton.get_bone_global_rest(skeleton.find_bone(to_bone)).origin
	var axis := (finish - start).normalized()
	var center := start.lerp(finish, at)
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = half_width * 2.0
	tube.radial_segments = 14
	tube.rings = 1
	var band := MeshInstance3D.new()
	band.mesh = tube
	band.add_to_group("manga_accessory")
	var up := Vector3.UP
	var side := axis.cross(up)
	if side.length() < 0.1:
		side = axis.cross(Vector3.FORWARD)
	side = side.normalized()
	band.transform = Transform3D(Basis(side, axis, side.cross(axis)), center)
	var material := ShaderMaterial.new()
	material.shader = HAIR_SHADER
	material.set_shader_parameter("hair_color", color)
	material.set_shader_parameter("highlight_strength", 0.0)
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	material.next_pass = outline
	band.material_override = material
	_rest_space_on_bone(from_bone).add_child(band)

func play_state(state_name: String, blend_seconds: float, duration: float = 0.0, clip_name: String = "") -> void:
	if animation_tree == null:
		return
	if state_name == "idle" or state_name == "run":
		current_clip = ""
		if animation_tree.get("parameters/one_shot/active"):
			animation_tree.set("parameters/one_shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		return
	var clip := clip_name if not clip_name.is_empty() and _library.has_animation(clip_name) else String(STATE_CLIPS.get(state_name, ""))
	if clip.is_empty() or not _library.has_animation(clip):
		return
	var length := _library.get_animation(clip).length
	var scale := 1.0 if duration <= 0.0 else length / duration
	current_clip = clip
	_action_node.animation = clip
	_one_shot.fadein_time = maxf(blend_seconds, 0.0)
	animation_tree.set("parameters/action_speed/scale", scale)
	animation_tree.set("parameters/one_shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## Fraction (0-1) of `clip` at which the ball is touched, from the clip's
## "contact" in animations.json; 0.5 when the clip has none.
func contact_fraction(clip: String) -> float:
	if _library == null or not _library.has_animation(clip):
		return 0.5
	return float(_library.get_animation(clip).get_meta("contact", 0.5))

func set_locomotion(speed_ratio: float) -> void:
	if animation_tree != null:
		animation_tree.set("parameters/locomotion/blend_position", Vector2(0, clampf(speed_ratio, 0.0, 1.0)))

func set_expression(value: String) -> void:
	expression = value
	if face_decal != null:
		blinking = false
		_open_face = FacePainter.texture_for(_look, value)
		face_decal.texture_albedo = _open_face


func blink(closed: bool) -> void:
	closed = closed and expression == "neutral"
	if blinking == closed or face_decal == null:
		return
	blinking = closed
	face_decal.texture_albedo = _blink_face if closed else _open_face

func anchor_position(anchor: String) -> Vector3:
	if skeleton == null:
		return global_position
	match anchor:
		"head":
			return _bone_world("Head") + Vector3(0, 0.12 * _body_root.scale.y, 0)
		"chest":
			return _bone_world("spine_03")
		"right_foot":
			return _bone_world("ball_r")
		"left_foot":
			return _bone_world("ball_l")
		"ball_carry":
			var foot := _bone_world("ball_r")
			var forward := -global_transform.basis.z.normalized()
			return Vector3(foot.x, global_position.y, foot.z) + forward * 0.25 * _body_root.scale.y
	return global_position

func _bone_world(bone_name: String) -> Vector3:
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin


func stride(local_move: Vector2, cadence: float) -> void:
	animation_tree.set("parameters/locomotion/blend_position", local_move.limit_length())
	animation_tree.set("parameters/cadence/scale", cadence)


func sample_gesture(plan: Dictionary, elapsed: float) -> void:
	var duration := float(plan["full_duration"])
	var clip := String(plan["clip"])
	var blend := minf(GameData.view("blend_seconds"), float(plan["contact_at"]) - float(plan["start"]))
	play_state(plan["state"], blend, duration, clip)
	var length := _library.get_animation(clip).length
	animation_tree.set("parameters/action_seek/seek_request", length * (float(plan["skip"]) + elapsed) / duration)
