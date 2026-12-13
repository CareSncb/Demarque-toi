class_name ExercisePanel
extends Control
## The panels of the exercise modes, over the landscape match:
## - intro: the situation number and its objective, then "C'est parti !";
## - decide (challenges): the game is frozen, a short prompt and a time bar,
##   and a touch anywhere on the pitch gives the child's answer;
## - result: the stars and a short message, then Revoir / La solution /
##   Rejouer / Suivant;
## - done: the stars of the whole series and the level, then Accueil.

## "C'est parti !" was pressed.
signal start_pressed
## The child touched the pitch during a challenge decision.
signal point_chosen(screen_position: Vector2)
## A result or end button: "watch", "solution", "again", "next" or "home".
signal action_pressed(action: String)

const INK := Color("#1b2a3a")
const BLUE := Color("#2f7de1")
const GREEN := Color("#2fbf71")
const PURPLE := Color("#8b5cf6")
const YELLOW := Color("#ffd23f")

## The buttons now shown, by action ("start", "watch", "solution", "again", "next", "home").
var buttons: Dictionary = {}
## Which panel is shown: "", "intro", "decide", "result" or "done".
var showing := ""
var stars: StarRow

var _shade: ColorRect
var _box: VBoxContainer
var _decide: Control
var _prompt: Label
var _bar_back: ColorRect
var _bar: ColorRect
var _total := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.5)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(centre)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5")
	style.set_corner_radius_all(26)
	style.border_color = BLUE
	style.set_border_width_all(6)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(560, 0)
	_box.add_theme_constant_override("separation", 12)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(_box)

	_decide = Control.new()
	_decide.mouse_filter = Control.MOUSE_FILTER_STOP
	_decide.gui_input.connect(_on_decide_input)
	add_child(_decide)
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 30)
	_prompt.add_theme_color_override("font_color", YELLOW)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 12)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_decide.add_child(_prompt)
	_bar_back = ColorRect.new()
	_bar_back.color = Color(0, 0, 0, 0.45)
	_bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_decide.add_child(_bar_back)
	_bar = ColorRect.new()
	_bar.color = YELLOW
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_decide.add_child(_bar)
	hide_all()


func _process(_delta: float) -> void:
	# A top-level Control is not resized by anchors: follow the viewport.
	var screen := get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = screen
	_shade.position = Vector2.ZERO
	_shade.size = screen
	_decide.position = Vector2.ZERO
	_decide.size = screen
	_prompt.position = Vector2(0, 52)
	_prompt.size = Vector2(screen.x, 44)
	var bar_width := screen.x * 0.4
	_bar_back.position = Vector2((screen.x - bar_width) * 0.5, 100)
	_bar_back.size = Vector2(bar_width, 14)
	_bar.position = _bar_back.position
	_bar.size.y = 14


## Hides every panel.
func hide_all() -> void:
	showing = ""
	_shade.visible = false
	_decide.visible = false
	buttons.clear()


## The situation's objective before it starts.
func show_intro(step_text: String, title: String, objective: String) -> void:
	_open("intro")
	_box.add_child(_label(step_text, 18, Color("#5a6b7c")))
	_box.add_child(_label(title, 30, BLUE))
	_box.add_child(_label(objective, 22, INK))
	_add_buttons([["start", GameData.text("modes.start"), YELLOW, INK]])


## Challenge: the frozen moment, the prompt and `seconds` to answer.
func show_decide(prompt: String, seconds: float) -> void:
	hide_all()
	showing = "decide"
	_decide.visible = true
	_prompt.text = prompt
	_total = maxf(seconds, 0.01)
	set_countdown(seconds)


## Challenge: time left (the bar shrinks, and turns red near the end).
func set_countdown(left: float) -> void:
	var ratio := clampf(left / _total, 0.0, 1.0)
	_bar.size.x = _bar_back.size.x * ratio
	_bar.color = YELLOW if ratio > 0.3 else Color("#ff4d4d")


## Stars of the situation just played and what to do next.
func show_result(star_count: int, message: String, can_replay: bool, last: bool) -> void:
	_open("result")
	stars = StarRow.new(3, 52)
	_box.add_child(stars)
	stars.lit = star_count
	_box.add_child(_label(message, 24, INK))
	var entries: Array = []
	if can_replay:
		entries.append(["watch", GameData.text("modes.watch"), BLUE, Color.WHITE])
		entries.append(["solution", GameData.text("modes.solution"), GREEN, Color.WHITE])
	entries.append(["again", GameData.text("modes.again"), PURPLE, Color.WHITE])
	entries.append(["next", GameData.text("modes.next") if not last else GameData.text("modes.finish"), YELLOW, INK])
	_add_buttons(entries)


## The whole series: stars won out of the most, and the level.
func show_done(title: String, star_count: int, most: int, level_text: String) -> void:
	_open("done")
	_box.add_child(_label(title, 32, BLUE))
	stars = StarRow.new(3, 48)
	_box.add_child(stars)
	stars.lit = roundi(3.0 * star_count / maxf(most, 1.0))
	_box.add_child(_label(GameData.text("modes.done_stars") % [star_count, most], 24, INK))
	_box.add_child(_label(level_text, 22, Color("#8b5cf6")))
	_add_buttons([["again", GameData.text("modes.again"), PURPLE, Color.WHITE],
		["home", GameData.text("modes.home"), YELLOW, INK]])


func _open(kind: String) -> void:
	hide_all()
	showing = kind
	_shade.visible = true
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(560, 0)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _add_buttons(entries: Array) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	for entry: Array in entries:
		var action: String = entry[0]
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(130 if entries.size() > 2 else 200, 58)
		button.add_theme_font_size_override("font_size", 21)
		button.focus_mode = Control.FOCUS_NONE
		for state_name: String in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = (entry[2] as Color).darkened(0.15) if state_name == "pressed" else entry[2]
			style.set_corner_radius_all(29)
			style.set_content_margin_all(10)
			button.add_theme_stylebox_override(state_name, style)
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(color_name, entry[3])
		if action == "start":
			button.pressed.connect(func() -> void: start_pressed.emit())
		else:
			button.pressed.connect(func() -> void: action_pressed.emit(action))
		row.add_child(button)
		buttons[action] = button


func _on_decide_input(event: InputEvent) -> void:
	var pressed := false
	var at := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
		at = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
		at = event.position
	if pressed:
		point_chosen.emit(at)
