extends SceneTree
## Lot 26 measurements: collective play of the AI.
## Run: --headless --path . -s res://tools/measure_team.gd -- [--seconds=240] [--level=2]
## Prints one line per measurement. Observations only, no verdict.
## Part 1: ten AI players (seeds 7, 21, 99). Part 2: the child is a FWD bot
## that goes where an AI player in his job would go (same seeds).

const SEEDS: Array[int] = [7, 21, 99]

var _args := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1]
	var level := int(_args.get("level", "2"))
	var seeds: Array[int] = SEEDS
	if _args.has("seeds"):
		seeds = []
		for item: String in String(_args.seeds).split(","):
			seeds.append(int(item))
	var part := String(_args.get("part", "all"))
	for seed in (seeds if part != "child" else [] as Array[int]):
		_match(seed, level, "")
	for seed in (seeds if part != "ai" else [] as Array[int]):
		_match(seed, level, "FWD")
	quit()


func _style(p: SimPlayer) -> String:
	var style: Variant = p.get("style")
	return String(style.get("id", "-")) if style is Dictionary else "-"


func _side(team: int, s: MatchState, p: SimPlayer) -> float:
	return p.pos.x * s.attack_sign(team)


func _match(seed: int, level: int, child_role: String) -> void:
	var m := MatchManager.new()
	var config := Difficulty.load_default().sim_config(level)
	if _args.has("away_style"):
		config.tuning["team_style_away"] = String(_args.away_style)
	m.setup(seed, child_role, config, "manual" if child_role != "" else "")
	var s := m.state
	var engine := m.engine
	var dt := m.cfg.t("fixed_dt")
	var ticks := int(float(_args.get("seconds", "240")) / dt)
	var c := {}  # counters
	for key in ["play", "attack", "defend", "fwd_ahead", "fwd_opp_half", "def_behind", "wide_ok", "wide_n",
			"options_sum", "options_zero", "support_ok", "bunch3", "near_ball_sum", "press_sum", "cover_ok",
			"marked", "threats", "anchor_sum", "anchor_n", "child_open", "child_ticks", "safe_sum", "triangle", "fwd_open", "fwd_ticks", "fwd_n", "kid_n", "kid_ahead", "kid_half", "away_press", "away_defend", "away_width", "away_width_n"]:
		c[key] = 0.0
	var transitions: Array[float] = []
	var press_times: Array[float] = []
	var won_at := -1.0
	var won_x := 0.0
	var lost_at := -1.0
	var lost_team := -1
	var last_owner := -1
	for _i in ticks:
		if child_role != "":
			var child := m.human()
			var aim := m.ai.target_for(child, m.brains[child.team], child.target)
			var gap: Vector2 = aim.get("point", child.pos) - child.pos
			m.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
		m.step(dt)
		if not s.in_play() or not s.restart.is_empty():
			continue
		c.play += 1
		var carrier := s.carrier()
		var ball := s.ball.pos
		# Bunching: outfield players of each team within 5 m of the ball.
		for team in 2:
			var near := 0
			for p in s.outfield(team):
				if p.pos.distance_to(ball) < 5.0:
					near += 1
			if near >= 3:
				c.bunch3 += 1
		for p in s.players:
			if not p.is_keeper and p.pos.distance_to(ball) < 4.0:
				c.near_ball_sum += 1
		# Possession changes: transitions and counter-press.
		var owner := carrier.team if carrier != null else -1
		if owner >= 0 and owner != last_owner:
			if last_owner >= 0:
				won_at = s.clock
				won_x = ball.x * s.attack_sign(owner)
				lost_at = s.clock
				lost_team = last_owner
			last_owner = owner
		if owner >= 0 and won_at >= 0.0:
			if (ball.x * s.attack_sign(owner)) - won_x >= 6.0:
				transitions.append(s.clock - won_at)
				won_at = -1.0
			elif s.clock - won_at > 8.0:
				transitions.append(8.0)
				won_at = -1.0
		if carrier == null or carrier.is_keeper:
			continue
		var team := carrier.team
		var defenders := s.outfield(1 - team)
		# Counter-press: time until a defender is within 2.5 m of the carrier.
		if lost_at >= 0.0 and lost_team == 1 - team:
			for d in defenders:
				if d.pos.distance_to(carrier.pos) < 2.5:
					press_times.append(s.clock - lost_at)
					lost_at = -1.0
					break
			if lost_at >= 0.0 and s.clock - lost_at > 6.0:
				press_times.append(6.0)
				lost_at = -1.0
		c.attack += 1
		# Shape of the attacking team.
		var fwd: SimPlayer = null
		var defp: SimPlayer = null
		for p in s.outfield(team):
			if p.role == "FWD":
				fwd = p
			elif p.role == "DEF":
				defp = p
			if p != carrier and not p.is_human:
				var home := engine.anchor(p, "attack")
				c.anchor_sum += p.pos.distance_to(home)
				c.anchor_n += 1
			if p.role in ["LEFT", "RIGHT"] and p != carrier:
				c.wide_n += 1
				var slot := m.cfg.formation_slot("attack", p.role)
				if p.pos.y * signf(slot.y) > 1.0:
					c.wide_ok += 1
		# The child's own forward play is counted apart from the AI forwards.
		if fwd != null and fwd != carrier and fwd.is_human:
			c.kid_n += 1
			c.kid_ahead += int(_side(team, s, fwd) > _side(team, s, carrier))
			c.kid_half += int(_side(team, s, fwd) > 0.0)
		elif fwd != null and fwd != carrier:
			c.fwd_n += 1
			if _side(team, s, fwd) > _side(team, s, carrier):
				c.fwd_ahead += 1
			if _side(team, s, fwd) > 0.0:
				c.fwd_opp_half += 1
		if defp != null and fwd != null and _side(team, s, defp) < _side(team, s, fwd):
			c.def_behind += 1
		# Passing options and support.
		# Options: lanes the AI itself would use (lane_min); safe: above 0.6.
		var options := 0
		var nearest := INF
		var open_dirs: Array[Vector2] = []
		var lane_min := m.cfg.t("lane_min")
		for p in s.outfield(team):
			if p == carrier:
				continue
			var dist := p.pos.distance_to(carrier.pos)
			nearest = minf(nearest, dist)
			var lane := engine.lane_safety(carrier.pos, p.pos, team, engine.pass_speed_for(dist))
			var open := dist >= 3.0 and dist <= 18.0 and lane >= lane_min
			if open:
				options += 1
				open_dirs.append(carrier.pos.direction_to(p.pos))
				if lane > 0.6:
					c.safe_sum += 1
			if p.is_human:
				c.child_ticks += 1
				c.child_open += int(open)
			if p.role == "FWD":
				c.fwd_ticks += 1
				c.fwd_open += int(open)
		var spread := false
		for i in open_dirs.size():
			for j in range(i + 1, open_dirs.size()):
				if open_dirs[i].dot(open_dirs[j]) < cos(deg_to_rad(40.0)):
					spread = true
		if spread:
			c.triangle += 1
		c.options_sum += options
		if options == 0:
			c.options_zero += 1
		if nearest >= 3.0 and nearest <= 12.0:
			c.support_ok += 1
		# Defence: pressure, cover, marking.
		c.defend += 1
		var closest := INF
		var goal := s.own_goal(1 - team)
		var cover := false
		for d in defenders:
			var gap := d.pos.distance_to(carrier.pos)
			closest = minf(closest, gap)
		for d in defenders:
			var gap := d.pos.distance_to(carrier.pos)
			if gap > closest + 0.01 and gap < 8.0 and d.pos.distance_to(goal) < carrier.pos.distance_to(goal):
				cover = true
		c.press_sum += closest
		if team == 0:
			c.away_press += closest
			c.away_defend += 1
		else:
			for w in s.outfield(1):
				if w.role in ["LEFT", "RIGHT"] and w != carrier:
					c.away_width += absf(w.pos.y)
					c.away_width_n += 1
		if cover:
			c.cover_ok += 1
		for o in s.outfield(team):
			if o == carrier or o.pos.distance_to(goal) > m.cfg.half_length:
				continue
			c.threats += 1
			for d in defenders:
				if d.pos.distance_to(o.pos) < 3.0 and d.pos.distance_to(goal) < o.pos.distance_to(goal) + 0.5:
					c.marked += 1
					break
	# Events: passes, combinations, runs.
	var completes := s.events_of("pass_complete")
	var one_two := 0
	var triangles := 0
	for i in completes.size():
		var a: Dictionary = completes[i]
		for j in range(i + 1, completes.size()):
			var b: Dictionary = completes[j]
			if float(b.t) - float(a.t) > 8.0:
				break
			if b.team != a.team:
				break
			if int(b.player) == int(a.to) and int(b.to) == int(a.player) and float(b.t) - float(a.t) <= 4.0:
				one_two += 1
			if int(b.player) == int(a.to) and int(b.to) != int(a.player):
				for k in range(j + 1, completes.size()):
					var e: Dictionary = completes[k]
					if float(e.t) - float(a.t) > 8.0 or e.team != a.team:
						break
					if int(e.player) == int(b.to) and int(e.to) == int(a.player):
						triangles += 1
					break
			break
	var combos := {}
	for e in s.events_of("combination"):
		combos[e.kind] = int(combos.get(e.kind, 0)) + 1
	var runs := {}
	for e in s.events_of("run_started"):
		runs[e.kind] = int(runs.get(e.kind, 0)) + 1
	for e in s.events_of("depth_run"):
		runs["depth_" + String(e.kind)] = int(runs.get("depth_" + String(e.kind), 0)) + 1
	var to_fwd := 0
	for e in completes:
		if s.player(int(e.to)).role == "FWD":
			to_fwd += 1
	var child_passes := 0
	var child_received := 0
	if child_role != "":
		var me := m.human()
		for e in s.events_of("pass"):
			if int(e.get("to", -1)) == me.id:
				child_passes += 1
		for e in completes:
			if int(e.to) == me.id:
				child_received += 1
	var att := maxf(c.attack, 1.0)
	var label := "AI" if child_role == "" else "CHILD_" + child_role
	print("%s seed=%d fwd_ahead=%.0f%% fwd_opp_half=%.0f%% def_behind_fwd=%.0f%% wide_on_side=%.0f%% anchor_gap=%.1fm options=%.2f safe=%.2f no_option=%.0f%% two_angles=%.0f%% fwd_open=%.0f%% support_3_12m=%.0f%% bunch3=%.1f%% near_ball=%.2f" % [
		label, seed, 100.0 * c.fwd_ahead / maxf(c.fwd_n, 1.0), 100.0 * c.fwd_opp_half / maxf(c.fwd_n, 1.0), 100.0 * c.def_behind / att,
		100.0 * c.wide_ok / maxf(c.wide_n, 1.0), c.anchor_sum / maxf(c.anchor_n, 1.0), c.options_sum / att,
		c.safe_sum / att, 100.0 * c.options_zero / att, 100.0 * c.triangle / att, 100.0 * c.fwd_open / maxf(c.fwd_ticks, 1.0), 100.0 * c.support_ok / att, 100.0 * c.bunch3 / maxf(c.play * 2.0, 1.0),
		c.near_ball_sum / maxf(c.play, 1.0)])
	print("%s seed=%d press_gap=%.1fm cover=%.0f%% marked=%.0f%% press_after_loss=%s transition_6m=%s one_two=%d triangles=%d combos=%s runs=%s" % [
		label, seed, c.press_sum / maxf(c.defend, 1.0), 100.0 * c.cover_ok / maxf(c.defend, 1.0),
		100.0 * c.marked / maxf(c.threats, 1.0), _stats(press_times), _stats(transitions), one_two, triangles, combos, runs])
	print("%s seed=%d passes=%d/%d shots=%d goals=%d styles=%s/%s to_fwd=%d child_fwd_ahead=%.0f%% child_fwd_opp_half=%.0f%% child_open=%.0f%% child_passes=%d child_received=%d hash=%d" % [
		label, seed, completes.size(), s.events_of("pass").size(), s.events_of("shot").size(), s.score[0] + s.score[1], _style(s.players[1]), _style(s.players[6]), to_fwd, 100.0 * c.kid_ahead / maxf(c.kid_n, 1.0), 100.0 * c.kid_half / maxf(c.kid_n, 1.0),
		100.0 * c.child_open / maxf(c.child_ticks, 1.0), child_passes, child_received, s.state_hash()])
	var away_done := 0
	for e in s.events_of("pass_complete"):
		if s.player(int(e.to)).team == 1:
			away_done += 1
	print("AWAY seed=%d style=%s away_press_gap=%.2fm away_width=%.2fm away_passes=%d" % [seed, _style(s.players[6]),
		c.away_press / maxf(c.away_defend, 1.0), c.away_width / maxf(c.away_width_n, 1.0), away_done])


func _stats(values: Array[float]) -> String:
	if values.is_empty():
		return "-"
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for v in values:
		total += v
	return "moy %.1f med %.1f n %d" % [total / values.size(), sorted[sorted.size() / 2], values.size()]
