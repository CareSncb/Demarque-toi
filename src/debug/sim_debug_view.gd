extends Node2D
## Top-down debug view of the simulation (step 1 check, not the final game screen).
## Keys: arrows/WASD run, Space shoot, click pass to a point, E tackle,
## Tab autopilot on/off, T show each player's target, P pause, R restart.
## Capture mode (used for QA evidence):
##   -- --capture=<file.png> --seconds=<sim seconds> --seed=<n>
##   Sequence: add --frames=<n> --every=<sim seconds>; files <file>_NNNN.jpg.
##   Opponent style: --away_style=equilibre|pressing|possession|bloc.

const HOME := Color("#2f7de1")
const AWAY := Color("#e2453c")
const HUMAN := Color("#ffd23f")
const GRASS_A := Color("#3f9b4a")
const GRASS_B := Color("#378c42")
const LINE := Color(1, 1, 1, 0.85)

var manager := MatchManager.new()
var paused := false
var show_targets := true
var _accumulator := 0.0
var _capture_path := ""
var _seed := 11


func _ready() -> void:
	var args := _user_args()
	_seed = int(args.get("seed", "11"))
	var config := SimConfig.load_default()
	if args.has("away_style"):
		config.tuning["team_style_away"] = String(args["away_style"])
	manager.setup(_seed, "LEFT", config)
	if args.has("capture"):
		_capture_path = String(args["capture"])
		manager.run_seconds(float(args.get("seconds", "20")))
		_capture.call_deferred()


func _user_args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var parts := arg.substr(2).split("=", true, 1)
			out[parts[0]] = parts[1]
	return out


func _capture() -> void:
	var args := _user_args()
	var frames := int(args.get("frames", "1"))
	var every := float(args.get("every", "0.1"))
	for i in frames:
		if i > 0:
			manager.run_seconds(every)
		queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if frames == 1:
			var error := image.save_png(_capture_path)
			print("capture ", _capture_path, " -> ", error_string(error))
		else:
			image.save_jpg("%s_%04d.jpg" % [_capture_path.get_basename(), i], 0.9)
	if frames > 1:
		print("capture ", frames, " frames")
	get_tree().quit()


func _process(delta: float) -> void:
	if not _capture_path.is_empty():
		return
	_read_input()
	if not paused:
		var dt := manager.cfg.t("fixed_dt")
		_accumulator = minf(_accumulator + delta, 0.25)
		while _accumulator >= dt:
			manager.step(dt)
			_accumulator -= dt
	queue_redraw()


func _read_input() -> void:
	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): move.y += 1.0
	if manager.controller.active or move.length() > 0.05:
		manager.controller.set_move(move.limit_length(1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		manager.controller.request_pass(_to_field(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: manager.controller.request_shot()
			KEY_E: manager.controller.request_tackle()
			KEY_TAB:
				manager.controller.active = not manager.controller.active
				manager.controller.move = Vector2.ZERO
			KEY_T: show_targets = not show_targets
			KEY_P: paused = not paused
			KEY_R:
				manager = MatchManager.new()
				_seed += 1
				manager.setup(_seed, "LEFT")


# --- Field <-> screen -------------------------------------------------------

func _layout() -> Dictionary:
	var size := get_viewport_rect().size
	var cfg := manager.cfg
	var top := 34.0
	var scale := minf((size.x - 40.0) / cfg.length, (size.y - top - 30.0) / cfg.width)
	var centre := Vector2(size.x * 0.5, top + (size.y - top - 6.0) * 0.5)
	return {"scale": scale, "centre": centre}


func _to_screen(point: Vector2) -> Vector2:
	var l := _layout()
	return l["centre"] + point * float(l["scale"])


func _to_field(screen: Vector2) -> Vector2:
	var l := _layout()
	return (screen - l["centre"]) / float(l["scale"])


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	var cfg := manager.cfg
	var state := manager.state
	var s: float = _layout()["scale"]
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("#1d5a2a"))
	_draw_pitch(cfg, s)
	if show_targets:
		for p in state.players:
			if p.pos.distance_to(p.target) > 0.6:
				var col := (HOME if p.team == 0 else AWAY).lightened(0.4)
				col.a = 0.45
				draw_line(_to_screen(p.pos), _to_screen(p.target), col, 1.5)
				draw_circle(_to_screen(p.target), 3.0, col)
	for p in state.players:
		_draw_player(p, s)
	_draw_ball(state.ball, s)
	_draw_hud(state)


func _draw_pitch(cfg: SimConfig, s: float) -> void:
	var stripes := 10
	for i in stripes:
		var x0 := -cfg.half_length + cfg.length * i / stripes
		var rect := Rect2(_to_screen(Vector2(x0, -cfg.half_width)), Vector2(cfg.length / stripes * s, cfg.width * s))
		draw_rect(rect, GRASS_A if i % 2 == 0 else GRASS_B)
	var field := Rect2(_to_screen(Vector2(-cfg.half_length, -cfg.half_width)), Vector2(cfg.length * s, cfg.width * s))
	draw_rect(field, LINE, false, 2.0)
	draw_line(_to_screen(Vector2(0, -cfg.half_width)), _to_screen(Vector2(0, cfg.half_width)), LINE, 2.0)
	draw_arc(_to_screen(Vector2.ZERO), 3.0 * s, 0, TAU, 40, LINE, 2.0)
	for side: float in [-1.0, 1.0]:
		var gx := side * cfg.half_length
		var area := Rect2(_to_screen(Vector2(gx - (cfg.area_depth if side > 0 else 0.0), -cfg.area_width * 0.5)),
			Vector2(cfg.area_depth * s, cfg.area_width * s))
		draw_rect(area, LINE, false, 2.0)
		var goal := Rect2(_to_screen(Vector2(gx + (0.0 if side > 0 else -0.9), -cfg.goal_width * 0.5)),
			Vector2(0.9 * s, cfg.goal_width * s))
		draw_rect(goal, Color(1, 1, 1, 0.35))
		draw_rect(goal, Color.WHITE, false, 2.0)


func _draw_player(p: SimPlayer, s: float) -> void:
	var at := _to_screen(p.pos)
	var r := 0.55 * s
	var col := HOME if p.team == 0 else AWAY
	if p.is_keeper:
		col = col.darkened(0.35)
	draw_circle(at + Vector2(2, 3), r, Color(0, 0, 0, 0.25))
	draw_circle(at, r, col)
	draw_line(at, at + p.facing * r * 1.4, Color.WHITE, 2.0)
	if p.is_human:
		draw_arc(at, r + 4.0, 0, TAU, 32, HUMAN, 3.0)
	if p.id == manager.state.carrier_id:
		draw_arc(at, r + 1.5, 0, TAU, 32, Color.WHITE, 2.0)
	if p.stun > 0.0:
		draw_arc(at, r + 7.0, 0, TAU, 16, Color(1, 1, 1, 0.5), 1.0)
	var font := ThemeDB.fallback_font
	draw_string(font, at + Vector2(-r, -r - 4.0), "%s·%s" % [p.role, p.job], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.9))


func _draw_ball(ball: BallPhysics, s: float) -> void:
	var ground := _to_screen(ball.pos)
	draw_circle(ground, 0.25 * s, Color(0, 0, 0, 0.35))
	var lifted := ground - Vector2(0, ball.height * s * 0.6)
	draw_circle(lifted, 0.3 * s, Color.WHITE)
	draw_arc(lifted, 0.3 * s, 0, TAU, 16, Color.BLACK, 1.5)


func _draw_hud(state: MatchState) -> void:
	var font := ThemeDB.fallback_font
	var size := get_viewport_rect().size
	draw_rect(Rect2(0, 0, size.x, 30), Color(0, 0, 0, 0.55))
	var minutes := int(state.clock) / 60
	var seconds := int(state.clock) % 60
	var line := "BLEUS %d - %d ROUGES   %02d:%02d  mi-temps %d   bleus: %s   rouges: %s" % [
		state.score[0], state.score[1], minutes, seconds, state.half,
		manager.brains[0].phase, manager.brains[1].phase]
	draw_string(font, Vector2(10, 20), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	var mode := "TOI (manuel)" if manager.controller.active else "TOI (pilote auto)"
	draw_string(font, Vector2(size.x - 170, 20), mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HUMAN)
	var recent := state.events.slice(maxi(0, state.events.size() - 4))
	var y := size.y - 8.0
	for i in range(recent.size() - 1, -1, -1):
		var e: Dictionary = recent[i]
		draw_string(font, Vector2(10, y), "%5.1fs  %s  (%s #%d)" % [e["t"], e["type"], "bleus" if e["team"] == 0 else "rouges", e["player"]],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.75))
		y -= 13.0
