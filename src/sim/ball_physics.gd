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
	pos += vel * dt


## A copy of this ball (for predictions).
func copy() -> BallPhysics:
	var other := BallPhysics.new()
	other.pos = pos
	other.height = height
	other.vel = vel
	other.vz = vz
	other.spin = spin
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
