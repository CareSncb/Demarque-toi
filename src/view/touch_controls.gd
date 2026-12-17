class_name TouchControls
extends Control
## The child's controls in landscape, made for small hands:
## - left side: a floating joystick (put a finger anywhere and slide) to run;
## - right side: big round buttons that only appear when useful
##   (PASSE and TIR with the ball, TACLE near an opponent who has it);
## - touching a teammate on the pitch passes him the ball.
## Works with a mouse too (left half = joystick drag, click = tap).

## Emitted every frame with the joystick vector (screen space, length 0..1).
signal stick_changed(vector: Vector2)
## Emitted when the pitch is tapped outside the joystick zone and the buttons.
signal pitch_tapped(screen_position: Vector2)
signal pass_pressed
signal shoot_pressed
signal tackle_pressed
signal slide_pressed

const JOYSTICK_ZONE := 0.42

var _stick_finger := -2
var _stick_origin := Vector2.ZERO
var _stick_vector := Vector2.ZERO
var _buttons: Dictionary = {}
var _hint_visible := true


func _ready() -> void:
	_hint_visible = not ScreenOrientation.handheld()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	for kind: String in ["pass", "shoot", "tackle", "slide"]:
		_buttons[kind] = _make_button(kind)
	show_buttons(false, false)


## Shows PASSE/TIR when the child has the ball, TACLE when he can tackle.
func show_buttons(has_ball: bool, can_tackle: bool, skill: String = "", can_call := false, in_hands := false, first_time := false, can_slide := false) -> void:
	(_buttons["slide"] as Button).visible = can_slide and not has_ball
	var pass_button := _buttons["pass"] as Button
	pass_button.visible = has_ball or can_call
	pass_button.text = GameData.text("call_ball" if can_call else "pass")
	(_buttons["shoot"] as Button).visible = (has_ball or first_time) and not in_hands
	var action := _buttons["tackle"] as Button
	action.visible = (can_tackle and not has_ball) or skill != ""
	action.text = GameData.text(skill if skill != "" else "tackle")
	action.add_theme_font_size_override("font_size", 17 if ScreenOrientation.handheld() else (22 if skill != "" else 26))
	_layout_buttons()


## Current joystick vector (tests).
func release_stick() -> void:
	_stick_finger = -2
	_stick_vector = Vector2.ZERO
	stick_changed.emit(_stick_vector)
	queue_redraw()


func stick() -> Vector2:
	return _stick_vector


func _make_button(kind: String) -> Button:
	var side := GameData.view("handheld_button_size" if ScreenOrientation.handheld() else "button_size")
	var button := Button.new()
	button.text = GameData.text(kind)
	button.custom_minimum_size = Vector2(side, side)
	button.size = Vector2(side, side)
	button.focus_mode = Control.FOCUS_NONE
	var colors := {"pass": Color("#2f7de1"), "shoot": Color("#e2453c"), "tackle": Color("#f2a330"), "slide": Color("#087e93")}
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = (colors[kind] as Color).darkened(0.25 if state == "pressed" else 0.0)
		style.set_corner_radius_all(int(side * 0.5))
		style.border_color = Color(1, 1, 1, 0.9)
		style.set_border_width_all(4)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_font_size_override("font_size", 18 if ScreenOrientation.handheld() else 24)
	button.add_theme_color_override("font_color", Color.WHITE)
	if kind in ["tackle", "shoot", "slide"]:
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.pressed.connect(_on_button.bind(kind))
	add_child(button)
	return button


func _on_button(kind: String) -> void:
	match kind:
		"pass":
			pass_pressed.emit()
		"shoot":
			shoot_pressed.emit()
		"tackle":
			tackle_pressed.emit()
		"slide":
			slide_pressed.emit()


func _process(_delta: float) -> void:
	# A top-level Control is not resized by anchors: follow the viewport.
	position = Vector2.ZERO
	size = get_viewport_rect().size
	_layout_buttons()
	stick_changed.emit(_stick_vector)
	queue_redraw()


## Leave the play visible through the buttons. Hit regions never move.
func clear_sightlines(child: Vector2, ball: Vector2) -> void:
	var opacity := 0.48 if ScreenOrientation.handheld() else 0.90
	for button: Button in _buttons.values():
		var area := button.get_rect().grow(12.0)
		button.modulate.a = 0.22 if area.has_point(child) or area.has_point(ball) else opacity


func _layout_buttons() -> void:
	var button := GameData.view("handheld_button_size" if ScreenOrientation.handheld() else "button_size")
	var margin := 18.0
	var right := size.x - button - margin
	var bottom := size.y - button - margin
	(_buttons["shoot"] as Button).position = Vector2(right, bottom)
	(_buttons["pass"] as Button).position = Vector2(right - button - margin, bottom - button * 0.1)
	var lift := button + margin if (_buttons["shoot"] as Button).visible else 0.0
	(_buttons["tackle"] as Button).position = Vector2(right, bottom - lift)
	var slide := _buttons["slide"] as Button
	slide.position = Vector2(right - button - margin, bottom - button * 0.1)
	slide.add_theme_font_size_override("font_size", 16 if ScreenOrientation.handheld() else 20)


func _gui_input(event: InputEvent) -> void:
	# On a phone every touch is also sent as an emulated mouse event: ignore those.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(-1, event.position, event.pressed)
	elif event is InputEventMouseMotion and _stick_finger == -1:
		_drag(-1, event.position)


func _touch(finger: int, at: Vector2, pressed: bool) -> void:
	if pressed:
		if at.x < size.x * JOYSTICK_ZONE and _stick_finger == -2:
			_stick_finger = finger
			_stick_origin = at
			_stick_vector = Vector2.ZERO
			_hint_visible = false
		else:
			pitch_tapped.emit(at)
	elif finger == _stick_finger:
		_stick_finger = -2
		_stick_vector = Vector2.ZERO


func _drag(finger: int, at: Vector2) -> void:
	if finger != _stick_finger:
		return
	var radius := GameData.view("joystick_radius")
	var offset := (at - _stick_origin) / radius
	if offset.length() > 1.0:
		# The base follows the finger, so the child never "runs out" of stick.
		_stick_origin = at - offset.normalized() * radius
		offset = offset.normalized()
	_stick_vector = offset if offset.length() > GameData.view("joystick_dead_zone") else Vector2.ZERO


func _draw() -> void:
	var radius := GameData.view("joystick_radius")
	if _stick_finger != -2:
		draw_circle(_stick_origin, radius, Color(1, 1, 1, 0.18))
		draw_arc(_stick_origin, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.6), 3.0)
		draw_circle(_stick_origin + _stick_vector * radius, radius * 0.42, Color(1, 1, 1, 0.75))
	elif _hint_visible:
		var centre := Vector2(size.x * 0.16, size.y * 0.7)
		draw_arc(centre, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.45), 3.0)
		draw_circle(centre, radius * 0.42, Color(1, 1, 1, 0.35))
		var font := get_theme_default_font()
		draw_string(font, centre + Vector2(-radius * 1.3, radius + 26.0), GameData.text("joystick_hint"),
			HORIZONTAL_ALIGNMENT_CENTER, radius * 2.6, 16, Color(1, 1, 1, 0.85))
