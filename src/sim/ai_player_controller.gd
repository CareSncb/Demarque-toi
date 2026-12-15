class_name AIPlayerController
extends RefCounted
## Turns a player's job into a target, a speed and, for the carrier, a choice
## (pass, dribble, shoot, keep the ball). Every option is scored with the
## TacticalEngine; a small skill-dependent error makes young players imperfect
## without ever moving at random.

var state: MatchState
var cfg: SimConfig
var engine: TacticalEngine
var actions: BallActions
## Last on-ball choice per player id, for debugging and the analyzers:
## {kind, value, options}.
var last_choice: Dictionary = {}


func _init(match_state: MatchState, tactical: TacticalEngine, ball_actions: BallActions) -> void:
	state = match_state
	cfg = match_state.cfg
	engine = tactical
	actions = ball_actions


## Decides the player's target/speed for his current job.
func think(p: SimPlayer, brain: TeamBrain) -> void:
	p.wants_tackle = false
	if p.job != "carry":
		p.dribble_dir = Vector2.ZERO
	match p.job:
		"carry":
			_carry(p)
		"press":
			_press(p)
		_:
			var aim := target_for(p, brain, p.target)
			if not aim.is_empty():
				_go(p, aim["point"], aim["sprint"])


## Where a player doing `p.job` should go, without moving him: {point, sprint}
## ({} for the carrier). Shared by the AI and by PositionAnalyzer, so the place
## recommended to the child is exactly the one an AI teammate would take.
## `current` is the previous target (small bonus against twitching).
func _offer_outlet(p: SimPlayer, carrier: SimPlayer) -> bool:
	var pressed := false
	var dist := p.pos.distance_squared_to(carrier.pos)
	for other in state.players:
		var gap := other.pos.distance_squared_to(carrier.pos)
		if other.team != p.team:
			if gap < pow(cfg.t("skill_range"), 2):
				pressed = true
		elif other.job == "support" and (gap < dist or (gap == dist and other.id < p.id)):
			return false
	return pressed


## A single short option behind the dribbler. Prefer a clear passing lane.
func _outlet(p: SimPlayer, carrier: SimPlayer, home: Vector2) -> Vector2:
	var best := p.pos
	var score := -INF
	for side: float in [-1.0, 1.0]:
		var point := carrier.pos + Vector2(-state.attack_sign(p.team) * cfg.t("outlet_depth"), side * cfg.t("outlet_width"))
		if engine.clamp_to_pitch(point, 0.8) != point:
			continue
		var parts := engine.support_value(p, point, carrier.pos, home)
		var value := float(parts["score"]) + float(parts["open"]) - p.pos.distance_to(point) / cfg.half_width
		if value > score:
			score = value
			best = point
	return best


func target_for(p: SimPlayer, brain: TeamBrain, current: Vector2) -> Dictionary:
	match p.job:
		"carry":
			return {}
		"support":
			var from := state.ball.pos
			var c := state.carrier()
			if c != null:
				from = c.pos
			if c != null and c.has_gloves_on_ball and c.team == p.team:
				return {"point": _build_up(p, c), "sprint": true}
			if c != null and c.team == p.team and engine.wide_attack(c.pos, p.team) and p.role != "DEF":
				var goal := state.opp_goal(p.team)
				var near := p.role == "FWD" or c.role == "FWD"
				var depth := cfg.t("box_run_depth") * 0.75 if near else cfg.area_depth
				var lane := signf(c.pos.y) * cfg.t("box_run_width") if near else 0.0
				return {"point": goal + Vector2(-state.attack_sign(p.team) * depth, lane), "sprint": true}
			if c != null and not p.traits.is_empty() and c.assisted_by == p.id and state.clock - c.received_at < float(cfg.tuning.team_play.plays.wall.window):
				var give_go := p.pos + Vector2(state.attack_sign(p.team) * float(cfg.tuning.team_play.plays.wall.forward), 0.0)
				return {"point": engine.clamp_to_pitch(give_go, 0.8), "sprint": true}
			var search := engine.support_search(p, from, brain != null and brain.phase == "transition_attack", current)
			var home: Vector2 = search["home"]
			var best := engine.best_support_point(p, from, home, search["current"], search["min_ahead"])
			if c != null and c.is_human and not c.dribble_dir.is_zero_approx() and _offer_outlet(p, c):
				return {"point": _outlet(p, c, home), "sprint": true}
			return {"point": best["point"], "sprint": false}
		"run":
			if p.run_kind != "":
				var play: Dictionary = cfg.tuning.team_play.plays[p.run_kind]
				var age := state.clock - p.run_start
				if age < float(play.duration):
					return {"point": engine.clamp_to_pitch(p.route_target(state), 0.8), "sprint": true}
			# A wide ball invites the designated runner across the far post.
			var ball := state.ball.pos
			var goal := state.opp_goal(p.team)
			if engine.wide_attack(ball, p.team):
				var far := goal - Vector2(state.attack_sign(p.team) * cfg.t("box_run_depth"), signf(ball.y) * cfg.t("box_run_width"))
				return {"point": far, "sprint": true}
			var run := engine.run_point(p, state.ball.pos)
			return {"point": run.get("point", engine.anchor(p, "attack")), "sprint": true}
		"press":
			var c1 := state.carrier()
			if c1 == null:
				return {"point": p.pos, "sprint": false}
			if c1.has_gloves_on_ball:
				# Screen the central pass instead of running into a keeper holding the ball.
				return {"point": c1.pos + c1.pos.direction_to(state.own_goal(p.team)) * cfg.rule("restart_min_distance"), "sprint": false}
			# A team that defends in a block waits at its line instead of
			# chasing the carrier deep in his own half.
			var line := float(p.style.get("press_from", 0.0))
			if line > 0.0 and state.progress_of(c1.team, c1.pos) < line:
				var hold := c1.pos + c1.pos.direction_to(state.own_goal(p.team)) * cfg.t("block_gap")
				return {"point": engine.clamp_to_pitch(hold, 0.5), "sprint": false}
			return {"point": engine.pressure_point(c1, p.team), "sprint": true}
		"cover":
			var c2 := state.carrier()
			if c2 == null:
				return {}
			return {"point": cover_point(p, c2), "sprint": false}
		"mark":
			var opponent := state.player(p.mark_id)
			var behind := opponent != null and (opponent.pos.x - p.pos.x) * state.attack_sign(p.team) < -0.4
			return {"point": mark_spot(p), "sprint": behind}
		"chase", "receive":
			return {"point": engine.intercept(p)["point"], "sprint": true}
		"keeper":
			return keeper_target(p)
		"take":
			var spot2: Vector2 = state.restart.get("spot", state.ball.pos)
			var toward := (state.opp_goal(p.team) - spot2).normalized()
			return {"point": spot2 - toward * 0.4, "sprint": true}
	return {"point": engine.anchor(p, brain.shape_phase()), "sprint": false}


## Runs to `point`: sprint when asked or far, jog when close.
func cover_point(p: SimPlayer, c: SimPlayer) -> Vector2:
	var goal := state.own_goal(p.team)
	var read := engine.defensive_read(c)
	var spot := read + read.direction_to(goal) * cfg.t("cover_distance")
	if not p.traits.is_empty():
		var plays: Dictionary = cfg.tuning.team_play.plays
		var rule: Dictionary = plays.trap if absf(c.pos.y) >= cfg.half_width - float(plays.trap.edge) else plays.press_pair
		spot = read + Vector2(-state.attack_sign(p.team) * float(rule.depth), -signf(c.pos.y) * float(rule.lateral))
	return engine.clamp_to_pitch(spot, 0.5)


func _go(p: SimPlayer, point: Vector2, sprint: bool) -> void:
	p.target = point
	var dist := p.pos.distance_to(point)
	if sprint or dist > 6.0:
		p.desired_speed = p.max_speed
	elif dist > 2.0:
		p.desired_speed = p.max_speed * 0.75
	else:
		p.desired_speed = p.max_speed * 0.5


func _press(p: SimPlayer) -> void:
	var c := state.carrier()
	if c == null:
		return
	var goal := state.own_goal(p.team)
	var point: Vector2 = target_for(p, null, p.target)["point"]
	var moves := actions.moves
	if moves != null and not c.has_gloves_on_ball:
		# Jockey: give ground to a fast runner, stand on his inside shoulder.
		var run := c.vel.length()
		if run > moves.d("jockey_speed") and c.vel.dot(c.pos.direction_to(p.pos)) > 0.0:
			point += c.vel / run * (run - moves.d("jockey_speed")) * moves.d("jockey_back")
		if absf(c.pos.y) > moves.d("show_outside_from"):
			point.y -= signf(c.pos.y) * moves.d("show_outside")
		point = engine.clamp_to_pitch(point, 0.5)
	_go(p, point, true)
	if c.has_gloves_on_ball:
		return
	if _slide_chance(p, c):
		p.wants_slide = true
		return
	var close := p.pos.distance_to(c.pos) < cfg.t("press_distance") + 1.0
	if close and p.tackle_cooldown <= 0.0 and p.stun <= 0.0 and cfg.flag("standing_tackles"):
		# Step in when the ball is away from the carrier's body, or the carrier
		# turns his back to our goal (he cannot protect it); otherwise jockey.
		# Less skilled children dive in more often.
		var ball_off := state.ball.pos.distance_to(c.pos) > cfg.t("hold_distance") + 0.15
		var facing_away := c.facing.dot((goal - c.pos).normalized()) < -0.2
		var eager := state.rng.randf() < 0.25 + (1.0 - p.skill) * 0.35
		# Never dive in during a move: wait for the ball to leave the feet.
		if moves != null and moves.active(c) and not c.move_released:
			eager = false
			facing_away = false
		if ball_off or facing_away or eager:
			p.wants_tackle = true
			_go(p, state.ball.pos, true)


## A defender chasing a runner who is getting away may slide at the ball.
## The manager still checks the rules (can_slide) before the slide starts.
func _slide_chance(p: SimPlayer, c: SimPlayer) -> bool:
	if not cfg.flag("slide_tackles") or p.is_keeper or p.tackle_cooldown > 0.0 or p.stun > 0.0 or c.has_gloves_on_ball:
		return false
	var rules: Dictionary = cfg.tuning.duels
	var gap := p.pos.distance_to(state.ball.pos)
	if gap < float(rules.ai_slide_min) or gap > float(rules.ai_slide_max) or state.ball.height > 0.3:
		return false
	# From the side only: a runner coming at us is jockeyed, one fleeing straight away is out of reach.
	var angle := c.vel.normalized().dot(c.pos.direction_to(p.pos))
	if c.vel.length() < float(rules.ai_slide_runner_speed) or angle > 0.2 or angle < -0.7:
		return false
	var chances: Array = rules.ai_slide_chance
	var level := clampi(int(cfg.tuning.get("ai_level", 2)), 0, chances.size() - 1)
	return state.rng.randf() < float(chances[level])


## Marking spot: goal-side of the man, shaded toward the ball to cut the pass
## lane; drifts back to the zone when the man is far from the ball.
func mark_spot(p: SimPlayer) -> Vector2:
	var o := state.player(p.mark_id)
	if o == null:
		return engine.anchor(p, "defend")
	var goal := state.own_goal(p.team)
	var read := engine.defensive_read(o)
	var spot := read + read.direction_to(goal) * cfg.t("mark_distance") * float(p.style.get("mark", 1.0))
	spot += (state.ball.pos - spot).normalized() * 0.6
	var release := cfg.t("mark_release_distance")
	var far := o.pos.distance_to(state.ball.pos)
	if far > release:
		spot = spot.lerp(engine.anchor(p, "defend"), clampf((far - release) / 8.0, 0.0, 0.7))
	return engine.clamp_to_pitch(spot, 0.5)


## Keeper spot: on the line in front of a shot coming in, else on the line
## between ball and goal centre, further out as the ball comes closer.
func keeper_target(p: SimPlayer) -> Dictionary:
	var goal := state.own_goal(p.team)
	var sign := state.attack_sign(p.team)
	var ball := state.ball
	var carrier := state.carrier()
	if carrier != null and carrier.team != p.team and state.in_own_area(p.team, carrier.pos):
		var isolated := true
		for mate in state.outfield(p.team):
			if mate.pos.distance_to(carrier.pos) < 1.7 and (mate.pos.x - carrier.pos.x) * sign < 0.0:
				isolated = false
				break
		if isolated:
			var attack := engine.defensive_read(carrier)
			var step := minf(cfg.t("keeper_rush"), attack.distance_to(goal) * 0.68)
			return {"point": goal + goal.direction_to(attack) * step, "sprint": true}
	var incoming := carrier == null and ball.vel.x * -sign > 3.0
	if incoming:
		var time := (goal.x - ball.pos.x) / ball.vel.x if absf(ball.vel.x) > 0.01 else 99.0
		var cross := ball.pos.y + ball.vel.y * time
		if time > 0.0 and time < 2.5 and absf(cross) < cfg.goal_width * 0.5 + 1.0:
			var half_goal := cfg.goal_width * 0.5
			return {"point": Vector2(goal.x + sign * 0.4, clampf(cross, -half_goal, half_goal)), "sprint": true}
	var to_ball := ball.pos - goal
	return {"point": goal + to_ball.normalized() * keeper_depth(to_ball.length()), "sprint": false}


## How far off his line the keeper stands, on the line from the goal centre
## to the ball at `distance`: far enough that his reach covers the goal mouth
## seen from the ball (closing the angle), but never more than
## `keeper_depth_share` of the distance (lob, rebounds) nor `keeper_max_depth`.
func keeper_depth(distance: float) -> float:
	var half_angle := atan2(cfg.goal_width * 0.5, maxf(distance, 0.5))
	var cover := cfg.t("keeper_set_reach") / maxf(0.05, sin(half_angle))
	var depth := minf(distance - cover, minf(distance * cfg.t("keeper_depth_share"), cfg.t("keeper_max_depth")))
	return maxf(cfg.t("keeper_min_depth"), depth)


func _build_up(mate: SimPlayer, keeper: SimPlayer) -> Vector2:
	var sign := state.attack_sign(mate.team)
	var width := cfg.t("keeper_support_width")
	var depth := cfg.t("keeper_support_depth")
	var spot := state.own_goal(mate.team)
	match mate.role:
		"LEFT", "RIGHT":
			var flank := -1.0 if mate.role == "LEFT" else 1.0
			spot += Vector2(sign * depth * 1.7, flank * width * 1.65)
		"DEF":
			# Slide to the clearer diagonal, preferring the current side on ties.
			var preferred := -1.0 if mate.pos.y < keeper.pos.y else 1.0
			var best := -INF
			for side: float in [preferred, -preferred]:
				var option := state.own_goal(mate.team) + Vector2(sign * depth, side * width)
				var quality := engine.lane_safety(keeper.pos, option, mate.team, engine.pass_speed_for(keeper.pos.distance_to(option)))
				quality -= mate.pos.distance_to(option) * 0.025
				if quality > best:
					best = quality
					spot = option
		_:
			spot += Vector2(sign * cfg.t("keeper_clear_depth"), -signf(keeper.pos.y) * width)
	return engine.clamp_to_pitch(spot, 1.0)


func _distribute(p: SimPlayer) -> void:
	var start := state.ball.pos
	var best: SimPlayer = null
	var top := -INF
	for mate in state.teammates(p):
		var plan := actions.delivery(p, mate)
		var aim: Vector2 = plan.aim
		var distance := start.distance_to(aim)
		if not plan.reachable or distance < 2.5 or distance > cfg.t("keeper_roll_range"):
			continue
		if (aim.x - start.x) * state.attack_sign(p.team) < 1.0:
			continue
		# Account for slowing on grass and an attacker already within a step.
		var lane := engine.lane_safety(start, aim, p.team, float(plan.speed) * 0.85)
		if lane < cfg.t("keeper_lane_min"):
			continue
		var clear := true
		for rival in state.players:
			if rival.team == p.team:
				continue
			var next := rival.pos + rival.vel * minf(0.20, rival.pos.distance_to(start) / float(plan.speed))
			if next.distance_to(Geometry2D.get_closest_point_to_segment(next, start, aim)) <= cfg.t("intercept_reach"):
				clear = false
				break
		if not clear:
			continue
		var free := engine.free_at(mate, aim)
		if free < 0.5:
			continue
		var value := lane * free + (0.25 if mate.call_until > state.clock else 0.0)
		if value > top:
			best = mate
			top = value
	if best != null:
		actions.pass_to(p, best)
		return
	if state.clock - p.caught_at < cfg.t("keeper_max_hold"):
		p.think_timer = minf(p.think_timer, cfg.t("assign_interval"))
		return
	# Lift over the first line towards the less crowded flank.
	var target := Vector2.ZERO
	for side: float in [-1.0, 1.0]:
		var point := start + Vector2(state.attack_sign(p.team) * cfg.t("keeper_clear_depth"), 0)
		point.y = side * cfg.half_width * 0.65
		point = engine.clamp_to_pitch(point, 1.0)
		var margin := engine.team_time(1 - p.team, point) - engine.team_time(p.team, point, p.id)
		if margin > top:
			top = margin
			target = point
	actions.clear_wide(p, target)


func _carry(p: SimPlayer) -> void:
	var ball := state.ball
	if p.pos.distance_to(ball.pos) > cfg.t("kick_reach"):
		# Catch up with the ball, keep the dribble direction.
		var dir := p.dribble_dir
		_go(p, ball.pos + dir * 0.3, true)
		return
	if p.is_keeper:
		p.hold_timer += cfg.t("think_interval")
		p.target = p.pos
		p.desired_speed = 0.0
		if p.has_gloves_on_ball:
			if state.clock - p.caught_at >= cfg.t("keeper_hold_time"):
				_distribute(p)
			return
		if p.hold_timer < cfg.t("keeper_hold_time"):
			return
	var wants_ball := false
	for mate in state.teammates(p):
		if mate.call_until > state.clock:
			wants_ball = true
			break
	if wants_ball:
		decide_on_ball(p)
		return
	var giver := state.player(p.assisted_by)
	if giver != null and giver.is_human and not p.traits.is_empty() and state.clock - p.received_at < float(cfg.tuning.team_play.wait) and engine.pressure_on(p) < 0.5:
		p.target = p.pos
		p.desired_speed = 0.0
		return
	if not p.traits.is_empty() and not p.is_keeper and not p.must_pass and state.clock - p.received_at < float(cfg.tuning.team_play.run_wait) and engine.pressure_on(p) < float(cfg.tuning.team_play.run_pressure):
		for mate in state.teammates(p):
			if mate.run_pivot == p.id and mate.job == "run" and mate.run_kind != "" and not mate.completed_run(p, state):
				p.target = p.pos
				p.desired_speed = 0.0
				p.facing = p.pos.direction_to(mate.pos)
				p.think_timer = minf(p.think_timer, cfg.t("assign_interval"))
				return
	decide_on_ball(p)


## Scores every option of the carrier and applies the best one.
func decide_on_ball(p: SimPlayer) -> void:
	var options := score_options(p)
	var noise := cfg.t("decision_noise") * (1.2 - p.skill)
	var best: Dictionary = options[0]
	var best_value := -INF
	for option in options:
		var judged: float = option["value"] + state.rng.randfn(0.0, noise)
		if judged > best_value:
			best_value = judged
			best = option
	last_choice[p.id] = {"kind": best["kind"], "value": best["value"], "options": options.size()}
	_apply(p, best)


# A missed return pass must run wide of our posts. Project from the
# ball, allowing for a receiver stepping over it or missing the touch.
func risks_own_goal(team: int, aim: Vector2) -> bool:
	var start := state.ball.pos
	var delta := aim - start
	if delta.x * state.attack_sign(team) >= -0.001:
		return false
	var t := (state.own_goal(team).x - start.x) / delta.x
	if t < 0.0 or (t - 1.0) * delta.length() > cfg.t("backpass_overrun"):
		return false
	return absf(start.y + t * delta.y) < cfg.goal_width * 0.5 + cfg.t("backpass_margin")


## Every option of the carrier `p` with its value, without noise and without
## acting: shot {aim}, pass {to, success}, dribble {dir}, clear, hold. Shared with
## DecisionAnalyzer, which compares the child's choice with these options.
func score_options(p: SimPlayer) -> Array[Dictionary]:
	var team := p.team
	var options: Array[Dictionary] = []
	var here := engine.threat(p.pos, team)
	var own_third := state.progress_of(team, p.pos) < 0.33
	var loss := cfg.t("loss_cost") + (cfg.t("loss_cost_own_third") if own_third else 0.0)
	var pressure := engine.pressure_on(p)
	# Shot.
	if not p.must_pass and p.pos.distance_to(state.opp_goal(team)) < cfg.t("shot_range"):
		var shot := engine.shot_quality(p.pos, team)
		options.append({"kind": "shot", "value": shot["quality"] * cfg.t("w_shot"), "aim": shot["aim"]})
	# Passes.
	for mate in state.teammates(p):
		var dist := p.pos.distance_to(mate.pos)
		var guided := engine.guides_pass(mate) and not p.is_human
		var called := guided and mate.call_until > state.clock
		var breaking := mate.run_ready(p, state)
		var minimum := float(cfg.tuning.child_pass.call_min_distance) if guided else 3.0
		if (dist < minimum and (not breaking or guided)) or dist > 24.0:
			continue
		if not called and not p.traits.is_empty() and not p.must_pass and not p.sees(mate.pos, state.clock, cfg.tuning.team_play):
			continue
		# Judge the pass that would really be played: into the receiver's run
		# (same aim as BallActions.delivery), not where he stands.
		var lead: Vector2 = actions.delivery(p, mate).aim if not guided else mate.pos
		var safety := engine.lane_safety(p.pos, lead, team, engine.pass_speed_for(dist))
		if guided:
			var plan := engine.child_pass_plan(mate)
			lead = plan.aim
			safety = plan.lane
			if not plan.reachable or safety < float(cfg.tuning.child_pass.lane_min):
				continue
		if (lead.x - state.ball.pos.x) * state.attack_sign(team) < 0.0:
			var delivery := actions.delivery(p, mate)
			if risks_own_goal(team, delivery.aim):
				# Replace the risky return with a clearance up the same flank.
				# Keep it behind safe passes unless the carrier is under pressure.
				var side := 1.0 if mate.pos.y >= p.pos.y else -1.0
				options.append({"kind": "clear", "value": -loss + pressure * 0.1, "side": side})
				continue
		var free := engine.free_at(mate, lead)
		var success := safety * free
		var gain := engine.threat(lead, team) - here
		var gain_weight := cfg.t("w_pass_gain") * float(p.style.get("directness", 1.0))
		var value := success * (cfg.t("w_pass_base") + gain_weight * gain) - (1.0 - success) * loss
		if guided:
			var assistance: Dictionary = cfg.tuning.child_pass
			value += success * float(assistance.call_bonus if called else assistance.open_bonus)
		if not p.traits.is_empty() and not mate.is_keeper:
			var plays: Dictionary = cfg.tuning.team_play.plays
			var bonus := 0.0
			if breaking and safety >= float(cfg.tuning.team_play.run_safe):
				bonus = float(plays[mate.run_kind].bonus)
			elif p.assisted_by == mate.id and state.clock - p.received_at < float(plays.wall.window):
				bonus = float(plays.wall.bonus)
			elif p.pos.y * mate.pos.y < 0 and minf(absf(p.pos.y), absf(mate.pos.y)) >= float(plays.switch_play.width):
				bonus = float(plays.switch_play.bonus)
			elif p.assisted_by >= 0 and state.clock - p.received_at < float(plays.third.window) and (mate.pos.x - p.pos.x) * state.attack_sign(team) >= float(plays.third.forward):
				bonus = float(plays.third.bonus)
			value += success * bonus * float(p.traits.risk) * float(p.style.get("combine", 1.0))
		if not mate.is_keeper and engine.is_cross(p.pos, lead, team):
			value += cfg.t("cross_bonus") * success
		if mate.is_keeper:
			value -= 0.15
		options.append({"kind": "pass", "value": value, "to": mate.id, "success": success})
	# Dribbles and keeping the ball.
	if options.is_empty() and p.must_pass:
		options.append({"kind": "clear", "value": 0.0})
	if not p.must_pass:
		var forward := Vector2(state.attack_sign(team), 0.0)
		# Held too long (cornered, a child standing in the way): turn back out.
		var stuck := p.holding_since >= 0.0 and p.holding_since >= p.received_at and state.clock - p.holding_since > cfg.t("hold_patience")
		var angles: Array[float] = [-70.0, -35.0, 0.0, 35.0, 70.0]
		if stuck:
			angles.append_array([-110.0, 110.0, 180.0])
		for degrees: float in angles:
			var dir := forward.rotated(deg_to_rad(degrees))
			var point := p.pos + dir * 4.0
			if absf(point.x) > cfg.half_length - 0.5 or absf(point.y) > cfg.half_width - 0.5:
				continue
			var free := engine.free_at(p, point)
			var gain := engine.threat(point, team) - here
			var value := free * (cfg.t("w_dribble_base") + cfg.t("w_dribble_gain") * gain) - (1.0 - free) * loss
			options.append({"kind": "dribble", "value": value, "dir": dir})
		options.append({"kind": "hold", "value": cfg.t("w_hold") - pressure * 0.35 - (cfg.t("hold_patience_penalty") if stuck else 0.0)})
	if options.is_empty():
		options.append({"kind": "hold", "value": 0.0})
	return options


func _apply(p: SimPlayer, choice: Dictionary) -> void:
	if String(choice["kind"]) != "hold":
		p.holding_since = -1.0
	elif p.holding_since < 0.0 or p.holding_since < p.received_at:
		p.holding_since = state.clock
	match String(choice["kind"]):
		"clear":
			var side: float = choice.get("side", 1.0 if p.pos.y >= 0.0 else -1.0)
			var flank := Vector2(p.pos.x + state.attack_sign(p.team) * cfg.area_depth, side * (cfg.half_width - 1.0))
			actions.pass_to_point(p, engine.clamp_to_pitch(flank, 0.5))
		"shot":
			actions.shoot(p, choice["aim"])
		"pass":
			var mate := state.player(choice["to"])
			if mate != null:
				actions.pass_to(p, mate)
		"dribble":
			p.dribble_dir = choice["dir"]
			_go(p, p.pos + p.dribble_dir * 3.0, false)
			p.desired_speed = p.max_speed * 0.8
		_:
			# Keep the ball: turn the body between ball and the nearest opponent.
			p.dribble_dir = Vector2.ZERO
			p.target = p.pos
			p.desired_speed = 0.0
			p.set_action("shield", state.clock)
