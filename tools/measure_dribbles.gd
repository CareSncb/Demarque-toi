extends SceneTree
## Lot 25 measurements: dribbles, one-against-one moves and defender reactions.
## Run: --headless --path . -s res://tools/measure_dribbles.gd -- --part=sim|view [--seconds=240]
## Prints one line per measurement. Observations only, no verdict.
## Works on the code before lot 25 too (fields read with get()).

const SEEDS: Array[int] = [7, 21, 99]
const MOVES := ["hook_in", "hook_out", "stepover", "roulette", "body_feint", "nutmeg", "change_pace", "elastico", "cutback", "feint", "shield"]

var _args := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1]
	if String(_args.get("part", "sim")) == "sim":
		_sim()
		_staged()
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
		var dt := m.cfg.t("fixed_dt")
		var pending: Array = []  # [team, check time] after each move
		var kept := 0
		var judged := 0
		var touches := 0
		var alternate := 0
		var pairs := 0
		var last_touch := {}  # id -> [time, foot]
		var lead_slow: Array[float] = []
		var lead_fast: Array[float] = []
		var after_touch: Array = []  # [id, time, speed]
		var seen := 0
		for _i in int(_seconds(240.0) / dt):
			m.step(dt)
			var s := m.state
			for e_index in range(seen, s.events.size()):
				var e: Dictionary = s.events[e_index]
				if e.type == "skill":
					pending.append([int(e.team), s.clock + 1.5])
			seen = s.events.size()
			for item in pending.duplicate():
				if s.clock >= float(item[1]):
					pending.erase(item)
					if s.in_play():
						judged += 1
						var c := s.carrier()
						if (c != null and c.team == int(item[0])) or (c == null and s.last_touch_team == int(item[0])):
							kept += 1
			for p in s.players:
				if p.action == "dribble" and is_equal_approx(p.action_time, s.clock):
					touches += 1
					var foot := float(p.get("touch_foot")) if p.get("touch_foot") != null else 0.0
					if last_touch.has(p.id) and s.clock - float(last_touch[p.id][0]) < 1.2 and foot != 0.0:
						pairs += 1
						if foot != float(last_touch[p.id][1]):
							alternate += 1
					last_touch[p.id] = [s.clock, foot]
					after_touch.append([p.id, s.clock + 0.3, p.vel.length()])
			for item in after_touch.duplicate():
				if s.clock >= float(item[1]):
					after_touch.erase(item)
					var q := s.player(int(item[0]))
					if s.carrier_id == q.id:
						var lead := q.pos.distance_to(s.ball.pos)
						if float(item[2]) < 2.0:
							lead_slow.append(lead)
						elif float(item[2]) > 3.2:
							lead_fast.append(lead)
		var st := m.state
		var kinds := {}
		for e in st.events_of("skill"):
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
		var beats := {}
		for e in st.events_of("dribble_beat"):
			var k := String(e.get("kind", "tackle_missed"))
			beats[k] = int(beats.get(k, 0)) + 1
		print("SIM seed=%d moves=%s beats=%s reads=%d nutmegs=%d kept_after_move=%d/%d" % [
			seed, kinds, beats, st.events_of("skill_read").size(), st.events_of("nutmeg").size(), kept, judged])
		print("SIM seed=%d touches=%d alternating=%d/%d ball_lead_slow=%s ball_lead_fast=%s tackles=%d passes=%d/%d shots=%d goals=%d hash=%d" % [
			seed, touches, alternate, pairs, _stats(lead_slow), _stats(lead_fast), st.events_of("tackle_won").size(),
			st.events_of("pass_complete").size(), st.events_of("pass").size(), st.events_of("shot").size(),
			st.score[0] + st.score[1], st.state_hash()])


# AI carrier runs at a lone AI defender standing 3.5 m in front.
func _staged() -> void:
	var outcome := {"beat": 0, "nutmeg": 0, "read_then_tackled": 0, "tackled": 0, "kept": 0, "other": 0}
	var moves_seen := {}
	for k in 20:
		var m := MatchManager.new()
		m.setup(100 + k, "", Difficulty.load_default().sim_config(2))
		var s := m.state
		s.restart = {}
		s.clock = 3.0
		var c := s.player(6)
		var d := s.player(2)
		for other in s.players:
			if other != c and other != d:
				other.pos = Vector2(-10.0 + other.id, 8.0 * (1.0 if other.id % 2 == 0 else -1.0))
				other.target = other.pos
				other.think_timer = 99.0
		var dir := Vector2(s.attack_sign(c.team), 0.0)
		c.pos = Vector2(-dir.x * 2.0, (k % 5 - 2) * 0.4)
		c.facing = dir
		c.vel = dir * 2.4
		c.dribble_dir = dir
		c.job = "carry"
		# Only the dribble is measured: the carrier runs at goal, no pass.
		c.think_timer = 99.0
		c.target = c.pos + dir * 20.0
		c.desired_speed = c.max_speed * 0.7
		s.carrier_id = c.id
		s.ball.place(c.pos + dir * 0.4)
		d.pos = c.pos + dir * 3.5
		d.facing = -dir
		d.vel = Vector2.ZERO
		d.job = "press"
		m._assign_timer = 99.0
		var dt := m.cfg.t("fixed_dt")
		var start := s.events.size()
		var result := ""
		for _i in int(3.0 / dt):
			m.step(dt)
			for i in range(start, s.events.size()):
				var e: Dictionary = s.events[i]
				if e.type == "skill":
					moves_seen[e.kind] = int(moves_seen.get(e.kind, 0)) + 1
				if result == "" and e.type in ["nutmeg", "dribble_beat", "tackle_won", "pass", "shot", "foul", "skill_read"]:
					result = String(e.type)
			start = s.events.size()
			# Past the defender with the ball: the duel is over.
			if result == "" and s.carrier_id == c.id and (c.pos - d.pos).dot(dir) > 0.5:
				result = "past"
			if result != "" and result != "skill_read":
				break
			if not s.restart.is_empty():
				break
		var key: String = {"nutmeg": "nutmeg", "dribble_beat": "beat", "tackle_won": "tackled", "past": "kept", "skill_read": "read_then_tackled"}.get(result, "other")
		if result == "skill_read" and not s.events_of("tackle_won").is_empty():
			key = "read_then_tackled"
		elif result == "skill_read":
			key = "read_kept" if s.carrier_id == c.id else "other"
		outcome[key] = int(outcome.get(key, 0)) + 1
		if _args.has("verbose"):
			print("  case %d result=%s carrier=%d c=%s d=%s" % [k, result, s.carrier_id, c.pos, d.pos])
	print("STAGED one_against_one %s moves=%s" % [outcome, moves_seen])


# --- Display ----------------------------------------------------------------

func _view() -> void:
	for seed in SEEDS:
		var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
		screen.save.path = "user://measure_dribbles_profile.json"
		screen.trophies.path = "user://measure_dribbles_trophies.json"
		screen.championship.path = "user://measure_dribbles_league.json"
		screen.configure("Léa", "FWD", seed)
		root.add_child(screen)
		screen.time_scale = 1.0
		screen.follow_team = true
		var m := screen.manager
		var ball_r := GameData.view("ball_radius")
		var touch_times: Array = []  # [id, time]
		var gaps: Array[float] = []
		var feet := {}  # id -> last foot used
		var alternate := 0
		var pairs := 0
		var move_frames := 0
		var sim_feet := {}
		var behind_body := 0
		var sim_pairs := 0
		var sim_alt := 0
		var planned_n := 0
		var planned_ok := 0
		var frame := 1.0 / 60.0
		for _i in int(_seconds(120.0) * 60.0):
			if screen.bubble.waiting:
				screen.resume_correction()
			screen._process(frame)
			for p in m.state.players:
				if p.action == "dribble" and is_equal_approx(p.action_time, m.state.clock):
					var known := false
					for t in touch_times:
						if int(t[0]) == p.id and is_equal_approx(float(t[1]), p.action_time):
							known = true
					if not known:
						touch_times.append([p.id, p.action_time])
						var sim_foot: Variant = p.get("touch_foot")
						if sim_foot != null:
							if sim_feet.has(p.id) and p.action_time - float(sim_feet[p.id][1]) < 1.2:
								sim_pairs += 1
								sim_alt += int(float(sim_feet[p.id][0]) != float(sim_foot))
								if _args.has("verbose"):
									print("  simpair id=%d human=%s t=%.2f %s->%s" % [p.id, p.is_human, p.action_time, sim_feet[p.id][0], sim_foot])
							sim_feet[p.id] = [sim_foot, p.action_time]
			var view := screen.buffer.sample(screen.view_time)
			if view.is_empty() or view.lineup:
				continue
			var ball := screen.ball_node.position
			for a in screen.avatars:
				if String(a.gesture.get("action", "")) in MOVES:
					move_frames += 1
				for t in touch_times.duplicate():
					if int(t[0]) != a.sim_id or absf(screen.view_time - float(t[1])) >= frame * 0.5:
						continue
					touch_times.erase(t)
					if a.rig.skeleton.to_local(ball).z < GameData.view("touch_min_ahead"):
						behind_body += 1
						continue
					var left := a.rig.anchor_position("left_foot").distance_to(ball) - ball_r
					var right := a.rig.anchor_position("right_foot").distance_to(ball) - ball_r
					gaps.append(minf(left, right))
					var foot := "left" if left < right else "right"
					var planned := String(a.reaction.get("foot", "")) if String(a.reaction.get("action", "")) == "dribble" else ""
					if planned != "":
						planned_n += 1
						if planned == foot:
							planned_ok += 1
						if _args.has("verbose"):
							print("  touch id=%d t=%.2f planned=%s nearest=%s gap=%.3f local=%s" % [a.sim_id, screen.view_time, planned, foot, minf(left, right), a.rig.skeleton.to_local(ball)])
					if feet.has(a.sim_id) and screen.view_time - float(feet[a.sim_id][1]) < 1.2:
						pairs += 1
						if feet[a.sim_id][0] != foot:
							alternate += 1
					feet[a.sim_id] = [foot, screen.view_time]
		print("VIEW seed=%d touches=%d boot_gap=%s nearest_foot_alternating=%d/%d sim_foot_alternating=%d/%d planned_foot_nearest=%d/%d ball_behind_body=%d move_frames=%d" % [
			seed, gaps.size(), _stats(gaps), alternate, pairs, sim_alt, sim_pairs, planned_ok, planned_n, behind_body, move_frames])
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
