extends SceneTree
## Lot 28: what the keepers do. AI matches (`--seeds=`, `--seconds=`).
## Shots, saves (held / parried), goals, dives; how much of the goal the
## keeper leaves open to a carrier in range; crosses into the area and who
## wins them; keeper distribution (hand / foot, kept by his team).
##   godot --headless --path . -s res://tools/measure_keepers.gd -- --seeds=7,21,99

var _args := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1]
	var seeds: Array[int] = []
	for item: String in String(_args.get("seeds", "7,21,99")).split(","):
		seeds.append(int(item))
	var total := {}
	for seed in seeds:
		var row := _match(seed)
		print("KEEP seed=%d %s" % [seed, row])
		for k: String in row:
			total[k] = float(total.get(k, 0.0)) + float(row[k])
	var n := float(seeds.size())
	print("KEEP total %s" % total)
	print("KEEP summary save_pct=%.0f%% open_goal=%.0f%% cross_claimed=%d/%d cross_attack=%d distrib_kept=%.0f%%" % [
		100.0 * total.saves / maxf(1.0, total.saves + total.goals), 100.0 * total.open_sum / maxf(1.0, total.open_n),
		total.cross_keeper, total.crosses, total.cross_attack, 100.0 * total.distrib_kept / maxf(1.0, total.distrib)])
	quit()


## Fraction of the goal mouth, seen from `from`, not covered by the keeper's reach.
static func open_fraction(from: Vector2, goal: Vector2, half_width: float, keeper: Vector2, reach: float) -> float:
	var a := (Vector2(goal.x, -half_width) - from).angle()
	var b := (Vector2(goal.x, half_width) - from).angle()
	var low := minf(a, b)
	var high := maxf(a, b)
	if high - low > PI:
		var t := low
		low = high
		high = t + TAU
	var to_keeper := keeper - from
	var k := to_keeper.angle()
	while k < low - PI:
		k += TAU
	while k > low + PI:
		k -= TAU
	var spread := asin(clampf(reach / maxf(reach, to_keeper.length()), 0.0, 1.0))
	var covered := maxf(0.0, minf(high, k + spread) - maxf(low, k - spread))
	return 1.0 - covered / maxf(0.0001, high - low)


func _match(seed: int) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "", Difficulty.load_default().sim_config(2))
	var s := m.state
	var cfg := m.cfg
	var dt := cfg.t("fixed_dt")
	var row := {"shots": 0, "goals": 0, "saves": 0, "held": 0, "dives": 0, "open_sum": 0.0, "open_n": 0,
		"crosses": 0, "cross_keeper": 0, "cross_defence": 0, "cross_attack": 0, "distrib": 0, "distrib_kept": 0}
	var cross_team := -1  # defending team of the cross in flight
	var cross_touch := -1
	var distrib_team := -1
	var distrib_at := -1.0
	for _i in int(float(_args.get("seconds", "240")) / dt):
		var before_touch := s.last_touch_id
		m.step(dt)
		if not s.in_play():
			cross_team = -1
			continue
		var b := s.ball
		var c := s.carrier()
		# Angle closing: an opponent with the ball within 12 m, in front of goal.
		if c != null and not c.is_keeper:
			var defending := 1 - c.team
			var goal := s.own_goal(defending)
			if c.pos.distance_to(goal) < 12.0 and absf(c.pos.x) < cfg.half_length - 0.5:
				var k := s.keeper(defending)
				row.open_sum += open_fraction(c.pos, goal, cfg.goal_width * 0.5, k.pos, cfg.t("keeper_set_reach"))
				row.open_n += 1
		# Crosses: a ball in the air (above 0.8 m) entering the defending area.
		if cross_team < 0 and b.height > 0.8 and s.last_touch_team >= 0 and c == null:
			var defending := 1 - s.last_touch_team
			if s.in_own_area(defending, b.pos) and b.vel.x * s.attack_sign(defending) < 0.0:
				cross_team = defending
				cross_touch = s.last_touch_id
				row.crosses += 1
		elif cross_team >= 0 and s.last_touch_id != cross_touch and s.last_touch_id >= 0:
			var who := s.player(s.last_touch_id)
			if who.team == cross_team:
				if who.is_keeper:
					row.cross_keeper += 1
				else:
					row.cross_defence += 1
			else:
				row.cross_attack += 1
			cross_team = -1
		elif cross_team >= 0 and b.height <= 0.0 and not s.in_own_area(cross_team, b.pos):
			cross_team = -1
		# Keeper distribution: does his team still have the ball 4 s later?
		if before_touch >= 0 and s.player(before_touch).is_keeper and s.last_touch_id != before_touch and distrib_at < 0.0:
			pass
		if c != null and c.is_keeper and distrib_at < 0.0:
			distrib_team = c.team
		elif distrib_team >= 0 and c == null and distrib_at < 0.0 and s.last_touch_id >= 0 and s.player(s.last_touch_id).is_keeper:
			distrib_at = s.clock
			row.distrib += 1
		if distrib_at >= 0.0 and s.clock - distrib_at >= 4.0:
			var owner := s.carrier()
			if owner != null and owner.team == distrib_team or (owner == null and s.last_touch_team == distrib_team):
				row.distrib_kept += 1
			distrib_at = -1.0
			distrib_team = -1
	row.shots = s.events_of("shot").size()
	row.goals = s.events_of("goal").size()
	row.dives = s.events_of("dive").size()
	for e in s.events_of("save"):
		row.saves += 1
		row.held += int(not e.get("parried", false))
	return row
