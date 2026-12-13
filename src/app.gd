extends Node
## Root of the game: shows the portrait home screen, switches to landscape for
## the match, and back. Capture mode for QA evidence:
##   -- --screen=home|match --capture=<png> [--seconds=<n>] [--role=FWD] [--seed=<n>]
##      [--joystick=x,y] (match: hold this joystick vector, screen space)
##      [--until=<event> --after=<s> --close_up=1] (stop at a sim event, film its player)
##      [--pause=1] (open the pause menu)
##      [--until_coach=hint|explain|praise|card --still=1 --after=<s>] (stop when the coach shows it)
##      [--replay=watch|solution|play --replay_at=<s>] (after --until_coach=card: replay its moment)
## Performance: -- --screen=match --measure=<seconds> (add --disable-vsync before --)

const MATCH_SCENE := preload("res://src/view/match_screen.tscn")

var _screen: Node
var _args: Dictionary = {}


func _ready() -> void:
	_args = _user_args()
	if String(_args.get("screen", "home")) == "match":
		_start_match(String(_args.get("name", "Léa")), String(_args.get("role", "LEFT")))
	else:
		_show_home()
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
	var home := HomeScreen.new()
	add_child(home)
	home.play_requested.connect(_start_match)
	_screen = home


func _start_match(first_name: String, role: String) -> void:
	_clear()
	ScreenOrientation.landscape(get_tree())
	var match_screen: MatchScreen = MATCH_SCENE.instantiate()
	match_screen.configure(first_name, role, int(_args.get("seed", str(Time.get_ticks_usec() % 100000))))
	add_child(match_screen)
	match_screen.quit_requested.connect(_show_home)
	_screen = match_screen


func _clear() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null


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


## Plays `seconds` of simulated time (match), waits for the frame, saves a PNG.
func _capture() -> void:
	var seconds := float(_args.get("seconds", "0"))
	var match_screen := _screen as MatchScreen
	if match_screen != null and _args.has("joystick"):
		var parts := String(_args["joystick"]).split(",")
		var stick := Vector2(float(parts[0]), float(parts[1]))
		match_screen.forced_stick = stick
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
				if match_screen.view_time >= found_at + after:
					break
				continue
			match_screen._process(dt)
			if found_at < 0.0:
				var events := match_screen.manager.state.events
				for k in range(start, events.size()):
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
	# --replay=watch|solution|play (after --until_coach=card): replay the card's
	# moment; --replay_at=<s> stops that far into it, otherwise at its end.
	if match_screen != null and _args.has("replay"):
		await _play_replay(match_screen, String(_args["replay"]), float(_args.get("replay_at", "-1")))
	if match_screen != null and _args.has("pause"):
		match_screen._set_paused(true)
	for _i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := String(_args["capture"])
	print("capture ", path, " ", image.get_size(), " -> ", error_string(image.save_png(path)))
	get_tree().quit()
