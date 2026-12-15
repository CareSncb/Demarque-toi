extends SceneTree
## Lot 27: what happens to shots at the goal frame, and how the ball travels.
## Plays AI matches (`--seeds=`, `--seconds=`), counts shots, goals, woodwork
## hits and shots that cross the goal line close to a post or the bar.
##   godot --headless --path . -s res://tools/measure_ball.gd -- --seeds=7,21,99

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
		print("BALL seed=%d %s" % [seed, row])
		for k: String in row:
			total[k] = float(total.get(k, 0.0)) + float(row[k])
	print("BALL total %s" % total)
	print("BALL roll 10 m/s: %s" % _roll(10.0))
	print("BALL chip: %s" % _chip())
	quit()


func _match(seed: int) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "", Difficulty.load_default().sim_config(2))
	var s := m.state
	var dt := m.cfg.t("fixed_dt")
	var near_frame := 0
	var last := s.ball.pos
	var last_h := 0.0
	for _i in int(float(_args.get("seconds", "240")) / dt):
		m.step(dt)
		var b := s.ball
		# Crossing of a goal line this step: where (interpolated).
		if absf(last.x) <= m.cfg.half_length and absf(b.pos.x) > m.cfg.half_length and not s.pending_shot.is_empty():
			var t := (m.cfg.half_length - absf(last.x)) / maxf(0.0001, absf(b.pos.x - last.x))
			var y := absf(lerpf(last.y, b.pos.y, t))
			var h := lerpf(last_h, b.height, t)
			var half := m.cfg.goal_width * 0.5
			if absf(y - half) < 0.2 and h < m.cfg.goal_height + 0.2 or absf(h - m.cfg.goal_height) < 0.2 and y < half + 0.2:
				near_frame += 1
		last = b.pos
		last_h = b.height
	var posts := 0
	var bars := 0
	for e in s.events_of("woodwork"):
		if e.kind == "post":
			posts += 1
		else:
			bars += 1
	var curled := 0
	for e in s.events_of("shot"):
		curled += int(e.get("curl", false))
	return {"curled": curled, "shots": s.events_of("shot").size(), "goals": s.events_of("goal").size(), "missed": s.events_of("shot_missed").size(),
		"saves": s.events_of("save").size(), "posts": posts, "bars": bars, "near_frame": near_frame, "hash": s.state_hash() % 100000}


## Distance and time for a ground pass at `speed` to stop.
func _roll(speed: float) -> String:
	var cfg := SimConfig.load_default()
	var b := BallPhysics.new()
	b.kick(Vector2.RIGHT, speed)
	var t := 0.0
	while b.speed() > 0.05 and t < 20.0:
		b.step(cfg.t("fixed_dt"), cfg)
		t += cfg.t("fixed_dt")
	return "%.1f m in %.1f s" % [b.pos.x, t]


## A lofted ball: first bounce, bounces, where it settles.
func _chip() -> String:
	var cfg := SimConfig.load_default()
	var b := BallPhysics.new()
	b.kick(Vector2.RIGHT, 12.0, 6.0)
	var t := 0.0
	var first := -1.0
	var bounces := 0
	var was_air := true
	while (b.speed() > 0.05 or b.is_airborne()) and t < 20.0:
		b.step(cfg.t("fixed_dt"), cfg)
		t += cfg.t("fixed_dt")
		if b.height <= 0.0 and was_air:
			bounces += 1
			if first < 0.0:
				first = b.pos.x
		was_air = b.is_airborne()
	return "first bounce %.1f m, %d bounces, stops at %.1f m after %.1f s" % [first, bounces, b.pos.x, t]
