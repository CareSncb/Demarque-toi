class_name ShowcaseScreen
extends Control
## Portrait "Ma vitrine": every trophy, medal, badge and title, in colour when
## won (with the date or the number of wins), in grey otherwise with how to
## win it and where the child stands (for example 7 / 10).

signal back_pressed

var trophies := TrophyManager.new()
var save := SaveSystem.new()
## Cards shown, by trophy id (tests read them).
var cards: Dictionary = {}

var _column: VBoxContainer

const KIND_COLORS := {"trophy": "#ffd23f", "medal": "#f5b041", "badge": "#2ecc71", "title": "#8b5cf6"}


func _ready() -> void:
	trophies.load_now()
	_fit()
	get_viewport().size_changed.connect(_fit)
	var background := ColorRect.new()
	background.color = Color("#1d5a2a")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 8)
	margin.add_child(_column)
	_build()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## The colour of a trophy: its cup's colour, or its kind's.
static func color_of(d: Dictionary) -> Color:
	if d.has("cup"):
		for c: Dictionary in GameData.read("championship.json").get("cups", []):
			if String(c["id"]) == String(d["cup"]):
				return Color(String(c["color"]))
	return Color(String(KIND_COLORS.get(String(d["kind"]), "#ffd23f")))


func _build() -> void:
	var profile := save.load_profile()
	var won := 0
	for d: Dictionary in trophies.definitions:
		if trophies.is_earned(String(d["id"])):
			won += 1
	_column.add_child(_label(GameData.text("trophies.title"), 34, Color("#ffd23f")))
	_column.add_child(_label(GameData.text("trophies.count") % [won, trophies.definitions.size()], 18, Color.WHITE))
	for kind in TrophyManager.KINDS:
		_column.add_child(_label(GameData.text("trophies.kinds.%s" % kind), 22, Color("#bfe8c8")))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_column.add_child(grid)
		for d: Dictionary in trophies.definitions:
			if String(d["kind"]) == kind:
				grid.add_child(_card(d, profile))
	var back := Button.new()
	back.text = GameData.text("trophies.back")
	back.custom_minimum_size = Vector2(0, 54)
	back.add_theme_font_size_override("font_size", 22)
	back.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color.WHITE.darkened(0.12 if state_name == "pressed" else 0.0)
		style.set_corner_radius_all(27)
		back.add_theme_stylebox_override(state_name, style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		back.add_theme_color_override(color_name, Color("#14431f"))
	back.pressed.connect(func() -> void: back_pressed.emit())
	_column.add_child(back)


func _card(d: Dictionary, profile: Dictionary) -> Control:
	var id := String(d["id"])
	var earned := trophies.is_earned(id)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5") if earned else Color("#dfe6e3")
	style.set_corner_radius_all(18)
	style.set_content_margin_all(8)
	if earned:
		style.border_color = color_of(d)
		style.set_border_width_all(3)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var icon := TrophyIcon.new(String(d["kind"]), color_of(d), earned)
	icon.custom_minimum_size = Vector2(60, 60)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var ink := Color("#1b2a3a") if earned else Color("#5f6b72")
	box.add_child(_label(GameData.text("trophies.items.%s.name" % id), 16, ink))
	box.add_child(_label(GameData.text("trophies.items.%s.how" % id), 12, Color("#5a6b7c")))
	var status := ""
	if earned:
		var times := trophies.count(id)
		var date := String((trophies.data["earned"] as Dictionary)[id].get("date", ""))
		var parts := date.split("-")
		var short := "%s/%s" % [parts[2], parts[1]] if parts.size() == 3 else date
		status = GameData.text("trophies.won_times") % times if times > 1 else GameData.text("trophies.won_on") % short
	else:
		var p := trophies.progress(id, profile)
		if int(p["goal"]) > 0:
			status = GameData.text("trophies.progress") % [int(p["value"]), int(p["goal"])]
	if not status.is_empty():
		box.add_child(_label(status, 14, Color("#2f7de1") if earned else Color("#8a6d00")))
	cards[id] = {"earned": earned, "status": status}
	return panel
