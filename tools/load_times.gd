extends SceneTree
## Load times of the main screens, with real rendering (not headless):
## from creating the screen to its first two drawn frames.
##   godot --path . -s res://tools/load_times.gd

const PREFIX := "user://load_times_"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	for round in 2:
		await _time("home", func() -> Node: return HomeScreen.new())
		await _time("player", func() -> Node:
			var s := PlayerScreen.new()
			s.save.path = PREFIX + "profile.json"
			s.trophies.path = PREFIX + "trophies.json"
			return s)
		await _time("match", func() -> Node:
			var s: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
			for k: String in ["save", "moments", "history", "trophies", "championship"]:
				s.get(k).path = PREFIX + k + ".json"
			s.configure("Léa", "LEFT", 7)
			return s)
	quit()


func _time(name: String, make: Callable) -> void:
	var started := Time.get_ticks_usec()
	var screen: Node = make.call()
	root.add_child(screen)
	var ready := Time.get_ticks_usec()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var drawn := Time.get_ticks_usec()
	print("%-7s ready %6.0f ms, first frames drawn %6.0f ms" % [name, (ready - started) / 1000.0, (drawn - started) / 1000.0])
	screen.free()
	await process_frame
