class_name PinScreen
extends Control
## Portrait screen in front of the parent area: type the 4-digit code.
## Wrong codes say how many tries are left; after too many the keypad stays
## off for a while (ParentGate keeps the count, even after a restart).

signal unlocked
signal back_pressed

## The gate (tests give one with its own file).
var gate := ParentGate.new()
## Current time in seconds (tests replace it).
var clock: Callable = func() -> float: return Time.get_unix_time_from_system()
var pad: PinPad
var message: Label

var _was_locked := false


func _ready() -> void:
	_fit()
	get_viewport().size_changed.connect(_fit)
	var background := ColorRect.new()
	background.color = Color("#14431f")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(UiKit.label(GameData.text("parent.title"), 34, Color("#ffd23f")))
	column.add_child(UiKit.label(GameData.text("parent.pin_prompt"), 19, Color.WHITE))
	pad = PinPad.new()
	pad.entered.connect(_on_entered)
	column.add_child(pad)
	message = UiKit.label("", 17, Color("#ffb4a8"))
	message.custom_minimum_size = Vector2(0, 26)
	column.add_child(message)
	if gate.is_default():
		column.add_child(UiKit.label(GameData.text("parent.pin_default_hint"), 14, Color("#bfe8c8")))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var back := UiKit.button(GameData.text("parent.back"), Color.WHITE, Color("#14431f"), 54, 21)
	back.pressed.connect(func() -> void: back_pressed.emit())
	column.add_child(back)
	_update_lock()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _process(_delta: float) -> void:
	if _was_locked:
		_update_lock()


func _update_lock() -> void:
	var wait := gate.locked_for(float(clock.call()))
	pad.set_enabled(wait <= 0.0)
	if wait > 0.0:
		message.text = GameData.text("parent.pin_locked") % ceili(wait)
	elif _was_locked:
		message.text = ""
	_was_locked = wait > 0.0


func _on_entered(code: String) -> void:
	var result := gate.check(code, float(clock.call()))
	pad.clear()
	if bool(result["ok"]):
		message.text = ""
		unlocked.emit()
		return
	pad.show_error()
	var left := int(result["left"])
	if float(result["locked_for"]) > 0.0:
		_update_lock()
	elif left == 1:
		message.text = GameData.text("parent.pin_wrong_one")
	else:
		message.text = GameData.text("parent.pin_wrong") % left
