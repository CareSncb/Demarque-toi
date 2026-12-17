extends "res://tests/unit/unit_test.gd"
## The screens build and run without errors (headless smoke checks).


func test_match_screen_builds_and_follows_the_simulation() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_view_trophies.json"
	screen.championship.path = "user://test_view_league.json"
	screen.configure("Léa", "FWD", 4)
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	assert_eq(screen.avatars.size(), 10, "ten footballers on screen")
	var me := screen.manager.human()
	assert_eq(me.role, "FWD", "the child plays the chosen position")
	screen.forced_stick = Vector2(0, -1)
	for _i in 120:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 60.0)
	assert_true(screen.manager.state.clock > 1.9, "the match runs while the screen is shown")
	var avatar := screen.avatars[me.id]
	var shown := Vector2(avatar.position.x, avatar.position.z)
	var view := screen.buffer.sample(screen.view_time)
	assert_true(shown.distance_to((view["pos"] as PackedVector2Array)[me.id]) < 0.01, "the avatar stands where the simulation says")
	assert_true(screen.ring.position.distance_to(avatar.position) < 0.1, "the yellow ring is under the child's player")
	assert_true(screen.manager.controller.active, "the joystick took control of the child's player")
	screen.free()


func test_the_coach_draws_its_corrections_on_the_pitch() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_view_trophies.json"
	screen.championship.path = "user://test_view_league.json"
	screen.configure("Léa", "LEFT", 4)
	tree.root.add_child(screen)
	var ideal := Vector2(3.0, -6.0)
	screen.coach.hint_changed.emit({"ideal": ideal, "zone": 1.2, "code": "hidden", "level": 1, "mark_id": -1})
	screen.coach.message.emit("Démarque-toi !", 1, "prompt")
	for _i in 20:
		screen.render(1.0 / 30.0)
		screen.bubble._process(1.0 / 30.0)
	assert_true(screen.marker.is_showing(), "the circle is drawn")
	var circle: Node3D = screen.marker.get_node("IdealCircle")
	assert_true(Vector2(circle.global_position.x, circle.global_position.z).distance_to(ideal) < 0.01, "at the recommended place")
	assert_eq(screen.bubble.current_text(), "Démarque-toi !", "the prompt is shown")
	var frozen := screen.manager.state.clock
	screen._process(0.5)
	assert_true(tree.paused and screen.bubble.waiting and not screen.pad_playing(), "coach freezes match")
	assert_eq(screen.manager.state.clock, frozen, "clock frozen")
	screen.bubble.resume_button.pressed.emit()
	assert_false(tree.paused or screen.bubble.waiting, "resume from correction")
	screen.coach.message.emit("Bravo !", 0, "praise")
	assert_false(tree.paused, "praise is non-blocking")
	screen.coach.hint_changed.emit({})
	for _i in 30:
		screen.render(1.0 / 30.0)
	assert_false(screen.marker.is_showing(), "the circle goes away when the error is fixed")
	screen.free()


func test_the_card_pauses_the_game_until_understood() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_view_trophies.json"
	screen.championship.path = "user://test_view_league.json"
	screen.configure("Léa", "LEFT", 4)
	tree.root.add_child(screen)
	var record := {"kind": "position", "code": "man_free", "level": 3,
		"snapshot": screen.coach.snapshot(Vector2(-8, -4))}
	screen._open_card({"record": record, "text": "Ton adversaire est tout seul.", "consequence": "Et ton adversaire a pu tirer."})
	assert_true(tree.paused, "the game waits while the card is open")
	assert_true(screen.card.visible, "the card is shown")
	assert_eq(screen.card.diagram.label_better, GameData.text("coach.card_better"), "a placement error shows the better place")
	screen.card.understood_button().pressed.emit()
	assert_false(tree.paused, "J'ai compris goes back to the match")
	assert_false(screen.card.visible, "and closes the card")
	screen.free()


func test_the_card_moment_can_be_replayed_while_the_match_waits() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.trophies.path = "user://test_view_trophies.json"
	screen.championship.path = "user://test_view_league.json"
	screen.configure("Léa", "LEFT", 11)
	tree.root.add_child(screen)
	var dt := screen.manager.cfg.t("fixed_dt")
	screen.manager.controller.active = true
	for _i in int(20.0 / dt):
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(dt)
	var live := screen.manager
	var clock := live.state.clock
	var record := {"kind": "position", "code": "hidden", "level": 3, "t": clock - 5.0, "since": clock - 6.0,
		"ideal": [0.0, 0.0], "snapshot": screen.coach.snapshot(Vector2.ZERO)}
	screen._open_card({"record": record, "text": "Démarque-toi.", "consequence": ""})
	assert_true(screen.card.replay_button("watch").visible, "the moment is kept: it can be watched again")
	var before := live.state.state_hash()
	screen.card.replay_button("watch").pressed.emit()
	assert_true(screen.replay != null and screen.manager != live, "the replay plays in its own match")
	assert_false(tree.paused, "the replay moves")
	assert_false(screen.card.visible, "the card makes room for the replay")
	for _i in 30:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(dt)
	assert_true(screen.replay.manager.state.clock > float(screen.replay.t_from), "the replay advances")
	screen._skip_button.pressed.emit()
	assert_true(screen.replay == null and screen.manager == live, "Passer comes back to the real match")
	assert_true(screen.card.visible, "and to the card")
	assert_eq(screen.card.result_text(), "", "watching gives no result")
	screen.card.replay_button("play").pressed.emit()
	for _i in 30:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(dt)
	screen._skip_button.pressed.emit()
	assert_false(screen.card.result_text().is_empty(), "playing it again gives a result")
	assert_eq(int(screen.coach.stats["replays"]), 1, "the replay is counted")
	assert_eq(live.state.state_hash(), before, "the real match did not move during the replays")
	screen.card.understood_button().pressed.emit()
	assert_false(tree.paused, "J'ai compris goes back to the match")
	screen.free()


func test_home_screen_saves_the_choice() -> void:
	var home := HomeScreen.new()
	home.save.path = "user://test_home_profile.json"
	tree.root.add_child(home)
	var chosen := []
	home.play_requested.connect(func(child: String, role: String) -> void: chosen.append([child, role]))
	home.name_edit.text = "Noé"
	home.picker.select("DEF")
	home.play_button.pressed.emit()
	assert_eq(chosen.size(), 1, "JOUER starts a match")
	assert_eq(chosen[0], ["Noé", "DEF"], "with the typed name and the chosen position")
	assert_eq(home.save.load_profile()["role"], "DEF", "the choice is remembered")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(home.save.path))
	home.free()


func test_boot_meets_the_ball_on_the_contact_frame() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 11)
	screen.save.path = "user://contact_profile.json"
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	var checked := {}
	# Allow up to three minutes for a shot, stop as soon as all contacts were observed.
	for step in 10800:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 60.0)
		for a in screen.avatars:
			if a.gesture.is_empty() or a.gesture["variant"] == "":
				continue
			var action := String(a.gesture["action"])
			if checked.has(action) or absf(screen.view_time - a.gesture["contact_at"]) > 0.001:
				continue
			var shoe := a.rig.anchor_position(str(a.gesture["foot"]) + "_foot")
			var gap := shoe.distance_to(screen.ball_node.position) - GameData.view("ball_radius")
			note("%s gap to ball surface %.3fm" % [action, gap])
			assert_true(gap >= -0.01 and gap < 0.08, "boot close to ball")
			checked[action] = true
		if checked.size() == 3:
			break
	assert_eq(checked.size(), 3, "pass, control, shot sampled on real skeletons")
	screen.free()


func test_skill_button_leaves_shoot_and_pass_available() -> void:
	var controls := TouchControls.new()
	tree.root.add_child(controls)
	controls.show_buttons(false, true)
	var tackle := controls._buttons["tackle"] as Button
	assert_true(tackle.visible and tackle.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "challenge on press")
	controls.show_buttons(false, false, "", false, false, true)
	var early := controls._buttons["shoot"] as Button
	assert_true(early.visible and early.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "shoot before receiving")
	controls.show_buttons(false, false)
	assert_false(early.visible, "early shot disappears with the pass")
	for skill: String in ["shield", "feint"]:
		controls.show_buttons(true, false, skill)
		controls._process(0.016)
		var gesture := controls._buttons["tackle"] as Button
		for action: String in ["pass", "shoot"]:
			var other := controls._buttons[action] as Button
			assert_true(gesture.visible and other.visible and not gesture.get_rect().intersects(other.get_rect()), "skill leaves " + action + " accessible")
	var shoot := controls._buttons["shoot"] as Button
	var area := shoot.get_rect()
	controls.clear_sightlines(Vector2.ZERO, area.get_center())
	assert_true(shoot.modulate.a < 0.3 and shoot.get_rect() == area, "see through the button without losing its hit area")
	controls.free()


func test_camera_keeps_opposite_corners_visible() -> void:
	var camera := MatchCamera.new()
	tree.root.add_child(camera)
	camera.setup()
	var cfg := SimConfig.load_default()
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var ball := Vector2(cfg.half_length * side, cfg.half_width * end)
			camera.follow(ball, -ball, 0.016, -ball, 1.0)
			for point: Vector2 in [ball, -ball]:
				var pixel := camera.unproject_position(Vector3(point.x, 0, point.y))
				assert_true(camera.get_viewport().get_visible_rect().has_point(pixel), "both corners remain visible")
	camera.free()


func test_goal_ripple_and_slow_motion_are_temporary() -> void:
	var m := MatchManager.new()
	m.setup(7)
	var ground := PitchBuilder.build(m.cfg)
	var effects := preload("res://src/view/field_effects.gd").new()
	ground.add_child(effects)
	tree.root.add_child(ground)
	effects.setup(ground)
	effects.record({"type": "goal", "team": 0, "t": 12.0}, m.state)
	var ball := effects.display(Vector3.ZERO, 12.1, 0.016)
	assert_true(ball.x > m.cfg.half_length and effects.goal_focus(12.1) > 0.5, "goal camera and impact")
	assert_true(absf(float(effects._nets[1].get_shader_parameter("ripple"))) > 0.01, "net moves")
	effects.display(Vector3.ZERO, 14.0, 0.016)
	assert_eq(effects.goal_focus(14.0), 0.0, "back to game speed")
	assert_eq(float(effects._nets[1].get_shader_parameter("ripple")), 0.0, "net settles")
	ground.free()


func test_keeper_contact_only_on_confirmed_save() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 11)
	screen.save.path = "user://keeper_contact_profile.json"
	tree.root.add_child(screen)
	var k := screen.avatars[screen.manager.state.keeper(1).id]
	assert_true(k._keeper, "goalkeeper has a distinct stance")
	var ball := k.gloves() + Vector3.RIGHT * 0.35
	k.update_actions(2.0)
	assert_eq(k.save_contact(ball), ball, "missed ball untouched")
	k.register_save(2.0, false)
	assert_true(k.save_contact(ball).is_equal_approx(k.gloves()), "catch at gloves")
	k.register_save(2.0, true)
	var hit := k.save_contact(ball)
	assert_true(hit.distance_to(ball) > 0.01, "parry at palm")
	k.update_actions(2.09)
	assert_eq(k.save_contact(ball), ball, "rebound released")
	k.clear_actions()
	k.update_actions(2.0)
	assert_eq(k.save_contact(ball), ball, "no stale catch after seeking")
	screen.free()


func test_blink_and_running_balance() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 11)
	screen.save.path = "user://run17_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[4]
	var b := screen.avatars[3]
	var open := a.rig.face_decal.texture_albedo
	var painted := FacePainter.painted_count
	var moment := a._blink_period * (1.0 - a._rhythm) - 0.04
	for player in [a, b]:
		player.clear_actions()
		player.update_actions(moment)
		player.animate(Vector3.FORWARD)
	assert_true(a.rig.blinking and not b.rig.blinking, "independent eyelids")
	assert_eq(FacePainter.painted_count, painted, "no painting during blink")
	for frame in range(1, 61):
		a.update_actions(moment + frame / 60.0)
		var velocity := Vector2.RIGHT * (5.0 if frame < 31 else 1.0)
		a.show_motion(Vector2(frame * 0.04, 0), Vector2.RIGHT, velocity)
		a.animate(Vector3(4, 0, 0))
		assert_true(a.rig.anchor_position("head").is_finite(), "head moves continuously")
		assert_true(a.rig._bone_world("hand_l").is_finite(), "finite arm pose")
		if frame == 7:
			assert_true(a._drive > 0.0, "lean into acceleration")
		if frame == 34:
			assert_true(a._drive < 0.0, "counterbalance braking")
	assert_true(a.rig.face_decal.texture_albedo == open, "face restored")
	a.rig.set_expression("joy")
	a.rig.blink(true)
	assert_false(a.rig.blinking, "celebration takes priority")
	screen.free()


func test_local_runner_advances_between_simulation_steps() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 11)
	screen.save.path = "user://runner18_test.json"
	tree.root.add_child(screen)
	var m := screen.manager
	var p := m.human()
	m.state.restart = {}
	m.state.clock = 4.0
	p.pos = Vector2.ZERO
	p.vel = Vector2.RIGHT * 4.0
	p.must_pass = false
	m.controller.set_move(Vector2.RIGHT)
	var original := MatchSnapshot.capture(m)
	var dt := m.cfg.t("fixed_dt")
	var half := screen.local_motion(p, dt * 0.5)
	assert_near(half.x, 4.0 / 60.0, 0.0001, "smooth half step")
	assert_eq(MatchSnapshot.capture(m), original, "presentation never changes simulation")
	p.pos = Vector2.RIGHT * (m.cfg.half_length + m.cfg.t("bounds_margin"))
	assert_true(screen.local_motion(p, dt).is_zero_approx(), "no extra time over line")
	p.pos = Vector2.ZERO
	p.slide_started = m.state.clock
	assert_true(screen.local_motion(p, dt).is_zero_approx(), "do not extend a tackle")
	p.slide_started = -100.0
	m.controller.set_move(Vector2.ZERO)
	assert_true(screen.local_motion(p, dt).is_zero_approx(), "no drift on release")
	screen.free()


func test_sprint_support_and_opposite_arms() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 7)
	screen.save.path = "user://stride19_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[4]
	for fps: int in [30, 60]:
		a.clear_actions()
		var pos := Vector2.ZERO
		var anchors := {}
		var samples := 0
		var opposite := 0
		for i in range(2 * fps):
			var clock := float(i) / fps
			var heading := Vector2.RIGHT.rotated(PI * 0.5 * smoothstep(0.8, 1.45, clock))
			var velocity := heading * (5.2 if clock < 0.75 else 4.0)
			pos += velocity / fps
			a.update_actions(clock)
			a.show_motion(pos, heading, velocity)
			a.animate(Vector3(pos.x + heading.x * 6.0, 0.3, pos.y + heading.y * 6.0))
			var hands := a.rig._bone_world("hand_l") - a.rig._bone_world("hand_r")
			var feet := a.rig._bone_world("ball_l") - a.rig._bone_world("ball_r")
			var forward := Vector3(heading.x, 0, heading.y)
			if hands.dot(forward) * feet.dot(forward) < 0:
				opposite += 1
			for side: String in ["l", "r"]:
				var phase := fposmod(a.pose._phase + (0.5 if side == "r" else 0.0), 1.0)
				if phase >= a.pose.support_fraction or clock < 0.2:
					anchors.erase(side)
					continue
				var toe := a.rig._bone_world("ball_" + side)
				if anchors.has(side):
					assert_true(toe.distance_to(anchors[side]) < 0.02, "boot stays planted")
					samples += 1
				anchors.get_or_add(side, toe)
				assert_true(toe.y > 0.0 and toe.y < 0.035, "support at grass level")
		assert_true(samples > fps / 3.0, "sustained ground contact")
		assert_true(opposite > 1.5 * fps, "opposite arm leads")
	screen.free()


func test_abrupt_stride_transfer() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 7)
	screen.save.path = "user://stride20_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[4]
	for fps: int in [30, 60]:
		a.clear_actions()
		var pos := Vector2.ZERO
		var previous := {}
		for frame in range(4 * fps):
			var heading := Vector2.RIGHT if frame < 2 * fps else Vector2.LEFT
			var moving := frame >= fps and frame < 3 * fps
			var velocity := heading * (5.2 if moving else 0.0)
			pos += velocity / fps
			a.update_actions(float(frame) / fps)
			var before := a._heading
			a.show_motion(pos, heading, velocity)
			a.animate(Vector3(pos.x + heading.x * 6.0, 0.3, 0))
			assert_eq(a.position, Vector3(pos.x, 0, pos.y), "no input delay")
			if frame > 0:
				assert_true(absf(before.angle_to(a._heading)) <= 10.51 / fps, "bounded pivot")
			for bone: String in ["Head", "ball_l", "ball_r", "hand_l", "hand_r"]:
				var point := a.rig._bone_world(bone)
				if frame >= fps and frame % fps < fps / 2.0:
					var bound := 12.0 if bone == "Head" else 19.0
					assert_true(point.distance_to(previous[bone]) < bound / fps, "smooth " + bone)
				previous[bone] = point
			if frame % fps == fps - 1:
				assert_true(a._heading.dot(heading) > 0.999, "turn completed")
				assert_true(is_equal_approx(a._stride_velocity.length(), velocity.length()), "stride settled")
	a.clear_actions()
	assert_true(a._stride_velocity.is_zero_approx(), "no previous momentum after restart")
	screen.free()


func test_ground_kick_accelerates_into_contact() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 7)
	screen.save.path = "user://strike21_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[4]
	for fps: int in [30, 60]:
		for foot: String in ["right", "left"]:
			for variant: String in ["inside", "placed", "curve", "power"]:
				a.clear_actions()
				var action := "pass" if variant == "inside" else "shot"
				var plan := screen.animator.plan(action, 1.0, variant, foot)
				var style: Dictionary = GameData.read("view_tuning.json").strike_variants[variant]
				var dir := Vector2.RIGHT if foot == "right" else Vector2.LEFT
				var point := a.strike_point(Vector2.ZERO, dir, foot, style)
				plan.facing = dir
				plan.velocity = dir * 2.4
				plan.rest = Vector3(point.x, GameData.view("ball_radius"), point.y)
				plan.ball_velocity = Vector3(dir.x * 15.0, 0, 0)
				a.queue_action(plan)
				var last := Vector3.ZERO
				var previous_speed := 0.0
				for frame in range(-8, 2):
					var age := float(frame) / fps
					a.update_actions(1.0 + age)
					a.show_motion(plan.velocity * age, dir, plan.velocity)
					var ball: Vector3 = plan.rest + plan.ball_velocity * maxf(0.0, age)
					a.animate(ball)
					var toe := a.rig.anchor_position(foot + "_foot")
					var speed := (toe.x - last.x) * dir.x * fps
					assert_true(a.touch_ball(ball).is_equal_approx(ball), "no drag before departure")
					if frame == 0:
						assert_true(speed > previous_speed, "accelerate through contact " + variant)
						assert_true(toe.distance_to(ball) < 0.16, "contact on " + foot)
					last = toe
					previous_speed = speed
	screen.free()


func test_volley_and_cushioned_reception() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 7)
	screen.save.path = "user://reception22_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[4]
	for fps: int in [30, 60]:
		for foot: String in ["right", "left"]:
			var soft := 0.0
			for variant: String in ["receive", "intercept", "curve", "power"]:
				a.clear_actions()
				var volley := variant in ["curve", "power"]
				var plan := screen.animator.plan("shot" if volley else "control", 1.0, variant, foot)
				var style: Dictionary = GameData.read("view_tuning.json").strike_variants[variant]
				var height := (0.26 if variant == "curve" else 0.49) if volley else 0.0
				plan.first_time = volley
				plan.strike_height = height / a.rig.skeleton.global_basis.y.length()
				var point := a.strike_point(Vector2.ZERO, Vector2.RIGHT, foot, style, plan.strike_height)
				plan.facing = Vector2.RIGHT
				plan.velocity = Vector2.ZERO
				plan.rest = Vector3(point.x, GameData.view("ball_radius") + height, point.y)
				plan.at_impact = plan.rest
				plan.ball_velocity = Vector3(16, 1, 0) if volley else Vector3.ZERO
				plan.incoming = Vector3(-4, -1.3, -4) if volley else Vector3(-3 if variant == "receive" else -10, 0, 0)
				a.queue_action(plan)
				for frame in range(-8, 5):
					var age := float(frame) / fps
					a.update_actions(1.0 + age)
					a.show_motion(Vector2.ZERO, Vector2.RIGHT, Vector2.ZERO)
					var ball: Vector3 = plan.rest + age * (plan.incoming if age < 0 else plan.ball_velocity)
					a.animate(ball)
					var shown := a.touch_ball(ball)
					if volley or age <= 0.0:
						assert_true(shown.is_equal_approx(ball), "arrival and volley preserve flight")
					if frame == 0:
						var toe := a.rig.anchor_position(foot + "_foot")
						assert_true(absf(toe.distance_to(shown) - 0.132) < 0.025, "contact at actual height")
					if not volley and frame == 1:
						var give := ball.x - shown.x
						assert_true(give > 0.0 and give < 0.08, "controlled first touch")
						if variant == "receive":
							soft = give
						else:
							assert_true(give > soft, "faster delivery needs more cushioning")
	screen.free()


func test_keeper_dive_grip_and_recovery() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "FWD", 7)
	screen.save.path = "user://keeper23_test.json"
	tree.root.add_child(screen)
	var a := screen.avatars[screen.manager.state.keeper(0).id]
	for fps: int in [30, 60]:
		for mode in 4:
			a.clear_actions()
			var side := 1.0 if mode % 2 == 0 else -1.0
			var height := 0.21 if mode < 2 else 1.46
			var caught := mode % 2 == 0
			var plan := screen.animator.plan("dive", 1.0)
			plan.start = 0.75
			plan.contact_at = 1.0
			plan.duration = screen.manager.cfg.t("keeper_recovery")
			plan.full_duration = plan.duration
			plan.facing = Vector2.RIGHT
			plan.side = -side
			plan.lateral = 1.0
			plan.high = (height - 0.1) / 1.65
			a.queue_action(plan)
			a.register_save(29.0 / 30.0, not caught)
			var previous := Vector3.ZERO
			for i in range(-7, int(fps * 0.8)):
				var age := float(i) / fps
				var clock := 29.0 / 30.0 + age
				var pos := Vector2(0, side * 0.46 * smoothstep(0.75, 1.0, clock))
				a.update_actions(clock)
				a.show_motion(pos, Vector2.RIGHT, Vector2.ZERO)
				var ball := Vector3(0.4 - 12.0 * age, height, side * 1.04)
				if age > 0.0:
					ball = Vector3(0.4 + age * 7.0, height, side * (1.04 + age * 4.0))
				a.animate(ball, true, caught and i >= 0)
				var gloves := a.gloves()
				if i == 0:
					assert_true(gloves.distance_to(ball) < 0.13, "reach before display correction")
				if i >= 0 and caught:
					var left := a.rig._bone_world("hand_l")
					var right := a.rig._bone_world("hand_r")
					assert_true(left.distance_to(right) < 0.20, "secure through landing and recovery")
					assert_true(minf(left.y, right.y) > 0.0, "grip above turf")
				if i > 0:
					assert_true(previous.distance_to(gloves) < 9.5 / fps, "controlled recovery")
				if age > 0.06 and not caught:
					assert_eq(a.save_contact(ball), ball, "leave rebound free")
				previous = gloves
			assert_true(a.gesture.is_empty(), "ready again")
	screen.free()


## Lot 25: on a dribble touch the boot named by the simulation meets the ball.
func test_dribble_touch_boot_meets_the_ball() -> void:
	var screen: MatchScreen = load("res://src/view/match_screen.tscn").instantiate()
	screen.configure("Léa", "LEFT", 21)
	screen.save.path = "user://contact_profile.json"
	tree.root.add_child(screen)
	screen.time_scale = 1.0
	var checked := 0
	var nearest_ok := 0
	var ball_r := GameData.view("ball_radius")
	for step in 60 * 60:
		if screen.bubble.waiting:
			screen.resume_correction()
		screen._process(1.0 / 60.0)
		for a in screen.avatars:
			var r: Dictionary = a.reaction
			if String(r.get("action", "")) != "dribble" or absf(screen.view_time - float(r.contact_at)) >= 1.0 / 120.0:
				continue
			var ball := screen.ball_node.position
			var planned := a.rig.anchor_position(String(r.foot) + "_foot").distance_to(ball) - ball_r
			var other := a.rig.anchor_position(("left" if r.foot == "right" else "right") + "_foot").distance_to(ball) - ball_r
			checked += 1
			nearest_ok += int(planned <= other)
			assert_true(planned < 0.25, "touching boot at the ball (%.3f m)" % planned)
		if checked >= 8:
			break
	note("dribble touches checked %d, planned foot nearest %d" % [checked, nearest_ok])
	assert_true(checked >= 4, "several touches seen")
	assert_true(nearest_ok >= checked - 1, "the planned foot is the one at the ball")
	screen.free()
