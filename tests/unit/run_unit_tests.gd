extends SceneTree
## Headless unit test runner.
## Usage, from the project folder:
##   <Godot console exe> --headless --path . -s res://tests/unit/run_unit_tests.gd
## Exit code 0 when every test passes, 1 otherwise.

const SUITES: Array[String] = [
	"res://tests/unit/sim/test_ball_physics.gd",
	"res://tests/unit/sim/test_tactical_engine.gd",
	"res://tests/unit/sim/test_team_brain.gd",
	"res://tests/unit/sim/test_ai_coherence.gd",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var passed := 0
	var failed := 0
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
			suite.call("before_each")
			suite.call(name)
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
