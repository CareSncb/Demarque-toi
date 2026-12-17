class_name PlayerScreen
extends Control
## Portrait "Mon joueur": the child dresses his own player (hair, hair colour,
## skin, accessory), seen in 3D. Accessories open with trophies, special hair
## colours with daily challenges (PlayerLook). Kept in the profile ("look").

signal back_pressed

var save := SaveSystem.new()
var trophies := TrophyManager.new()
## Today's date (tests set it).
var today := DailyChallenge.today()
## The chosen look (only the keys the child picked).
var look: Dictionary = {}
## Choice buttons by kind, then by value (tests press them).
var buttons: Dictionary = {}

var _rig: MangaRig
var _stage: Node3D
var _base: Dictionary = {}
var _trophies := 0
var _daily := 0
var _time := 0.0
var _old_rigs: Array[Node] = []


func _ready() -> void:
	trophies.load_now()
	var profile := save.load_profile()
	look = (profile.get("look", {}) as Dictionary).duplicate()
	_trophies = PlayerLook.earned(trophies)
	_daily = int(DailyChallenge.status(profile, today)["done"])
	var team: TeamData = GameData.teams()[0]
	var slot_player := team.player_in_slot(String(profile.get("role", "LEFT")).to_lower())
	_base = slot_player.look.duplicate() if slot_player != null else {}
	_fit()
	get_viewport().size_changed.connect(_fit)
	var background := ColorRect.new()
	background.color = Color("#07172e")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var back := _button(GameData.text("player.back"), Color("#132f50"), Color.WHITE, 15)
	back.pressed.connect(func() -> void: back_pressed.emit())
	top.add_child(back)
	var title := _label(GameData.text("player.title"), 30, Color("#d6ff42"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	column.add_child(_preview(team))
	for kind: String in ["hair", "hair_color", "skin", "accessory"]:
		column.add_child(_label(GameData.text("player.%s" % kind), 18, Color("#b2ccdf")))
		column.add_child(_choices(kind))
	var hint := _label(GameData.text("player.rewards"), 14, Color("#c8dff1"))
	column.add_child(hint)
	_refresh()


func _exit_tree() -> void:
	for rig in _old_rigs:
		rig.free()
	_old_rigs.clear()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


## The 3D player, turning slowly, in his club's kit.
func _preview(team: TeamData) -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = Vector2(0, 330)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_2X
	box.add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#123659")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#9fc4e8")
	environment.environment.ambient_light_energy = 0.7
	viewport.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.1, 2.6)
	camera.fov = 36.0
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.9, 0.0), Vector3.UP)
	viewport.add_child(camera)
	_stage = Node3D.new()
	_stage.set_meta("team", team)
	viewport.add_child(_stage)
	var floor := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.8
	disc.bottom_radius = 0.8
	disc.height = 0.02
	floor.mesh = disc
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("#2d8a4b")
	floor.material_override = grass
	viewport.add_child(floor)
	return box


func _process(delta: float) -> void:
	if _stage != null:
		# Swings gently around the front view.
		_time += delta
		_stage.rotation.y = sin(_time * 0.6) * 0.6
	if _rig != null and _rig.animation_tree != null:
		_rig.animation_tree.advance(delta)


## One row of choices for `kind`.
func _choices(kind: String) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	buttons[kind] = {}
	for value: Variant in PlayerLook.options()[kind]:
		var text := _value_text(kind, value)
		var b := _button(text, Color("#153454"), Color.WHITE, 15)
		b.custom_minimum_size = Vector2(52 if kind in ["hair_color", "skin"] else 96, 44)
		if kind == "hair_color" or kind == "skin":
			var swatch := ColorRect.new()
			swatch.color = Color(String(value)) if kind == "hair_color" else MangaRig.SKIN_TONES[int(value)]
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			swatch.set_anchors_preset(Control.PRESET_FULL_RECT)
			swatch.offset_left = 6
			swatch.offset_top = 6
			swatch.offset_right = -6
			swatch.offset_bottom = -6
			b.add_child(swatch)
		b.pressed.connect(choose.bind(kind, value))
		flow.add_child(b)
		buttons[kind][str(value)] = b
	return flow


func _value_text(kind: String, value: Variant) -> String:
	match kind:
		"hair":
			return str(PlayerData.HAIR_STYLES.find(String(value)) + 1)
		"accessory":
			return GameData.text("player.accessories.%s" % value)
	return ""


## Picks `value` for `kind` (if open), saves it and dresses the player.
func choose(kind: String, value: Variant) -> void:
	if not PlayerLook.is_open(kind, value, _trophies, _daily):
		return
	look[kind] = value
	var profile := save.load_profile()
	profile["look"] = look.duplicate()
	save.save_profile(profile)
	_refresh()


## The look shown (the same as in a match).
func shown_look() -> Dictionary:
	return PlayerLook.merged(_base, {"look": look}, _trophies, _daily)


func _refresh() -> void:
	var current := shown_look()
	for kind: String in buttons:
		for key: String in buttons[kind]:
			var b: Button = buttons[kind][key]
			var value: Variant = int(key) if kind == "skin" else key
			var open := PlayerLook.is_open(kind, value, _trophies, _daily)
			b.disabled = not open
			var need := PlayerLook.needs(kind, value)
			if not open:
				b.tooltip_text = GameData.text("player.need_daily" if kind == "hair_color" else "player.need_trophies") % need
				if kind == "accessory":
					b.text = "🔒 " + GameData.text("player.need_trophies") % need
			var picked := str(current.get(kind, "")) == key
			b.modulate = Color(1.0, 1.0, 1.0, 1.0 if open else 0.45)
			var style := b.get_theme_stylebox("normal") as StyleBoxFlat
			if style != null:
				style.border_color = Color("#d6ff42") if picked else Color("#153454")
				style.set_border_width_all(4 if picked else 0)
	if _rig != null:
		# Out of the scene at once, freed when the screen closes: freeing a
		# rig while its viewport still draws leaves dangling materials.
		_stage.remove_child(_rig)
		_old_rigs.append(_rig)
	var player := PlayerData.from_dict({"id": "child", "number": 7, "name": "", "look": current})
	player.is_avatar = true
	_rig = MangaRig.new()
	_stage.add_child(_rig)
	_rig.apply_look(player, _stage.get_meta("team"))
	# The rig faces -z: turn it towards the camera.
	_rig.rotation.y = PI
	_rig.play_state("idle", 0.0)
	_rig.animation_tree.advance(0.0)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, fill: Color, ink: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_disabled_color", ink)
	for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill if state_name != "pressed" else fill.lightened(0.15)
		style.set_corner_radius_all(8)
		style.content_margin_left = 8
		style.content_margin_right = 8
		if state_name == "focus":
			style.draw_center = false
		b.add_theme_stylebox_override(state_name, style)
	return b
