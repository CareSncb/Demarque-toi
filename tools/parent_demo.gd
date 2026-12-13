extends SceneTree
## QA only (captures of the parent area): plays real matches without display and
## saves them in a history, as if they had been played over several weeks.
## The child's player follows the team's plan part of the time (a little more
## each week) and stands still the rest; everything else is the real match,
## coach and statistics. Only the dates are moved back (one week per pair).
##   godot --headless --path . -s res://tools/parent_demo.gd -- --out=user://history.json [--weeks=4] [--per_week=2] [--seconds=180]

func _args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var parts := arg.substr(2).split("=", true, 1)
			out[parts[0]] = parts[1]
	return out


func _play(seed: int, follow_share: float, seconds: float) -> Dictionary:
	var m := MatchManager.new()
	m.setup(seed, "LEFT")
	var coach := EducationalFeedback.new(m)
	var stats := MatchStatistics.new()
	m.controller.active = true
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var following := false
	var dt := m.cfg.t("fixed_dt")
	for i in int(seconds / dt):
		if i % 90 == 0:
			following = rng.randf() < follow_share
		var me := m.human()
		if following and m.state.carrier_id != me.id:
			var aim := m.ai.target_for(me, m.brains[0], me.target)
			var gap: Vector2 = aim.get("point", me.pos) - me.pos
			m.controller.set_move(gap.normalized() if gap.length() > 0.3 else gap / 0.3)
		elif m.state.carrier_id == me.id and i % 20 == 0:
			var best := -INF
			var target := me.pos
			for o in m.ai.score_options(me):
				if String(o["kind"]) == "pass" and float(o["value"]) > best:
					best = float(o["value"])
					target = m.state.player(int(o["to"])).pos
			m.controller.request_pass(target)
		elif not following:
			m.controller.set_move(Vector2.ZERO)
		m.step(dt)
		coach.step(dt)
		stats.watch(m, coach)
	var entry := MatchHistory.entry_for(stats.summary(coach), m.state, 0, "LEFT", "debutant", "Léa")
	return entry


func _init() -> void:
	var a := _args()
	var history := MatchHistory.new()
	history.path = String(a.get("out", "user://parent_demo_history.json"))
	var weeks := int(a.get("weeks", "4"))
	var per_week := int(a.get("per_week", "2"))
	var seconds := float(a.get("seconds", "180"))
	var now := Time.get_unix_time_from_system()
	var opponents := ["", "RENARDS", "", "ABEILLES"]
	var n := 0
	for w in weeks:
		for k in per_week:
			var share := 0.25 + 0.6 * float(w) / maxf(1.0, weeks - 1.0)
			var entry := _play(11 + n * 7, share, seconds)
			var days_back := (weeks - 1 - w) * 7 + (per_week - 1 - k) * 2
			entry["date"] = Time.get_date_string_from_unix_time(int(now) - days_back * 86400)
			var opponent: String = opponents[n % opponents.size()]
			if not opponent.is_empty():
				entry["opponent"] = opponent
				entry["cup"] = "bronze"
			history.add(entry)
			print("match ", n, " ", entry["date"], " follow ", snappedf(share, 0.01), " overall ", entry["overall"],
				" errors ", (entry["errors"] as Array).size(), " score ", entry["score"])
			n += 1
	quit()
