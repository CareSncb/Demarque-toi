class_name PositionPicker
extends Control
## A small vertical pitch with the five 5-a-side positions. The child taps a
## spot to choose where he starts; the chosen spot is drawn in yellow.

## Emitted when the child taps a position.
signal role_selected(role: String)

## Spot of each role on the mini pitch: x across (0..1), y from our goal (0..1).
const SPOTS := {
	"GK": Vector2(0.5, 0.06),
	"DEF": Vector2(0.5, 0.39),
	"LEFT": Vector2(0.18, 0.55),
	"RIGHT": Vector2(0.82, 0.55),
	"FWD": Vector2(0.5, 0.8),
}

var selected := "LEFT"


func _ready() -> void:
	custom_minimum_size = Vector2(260, 192)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Selects `role` without emitting (used when loading the profile).
func select(role: String) -> void:
	if SPOTS.has(role):
		selected = role
		queue_redraw()


## Screen position of a role's spot inside this control.
func spot_position(role: String) -> Vector2:
	var field := _field_rect()
	var spot: Vector2 = SPOTS[role]
	# Our goal at the bottom, the opponents' goal at the top.
	return field.position + Vector2(spot.x * field.size.x, (1.0 - spot.y) * field.size.y)


## The role whose spot is nearest to `point`, if close enough, else "".
func role_at(point: Vector2) -> String:
	var best := ""
	var best_distance := 48.0
	for role: String in SPOTS:
		var distance := spot_position(role).distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = role
	return best


func _field_rect() -> Rect2:
	var margin := 16.0
	return Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var pressed := false
	var at := Vector2.ZERO
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		pressed = click.pressed and click.button_index == MOUSE_BUTTON_LEFT
		at = click.position
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		pressed = touch.pressed
		at = touch.position
	if pressed:
		var role := role_at(at)
		if not role.is_empty():
			selected = role
			queue_redraw()
			role_selected.emit(role)
			accept_event()


func _draw() -> void:
	var field := _field_rect()
	draw_rect(field, Color("#087265"))
	for i in 6:
		if i % 2 == 0:
			draw_rect(Rect2(field.position + Vector2(0, field.size.y * i / 6.0), Vector2(field.size.x, field.size.y / 6.0)), Color("#0a8070"))
	var white := Color(1, 1, 1, 0.9)
	draw_rect(field, white, false, 3.0)
	var mid := field.position.y + field.size.y * 0.5
	draw_line(Vector2(field.position.x, mid), Vector2(field.end.x, mid), white, 2.0)
	draw_arc(Vector2(field.get_center().x, mid), field.size.x * 0.12, 0, TAU, 32, white, 2.0)
	var area := Vector2(field.size.x * 0.5, field.size.y * 0.17)
	draw_rect(Rect2(Vector2(field.get_center().x - area.x * 0.5, field.end.y - area.y), area), white, false, 2.0)
	draw_rect(Rect2(Vector2(field.get_center().x - area.x * 0.5, field.position.y), area), white, false, 2.0)
	var font := get_theme_default_font()
	for role: String in SPOTS:
		var at := spot_position(role)
		var chosen := role == selected
		if chosen:
			draw_circle(at, 26.0, Color("#d6ff4266"))
		draw_circle(at + Vector2(2, 3), 20.0, Color(0, 0, 0, 0.25))
		draw_circle(at, 20.0, Color("#d6ff42") if chosen else Color("#112f53"))
		draw_arc(at, 20.0, 0, TAU, 32, Color.WHITE, 1.8)
		var label := GameData.text("roles.%s.short" % role)
		draw_string(font, at + Vector2(-25, 6), label, HORIZONTAL_ALIGNMENT_CENTER, 50, 15,
			Color("#1a1a1a") if chosen else Color.WHITE)
