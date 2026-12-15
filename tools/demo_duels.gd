extends SceneTree
## Lot 24 slow-motion demo of physical duels, rendered from staged situations.
## Works on the code before and after lot 24 (new fields are read with get()).
## Run with a window (not headless):
##   --path . -s res://tools/demo_duels.gd -- --tag=apres [--slow=4]
## Writes build/duel24/<tag>/<scene>/fNNNN.jpg and build/duel24/<tag>.jpg
## (contact sheet: one row per scene, six moments per row).

const SCENES := ["epaule", "tacle", "glissade", "faute", "esquive"]
const TITLES := {
	"epaule": "Duel d'épaule", "tacle": "Tacle debout", "glissade": "Tacle glissé de côté",
	"faute": "Glissade par derrière", "esquive": "Glissade de face",
}
const TICKS := 54

var _args := {}
var _label: Label


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1]
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var tag := String(_args.get("tag", "apres"))
	var slow := int(_args.get("slow", "4"))
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24, 16)
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_label)
	var sheet := Image.create(6 * 320, SCENES.size() * 180, false, Image.FORMAT_RGB8)
	var row := 0
	for scene: String in SCENES:
		var chosen := _choose_seed(scene)
		var frames := await _film(scene, chosen, tag, slow)
		var picks := _key_frames(frames.size())
		for k in picks.size():
			var img: Image = frames[picks[k]]
			img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, 320, 180), Vector2i(k * 320, row * 180))
		row += 1
	sheet.save_jpg("build/duel24/%s.jpg" % tag, 0.92)
	print("sheet build/duel24/%s.jpg" % tag)
	quit()


func _key_frames(count: int) -> Array[int]:
	var out: Array[int] = []
	for k in 6:
		out.append(clampi(int(count * (0.08 + 0.17 * k)), 0, count - 1))
	return out


# The first RNG seed whose staged run shows the behaviour of the scene.
func _choose_seed(scene: String) -> int:
	for seed in 40:
		var m := _stage(scene, seed)
		var dt := m.cfg.t("fixed_dt")
		for _i in TICKS:
			_drive(scene, m)
			m.step(dt)
		if _wanted(scene, m.state):
			return seed
	return 0


func _wanted(scene: String, s: MatchState) -> bool:
	match scene:
		"tacle":
			return s.events_of("tackle_won").size() > 0
		"glissade":
			return s.events_of("tackle_won").size() > 0
		"esquive":
			return s.events_of("evade").size() > 0 or s.player(6).get("evade_until") == null
		"faute":
			return true
	return true


func _stage(scene: String, seed: int) -> MatchManager:
	var m := MatchManager.new()
	var human := "DEF" if scene in ["glissade", "faute", "esquive"] else ""
	m.setup(7, human, Difficulty.load_default().sim_config(2), "manual" if human != "" else "")
	var s := m.state
	s.restart = {}
	s.clock = 3.0
	s.events.clear()
	for p in s.players:
		p.pos = Vector2(-12.0 + p.id * 1.5, 9.0 if p.team == 0 else -9.0)
		if p.is_keeper:
			p.pos = s.own_goal(p.team) + Vector2(s.attack_sign(p.team) * 0.6, 0)
		p.target = p.pos
		p.think_timer = 9.0
		p.job = "shape"
		p.desired_speed = 0.0
		p.vel = Vector2.ZERO
	m._assign_timer = 9.0
	if scene == "epaule":
		var a := s.player(2)
		var b := s.player(6)
		for p in [a, b]:
			var flank := -1.0 if p == a else 1.0
			p.pos = Vector2(-2.0, 1.52 * flank)
			p.target = Vector2(4.0, -1.7 * flank)
			p.vel = p.pos.direction_to(p.target) * 5.0
			p.facing = p.vel.normalized()
			p.desired_speed = 5.0
		s.carrier_id = -1
		s.ball.place(Vector2(0.4, 0))
		s.ball.kick(Vector2.RIGHT, 3.8)
	else:
		var c := s.player(6)
		var speed := 1.3 if scene == "faute" else (1.4 if scene == "tacle" else 3.0)
		c.pos = Vector2(1.0, 0.0)
		c.facing = Vector2.LEFT
		c.vel = Vector2.LEFT * speed
		c.target = Vector2(-12, 0)
		c.desired_speed = speed
		c.dribble_dir = Vector2.LEFT
		c.job = "carry"
		s.carrier_id = c.id
		s.possession_team = 1
		s.ball.place(c.pos + Vector2.LEFT * 0.45)
		var d := m.human() if human != "" else s.player(2)
		var angle: float = {"tacle": 1.0, "glissade": PI * 0.5 - 0.4, "faute": PI, "esquive": 0.0}[scene]
		var gap: float = {"tacle": 1.8, "glissade": 1.9, "faute": 1.7, "esquive": 2.8}[scene]
		# Each candidate seed also moves the defender a little (timing of the challenge).
		gap += ((seed % 7) - 3) * 0.15
		d.pos = c.pos + Vector2.LEFT.rotated(angle) * gap
		d.facing = d.pos.direction_to(c.pos)
		d.target = d.pos
	s.rng.seed = 1000 + seed
	return m


func _drive(scene: String, m: MatchManager) -> void:
	var s := m.state
	if scene == "tacle":
		var d := s.player(2)
		var c := s.player(6)
		if s.carrier_id == c.id:
			d.target = c.pos
			d.desired_speed = 3.0
			d.wants_tackle = d.pos.distance_to(c.pos) < m.cfg.t("tackle_range") and d.tackle_cooldown <= 0.0
	elif scene in ["glissade", "faute", "esquive"] and s.clock > 3.09 and s.clock < 3.12:
		m.controller.request_slide()


func _film(scene: String, seed: int, tag: String, slow: int) -> Array[Image]:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.save.path = "user://duel24_preview.json"
	screen.configure("Léa", "DEF", 7)
	root.add_child(screen)
	screen.set_process(false)
	for layer in screen.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	screen.ring.visible = false
	screen.name_label.visible = false
	var m := _stage(scene, seed)
	screen.manager = m
	var s := m.state
	var dt := m.cfg.t("fixed_dt")
	screen._reset_view()
	DirAccess.make_dir_recursive_absolute("build/duel24/%s/%s" % [tag, scene])
	_label.text = "%s — %s (ralenti x%d)" % ["Avant" if tag.begins_with("avant") else "Après", TITLES[scene], slow]
	var ids := [6, m.human().id if m.human() != null else 2]
	var frames: Array[Image] = []
	var axis := Vector2.RIGHT
	for frame in TICKS * slow:
		if frame % slow == 0:
			_drive(scene, m)
			m.step(dt)
			screen.buffer.record(s)
			screen._collect_actions()
		screen.view_time = s.clock - screen.animator.view_delay + (frame % slow) * dt / slow
		screen.render(dt / slow)
		var a := screen.avatars[ids[0]].position
		var b := screen.avatars[ids[1]].position
		var focus := a.lerp(b, 0.5) + Vector3(0, 0.62, 0)
		if frame == 0:
			var flat := Vector2(b.x - a.x, b.z - a.z)
			axis = flat.normalized() if flat.length() > 0.1 else Vector2.RIGHT
		var side := Vector2(-axis.y, axis.x)
		var cam := screen.camera
		cam.fov = 38
		cam.position = focus + Vector3(side.x * 4.4 + axis.x * 0.8, 1.25, side.y * 4.4 + axis.y * 0.8)
		cam.look_at(focus)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg("build/duel24/%s/%s/f%04d.jpg" % [tag, scene, frame], 0.93)
		frames.append(img)
	var kinds: Array = []
	for e in s.events:
		kinds.append(e.type)
	print("%s seed=%d events=%s" % [scene, seed, kinds])
	screen.free()
	return frames
