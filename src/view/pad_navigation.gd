extends CanvasLayer
## One pointer for every menu, even the custom pitch, PIN and challenge panels.
## The layer runs during pauses. Match inputs never generate menu clicks.

var screen: Callable
var _dot := Polygon2D.new()
var _device := -1
var _scroll_in := 0.0
var _clicked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	var border := Polygon2D.new()
	border.polygon = PackedVector2Array([Vector2(-3, -4), Vector2(25, 16), Vector2(11, 17), Vector2(4, 29)])
	border.color = Color("#13243a")
	_dot.add_child(border)
	var top := Polygon2D.new()
	top.polygon = PackedVector2Array([Vector2.ZERO, Vector2(18, 14), Vector2(10, 14), Vector2(5, 23)])
	top.color = Color("#ffd23f")
	_dot.add_child(top)
	add_child(_dot)
	_dot.hide()
	_center()
	get_viewport().size_changed.connect(_center)


func _center() -> void:
	_dot.position = get_viewport().get_visible_rect().size * 0.5


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_dot.hide()
		_device = -1
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event is InputEventJoypadMotion and absf(event.axis_value) < GameData.view("joystick_dead_zone"):
		return
	_device = event.device
	get_viewport().set_input_as_handled()
	if not event is InputEventJoypadButton:
		return
	var current := screen.call() as Node
	var game := current as MatchScreen
	if event.button_index == JOY_BUTTON_A and not event.pressed and _clicked:
		_clicked = false
		_click(MOUSE_BUTTON_LEFT, false)
		return
	if not event.pressed:
		return
	if game != null and game.bubble != null and game.bubble.waiting:
		if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
			game.resume_correction()
		return
	if game != null and game.pad_playing():
		game.pad_action(event.button_index)
	elif game != null and game._pause_layer.visible and event.button_index in [JOY_BUTTON_START, JOY_BUTTON_B]:
		game._set_paused(false)
	elif current is HomeScreen and current.list_layer.visible and event.button_index == JOY_BUTTON_B:
		current._close_list()
	elif event.button_index == JOY_BUTTON_A:
		_dot.show()
		_clicked = true
		_click(MOUSE_BUTTON_LEFT, true)


func _click(button: MouseButton, pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = _dot.position
	mouse.global_position = _dot.position
	mouse.button_index = button
	mouse.pressed = pressed
	get_viewport().push_input(mouse, true)


func _process(delta: float) -> void:
	if _device < 0 or not screen.is_valid() or not Input.get_connected_joypads().has(_device):
		_dot.hide()
		return
	var game := screen.call() as MatchScreen
	if game != null and game.bubble != null and game.bubble.waiting:
		_dot.hide()
		return
	if game != null and game.pad_playing():
		_dot.hide()
		return
	_dot.show()
	var d := MatchScreen.pad_direction()
	if d.is_zero_approx():
		d = Vector2(int(Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_LEFT)),
			int(Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_UP))).normalized()
	var limit := get_viewport().get_visible_rect().size - Vector2.ONE
	_dot.position = (_dot.position + d * delta * GameData.view("pad_cursor_speed")).clamp(Vector2.ZERO, limit)
	_scroll_in -= delta
	var scroll := Input.get_joy_axis(_device, JOY_AXIS_RIGHT_Y)
	if absf(scroll) > GameData.view("joystick_dead_zone") and _scroll_in <= 0.0:
		_scroll_in = GameData.view("pad_scroll_interval")
		_click(MOUSE_BUTTON_WHEEL_DOWN if scroll > 0 else MOUSE_BUTTON_WHEEL_UP, true)
