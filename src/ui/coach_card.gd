class_name CoachCard
extends ColorRect
## The level-3 correction, shown when the ball is out of play: the game pauses,
## the situation is drawn from above with the better place, one or two short
## sentences say why, and "J'ai compris" goes back to the match.

signal closed

var diagram: SituationDiagram
var _text: Label
var _consequence: Label
var _button: Button


func _ready() -> void:
	color = Color(0, 0, 0, 0.62)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5")
	style.set_corner_radius_all(26)
	style.border_color = Color("#ff4d4d")
	style.set_border_width_all(6)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	diagram = SituationDiagram.new()
	diagram.custom_minimum_size = Vector2(400, 290)
	row.add_child(diagram)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(300, 0)
	column.add_theme_constant_override("separation", 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	var title := Label.new()
	title.text = GameData.text("coach.card_title")
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#e2453c"))
	column.add_child(title)
	_text = _paragraph(21, Color("#1b2a3a"))
	column.add_child(_text)
	_consequence = _paragraph(19, Color("#8a2b2b"))
	column.add_child(_consequence)
	_button = Button.new()
	_button.text = GameData.text("coach.understood")
	_button.custom_minimum_size = Vector2(260, 64)
	_button.add_theme_font_size_override("font_size", 26)
	_button.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed"]:
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = Color("#ffd23f") if state_name != "pressed" else Color("#f0b800")
		button_style.set_corner_radius_all(32)
		_button.add_theme_stylebox_override(state_name, button_style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_button.add_theme_color_override(color_name, Color("#1b2a3a"))
	_button.pressed.connect(close)
	column.add_child(_button)
	diagram.label_you = GameData.text("coach.card_you")
	diagram.label_better = GameData.text("coach.card_better")


func _paragraph(font_size: int, font_color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(300, 0)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	return label


## Opens the card for EducationalFeedback's `card` and pauses the game.
func open(card: Dictionary, pitch_length: float, pitch_width: float, colors: Array[Color]) -> void:
	diagram.pitch_length = pitch_length
	diagram.pitch_width = pitch_width
	diagram.team_colors = colors
	# For a choice with the ball, the target is the free teammate, not a place.
	var with_ball := String(card["record"].get("kind", "")) == "decision"
	diagram.label_better = GameData.text("coach.card_free_mate" if with_ball else "coach.card_better")
	diagram.show_snapshot(card["record"].get("snapshot", {}))
	_text.text = String(card["text"])
	_consequence.text = String(card["consequence"])
	position = Vector2.ZERO
	size = get_viewport_rect().size
	visible = true
	get_tree().paused = true


## Closes the card and resumes the game.
func close() -> void:
	visible = false
	get_tree().paused = false
	closed.emit()


## The "J'ai compris" button (tests).
func understood_button() -> Button:
	return _button
