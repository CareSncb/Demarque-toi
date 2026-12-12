extends SceneTree
## Prints support values around a receiver hidden behind an opponent (debug aid).

func _initialize() -> void:
	var Fx := load("res://tests/unit/sim/sim_fixtures.gd")
	var state: MatchState = Fx.state_with([
		{"team": 0, "pos": Vector2(-5, 0)},
		{"team": 0, "pos": Vector2(5, 0)},
		{"team": 1, "pos": Vector2(1, 0)},
	])
	var engine := TacticalEngine.new(state)
	var me := state.players[1]
	for point: Vector2 in [Vector2(5, 0), Vector2(5, 3), Vector2(5, 6), Vector2(3, 6), Vector2(7, 4), Vector2(2, 7)]:
		var v := engine.support_value(me, point, Vector2(-5, 0), me.pos)
		print(point, " ", JSON.stringify(v))
	quit()
