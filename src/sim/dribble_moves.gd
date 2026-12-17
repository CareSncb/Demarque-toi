class_name DribbleMoves
extends RefCounted
## Lot 25: one-against-one technique of the ball carrier and the defender's
## reaction. AI carriers choose hooks, step-overs, roulettes, body feints,
## nutmegs and changes of pace from the defender's position; the child's own
## moves (driven by MatchManager) get the same defender reaction.
## A defender facing the carrier may read the move; otherwise he is
## wrong-footed: pushed toward the fake side and slowed for a moment.
## Deterministic (only MatchState.rng) and free of any display code.
## Every number is in sim_tuning.json, section "dribble_moves".

const ACTIONS := ["hook_in", "hook_out", "stepover", "roulette", "body_feint", "nutmeg", "change_pace"]

var state: MatchState
var cfg: SimConfig
## The ball actions, held weakly: they hold these moves, and two RefCounted
## holding each other are never freed (one leak per match and per replay).
var actions: BallActions:
	get:
		return _actions.get_ref() as BallActions if _actions != null else null

var _actions: WeakRef


func _init(match_state: MatchState, ball_actions: BallActions) -> void:
	state = match_state
	cfg = match_state.cfg
	_actions = weakref(ball_actions)


## A move tuning value.
func d(key: String) -> float:
	return float(cfg.tuning.dribble_moves[key])


func spec(kind: String) -> Dictionary:
	return cfg.tuning.dribble_moves.moves[kind]


## True while `p` performs a move (until its end, exit included).
func active(p: SimPlayer) -> bool:
	return state.clock < p.move_until


## Direction the carrier is going: dribble direction, else facing.
func heading(p: SimPlayer) -> Vector2:
	return p.dribble_dir.normalized() if p.dribble_dir.length() > 0.1 else p.facing


## The opponent the carrier has to beat: nearest one in front within range.
func threat(c: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_gap := d("range")
	var ahead := heading(c)
	for o in state.players:
		if o.team == c.team or o.is_keeper and not state.in_own_area(o.team, o.pos):
			continue
		if o.stun > 0.0 or o.rise_until > state.clock:
			continue
		var gap := c.pos.distance_to(o.pos)
		if gap < best_gap and ahead.dot(c.pos.direction_to(o.pos)) > d("front_cos"):
			best = o
			best_gap = gap
	return best


## Defender committing to the ball: legs apart, weight forward.
func lunging(o: SimPlayer) -> bool:
	if o.wants_tackle or o.challenge_until > state.clock or (o.action == "tackle" and state.clock - o.action_time < d("lunge_window")):
		return true
	# Charging in at speed: the stride opens the legs.
	var c := state.carrier()
	return c != null and c.team != o.team and o.vel.dot(o.pos.direction_to(c.pos)) > d("lunge_speed")


## AI carrier: may start a move against the defender in front.
func consider(c: SimPlayer) -> void:
	if c.is_human or c.is_keeper or active(c) or state.clock < c.move_ready or c.has_gloves_on_ball or c.must_pass:
		return
	if state.carrier_id != c.id or c.pos.distance_to(state.ball.pos) > cfg.t("touch_reach") or c.stun > 0.0:
		return
	var o := threat(c)
	if o == null:
		return
	# Each approach gets its own trigger distance: moves start near or far.
	if c.move_against != o.id or state.clock - c.move_start > d("approach_memory"):
		c.move_against = o.id
		c.move_start = state.clock
		c.move_trigger = state.rng.randf_range(d("trigger_min"), d("range"))
	if c.pos.distance_to(o.pos) > c.move_trigger:
		return
	c.move_ready = state.clock + d("roll_interval")
	var chances: Array = cfg.tuning.dribble_moves.chance
	var level := clampi(int(cfg.tuning.get("ai_level", 2)), 0, chances.size() - 1)
	if state.rng.randf() >= float(chances[level]) * lerpf(d("skill_low"), d("skill_high"), c.skill):
		return
	start(c, o, choose(c, o))


## Picks the move that suits where the defender stands and what he does.
func choose(c: SimPlayer, o: SimPlayer) -> String:
	var ahead := heading(c)
	var rel := o.pos - c.pos
	var gap := rel.length()
	var lateral := ahead.cross(rel)
	if gap < d("nutmeg_range") and absf(lateral) < d("nutmeg_width") and lunging(o) and state.rng.randf() < d("nutmeg_share"):
		return "nutmeg"
	if ahead.dot(rel / gap) < d("side_cos") and gap < d("roulette_range"):
		return "roulette"
	var weights: Dictionary = {}
	for kind: String in ["hook_in", "hook_out", "stepover", "body_feint", "change_pace"]:
		var s := spec(kind)
		if gap >= float(s.min_gap) and gap <= float(s.max_gap):
			if kind == "change_pace" and c.vel.length() > d("pace_max_speed"):
				continue
			weights[kind] = float(s.weight)
	if weights.is_empty():
		return "body_feint"
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := state.rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return weights.keys()[weights.size() - 1]


## Starts `kind` against defender `o`. Works for the AI and, without the ball
## handling, for the child (see child_move).
func start(c: SimPlayer, o: SimPlayer, kind: String) -> void:
	var s := spec(kind)
	var ahead := heading(c)
	var lateral := ahead.cross(o.pos - c.pos)
	# Go to the side the defender is not covering.
	var side := -signf(lateral) if absf(lateral) > 0.05 else (1.0 if state.rng.randf() < 0.5 else -1.0)
	if kind == "hook_in" or kind == "hook_out":
		# Inside: toward the middle of the pitch; outside: toward the touchline.
		var middle := -signf(c.pos.y) if absf(c.pos.y) > 0.3 else side
		var middle_side := signf(ahead.cross(Vector2(0.0, middle)))
		if middle_side == 0.0:
			middle_side = side
		side = middle_side if kind == "hook_in" else -middle_side
	var exit := ahead.rotated(side * float(s.turn)) if kind != "nutmeg" else ahead
	if kind == "roulette":
		exit = ahead.rotated(-signf(lateral if absf(lateral) > 0.05 else side) * float(s.turn))
		side = signf(ahead.cross(exit))
	c.move_kind = kind
	c.move_start = state.clock
	c.move_until = state.clock + float(s.duration)
	c.move_released = false
	c.move_exit = exit.normalized()
	c.move_side = side
	c.move_against = o.id
	c.skill_side = -side if kind in ["stepover", "body_feint"] else side
	c.set_action(kind, state.clock)
	if not c.is_human:
		c.desired_speed = c.max_speed * float(s.slow)
		c.target = c.pos + ahead * 2.0
		c.think_timer = maxf(c.think_timer, float(s.duration) + d("exit_commit"))
	state.log_event("skill", c.team, c.id, {"kind": kind, "against": o.id})


## The child's move (MatchManager handles the ball): only the defender's reaction.
func child_move(c: SimPlayer, o: SimPlayer, kind: String) -> void:
	if o == null or not spec_known(kind):
		return
	c.move_kind = kind
	c.move_start = state.clock
	c.move_until = state.clock + cfg.t("skill_duration")
	c.move_released = false
	c.move_exit = heading(c)
	c.move_side = c.skill_side
	c.move_against = o.id


func spec_known(kind: String) -> bool:
	return cfg.tuning.dribble_moves.moves.has(kind)


## Advances moves: at the release moment the ball goes to the exit and the
## defender reacts.
func step() -> void:
	for c in state.players:
		if c.move_kind == "":
			continue
		if state.clock >= c.move_until:
			c.move_kind = ""
			continue
		var s := spec(c.move_kind)
		var length := cfg.t("skill_duration") if c.is_human else float(s.duration)
		if not c.is_human and state.carrier_id == c.id and not c.move_released:
			c.desired_speed = c.max_speed * float(s.slow)
		if not c.move_released and state.clock - c.move_start >= length * float(s.release):
			c.move_released = true
			_release(c, s)


func _release(c: SimPlayer, s: Dictionary) -> void:
	var o := state.player(c.move_against)
	var kind := c.move_kind
	var owns := state.carrier_id == c.id
	if not c.is_human and not owns:
		c.move_until = state.clock
		return
	var read := o == null or reads(o, c, s)
	if kind == "nutmeg":
		_nutmeg(c, o, read)
	elif not c.is_human:
		c.dribble_dir = c.move_exit
		c.vel = c.vel.lerp(c.move_exit * maxf(c.vel.length(), d("exit_min_speed")), d("exit_grip"))
		c.target = c.pos + c.move_exit * 3.0
		c.desired_speed = c.max_speed * float(s.exit_speed)
		if kind != "change_pace":
			actions.dribble_touch(c, c.move_exit, true)
			c.set_action(kind, c.move_start)
	if o == null:
		return
	if read:
		state.log_event("skill_read", o.team, o.id, {"against": c.id, "kind": kind})
		return
	if o.is_human:
		# The child defends by himself: no automatic stumble, only the feint seen.
		return
	fool(o, c, float(s.fool_stun))


## True when the defender reads the move (facing the carrier and steady).
func reads(o: SimPlayer, c: SimPlayer, s: Dictionary) -> bool:
	if o.is_human:
		return false
	var facing := o.facing.dot(o.pos.direction_to(c.pos))
	if facing < d("read_facing_cos") or o.stun > 0.0:
		return false
	var chance := d("read_base") + (o.skill - c.skill) * d("read_skill") + float(s.read)
	return state.rng.randf() < clampf(chance, d("read_min"), d("read_max"))


## Wrong-footed defender: weight on the fake side, a moment to turn.
func fool(o: SimPlayer, c: SimPlayer, seconds: float) -> void:
	var ahead := heading(c)
	var fake := Vector2(-ahead.y, ahead.x) * -c.move_side
	if c.move_kind in ["change_pace", "nutmeg"]:
		fake = -ahead
	o.vel = o.vel * d("fool_keep") + fake * d("fool_push")
	o.stun = maxf(o.stun, seconds)
	o.tackle_cooldown = maxf(o.tackle_cooldown, seconds)
	o.wants_tackle = false
	o.challenge_until = -1.0
	o.wants_slide = false
	if c.move_kind != "change_pace":
		o.skill_side = c.move_side
		o.set_action("beaten", state.clock)
	state.log_event("dribble_beat", c.team, c.id, {"against": o.id, "kind": c.move_kind})


## Ball through the defender's legs; the carrier runs round him to collect it.
func _nutmeg(c: SimPlayer, o: SimPlayer, read: bool) -> void:
	if o == null:
		return
	var through := c.pos.direction_to(o.pos + c.pos.direction_to(o.pos) * d("nutmeg_beyond"))
	state.carrier_id = -1
	state.ball.kick(through, d("nutmeg_speed"))
	state.last_touch_team = c.team
	state.last_touch_id = c.id
	c.kick_cooldown = d("nutmeg_cooldown")
	if not read:
		o.legs_open_until = state.clock + d("legs_open")
		state.log_event("nutmeg", c.team, c.id, {"against": o.id})
	var side := Vector2(-through.y, through.x) * c.move_side
	c.move_exit = (through + side * d("nutmeg_round")).normalized()
	if not c.is_human:
		c.dribble_dir = through
		# Round the defender, then run onto the ball: think again once past him.
		c.target = o.pos + through * (d("nutmeg_beyond") + 0.6) + side * d("nutmeg_round")
		c.desired_speed = c.max_speed
		c.job = "chase"
		c.think_timer = d("nutmeg_rethink")


## Ball at the AI carrier's feet during the set-up of a move: kept close,
## dragged to the cutting side for a hook, rolled back under the sole for a roulette.
func guide(c: SimPlayer, dt: float) -> void:
	var s := spec(c.move_kind)
	var t := clampf((state.clock - c.move_start) / (float(s.duration) * float(s.release)), 0.0, 1.0)
	var ahead := heading(c)
	var right := Vector2(-ahead.y, ahead.x)
	var beat := sin(PI * t)
	var depth := cfg.t("duel_touch_reach")
	var offset := ahead * depth
	match c.move_kind:
		"hook_in", "hook_out":
			offset = ahead * depth * (1.0 - 0.4 * t) + right * c.move_side * cfg.t("duel_touch_side") * t
		"roulette":
			offset = ahead * depth * (1.0 - beat)
		"stepover", "body_feint":
			offset = ahead * depth + right * -c.move_side * cfg.t("duel_touch_side") * 0.3 * beat
	var ball := state.ball
	var before := ball.pos
	ball.pos = before.move_toward(c.pos + offset, (c.vel.length() + cfg.t("carry_rate")) * dt)
	ball.vel = (ball.pos - before) / dt
	ball.height = 0.0
	ball.vz = 0.0


## Where a nutmegged ball may pass: between the legs of a defender caught open.
func legs_open(p: SimPlayer) -> bool:
	return state.clock < p.legs_open_until


## Size of the next dribble touch: long when sprinting into space, short when
## a defender is close in front. Returns the push speed added to the run.
func touch_push(p: SimPlayer, dir: Vector2) -> float:
	var push := cfg.t("touch_push")
	var nearest := INF
	for o in state.players:
		if o.team != p.team and dir.dot(p.pos.direction_to(o.pos)) > 0.3:
			nearest = minf(nearest, p.pos.distance_to(o.pos))
	if nearest < d("tight_range"):
		return push * d("tight_factor")
	if nearest > d("space_range") and p.vel.length() > d("sprint_speed"):
		return push + d("sprint_push")
	# Jogging: softer touches, more of them, the ball closer to the feet.
	return push * clampf(p.vel.length() / d("sprint_speed"), d("jog_factor"), 1.0)


## Foot for the next touch (1 right, -1 left): the one on the ball's side,
## alternating when the ball is straight ahead. The touch nudges the ball
## slightly across, so the next one is for the other foot.
func next_foot(p: SimPlayer, dir: Vector2) -> float:
	var lateral := dir.cross(state.ball.pos - p.pos)
	# Quick touches go from one foot to the other unless the ball is well wide.
	var quick := state.clock - p.touch_at < d("quick_touch") and p.touch_foot != 0.0
	var margin := d("quick_side_margin") if quick else d("foot_side_margin")
	if absf(lateral) > margin:
		return 1.0 if lateral > 0.0 else -1.0
	return -p.touch_foot if p.touch_foot != 0.0 else 1.0


## Touch direction for `foot`: the inside of the foot sends the ball to a
## point ahead of the run, just across its line, ready for the other foot.
func touch_direction(p: SimPlayer, dir: Vector2, foot: float) -> Vector2:
	var right := Vector2(-dir.y, dir.x)
	# Back toward the running line and just across it, never far sideways.
	var lateral := right.dot(state.ball.pos - p.pos)
	var shift := clampf(-foot * d("touch_cross") - lateral, -d("touch_max_shift"), d("touch_max_shift"))
	return (dir * d("touch_aim_ahead") + right * shift).normalized()
