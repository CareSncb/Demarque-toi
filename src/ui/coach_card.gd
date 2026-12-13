class_name CoachCard
extends ColorRect
## The level-3 correction, shown when the ball is out of play: the game pauses,
## the situation is drawn from above with the better place, one or two short
## sentences say why. Then the child can:
## - "Revoir": watch what happened again, slowly, with the better place;
## - "La solution": the same moment with his player where the coach says;
## - "Rejouer": play the moment again himself;
## - "J'ai compris": back to the match.

signal closed
## mode: "watch", "solution" or "play".
signal replay_requested(mode: String)

const GOOD := Color("#1f9d55")
const TRY_AGAIN := Color("#d97706")

var diagram: SituationDiagram
var data: Dictionary = {}
var _text: Label
var _consequence: Label
var _result: Label
var _title: Label
var _button: Button
var _replay_buttons: Dictionary = {}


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
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	panel.add_child(row)
	diagram = SituationDiagram.new()
	diagram.custom_minimum_size = Vector2(390, 285)
	row.add_child(diagram)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(370, 0)
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	_result = _paragraph(22, GOOD)
	_result.visible = false
	column.add_child(_result)
	_title = Label.new()
	_title.text = GameData.text("coach.card_title")
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", Color("#e2453c"))
	column.add_child(_title)
	_text = _paragraph(19, Color("#1b2a3a"))
	column.add_child(_text)
	_consequence = _paragraph(18, Color("#8a2b2b"))
	column.add_child(_consequence)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	column.add_child(grid)
	for entry: Array in [["watch", "coach.replay_watch", Color("#2f7de1")],
			["solution", "coach.replay_solution", Color("#2fbf71")],
			["play", "coach.replay_play", Color("#8b5cf6")]]:
		var mode: String = entry[0]
		var button := _make_button(GameData.text(entry[1]), entry[2], Color.WHITE)
		button.pressed.connect(func() -> void: replay_requested.emit(mode))
		grid.add_child(button)
		_replay_buttons[mode] = button
	_button = _make_button(GameData.text("coach.understood"), Color("#ffd23f"), Color("#1b2a3a"))
	_button.pressed.connect(close)
	grid.add_child(_button)
	diagram.label_you = GameData.text("coach.card_you")
	diagram.label_better = GameData.text("coach.card_better")


func _make_button(text: String, fill: Color, ink: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(180, 56)
	button.add_theme_font_size_override("font_size", 21)
	button.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed", "disabled"]:
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = fill.darkened(0.15) if state_name == "pressed" else fill
		button_style.set_corner_radius_all(28)
		button.add_theme_stylebox_override(state_name, button_style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color_name, ink)
	return button


func _paragraph(font_size: int, font_color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(370, 0)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	return label


## Opens the card for EducationalFeedback's `card` and pauses the game.
## `can_replay` false hides the replay buttons (the moment is no longer kept).
func open(card: Dictionary, pitch_length: float, pitch_width: float, colors: Array[Color], can_replay: bool = false) -> void:
	data = card
	diagram.pitch_length = pitch_length
	diagram.pitch_width = pitch_width
	diagram.team_colors = colors
	# For a choice with the ball, the target is the free teammate, not a place.
	var with_ball := String(card["record"].get("kind", "")) == "decision"
	diagram.label_better = GameData.text("coach.card_free_mate" if with_ball else "coach.card_better")
	diagram.show_snapshot(card["record"].get("snapshot", {}))
	_text.text = String(card["text"])
	_consequence.text = String(card["consequence"])
	for button: Button in _replay_buttons.values():
		button.visible = can_replay
	_result.visible = false
	_title.visible = true
	_consequence.visible = true
	_show()


## Shows the card again after a replay; `result` from ReplaySession.result()
## when the child played it again ({} after watching).
func reopen(result: Dictionary) -> void:
	# After playing it again the result takes the title's place (the card must
	# still fit a phone held sideways).
	_result.visible = not result.is_empty()
	_title.visible = result.is_empty()
	_consequence.visible = result.is_empty()
	if not result.is_empty():
		var success: bool = result["success"]
		_result.text = GameData.text("coach.replay_success" if success else "coach.replay_fail")
		_result.add_theme_color_override("font_color", GOOD if success else TRY_AGAIN)
	_show()


func _show() -> void:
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


## A replay button: "watch", "solution" or "play" (tests).
func replay_button(mode: String) -> Button:
	return _replay_buttons[mode]


## The line shown after playing the moment again ("" when hidden).
func result_text() -> String:
	return _result.text if _result.visible else ""
