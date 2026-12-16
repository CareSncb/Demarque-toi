extends Node
## Root of the game: shows the portrait screens (home, "Mes progrès", "Ma vitrine",
## the championship), switches to landscape for
## the match, and back. Capture mode for QA evidence:
##   -- --screen=home|progress|showcase|championship|pin|parent|match --capture=<png> [--seconds=<n>] [--role=FWD] [--seed=<n>]
##   [--tab=report|maps|errors|matches|code --open=<n> --scroll=<px>] (parent, no PIN asked: that tab;
##      open its n-th error or match; --replay3d=1: its 3D replay) ; [--pin_try=<code> --tries=<n>] (pin: type it n times)
##      [--joystick=x,y] (match: hold this joystick vector, screen space)
##      [--until=<event> --pattern=<kind> --after=<s> --close_up=1] (stop at a sim event, film its player)
##      [--record_audio=<wav>] (keep the game's sound until the capture)
##      [--screen=player --look=hair:curly,hair_color:#c4472b,skin:2,accessory:headband --rewards=<trophies>,<days>]
##      [--until=goal --in_replay=<s>] (stop inside the goal's slow-motion replay, <s> before the goal)
##      [--pause=1] (open the pause menu)
##      [--until_coach=hint|explain|praise|card --still=1 --after=<s>] (stop when the coach shows it)
##      [--replay=watch|solution|play --replay_at=<s>] (after --until_coach=card: replay its moment)
##      [--keep_moments=1] (after --until_coach: keep the match's mistakes for "Revoir mes erreurs")
##   [--panel=learn|train|moments] (home: open that list)
##   [--follow=1] (match: the child's player does what the team needs) [--leave=1] (then leave: statistics)
##   [--cup=bronze --play_rounds=<n>] (championship: start a season of that cup and play n rounds,
##      every match simulated, the child's team on autopilot) ; --mode=league --option=<cup>: its next match
##   [--mode=learn|train|challenge|moment --option=<lesson|theme|index>] (match: that mode)
##      [--exercise=intro|play|decide|outcome|result|done --index=<n> --answer=ideal|far|late]
##      (stop at that panel of situation n; challenges answer as told)
## Performance: -- --screen=match --measure=<seconds> (add --disable-vsync before --)

const MATCH_SCENE := preload("res://src/view/match_screen.tscn")

var _screen: Node
var _args: Dictionary = {}
## The child's name and position, kept between the championship screens.
var _child_name := ""
var _child_role := "LEFT"


func _ready() -> void:
	_args = _user_args()
	var pad := preload("res://src/view/pad_navigation.gd").new()
	add_child(pad)
	pad.screen = func() -> Node: return _screen
	add_child(preload("res://src/ui/rotate_hint.gd").new())
	var profile := SaveSystem.new().load_profile()
	_child_name = String(profile.get("first_name", ""))
	_child_role = String(profile.get("role", "LEFT"))
	if _args.has("play_rounds"):
		_simulate_rounds(String(_args.get("cup", "bronze")), int(_args["play_rounds"]))
	if String(_args.get("screen", "home")) == "progress":
		_show_progress()
	elif String(_args.get("screen", "home")) == "showcase":
		_show_showcase()
	elif String(_args.get("screen", "home")) == "player":
		_show_player()
	elif String(_args.get("screen", "home")) == "pin":
		_show_pin()
	elif String(_args.get("screen", "home")) == "parent":
		_show_parent(String(_args.get("tab", "report")))
		var parent := _screen as ParentScreen
		if _args.has("open") and int(_args["open"]) < parent.list_buttons.size():
			parent.list_buttons[int(_args["open"])].pressed.emit()
			# --replay3d=1: then press "Revoir en 3D".
			if _args.has("replay3d") and parent.replay_button != null:
				parent.replay_button.pressed.emit()
	elif String(_args.get("screen", "home")) == "championship":
		_show_championship(String(_args.get("cup", "")))
	elif String(_args.get("screen", "home")) == "match":
		_start_mode(String(_args.get("name", "Léa")), String(_args.get("role", "LEFT")),
			String(_args.get("mode", "match")), String(_args.get("option", "")))
	else:
		_show_home()
	if _args.has("record_audio"):
		_record_audio_start()
	if _args.has("capture"):
		_capture.call_deferred()
	elif _args.has("measure"):
		_measure.call_deferred(float(_args["measure"]))


func _user_args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var parts := arg.substr(2).split("=", true, 1)
			out[parts[0]] = parts[1]
	return out


func _show_home() -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var home := HomeScreen.new()
	add_child(home)
	home.play_requested.connect(_start_match)
	home.mode_requested.connect(_start_mode)
	home.progress_requested.connect(_show_progress)
	home.showcase_requested.connect(_show_showcase)
	home.player_requested.connect(_show_player)
	home.parent_requested.connect(_show_pin)
	home.championship_requested.connect(func(first_name: String, role: String) -> void:
		_child_name = first_name
		_child_role = role
		_show_championship(""))
	_screen = home
	if _args.has("panel"):
		home.open_list(String(_args["panel"]))


func _show_progress() -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var progress := ProgressScreen.new()
	add_child(progress)
	progress.back_pressed.connect(_show_home)
	_screen = progress


## "Mon joueur": the child dresses his player.
func _show_player() -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var screen := PlayerScreen.new()
	if _args.has("look"):
		# Captures: --look=hair:curly,skin:2 on a separate profile (and
		# --rewards=<trophies>,<daily days> to open the locked ones).
		screen.save.path = "user://capture_look_profile.json"
		screen.trophies.path = "user://capture_look_trophies.json"
		var profile := screen.save.load_profile()
		profile.erase("look")
		if _args.has("rewards"):
			var parts := String(_args["rewards"]).split(",")
			var days := {}
			for i in int(parts[1]):
				days["2026-01-%02d" % (i + 1)] = 9
			profile["daily"] = {"done": int(parts[1]), "days": days}
			var earned := {}
			for i in int(parts[0]):
				earned["capture_%d" % i] = {"count": 1}
			SaveSystem.write_json(screen.trophies.path, {"earned": earned})
		screen.save.save_profile(profile)
	add_child(screen)
	if _args.has("look"):
		for pair: String in String(_args["look"]).split(","):
			var kv := pair.split(":")
			screen.choose(kv[0], int(kv[1]) if kv[0] == "skin" else kv[1])
	screen.back_pressed.connect(_show_home)
	_screen = screen


func _show_showcase() -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var showcase := ShowcaseScreen.new()
	add_child(showcase)
	showcase.back_pressed.connect(_show_home)
	_screen = showcase


## The PIN in front of the parent area.
func _show_pin() -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var pin := PinScreen.new()
	add_child(pin)
	pin.back_pressed.connect(_show_home)
	pin.unlocked.connect(_show_parent.bind("report"))
	_screen = pin


## The parent / coach area (only after the PIN, or back from one of its replays).
func _show_parent(tab: String) -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var parent := ParentScreen.new()
	add_child(parent)
	parent.show_tab(tab)
	parent.back_pressed.connect(_show_home)
	parent.moment_requested.connect(_replay_for_parent)
	_screen = parent


## A kept mistake replayed in 3D from the parent area, then back to its errors.
func _replay_for_parent(index: int) -> void:
	_start_mode(_child_name, _child_role, "moment", str(index))
	var match_screen := _screen as MatchScreen
	for connection: Dictionary in match_screen.quit_requested.get_connections():
		match_screen.quit_requested.disconnect(connection["callable"])
	match_screen.quit_requested.connect(_show_parent.bind("errors"))


func _show_championship(cup_id: String) -> void:
	_clear()
	ScreenOrientation.portrait(get_tree())
	_sound_for(false)
	var screen := ChampionshipScreen.new()
	screen.cup_id = cup_id
	add_child(screen)
	screen.back_pressed.connect(_show_home)
	screen.play_requested.connect(func(cup: String) -> void: _start_mode(_child_name, _child_role, "league", cup))
	_screen = screen


## QA captures only: starts a season of `cup_id` (if none is going on) and plays
## `rounds` rounds, every match simulated to the end (the child's team on
## autopilot, so no tactical score for him).
func _simulate_rounds(cup_id: String, rounds: int) -> void:
	var league := Championship.new()
	var s := league.season(cup_id)
	if s.is_empty() or bool(s["done"]):
		s = league.start_season(cup_id, int(_args.get("seed", "7")))
	for _r in rounds:
		s = league.season(cup_id)
		if bool(s["done"]):
			break
		var opp := league.opponent(s)
		var mine: Dictionary = Championship.simulate_all([{"home": league.child_id(), "away": opp, "seed": league.match_seed(s),
			"cfg": league.sim_config_for(cup_id, league.child_id(), opp)}])[0]
		var others := Championship.simulate_all(league.other_jobs(s))
		var info := league.record_round(cup_id, mine["score"], mine["players"], {}, others)
		print("round ", int(s["round"]), " ", mine["score"], " ", info)


func _start_match(first_name: String, role: String) -> void:
	_start_mode(first_name, role, "match", "")


func _start_mode(first_name: String, role: String, mode: String, option: String) -> void:
	_clear()
	ScreenOrientation.landscape(get_tree())
	_sound_for(true)
	var match_screen: MatchScreen = MATCH_SCENE.instantiate()
	match_screen.configure(first_name, role, int(_args.get("seed", str(Time.get_ticks_usec() % 100000))))
	match_screen.configure_mode(mode, option)
	add_child(match_screen)
	if match_screen.mode == "league":
		match_screen.quit_requested.connect(_show_championship.bind(option))
	else:
		match_screen.quit_requested.connect(_show_home)
	_screen = match_screen


func _clear() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null


## Music for the portrait screens, the pitch for the match.
func _sound_for(is_match: bool) -> void:
	var audio := AudioManager.find(self)
	if audio == null:
		return
	if is_match:
		audio.match_ambience()
	else:
		audio.menu_music()


## Performance check (-- --screen=match --measure=<seconds>): plays the match in
## real time, then prints frame times and the cost of one simulation step.
func _measure(seconds: float) -> void:
	var match_screen := _screen as MatchScreen
	if match_screen == null:
		get_tree().quit()
		return
	var viewport_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	for _i in 30:
		await get_tree().process_frame
	var gpu_total := 0.0
	var cpu_total := 0.0
	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu_total += RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
		cpu_total += RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
	frames.sort()
	var total := 0.0
	for f in frames:
		total += f
	var probe := Time.get_ticks_usec()
	for _i in 60:
		match_screen._process(1.0 / 60.0)
	var screen_ms := (Time.get_ticks_usec() - probe) / 1000.0 / 60.0
	probe = Time.get_ticks_usec()
	for _i in 60:
		for avatar in match_screen.avatars:
			avatar.rig.animation_tree.advance(1.0 / 60.0)
	var anim_ms := (Time.get_ticks_usec() - probe) / 1000.0 / 60.0
	print("measure probes: MatchScreen._process=%.2fms 10 animation trees=%.2fms" % [screen_ms, anim_ms])
	var manager := match_screen.manager
	var steps := 300
	var dt := manager.cfg.t("fixed_dt")
	var sim_start := Time.get_ticks_usec()
	for _i in steps:
		manager.step(dt)
	var step_ms := (Time.get_ticks_usec() - sim_start) / 1000.0 / steps
	print("measure frames=%d avg=%.2fms p95=%.2fms worst=%.2fms fps=%.1f | sim step=%.3fms (budget at 30 Hz: 33.3ms)" % [
		frames.size(), total / frames.size(), frames[int(frames.size() * 0.95)], frames[-1],
		1000.0 * frames.size() / total, step_ms])
	print("measure per frame: render cpu=%.2fms render gpu=%.2fms" % [
		cpu_total / frames.size(), gpu_total / frames.size()])
	print("measure render: draw calls=%d primitives=%d video mem=%.0f MB" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


func _play_until_coach(match_screen: MatchScreen, wanted: String, after: float) -> void:
	var seen := {"hit": false}
	var coach := match_screen.coach
	match wanted:
		"hint":
			coach.hint_changed.connect(func(h: Dictionary) -> void:
				if not h.is_empty(): seen["hit"] = true)
		"card":
			coach.card_requested.connect(func(_c: Dictionary) -> void: seen["hit"] = true)
		_:
			coach.message.connect(func(_text: String, _level: int, kind: String) -> void:
				if kind == wanted: seen["hit"] = true)
	if _args.has("still"):
		match_screen.manager.controller.active = true
		match_screen.manager.controller.assist_idle = false
	var dt := match_screen.manager.cfg.t("fixed_dt")
	var hit_at := -1.0
	for i in int(600.0 / dt):
		if hit_at < 0.0 and seen["hit"]:
			hit_at = match_screen.manager.state.clock
			print("coach ", wanted, " at ", hit_at)
			if wanted == "card":
				break
		if hit_at >= 0.0:
			# Last moments in real time so the circle and the message fade in.
			await get_tree().process_frame
			if match_screen.manager.state.clock >= hit_at + after:
				break
			continue
		match_screen._process(dt)
		if i % 30 == 0:
			await get_tree().process_frame


func _play_replay(match_screen: MatchScreen, mode: String, at: float) -> void:
	match_screen.start_replay(mode)
	for i in 3000:
		var session := match_screen.replay
		if session == null:
			print("replay over, card: ", match_screen.card.result_text())
			return
		if at >= 0.0 and session.manager.state.clock >= session.t_from + at:
			print("replay ", mode, " at ", session.manager.state.clock)
			get_tree().paused = true
			return
		match_screen._process(1.0 / 30.0)
		if i % 10 == 0:
			await get_tree().process_frame


## Exercise captures: goes through the series (pressing the buttons a child
## would press) until panel `wanted` of situation `index` is on screen. A
## challenge is answered at the best place ("ideal"), a poor one ("far") or
## not at all ("late"). For "play" and "outcome", stops `after` seconds in.
func _play_exercise(match_screen: MatchScreen, wanted: String, index: int, answer: String, after: float) -> void:
	var session := match_screen.session
	var panel := match_screen.panel
	var started_at := -1.0
	for i in 20000:
		var here := session.index == index
		if here and wanted == panel.showing and wanted in ["intro", "decide", "result", "done"]:
			break
		if panel.showing == "done" and wanted == "done":
			break
		if here and wanted in ["play", "outcome"] and session.phase == wanted:
			if started_at < 0.0:
				started_at = session.manager.state.clock
			elif session.manager.state.clock >= started_at + after:
				get_tree().paused = true
				break
		match panel.showing:
			"intro":
				panel.start_pressed.emit()
			"decide":
				var child := session.manager.human()
				if answer == "far":
					var ideal: Vector2 = session.coach.positions.assess(child)["ideal"]
					session.decide(Vector2(-ideal.x, -ideal.y))
				elif answer == "late":
					session.tick_decision(1.0)
				elif session.manager.state.carrier_id == child.id:
					var best := -INF
					var target := child.pos
					for o in session.manager.ai.score_options(child):
						if String(o["kind"]) == "pass" and float(o["value"]) > best:
							best = float(o["value"])
							target = session.manager.state.player(int(o["to"])).pos
					session.decide(target)
				else:
					session.decide(session.coach.positions.assess(child)["ideal"])
			"result":
				panel.action_pressed.emit("next")
		if session.phase == "play":
			# The child of the capture does what the team needs (the team AI plays him).
			session.manager.controller.active = false
		match_screen._process(1.0 / 30.0)
		if i % 6 == 0:
			await get_tree().process_frame
	print("exercise ", wanted, " situation ", session.index, " phase ", session.phase, " stars ", session.total_stars())


## Plays `seconds` of simulated time (match), waits for the frame, saves a PNG.
func _capture() -> void:
	var seconds := float(_args.get("seconds", "0"))
	var match_screen := _screen as MatchScreen
	if match_screen != null and _args.has("joystick"):
		var parts := String(_args["joystick"]).split(",")
		var stick := Vector2(float(parts[0]), float(parts[1]))
		match_screen.forced_stick = stick
	if match_screen != null and _args.has("follow"):
		match_screen.follow_team = true
	if match_screen != null and seconds > 0.0:
		var dt := match_screen.manager.cfg.t("fixed_dt")
		var steps := int(seconds / dt)
		for i in steps:
			match_screen._process(dt)
			if i % 30 == 0:
				await get_tree().process_frame
	# --until=<event type>: play on until that event, then `after` seconds more.
	if match_screen != null and _args.has("until"):
		var wanted := String(_args["until"])
		var after := float(_args.get("after", "0.6"))
		var dt := match_screen.manager.cfg.t("fixed_dt")
		var start := match_screen.manager.state.events.size()
		var found_at := -1.0
		for i in int(300.0 / dt):
			if found_at >= 0.0:
				# Last moments in real time, so animations advance with the view.
				await get_tree().process_frame
				if _args.has("in_replay"):
					# --in_replay=<s>: stop inside the goal replay, <s> before the goal.
					if match_screen.replay != null and match_screen.view_time >= found_at - float(_args.in_replay):
						break
					continue
				if match_screen.view_time >= found_at + after:
					break
				continue
			match_screen._process(dt)
			if found_at < 0.0:
				var events := match_screen.manager.state.events
				for k in range(start, events.size()):
					if _args.has("pattern") and events[k].get("kind", "") != _args.pattern:
						continue
					if events[k]["type"] == wanted:
						found_at = float(events[k]["t"])
						print("found ", wanted, " at ", found_at, " ", events[k])
						if _args.has("close_up"):
							match_screen.close_up_id = int(events[k]["player"])
						break
				start = events.size()
			elif match_screen.view_time >= found_at + after:
				break
			if i % 30 == 0:
				await get_tree().process_frame
	if match_screen != null and _args.has("until"):
		# Freeze this exact moment (animations included) for the picture.
		get_tree().paused = true
	# --until_coach=hint|explain|praise|card: play on (child standing still when
	# --still=1) until the coach shows that, then `after` seconds more.
	if match_screen != null and _args.has("until_coach"):
		await _play_until_coach(match_screen, String(_args["until_coach"]), float(_args.get("after", "0.4")))
		if _args.has("keep_moments"):
			# As if the match were left now: its mistakes are kept for later.
			match_screen._save_moments()
	# --replay=watch|solution|play (after --until_coach=card): replay the card's
	# moment; --replay_at=<s> stops that far into it, otherwise at its end.
	if match_screen != null and _args.has("replay"):
		await _play_replay(match_screen, String(_args["replay"]), float(_args.get("replay_at", "-1")))
	if match_screen != null and _args.has("leave"):
		# As if "Quitter le match" were pressed: the statistics of the match.
		match_screen._quit()
	if match_screen != null and match_screen.session != null and _args.has("exercise"):
		await _play_exercise(match_screen, String(_args["exercise"]), int(_args.get("index", "0")),
			String(_args.get("answer", "ideal")), float(_args.get("after", "2.5")))
	if match_screen != null and _args.has("pause"):
		match_screen._set_paused(true)
	# --pin_try=<code> (pin screen): type that code.
	if _screen is PinScreen and _args.has("pin_try"):
		for _n in int(_args.get("tries", "1")):
			for digit in String(_args["pin_try"]):
				(_screen as PinScreen).pad.press(digit)
	# --scroll=<px> (parent area): scroll the tab down.
	if _screen is ParentScreen and _args.has("scroll"):
		for _i in 3:
			await get_tree().process_frame
		(_screen as ParentScreen)._scroll.scroll_vertical = int(_args["scroll"])
	for _i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := String(_args["capture"])
	print("capture ", path, " ", image.get_size(), " -> ", error_string(image.save_png(path)))
	_record_audio_stop()
	get_tree().quit()


## --record_audio=<wav>: keeps everything the game plays (master bus) until
## the capture, as proof of the sounds (a screenshot cannot show them).
var _recorder: AudioEffectRecord


func _record_audio_start() -> void:
	_recorder = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _recorder)
	_recorder.set_recording_active(true)


func _record_audio_stop() -> void:
	if _recorder == null:
		return
	_recorder.set_recording_active(false)
	var sound := _recorder.get_recording()
	var path := String(_args["record_audio"])
	print("audio ", path, " ", "%.1f s" % sound.get_length() if sound != null else "nothing", " -> ",
		error_string(sound.save_to_wav(path)) if sound != null else "")
