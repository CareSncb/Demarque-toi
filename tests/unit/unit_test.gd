extends RefCounted
## Base class for the headless unit tests (no add-on needed).
## A suite extends this file; every method named test_* is one test.
## Run all suites: see tests/unit/run_unit_tests.gd.

## Messages of failed assertions in the current test.
var failures: Array[String] = []
## The running SceneTree (for tests that add nodes).
var tree: SceneTree


## Called before each test; override to build fixtures.
func before_each() -> void:
	pass


func assert_true(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func assert_false(condition: bool, message: String) -> void:
	assert_true(not condition, message)


func assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func assert_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s (expected %.4f +- %.4f, got %.4f)" % [message, expected, tolerance, actual])


## Records a measured value in the output (observation, not a verdict).
func note(message: String) -> void:
	print("         · ", message)
