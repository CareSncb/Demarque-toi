class_name HomeScreen
extends Control
## Portrait home screen: first name, starting position on a mini pitch with
## what that position must do, the child's level, and the modes:
## MATCH AMICAL and CHAMPIONNAT (big buttons), Apprendre (lessons in order),
## S'entraîner (themes), Défis (decide quickly), Mes erreurs (moments of past
## matches), Mes progrès and Ma vitrine.

## Emitted with the profile when the child starts a friendly match.
signal play_requested(first_name: String, role: String)
## Emitted for the other modes: "learn" (option = lesson id), "train" (theme),
## "challenge" (no option) or "moment" (option = index of the saved moment).
signal mode_requested(first_name: String, role: String, mode: String, option: String)
## Emitted when the child opens "Mes progrès".
signal progress_requested
## Emitted when the child opens the championship.
signal championship_requested(first_name: String, role: String)
## Emitted when the child opens "Ma vitrine".
signal showcase_requested
## "Mon joueur" pressed.
signal player_requested
## The "Espace parent" button (the PIN comes next).
signal parent_requested

var save := SaveSystem.new()
var moments := MomentStore.new()
var name_edit: LineEdit
var picker: PositionPicker
var role_title: Label
var role_job: Label
var level_label: Button
var choices: Dictionary = {}
var _main: Control
var _choices_scroll: ScrollContainer
var play_button: Button
var progress_button: Button
var championship_button: Button
var showcase_button: Button
var player_button: Button
var parent_button: Button
## The mode buttons by mode: "learn", "train", "challenge", "moments".
var mode_buttons: Dictionary = {}
## The list shown over the home screen (lessons, themes or moments).
var list_layer: Control
var list_title: Label
## Its rows, in order (a locked lesson is a disabled button).
var list_buttons: Array[Button] = []

var _list_box: VBoxContainer
var _situations: Dictionary = {}


func _ready() -> void:
	# A top-level Control is not resized by anchors: follow the viewport.
	_fit()
	get_viewport().size_changed.connect(_fit)
	_situations = GameData.read("situations.json")
	var background := ColorRect.new()
	background.color = Color("#07172e")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var scroll := ScrollContainer.new()
	_main = scroll
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 5)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 15)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(margin)
	var wide := ScreenOrientation.handheld()
	if not wide:
		column.add_theme_constant_override("separation", 3)
	var left := column
	if wide:
		var split := HBoxContainer.new()
		split.add_theme_constant_override("separation", 16)
		margin.add_child(split)
		left = VBoxContainer.new()
		left.add_theme_constant_override("separation", 4)
		left.size_flags_stretch_ratio = 0.88
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(left)
		split.add_child(column)
	else:
		margin.add_child(column)

	var banner := preload("res://src/ui/kickoff_banner.gd").new()
	banner.custom_minimum_size = Vector2(0, 152 if wide else 125)
	left.add_child(banner)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = GameData.text("name_placeholder")
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(0, 40)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_size_override("font_size", 18)
	var entry := StyleBoxFlat.new()
	entry.bg_color = Color("#132f50")
	entry.set_corner_radius_all(8)
	entry.set_border_width_all(1)
	entry.border_color = Color("#3d6581")
	entry.content_margin_left = 12.0
	entry.content_margin_right = 12.0
	name_edit.add_theme_stylebox_override("normal", entry)
	name_edit.add_theme_color_override("font_placeholder_color", Color("#c1d9e8"))
	left.add_child(name_edit)
	var post := HBoxContainer.new()
	left.add_child(post)
	post.add_child(_label(GameData.text("position_label"), 15, Color("#b2ccdf")))
	role_title = _label("", 17, Color("#67f8ce"))
	role_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	post.add_child(role_title)
	picker = PositionPicker.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(picker)
	picker.custom_minimum_size = Vector2(260, 166 if wide else 156)
	role_job = _label("", 14, Color("#c8dff1"))
	role_job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_job.custom_minimum_size = Vector2(0, 32)
	role_job.add_theme_constant_override("line_spacing", -2)
	left.add_child(role_job)
	play_button = _button(GameData.text("modes.friendly") + "    ›", Color("#d6ff42"), Color("#0c2134"), 57 if wide else 49, 28)
	play_button.pressed.connect(_on_play)
	column.add_child(play_button)
	for pair: Array in [["home", "away"], ["level", "control"]]:
		var options := HBoxContainer.new()
		options.add_theme_constant_override("separation", 8)
		column.add_child(options)
		for key: String in pair:
			var choice := _button("", Color("#142f51"), Color("#e6f4ff"), 51, 15)
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice.clip_text = true
			choice.add_theme_constant_override("line_spacing", -3)
			choice.pressed.connect(open_list.bind(key))
			choices[key] = choice
			options.add_child(choice)
	level_label = choices["level"]
	championship_button = _button(GameData.text("league.title").to_upper(), Color("#2764e9"), Color.WHITE, 49 if wide else 43, 23)
	championship_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	championship_button.pressed.connect(func() -> void:
		_remember()
		championship_requested.emit(name_edit.text.strip_edges(), picker.selected))
	column.add_child(championship_button)
	# Two rows of two buttons of the same width.
	var row: HBoxContainer
	var entries: Array = [["learn", Color("#2f7de1")], ["train", Color("#2fbf71")],
		["challenge", Color("#8b5cf6")], ["moments", Color("#f08a24")]]
	for i in entries.size():
		if i % 2 == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			column.add_child(row)
		var mode: String = entries[i][0]
		var button := _button(GameData.text("modes.%s" % mode), Color("#153454"), Color.WHITE, 56 if wide else 46, 17)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("h_separation", 12)
		var art := preload("res://src/ui/mode_badge.gd").new()
		art.kind = mode
		art.accent = entries[i][1]
		button.add_child(art)
		for state_name: String in ["normal", "hover", "pressed"]:
			button.get_theme_stylebox(state_name).content_margin_left = 47.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_mode.bind(mode))
		row.add_child(button)
		mode_buttons[mode] = button
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	column.add_child(bottom)
	progress_button = _button(GameData.text("stats.progress"), Color("#0c2743"), Color("#83f3db"), 43, 16)
	progress_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_button.pressed.connect(func() -> void:
		_remember()
		progress_requested.emit())
	bottom.add_child(progress_button)
	player_button = _button(GameData.text("player.button"), Color("#0c2743"), Color("#83f3db"), 43, 16)
	player_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_button.pressed.connect(func() -> void:
		_remember()
		player_requested.emit())
	bottom.add_child(player_button)
	showcase_button = _button(GameData.text("trophies.title"), Color("#0c2743"), Color("#83f3db"), 43, 16)
	showcase_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase_button.pressed.connect(func() -> void:
		_remember()
		showcase_requested.emit())
	bottom.add_child(showcase_button)
	# For the adults: small and plain, under the child's buttons.
	parent_button = _button(GameData.text("parent.home_button"), Color("#07172e"), Color("#b8cce1"), 31, 14)
	parent_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent_button.custom_minimum_size.x = 190
	parent_button.pressed.connect(func() -> void:
		_remember()
		parent_requested.emit())
	column.add_child(parent_button)
	_build_list_layer()

	var profile := save.load_profile()
	name_edit.text = String(profile.get("first_name", ""))
	picker.select(String(profile.get("role", "LEFT")))
	picker.role_selected.connect(_show_role)
	_show_role(picker.selected)
	_show_level()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, fill: Color, ink: Color, height: float, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	if font_size >= 23:
		button.add_theme_font_override("font", load("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"))
	button.custom_minimum_size = Vector2(0, height)
	button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_NONE
	for state_name: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		if state_name == "pressed":
			style.bg_color = fill.darkened(0.15)
		elif state_name == "disabled":
			style.bg_color = Color(fill, 0.35)
		if state_name == "hover":
			style.bg_color = fill.lightened(0.13)
		style.set_corner_radius_all(9)
		style.set_content_margin_all(4)
		if height > 40.0:
			style.border_width_bottom = 3
			style.border_color = fill.darkened(0.26)
			if state_name == "pressed":
				style.border_width_bottom = 1
		button.add_theme_stylebox_override(state_name, style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color_name, ink)
	button.add_theme_color_override("font_disabled_color", Color(ink, 0.6))
	return button


func _show_role(role: String) -> void:
	role_title.text = GameData.text("roles.%s.name" % role)
	role_job.text = GameData.text("roles.%s.job" % role)


func _show_level() -> void:
	var progress := ProgressionManager.new(save)
	var id := String(progress.difficulty.level(progress.level_index())["id"])
	var league := Championship.new()
	league.choose_clubs(progress.profile)
	var control := String(progress.profile.get("control", "assisted"))
	var header := GameData.text("setup.level") if progress.profile.has("fixed_level") else GameData.text("setup.level") + " · " + GameData.text("setup.auto")
	level_label.text = header + "  ›\n" + GameData.text("modes.levels.%s" % id)
	choices["control"].text = GameData.text("setup.control") + "  ›\n" + GameData.text("setup." + control)
	choices["home"].text = GameData.text("setup.home") + "  ›\n" + _club_label(league.selected_club)
	choices["away"].text = GameData.text("setup.away") + "  ›\n" + _club_label(league.friendly_club)


func _club_label(code: String) -> String:
	return String(Championship.club(code)["label"])


func _pick(key: String, value: String) -> void:
	_remember()
	var profile := save.load_profile()
	match key:
		"level":
			if value == "auto":
				profile.erase("fixed_level")
			else:
				profile["fixed_level"] = int(value)
		"control":
			profile["control"] = value
		"home", "away":
			var league := Championship.new()
			league.choose_clubs(profile)
			if key == "home":
				profile["club"] = value
				profile["rival"] = league.selected_club if value == league.friendly_club else league.friendly_club
			elif value != league.selected_club:
				profile["rival"] = value
	save.save_profile(profile)
	_show_level()
	_close_list()


func _close_list() -> void:
	list_layer.hide()
	_main.show()


func _choice(key: String, value: String, title: String, chosen: bool) -> void:
	var button := _button(("•  " if chosen else "") + title, Color("#d6ff42") if chosen else Color("#164477"), Color("#192c36") if chosen else Color.WHITE, 54, 18)
	button.pressed.connect(_pick.bind(key, value))
	_list_box.add_child(button)
	list_buttons.append(button)


func _options(key: String) -> void:
	list_title.text = GameData.text("setup." + key)
	var profile := save.load_profile()
	if key == "level":
		_choice(key, "auto", GameData.text("setup.auto") + "\n" + GameData.text("setup.auto_tip"), not profile.has("fixed_level"))
		var levels := Difficulty.load_default()
		for i in levels.count():
			_choice(key, str(i), GameData.text("modes.levels." + str(levels.level(i)["id"])), i == int(profile.get("fixed_level", -1)))
	elif key == "control":
		for item: String in ["manual", "assisted"]:
			_choice(key, item, GameData.text("setup." + item) + "\n" + GameData.text("setup." + item + "_tip"), item == profile.get("control", "assisted"))
	else:
		var league := Championship.new()
		league.choose_clubs(profile)
		var selected := league.selected_club if key == "home" else league.friendly_club
		for club: Dictionary in Championship.clubs():
			if key == "away" and club["short"] == league.selected_club:
				continue
			_choice(key, club["short"], club["name"], selected == club["short"])


## Keeps the name and the position, without losing the rest of the profile.
func _remember() -> String:
	var child_name := name_edit.text.strip_edges()
	var profile := save.load_profile()
	profile["first_name"] = child_name
	profile["role"] = picker.selected
	save.save_profile(profile)
	return child_name


func _on_play() -> void:
	var child_name := _remember()
	play_requested.emit(child_name, picker.selected)


func _on_mode(mode: String) -> void:
	open_list(mode)


# --- Lists: lessons, themes, moments ----------------------------------------

func _build_list_layer() -> void:
	list_layer = ColorRect.new()
	(list_layer as ColorRect).color = Color("#07172e")
	list_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	list_layer.visible = false
	add_child(list_layer)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choices_scroll = scroll
	list_layer.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 15)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	var wide := ScreenOrientation.handheld()
	if not wide:
		column.add_theme_constant_override("separation", 3)
	var left := column
	if wide:
		var split := HBoxContainer.new()
		split.add_theme_constant_override("separation", 16)
		margin.add_child(split)
		left = VBoxContainer.new()
		left.add_theme_constant_override("separation", 4)
		left.size_flags_stretch_ratio = 0.88
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(left)
		split.add_child(column)
	else:
		margin.add_child(column)
	list_title = _label("", 30, Color("#d6ff42"))
	column.add_child(list_title)
	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 10)
	column.add_child(_list_box)
	var back := _button(GameData.text("modes.back"), Color("#ffffff"), Color("#07172e"), 56, 22)
	back.pressed.connect(_close_list)
	column.add_child(back)


## Shows the list of a mode: "learn" (lessons), "train" (themes) or "moments".
func open_list(mode: String) -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	list_buttons.clear()
	var role := picker.selected
	match mode:
		"level", "control", "home", "away":
			_options(mode)
		"learn":
			list_title.text = GameData.text("modes.choose_lesson")
			var progress := ProgressionManager.new(save)
			var lessons := ExerciseSession.lessons_for(_situations, role)
			for i in lessons.size():
				var lesson: Dictionary = lessons[i]
				var id := String(lesson["id"])
				var most := (lesson["situations"] as Array).size() * 3
				var open := progress.lesson_open(lessons, i)
				var best := progress.lesson_best(id)
				var status := GameData.text("modes.locked")
				if open:
					status = GameData.text("modes.best") % [best, most] if best >= 0 else GameData.text("modes.not_played")
				var text := "%d. %s\n%s\n%s" % [i + 1, GameData.text("modes.lessons.%s.name" % id),
					GameData.text("modes.lessons.%s.tip" % id), status]
				_add_row(text, Color("#2f7de1"), open, "learn", id)
		"train":
			list_title.text = GameData.text("modes.choose_theme")
			for theme in ExerciseSession.themes_for(_situations, role):
				var text := "%s\n%s" % [GameData.text("modes.themes.%s.name" % theme), GameData.text("modes.themes.%s.tip" % theme)]
				_add_row(text, Color("#2fbf71"), true, "train", theme)
		"challenge":
			# The day's challenge (once a day, a series of days) and free ones.
			list_title.text = GameData.text("modes.challenge")
			var date := DailyChallenge.today()
			var daily := DailyChallenge.status(save.load_profile(), date)
			var status := GameData.text("daily.todo") % int(daily["streak"])
			if bool(daily["done_today"]):
				status = GameData.text("daily.done_row") % [int(daily["stars_today"]), int(daily["streak"])]
			_add_row("%s\n%s" % [GameData.text("daily.title"), status], Color("#8b5cf6"), true, "challenge", "daily:" + date)
			_add_row("%s\n%s" % [GameData.text("daily.free"), GameData.text("daily.free_tip")], Color("#5b3fb0"), true, "challenge", "")
		"moments":
			list_title.text = GameData.text("modes.choose_moment")
			var saved := moments.load_moments()
			if saved.is_empty():
				var none := _label(GameData.text("modes.no_moments"), 20, Color.WHITE)
				none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_list_box.add_child(none)
			# Newest first.
			for i in range(saved.size() - 1, -1, -1):
				var moment: Dictionary = saved[i]
				var record: Dictionary = moment["card"]["record"]
				var t := int(float(record.get("t", 0.0)))
				var when := "%d:%02d" % [t / 60, t % 60]
				var text := "%s\n%s" % [GameData.text("modes.moment_on") % [_short_date(String(moment.get("date", ""))), when],
					GameData.text("coach.issues.%s.short" % record["code"])]
				_add_row(text, Color("#f08a24"), true, "moment", str(i))
	_main.hide()
	list_layer.visible = true
	_choices_scroll.scroll_vertical = 0


func _add_row(text: String, fill: Color, enabled: bool, mode: String, option: String) -> void:
	var button := _button(text, fill, Color.WHITE, 92, 19)
	button.disabled = not enabled
	button.pressed.connect(func() -> void:
		var child_name := _remember()
		_close_list()
		mode_requested.emit(child_name, picker.selected, mode, option))
	_list_box.add_child(button)
	list_buttons.append(button)


## "2026-12-13" -> "13/12".
func _short_date(date: String) -> String:
	var parts := date.split("-")
	return "%s/%s" % [parts[2], parts[1]] if parts.size() == 3 else date
