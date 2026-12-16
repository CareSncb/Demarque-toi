class_name MatchScreen
extends Node3D
## The landscape match: runs the simulation and shows it in 3D. Also the
## screen of the exercise modes (a series of short situations, see
## ExerciseSession) and of one saved moment ("Revoir mes erreurs").
## The simulation steps at a fixed rate; the screen shows it view_delay seconds
## later, interpolated, so animations can lead into their ball contact.
## Touch (or keyboard) drives the child's player through PlayerController.

## Emitted when the child leaves the match (pause menu).
signal quit_requested

const RING_COLOR := Color("#ffd23f")

var manager := MatchManager.new()
var buffer := SnapshotBuffer.new()
var _effects := preload("res://src/view/field_effects.gd").new()
var animator := ActionAnimator.new()
var camera: MatchCamera
var controls: TouchControls
var avatars: Array[MatchAvatar] = []
var ball_node: MeshInstance3D
var _ball_time := -INF
var _in_lineup := false
var _shadows: MultiMesh
var ring: MeshInstance3D
var name_label: Label3D
var view_time := 0.0
var first_name := ""
var role := "LEFT"
var seed := 1
## Joystick vector held by tests and captures (zero = use the real controls).
var forced_stick := Vector2.ZERO
## QA captures only: the child's player is steered as a child who does what the
## team needs would steer it (runs to the AI's place, passes to the best mate).
var follow_team := false
var _local_lead := Vector2.ZERO
var _mobile_render: RefCounted
var _native_scale := 1.0
## Player id the camera films up close (QA captures only), -1 = normal camera.
var close_up_id := -1
## The coach: analysis of the child's play and the corrections it shows.
var coach: EducationalFeedback
var marker: CoachMarker
var bubble: CoachBubble
var card: CoachCard
## Keeps the last seconds so a moment can be watched or played again.
var recorder: ReplayRecorder
## The situation being replayed (null during the real match).
var replay: ReplaySession
## Slow-motion replay waiting to start: {at (view time), t (moment), side
## (which goal), kind ("goal" or "woodwork")}.
var _goal_replay := {}

var _accumulator := 0.0
var _last_action_time: Array[float] = []
var _events_seen := 0
var _score_label: Label
var _banner: Label
var _banner_until := 0.0
var _pause_layer: Control
var _keyboard_move := Vector2.ZERO
var _live: MatchManager
var _replay_label: Label
var _skip_button: Button

## "match" (friendly match), "learn", "train", "challenge" or "moment".
## A challenge with option "daily:<date>" is the day's challenge.
var mode := "match"
## The lesson, the theme, or the index of the saved moment.
var option := ""
## The exercise series (null in a match).
var session: ExerciseSession
var panel: ExercisePanel
var progress: ProgressionManager
## The child's profile on the phone (level, lessons; tests point it elsewhere).
var save := SaveSystem.new()
## Where the important mistakes of the match are kept for later.
var moments := MomentStore.new()
var level_index := 0
var _home_short := ""
## Speed of the whole game (the level slows it down for beginners; tests set 1).
var time_scale := 1.0
var _waiting := ""
var _counted: Dictionary = {}
var _level_change: Dictionary = {}
var _moment: Dictionary = {}
var _moments_saved := false
## The child's statistics of the friendly match (null in the other modes).
var statistics: MatchStatistics
## Where the matches are kept for "Mes progrès" (tests point it elsewhere).
var history := MatchHistory.new()
var summary: MatchSummary
var _entry: Dictionary = {}
## Real seconds left before the end-of-match panel (-1: not waiting). The
## match clock stops at full time, so this wait is counted in real time.
var _summary_in := -1.0
## Trophies won (tests point `path` elsewhere before the scene enters the tree).
var trophies := TrophyManager.new()
## Championship match ("league" mode, `option` = the cup).
var championship := Championship.new()
var opponent_id := ""
var _away_short := ""
var _others_thread: Thread
## In a web page (no threads): the other matches, advanced every frame.
var _others_steps: OtherMatches
## Plays the other matches frame by frame instead of in a thread.
var others_without_thread := OS.has_feature("web")
var _others_cancel := {"stop": false}
var _league_done: Dictionary = {}
## The trophies won during this screen (shown in the end panels).
var new_trophies: Array[String] = []
## The day's challenge result once finished (DailyChallenge.status).
var daily_result := {}
## Match events waiting for the view to reach them, to be heard (not before
## they are seen).
var _sound_queue: Array[Dictionary] = []
## Teammates' shouts, decided from the events (view side).
var calls := TeammateCalls.new()
var _ball_prev := Vector3.ZERO
var _ball_fall := 0.0
var _step_left := false
var _step_timer := 0.0


## Chooses the child's name and role before the scene enters the tree.
func configure(child_name: String, child_role: String, match_seed: int) -> void:
	first_name = child_name
	role = child_role
	seed = match_seed


## Chooses the mode before the scene enters the tree (default: friendly match).
func configure_mode(screen_mode: String, screen_option: String) -> void:
	mode = screen_mode
	option = screen_option


func _ready() -> void:
	progress = ProgressionManager.new(save)
	level_index = progress.level_index()
	var levels := progress.difficulty
	time_scale = float(levels.level(level_index)["game_speed"])
	if mode in ["learn", "train", "challenge"]:
		var data := GameData.read("situations.json")
		var ids := ExerciseSession.ids_for(data, mode, option, role, seed)
		if is_daily():
			# The day's challenge: the same short series all day, for everyone.
			seed = DailyChallenge.seed_for(daily_date())
			ids = ExerciseSession.ids_for(data, mode, "", role, seed).slice(0, int(data["daily_length"]))
		if ids.is_empty():
			mode = "match"
		else:
			session = ExerciseSession.new(mode, option, role, level_index, ids, seed, levels)
			session.prepare()
			manager = session.manager
			coach = session.coach
	if mode == "moment":
		var saved := moments.load_moments()
		if saved.is_empty():
			mode = "match"
		else:
			_moment = saved[clampi(int(option), 0, saved.size() - 1)]
			first_name = String(_moment.get("first_name", first_name))
			manager = MatchSnapshot.restore(_moment["card"]["record"]["clip"]["start"])
			coach = EducationalFeedback.new(manager)
	trophies.load_now()
	championship.load_now()
	championship.choose_clubs(progress.profile)
	_home_short = String(_moment.get("club", championship.selected_club))
	_away_short = String(_moment.get("opponent", championship.friendly_club))
	var input_mode := String(progress.profile.get("control", "assisted"))
	if mode == "league":
		var s := championship.season(option)
		opponent_id = championship.opponent(s) if not s.is_empty() else ""
		if opponent_id.is_empty():
			mode = "match"
		else:
			_away_short = String(championship.team(option, opponent_id)["short"])
			_home_short = championship.home_code(option)
			var league_cfg := championship.sim_config_for(option, championship.child_id(), opponent_id)
			if progress.profile.has("fixed_level"):
				league_cfg = levels.sim_config(level_index, league_cfg)
			manager.setup(championship.match_seed(s), role, league_cfg, input_mode)
			coach = EducationalFeedback.new(manager, levels.analysis_config(level_index))
			statistics = MatchStatistics.new()
			_start_other_matches(championship.other_jobs(s))
	if mode == "match":
		manager.setup(seed, role, levels.sim_config(level_index), input_mode)
		coach = EducationalFeedback.new(manager, levels.analysis_config(level_index))
		statistics = MatchStatistics.new()
	coach.texts = func(key: String) -> String: return GameData.text(key)
	recorder = ReplayRecorder.new(coach.cfg)
	buffer.keep_seconds = GameData.view("snapshot_keep_seconds")
	animator.view_delay = GameData.view("view_delay")
	animator.min_speedup = GameData.view("min_action_speedup")
	get_viewport().msaa_3d = int(GameData.quality()["msaa"]) as Viewport.MSAA
	if ScreenOrientation.handheld() and DisplayServer.get_name() != "headless":
		_mobile_render = preload("res://src/view/mobile_render.gd").new()
		_native_scale = get_viewport().scaling_3d_scale
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var ground := PitchBuilder.build(manager.cfg)
	add_child(ground)
	add_child(_effects)
	_effects.setup(ground)
	_build_players()
	ball_node = PitchBuilder.ball()
	add_child(ball_node)
	var marks := PitchBuilder.contact_shadows(avatars.size() + 1)
	add_child(marks)
	_shadows = marks.multimesh
	_build_marker()
	marker = CoachMarker.new()
	marker.name = "CoachMarker"
	add_child(marker)
	camera = MatchCamera.new()
	add_child(camera)
	camera.setup()
	camera.current = true
	_build_hud()
	for p in manager.state.players:
		_last_action_time.append(p.action_time)
	buffer.record(manager.state)
	view_time = manager.state.clock - animator.view_delay
	if session != null:
		session.phase_changed.connect(_on_phase)
		_on_phase(session.phase)
	elif mode == "moment":
		controls.visible = false
		card.closed.connect(_quit)
		_open_card(_moment["card"])


## The two teams; in a championship match, team 1 wears the opponent's kit.
## True for the challenge of the day (option "daily:2026-12-15").
func is_daily() -> bool:
	return mode == "challenge" and option.begins_with("daily:")


func daily_date() -> String:
	return option.substr(6)


func _teams() -> Array[TeamData]:
	var teams := GameData.teams()
	teams[0].names = {"fr": Championship.club(_home_short)["name"]}
	teams[1].names = {"fr": Championship.club(_away_short)["name"]}
	if opponent_id.is_empty():
		return teams
	var raw: Dictionary = (GameData.read("teams.json")["teams"][1] as Dictionary).duplicate(true)
	var other := championship.team(option, opponent_id)
	var kit: Dictionary = raw["kit"]
	kit.merge(other["kit"], true)
	if not (other["kit"] as Dictionary).has("pattern"):
		kit["pattern"] = "plain"
	raw["kit"] = kit
	raw["name"] = {"fr": other["name"]}
	raw["id"] = opponent_id
	teams[1] = TeamData.from_dict(raw).against(teams[0])
	if teams[1].clashes_with(teams[0]):
		teams[1] = teams[1].wearing({"main": Color("#e44a31"), "secondary": Color("#321e38"),
			"shorts": Color("#301e36"), "socks": Color("#f16832"), "pattern": "plain"})
	return teams


func _build_players() -> void:
	var teams := _teams()
	var library: AnimationLibrary = load(MangaRig.LIBRARY_PATH)
	for clip in library.get_animation_list():
		var animation := library.get_animation(clip)
		animator.clip_info[String(clip)] = {"length": animation.length, "contact": float(animation.get_meta("contact", 0.5))}
	for p in manager.state.players:
		var team: TeamData = teams[p.team]
		var player: PlayerData = team.player_in_slot(p.role.to_lower())
		if player == null:
			player = team.players[0]
		if p.is_human:
			# His own player: his choices (Mon joueur) over his position's look.
			var base: Dictionary = player.look if player else {}
			var profile := save.load_profile()
			var look := PlayerLook.merged(base, profile, PlayerLook.earned(trophies),
				int(DailyChallenge.status(profile, DailyChallenge.today())["done"]))
			player = PlayerData.from_dict({"id": "child", "number": player.number if player else 7,
				"slot": p.role.to_lower(), "name": first_name, "look": look})
			player.is_avatar = true
		var avatar := MatchAvatar.new()
		avatar.name = "Player%d" % p.id
		add_child(avatar)
		avatar.setup(p.id, player, team, p.max_speed)
		avatars.append(avatar)


func _build_marker() -> void:
	var torus := TorusMesh.new()
	var radius := GameData.view("ring_radius")
	torus.inner_radius = radius * 0.8
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 8
	var material := StandardMaterial3D.new()
	material.albedo_color = RING_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring = MeshInstance3D.new()
	ring.name = "HumanRing"
	ring.mesh = torus
	ring.material_override = material
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	name_label = Label3D.new()
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.text = first_name if not first_name.is_empty() else "TOI"
	name_label.font_size = 64
	name_label.pixel_size = 0.011
	name_label.outline_size = 14
	name_label.modulate = RING_COLOR
	name_label.no_depth_test = true
	add_child(name_label)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	controls = TouchControls.new()
	layer.add_child(controls)
	controls.pitch_tapped.connect(_on_pitch_tapped)
	controls.pass_pressed.connect(_on_pass_pressed)
	controls.shoot_pressed.connect(func() -> void: manager.controller.request_shot())
	controls.tackle_pressed.connect(func() -> void: manager.controller.request_tackle())
	controls.slide_pressed.connect(func() -> void: manager.controller.request_slide())
	_score_label = Label.new()
	_score_label.position = Vector2(0, 6)
	_score_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_size_override("font_size", 18)
	_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	var score_style := StyleBoxFlat.new()
	score_style.bg_color = Color("#0a1e35ed")
	score_style.border_color = Color("#ffc44d")
	score_style.border_width_bottom = 3
	score_style.set_corner_radius_all(7)
	score_style.set_content_margin_all(4.0)
	score_style.content_margin_left = 14.0
	score_style.content_margin_right = 14.0
	_score_label.add_theme_stylebox_override("normal", score_style)
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_score_label)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 64)
	_banner.add_theme_color_override("font_color", RING_COLOR)
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 14)
	# Big outlined letters: a distance-field copy of the font draws each
	# letter once for every size and outline (a plain one caches every size).
	var banner_font := (load("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf") as FontFile).duplicate() as FontFile
	banner_font.multichannel_signed_distance_field = true
	banner_font.msdf_pixel_range = 32
	banner_font.msdf_size = 96
	_banner.add_theme_font_override("font", banner_font)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	layer.add_child(_banner)
	if ScreenOrientation.handheld():
		var hint := Label.new()
		hint.text = GameData.text("setup.gamepad")
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_outline_color", Color.BLACK)
		hint.add_theme_constant_override("outline_size", 5)
		hint.position = Vector2(78, 50)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(hint)
		var fade := hint.create_tween()
		fade.tween_interval(4.0)
		fade.tween_property(hint, "modulate:a", 0.0, 0.55)
	var pause := Button.new()
	pause.text = "II"
	pause.custom_minimum_size = Vector2(56, 56)
	pause.position = Vector2(12, 8)
	pause.focus_mode = Control.FOCUS_NONE
	pause.add_theme_font_size_override("font_size", 24)
	pause.pressed.connect(_set_paused.bind(true))
	layer.add_child(pause)
	bubble = CoachBubble.new()
	layer.add_child(bubble)
	bubble.shown.connect(_on_coach_said)
	bubble.resume_button.pressed.connect(resume_correction)
	_replay_label = Label.new()
	_replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_replay_label.add_theme_font_size_override("font_size", 30)
	_replay_label.add_theme_color_override("font_color", Color("#ffd23f"))
	_replay_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_replay_label.add_theme_constant_override("outline_size", 10)
	_replay_label.add_theme_font_override("font", _banner.get_theme_font("font"))
	_replay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_label.visible = false
	layer.add_child(_replay_label)
	_skip_button = Button.new()
	_skip_button.text = GameData.text("coach.replay_skip")
	_skip_button.custom_minimum_size = Vector2(130, 56)
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.add_theme_font_size_override("font_size", 22)
	_skip_button.visible = false
	_skip_button.pressed.connect(_end_replay)
	layer.add_child(_skip_button)
	card = CoachCard.new()
	layer.add_child(card)
	card.replay_requested.connect(start_replay)
	panel = ExercisePanel.new()
	layer.add_child(panel)
	panel.start_pressed.connect(func() -> void: session.begin())
	panel.point_chosen.connect(_on_point_chosen)
	panel.action_pressed.connect(_on_panel_action)
	summary = MatchSummary.new()
	layer.add_child(summary)
	summary.home_pressed.connect(_leave)
	_pause_layer = _build_pause_menu()
	layer.add_child(_pause_layer)
	if session == null:
		_attach_coach(coach)


## Shows what coach `c` says: the circle, the messages and the cards.
func _attach_coach(c: EducationalFeedback) -> void:
	c.hint_changed.connect(marker.show_hint)
	c.hint_changed.connect(func(hint: Dictionary) -> void:
		if hint.is_empty():
			bubble.settle())
	c.message.connect(_coach_message)
	c.card_requested.connect(_open_card)


func _build_pause_menu() -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.visible = false
	shade.process_mode = Node.PROCESS_MODE_ALWAYS
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	centre.add_child(box)
	var title := Label.new()
	title.text = GameData.text("pause")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)
	for entry: Array in [["resume", _set_paused.bind(false)], ["quit", _quit]]:
		var button := Button.new()
		button.text = GameData.text(entry[0])
		button.custom_minimum_size = Vector2(280, 72)
		button.add_theme_font_size_override("font_size", 26)
		button.pressed.connect(entry[1])
		box.add_child(button)
	return shade


## A coach message: its chime, and the coach's voice says it.
func _coach_message(text: String, level: int, kind: String) -> void:
	if text.strip_edges().is_empty() or bubble.waiting or card.visible or summary.visible:
		return
	bubble.show_message(text, level, kind)
	if level > 0 and kind in ["prompt", "explain"] and not get_tree().paused:
		controls.release_stick()
		bubble.lock_message(true)
		get_tree().paused = true


func resume_correction() -> void:
	if not bubble.waiting:
		return
	bubble.lock_message(false)
	var audio := AudioManager.find(self)
	if audio != null:
		audio.stop_voice()
	if not card.visible and not _pause_layer.visible:
		get_tree().paused = false


func _on_coach_said(text: String, _level: int, kind: String) -> void:
	var audio := AudioManager.find(self)
	if audio == null:
		return
	audio.play_coach(kind)
	if kind in (audio.tuning["speak_kinds"] as Array):
		audio.say(text)


func _audio_play(name: String) -> void:
	var audio := AudioManager.find(self)
	if audio != null:
		audio.play(name)


func _set_paused(paused: bool) -> void:
	if paused:
		var audio := AudioManager.find(self)
		if audio != null:
			audio.stop_voice()
	get_tree().paused = paused
	_pause_layer.visible = paused
	# A top-level Control is not resized by anchors: cover the viewport.
	_pause_layer.position = Vector2.ZERO
	_pause_layer.size = get_viewport().get_visible_rect().size


## Level-3 correction at a stoppage: the situation from above, then back to play.
func _open_card(data: Dictionary) -> void:
	resume_correction()
	var colors: Array[Color] = []
	for team in _teams():
		colors.append(team.kit.get("main", Color.WHITE))
	var record: Dictionary = data["record"]
	if not record.has("clip"):
		record["clip"] = recorder.clip_for(record)
	card.open(data, manager.cfg.length, manager.cfg.width, colors, not (record["clip"] as Dictionary).is_empty())
	var audio := AudioManager.find(self)
	if audio != null:
		audio.play_coach("card")
		audio.say("%s %s" % [String(data.get("text", "")), String(data.get("consequence", ""))])


# --- Replay -------------------------------------------------------------------

## Plays a moment again: "watch" (what happened, slowly), "solution" (his
## player where the coach says) or "play" (the child plays it again).
## Without `record`, the card's moment; in the exercises, the situation just
## played (`record` and its `clip`). The real match waits, untouched.
func start_replay(replay_mode: String, record: Dictionary = {}, clip: Dictionary = {}) -> void:
	if record.is_empty():
		record = card.data["record"]
	if clip.is_empty():
		clip = record.get("clip", {})
	if clip.is_empty():
		return
	if replay == null:
		_live = manager
	replay = ReplaySession.new(clip, replay_mode, record, coach.cfg, _live.cfg)
	manager = replay.manager
	card.visible = false
	panel.hide_all()
	get_tree().paused = false
	marker.show_hint({})
	if replay_mode == "play":
		replay.coach.texts = coach.texts
		replay.coach.hint_changed.connect(marker.show_hint)
		replay.coach.message.connect(_coach_message)
	else:
		replay.guide_changed.connect(marker.show_hint)
	controls.visible = replay_mode == "play"
	var banner := String(record.get("kind", "goal")) if replay_mode == "goal" else replay_mode
	_replay_label.text = GameData.text("coach.replay_banner_%s" % banner)
	# What to look for: the whole sentence when watching, the short tip otherwise.
	var code := String(record["code"])
	if replay_mode == "goal":
		pass
	elif code.is_empty() and session != null:
		bubble.show_message(GameData.text("modes.objectives.%s" % session.current["spec"]["objective"]), 1, "explain")
	elif replay_mode == "watch":
		bubble.show_message(GameData.text("coach.issues.%s.long" % code), int(record["level"]), "explain")
	else:
		bubble.show_message(GameData.text("coach.issues.%s.short" % code), int(record["level"]), "prompt")
	_replay_label.visible = true
	_skip_button.visible = true
	_reset_view()


## The goal again, slowly, from behind the goal (the live match waits).
func _start_goal_replay() -> void:
	var goal_t := float(_goal_replay.t)
	var clip := recorder.clip(goal_t - coach.cfg.t("goal_replay_before"), goal_t + coach.cfg.t("goal_replay_after"))
	if clip.is_empty():
		_goal_replay = {}
		return
	start_replay("goal", {"t": goal_t, "code": "", "kind": String(_goal_replay.get("kind", "goal")), "level": 0}, clip)
	camera.cut()


## Back from a replay to the card, then to the real match.
func _end_replay() -> void:
	if replay == null:
		return
	if replay.mode == "goal":
		# Straight back to the live match (the kickoff), no card.
		replay = null
		manager = _live
		_goal_replay = {}
		marker.show_hint({})
		controls.visible = session == null and mode != "moment"
		_replay_label.visible = false
		_skip_button.visible = false
		_reset_view()
		return
	var result: Dictionary = replay.result() if replay.mode == "play" else {}
	if not result.is_empty() and session == null:
		coach.note_replay(card.data["record"], result)
	replay = null
	manager = _live
	marker.show_hint({})
	controls.visible = session == null and mode != "moment"
	_replay_label.visible = false
	_skip_button.visible = false
	_reset_view()
	if session != null:
		bubble.settle()
		_waiting = "result"
	else:
		card.reopen(result)


# --- Exercise modes ---------------------------------------------------------

## The series moved on (see ExerciseSession's phases).
func _on_phase(phase: String) -> void:
	match phase:
		"intro":
			manager = session.manager
			coach = session.coach
			coach.texts = func(key: String) -> String: return GameData.text(key)
			# In a challenge the coach keeps quiet: the answer is the child's.
			if mode != "challenge":
				_attach_coach(coach)
			marker.show_hint({})
			bubble.settle()
			_reset_view()
			controls.visible = false
			_waiting = ""
			var spec: Dictionary = session.current["spec"]
			var title := GameData.text("modes.challenge")
			if mode == "learn":
				title = GameData.text("modes.lessons.%s.name" % option)
			elif mode == "train":
				title = GameData.text("modes.themes.%s.name" % option)
			var objective := GameData.text("modes.objectives.%s" % spec["objective"])
			if mode == "challenge":
				objective = GameData.text("modes.challenge_intro")
			panel.show_intro(GameData.text("modes.situation_of") % [session.index + 1, session.count()], title, objective)
		"play":
			panel.hide_all()
			controls.visible = true
		"lead_in":
			panel.hide_all()
			controls.visible = false
		"decide":
			_waiting = "decide"
		"outcome":
			panel.hide_all()
			var d := session.decision
			if d.get("ideal") != null:
				marker.show_hint({"ideal": d["ideal"], "zone": float(d.get("zone", 1.2)), "code": "", "level": 0, "mark_id": -1})
				bubble.show_message(GameData.text("modes.best_place"), 0, "explain")
		"result":
			marker.show_hint({})
			controls.visible = false
			# Each situation counts once for the level (not its replays).
			if not _counted.has(session.index):
				_counted[session.index] = true
				var change := progress.record(int(session.last_result()["stars"]))
				if int(change["from"]) != int(change["to"]):
					_level_change = change
			_waiting = "result"
		"done":
			_finish_series()


## A panel waited for the screen to show the last moment: show it now.
func _show_waiting() -> void:
	match _waiting:
		"decide":
			var has_ball := manager.state.carrier_id == manager.human().id
			panel.show_decide(GameData.text("modes.decide_pass" if has_ball else "modes.decide_place"), session.decide_left)
		"result":
			var r := session.last_result()
			bubble.settle()
			panel.show_result(int(r["stars"]), GameData.text(String(r["message"])),
				not (r.get("clip", {}) as Dictionary).is_empty(), session.index >= session.count() - 1)
			if int(r["stars"]) > 0:
				_audio_play("reward" if int(r["stars"]) >= 3 else "star")
	_waiting = ""


## End of the series: keep the progress, show the stars and the level.
func _finish_series() -> void:
	var total := session.total_stars()
	if mode == "learn":
		progress.finish_lesson(option, total)
	elif mode == "challenge" and is_daily():
		daily_result = progress.finish_daily(daily_date(), total)
	elif mode == "challenge":
		progress.finish_challenges(total)
	progress.save_now()
	new_trophies.append_array(trophies.on_profile(progress.profile))
	var level_id := String(progress.difficulty.level(progress.level_index())["id"])
	var level_name := GameData.text("modes.levels.%s" % level_id)
	var key := "modes.level_same"
	if not _level_change.is_empty():
		key = "modes.level_up" if int(_level_change["to"]) > int(_level_change["from"]) else "modes.level_down"
	controls.visible = false
	var level_text := GameData.text(key) % level_name
	for id in new_trophies:
		level_text += "\n" + GameData.text("trophies.new") % GameData.text("trophies.items.%s.name" % id)
	if not daily_result.is_empty():
		var needed := int(PlayerLook.rewards()["daily_stars_to_count"])
		var line := GameData.text("daily.done") % int(daily_result["streak"])
		if int(daily_result["stars_today"]) < needed:
			line = GameData.text("daily.try_again") % needed
		level_text = line + "\n" + level_text
	if not new_trophies.is_empty():
		_audio_play("reward")
	new_trophies.clear()
	panel.show_done(GameData.text("modes.done_title"), total, session.count() * 3, level_text)


func _on_panel_action(action: String) -> void:
	match action:
		"watch", "solution":
			var r := session.last_result()
			start_replay(action, r["record"], r["clip"])
		"again":
			if session.phase == "done":
				_restart_series()
			else:
				session.retry()
		"next":
			session.next()
		"home":
			_quit()


## The same series again, with new starting positions.
func _restart_series() -> void:
	seed += 1
	_counted.clear()
	_level_change = {}
	var levels := progress.difficulty
	level_index = progress.level_index()
	time_scale = float(levels.level(level_index)["game_speed"])
	session = ExerciseSession.new(mode, option, role, level_index,
		ExerciseSession.ids_for(GameData.read("situations.json"), mode, option, role, seed), seed, levels)
	session.phase_changed.connect(_on_phase)
	session.prepare()


## Challenge: the child touched the screen. With the ball, a touch near a
## teammate means him; otherwise the spot of grass under the finger.
func _on_point_chosen(screen_position: Vector2) -> void:
	if session == null or session.phase != "decide":
		return
	var me := manager.human()
	if manager.state.carrier_id == me.id:
		var best: SimPlayer = null
		var best_pixels := GameData.view("tap_pick_pixels") * 1.5
		for mate in manager.state.teammates(me):
			var on_screen := camera.unproject_position(Vector3(mate.pos.x, 0.9, mate.pos.y))
			if on_screen.distance_to(screen_position) < best_pixels:
				best_pixels = on_screen.distance_to(screen_position)
				best = mate
		if best != null:
			session.decide(best.pos)
			return
	var point: Variant = camera.field_point(screen_position)
	if point != null:
		session.decide(point)


func _process_exercise(delta: float) -> void:
	var dt := manager.cfg.t("fixed_dt")
	if session.running():
		if session.phase == "play":
			_read_keyboard()
		_accumulator = minf(_accumulator + delta * session.speed(), 0.25)
		while _accumulator >= dt and session.running() and not bubble.waiting:
			session.step(dt)
			buffer.record(manager.state)
			_collect_actions()
			_accumulator -= dt
	else:
		# Frozen: the shown time catches up with the last step, then the panel.
		_accumulator = minf(_accumulator + delta, animator.view_delay)
		if _waiting != "" and _accumulator >= animator.view_delay - 0.001:
			_show_waiting()
		if session.phase == "decide" and panel.showing == "decide":
			session.tick_decision(delta)
			panel.set_countdown(session.decide_left)
	view_time = buffer.latest_time() - animator.view_delay + _accumulator
	render(delta)


## The shown time jumps (into or out of a replay): start the view afresh.
func _reset_view() -> void:
	_ball_time = -INF
	_in_lineup = false
	ball_node.basis = Basis.IDENTITY
	_effects.reset()
	_local_lead = Vector2.ZERO
	buffer.snapshots.clear()
	buffer.record(manager.state)
	_accumulator = 0.0
	view_time = manager.state.clock - animator.view_delay
	_events_seen = manager.state.events.size()
	for avatar in avatars:
		avatar.clear_actions()
	for p in manager.state.players:
		_last_action_time[p.id] = p.action_time


## Leaving (pause menu, end of a series, a saved moment): a friendly match
## played long enough first shows its statistics.
func _quit() -> void:
	if statistics != null and _entry.is_empty() and statistics.played_seconds >= statistics.t("min_match_seconds") and replay == null:
		_pause_layer.visible = false
		_show_summary(false)
		return
	_leave()


func _leave() -> void:
	get_tree().paused = false
	var audio := AudioManager.find(self)
	if audio != null:
		audio.stop_voice()
	_save_moments()
	quit_requested.emit()


func _club_name(short: String) -> String:
	var club := Championship.club(short)
	return String(club.get("name", short))


func _away_name() -> String:
	return _away_short if not _away_short.is_empty() else GameData.text("away_team")


## The match's statistics, kept once in the history (when long enough), and
## the trophies they earn.
func record_match() -> Dictionary:
	if statistics == null:
		return {}
	if _entry.is_empty():
		var level_id := String(progress.difficulty.level(level_index)["id"])
		_entry = MatchHistory.entry_for(statistics.summary(coach), manager.state, manager.human().team, role, level_id, first_name)
		_entry["opponent"] = _away_name()
		_entry["club"] = _home_short
		if mode == "league":
			_entry["cup"] = option
		# Only a match the child really played himself (not watched on autopilot).
		if statistics.played_seconds >= statistics.t("min_match_seconds"):
			var before := history.load_all()
			var previous := int(before[-1].get("overall", -1)) if not before.is_empty() else -1
			history.add(_entry)
			new_trophies.append_array(trophies.on_match(_entry, previous))
	return _entry


func _show_summary(finished: bool) -> void:
	_save_moments()
	var entry := record_match()
	var lines: Array[String] = []
	if mode == "league":
		if finished:
			lines.append_array(finish_league())
		else:
			lines.append(GameData.text("league.not_counted"))
	if not new_trophies.is_empty():
		_audio_play("reward")
		_effects.celebrate.call_deferred(summary)
		# A few names (the panel is small); the others are in "Ma vitrine".
		var most := int(GameData.view("summary_trophy_names"))
		var names: Array[String] = []
		for id in new_trophies.slice(0, most):
			names.append(GameData.text("trophies.items.%s.name" % id))
		if new_trophies.size() == most + 1:
			lines.append(GameData.text("trophies.new_more_one") % ", ".join(names))
		elif new_trophies.size() > most:
			lines.append(GameData.text("trophies.new_more") % [", ".join(names), new_trophies.size() - most])
		else:
			lines.append(GameData.text("trophies.new") % ", ".join(names))
	summary.open(entry, finished, lines, GameData.text("league.standings") if mode == "league" else "")


# --- Championship ---------------------------------------------------------------

## Simulates the other matches of the round in a thread while the child plays.
func _start_other_matches(jobs: Array) -> void:
	if others_without_thread:
		_others_steps = OtherMatches.new(jobs)
		return
	_others_thread = Thread.new()
	_others_thread.start(Championship.simulate_all.bind(jobs, _others_cancel))


## Full time of a championship match: waits for the other matches, records the
## round (and the end of the season with its trophies). Returns the lines to show.
func finish_league() -> Array[String]:
	if not _league_done.is_empty():
		return _league_done["lines"]
	var others: Array = _others_thread.wait_to_finish() if _others_thread != null else []
	_others_thread = null
	if _others_steps != null:
		others = _others_steps.finish()
		_others_steps = null
	var me := manager.human()
	var players := Championship.player_counts(manager.state, {0: championship.child_id(), 1: opponent_id}, me.id)
	var c := statistics.counts
	players["child"] = {"passes_ok": int(c["passes_ok"]), "wins": int(c["interceptions"]) + int(c["recoveries"]) + int(c["tackles"])}
	var tactical: Dictionary = record_match().get("tactical", {})
	var round_number := int(championship.season(option)["round"]) + 1
	var score := [int(manager.state.score[0]), int(manager.state.score[1])]
	var info := championship.record_round(option, score, players, tactical, others)
	var ranks := GameData.texts("league.ranks")
	var result := "win" if score[0] > score[1] else ("draw" if score[0] == score[1] else "loss")
	var s := championship.season(option)
	var rank := championship.rank_of(s, championship.child_id())
	var first := GameData.text("league.summary_round") % [round_number,
		GameData.text("league.results.%s" % result) % [score[0], score[1]]]
	if bool(info["season_done"]):
		first += "  ·  " + GameData.text("league.finished_short") % ranks[rank - 1]
		new_trophies.append_array(trophies.on_season(option, rank, info["titles"]))
	else:
		first += "  ·  " + GameData.text("league.summary_rank") % ranks[rank - 1]
	# The other results of the round are on the table screen ("Classement").
	var lines: Array[String] = [first]
	_league_done = {"lines": lines, "info": info}
	return lines


func _exit_tree() -> void:
	if _mobile_render != null:
		get_viewport().scaling_3d_scale = _native_scale
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
		_mobile_render = null
	if is_instance_valid(bubble) and bubble.waiting:
		get_tree().paused = false
	if _others_thread != null:
		_others_cancel["stop"] = true
		_others_thread.wait_to_finish()
		_others_thread = null


## Keeps the important mistakes of this match for "Revoir mes erreurs".
func _save_moments() -> void:
	if mode != "match" or _moments_saved:
		return
	_moments_saved = true
	var clips := MomentStore.from_records(coach.records, coach.texts, first_name, role)
	for clip: Dictionary in clips:
		clip["club"] = _home_short
		clip["opponent"] = _away_short
	moments.add(clips)


# --- Frame update -----------------------------------------------------------

func _process(delta: float) -> void:
	if bubble.waiting:
		return
	if _mobile_render != null and not get_tree().paused:
		var viewport := get_viewport()
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
		if _mobile_render.sample(delta, gpu_ms):
			viewport.scaling_3d_scale = _native_scale * _mobile_render.scale()
	if _others_steps != null and not get_tree().paused:
		# A little ahead of the child's clock, a few steps at a time.
		_others_steps.advance_to(manager.state.clock + 30.0, int(GameData.view("other_matches_steps")))
	if replay != null:
		_process_replay(delta)
		return
	if session != null:
		_process_exercise(delta)
		return
	if not _goal_replay.is_empty() and view_time >= float(_goal_replay.at):
		if card.visible or manager.state.finished:
			_goal_replay = {}
		else:
			_start_goal_replay()
			return
	_read_keyboard()
	var dt := manager.cfg.t("fixed_dt")
	_accumulator = minf(_accumulator + delta * time_scale * lerpf(1.0, 0.54, _effects.goal_focus(view_time)), 0.25)
	while _accumulator >= dt:
		recorder.before_step(manager)
		manager.step(dt)
		coach.step(dt)
		recorder.attach_clips(coach.records, manager.state.clock)
		if statistics != null:
			statistics.watch(manager, coach)
		buffer.record(manager.state)
		_collect_actions()
		_accumulator -= dt
		if get_tree().paused:
			_accumulator = 0.0
			break
	# Show the past by view_delay, plus the part of a step already elapsed.
	view_time = buffer.latest_time() - animator.view_delay + _accumulator
	render(delta)
	if _summary_in >= 0.0:
		_summary_in -= delta
		if _summary_in < 0.0:
			_show_summary(true)


func _process_replay(delta: float) -> void:
	if replay.mode == "play":
		_read_keyboard()
	var dt := manager.cfg.t("fixed_dt")
	_accumulator = minf(_accumulator + delta * replay.speed(), 0.25)
	while _accumulator >= dt and not replay.finished() and not bubble.waiting:
		replay.step(dt)
		buffer.record(manager.state)
		_collect_actions()
		_accumulator -= dt
	if replay.finished():
		# No more steps: let the shown time catch up with the last one.
		_accumulator = minf(_accumulator, animator.view_delay)
	view_time = buffer.latest_time() - animator.view_delay + _accumulator
	render(delta * replay.speed())
	var screen := get_viewport().get_visible_rect().size
	_replay_label.size = Vector2(screen.x, 44)
	_replay_label.position = Vector2(0, 40)
	_skip_button.position = Vector2(screen.x - _skip_button.size.x - 14, 10)
	# The end is shown on screen (view_delay behind the simulation) before leaving.
	if replay.finished() and _accumulator >= animator.view_delay - 0.001:
		_end_replay()


## Draws the state seen at view_time (public so tests and captures can call it).
# Integrate the visible displacement, including dribble touches and replay speed.
static func rolled_basis(previous: Basis, start: Vector3, end: Vector3) -> Basis:
	var travel := Vector3(end.x - start.x, 0.0, end.z - start.z)
	var distance := travel.length()
	if distance < 0.00001 or distance > 2.0:
		return previous
	var radius := GameData.view("ball_radius")
	var airborne := smoothstep(radius, radius + 0.12, minf(start.y, end.y))
	var angle := distance / radius * lerpf(1.0, 0.34, airborne)
	return previous.rotated(Vector3.UP.cross(travel) / distance, angle).orthonormalized()


func local_motion(child: SimPlayer, fraction: float) -> Vector2:
	if child.stun > 0.0 or child.dives_until > manager.state.clock or manager._sliding(child):
		return Vector2.ZERO
	if child.has_gloves_on_ball or child.must_pass or manager.controller.move.is_zero_approx():
		return Vector2.ZERO
	var step := child.vel.limit_length(child.max_speed) * fraction
	var predicted := manager.engine.clamp_to_pitch(child.pos + step, -manager.cfg.t("bounds_margin"))
	return predicted - child.pos


func render(delta: float) -> void:
	var view := buffer.sample(view_time)
	if view.is_empty():
		return
	if view.lineup and not _in_lineup:
		camera.setup()
		# The very first kickoff of a match: present the two teams.
		if manager.state.clock < 0.5 and replay == null and session == null and mode != "moment":
			camera.start_intro(GameData.view("intro_seconds"))
			# Smaller letters: big outlined glyphs cost video memory (each one
			# is drawn into the font cache).
			_show_banner(GameData.text("versus") % [_club_name(_home_short), _club_name(_away_name())], view_time,
				int(GameData.view("versus_font_size")))
		_local_lead = Vector2.ZERO
		_ball_time = -INF
		for avatar in avatars:
			avatar.clear_actions()
	_in_lineup = view.lineup
	var positions: PackedVector2Array = view["pos"]
	var facings: PackedVector2Array = view["facing"]
	var velocities: PackedVector2Array = view["vel"]
	var ball: Vector3 = view["ball"]
	# Follow the latest local step, leaving recorded snapshots and replay intact.
	var child := manager.human()
	if child != null and replay == null and not follow_team:
		var id := child.id
		var lead := Vector2.ZERO
		if manager.controller.active and manager.state.in_play() and (int(view["carrier"]) == id) == (manager.state.carrier_id == id):
			# The simulation advances at 30 Hz. Complete the fractional step
			# visually, without writing predicted positions back into a replay.
			var fraction := clampf(_accumulator, 0.0, manager.cfg.t("fixed_dt"))
			var offset := local_motion(child, fraction)
			lead = (child.pos + offset - positions[id]).limit_length(child.max_speed * (animator.view_delay + fraction))
		_local_lead = _local_lead.move_toward(lead, delta * child.max_speed * 2.0)
		positions[id] += _local_lead
		if int(view["carrier"]) == id:
			ball += Vector3(_local_lead.x, 0.0, _local_lead.y)
		if not lead.is_zero_approx():
			velocities[id] = child.vel
			facings[id] = child.facing
	ball.y += GameData.view("ball_radius")
	var nearest := INF
	var displayed := ball
	for avatar in avatars:
		var i := avatar.sim_id
		avatar.update_actions(view_time)
		var watch := Vector2(ball.x, ball.z) - positions[i] if view["marking"][i] else Vector2.ZERO
		if view.marking[i] >= 2 and velocities[i].length() > 0.4:
			# Half-open hips: keep running while watching the passer.
			watch = velocities[i].normalized().slerp(watch.normalized(), 0.38)
		avatar.show_motion(positions[i], facings[i], velocities[i], watch)
		avatar.animate(ball, view.marking[i] == 1, view.hands == i, view.marking[i] == 3, view.impacts[i], view.leans[i])
		if view.hands == i:
			displayed = avatar.gloves()
		elif view.hands == -1 and avatar._keeper:
			displayed = avatar.save_contact(displayed)
		_shadows.set_instance_transform(i, Transform3D(Basis.IDENTITY, avatar.position + Vector3.UP * 0.012))
		if view.hands == -1 and avatar.gesture.get("won", false):
			var tackle_age := absf(view_time - float(avatar.gesture["contact_at"]))
			if tackle_age < nearest:
				nearest = tackle_age
				displayed = avatar.tackle_contact(ball)
		if view.hands == -1 and not avatar.gesture.is_empty() and avatar.gesture["variant"] != "":
			var age := absf(view_time - float(avatar.gesture["contact_at"]))
			if age < nearest:
				nearest = age
				displayed = avatar.touch_ball(ball)
	displayed = _effects.display(displayed, view_time, delta)
	_ball_sounds(ball, delta)
	var elapsed := view_time - _ball_time
	if elapsed > 0.0 and elapsed < 0.2:
		ball_node.basis = rolled_basis(ball_node.basis, ball_node.position, displayed)
	_ball_time = view_time
	ball_node.position = displayed
	var shadow := Vector3(displayed.x, 0.013, displayed.z)
	_shadows.set_instance_transform(avatars.size(), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.37), shadow))
	var me := manager.human()
	var human_pos := positions[me.id] if me != null else Vector2.ZERO
	ring.position = Vector3(human_pos.x, 0.03, human_pos.y)
	_play_sounds(velocities[me.id] if me != null else Vector2.ZERO, delta)
	marker.follow(human_pos, delta)
	name_label.position = Vector3(human_pos.x, 2.1, human_pos.y)
	if replay != null and replay.mode == "goal" and not _goal_replay.is_empty():
		camera.replay_view(displayed, float(_goal_replay.side), delta, manager.cfg)
	elif close_up_id >= 0:
		var subject := positions[close_up_id]
		name_label.visible = false
		camera.position = Vector3(subject.x + 1.5, 2.2, subject.y + 4.5)
		camera.look_at(Vector3(subject.x, 0.8, subject.y), Vector3.UP)
	else:
		# During a correction the camera keeps the child AND the right place in view.
		var focus := human_pos.lerp(marker.ideal(), 0.5) if marker.is_showing() else human_pos
		var zoom := 0.0
		if me != null:
			var gesture := avatars[me.id].gesture
			if gesture.has("move") or gesture.get("action", "") == "shot":
				zoom = GameData.view("duel_zoom" if gesture.has("move") else "shot_zoom")
		camera.follow(Vector2(displayed.x, displayed.z), focus, delta, human_pos, _effects.goal_focus(view_time), zoom)
	_update_hud()


## Plays the sounds of the events the view has reached, and the child's steps.
func _play_sounds(child_velocity: Vector2, delta: float) -> void:
	var audio := AudioManager.find(self)
	if audio == null:
		_sound_queue.clear()
		return
	while not _sound_queue.is_empty() and float(_sound_queue[0].get("t", 0.0)) <= view_time:
		audio.play_event(_sound_queue.pop_front())
	if _sound_queue.size() > 64:
		_sound_queue = _sound_queue.slice(_sound_queue.size() - 64)
	if child_velocity.length() >= float(audio.tuning["step_speed"]) and not get_tree().paused:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = float(audio.tuning["step_interval"])
			# Left foot, right foot: two slightly different studs on the grass.
			_step_left = not _step_left
			audio.play("step", 0.0, 0.94 if _step_left else 1.06)
	else:
		_step_timer = 0.0


func _gesture(p: SimPlayer) -> Dictionary:
	var s := manager.state
	var dt := manager.cfg.t("fixed_dt")
	if p.action in ["stumble", "fall", "hurdle", "dribble"]:
		return _reaction_plan(p)
	var before := buffer.sample(p.action_time - dt)
	var start: Vector3 = before["ball"]
	var previous: Vector2 = before["facing"][p.id]
	var from: Vector2 = before["pos"][p.id]
	var kick := p.action in ["pass", "shot"]
	var dir := s.ball.vel.normalized() if kick else (Vector2(start.x, start.z) - from).normalized()
	if dir.is_zero_approx() or not (kick or p.action in ["control", "tackle"]):
		dir = p.facing
	var target: Vector2 = s.pending_pass.get("point", s.opp_goal(p.team))
	var space := int(s.pending_pass.get("target_id", 0)) == -1
	var variant := ActionAnimator.choose(p.action, from.distance_to(target), previous.dot(dir), p.vel.length(), space)
	if p.action == "shot":
		variant = ActionAnimator.shot_style(from.distance_to(target), p.vel.length(), dir)
	if variant == "receive" and not s.events.is_empty():
		for i in range(s.events.size() - 1, -1, -1):
			var e := s.events[i]
			if float(e["t"]) < s.clock - dt * 0.5:
				break
			if e["type"] == "interception" and e["player"] == p.id:
				variant = "intercept"
	var foot := ActionAnimator.kicking_foot(dir, Vector2(start.x, start.z) - from)
	var challenge := p.action in ["tackle", "beaten"]
	var facing := previous.slerp(dir, 0.5).normalized() if challenge and not previous.is_zero_approx() else dir
	if challenge:
		# Half turned to the ball, reach with the leg on the ball's side of that body.
		foot = ActionAnimator.kicking_foot(facing, Vector2(start.x, start.z) - from)
	var plan := animator.plan("tackle" if challenge else p.action, p.action_time, variant, foot)
	plan["facing"] = facing
	plan["velocity"] = p.vel
	if challenge:
		plan["won"] = _won_tackle(p)
	if p.action == "slide":
		plan.start = p.action_time
		plan.contact_at = p.action_time + 0.18
		plan.duration = manager.cfg.t("slide_duration")
		plan.full_duration = plan.duration
		plan.skip = 0.0
		plan.facing = p.slide_dir
		plan.drive = manager.cfg.t("slide_drive")
		plan.foot = ActionAnimator.kicking_foot(p.slide_dir, Vector2(start.x, start.z) - from)
		plan.won = false
	if p.action == "save":
		plan.catch_height = clampf(start.y + GameData.view("ball_radius"), 0.12, 1.65)
		plan.facing = Vector2(s.attack_sign(p.team), 0.0)
	if p.action == "dive":
		plan.start = p.action_time
		plan.contact_at = p.action_time + p.save_lead
		plan.duration = manager.cfg.t("keeper_recovery")
		plan.full_duration = plan.duration
		plan.skip = 0.0
		plan.facing = Vector2(s.attack_sign(p.team), 0)
		plan.side = -p.skill_side * s.attack_sign(p.team)
		plan.high = clampf(p.save_height / 1.65, 0.0, 1.0)
		plan.lateral = clampf(absf(p.save_target.y - p.pos.y) / 0.95, 0.0, 1.0)
	if p.action == "roll_out":
		plan.facing = s.ball.vel.normalized()
	if plan.has("move"):
		plan["side"] = p.skill_side
		plan["facing"] = Vector2.ZERO
	if variant.is_empty():
		return plan
	var radius := GameData.view("ball_radius")
	var style: Dictionary = GameData.read("view_tuning.json")["strike_variants"][variant]
	var scale_y := avatars[p.id].rig.skeleton.global_basis.y.length()
	var first_time := p.action == "shot" and bool(s.pending_shot.get("first_time", false))
	plan["first_time"] = first_time
	plan["strike_height"] = s.ball.height / scale_y if first_time else 0.0
	var rest := avatars[p.id].strike_point(p.pos, dir, foot, style, plan.strike_height)
	plan["rest"] = Vector3(rest.x, radius + (s.ball.height if first_time else 0.0), rest.y)
	plan["at_impact"] = Vector3(s.ball.pos.x, radius + s.ball.height, s.ball.pos.y)
	# A reception may reposition the ball and reset its height. Sample
	# the last free-flight interval before that correction.
	if first_time or p.action == "control":
		var prior: Vector3 = buffer.sample(p.action_time - 2.0 * dt).ball
		plan["incoming"] = (start - prior) / dt
	plan["ball_velocity"] = Vector3(s.ball.vel.x, s.ball.vz, s.ball.vel.y)
	plan["aim"] = Vector3(target.x, 0.0, target.y) if kick else start
	return plan


## A tackle won by `p` on this step (the event is logged with the action).
func _won_tackle(p: SimPlayer) -> bool:
	var s := manager.state
	for i in range(s.events.size() - 1, -1, -1):
		var e := s.events[i]
		if float(e["t"]) < s.clock - 0.001:
			break
		if e["type"] == "tackle_won" and int(e["player"]) == p.id:
			return true
	return false


## Layered reactions to contacts. Falls replace the body pose (idle base),
## stumbles and hurdles play over the running cycle.
func _reaction_plan(p: SimPlayer) -> Dictionary:
	var cfg := manager.cfg
	var duels: Dictionary = cfg.tuning.duels
	var plan := {"action": p.action, "state": "react_hit", "clip": "idle", "variant": "", "foot": "right",
		"start": p.action_time, "contact_at": p.action_time, "skip": 0.0, "dir": p.reaction_dir}
	match p.action:
		"fall":
			# Let the running clip hand over to the procedural fall.
			plan.contact_at = p.action_time + GameData.view("blend_seconds")
			plan.ground = float(duels.fall_ground)
			plan.duration = float(duels.fall_ground) + float(duels.fall_rise) + GameData.view("fall_extra_seconds")
			plan.facing = p.facing
		"stumble":
			plan.overlay = true
			plan.duration = GameData.view("stumble_seconds")
			plan.severity = clampf(0.55 + p.balance_loss * 0.6, 0.55, 1.0)
		"hurdle":
			plan.overlay = true
			plan.duration = float(duels.evade_seconds) + GameData.view("hurdle_extra_seconds")
			plan.side = p.skill_side
		"dribble":
			# The boot meets the ball at the simulated touch.
			plan.overlay = true
			plan.foot = "right" if p.touch_foot > 0.0 else "left"
			plan.start = p.action_time - GameData.view("touch_lead")
			plan.duration = GameData.view("touch_lead") + GameData.view("touch_follow")
	plan.full_duration = plan.duration
	return plan


func _collect_actions() -> void:
	var state := manager.state
	for p in state.players:
		if p.impact_at == state.clock:
			avatars[p.id].prepare_contact(p.impact_at, p.impact)
		if p.slide_ball_at == state.clock:
			avatars[p.id].register_contact(p.slide_ball_at)
		if p.action_time != _last_action_time[p.id]:
			_last_action_time[p.id] = p.action_time
			if ActionAnimator.has_clip(p.action):
				var plan := _gesture(p)
				avatars[p.id].queue_action(plan)
	while _events_seen < state.events.size():
		var e: Dictionary = state.events[_events_seen]
		_events_seen += 1
		_sound_queue.append(e)
		if replay == null:
			var me := manager.human()
			for c in calls.react(e, state, me.id if me != null else -1):
				_queue_sound(c)
		_effects.record(e, state)
		if e["type"] == "save":
			avatars[int(e.player)].register_save(state.clock, e.get("parried", false))
		elif e["type"] == "goal":
			var scorers: int = e["team"]
			for p in state.players:
				var kind := "celebrate" if p.team == scorers else "dejected"
				var plan := animator.plan(kind, float(e["t"]) + 0.3)
				avatars[p.id].queue_action(plan)
			_show_banner(GameData.text("goal"), float(e["t"]) + animator.view_delay)
			if replay == null and session == null and mode != "moment" and not state.finished:
				_goal_replay = {"at": float(e["t"]) + coach.cfg.t("goal_replay_delay"), "t": float(e["t"]),
					"side": float(state.attack_sign(scorers)), "kind": "goal"}
		elif e["type"] == "woodwork":
			# A shot on the post or the bar: a nice moment, shown again too
			# (a goal that follows replaces it).
			if replay == null and session == null and mode != "moment" and not state.finished:
				_goal_replay = {"at": float(e["t"]) + coach.cfg.t("goal_replay_delay"), "t": float(e["t"]),
					"side": signf(float(e.get("x", 1.0))), "kind": "woodwork"}
		elif e["type"] == "foul":
			_show_banner(GameData.text("foul"), float(e["t"]) + animator.view_delay)
		elif e["type"] == "half_time":
			_show_banner(GameData.text("half_time"), float(e["t"]))
		elif e["type"] == "full_time":
			_show_banner(GameData.text("full_time"), float(e["t"]))
			if replay == null:
				_save_moments()
				if statistics != null and (mode == "league" or statistics.played_seconds >= statistics.t("min_match_seconds")):
					_summary_in = GameData.view("summary_delay")


## The ball landing after a lob (a thud, louder when it falls faster) and the
## crowd ambience that rises near the goals and on chances.
func _ball_sounds(ball: Vector3, delta: float) -> void:
	var audio := AudioManager.find(self)
	if audio == null or delta <= 0.0:
		_ball_prev = ball
		return
	var radius := GameData.view("ball_radius")
	var vy := (ball.y - _ball_prev.y) / delta
	if absf(vy) > 25.0 or ball.distance_to(_ball_prev) > 3.0:
		_ball_fall = 0.0  # moved for a restart, not a flight
	elif vy < -0.5:
		_ball_fall = maxf(_ball_fall, -vy)
	elif ball.y < radius + 0.12:
		if _ball_fall > 2.0:
			audio.play("bounce", float(audio.tuning["bounce_db"]) + clampf(_ball_fall - 4.0, -4.0, 6.0))
		_ball_fall = 0.0
	_ball_prev = ball
	var danger := smoothstep(0.55, 0.95, absf(ball.x) / manager.cfg.half_length)
	audio.ambience_level(maxf(danger * 0.6, _effects.crowd_excitement(view_time)), delta)


## Puts a sound in the time-ordered queue (a call may be a little later).
func _queue_sound(sound: Dictionary) -> void:
	var at := _sound_queue.size()
	while at > 0 and float(_sound_queue[at - 1].get("t", 0.0)) > float(sound["t"]):
		at -= 1
	_sound_queue.insert(at, sound)


func _show_banner(text: String, at: float, size: int = 64) -> void:
	_banner.text = text
	_banner.add_theme_font_size_override("font_size", size)
	_banner_until = at + 2.0
	_banner.set_meta("from", at)


func _update_hud() -> void:
	var state := manager.state
	var minutes := int(state.clock) / 60
	var seconds := int(state.clock) % 60
	_score_label.text = "%s  %d - %d  %s     %02d:%02d" % [_home_short, state.score[0], state.score[1],
		_away_name(), minutes, seconds]
	if session != null:
		_score_label.text = GameData.text("modes.situation_of") % [mini(session.index + 1, session.count()), session.count()]
	_score_label.reset_size()
	_score_label.position.x = (get_viewport().get_visible_rect().size.x - _score_label.size.x) * 0.5
	var from := float(_banner.get_meta("from", -10.0))
	_banner.visible = view_time >= from and view_time < _banner_until
	if _banner.visible:
		var screen := get_viewport().get_visible_rect().size
		_banner.size = Vector2(screen.x, 90)
		_banner.position = Vector2(0, screen.y * 0.3)
	var me := manager.human()
	if me != null:
		var has_ball := state.carrier_id == me.id
		var c := state.carrier()
		var can_tackle := manager.can_challenge(me)
		var skill := ""
		if has_ball and not me.must_pass and manager.controller.recovery <= 0.0 and manager.nearest_threat(me) != null:
			skill = "feint" if manager.controller.move.length() >= manager.cfg.t("run_threshold") else "shield"
		var call_available := c != null and not has_ball and c.team == me.team and manager.engine.guides_pass(me)
		controls.show_buttons(has_ball, can_tackle, skill, call_available, me.has_gloves_on_ball, manager.can_finish_pass(me), manager.can_slide(me))
		controls.clear_sightlines(camera.unproject_position(ring.position), camera.unproject_position(ball_node.position))


# --- Child input ------------------------------------------------------------

func _read_keyboard() -> void:
	if follow_team:
		_steer_like_the_team()
		return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): move.y += 1.0
	var stick: Vector2 = forced_stick
	if stick == Vector2.ZERO and controls != null:
		stick = controls.stick()
	if stick == Vector2.ZERO:
		stick = pad_direction()
	var screen_move: Vector2 = stick if stick.length() > 0.0 else move.limit_length(1.0)
	if screen_move.length() > 0.0 or manager.controller.active:
		manager.controller.set_move(camera.screen_to_field_direction(screen_move))


func _steer_like_the_team() -> void:
	var me := manager.human()
	manager.controller.active = true
	if manager.state.carrier_id != me.id:
		var aim := manager.ai.target_for(me, manager.brains[me.team], me.target)
		var gap: Vector2 = aim.get("point", me.pos) - me.pos
		manager.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
	else:
		# With the ball: carry it towards the other goal (not on towards his
		# defensive spot, which once took the ball into his own net).
		manager.controller.set_move((manager.state.opp_goal(me.team) - me.pos).normalized())
	if manager.state.carrier_id == me.id and manager.state.clock - me.action_time > 0.7:
		var best := -INF
		var target: Variant = null
		for o in manager.ai.score_options(me):
			if String(o["kind"]) == "pass" and float(o["value"]) > best:
				best = float(o["value"])
				target = manager.state.player(int(o["to"])).pos
		if target != null:
			manager.controller.request_pass(target)


static func pad_direction() -> Vector2:
	for device in Input.get_connected_joypads():
		var raw := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		var direction := filter_pad(raw)
		if not direction.is_zero_approx():
			return direction
	return Vector2.ZERO


static func filter_pad(raw: Vector2) -> Vector2:
	var dead := GameData.view("joystick_dead_zone")
	return raw.normalized() * clampf((raw.length() - dead) / (1.0 - dead), 0.0, 1.0)


func pad_playing() -> bool:
	if get_tree().paused or card.visible or summary.visible:
		return false
	if replay != null:
		return replay.mode == "play"
	return session == null or session.phase == "play"


func pad_action(key: int) -> void:
	match key:
		JOY_BUTTON_A: _on_pass_pressed()
		JOY_BUTTON_X: manager.controller.request_shot()
		JOY_BUTTON_B: manager.controller.request_tackle()
		JOY_BUTTON_Y: manager.controller.request_slide()
		JOY_BUTTON_START: _set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if replay != null and replay.mode != "play":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: manager.controller.request_shot()
			KEY_E: manager.controller.request_tackle()
			KEY_G: manager.controller.request_slide()
			KEY_F: _on_pass_pressed()
			KEY_ESCAPE: _set_paused(not get_tree().paused)


## A tap on a teammate passes to him; a tap on empty grass passes into space.
func _on_pitch_tapped(screen_position: Vector2) -> void:
	var me := manager.human()
	if me == null or manager.state.carrier_id != me.id:
		return
	var best: SimPlayer = null
	var best_pixels := GameData.view("tap_pick_pixels")
	for mate in manager.state.teammates(me):
		var on_screen := camera.unproject_position(Vector3(mate.pos.x, 0.9, mate.pos.y))
		var pixels := on_screen.distance_to(screen_position)
		if pixels < best_pixels:
			best_pixels = pixels
			best = mate
	if best != null:
		manager.controller.request_pass(best.pos)
		return
	var point: Variant = camera.field_point(screen_position)
	if point != null:
		manager.controller.request_pass(point)


## PASSE button: to the teammate best placed in the running direction.
func _on_pass_pressed() -> void:
	var me := manager.human()
	if me == null:
		return
	if manager.state.carrier_id != me.id:
		manager.controller.ask_for_ball()
		return
	var direction := manager.controller.move if manager.controller.move.length() > 0.2 else me.facing
	var best: SimPlayer = null
	var best_score := -INF
	for mate in manager.state.teammates(me):
		var to_mate := mate.pos - me.pos
		var aligned := direction.normalized().dot(to_mate.normalized())
		var open := manager.engine.lane_safety(me.pos, mate.pos, me.team, manager.engine.pass_speed_for(to_mate.length()))
		var score := aligned + open * 1.5 - (0.6 if mate.is_keeper else 0.0)
		if score > best_score:
			best_score = score
			best = mate
	if best != null:
		manager.controller.request_pass(best.pos)
