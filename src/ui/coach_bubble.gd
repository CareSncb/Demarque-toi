class_name CoachBubble
extends PanelContainer
## The coach's message at the top of the match screen: a short prompt, a full
## sentence, or a praise. Corrections can wait for explicit acknowledgement.

const KIND_COLORS := {
	"prompt": Color("#ffffff"),
	"explain": Color("#ffffff"),
	"praise": Color("#d9ffe6"),
}
const LEVEL_EDGES := [Color("#2fbf71"), Color("#2fbf71"), Color("#ff9f1c"), Color("#ff4d4d")]

## A message appears (the screen plays its chime and says it).
signal shown(text: String, level: int, kind: String)

var resume_button := Button.new()
var waiting := false
var _label: Label
var _style: StyleBoxFlat
var _until := 0.0
var _clock := 0.0
var _shown_at := 0.0
var _kind := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.set_corner_radius_all(22)
	_style.set_border_width_all(5)
	_style.content_margin_left = 22
	_style.content_margin_right = 22
	_style.content_margin_top = 10
	_style.content_margin_bottom = 12
	_style.shadow_color = Color(0, 0, 0, 0.35)
	_style.shadow_size = 6
	add_theme_stylebox_override("panel", _style)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color("#1b2a3a"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(_label)
	resume_button.text = GameData.text("resume") + ("  ·  A" if ScreenOrientation.handheld() else "")
	resume_button.custom_minimum_size = Vector2(0, 46)
	resume_button.add_theme_font_size_override("font_size", 19)
	resume_button.hide()
	column.add_child(resume_button)
	process_mode = Node.PROCESS_MODE_ALWAYS
	modulate.a = 0.0


## Shows `text` (kind "prompt", "explain" or "praise"; level 0-3 for the colour).
func show_message(text: String, level: int, kind: String) -> void:
	if text.is_empty():
		return
	shown.emit(text, level, kind)
	_label.text = text
	var big := kind != "explain"
	_label.add_theme_font_size_override("font_size", 26 if big else 19)
	_style.bg_color = KIND_COLORS.get(kind, Color.WHITE)
	_style.border_color = LEVEL_EDGES[clampi(level, 0, 3)]
	_shown_at = _clock
	_kind = kind
	_until = _clock + (5.5 if kind == "explain" else 2.6)


## The situation the message spoke about is over: leave it 2.5 s to be read
## from when it appeared, then fade (a praise keeps its time).
func settle() -> void:
	if _kind == "praise":
		return
	_until = minf(_until, maxf(_shown_at + 2.5, _clock))


## Current text ("" when hidden), for tests.
func current_text() -> String:
	return _label.text if modulate.a > 0.01 else ""


func lock_message(locked: bool) -> void:
	waiting = locked
	resume_button.visible = locked
	mouse_filter = Control.MOUSE_FILTER_STOP if locked else Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0 if locked else 0.0
	if not locked:
		_until = _clock
	_process(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if waiting and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		resume_button.pressed.emit()


func _process(delta: float) -> void:
	if not waiting:
		_clock += delta
	# Bottom centre, between the joystick and the buttons: the far touch line at
	# the top of the screen (where the play often is) stays visible.
	var screen := get_viewport_rect().size
	var width := minf(screen.x * (0.65 if waiting else 0.4), 550.0)
	custom_minimum_size.x = width
	size = Vector2(width, 0)
	position = Vector2((screen.x - size.x) * 0.5, screen.y - size.y - 12.0)
	modulate.a = move_toward(modulate.a, 1.0 if waiting or _clock < _until else 0.0, delta * 5.0)
