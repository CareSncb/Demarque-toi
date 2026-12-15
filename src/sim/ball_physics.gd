class_name BallPhysics
extends RefCounted
## The ball: ground position, height, velocity, vertical speed and spin.
## Rolling friction, air drag, gravity, bounces and curl (spin turns the velocity).
## Field coordinates: x along the length (team 0 attacks +x), y across the width.

## Ground position of the ball, in metres.
var pos := Vector2.ZERO
## Height above the ground, in metres.
var height := 0.0
## Ground velocity, in m/s.
var vel := Vector2.ZERO
## Vertical speed, in m/s (positive goes up).
var vz := 0.0
## Curl in rad/s: the ground velocity turns by spin * dt each step.
var spin := 0.0
## Hits on the goal frame so far ("post" or "bar" in `last_frame`).
var frame_hits := 0
var last_frame := ""


## Sends the ball in `direction` at `speed`, with an upward speed `lift` and a curl.
func kick(direction: Vector2, speed: float, lift: float = 0.0, curl: float = 0.0) -> void:
	vel = direction.normalized() * speed if direction.length() > 0.0001 else Vector2.ZERO
	vz = lift
	spin = curl


## Stops the ball dead at `point` on the ground.
func place(point: Vector2) -> void:
	pos = point
	vel = Vector2.ZERO
	height = 0.0
	vz = 0.0
	spin = 0.0


## True while the ball is in the air (or about to leave the ground).
func is_airborne() -> bool:
	return height > 0.001 or vz > 0.001


## Ground speed in m/s.
func speed() -> float:
	return vel.length()


## Advances the ball by `dt` seconds.
func step(dt: float, cfg: SimConfig) -> void:
	if is_airborne():
		vz -= cfg.t("gravity") * dt
		var air_speed := vel.length()
		vel -= vel * cfg.t("air_drag") * air_speed * dt
		height += vz * dt
		if height <= 0.0:
			height = 0.0
			if vz < -cfg.t("min_bounce_speed"):
				vz = -vz * cfg.t("bounce_restitution")
				vel *= cfg.t("bounce_friction")
			else:
				vz = 0.0
	else:
		var ground_speed := vel.length()
		if ground_speed > 0.0:
			var slowed := ground_speed - cfg.t("rolling_decel") * dt - cfg.t("rolling_drag") * ground_speed * dt
			vel = vel * (maxf(0.0, slowed) / ground_speed)
	if absf(spin) > 0.0001:
		if vel.length() > 0.5:
			vel = vel.rotated(spin * dt)
		spin = move_toward(spin, 0.0, cfg.t("spin_decay") * dt)
	if absf(pos.x) + vel.length() * dt > cfg.half_length - 0.5 and _hit_frame(dt, cfg):
		return
	pos += vel * dt


## Goal frame: two posts (vertical, at y = +-goal_width/2) and the bar (at
## goal_height), at both ends. The ball bounces off them like off a round
## bar: the speed along the contact normal is reversed and damped. Returns
## true when the ball hit the frame during this step (it is moved there).
func _hit_frame(dt: float, cfg: SimConfig) -> bool:
	var reach := cfg.t("ball_radius") + cfg.t("frame_radius")
	var end_x := signf(pos.x + vel.x * dt) * cfg.half_length
	var best_t := INF
	var normal := Vector3.ZERO
	var kind := ""
	# Posts: circles in the ground plane, for a ball below the bar.
	if height < cfg.goal_height:
		for side in [-1.0, 1.0]:
			var post := Vector2(end_x, side * cfg.goal_width * 0.5)
			var t := _first_contact(pos - post, vel, reach, dt)
			if t < best_t:
				var at := pos + vel * t - post
				best_t = t
				normal = Vector3(at.x, at.y, 0.0).normalized()
				kind = "post"
	# Bar: a circle in the (x, height) plane, for a ball between the posts.
	var bar_t := _first_contact(Vector2(pos.x - end_x, height - cfg.goal_height), Vector2(vel.x, vz), reach, dt)
	if bar_t < best_t and absf(pos.y + vel.y * bar_t) < cfg.goal_width * 0.5:
		var rel := Vector2(pos.x + vel.x * bar_t - end_x, height + vz * bar_t - cfg.goal_height)
		best_t = bar_t
		normal = Vector3(rel.x, 0.0, rel.y).normalized()
		kind = "bar"
	if kind == "":
		return false
	pos += vel * best_t
	height = maxf(0.0, height + vz * best_t)
	var v := Vector3(vel.x, vel.y, vz)
	var into := v.dot(normal)
	if into < 0.0:
		var bounce := cfg.t("frame_restitution")
		var tangent := (v - normal * into) * cfg.t("frame_friction")
		v = tangent - normal * into * bounce
	vel = Vector2(v.x, v.y)
	vz = v.z
	spin *= 0.3
	frame_hits += 1
	last_frame = kind
	return true


## Earliest time in [0, dt] when a point at `rel` moving at `v` comes within
## `reach` of the origin while approaching; INF when it does not.
static func _first_contact(rel: Vector2, v: Vector2, reach: float, dt: float) -> float:
	var a := v.length_squared()
	if a < 0.000001 or rel.dot(v) >= 0.0:
		return INF
	var b := 2.0 * rel.dot(v)
	var c := rel.length_squared() - reach * reach
	if c <= 0.0:
		return 0.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return INF
	var t := (-b - sqrt(disc)) / (2.0 * a)
	return t if t >= 0.0 and t <= dt else INF


## A copy of this ball (for predictions).
func copy() -> BallPhysics:
	var other := BallPhysics.new()
	other.pos = pos
	other.height = height
	other.vel = vel
	other.vz = vz
	other.spin = spin
	other.frame_hits = frame_hits
	return other


## Future positions every `sample` seconds up to `horizon`:
## each entry is Vector3(x, y, height); entry i is at time (i + 1) * sample.
func predict_path(cfg: SimConfig, horizon: float, sample: float = 0.1) -> Array[Vector3]:
	var ghost := copy()
	var path: Array[Vector3] = []
	var sub := 3
	var count := int(ceil(horizon / sample))
	for i in count:
		for _s in sub:
			ghost.step(sample / sub, cfg)
		path.append(Vector3(ghost.pos.x, ghost.pos.y, ghost.height))
	return path
