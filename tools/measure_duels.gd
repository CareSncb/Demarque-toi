extends SceneTree
## Lot 24 measurements: physical duels, tackles and body contacts.
## Run: --headless --path . -s res://tools/measure_duels.gd -- --part=sim|view [--seconds=240]
## Prints one line per measurement. Observations only, no verdict.

const SEEDS: Array[int] = [7, 21, 99]
const BALL_IN_BODY := 0.2
const TELEPORT_SPEED := 12.0

var _args := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1]
	var part := String(_args.get("part", "sim"))
	if part == "sim":
		_sim()
		_staged_slides()
		quit()
	else:
		_view.call_deferred()


func _seconds(fallback: float) -> float:
	return float(_args.get("seconds", fallback))


# --- Simulation -------------------------------------------------------------

func _sim() -> void:
	for seed in SEEDS:
		var m := MatchManager.new()
		m.setup(seed)
		var cfg := m.cfg
		var dt := cfg.t("fixed_dt")
		var gap := cfg.t("player_radius") * 2.0
		var overlap_ticks := 0
		var max_overlap := 0.0
		var jumps := 0
		var max_step := 0.0
		var through := 0
		var contacts := 0
		var before: PackedVector2Array = []
		for p in m.state.players:
			before.append(p.pos)
		for _i in int(_seconds(240.0) / dt):
			var carrier_before := m.state.carrier_id
			m.step(dt)
			var s := m.state
			var live := s.in_play() and s.restart.is_empty()
			for i in s.players.size():
				var p := s.players[i]
				var moved := p.pos.distance_to(before[i])
				if live:
					max_step = maxf(max_step, moved)
					if moved > TELEPORT_SPEED * dt:
						jumps += 1
				before[i] = p.pos
				if p.impact_at == s.clock:
					contacts += 1
			if not live:
				continue
			for i in s.players.size():
				for j in range(i + 1, s.players.size()):
					var d := s.players[i].pos.distance_to(s.players[j].pos)
					if d < gap - 0.02:
						overlap_ticks += 1
						max_overlap = maxf(max_overlap, gap - d)
			var ball := s.ball
			if s.carrier_id < 0 and ball.height < 0.3 and ball.vel.length() > 1.5:
				for p in s.players:
					if p.pos.distance_to(ball.pos) < BALL_IN_BODY and p.id != s.last_touch_id and s.carrier_id != p.id and carrier_before != p.id:
						through += 1
		var st := m.state
		var slides := st.events_of("slide").size()
		var kinds := {}
		for e in st.events_of("foul"):
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
		var lost := 0
		for e in st.events_of("stumble") + st.events_of("fall"):
			if e.get("lost_ball", false):
				lost += 1
		print("SIM seed=%d foul_kinds=%s lost_ball=%d deflections=%d" % [seed, kinds, lost, st.events_of("deflection").size()])
		print("SIM seed=%d overlap_ticks=%d max_overlap=%.3f teleports=%d max_step=%.3f ball_through_body=%d shoulder_contacts=%d stumbles=%d falls=%d fouls=%d slides=%d evasions=%d tackles=%d beaten=%d passes=%d/%d shots=%d goals=%d hash=%d" % [
			seed, overlap_ticks, max_overlap, jumps, max_step, through, contacts / 2,
			st.events_of("stumble").size(), st.events_of("fall").size(), st.events_of("foul").size(),
			slides, st.events_of("evade").size(), st.events_of("tackle_won").size(), st.events_of("dribble_beat").size(),
			st.events_of("pass_complete").size(), st.events_of("pass").size(), st.events_of("shot").size(),
			st.score[0] + st.score[1], st.state_hash()])


# Child (DEF, manual) slides at an AI carrier from the front, side and behind.
func _staged_slides() -> void:
	var angles := {"front": 0.0, "side": PI * 0.5, "side_far": PI * 0.5, "behind": PI, "behind_slow": PI}
	for name: String in angles:
		var outcome := {"won": 0, "foul": 0, "evaded": 0, "missed": 0, "overlap": 0, "ball_through": 0}
		for k in 12:
			var m := MatchManager.new()
			m.setup(7 + k, "DEF", Difficulty.load_default().sim_config(2), "manual")
			var s := m.state
			s.restart = {}
			s.clock = 3.0
			var p := m.human()
			var c := s.player(6)
			for other in s.players:
				if other != p and other != c:
					other.pos = Vector2(-10.0 + other.id, 8.0)
					other.target = other.pos
			# Carrier runs toward -X; the defender comes from `angle` around him.
			var angle := float(angles[name]) + (k % 3 - 1) * 0.25
			c.pos = Vector2(1.0, 0.0)
			c.facing = Vector2.LEFT
			var speed := 1.3 if name.ends_with("slow") else 3.0
			c.vel = Vector2.LEFT * speed
			c.target = Vector2(-12, 0)
			c.desired_speed = speed
			c.dribble_dir = Vector2.LEFT
			c.think_timer = 5.0
			c.job = "carry"
			s.carrier_id = c.id
			s.ball.place(c.pos + Vector2.LEFT * 0.45)
			p.pos = c.pos + Vector2.LEFT.rotated(angle) * (1.7 if name.ends_with("slow") else (1.9 if name == "side" else 2.4))
			p.facing = p.pos.direction_to(c.pos)
			m._assign_timer = 5.0
			var dt := m.cfg.t("fixed_dt")
			# Let the dribble settle (ball speed = carrier speed) before the slide.
			for _w in 3:
				m.step(dt)
			m.controller.request_slide()
			var through := false
			for _i in int(1.2 / dt):
				m.step(dt)
				m.controller.set_move(Vector2.ZERO)
				if p.pos.distance_to(c.pos) < m.cfg.t("player_radius") * 2.0 - 0.02:
					outcome.overlap += 1
				if s.carrier_id < 0 and s.ball.height < 0.3 and s.ball.vel.length() > 1.5:
					for q in s.players:
						if q.pos.distance_to(s.ball.pos) < BALL_IN_BODY and q.id != s.last_touch_id:
							through = true
			if through:
				outcome.ball_through += 1
			if s.events_of("foul").size() > 0:
				outcome.foul += 1
			elif s.events_of("tackle_won").size() > 0:
				outcome.won += 1
			elif s.events_of("evade").size() > 0:
				outcome.evaded += 1
			else:
				outcome.missed += 1
		print("SLIDE %s %s" % [name, outcome])


# --- View -------------------------------------------------------------------

func _view() -> void:
	for seed in SEEDS:
		var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
		screen.save.path = "user://measure_duels_profile.json"
		screen.trophies.path = "user://measure_duels_trophies.json"
		screen.championship.path = "user://measure_duels_league.json"
		screen.configure("Léa", "DEF", seed)
		root.add_child(screen)
		screen.time_scale = 1.0
		screen.follow_team = true
		var m := screen.manager
		var me := m.human()
		var ball_r := GameData.view("ball_radius")
		var tackle_gaps: Array[float] = []
		var tackle_wrong_foot := 0
		var slide_gaps: Array[float] = []
		var slide_contacts: Array[float] = []
		var seen_contact := {}
		var avatar_jumps := 0
		var legs_frames := 0
		var close_frames := 0
		var last := {}
		var frame := 1.0 / 60.0
		var steps := int(_seconds(120.0) * 60.0)
		for _i in steps:
			if screen.bubble.waiting:
				screen.resume_correction()
			var c := m.state.carrier()
			if c != null and c.team != me.team and m.can_slide(me) and me.pos.distance_to(m.state.ball.pos) > 1.4 and m.state.rng.randi() % 4 == 0:
				m.controller.request_slide()
			screen._process(frame)
			for p in m.state.players:
				if p.get("slide_contact") and not seen_contact.has(p.slide_started):
					seen_contact[p.slide_started] = true
					slide_contacts.append(m.state.clock)
			var view := screen.buffer.sample(screen.view_time)
			if view.is_empty() or view.lineup or not m.state.restart.is_empty():
				last.clear()
				continue
			var ball := screen.ball_node.position
			for a in screen.avatars:
				var here := a.position
				if last.has(a.sim_id) and here.distance_to(last[a.sim_id]) > TELEPORT_SPEED * frame:
					avatar_jumps += 1
				last[a.sim_id] = here
				var g := a.gesture
				var act := String(g.get("action", ""))
				if act == "tackle" and g.get("won", true) and absf(screen.view_time - float(g.contact_at)) < frame * 0.5:
					var foot: String = String(g.foot)
					var boot := a.rig.anchor_position(foot + "_foot")
					tackle_gaps.append(boot.distance_to(ball) - ball_r)
					var local := a.rig.skeleton.to_local(ball)
					if (local.x > 0.05 and foot != "left") or (local.x < -0.05 and foot != "right"):
						tackle_wrong_foot += 1
				if act == "slide":
					for at in slide_contacts:
						if absf(screen.view_time - at) < frame * 0.5:
							var boot_gap := minf(a.rig.anchor_position("left_foot").distance_to(ball), a.rig.anchor_position("right_foot").distance_to(ball))
							slide_gaps.append(boot_gap - ball_r)
				var owner: bool = int(view.carrier) == a.sim_id or view.hands == a.sim_id
				if not owner and act == "" and ball.y < 0.4:
					for side: String in ["l", "r"]:
						var knee := a.rig._bone_world("calf_" + side)
						var foot_pos := a.rig._bone_world("ball_" + side)
						var closest := Geometry3D.get_closest_point_to_segment(ball, knee, foot_pos)
						if closest.distance_to(ball) < ball_r + 0.03:
							legs_frames += 1
				for b in screen.avatars:
					if b.sim_id > a.sim_id and Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length() < 0.6:
						close_frames += 1
		print("VIEW seed=%d tackles=%d tackle_gap=%s wrong_foot=%d slides=%d slide_gap=%s avatar_jumps=%d ball_in_legs_frames=%d bodies_closer_0.6=%d" % [
			seed, tackle_gaps.size(), _stats(tackle_gaps), tackle_wrong_foot, slide_contacts.size(), _stats(slide_gaps), avatar_jumps, legs_frames, close_frames])
		screen.free()
	quit()


func _stats(values: Array[float]) -> String:
	if values.is_empty():
		return "-"
	var total := 0.0
	var worst := -INF
	for v in values:
		total += v
		worst = maxf(worst, v)
	return "moy %.3f max %.3f n %d" % [total / values.size(), worst, values.size()]
