class_name SnapshotBuffer
extends RefCounted
## Keeps the last simulation states so the 3D view can show them a little
## later (view_delay) and smoothly: the sim steps at 30 Hz, the screen at 60.
## Showing the past by a fraction of a second also lets an animation start
## BEFORE its ball contact, so the foot meets the ball on screen.

## Each snapshot: {t, pos: PackedVector2Array, facing: PackedVector2Array,
## ball: Vector3}.
var snapshots: Array[Dictionary] = []
var keep_seconds := 1.5


## Records the state of `state` at its current clock.
func record(state: MatchState) -> void:
	var marking := PackedByteArray()
	var impacts := PackedVector2Array()
	var leans := PackedVector2Array()
	var positions := PackedVector2Array()
	var facings := PackedVector2Array()
	for p in state.players:
		positions.append(p.pos)
		var touching := state.clock - p.lean_at
		leans.append(p.lean_normal * (1.0 - smoothstep(0.0, 0.25, touching)) if touching < 0.25 else Vector2.ZERO)
		var age := (state.clock - p.impact_at) / state.cfg.t("shoulder_recovery")
		var pulse := smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(0.18, 1.0, age))
		impacts.append(p.impact * pulse)
		var stance := 0
		if p.job in ["cover", "mark", "keeper", "press"]:
			stance = 1
		elif p.job in ["support", "run", "receive"]:
			stance = 2
		if p.call_until > state.clock and state.carrier_id != p.id:
			stance = 3
		marking.append(stance)
		facings.append(p.facing)
	var owner := state.carrier()
	var hands := owner.id if owner != null and owner.has_gloves_on_ball else -1
	var ball := Vector3(state.ball.pos.x, state.ball.height, state.ball.pos.y)
	if state.restart.has("crossing") and not state.restart.lineup:
		ball = state.restart.crossing
	if not snapshots.is_empty() and state.clock < float(snapshots[-1]["t"]):
		snapshots.clear()
	snapshots.append({"impacts": impacts, "leans": leans, "hands": hands, "lineup": state.restart.get("lineup", false), "carrier": state.carrier_id, "t": state.clock, "pos": positions, "facing": facings, "ball": ball, "marking": marking})
	while snapshots.size() > 2 and float(snapshots[-1]["t"]) - float(snapshots[0]["t"]) > keep_seconds:
		snapshots.pop_front()


## Clock of the newest snapshot (0 when empty).
func latest_time() -> float:
	return float(snapshots[-1]["t"]) if not snapshots.is_empty() else 0.0


## Interpolated view at time `t`: {pos, facing, vel, ball}; clamped to the
## oldest/newest snapshot. Empty dictionary when nothing was recorded.
func sample(t: float) -> Dictionary:
	if snapshots.is_empty():
		return {}
	var older: Dictionary = snapshots[0]
	var newer: Dictionary = snapshots[0]
	for snapshot in snapshots:
		newer = snapshot
		if float(snapshot["t"]) >= t:
			break
		older = snapshot
	# A cut to the centre circle is not a sprint across the pitch.
	if newer.get("lineup", false) and not older.get("lineup", false):
		if t < float(newer.t):
			newer = older
		else:
			older = newer
	var t0 := float(older["t"])
	var t1 := float(newer["t"])
	var w := 0.0 if t1 - t0 < 0.0001 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	var span := maxf(t1 - t0, 0.0001)
	var a: PackedVector2Array = older["pos"]
	var b: PackedVector2Array = newer["pos"]
	var fa: PackedVector2Array = older["facing"]
	var fb: PackedVector2Array = newer["facing"]
	var positions := PackedVector2Array()
	var facings := PackedVector2Array()
	var velocities := PackedVector2Array()
	var impacts := PackedVector2Array()
	var leans := PackedVector2Array()
	var lean_a: PackedVector2Array = older.get("leans", PackedVector2Array())
	var lean_b: PackedVector2Array = newer.get("leans", PackedVector2Array())
	for i in a.size():
		positions.append(a[i].lerp(b[i], w))
		impacts.append(older.impacts[i].lerp(newer.impacts[i], w))
		leans.append(lean_a[i].lerp(lean_b[i], w) if i < lean_a.size() and i < lean_b.size() else Vector2.ZERO)
		var facing := fa[i].lerp(fb[i], w)
		facings.append(facing.normalized() if facing.length() > 0.001 else fb[i])
		velocities.append((b[i] - a[i]) / span if t1 > t0 else Vector2.ZERO)
	var ball: Vector3 = (older["ball"] as Vector3).lerp(newer["ball"], w)
	return {"impacts": impacts, "leans": leans, "hands": older.get("hands", -1), "lineup": older.get("lineup", false), "carrier": older.get("carrier", -1), "pos": positions, "facing": facings, "vel": velocities, "ball": ball, "marking": older["marking"]}
