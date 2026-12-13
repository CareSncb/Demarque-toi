class_name MatchAvatar
extends Node3D
## One footballer on screen: a MangaRig placed and animated from the simulation.
## It does not decide anything; MatchScreen gives it a position, a facing, a
## speed and the actions to play. During a gesture (pass, shot...) the body
## keeps the direction of that gesture.

var sim_id := -1
var rig: MangaRig
var max_speed := 5.0
var _pending: Array[Dictionary] = []
var _busy_until := -1.0
var _gesture_facing := Vector2.ZERO


## Builds the look of `player` in `team`'s kit.
func setup(id: int, player: PlayerData, team: TeamData, top_speed: float) -> void:
	sim_id = id
	max_speed = top_speed
	scale = Vector3.ONE * GameData.view("player_scale")
	rig = MangaRig.new()
	add_child(rig)
	rig.apply_look(player, team)
	rig.play_state("idle", 0.0)


## Places the avatar (field coordinates) and blends idle/jog/sprint by speed.
func show_motion(field_pos: Vector2, facing: Vector2, velocity: Vector2) -> void:
	position = Vector3(field_pos.x, 0.0, field_pos.y)
	var look := velocity if velocity.length() > 0.4 else facing
	if _busy_until > 0.0 and _gesture_facing.length() > 0.01:
		look = _gesture_facing
	if look.length() > 0.01:
		var dir := Vector3(look.x, 0.0, look.y).normalized()
		basis = Basis.looking_at(dir, Vector3.UP).scaled(scale)
	rig.set_locomotion(velocity.length() / maxf(max_speed, 0.1))


## Queues an animation plan from ActionAnimator.plan() (optional "facing").
func queue_action(plan: Dictionary) -> void:
	_pending.append(plan)


## Starts every queued action whose start time has been reached on screen.
func update_actions(view_time: float) -> void:
	var still: Array[Dictionary] = []
	for plan in _pending:
		if view_time >= float(plan["start"]):
			if view_time < float(plan["start"]) + float(plan["duration"]):
				rig.play_state(String(plan["state"]), GameData.view("blend_seconds"), float(plan["duration"]), String(plan["clip"]))
				_busy_until = float(plan["start"]) + float(plan["duration"])
				_gesture_facing = plan.get("facing", Vector2.ZERO)
		else:
			still.append(plan)
	_pending = still
	if _busy_until > 0.0 and view_time >= _busy_until:
		_busy_until = -1.0
		_gesture_facing = Vector2.ZERO
		rig.play_state("run", 0.1)


## True while a gesture is playing.
func is_busy() -> bool:
	return _busy_until > 0.0


## Forgets queued and playing gestures (the shown time jumps: replay).
func clear_actions() -> void:
	_pending.clear()
	_busy_until = -1.0
	_gesture_facing = Vector2.ZERO
	rig.play_state("run", 0.05)


## Pending plans (tests).
func pending_count() -> int:
	return _pending.size()
