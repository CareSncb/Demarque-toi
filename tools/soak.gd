extends SceneTree
## Stability run: full matches one after the other in the real match screen
## (the child's player played by the AI), then the memory, objects and nodes
## left after each one. A leak shows as numbers that keep growing.
##   godot --headless --path . -s res://tools/soak.gd -- --matches=3 [--seconds=<cap per match>]

const PREFIX := "user://soak_"

var _first := 0
var _verbose := false


func _initialize() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_first = int(args.get("first", "0"))
	_verbose = args.has("goals")
	_run.call_deferred(int(args.get("matches", "3")), float(args.get("seconds", "1300")))


func _run(matches: int, cap: float) -> void:
	await process_frame
	print("soak start: static %.1f MB, objects %d, nodes %d, orphans %d" % _numbers())
	for i in range(_first, _first + matches):
		var started := Time.get_ticks_msec()
		var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
		screen.save.path = PREFIX + "profile.json"
		screen.moments.path = PREFIX + "moments.dat"
		screen.history.path = PREFIX + "history.json"
		screen.trophies.path = PREFIX + "trophies.json"
		screen.championship.path = PREFIX + "league.json"
		screen.configure("Léa", ["LEFT", "FWD", "DEF", "RIGHT", "GK"][i % 5], 1000 + i * 37)
		root.add_child(screen)
		screen.time_scale = 1.0
		screen.follow_team = true
		var frames := 0
		var replays := 0
		var was_replay := false
		while frames < int(cap * 30.0):
			if screen.bubble.waiting:
				screen.resume_correction()
			if paused:
				paused = false
			screen._process(1.0 / 30.0)
			frames += 1
			var in_replay := screen.replay != null
			if in_replay and not was_replay:
				replays += 1
			was_replay = in_replay
			if screen._live == null and screen.manager.state.finished or (screen.manager.state.finished and screen.replay == null):
				break
		var s := screen.manager.state
		if _verbose:
			print("  level %d, child %s" % [screen.level_index, screen.manager.human().role])
			for g in s.events_of("goal"):
				var who := s.player(int(g.player))
				print("    %.1f team %d by %s own=%s" % [g.t, g.team, who.role, g.own_goal])
		print("match %d: %s %d-%d, clock %.0f s, %d frames, %d replays, %.1f s of computer time" % [i + 1,
			screen.manager.human().role, s.score[0], s.score[1], s.clock, frames, replays,
			(Time.get_ticks_msec() - started) / 1000.0])
		screen.free()
		await process_frame
		await process_frame
		print("  after: static %.1f MB, objects %d, nodes %d, orphans %d" % _numbers())
	for path: String in ["profile.json", "moments.dat", "history.json", "trophies.json", "league.json"]:
		if FileAccess.file_exists(PREFIX + path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFIX + path))
	quit()


func _numbers() -> Array:
	return [OS.get_static_memory_usage() / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]
