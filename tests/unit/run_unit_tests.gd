extends SceneTree
## Headless unit test runner.
## Usage, from the project folder:
##   <Godot console exe> --headless --path . -s res://tests/unit/run_unit_tests.gd
## Exit code 0 when every test passes, 1 otherwise.

const SUITES: Array[String] = [
	"res://tests/unit/sim/test_targeted_pass.gd",
	"res://tests/unit/sim/test_ball_physics.gd",
	"res://tests/unit/sim/test_tactical_engine.gd",
	"res://tests/unit/sim/test_team_brain.gd",
	"res://tests/unit/sim/test_ai_coherence.gd",
	"res://tests/unit/sim/test_duels.gd",
	"res://tests/unit/sim/test_dribbles.gd",
	"res://tests/unit/sim/test_team_play.gd",
	"res://tests/unit/sim/test_ball_frame.gd",
	"res://tests/unit/sim/test_keeper_play.gd",
	"res://tests/unit/analysis/test_position_analyzer.gd",
	"res://tests/unit/analysis/test_coach.gd",
	"res://tests/unit/analysis/test_coach_over_a_match.gd",
	"res://tests/unit/analysis/test_replay.gd",
	"res://tests/unit/modes/test_situations.gd",
	"res://tests/unit/view/test_mode_screens.gd",
	"res://tests/unit/stats/test_match_statistics.gd",
	"res://tests/unit/modes/test_championship.gd",
	"res://tests/unit/parent/test_parent_area.gd",
	"res://tests/unit/audio/test_audio.gd",
	"res://tests/unit/view/test_view_logic.gd",
	"res://tests/unit/view/test_screens.gd",
	"res://tests/unit/view/test_goal_replay.gd",
	"res://tests/unit/audio/test_teammate_calls.gd",
	"res://tests/unit/modes/test_daily_and_look.gd",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var passed := 0
	var failed := 0
	# The Audio autoload stays silent and keeps its settings apart during tests.
	var audio := root.get_node_or_null("Audio")
	if audio != null:
		audio.set("settings_path", "user://test_runner_settings.json")
		audio.set("settings", {"music": false, "sounds": false, "voice": false})
		audio.set("speaker", func(_text: String) -> void: pass)
	for path: String in SUITES:
		var script: GDScript = load(path)
		if script == null:
			printerr("LOAD FAILED ", path)
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var name := String(method.get("name", ""))
			if not name.begins_with("test_"):
				continue
			var suite: RefCounted = script.new()
			suite.set("tree", self)
			suite.call("before_each")
			await suite.call(name)
			var failures: Array = suite.get("failures")
			if failures.is_empty():
				passed += 1
				print("  ok   ", path.get_file().get_basename(), ".", name)
			else:
				failed += 1
				print("  FAIL ", path.get_file().get_basename(), ".", name)
				for message: Variant in failures:
					print("         - ", message)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
