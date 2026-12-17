class_name MatchSummary
extends ColorRect
## End of a match (or a match left early): the score, the child's real
## statistics and his tactical score, then Accueil.

signal home_pressed

var bars: TacticalBars
var home_button: Button
## The values shown, by statistic key (tests read them).
var shown: Dictionary = {}

var _title: Label
var _score: Label
var _grid: GridContainer
var _overall: Label
var _note: Label
## Lines under the score (championship results, new trophies): tests read it.
var extra: Label


func _ready() -> void:
	color = Color(0, 0, 0, 0.62)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffdf5")
	style.set_corner_radius_all(26)
	style.border_color = Color("#2f7de1")
	style.set_border_width_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	column.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(330, 0)
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)
	_title = _label(23, Color("#2f7de1"))
	left.add_child(_title)
	_score = _label(17, Color("#1b2a3a"))
	left.add_child(_score)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 0)
	left.add_child(_grid)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(380, 0)
	right.add_theme_constant_override("separation", 4)
	row.add_child(right)
	# Title of the right side, with the overall score when there is one.
	_overall = _label(19, Color("#8b5cf6"), GameData.text("stats.tactical_title"))
	right.add_child(_overall)
	bars = TacticalBars.new()
	bars.custom_minimum_size = Vector2(380, TacticalBars.ROW * 6)
	right.add_child(bars)
	_note = _label(13, Color("#5a6b7c"), GameData.text("stats.not_enough_note"))
	right.add_child(_note)
	# Bottom, full width: championship results and new trophies, then the button.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	column.add_child(bottom)
	extra = _label(13, Color("#1b2a3a"))
	extra.add_theme_constant_override("line_spacing", -2)
	extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Left and right columns (330 + 22 + 380) minus the button: the panel keeps its width.
	extra.custom_minimum_size = Vector2(490, 0)
	extra.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom.add_child(extra)
	home_button = Button.new()
	home_button.text = GameData.text("stats.home")
	home_button.custom_minimum_size = Vector2(220, 46)
	home_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	home_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	home_button.add_theme_font_size_override("font_size", 21)
	home_button.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed"]:
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = Color("#ffd23f").darkened(0.15 if state_name == "pressed" else 0.0)
		button_style.set_corner_radius_all(25)
		home_button.add_theme_stylebox_override(state_name, button_style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		home_button.add_theme_color_override(color_name, Color("#1b2a3a"))
	home_button.pressed.connect(func() -> void: home_pressed.emit())
	bottom.add_child(home_button)


func _process(_delta: float) -> void:
	if visible:
		position = Vector2.ZERO
		size = get_viewport().get_visible_rect().size


func _label(font_size: int, font_color: Color, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	return label


## Shows a history entry (MatchHistory.entry_for). `finished`: the match went
## to the end (otherwise it was left early). `lines`: championship results and
## new trophies; `button_text`: the button's text ("" = Accueil).
func open(entry: Dictionary, finished: bool, lines: Array[String] = [], button_text: String = "") -> void:
	extra.text = "\n".join(lines)
	home_button.text = button_text if not button_text.is_empty() else GameData.text("stats.home")
	_title.text = GameData.text("stats.title_end" if finished else "stats.title_left")
	var score: Array = entry["score"]
	_score.text = "%s  ·  %s" % [GameData.text("stats.score_line") % [String(entry.get("club", GameData.text("home_team"))), int(score[0]), int(score[1]), String(entry.get("opponent", GameData.text("away_team")))],
		GameData.text("stats.played") % roundi(float(entry["played_seconds"]) / 60.0)]
	var c: Dictionary = entry["counts"]
	var k: Dictionary = entry["coach"]
	var errors: Dictionary = k["position_errors"]
	var judged := float(k["judged_seconds"])
	shown = {
		"passes": "%d / %d" % [int(c["passes_ok"]), int(c["passes"])],
		"controls": str(int(c["controls"])),
		"dribbles": str(int(c["dribbles"])),
		"shots": "%d (%d)" % [int(c["shots"]), int(c["goals"])],
		"interceptions": str(int(c["interceptions"])),
		"recoveries": str(int(c["recoveries"]) + int(c["tackles"])),
		"runs": str(int(c["runs"])),
		"good_moves": str(int(k["good_moves"])),
		"position_errors": str(int(errors["1"]) + int(errors["2"]) + int(errors["3"])),
		"decision_errors": str(int(k["decision_errors"])),
		"zone": ("%d %%" % roundi(100.0 * float(k["good_seconds"]) / judged)) if judged > 0.0 else "—",
	}
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for key: String in ["zone", "passes", "controls", "dribbles", "shots", "interceptions", "recoveries",
			"runs", "good_moves", "position_errors", "decision_errors"]:
		_grid.add_child(_label(13, Color("#1b2a3a"), GameData.text("stats.counts.%s" % key)))
		var value := _label(13, Color("#2f7de1"), shown[key])
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_grid.add_child(value)
	bars.show_scores(entry["tactical"])
	var overall := int(entry["overall"])
	_overall.text = GameData.text("stats.overall") % overall if overall >= 0 else GameData.text("stats.tactical_title")
	visible = true
	get_tree().paused = true
