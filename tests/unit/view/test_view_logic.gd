extends "res://tests/unit/unit_test.gd"
## Pure logic of the 3D view: interpolation, animation timing, touch direction,
## data files and the local save.

const Fx := preload("res://tests/unit/sim/sim_fixtures.gd")


func test_snapshots_interpolate_between_steps() -> void:
	var state := Fx.state_with([{"team": 0, "pos": Vector2(0, 0)}])
	var buffer := SnapshotBuffer.new()
	state.clock = 1.0
	buffer.record(state)
	state.clock = 1.1
	state.players[0].pos = Vector2(1, 0)
	state.ball.place(Vector2(2, 0))
	buffer.record(state)
	var view := buffer.sample(1.05)
	var pos: PackedVector2Array = view["pos"]
	var vel: PackedVector2Array = view["vel"]
	assert_near(pos[0].x, 0.5, 0.001, "halfway between two snapshots")
	assert_near(vel[0].x, 10.0, 0.001, "speed measured from the two snapshots")
	assert_near((view["ball"] as Vector3).x, 1.0, 0.001, "the ball is interpolated too")
	var late := buffer.sample(5.0)
	assert_near((late["pos"] as PackedVector2Array)[0].x, 1.0, 0.001, "times past the newest snapshot clamp to it")


func test_animation_contact_lands_on_the_action() -> void:
	var animator := ActionAnimator.new()
	animator.view_delay = 0.15
	animator.clip_info = {"pass": {"length": 0.45, "contact": 0.6}, "shot": {"length": 0.6, "contact": 0.533}}
	var plan := animator.plan("pass", 10.0)
	var contact := float(plan["start"]) + float(plan["duration"]) * 0.6
	assert_eq(plan["state"], "pass", "a pass plays the pass clip, never the shot clip")
	assert_true(10.0 - float(plan["start"]) <= animator.view_delay + 0.001, "the clip starts within the view delay")
	assert_true(absf(contact - 10.0) <= 0.07, "the foot meets the ball within 70 ms of the real kick")
	assert_true(float(plan["duration"]) >= 0.45 * animator.min_speedup - 0.001, "the clip is never sped up beyond the limit")
	assert_eq(ActionAnimator.clip_for("dive"), "tech_save_dive", "a parried shot plays the dive")
	# Lot 25: a dribble touch is an overlay on the running cycle, not a clip.
	assert_eq(String(ActionAnimator.CLIPS["dribble"]["state"]), "run", "a dribble touch stays in the running cycle")


func test_joystick_follows_what_the_child_sees() -> void:
	# Camera beyond the near touch line (+z), looking at the pitch (-z).
	var camera_basis := Basis.looking_at(Vector3(0, -0.6, -1).normalized(), Vector3.UP)
	var up := MatchCamera.screen_vector_to_field(Vector2(0, -1), camera_basis)
	var right := MatchCamera.screen_vector_to_field(Vector2(1, 0), camera_basis)
	assert_true(up.y < -0.9, "pushing up runs away from the camera (toward the far touch line)")
	assert_true(right.x > 0.9, "pushing right runs toward the right of the screen")
	assert_eq(MatchCamera.screen_vector_to_field(Vector2.ZERO, camera_basis), Vector2.ZERO, "no push, no run")


func test_teams_and_texts_load() -> void:
	var teams := GameData.teams()
	assert_eq(teams.size(), 2, "two teams")
	var cfg := SimConfig.load_default()
	for team in teams:
		for role in cfg.roles:
			assert_true(team.player_in_slot(role.to_lower()) != null, "%s has a player for %s" % [team.id, role])
	assert_eq(GameData.text("roles.GK.name"), "Gardien", "nested texts")
	assert_true(GameData.view("view_delay") > 0.0, "view tuning is read")


func test_profile_survives_a_save_and_load() -> void:
	var save := SaveSystem.new()
	save.path = "user://test_profile.json"
	assert_eq(save.save_profile({"first_name": "Léa", "role": "FWD"}), OK, "the profile is written")
	var loaded := save.load_profile()
	assert_eq(loaded["first_name"], "Léa", "the name comes back")
	assert_eq(loaded["role"], "FWD", "the role comes back")
	assert_eq(int(loaded["version"]), SaveSystem.VERSION, "the save is versioned")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	assert_eq(save.load_profile()["first_name"], "", "no file gives a fresh profile")


func test_foot_and_style_and_short_buffer() -> void:
	assert_eq(ActionAnimator.kicking_foot(Vector2.RIGHT, Vector2.UP), "left", "left boot")
	assert_eq(ActionAnimator.kicking_foot(Vector2.RIGHT, Vector2.DOWN), "right", "right boot")
	assert_eq(ActionAnimator.choose("pass", 4, 1, 0, false), "inside", "short")
	assert_eq(ActionAnimator.choose("pass", 15, 1, 0, false), "long", "long")
	assert_eq(ActionAnimator.choose("pass", 4, 0, 0, false), "lateral", "side")
	assert_eq(ActionAnimator.choose("pass", 5, 1, 0, true), "through", "space")
	var animator := ActionAnimator.new()
	animator.clip_info = {"tech_save_dive": {"length": 1.2, "contact": 0.625}}
	var plan := animator.plan("dive", 3.0)
	assert_near(plan["start"], 2.85, 0.001, "start within buffer")
	assert_near(plan["start"] + plan["full_duration"] * 0.625 - plan["skip"], 3.0, 0.001, "seek to recover contact")


func test_duel_and_shot_clips_have_distinct_timing() -> void:
	var animator := ActionAnimator.new()
	var library: AnimationLibrary = load(MangaRig.LIBRARY_PATH)
	for action: String in ["stepover", "elastico", "cutback", "roulette", "shield", "feint"]:
		var plan := animator.plan(action, 2.0)
		assert_true(ActionAnimator.has_clip(action) and library.has_animation(plan.clip), "duel clip " + action)
		assert_true(plan.start <= 2.0 and plan.start >= 2.0 - animator.view_delay, "visible wind-up")
	assert_eq(ActionAnimator.shot_style(3, 0, Vector2.RIGHT), "placed", "close finish")
	assert_eq(ActionAnimator.shot_style(8, 0, Vector2.LEFT), "power", "long shot")
	assert_eq(ActionAnimator.shot_style(5, 3, Vector2(1,-1)), "curve", "angled shot")
	var clips := {}
	for variant: String in ["placed", "power", "curve"]:
		var clip: String = GameData.read("view_tuning.json").strike_variants[variant].clip
		var animation := library.get_animation(clip)
		var contact := float(animation.get_meta("contact"))
		animator.clip_info[clip] = {"length": animation.length, "contact": contact}
		var plan := animator.plan("shot", 3.0, variant)
		clips[plan.clip] = true
		assert_near(plan.start + plan.full_duration * contact - plan.skip, 3.0, 0.001, "contact remains on time")
		assert_near(plan.start + plan.duration - 3.0, GameData.view("shot_follow"), 0.001, "unclipped follow-through")
	assert_eq(clips.size(), 3, "three different animations")


func test_roll_uses_distance_and_kickoff_is_a_cut() -> void:
	var radius := GameData.view("ball_radius")
	var start := Vector3.UP * radius
	var finish := start + Vector3.RIGHT * radius * PI * 0.5
	var roll := MatchScreen.rolled_basis(Basis.IDENTITY, start, finish)
	assert_true(roll.y.is_equal_approx(Vector3.RIGHT), "quarter turn along X")
	assert_true(MatchScreen.rolled_basis(roll, finish, start).is_equal_approx(Basis.IDENTITY), "reverse")
	assert_eq(MatchScreen.rolled_basis(roll, start, start + Vector3.BACK * 12.0), roll, "no spin on reset")
	var state := Fx.state_with([{"team": 0, "pos": Vector2(12, 0)}])
	var buffer := SnapshotBuffer.new()
	buffer.record(state)
	state.clock += 0.1
	state.restart = {"lineup": true}
	state.players[0].pos = Vector2.ZERO
	buffer.record(state)
	assert_eq(buffer.sample(state.clock - 0.01).pos[0], Vector2(12, 0), "no sliding")
	assert_eq(buffer.sample(state.clock).vel[0], Vector2.ZERO, "no speed spike")


func test_shoulder_motion_is_interpolated_and_fades() -> void:
	var state := Fx.state_with([{"team": 0, "pos": Vector2.ZERO}])
	var buffer := SnapshotBuffer.new()
	state.clock = 1.0
	state.player(0).impact_at = state.clock
	state.player(0).impact = Vector2.RIGHT * 2.0
	buffer.record(state)
	state.clock += 0.06
	buffer.record(state)
	var mid: Vector2 = buffer.sample(1.03).impacts[0]
	assert_near(mid.x, 1.0, 0.01, "impact blends between physics frames")
	state.clock += state.cfg.t("shoulder_recovery")
	buffer.record(state)
	assert_eq(buffer.sample(state.clock).impacts[0], Vector2.ZERO, "recovery")


func test_kit_digits_and_faces_are_shared() -> void:
	var atlas := KitMesh.numbers()
	assert_true(atlas != null and atlas == KitMesh.numbers(), "one atlas for both teams")
	var image := atlas.get_image()
	for digit in 10:
		var pixels := 0
		for x in range(digit * 80, (digit + 1) * 80, 4):
			for y in range(0, 128, 4):
				if image.get_pixel(x, y).a > 0.5:
					pixels += 1
		assert_true(pixels > 45 and pixels < 440, "digit %d contains ink and space" % digit)
	for kind: String in FacePainter.EXPRESSION_SHAPES:
		var face := FacePainter.texture_for({}, kind)
		assert_true(face == FacePainter.texture_for({}, kind), "reuse " + kind)
		assert_true(face.get_image().get_used_rect().has_area(), "visible " + kind)


func test_handheld_scale_needs_sustained_gpu_load() -> void:
	var policy := preload("res://src/view/mobile_render.gd").new()
	for frame in 160:
		policy.sample(0.078, 2.4)
	assert_eq(policy.scale(), 1.0, "slow presentation alone keeps native resolution")
	for frame in 120:
		policy.sample(0.03, 0.0)
	assert_eq(policy.scale(), 1.0, "no GPU measurements")
	for frame in 60:
		policy.sample(0.025, 21.0)
	policy.sample(1.0, 30.0)
	for frame in 60:
		policy.sample(0.025, 21.0)
	assert_eq(policy.scale(), 1.0, "a pause interrupts the overload")
	for frame in 30:
		policy.sample(0.025, 21.0)
	assert_eq(policy.scale(), 0.9, "first reduction")
	for frame in 220:
		policy.sample(0.025, 21.0)
	assert_eq(policy.scale(), 0.8, "floor")
	for frame in 290:
		policy.sample(1.0 / 60.0, 7.0)
	assert_eq(policy.scale(), 0.8, "no rapid oscillation")
	for frame in 700:
		policy.sample(1.0 / 60.0, 7.0)
	assert_eq(policy.scale(), 1.0, "recover in steps")
