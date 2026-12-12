class_name HomeScreen
extends Control
## Portrait home screen: first name, starting position on a mini pitch with
## what that position must do, and a big PLAY button.

## Emitted with the profile when the child presses JOUER.
signal play_requested(first_name: String, role: String)

var save := SaveSystem.new()
var name_edit: LineEdit
var picker: PositionPicker
var role_title: Label
var role_job: Label
var play_button: Button


func _ready() -> void:
	# A top-level Control is not resized by anchors: follow the viewport.
	_fit()
	get_viewport().size_changed.connect(_fit)
	var background := ColorRect.new()
	background.color = Color("#1d5a2a")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	margin.add_child(column)

	var title := _label(GameData.text("title"), 46, Color("#ffd23f"))
	title.add_theme_font_override("font", load("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"))
	column.add_child(title)
	column.add_child(_label(GameData.text("subtitle"), 18, Color.WHITE))
	column.add_child(_label(GameData.text("name_label"), 20, Color.WHITE))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = GameData.text("name_placeholder")
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(0, 54)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_size_override("font_size", 24)
	column.add_child(name_edit)
	column.add_child(_label(GameData.text("position_label"), 20, Color.WHITE))
	picker = PositionPicker.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(picker)
	role_title = _label("", 24, Color("#ffd23f"))
	column.add_child(role_title)
	role_job = _label("", 17, Color.WHITE)
	role_job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_job.custom_minimum_size = Vector2(0, 74)
	column.add_child(role_job)
	play_button = Button.new()
	play_button.text = GameData.text("play")
	play_button.custom_minimum_size = Vector2(0, 76)
	play_button.add_theme_font_size_override("font_size", 34)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#ffd23f")
	style.set_corner_radius_all(38)
	play_button.add_theme_stylebox_override("normal", style)
	play_button.add_theme_stylebox_override("hover", style)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#e0b520")
	play_button.add_theme_stylebox_override("pressed", pressed)
	play_button.add_theme_color_override("font_color", Color("#1a1a1a"))
	play_button.add_theme_color_override("font_hover_color", Color("#1a1a1a"))
	play_button.add_theme_color_override("font_pressed_color", Color("#1a1a1a"))
	play_button.pressed.connect(_on_play)
	column.add_child(play_button)

	var profile := save.load_profile()
	name_edit.text = String(profile.get("first_name", ""))
	picker.select(String(profile.get("role", "LEFT")))
	picker.role_selected.connect(_show_role)
	_show_role(picker.selected)


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _show_role(role: String) -> void:
	role_title.text = GameData.text("roles.%s.name" % role)
	role_job.text = GameData.text("roles.%s.job" % role)


func _on_play() -> void:
	var child_name := name_edit.text.strip_edges()
	save.save_profile({"first_name": child_name, "role": picker.selected})
	play_requested.emit(child_name, picker.selected)
