class_name ProgressScreen
extends Control
## Portrait "Mes progrès": the tactical score match after match, the last match
## compared with the one before, totals since the start, and the last matches.
## Everything comes from the saved history (MatchHistory).

signal back_pressed

var history := MatchHistory.new()
var chart: ScoreChart
var bars: TacticalBars
## The lines of the match list, newest first (tests read them).
var match_lines: Array[String] = []

var _column: VBoxContainer


func _ready() -> void:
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
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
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


func _build() -> void:
	var matches := history.load_all()
	_column.add_child(_label(GameData.text("stats.progress"), 34, Color("#ffd23f")))
	if matches.is_empty():
		_column.add_child(_label(GameData.text("stats.no_matches"), 20, Color.WHITE))
	else:
		_column.add_child(_label(GameData.text("stats.matches_played") % matches.size(), 18, Color.WHITE))
		_column.add_child(_label(GameData.text("stats.chart_title"), 17, Color("#bfe8c8")))
		chart = ScoreChart.new()
		chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scores: Array[int] = []
		for entry: Dictionary in matches.slice(maxi(0, matches.size() - 10)):
			scores.append(int(entry.get("overall", -1)))
		chart.show_values(scores)
		_column.add_child(chart)
		var last: Dictionary = matches[-1]
		var before: Dictionary = matches[-2]["tactical"] if matches.size() >= 2 else {}
		var card := _card()
		card.add_child(_label(GameData.text("stats.last_match"), 20, Color("#2f7de1")))
		card.add_child(_label(_match_line(last), 15, Color("#5a6b7c")))
		bars = TacticalBars.new()
		bars.font_size = 15
		bars.label_width = 140.0
		bars.custom_minimum_size = Vector2(320, TacticalBars.ROW * 6)
		bars.show_scores(last["tactical"], before)
		card.add_child(bars)
		if not before.is_empty():
			card.add_child(_label(GameData.text("stats.compare_note"), 13, Color("#5a6b7c")))
		var totals := {"passes_ok": 0, "won": 0, "moves": 0}
		for entry: Dictionary in matches:
			var c: Dictionary = entry["counts"]
			totals["passes_ok"] += int(c["passes_ok"])
			totals["won"] += int(c["interceptions"]) + int(c["recoveries"]) + int(c["tackles"])
			totals["moves"] += int(entry["coach"]["good_moves"])
		_column.add_child(_label(GameData.text("stats.totals"), 19, Color("#ffd23f")))
		var lines: Array = GameData.read("strings_fr.json")["stats"]["totals_lines"]
		var values := [totals["passes_ok"], totals["won"], totals["moves"]]
		for i in lines.size():
			_column.add_child(_label(String(lines[i]) % values[i], 16, Color.WHITE))
		for i in range(matches.size() - 1, maxi(-1, matches.size() - 7), -1):
			var line := _match_line(matches[i])
			match_lines.append(line)
			_column.add_child(_label(line, 15, Color.WHITE))
	var back := Button.new()
	back.text = GameData.text("stats.back")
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


## "13/12 · Gagné 2-1 · score 72".
func _match_line(entry: Dictionary) -> String:
	var parts := String(entry.get("date", "")).split("-")
	var date := "%s/%s" % [parts[2], parts[1]] if parts.size() == 3 else String(entry.get("date", ""))
	var score: Array = entry["score"]
	var result := GameData.text("stats.results.%s" % entry["result"]) % [int(score[0]), int(score[1])]
	var overall := int(entry.get("overall", -1))
	return GameData.text("stats.match_line") % [date, result, str(overall) if overall >= 0 else "—"]
