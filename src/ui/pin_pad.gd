class_name PinPad
extends VBoxContainer
## Four dots and a keypad (1-9, Effacer, 0). Emits `entered` once all the
## digits are typed; the owner then calls clear() (and show_error() if wrong).

signal entered(code: String)

const DIGITS := 4

## The digits typed so far.
var code := ""
## The keys by text ("0".."9", "erase"), for tests.
var keys: Dictionary = {}

var _dots: PinDots


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_dots = PinDots.new()
	_dots.custom_minimum_size = Vector2(0, 34)
	add_child(_dots)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(grid)
	for text: String in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "erase", "0", ""]:
		if text.is_empty():
			grid.add_child(Control.new())
			continue
		var is_erase := text == "erase"
		var key := UiKit.button(GameData.text("parent.erase") if is_erase else text,
			Color("#2f7de1") if is_erase else Color.WHITE, Color.WHITE if is_erase else Color("#14431f"),
			62, 17 if is_erase else 28)
		key.custom_minimum_size = Vector2(92, 62)
		key.pressed.connect(_on_key.bind(text))
		grid.add_child(key)
		keys[text] = key


## Types one key ("0".."9" or "erase").
func press(text: String) -> void:
	_on_key(text)


## Empties the dots.
func clear() -> void:
	code = ""
	_dots.filled = 0
	_dots.error = false
	_dots.queue_redraw()


## Shows the dots in red (wrong code) until the next key.
func show_error() -> void:
	_dots.error = true
	_dots.queue_redraw()


## Turns the keys on or off (off while the gate is shut).
func set_enabled(enabled: bool) -> void:
	for key: Button in keys.values():
		key.disabled = not enabled


func _on_key(text: String) -> void:
	if (keys.get(text) as Button) != null and (keys[text] as Button).disabled:
		return
	_dots.error = false
	if text == "erase":
		code = code.substr(0, maxi(0, code.length() - 1))
	elif code.length() < DIGITS:
		code += text
	_dots.filled = code.length()
	_dots.queue_redraw()
	if code.length() == DIGITS:
		entered.emit(code)


## The four dots.
class PinDots extends Control:
	var filled := 0
	var error := false

	func _draw() -> void:
		var gap := 34.0
		var start := size.x * 0.5 - gap * (DIGITS - 1) * 0.5
		for i in DIGITS:
			var at := Vector2(start + gap * i, size.y * 0.5)
			var color := Color("#ef5350") if error else Color("#ffd23f")
			if i < filled or error:
				draw_circle(at, 11.0, color)
			else:
				draw_arc(at, 10.0, 0, TAU, 24, Color.WHITE, 2.5)
