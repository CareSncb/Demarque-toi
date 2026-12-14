class_name ChampionshipScreen
extends Control
## Portrait championship screen: the three cups (the next one opens when the
## child finishes on the podium), the teams, the next match, the table and the
## results of the last round. Everything comes from Championship.

signal back_pressed
signal play_requested(cup_id: String)

var championship := Championship.new()
var cup_id := ""
## Buttons by name (tests press them): cup_<id>, start, play, restart, back.
var buttons: Dictionary = {}
## The table as shown, best first: team ids (tests read it).
var table_ids: Array[String] = []

var _column: VBoxContainer


func _ready() -> void:
	championship.load_now()
	if cup_id.is_empty():
		cup_id = _default_cup()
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
	rebuild()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


## The cup with a season in progress, else the highest open cup.
func _default_cup() -> String:
	var chosen := ""
	for c: Dictionary in championship.cups():
		var id := String(c["id"])
		var s := championship.season(id)
		if not s.is_empty() and not bool(s["done"]):
			return id
		if championship.cup_open(id):
			chosen = id
	return chosen


func _label(text: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(key: String, text: String, fill: Color, ink: Color, height: float, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill.darkened(0.15 if state_name == "pressed" else 0.0)
		style.set_corner_radius_all(int(height / 2.0))
		button.add_theme_stylebox_override(state_name, style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		button.add_theme_color_override(color_name, ink)
	buttons[key] = button
	return button


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5")
	style.set_corner_radius_all(20)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	_column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	return box


## Builds the screen again (after a cup is chosen or a season starts).
func rebuild() -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	buttons.clear()
	table_ids.clear()
	_column.add_child(_label(GameData.text("league.title"), 34, Color("#ffd23f")))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_column.add_child(tabs)
	for c: Dictionary in championship.cups():
		var id := String(c["id"])
		var open := championship.cup_open(id)
		var fill := Color(String(c["color"])) if open else Color("#7d8a84")
		if id != cup_id:
			fill = fill.darkened(0.35)
		var tab := _button("cup_" + id, GameData.text("league.cups.%s" % id), fill, Color("#1b2a3a") if id == cup_id else Color.WHITE, 48, 15)
		tab.pressed.connect(func() -> void:
			cup_id = id
			rebuild())
		tabs.add_child(tab)
	var ranks := GameData.texts("league.ranks")
	var best := championship.best_rank(cup_id)
	if best > 0:
		_column.add_child(_label(GameData.text("league.best") % ranks[best - 1], 16, Color("#bfe8c8")))
	if not championship.cup_open(cup_id):
		var previous := ""
		var list := championship.cups()
		for i in list.size():
			if String(list[i]["id"]) == cup_id and i > 0:
				previous = GameData.text("league.cups.%s" % String(list[i - 1]["id"]))
		_column.add_child(_label(GameData.text("league.locked") % previous, 20, Color.WHITE))
	else:
		var s := championship.season(cup_id)
		if s.is_empty():
			_build_teams()
			var start := _button("start", GameData.text("league.start"), Color("#ffd23f"), Color("#1a1a1a"), 62, 28)
			start.pressed.connect(func() -> void:
				championship.start_season(cup_id, int(Time.get_unix_time_from_system()) % 100000)
				rebuild())
			_column.add_child(start)
		else:
			_build_season(s)
	var back := _button("back", GameData.text("league.back"), Color.WHITE, Color("#14431f"), 54, 22)
	back.pressed.connect(func() -> void: back_pressed.emit())
	_column.add_child(back)


func _build_teams() -> void:
	var box := _card()
	box.add_child(_label(GameData.text("league.teams_title"), 20, Color("#2f7de1")))
	for slot: Dictionary in championship.cup(cup_id)["teams"]:
		var t := championship.team(cup_id, slot["id"])
		var row := HBoxContainer.new()
		var swatch := ColorRect.new()
		swatch.color = Color(String(t["kit"]["main"]))
		swatch.custom_minimum_size = Vector2(22, 22)
		row.add_child(swatch)
		var name := _label("  " + String(t["name"]), 17, Color("#1b2a3a"), HORIZONTAL_ALIGNMENT_LEFT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var stars := StarRow.new(3, 20)
		stars.lit = strength_stars(float(t["skill"]))
		row.add_child(stars)
		box.add_child(row)


## 1 to 3 stars from a team's level, compared with the child's team.
func strength_stars(skill: float) -> int:
	var mine := float(championship.data["child_team"]["skill"])
	if skill < mine - 0.12:
		return 1
	if skill < mine + 0.04:
		return 2
	return 3


func _build_season(s: Dictionary) -> void:
	var ranks := GameData.texts("league.ranks")
	var rounds := (s["schedule"] as Array).size()
	var box := _card()
	if bool(s["done"]):
		box.add_child(_label(GameData.text("league.finished") % ranks[int(s["rank"]) - 1], 22, Color("#2f7de1")))
		for title: String in s.get("titles", []):
			box.add_child(_label(GameData.text("trophies.items.%s.name" % title), 18, Color("#8b5cf6")))
	else:
		box.add_child(_label(GameData.text("league.round") % [int(s["round"]) + 1, rounds], 20, Color("#2f7de1")))
		var opp := championship.team(cup_id, championship.opponent(s))
		box.add_child(_label(GameData.text("league.next") % [championship.home_code(cup_id), String(opp["short"])], 18, Color("#1b2a3a")))
		var play := _button("play", GameData.text("league.play"), Color("#ffd23f"), Color("#1a1a1a"), 60, 26)
		play.pressed.connect(func() -> void: play_requested.emit(cup_id))
		box.add_child(play)
	_build_table(s)
	var results: Array = s["results"]
	if not results.is_empty():
		var last: Array = results[-1]
		_column.add_child(_label(GameData.text("league.last_round") % results.size(), 19, Color("#ffd23f")))
		for r: Dictionary in last:
			_column.add_child(_label(GameData.text("league.result_line") % [championship.team(cup_id, r["home"])["short"],
				int(r["score"][0]), int(r["score"][1]), championship.team(cup_id, r["away"])["short"]], 16, Color.WHITE))
	if bool(s["done"]):
		var again := _button("restart", GameData.text("league.restart"), Color("#ffd23f"), Color("#1a1a1a"), 56, 24)
		again.pressed.connect(func() -> void:
			championship.start_season(cup_id, int(Time.get_unix_time_from_system()) % 100000)
			rebuild())
		_column.add_child(again)


func _build_table(s: Dictionary) -> void:
	var box := _card()
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	box.add_child(grid)
	var heads := GameData.texts("league.table_head")
	for j in heads.size():
		var head := _label(String(heads[j]), 14, Color("#5a6b7c"), HORIZONTAL_ALIGNMENT_LEFT if j == 1 else HORIZONTAL_ALIGNMENT_CENTER)
		head.autowrap_mode = TextServer.AUTOWRAP_OFF
		grid.add_child(head)
	var rows := championship.standings(s)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var id := String(row["id"])
		table_ids.append(id)
		var mine := id == championship.child_id()
		var ink := Color("#2f7de1") if mine else Color("#1b2a3a")
		var t := championship.team(cup_id, id)
		var cells := [str(i + 1), String(t["name"]), str(int(row["played"])), str(int(row["won"])), str(int(row["drawn"])),
			str(int(row["lost"])), "%+d" % int(row["difference"]), str(int(row["points"]))]
		for j in cells.size():
			var cell := _label(cells[j], 15 if j != 1 else 16, ink, HORIZONTAL_ALIGNMENT_LEFT if j == 1 else HORIZONTAL_ALIGNMENT_CENTER)
			cell.autowrap_mode = TextServer.AUTOWRAP_OFF
			if j == 1:
				cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if mine:
				cell.add_theme_font_size_override("font_size", 16 if j != 1 else 17)
			grid.add_child(cell)
