extends "res://tests/unit/unit_test.gd"
## Lot 31: teammates shout at the right moments (from the match events, view
## side only), never two at once, and the shouts exist as sound files.


## Plays `seconds` of a match with an AI-driven child and gives every event to
## a TeammateCalls. Returns [calls, final state hash].
func _play(seed: int, seconds: float, with_calls: bool) -> Array:
	var m := MatchManager.new()
	m.setup(seed, "FWD", Difficulty.load_default().sim_config(2), "auto")
	var calls := TeammateCalls.new()
	var seen := 0
	var dt := m.cfg.t("fixed_dt")
	while m.state.clock < seconds:
		m.step(dt)
		while seen < m.state.events.size():
			if with_calls:
				calls.react(m.state.events[seen], m.state, m.human().id)
			seen += 1
	return [calls.made, m.state.state_hash()]


func test_teammates_shout_at_the_right_moments() -> void:
	var tune := GameData.read("audio.json")
	var kinds := {}
	var total := 0
	for seed: int in [3, 7, 11]:
		var made: Array = _play(seed, 120.0, true)[0]
		total += made.size()
		var last := -INF
		for c: Dictionary in made:
			kinds[c.call] = int(kinds.get(c.call, 0)) + 1
			assert_true(float(c.t) - last >= float(tune["call_gap"]) - 0.001, "one shout at a time (%.2f after %.2f)" % [c.t, last])
			last = float(c.t)
			assert_true(float(c.pitch) >= 0.9 and float(c.pitch) <= 1.15, "a child's voice")
	note("3 x 120 s: %d shouts %s" % [total, str(kinds)])
	assert_true(total >= 6, "teammates do shout")
	assert_true(total <= 3 * 120 / 2.5, "but not all the time")
	assert_true(kinds.size() >= 3, "several different shouts")


func test_shouts_do_not_change_the_match() -> void:
	assert_eq(_play(7, 40.0, true)[1], _play(7, 40.0, false)[1], "same match with or without shouts")


func test_each_case_gives_its_shout() -> void:
	var m := MatchManager.new()
	m.setup(7, "FWD", Difficulty.load_default().sim_config(2), "manual")
	var child := m.human()
	var mate: SimPlayer = null
	for p in m.state.players:
		if p.team == child.team and p.id != child.id and p.role != "GK":
			mate = p
	var calls := TeammateCalls.new()
	m.state.carrier_id = -1
	var out := calls.react({"t": 10.0, "type": "depth_run", "team": child.team, "player": mate.id, "kind": "depth"}, m.state, child.id)
	assert_eq(String(out[0].call), "ici", "a run without the ball: 'Ici !'")
	m.state.carrier_id = child.id
	out = calls.react({"t": 20.0, "type": "depth_run", "team": child.team, "player": mate.id, "kind": "depth"}, m.state, child.id)
	assert_eq(String(out[0].call), "devant", "a run while the child has the ball: 'Devant !'")
	out = calls.react({"t": 21.0, "type": "depth_run", "team": child.team, "player": mate.id, "kind": "depth"}, m.state, child.id)
	assert_true(out.is_empty(), "too soon after the last shout")
	child.pos = m.state.opp_goal(child.team) - Vector2(m.state.attack_sign(child.team) * 6.0, 0.0)
	out = calls.react({"t": 30.0, "type": "control", "team": child.team, "player": child.id}, m.state, child.id)
	assert_eq(String(out[0].call), "tire", "ball near the goal: 'Tire !'")
	calls.react({"t": 40.0, "type": "pass", "team": child.team, "player": child.id, "to": mate.id}, m.state, child.id)
	out = calls.react({"t": 40.8, "type": "control", "team": child.team, "player": mate.id}, m.state, child.id)
	assert_eq(String(out[0].call), "bravo", "a pass received: 'Bien joué !'")
	out = calls.react({"t": 50.0, "type": "goal", "team": 1 - child.team, "player": 0}, m.state, child.id)
	assert_eq(String(out[0].call), "pas_grave", "a goal against: encouragement")
	assert_true(float(out[0].t) > 50.0, "after a moment")
	out = calls.react({"t": 60.0, "type": "goal", "team": 1 - child.team, "player": 0}, m.state, -1)
	assert_true(out.is_empty(), "no child, no shouts")


func test_every_shout_has_its_sound() -> void:
	for key: String in GameData.read("audio.json")["calls"]:
		var path := "res://assets/audio/calls/%s.ogg" % key
		assert_true(ResourceLoader.exists(path), path)
		var stream := load(path) as AudioStream
		if stream != null:
			assert_true(stream.get_length() > 0.2 and stream.get_length() < 2.5, "%s lasts %.2f s" % [key, stream.get_length()])
	for name: String in ["bounce", "applause"]:
		assert_true(ResourceLoader.exists("res://assets/audio/%s.wav" % name), name)


func test_ambience_follows_the_game() -> void:
	var audio := AudioManager.new()
	audio.settings_path = "user://test_calls_settings.json"
	audio.speaker = func(_text: String) -> void: pass
	tree.root.add_child(audio)
	for _i in 120:
		audio.ambience_level(0.0, 1.0 / 30.0)
	var calm := audio._ambience.volume_db
	for _i in 120:
		audio.ambience_level(1.0, 1.0 / 30.0)
	var loud := audio._ambience.volume_db
	note("ambience %.1f dB calm, %.1f dB on a chance" % [calm, loud])
	assert_true(loud > calm + 6.0, "louder on a chance")
	audio.free()
