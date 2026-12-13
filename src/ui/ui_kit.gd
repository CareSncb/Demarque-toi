class_name UiKit
extends RefCounted
## Labels, buttons and cards in the style of the portrait screens
## (rounded buttons, cream cards on the green background).


## A centred label; `wrap` lets long text go onto several lines.
static func label(text: String, font_size: int, color: Color, wrap := true) -> Label:
	var out := Label.new()
	out.text = text
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.add_theme_font_size_override("font_size", font_size)
	out.add_theme_color_override("font_color", color)
	return out


## A rounded button filled with `fill`, text in `ink`.
static func button(text: String, fill: Color, ink: Color, height: float, font_size: int) -> Button:
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(0, height)
	out.add_theme_font_size_override("font_size", font_size)
	out.focus_mode = Control.FOCUS_NONE
	out.clip_text = true
	for state_name: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		if state_name == "pressed":
			style.bg_color = fill.darkened(0.15)
		elif state_name == "disabled":
			style.bg_color = Color(fill, 0.35)
		style.set_corner_radius_all(int(minf(height / 2.0, 22.0)))
		style.set_content_margin_all(8)
		out.add_theme_stylebox_override(state_name, style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		out.add_theme_color_override(color_name, ink)
	out.add_theme_color_override("font_disabled_color", Color(ink, 0.6))
	return out


## A cream card added to `parent`; returns the box to fill.
static func card(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5")
	style.set_corner_radius_all(18)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	return box


## A label for a card: dark text, left aligned.
static func line(text: String, font_size := 15, color := Color("#1b2a3a")) -> Label:
	var out := label(text, font_size, color)
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return out


## "13/12" from "2026-12-13".
static func short_date(date: String) -> String:
	var parts := date.split("-")
	return "%s/%s" % [parts[2], parts[1]] if parts.size() == 3 else date


## "4:07" from a match clock in seconds.
static func clock_text(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]
