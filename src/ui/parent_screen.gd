class_name ParentScreen
extends Control
## Portrait parent / coach area, opened after the PIN. Five tabs:
## - Bilan: automatic summary, average tactical score, strengths and
##   weaknesses, well placed by situation, reactions, week after week;
## - Cartes: heat map, map of the mistakes, zones to work on;
## - Erreurs: every saved mistake, each with everybody's position, the better
##   place, the explanation and, while its clip is kept, a 3D replay;
## - Matchs: the last matches, each with its detailed statistics;
## - Code: change the PIN.
## Everything comes from the saved history (MatchHistory) and the kept clips
## (MomentStore).

signal back_pressed
## Replays a kept moment in 3D (index in MomentStore.load_moments()).
signal moment_requested(index: int)

const TABS: Array[String] = ["report", "maps", "errors", "matches", "code"]

var history := MatchHistory.new()
var moments := MomentStore.new()
var gate := ParentGate.new()
var tuning: Dictionary = GameData.read("parent.json")
## The saved matches, oldest first.
var matches: Array = []
## ParentReport.build() of those matches.
var report: Dictionary = {}
## The tab shown.
var tab := ""
var tab_buttons: Dictionary = {}
## The buttons of the lists shown (errors or matches), for tests.
var list_buttons: Array[Button] = []
## Shown in the open error: its replay button (null without a kept clip).
var replay_button: Button
var diagram: SituationDiagram
## The code tab's keypad and message.
var code_pad: PinPad
var code_message: Label
## Sound settings (found in the tree when not given; tests give one).
var audio: AudioManager
## The settings tab's switches by key ("music", "sounds", "voice").
var sound_switches: Dictionary = {}

var _content: VBoxContainer
var _scroll: ScrollContainer
var _first_code := ""
var _length := 35.0
var _width := 25.0
var _colors: Array[Color] = [Color("#2f7de1"), Color("#e2453c")]


func _ready() -> void:
	_fit()
	get_viewport().size_changed.connect(_fit)
	var rules := GameData.read("rules_5v5.json")
	_length = float(rules["pitch_length"])
	_width = float(rules["pitch_width"])
	matches = history.load_all()
	report = ParentReport.new(tuning).build(matches, _length, _width)
	var background := ColorRect.new()
	background.color = Color("#1d5a2a")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		outer.add_theme_constant_override("margin_" + side, 14)
	outer.add_theme_constant_override("margin_top", 14)
	outer.add_theme_constant_override("margin_bottom", 14)
	add_child(outer)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 8)
	outer.add_child(frame)
	frame.add_child(UiKit.label(GameData.text("parent.title"), 28, Color("#ffd23f")))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	frame.add_child(tabs)
	for id in TABS:
		var b := UiKit.button(GameData.text("parent.tabs.%s" % id), Color("#ffffff"), Color("#14431f"), 40, 13)
		b.get_theme_stylebox("normal").content_margin_left = 2
		b.get_theme_stylebox("normal").content_margin_right = 2
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(id))
		tabs.add_child(b)
		tab_buttons[id] = b
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	var leave := UiKit.button(GameData.text("parent.leave"), Color.WHITE, Color("#14431f"), 50, 19)
	leave.pressed.connect(func() -> void: back_pressed.emit())
	frame.add_child(leave)
	show_tab("report")


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


## Shows one tab ("report", "maps", "errors", "matches" or "code").
func show_tab(id: String) -> void:
	tab = id
	for other: String in tab_buttons:
		var b: Button = tab_buttons[other]
		var fill := Color("#ffd23f") if other == id else Color("#ffffff")
		for state_name: String in ["normal", "hover", "pressed"]:
			(b.get_theme_stylebox(state_name) as StyleBoxFlat).bg_color = fill.darkened(0.15 if state_name == "pressed" else 0.0)
	_clear()
	match id:
		"report": _build_report()
		"maps": _build_maps()
		"errors": _build_errors()
		"matches": _build_matches()
		"code": _build_code()


func _clear() -> void:
	list_buttons.clear()
	replay_button = null
	diagram = null
	code_pad = null
	code_message = null
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0


func _title(text: String) -> void:
	_content.add_child(UiKit.label(text, 19, Color("#ffd23f")))


func _note(text: String) -> void:
	_content.add_child(UiKit.label(text, 13, Color("#bfe8c8")))


func _no_matches() -> bool:
	if matches.is_empty():
		_content.add_child(UiKit.label(GameData.text("parent.no_matches"), 17, Color.WHITE))
		return true
	return false


# --- Bilan ---------------------------------------------------------------------

func _build_report() -> void:
	if gate.is_default():
		var warn := UiKit.card(_content)
		warn.add_child(UiKit.line(GameData.text("parent.default_warning"), 14, Color("#c62828")))
	if _no_matches():
		return
	var card := UiKit.card(_content)
	card.add_theme_constant_override("separation", 9)
	card.add_child(UiKit.line(GameData.text("parent.report_title"), 18, Color("#2f7de1")))
	for text: String in report["lines"]:
		card.add_child(UiKit.line(text, 15))
	card.add_child(UiKit.line(GameData.text("parent.report_note") % matches.size(), 12, Color("#5a6b7c")))

	var axes_card := UiKit.card(_content)
	axes_card.add_child(UiKit.line(GameData.text("parent.axes_title"), 17, Color("#2f7de1")))
	var bars := TacticalBars.new()
	bars.font_size = 15
	bars.label_width = 140.0
	bars.custom_minimum_size = Vector2(320, TacticalBars.ROW * 6)
	bars.show_scores(report["axes"])
	axes_card.add_child(bars)
	for pair: Array in [["strengths_title", report["strengths"], Color("#2e7d32")], ["weaknesses_title", report["weaknesses"], Color("#c62828")]]:
		axes_card.add_child(UiKit.line(GameData.text("parent.%s" % pair[0]), 15, pair[2]))
		var names: Array = pair[1]
		if names.is_empty():
			axes_card.add_child(UiKit.line(GameData.text("parent.none"), 14, Color("#5a6b7c")))
		for axis: String in names:
			axes_card.add_child(UiKit.line(GameData.text("parent.axis_line") % [
				GameData.text("stats.axes.%s" % axis), int(report["axes"][axis])], 14))

	var sit_card := UiKit.card(_content)
	sit_card.add_child(UiKit.line(GameData.text("parent.situations_title"), 17, Color("#2f7de1")))
	var situations: Array = report["situations"]
	if situations.is_empty():
		sit_card.add_child(UiKit.line(GameData.text("parent.situations_none"), 14, Color("#5a6b7c")))
	for s: Dictionary in situations:
		var share := float(s["share"])
		var color := Color("#2e7d32") if share >= float(tuning["situation_good"]) else (Color("#c62828") if share < float(tuning["situation_weak"]) else Color("#1b2a3a"))
		sit_card.add_child(UiKit.line(GameData.text("parent.situation_line") % [situation_name(String(s["id"])), roundi(share * 100.0)], 14, color))

	var react_card := UiKit.card(_content)
	react_card.add_child(UiKit.line(GameData.text("parent.reactions_title"), 17, Color("#2f7de1")))
	var react: Dictionary = report["reactions"]
	if int(react["attack"][0]) + int(react["defence"][0]) == 0:
		react_card.add_child(UiKit.line(GameData.text("parent.reactions_none"), 14, Color("#5a6b7c")))
	else:
		for kind: String in ["defence", "attack"]:
			react_card.add_child(UiKit.line(GameData.text("parent.reaction_%s" % kind) % [int(react[kind][1]), int(react[kind][0])], 14))
		if float(react["average"]) >= 0.0:
			react_card.add_child(UiKit.line(GameData.text("parent.reaction_average") % [
				String.num(float(react["average"]), 1).replace(".", ","),
				String.num(float(tuning["reaction_late_seconds"]), 1).replace(".", ",")], 14))

	var week_card := UiKit.card(_content)
	week_card.add_child(UiKit.line(GameData.text("parent.weeks_title"), 17, Color("#2f7de1")))
	var week_scores: Array[int] = []
	for w: Dictionary in report["weeks"]:
		week_scores.append(int(w["overall"]))
	var chart := ScoreChart.new()
	chart.ink = Color("#1b2a3a")
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.show_values(week_scores)
	week_card.add_child(chart)
	for w: Dictionary in report["weeks"]:
		var overall := int(w["overall"])
		week_card.add_child(UiKit.line(GameData.text("parent.week_line") % [
			UiKit.short_date(String(w["start"])), int(w["matches"]), str(overall) if overall >= 0 else "—"], 14))


## French name of a situation id.
func situation_name(id: String) -> String:
	var names: Dictionary = GameData.read("strings_fr.json")["parent"]["situations"]
	return String(names.get(id, id))


# --- Cartes --------------------------------------------------------------------

func _build_maps() -> void:
	if _no_matches():
		return
	_title(GameData.text("parent.heat_title"))
	var heat: Dictionary = report["heat"]
	var heat_map := _field_map()
	heat_map.heat_cells = heat["cells"]
	heat_map.heat_cols = int(heat["cols"])
	heat_map.heat_rows = int(heat["rows"])
	_note(GameData.text("parent.heat_note"))
	_title(GameData.text("parent.errors_map_title"))
	var error_map := _field_map()
	error_map.points = report["points"]
	_note(GameData.text("parent.errors_map_note"))
	var card := UiKit.card(_content)
	card.add_child(UiKit.line(GameData.text("parent.zones_title"), 17, Color("#2f7de1")))
	var report_tool := ParentReport.new(tuning)
	var shown := 0
	for z: Dictionary in report["zones"]:
		if int(z["errors"]) < int(tuning["zone_min_errors"]) or shown >= 3:
			continue
		shown += 1
		card.add_child(UiKit.line(GameData.text("parent.zone_line") % [
			_first_upper(report_tool.zone_name(int(z["col"]), int(z["row"]))), int(z["errors"])], 14))
	if shown == 0:
		card.add_child(UiKit.line(GameData.text("parent.zones_none"), 14, Color("#5a6b7c")))


static func _first_upper(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _field_map() -> FieldMap:
	var map := FieldMap.new()
	map.pitch_length = _length
	map.pitch_width = _width
	map.custom_minimum_size = Vector2(340, 250)
	map.arrow_text = GameData.text("parent.attack_arrow")
	_content.add_child(map)
	return map


# --- Erreurs -------------------------------------------------------------------

func _build_errors() -> void:
	if _no_matches():
		return
	var points: Array = report["points"]
	var card := UiKit.card(_content)
	var position_count := 0
	for p: Dictionary in points:
		if String(p["kind"]) == "position":
			position_count += 1
	card.add_child(UiKit.line(GameData.text("parent.errors_count") % [position_count, points.size() - position_count], 15))
	var codes: Dictionary = report["codes"]
	if not points.is_empty():
		card.add_child(UiKit.line(GameData.text("parent.frequent_title"), 15, Color("#2f7de1")))
		for kind: String in ["position", "decision"]:
			for pair: Array in (codes[kind] as Array).slice(0, 3):
				card.add_child(UiKit.line(GameData.text("parent.frequent_line") % [
					GameData.text("coach.issues.%s.short" % pair[0]), int(pair[1])], 14))
	_title(GameData.text("parent.errors_title"))
	if points.is_empty():
		_content.add_child(UiKit.label(GameData.text("parent.errors_none"), 16, Color.WHITE))
	for i in mini(points.size(), int(tuning["errors_shown"])):
		_add_error_button(points[i])


func _add_error_button(p: Dictionary) -> void:
	var entry: Dictionary = matches[int(p["match"])]
	var levels: Array = GameData.texts("parent.levels")
	var text := GameData.text("parent.error_line") % [UiKit.short_date(String(entry.get("date", ""))),
		UiKit.clock_text(float(p["t"])), int(p["level"]), GameData.text("coach.issues.%s.short" % p["code"])]
	var fill: Color = FieldMap.LEVEL_COLORS[clampi(int(p["level"]), 1, 3)]
	var b := UiKit.button(text, fill.lerp(Color.WHITE, 0.55), Color("#1b2a3a"), 42, 14)
	b.tooltip_text = String(levels[clampi(int(p["level"]), 1, 3)])
	b.pressed.connect(open_error.bind(int(p["match"]), int(p["index"])))
	_content.add_child(b)
	list_buttons.append(b)


## Shows one mistake: everybody's position at that moment, the better place,
## the explanation, and the 3D replay while its clip is kept.
func open_error(match_index: int, error_index: int) -> void:
	_clear()
	var entry: Dictionary = matches[match_index]
	var e: Dictionary = (entry.get("errors", []) as Array)[error_index]
	var level := clampi(int(e.get("level", 1)), 1, 3)
	_title(GameData.text("parent.error_detail_title") % [UiKit.short_date(String(entry.get("date", ""))), UiKit.clock_text(float(e.get("t", 0.0)))])
	var card := UiKit.card(_content)
	card.add_child(UiKit.line(GameData.text("parent.error_level") % [level, String(GameData.texts("parent.levels")[level])], 15, FieldMap.LEVEL_COLORS[level].darkened(0.3)))
	card.add_child(UiKit.line(GameData.text("parent.error_situation") % situation_name(String(e.get("situation", ""))), 14))
	var snap: Dictionary = e.get("snapshot", {})
	if snap.is_empty():
		card.add_child(UiKit.line(GameData.text("parent.error_no_picture"), 14, Color("#5a6b7c")))
	else:
		diagram = SituationDiagram.new()
		diagram.pitch_length = _length
		diagram.pitch_width = _width
		diagram.team_colors = _colors
		diagram.label_you = GameData.text("coach.card_you")
		diagram.label_better = GameData.text("coach.card_free_mate" if String(e.get("kind", "")) == "decision" else "coach.card_better")
		diagram.custom_minimum_size = Vector2(330, 245)
		diagram.show_snapshot(turned(snap))
		card.add_child(diagram)
		var legend := "parent.error_legend_decision" if String(e.get("kind", "")) == "decision" else "parent.error_legend"
		card.add_child(UiKit.line(GameData.text(legend), 12, Color("#5a6b7c")))
	card.add_child(UiKit.line(GameData.text("parent.error_told"), 13, Color("#2f7de1")))
	card.add_child(UiKit.line(GameData.text("coach.issues.%s.long" % e.get("code", "")), 15))
	var moment := find_moment(entry, e)
	if moment >= 0:
		replay_button = UiKit.button(GameData.text("parent.replay_3d"), Color("#2f7de1"), Color.WHITE, 50, 19)
		replay_button.pressed.connect(func() -> void: moment_requested.emit(moment))
		_content.add_child(replay_button)
	elif level >= 2:
		_note(GameData.text("parent.replay_none"))
	var back := UiKit.button(GameData.text("parent.back_to_list"), Color.WHITE, Color("#14431f"), 46, 17)
	back.pressed.connect(show_tab.bind("errors"))
	_content.add_child(back)


## The snapshot turned so the child's team attacks to the right.
static func turned(snap: Dictionary) -> Dictionary:
	var sign := float(snap.get("attack_sign", 1.0))
	var out := snap.duplicate(true)
	for p: Dictionary in out.get("players", []):
		p["x"] = float(p["x"]) * sign
		p["y"] = float(p["y"]) * sign
	for key: String in ["ball", "ideal"]:
		var at: Array = out.get(key, [])
		if at.size() == 2:
			out[key] = [float(at[0]) * sign, float(at[1]) * sign]
	out["attack_sign"] = 1.0
	return out


## Index of the kept clip of mistake `e` of match `entry`, -1 when not kept.
func find_moment(entry: Dictionary, e: Dictionary) -> int:
	var kept := moments.load_moments()
	for i in kept.size():
		var record: Dictionary = kept[i]["card"]["record"]
		if String(kept[i].get("date", "")) == String(entry.get("date", "")) \
				and String(record.get("code", "")) == String(e.get("code", "")) \
				and absf(float(record.get("t", -1.0)) - float(e.get("t", 0.0))) < 0.05:
			return i
	return -1


# --- Matchs --------------------------------------------------------------------

func _build_matches() -> void:
	if _no_matches():
		return
	_title(GameData.text("parent.matches_title"))
	for i in range(matches.size() - 1, maxi(-1, matches.size() - 1 - int(tuning["matches_shown"])), -1):
		var entry: Dictionary = matches[i]
		var score: Array = entry.get("score", [0, 0])
		var overall := int(entry.get("overall", -1))
		var text := GameData.text("parent.match_button") % [UiKit.short_date(String(entry.get("date", ""))),
			GameData.text("stats.results.%s" % entry.get("result", "draw")) % [int(score[0]), int(score[1])],
			_opponent(entry), str(overall) if overall >= 0 else "—"]
		var b := UiKit.button(text, Color.WHITE, Color("#14431f"), 42, 14)
		b.pressed.connect(open_match.bind(i))
		_content.add_child(b)
		list_buttons.append(b)


func _opponent(entry: Dictionary) -> String:
	var name := String(entry.get("opponent", ""))
	return GameData.text("parent.match_opponent") % name if not name.is_empty() else GameData.text("parent.match_friendly")


## Shows the detailed statistics of one match.
func open_match(index: int) -> void:
	_clear()
	var entry: Dictionary = matches[index]
	var score: Array = entry.get("score", [0, 0])
	_title(GameData.text("parent.match_detail_title") % UiKit.short_date(String(entry.get("date", ""))))
	var card := UiKit.card(_content)
	card.add_child(UiKit.line("%s · %s" % [GameData.text("stats.results.%s" % entry.get("result", "draw")) % [int(score[0]), int(score[1])], _opponent(entry)], 16, Color("#2f7de1")))
	var coach: Dictionary = entry.get("coach", {})
	var zone := roundi(100.0 * float(coach.get("good_seconds", 0.0)) / maxf(0.001, float(coach.get("judged_seconds", 0.0))))
	card.add_child(UiKit.line(GameData.text("parent.match_played") % [roundi(float(entry.get("played_seconds", 0.0)) / 60.0), zone], 14))
	var c: Dictionary = entry.get("counts", {})
	var errors: Dictionary = coach.get("position_errors", {})
	var lines := {
		"passes": [int(c.get("passes_ok", 0)), int(c.get("passes", 0))],
		"controls": [int(c.get("controls", 0))],
		"dribbles": [int(c.get("dribbles", 0))],
		"shots": [int(c.get("shots", 0)), int(c.get("goals", 0))],
		"won": [int(c.get("interceptions", 0)), int(c.get("recoveries", 0)), int(c.get("tackles", 0))],
		"runs": [int(c.get("runs", 0)), int(c.get("runs_received", 0))],
		"moves": [int(coach.get("good_moves", 0))],
		"position_errors": [int(errors.get("1", 0)), int(errors.get("2", 0)), int(errors.get("3", 0))],
		"decision_errors": [int(coach.get("decision_errors", 0))],
		"replays": [int(coach.get("replays", 0)), int(coach.get("replays_fixed", 0))],
	}
	for key: String in lines:
		card.add_child(UiKit.line(GameData.text("parent.match_counts.%s" % key) % lines[key], 14))
	var bars_card := UiKit.card(_content)
	var bars := TacticalBars.new()
	bars.font_size = 15
	bars.label_width = 140.0
	bars.custom_minimum_size = Vector2(320, TacticalBars.ROW * 6)
	bars.show_scores(entry.get("tactical", {}))
	bars_card.add_child(bars)
	var errors_list: Array = entry.get("errors", [])
	for i in errors_list.size():
		var e: Dictionary = errors_list[i]
		_add_error_button({"match": index, "index": i, "t": e.get("t", 0.0), "level": e.get("level", 1), "code": e.get("code", "")})
	var back := UiKit.button(GameData.text("parent.back_to_list"), Color.WHITE, Color("#14431f"), 46, 17)
	back.pressed.connect(show_tab.bind("matches"))
	_content.add_child(back)


# --- Code ----------------------------------------------------------------------

func _build_code() -> void:
	if audio == null:
		audio = AudioManager.find(self)
	sound_switches.clear()
	if audio != null:
		_title(GameData.text("parent.sound_title"))
		var card := UiKit.card(_content)
		for key: String in ["music", "sounds", "voice"]:
			var row := HBoxContainer.new()
			card.add_child(row)
			var name := UiKit.line(GameData.text("parent.sound_options.%s" % key), 17)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name)
			var on := bool(audio.settings[key])
			var b := UiKit.button(GameData.text("parent.yes" if on else "parent.no"),
				Color("#2fbf71") if on else Color("#c9d1d9"), Color.WHITE if on else Color("#1b2a3a"), 40, 16)
			b.custom_minimum_size.x = 92
			b.pressed.connect(func() -> void:
				audio.set_option(key, not bool(audio.settings[key]))
				show_tab("code"))
			row.add_child(b)
			sound_switches[key] = b
		if not audio.has_voice():
			card.add_child(UiKit.line(GameData.text("parent.voice_missing"), 13, Color("#5a6b7c")))
	_title(GameData.text("parent.code_title"))
	_note(GameData.text("parent.code_note"))
	code_message = UiKit.label(GameData.text("parent.code_new"), 18, Color.WHITE)
	_content.add_child(code_message)
	code_pad = PinPad.new()
	code_pad.entered.connect(_on_code_entered)
	_content.add_child(code_pad)
	_first_code = ""


func _on_code_entered(code: String) -> void:
	code_pad.clear()
	if _first_code.is_empty():
		_first_code = code
		code_message.text = GameData.text("parent.code_again")
		return
	if code != _first_code:
		_first_code = ""
		code_pad.show_error()
		code_message.text = GameData.text("parent.code_mismatch") + "\n" + GameData.text("parent.code_new")
		return
	_first_code = ""
	if gate.change(code) == OK:
		code_message.text = GameData.text("parent.code_done")
	else:
		code_message.text = GameData.text("parent.code_new")
