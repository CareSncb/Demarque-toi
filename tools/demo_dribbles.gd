extends SceneTree
## Lot 25 slow-motion demo of dribbles and one-against-one moves, rendered
## from staged situations. Works on the code before lot 25 too: there the
## carrier simply runs at the defender (no moves existed).
## Run with a window (not headless):
##   --path . -s res://tools/demo_dribbles.gd -- --tag=apres [--slow=3]
## Writes build/drib25/<tag>/<scene>/fNNNN.jpg and build/drib25/<tag>.jpg
## (contact sheet: one row per scene, six moments per row).
## In the move scenes the defender's read is forced (never, or always for
## "lu") so that each frame shows the move named in the title.

const SCENES := ["conduite", "sprint", "crochet", "passement", "roulette", "feinte", "lu", "petit_pont"]
const TITLES := {
	"conduite": "Conduite : touches pied gauche, pied droit", "sprint": "Ballon poussé dans l'espace",
	"crochet": "Crochet intérieur", "passement": "Passement de jambe", "roulette": "Roulette",
	"feinte": "Feinte de corps", "lu": "Feinte lue par le défenseur", "petit_pont": "Petit pont",
}
const MOVE := {"crochet": "hook_in", "passement": "stepover", "roulette": "roulette", "feinte": "body_feint", "lu": "body_feint", "petit_pont": "nutmeg"}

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
	var slow := int(_args.get("slow", "3"))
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
		if _args.has("only") and scene != String(_args.only):
			continue
		var frames := await _film(scene, tag, slow)
		for k in 6:
			var img: Image = frames[clampi(int(frames.size() * (0.08 + 0.17 * k)), 0, frames.size() - 1)]
			img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, 320, 180), Vector2i(k * 320, row * 180))
		row += 1
	sheet.save_jpg("build/drib25/%s.jpg" % tag, 0.92)
	print("sheet build/drib25/%s.jpg" % tag)
	quit()


func _ticks(scene: String) -> int:
	return 75 if scene in ["conduite", "sprint"] else 54


func _stage(scene: String) -> MatchManager:
	var m := MatchManager.new()
	m.setup(7, "", Difficulty.load_default().sim_config(2))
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
	var c := s.player(6)
	var dir := Vector2(s.attack_sign(c.team), 0.0)
	var speed: float = {"conduite": 2.2, "sprint": 4.2}.get(scene, 2.4)
	c.pos = -dir * 3.0
	c.facing = dir
	c.vel = dir * speed
	c.target = c.pos + dir * 30.0
	c.desired_speed = speed
	c.dribble_dir = dir
	c.job = "carry"
	s.carrier_id = c.id
	s.possession_team = c.team
	s.ball.place(c.pos + dir * 0.4)
	var o := s.player(2)
	if scene in ["conduite", "sprint"]:
		o.pos = Vector2(-12.0, 9.0)
	else:
		o.pos = c.pos + dir * (1.2 if scene == "petit_pont" else 2.2)
		o.facing = -dir
		o.target = o.pos
		if scene == "petit_pont":
			o.vel = -dir * 3.0
			o.target = c.pos
			o.desired_speed = 3.0
	var rules: Variant = m.cfg.tuning.get("dribble_moves")
	if rules != null:
		var read := 1.0 if scene == "lu" else 0.0
		rules["read_min"] = read
		rules["read_max"] = read
	s.rng.seed = 1000
	return m


func _drive(scene: String, m: MatchManager) -> void:
	var moves: Variant = m.get("moves")
	if moves == null or not MOVE.has(scene):
		return
	var s := m.state
	var c := s.player(6)
	var o := s.player(2)
	# Start the move as the defender comes within reach.
	if c.get("move_kind") == "" and s.events_of("skill").is_empty() and s.carrier_id == c.id and c.pos.distance_to(o.pos) < 1.7:
		moves.start(c, o, MOVE[scene])


func _film(scene: String, tag: String, slow: int) -> Array[Image]:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.save.path = "user://drib25_preview.json"
	screen.configure("Léa", "DEF", 7)
	root.add_child(screen)
	screen.set_process(false)
	for layer in screen.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	screen.ring.visible = false
	screen.name_label.visible = false
	var m := _stage(scene)
	screen.manager = m
	var s := m.state
	var dt := m.cfg.t("fixed_dt")
	screen._reset_view()
	DirAccess.make_dir_recursive_absolute("build/drib25/%s/%s" % [tag, scene])
	_label.text = "%s — %s (ralenti x%d)" % ["Avant" if tag.begins_with("avant") else "Après", TITLES[scene], slow]
	var frames: Array[Image] = []
	var solo := scene in ["conduite", "sprint"]
	for frame in _ticks(scene) * slow:
		if frame % slow == 0:
			_drive(scene, m)
			m.step(dt)
			screen.buffer.record(s)
			screen._collect_actions()
		screen.view_time = s.clock - screen.animator.view_delay + (frame % slow) * dt / slow
		screen.render(dt / slow)
		var a := screen.avatars[6].position
		var focus := a + Vector3(0, 0.55, 0)
		var dist := 3.4
		if not solo:
			focus = (a + screen.avatars[2].position + screen.ball_node.position) / 3.0 + Vector3(0, 0.5, 0)
			dist = 4.4
		var cam := screen.camera
		cam.fov = 38
		# Side view, a little ahead of the play: feet and ball both visible.
		cam.position = focus + Vector3(0.9, 1.1, dist)
		cam.look_at(focus)
		var r: Dictionary = screen.avatars[6].reaction
		if String(r.get("action", "")) == "dribble" and absf(screen.view_time - float(r.contact_at)) < dt / slow * 0.5:
			print("%s touch frame %d foot %s" % [scene, frame, r.foot])
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg("build/drib25/%s/%s/f%04d.jpg" % [tag, scene, frame], 0.93)
		frames.append(img)
	var kinds: Array = []
	for e in s.events:
		kinds.append(e.type if e.type != "skill" else "skill:" + String(e.kind))
	print("%s events=%s" % [scene, kinds])
	screen.free()
	return frames
