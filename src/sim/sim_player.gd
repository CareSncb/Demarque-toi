class_name SimPlayer
extends RefCounted
## One player of the simulation: body state, current team job and visible action.
## Movement is steering toward `target` with acceleration limits, so players
## curve, brake and turn like children running rather than snapping to points.

var traits: Dictionary = {}
## Team style (data/sim_tuning.json `team_styles`), shared by the five players.
var style: Dictionary = {}
var scanned_until := -1.0
var assisted_by := -1
var received_at := -100.0
## Since when the AI carrier keeps the ball standing still (-1: not holding).
var holding_since := -1.0
var run_kind := ""
## Depth run chosen by the team brain: lane (y) held until `run_lane_until`.
var run_lane := 0.0
var run_lane_until := -100.0
var run_start := -100.0
var run_origin := Vector2.ZERO
var run_pivot := -1
var run_base := Vector2.ZERO
var run_retreat := 0.0
var impact_at := -100.0
var impact := Vector2.ZERO
var press_logged := -100.0
var settle_until := -1.0
var call_until := -1.0
var skill_side := 1.0


func begin_run(kind: String, pivot: SimPlayer, base: Vector2, clock: float) -> void:
	run_kind = kind
	run_start = clock
	run_origin = pos
	run_base = base
	run_pivot = pivot.id
	run_retreat = 0.0
	think_timer = 0.0


func route_target(state: MatchState) -> Vector2:
	var play: Dictionary = state.cfg.tuning.team_play.plays[run_kind]
	var forward := state.attack_sign(team)
	if run_kind == "overlap":
		return run_base + Vector2(forward * float(play.forward), signf(run_base.y) * float(play.lateral))
	var back := state.clock - run_start < float(play.turn)
	return run_origin + Vector2(forward * (-float(play.back) if back else float(play.forward)), 0.0)


func run_ready(pivot: SimPlayer, state: MatchState) -> bool:
	if run_kind == "" or run_pivot != pivot.id:
		return false
	var play: Dictionary = state.cfg.tuning.team_play.plays[run_kind]
	if state.clock - run_start > float(play.duration):
		return false
	if run_kind == "double_run":
		var advancing := vel.x * state.attack_sign(team) > 0.0
		var beyond := (pos.x - run_origin.x) * state.attack_sign(team) >= float(play.min_gain)
		return run_retreat >= float(play.min_retreat) and (advancing or beyond)
	return (pos.y - run_base.y) * signf(run_base.y) >= float(play.outside)


func lead_on_route(state: MatchState, travel: float) -> Vector2:
	var endpoint := route_target(state)
	return pos.move_toward(endpoint, max_speed * travel)


func completed_run(pivot: SimPlayer, state: MatchState) -> bool:
	if not run_ready(pivot, state):
		return false
	var forward := state.attack_sign(team)
	if run_kind == "overlap":
		return (pos.x - run_base.x) * forward > 0.0 and (run_origin.x - run_base.x) * forward <= 0.0
	return (pos.x - run_origin.x) * forward >= float(state.cfg.tuning.team_play.plays.double_run.min_gain)


func sees(point: Vector2, clock: float, book: Dictionary) -> bool:
	return traits.is_empty() or clock < scanned_until or pos.distance_to(point) <= float(book.near) or facing.dot(pos.direction_to(point)) >= float(book.vision_cos)


var id := 0
## 0 = home (attacks +x), 1 = away.
var team := 0
## Formation role: GK, DEF, LEFT, RIGHT, FWD.
var role := ""
var is_keeper := false
## True for the child's player (moved by PlayerController when it is active).
var is_human := false

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := Vector2.RIGHT
## Point the player is running to and the speed wanted on the way.
var target := Vector2.ZERO
var desired_speed := 0.0
## Direction the carrier dribbles in (zero = keep the ball close / shield).
var dribble_dir := Vector2.ZERO

## Technique and decision quality, 0..1.
var skill := 0.6
var max_speed := 5.0
## Personal reaction time, in seconds.
var reaction := 0.3

## Team job given by TeamBrain: shape, support, run, press, cover, mark,
## chase, receive, carry, keeper, take.
var job := "shape"
## Opponent id this player marks (job "mark"), else -1.
var mark_id := -1
## Last visible action, for presentation and statistics: run, pass, shot,
## control, miscontrol, dribble, shield, tackle, beaten, save, dive, slide,
## stumble, fall, hurdle, and the moves of DribbleMoves.ACTIONS.
var action := "idle"
var action_time := 0.0

## Timers (seconds).
var think_timer := 0.0
var kick_cooldown := 0.0
var tackle_cooldown := 0.0
var stun := 0.0
var hold_timer := 0.0
var dives_until := -1.0
## Keeper coming for a high ball until then, to `claim_point` (lot 28).
var claim_until := -1.0
var claim_point := Vector2.ZERO
var save_target := Vector2.ZERO
var save_height := 0.0
var save_lead := 0.0
var has_gloves_on_ball := false
var caught_at := -1.0
## Set by the AI when it wants to try a standing tackle this tick.
var wants_tackle := false
var challenge_until := -1.0
var slide_started := -100.0
var slide_dir := Vector2.ZERO
var slide_contact := false
## Lot 24 body contacts (DuelPhysics). Time the slide met the ball, and
## whether its legs already met a body.
var slide_ball_at := -100.0
var slide_body_hit := false
## Set by the AI when it wants to slide this tick.
var wants_slide := false
## Imbalance from contacts: 0 steady, stumbles then falls past thresholds.
var balance_loss := 0.0
## On the turf until down_until, getting up until rise_until.
var down_until := -1.0
var rise_until := -1.0
## Field direction the body was pushed in by the last stumble or fall.
var reaction_dir := Vector2.ZERO
## Shoulder to shoulder with an opponent: direction to him, last time touched.
var lean_normal := Vector2.ZERO
var lean_at := -100.0
## Evasion of a sliding tackle: decided for evade_at, in the air until evade_until.
var evade_at := -1.0
var evade_from := -1
var evade_until := -1.0
## A restart taker that must pass (goal kick, corner).
var must_pass := false
## Lot 25 one-against-one moves (DribbleMoves): kind ("" when none), start,
## end, whether the ball already went to the exit, exit direction, side
## (+1 right of the run), defender id, next allowed decision.
var move_kind := ""
var move_start := -100.0
var move_until := -1.0
var move_released := false
var move_exit := Vector2.ZERO
var move_side := 1.0
var move_against := -1
var move_ready := -1.0
var move_trigger := 0.0
## Time of the last dribble touch.
var touch_at := -100.0
## A nutmegged defender: the ball may pass between his legs until then.
var legs_open_until := -1.0
## Foot of the last dribble touch: 1 right, -1 left.
var touch_foot := -1.0


## Records a visible action.
func set_action(name: String, clock: float) -> void:
	action = name
	action_time = clock


## Moves the player one step toward `target`.
func steer(dt: float, cfg: SimConfig) -> void:
	var wanted_speed := desired_speed
	if stun > 0.0:
		wanted_speed = minf(wanted_speed, max_speed * 0.25)
	var to_target := target - pos
	var dist := to_target.length()
	var slow_radius := cfg.t("arrive_radius")
	if dist < slow_radius:
		wanted_speed *= dist / slow_radius
	var desired := Vector2.ZERO
	if dist > 0.05:
		desired = to_target / dist * wanted_speed
	vel = next_velocity(vel, desired, dt, cfg)
	pos += vel * dt
	var look := vel if vel.length() > 0.3 else dribble_dir
	if look.length() > 0.01:
		facing = facing.slerp(look.normalized(), clampf(cfg.t("turn_rate") * dt, 0.0, 1.0)).normalized()


## Counts timers down.
func tick_timers(dt: float) -> void:
	think_timer -= dt
	kick_cooldown = maxf(0.0, kick_cooldown - dt)
	tackle_cooldown = maxf(0.0, tackle_cooldown - dt)
	stun = maxf(0.0, stun - dt)


## Shared by the real movement and the read-only prediction of a pass.
static func next_velocity(current: Vector2, desired: Vector2, dt: float, cfg: SimConfig) -> Vector2:
	var change := desired - current
	var limit := cfg.t("accel") if desired.length() >= current.length() else cfg.t("decel")
	# Turning hard at speed costs grip: sharp turns accelerate less.
	if current.length() > 1.0 and desired.length() > 0.1:
		var turn := current.normalized().dot(desired.normalized())
		limit *= lerpf(0.55, 1.0, (turn + 1.0) * 0.5)
	var max_change := limit * dt
	if change.length() > max_change:
		change = change.normalized() * max_change
	return current + change
