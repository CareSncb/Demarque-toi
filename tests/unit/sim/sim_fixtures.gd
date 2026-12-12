extends RefCounted
## Factories for simulation tests: a match state with players placed by hand.


## A state with the default rules and the given players.
## Each spec: {team, role, pos} (role "GK" makes a keeper).
static func state_with(specs: Array) -> MatchState:
	var state := MatchState.new()
	state.cfg = SimConfig.load_default()
	state.rng.seed = 1
	for spec: Dictionary in specs:
		var p := SimPlayer.new()
		p.id = state.players.size()
		p.team = int(spec["team"])
		p.role = String(spec.get("role", "LEFT"))
		p.is_keeper = p.role == "GK"
		p.pos = spec["pos"]
		p.target = p.pos
		p.skill = 0.6
		p.max_speed = 5.0
		p.reaction = 0.3
		state.players.append(p)
	return state


## A full match manager, all players AI.
static func match(seed: int) -> MatchManager:
	var manager := MatchManager.new()
	manager.setup(seed)
	return manager
