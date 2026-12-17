class_name DuelPhysics
extends RefCounted
## Body contacts of the simulation (lot 24): shoulder duels, loss of balance,
## stumbles and falls, fouls, sliding-tackle contacts with the legs, evasions
## and the ball bouncing off bodies that cannot play it.
## Deterministic (only MatchState.rng) and free of any display code.
## Every number is in sim_tuning.json, section "duels".

var state: MatchState
var cfg: SimConfig
## A foul waiting for the manager's whistle: {team, spot} or empty.
var whistle: Dictionary = {}


func _init(match_state: MatchState) -> void:
	state = match_state
	cfg = match_state.cfg


## A duel tuning value.
func d(key: String) -> float:
	return float(cfg.tuning.duels[key])


## True while `p` is on the ground or getting up after a fall.
func grounded(p: SimPlayer) -> bool:
	return state.clock < p.rise_until


## Balance comes back with time; touching shoulders fade.
func step(dt: float) -> void:
	var recovery := d("balance_recovery") * dt
	for p in state.players:
		p.balance_loss = maxf(0.0, p.balance_loss - recovery)


## Movement of a fallen player: a short skid on the turf, then still while rising.
func ground_step(p: SimPlayer, dt: float) -> void:
	if state.clock < p.down_until:
		p.vel = p.vel.move_toward(Vector2.ZERO, d("fall_skid") * dt)
	else:
		p.vel = Vector2.ZERO
	p.pos += p.vel * dt
	p.target = p.pos
	p.desired_speed = 0.0
	p.wants_tackle = false


## Opponents shoulder to shoulder (no impulse): remembered for the display.
func lean(a: SimPlayer, b: SimPlayer, normal: Vector2) -> void:
	a.lean_normal = normal
	a.lean_at = state.clock
	b.lean_normal = -normal
	b.lean_at = state.clock


## After a shoulder impulse along `normal` (from a to b): each body loses some
## balance depending on the angle it was hit from, its skill and protection.
## A hard charge from behind on the carrier is a foul.
func after_impulse(a: SimPlayer, b: SimPlayer, normal: Vector2, impulse: Vector2, closing: float) -> void:
	for pair in [[a, b, normal, -impulse], [b, a, -normal, impulse]]:
		var p: SimPlayer = pair[0]
		var other: SimPlayer = pair[1]
		var toward_other: Vector2 = pair[2]
		var push: Vector2 = pair[3]
		var seen := p.facing.dot(toward_other)
		if state.carrier_id == p.id and seen < d("behind_cos") and closing >= d("charge_foul_speed") and whistle.is_empty():
			foul(other, p, "charge")
			return
		unbalance(p, push.length() * d("balance_per_impulse") * brace(p, seen), push)


## Multiplier of balance loss: braced when facing the contact, weaker from behind.
func brace(p: SimPlayer, seen: float) -> float:
	var angle := d("brace_side")
	if seen > d("front_cos"):
		angle = d("brace_front")
	elif seen < d("behind_cos"):
		angle = d("brace_behind")
	var steady := d("skill_steady")
	var factor := angle * lerpf(1.0 + steady * 0.5, 1.0 - steady * 0.5, p.skill)
	if state.carrier_id == p.id and p.dribble_dir.length() < 0.1:
		factor *= d("shield_steady")
	return factor


## Adds `loss` to the player's imbalance and plays the matching reaction.
func unbalance(p: SimPlayer, loss: float, push: Vector2) -> void:
	if loss <= 0.0 or p.has_gloves_on_ball or grounded(p) or p.dives_until > state.clock:
		return
	p.balance_loss = minf(d("balance_max"), p.balance_loss + loss)
	if p.balance_loss >= d("fall_at"):
		fall(p, push)
	elif p.balance_loss >= d("stumble_at") and not (p.action == "stumble" and state.clock - p.action_time < d("stumble_seconds")):
		stumble(p, push)


## Catching steps: slowed, a short stun, the ball escapes a carrier's feet.
func stumble(p: SimPlayer, push: Vector2) -> void:
	p.reaction_dir = push.normalized() if not push.is_zero_approx() else -p.facing
	p.stun = maxf(p.stun, d("stumble_seconds"))
	p.vel *= d("stumble_slow")
	p.vel += p.reaction_dir * d("stumble_drift")
	p.set_action("stumble", state.clock)
	var lost := _lose_ball(p)
	state.log_event("stumble", p.team, p.id, {"lost_ball": lost})


## Down on the turf, then up again. Soft and short: this is a children's game.
func fall(p: SimPlayer, push: Vector2) -> void:
	p.reaction_dir = push.normalized() if not push.is_zero_approx() else -p.facing
	p.down_until = state.clock + d("fall_ground")
	p.rise_until = p.down_until + d("fall_rise")
	# The body keeps going a little: away from whoever caused the fall.
	p.vel += p.reaction_dir * d("fall_push")
	p.stun = maxf(p.stun, p.rise_until - state.clock)
	p.balance_loss = 0.0
	p.wants_tackle = false
	p.challenge_until = -1.0
	p.set_action("fall", state.clock)
	var lost := _lose_ball(p)
	state.log_event("fall", p.team, p.id, {"lost_ball": lost})


func _lose_ball(p: SimPlayer) -> bool:
	if state.carrier_id != p.id:
		return false
	state.carrier_id = -1
	state.ball.vel = p.vel * d("lost_ball_carry")
	p.kick_cooldown = maxf(p.kick_cooldown, d("lost_ball_cooldown"))
	return true


## Whistles a foul by `offender` on `victim`; the manager restarts with a free kick.
func foul(offender: SimPlayer, victim: SimPlayer, kind: String) -> void:
	if not whistle.is_empty():
		return
	var push := offender.pos.direction_to(victim.pos)
	if kind == "slide" or kind == "charge":
		fall(victim, push)
	else:
		stumble(victim, push)
	state.log_event("foul", offender.team, offender.id, {"against": victim.id, "kind": kind})
	var spot := victim.pos
	spot.x = clampf(spot.x, -cfg.half_length + 0.5, cfg.half_length - 0.5)
	spot.y = clampf(spot.y, -cfg.half_width + 0.5, cfg.half_width - 0.5)
	# Children's rules: no penalties here, the free kick moves to the area line.
	if state.in_own_area(offender.team, spot):
		var goal := state.own_goal(offender.team)
		spot.x = goal.x + signf(-goal.x) * (cfg.area_depth + d("free_kick_area_gap"))
	whistle = {"team": victim.team, "spot": spot}


## Standing tackle result: a hard tackle can unbalance the carrier.
func after_tackle(defender: SimPlayer, carrier: SimPlayer, won: bool) -> void:
	var closing := maxf(0.0, (defender.vel - carrier.vel).dot(defender.pos.direction_to(carrier.pos)))
	var seen := carrier.facing.dot(carrier.pos.direction_to(defender.pos))
	var loss := closing * d("tackle_balance") * brace(carrier, seen)
	if won:
		unbalance(carrier, loss, defender.pos.direction_to(carrier.pos) * closing)


## A sliding tackle that starts against a carrier: an AI carrier who sees it
## coming may decide to hop over the legs and knock the ball aside.
func slide_started(slider: SimPlayer) -> void:
	var c := state.carrier()
	if c == null or c.team == slider.team or c.is_human or c.has_gloves_on_ball:
		return
	var seen := c.facing.dot(c.pos.direction_to(slider.pos))
	var chance := d("evade_base") + d("evade_skill") * c.skill
	if seen > d("front_cos"):
		chance += d("evade_seen")
	elif seen < d("behind_cos"):
		chance += d("evade_blind")
	if state.rng.randf() < chance:
		c.evade_at = state.clock + c.reaction * d("evade_reaction")
		c.evade_from = slider.id


## Where to slide: the first point of the ball's path that the skid plus the
## extended leg can reach in time (dribbled balls move with their carrier).
func slide_aim(p: SimPlayer) -> Vector2:
	var drift := state.ball.vel
	var c := state.carrier()
	if c != null and c.team != p.team and c.vel.length() > drift.length():
		drift = c.vel
	drift = drift.limit_length(d("slide_aim_max_speed"))
	var drive := cfg.t("slide_drive")
	var leg := cfg.t("slide_reach") * d("slide_aim_leg")
	var step := cfg.t("fixed_dt")
	# A meeting point well inside the leg's reach.
	var t := step
	while t < drive:
		var u := t / drive
		var covered := cfg.t("slide_distance") * u * (2.0 - u) + leg - d("slide_aim_margin")
		var point := state.ball.pos + drift * t
		if p.pos.distance_to(point) <= covered:
			return point
		t += step
	# Out of comfortable reach: cut across the path rather than chase it.
	var lead := clampf(p.pos.distance_to(state.ball.pos) / d("slide_aim_speed"), step, d("slide_aim_lead"))
	var across := c.vel if c != null and c.team != p.team else state.ball.vel
	return state.ball.pos + across.limit_length(d("slide_aim_max_speed")) * lead


## Performs scheduled evasions, before the slide reaches the ball this tick.
func evasions() -> void:
	for c in state.players:
		if c.evade_at < 0.0 or state.clock < c.evade_at:
			continue
		c.evade_at = -1.0
		var slider := state.player(c.evade_from)
		if slider == null or slider.slide_contact or state.clock - slider.slide_started > cfg.t("slide_drive"):
			continue
		if state.carrier_id == c.id and c.pos.distance_to(slider.pos) <= d("evade_distance"):
			evade(c, slider)
		elif state.carrier_id == c.id:
			# Still too far: wait for the legs to come closer.
			c.evade_at = state.clock + cfg.t("fixed_dt")
			c.evade_from = slider.id


## Hop over a sliding opponent and knock the ball away from the legs.
func evade(c: SimPlayer, slider: SimPlayer) -> void:
	var side := slider.slide_dir.orthogonal()
	if side.dot(c.pos - slider.pos) < 0.0:
		side = -side
	var forward := c.dribble_dir if not c.dribble_dir.is_zero_approx() else c.facing
	var knock := (forward + side * d("evade_angle")).normalized()
	if forward.dot(slider.slide_dir) < d("behind_cos"):
		# Head-on: the ball goes round the legs, mostly sideways.
		knock = (side + forward * d("evade_head_on_forward")).normalized()
	if state.carrier_id == c.id:
		state.carrier_id = -1
		state.ball.kick(knock, c.vel.length() + d("evade_touch"))
		state.last_touch_team = c.team
		state.last_touch_id = c.id
		c.kick_cooldown = d("evade_cooldown")
	c.vel += side * d("evade_push")
	c.evade_until = state.clock + d("evade_seconds")
	c.skill_side = 1.0 if forward.cross(side) >= 0.0 else -1.0
	c.set_action("hurdle", state.clock)
	state.log_event("evade", c.team, c.id, {"against": slider.id})


## Legs of a sliding player meeting the ball, then bodies. Returns true when
## the ball was won or a foul stopped the play.
func slide_contacts(p: SimPlayer, c: SimPlayer) -> bool:
	var age := state.clock - p.slide_started
	if age < d("slide_first_contact") or age > cfg.t("slide_drive"):
		return false
	var reach := cfg.t("slide_reach") * smoothstep(0.0, 0.16, age)
	var won := false
	var ball_free := c == null or not (c.team == p.team or c.has_gloves_on_ball or state.clock < c.settle_until)
	if not p.slide_contact and ball_free and state.ball.height <= d("slide_ball_height"):
		# Only where the extended lead leg really is: ahead of the hips, beside the boot.
		var offset := state.ball.pos - p.pos
		var along := offset.dot(p.slide_dir)
		var closest := p.slide_dir * clampf(along, 0.0, reach)
		if along >= d("slide_ball_near") and along <= reach + d("slide_ball_far") and offset.distance_to(closest) <= d("slide_ball_margin"):
			_slide_touch(p, c)
			won = true
	if p.slide_body_hit:
		return won
	for q in state.players:
		if q.team == p.team or q.has_gloves_on_ball or q.evade_until > state.clock or grounded(q):
			continue
		var off := q.pos - p.pos
		var along := clampf(off.dot(p.slide_dir), 0.0, reach)
		if off.distance_to(p.slide_dir * along) > cfg.t("player_radius") * 0.5 + d("slide_leg_width"):
			continue
		p.slide_body_hit = true
		if p.slide_contact and state.clock - p.slide_ball_at <= d("slide_late"):
			# Ball played first: a clean tackle, the opponent trips over the legs.
			stumble(q, p.slide_dir * d("trip_push"))
		else:
			foul(p, q, "slide")
			return true
		break
	return won


func _slide_touch(p: SimPlayer, c: SimPlayer) -> void:
	p.slide_contact = true
	p.slide_ball_at = state.clock
	state.carrier_id = -1
	state.ball.kick(clear_direction(p.slide_dir, p), d("slide_ball_speed"))
	state.last_touch_team = p.team
	state.last_touch_id = p.id
	if c != null:
		c.stun = cfg.t("tackle_stun") * 0.48
		state.log_event("tackle_won", p.team, p.id, {"against": c.id, "sliding": true})
	elif not state.pending_pass.is_empty() and state.pending_pass.team != p.team:
		state.log_event("interception", p.team, p.id, {"from": state.pending_pass.from})
	elif not state.pending_shot.is_empty() and state.pending_shot.team != p.team:
		state.log_event("block", p.team, p.id)
	state.pending_pass = {}
	state.pending_shot = {}


## Direction closest to `base` that sends the ball past every body, not through one.
func clear_direction(base: Vector2, kicker: SimPlayer) -> Vector2:
	var best := base
	var best_score := -INF
	var length := d("clear_length")
	for angle: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.3, -1.3]:
		var dir := base.rotated(angle)
		var clear := INF
		for q in state.players:
			if q == kicker:
				continue
			var rel := q.pos - state.ball.pos
			clear = minf(clear, rel.distance_to(dir * clampf(rel.dot(dir), 0.0, length)))
		var score := minf(clear, d("clear_enough")) - absf(angle) * d("clear_turn_cost")
		if score > best_score:
			best_score = score
			best = dir
	return best


## A free ball on the ground cannot pass through a body that is unable to play
## it (stunned, sliding, fallen, just kicked by someone else): it bounces off.
func deflect_ball(sliding: Callable) -> void:
	var ball := state.ball
	if state.carrier_id >= 0 or ball.height > d("deflect_height"):
		return
	var limit := d("body_radius")
	for p in state.players:
		if p.has_gloves_on_ball or (p.id == state.last_touch_id and p.kick_cooldown > 0.0) or state.clock < p.legs_open_until:
			continue
		var is_sliding: bool = sliding.call(p)
		if not (p.stun > 0.0 or is_sliding or p.kick_cooldown > 0.0 or grounded(p)):
			continue
		var point := p.pos
		if is_sliding:
			var reach := cfg.t("slide_reach")
			point = p.pos + p.slide_dir * clampf((ball.pos - p.pos).dot(p.slide_dir), 0.0, reach)
		var rel := ball.pos - point
		var dist := rel.length()
		if dist >= limit or dist < 0.0001:
			continue
		var n := rel / dist
		var vn := (ball.vel - p.vel).dot(n)
		if vn >= 0.0:
			continue
		ball.vel -= n * vn * (1.0 + d("deflect_restitution"))
		ball.pos = point + n * limit
		if not state.pending_shot.is_empty() and int(state.pending_shot.team) != p.team:
			state.log_event("block", p.team, p.id)
			state.pending_shot = {}
		state.last_touch_team = p.team
		state.last_touch_id = p.id
		state.log_event("deflection", p.team, p.id)
		return
