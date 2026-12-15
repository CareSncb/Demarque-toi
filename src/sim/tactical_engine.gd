class_name TacticalEngine
extends RefCounted
## Reads the pitch like a coach. Independent of graphics: pure functions of the
## match state. Used by the AI to move and decide, and later by PositionAnalyzer
## to compute where the child should stand.
##
## Core idea, a simplified "pitch control": who can reach a point first.
##   time_to_reach(p, x) = reaction + |x - (p.pos + p.vel * reaction)| / max_speed
##   control(x, team)    = sigmoid((t_opponents - t_team) / control_softness)

var state: MatchState
var cfg: SimConfig
var child_input: PlayerController

## Ball path cached for the current tick (see ball_path()).
var _path_tick := -1
var _path: Array[Vector3] = []
const PATH_SAMPLE := 0.1


func _init(match_state: MatchState) -> void:
	state = match_state
	cfg = match_state.cfg


static func sigmoid(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))


## Seconds `p` needs to reach `point`, counting his reaction and current momentum.
func time_to_reach(p: SimPlayer, point: Vector2) -> float:
	var start := p.pos + p.vel * p.reaction
	return p.reaction + start.distance_to(point) / maxf(p.max_speed, 0.1) + p.stun


## Fastest arrival time of `team` at `point` (skipping `exclude_id`).
func team_time(team: int, point: Vector2, exclude_id: int = -1) -> float:
	var best := INF
	for p in state.players:
		if p.team == team and p.id != exclude_id:
			best = minf(best, time_to_reach(p, point))
	return best


## Probability 0..1 that `team` wins a ball sent to `point`.
func control(point: Vector2, team: int) -> float:
	var ours := team_time(team, point)
	var theirs := team_time(1 - team, point)
	return sigmoid((theirs - ours) / cfg.t("control_softness"))


## How free `p` would be at `point`: opponents' arrival time against his own.
func free_at(p: SimPlayer, point: Vector2) -> float:
	var mine := time_to_reach(p, point)
	var theirs := team_time(1 - p.team, point)
	return sigmoid((theirs - mine) / cfg.t("control_softness"))


## Pressure on `p`: 1 when an opponent is touching him, 0 beyond 5 m.
func pressure_on(p: SimPlayer) -> float:
	var nearest := INF
	for o in state.players:
		if o.team != p.team:
			nearest = minf(nearest, o.pos.distance_to(p.pos))
	return clampf((5.0 - nearest) / 4.2, 0.0, 1.0)


## Probability 0..1 that a ground ball from `from` to `to` at `speed` gets through.
## For each opponent: compare when the ball passes his closest point on the line
## with when he can get there (minus his reach).
func lane_safety(from: Vector2, to: Vector2, team: int, speed: float, skip_keeper: bool = false) -> float:
	var seg := to - from
	var length := seg.length()
	if length < 0.1:
		return 1.0
	var dir := seg / length
	var safety := 1.0
	for o in state.players:
		if o.team == team or (skip_keeper and o.is_keeper):
			continue
		var along := clampf((o.pos - from).dot(dir), 0.0, length)
		var closest := from + dir * along
		var t_ball := along / maxf(speed, 0.1)
		var gap := maxf(0.0, o.pos.distance_to(closest) - cfg.t("intercept_reach"))
		# A ball played straight at a player needs no reaction to be stopped.
		var react := o.reaction * clampf(gap, 0.0, 1.0)
		var t_opp := react + gap / maxf(o.max_speed, 0.1) + o.stun
		var risk := sigmoid((t_ball - t_opp) / cfg.t("lane_softness"))
		safety *= 1.0 - risk * 0.95
	return safety


## Danger of having the ball at `point` for `team`: 0 far away, 1 at the goal mouth.
func threat(point: Vector2, team: int) -> float:
	var goal := state.opp_goal(team)
	var dist := point.distance_to(goal)
	var near := clampf(1.0 - dist / (cfg.length * 0.85), 0.0, 1.0)
	var central := 1.0 - clampf(absf(point.y) / cfg.half_width, 0.0, 1.0) * 0.35
	return pow(near, 1.4) * central


func guides_pass(receiver: SimPlayer) -> bool:
	return receiver.is_human and child_input != null and cfg.tuning.has("child_pass") and (child_input.manual or child_input.assist_idle)


## Integrate the stick, braking and grass drag on the same ticks as the match.
## Neither the real player nor the ball is moved by the prediction.
func child_pass_plan(receiver: SimPlayer) -> Dictionary:
	var rules: Dictionary = cfg.tuning.child_pass
	var start := state.ball.pos
	var pos := receiver.pos
	var velocity := receiver.vel
	var axis := start.direction_to(pos)
	var stick := child_input.move if child_input.active else Vector2.ZERO
	var pace := stick * receiver.max_speed
	var power := float(rules.speed_base) + start.distance_to(pos) * float(rules.speed_per_m)
	power += maxf(0.0, pace.dot(axis)) * float(rules.pace_factor) + absf(pace.cross(axis)) * float(rules.cross_factor)
	var speed := minf(power, float(rules.max_speed))
	var dt := cfg.t("fixed_dt")
	var travel := 0.0
	var distance := 0.0
	var rolling := speed
	var acceleration := cfg.t("rolling_decel")
	var drag := cfg.t("rolling_drag")
	var held := child_input.held
	var hold := cfg.t("run_hold_seconds")
	var initial := cfg.t("run_initial_speed")
	var running := stick.length() >= cfg.t("run_threshold")
	var reached := false
	for i in ceili(float(rules.prediction_seconds) / dt):
		travel += dt
		var ramp := minf(1.0, (held + travel) / hold) if running else 0.0
		velocity = SimPlayer.next_velocity(velocity, pace * lerpf(initial, 1.0, ramp), dt, cfg)
		pos += velocity * dt
		rolling = maxf(0.0, rolling - (acceleration + drag * rolling) * dt)
		distance += rolling * dt
		if distance >= start.distance_to(pos):
			reached = true
			break
	var aim := clamp_to_pitch(pos, cfg.t("carry_close"))
	var lane := lane_safety(start, aim, receiver.team, start.distance_to(aim) / travel)
	# Do not choose a route that crosses a teammate standing in front of the receiver.
	for mate in state.teammates(receiver):
		if mate.id == state.carrier_id or mate.pos.distance_to(start) <= cfg.t("kick_reach"):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(mate.pos, start, aim)
		if closest.distance_to(mate.pos) < cfg.t("control_radius"):
			lane = 0.0
			break
	return {"aim": aim, "speed": speed, "lane": lane, "reachable": reached and aim.distance_to(pos) < float(rules.control_reach)}


## Speed of a pass over `distance` metres.
func pass_speed_for(distance: float) -> float:
	return clampf(cfg.t("pass_speed_base") + distance * cfg.t("pass_speed_per_m"), cfg.t("pass_speed_min"), cfg.t("pass_speed_max"))


func wide_attack(point: Vector2, team: int) -> bool:
	return absf(point.y) >= cfg.t("cross_width") and absf(state.opp_goal(team).x - point.x) <= cfg.t("cross_depth")


func is_cross(origin: Vector2, target: Vector2, team: int) -> bool:
	return wide_attack(origin, team) and absf(target.y) <= cfg.goal_width and target.distance_to(state.opp_goal(team)) <= cfg.t("finish_range") and absf(origin.y - target.y) >= cfg.goal_width


## Quality 0..1 of a shot from `point` by `team`: goal angle, distance,
## defenders in the way and how much of the goal the keeper leaves.
## Returns {quality, aim}.
func shot_quality(point: Vector2, team: int) -> Dictionary:
	var goal := state.opp_goal(team)
	var half_goal := cfg.goal_width * 0.5
	var post_a := goal + Vector2(0.0, -half_goal)
	var post_b := goal + Vector2(0.0, half_goal)
	var angle := absf((post_a - point).angle_to(post_b - point))
	var angle_score := clampf(angle / 0.6, 0.0, 1.0)
	var dist := point.distance_to(goal)
	var dist_score := clampf(1.0 - dist / cfg.t("shot_range"), 0.0, 1.0)
	var keeper := state.keeper(1 - team)
	var aim := goal
	var keeper_score := 1.0
	if keeper != null:
		var inset := half_goal - 0.35
		var left := goal + Vector2(0.0, -inset)
		var right := goal + Vector2(0.0, inset)
		aim = left if absf(keeper.pos.y - left.y) > absf(keeper.pos.y - right.y) else right
		keeper_score = clampf(absf(keeper.pos.y - aim.y) / cfg.goal_width + 0.15, 0.15, 1.0)
		if absf(keeper.pos.x - goal.x) > 4.0:
			keeper_score = 1.0
	var block := lane_safety(point, aim, team, cfg.t("shot_speed"), true)
	return {"quality": angle_score * dist_score * block * keeper_score, "aim": aim}


## Ball path for this tick, cached (Vector3(x, y, height) every PATH_SAMPLE s).
func ball_path() -> Array[Vector3]:
	if _path_tick != state.tick:
		_path = state.ball.predict_path(cfg, cfg.t("intercept_horizon"), PATH_SAMPLE)
		_path_tick = state.tick
	return _path


## Earliest point where `p` can meet the moving ball: {point, time}.
func intercept(p: SimPlayer) -> Dictionary:
	var ball := state.ball
	if ball.speed() < 0.3 and not ball.is_airborne():
		return {"point": ball.pos, "time": time_to_reach(p, ball.pos)}
	var path := ball_path()
	for i in path.size():
		var sample := path[i]
		if sample.z > 1.6:
			continue
		var point := Vector2(sample.x, sample.y)
		var at := (i + 1) * PATH_SAMPLE
		if time_to_reach(p, point) <= at:
			return {"point": clamp_to_pitch(point, -0.3), "time": at}
	var last := path[path.size() - 1]
	var end := clamp_to_pitch(Vector2(last.x, last.y), -0.3)
	return {"point": end, "time": maxf(time_to_reach(p, end), path.size() * PATH_SAMPLE)}


## Formation anchor of `p` for a phase ("attack", "defend", "kickoff"), shifted
## with the ball so the block slides together.
# Read the first steps of a run without predicting an entire dribble.
func defensive_read(runner: SimPlayer) -> Vector2:
	var lead := runner.vel * cfg.t("defence_preview")
	return clamp_to_pitch(runner.pos + lead.limit_length(cfg.t("defence_lead_limit")), 0.5)


func pressure_point(carrier: SimPlayer, team: int) -> Vector2:
	var read := defensive_read(carrier)
	return read + read.direction_to(state.own_goal(team)) * cfg.t("press_distance")


func anchor(p: SimPlayer, phase: String) -> Vector2:
	var slot := cfg.formation_slot(phase, p.role)
	var sign := state.attack_sign(p.team)
	var x_from_own := slot.x * cfg.length
	var y := slot.y * cfg.half_width
	if phase != "kickoff" and not p.is_keeper:
		var ball_progress := state.progress_of(p.team, state.ball.pos)
		x_from_own += (ball_progress - 0.5) * cfg.length * cfg.t("shape_shift_x")
		y += state.ball.pos.y * cfg.t("shape_shift_y")
	if phase == "attack":
		y *= float(p.style.get("width", 1.0))
	x_from_own = clampf(x_from_own, 2.0, cfg.length - 2.0)
	if phase == "kickoff":
		x_from_own = minf(x_from_own, cfg.half_length - 1.0)
	var point := Vector2(-cfg.half_length * sign + x_from_own * sign, y)
	return clamp_to_pitch(point, 1.0)


## Where a supporting player looks for his spot, and the spot he compares with
## (his current one). Just after the ball is won (counter-attack) the
## midfielders and the forward look AHEAD of the ball: a safe spot behind it
## is not an offensive solution. Returns {home, current}.
func support_search(p: SimPlayer, from: Vector2, counter: bool, current: Vector2) -> Dictionary:
	var home := anchor(p, "attack")
	if p.role == "FWD" and not p.is_keeper:
		# The forward holds the high line: in the opposing half, ahead of the
		# ball, a little short of the goal line. Supports from there.
		var sign_f := state.attack_sign(p.team)
		var line := forward_line(from, p.team)
		home.x = sign_f * maxf(home.x * sign_f, line)
		home = clamp_to_pitch(home, 1.0)
		var floor_ahead := line - cfg.t("fwd_line_slack") - from.x * sign_f
		if counter:
			floor_ahead = maxf(floor_ahead, cfg.t("counter_ahead") * 0.5)
		if (current.x - from.x) * sign_f < floor_ahead:
			current = home
		return {"home": home, "current": current, "min_ahead": floor_ahead}
	if counter and not p.is_keeper and p.role != "DEF":
		var sign := state.attack_sign(p.team)
		var ahead := cfg.t("counter_ahead")
		home.x = sign * maxf(home.x * sign, from.x * sign + ahead)
		home = clamp_to_pitch(home, 1.0)
		if (current.x - from.x) * sign < ahead * 0.5:
			current = home
		return {"home": home, "current": current, "min_ahead": ahead * 0.5}
	return {"home": home, "current": current, "min_ahead": -INF}


## Attack-axis depth (x times attack sign) the forward holds when his team has
## the ball: at least `fwd_min_depth` into the opposing half and `fwd_ahead`
## ahead of the ball, at most `fwd_goal_gap` from the goal line.
func forward_line(ball_from: Vector2, team: int) -> float:
	var ahead := ball_from.x * state.attack_sign(team) + cfg.t("fwd_ahead")
	return minf(maxf(cfg.t("fwd_min_depth"), ahead), cfg.half_length - cfg.t("fwd_goal_gap"))


## `point` kept inside the pitch with a margin.
func clamp_to_pitch(point: Vector2, margin: float) -> Vector2:
	return Vector2(
		clampf(point.x, -cfg.half_length + margin, cfg.half_length - margin),
		clampf(point.y, -cfg.half_width + margin, cfg.half_width - margin))


## How good `point` is for `p` to offer a pass to the ball at `ball_from`.
## Returns {score, open, space, distance, progress, threat, crowd, edge, anchor}:
## the parts are kept so a correction can say WHY a spot is good.
func support_value(p: SimPlayer, point: Vector2, ball_from: Vector2, home: Vector2) -> Dictionary:
	var dist := point.distance_to(ball_from)
	var open := lane_safety(ball_from, point, p.team, pass_speed_for(dist))
	var space := free_at(p, point)
	var dist_score := exp(-pow((dist - cfg.t("support_ideal_distance")) / cfg.t("support_distance_width"), 2.0))
	if dist < 3.0:
		dist_score *= dist / 3.0
	var sign := state.attack_sign(p.team)
	var progress := clampf((point.x - ball_from.x) * sign / 10.0, -1.0, 1.0)
	var danger := threat(point, p.team)
	var crowd := 0.0
	var spacing := cfg.t("spacing_min")
	for mate in state.team_players(p.team):
		if mate.id == p.id or mate.is_keeper:
			continue
		var gap := mate.pos.distance_to(point)
		if gap < spacing:
			crowd += (spacing - gap) / spacing
	var edge_gap := minf(cfg.half_width - absf(point.y), cfg.half_length - absf(point.x))
	var edge := clampf((1.5 - edge_gap) / 1.5, 0.0, 1.0)
	var away := maxf(0.0, point.distance_to(home) - cfg.t("anchor_free_radius"))
	var score := cfg.t("w_open") * open + cfg.t("w_space") * space + cfg.t("w_distance") * dist_score \
		+ cfg.t("w_progress") * progress + cfg.t("w_threat") * danger - cfg.t("w_crowd") * crowd \
		- cfg.t("w_edge") * edge - cfg.t("w_anchor") * away
	return {"score": score, "open": open, "space": space, "distance": dist_score,
		"progress": progress, "threat": danger, "crowd": crowd, "edge": edge, "anchor": away}


## Best spot near `home` for `p` to support the ball at `ball_from`.
## `current` gets a small bonus so players do not twitch between equal spots.
## Returns {point, score, parts}.
## `min_ahead`: only spots at least that far ahead of the ball (counter-attack).
func best_support_point(p: SimPlayer, ball_from: Vector2, home: Vector2, current: Vector2, min_ahead: float = -INF) -> Dictionary:
	var sign := state.attack_sign(p.team)
	var radius := cfg.t("support_search_radius")
	var step := cfg.t("support_grid_step")
	var best_point := clamp_to_pitch(current, 0.8)
	var best_parts := support_value(p, best_point, ball_from, home)
	var best_score: float = best_parts["score"] + cfg.t("hysteresis")
	var steps := int(radius / step)
	for ix in range(-steps, steps + 1):
		for iy in range(-steps, steps + 1):
			var offset := Vector2(ix * step, iy * step)
			if offset.length() > radius:
				continue
			var point := clamp_to_pitch(home + offset, 0.8)
			if (point.x - ball_from.x) * sign < min_ahead:
				continue
			var parts := support_value(p, point, ball_from, home)
			if parts["score"] > best_score:
				best_score = parts["score"]
				best_point = point
				best_parts = parts
	return {"point": best_point, "score": best_score, "parts": best_parts}


## Depth-run target for `p` behind the opposing back line, or {} when there is
## no line to run behind. Returns {point, score}.
func run_point(p: SimPlayer, ball_from: Vector2) -> Dictionary:
	var sign := state.attack_sign(p.team)
	# Deepest opposing field player toward their own goal = their last line.
	var deepest := -INF
	for o in state.outfield(1 - p.team):
		deepest = maxf(deepest, o.pos.x * sign)
	if deepest == -INF:
		return {}
	var depth := minf(deepest + cfg.t("run_depth"), cfg.half_length - 2.0)
	if depth <= p.pos.x * sign + 1.0:
		return {}
	# Lane chosen by the brain for this run, held until the run ends.
	if state.clock < p.run_lane_until:
		var held := clamp_to_pitch(Vector2(depth * sign, p.run_lane), 1.0)
		return {"point": held, "score": support_value(p, held, ball_from, held)["score"], "kind": "held"}
	# Straight run down the channel, or a diagonal run across the defender.
	var side := signf(p.pos.y) if absf(p.pos.y) > 0.5 else (1.0 if p.id % 2 == 0 else -1.0)
	var lanes := {"depth": p.pos.y * 0.7, "cross": p.pos.y - side * cfg.t("cross_run_shift")}
	if absf(p.pos.y) < cfg.t("cross_run_shift") * 0.5:
		lanes["cross"] = -side * cfg.t("cross_run_shift")
	var best := {}
	for kind: String in lanes:
		var point := clamp_to_pitch(Vector2(depth * sign, float(lanes[kind])), 1.0)
		var score: float = support_value(p, point, ball_from, point)["score"]
		if best.is_empty() or score > float(best.score):
			best = {"point": point, "score": score, "kind": kind}
	return best
