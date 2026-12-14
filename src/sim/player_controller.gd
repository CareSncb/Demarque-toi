class_name PlayerController
extends RefCounted
## The child's intentions, independent of the input device (touch, keyboard).
## While `active` is false the player runs on autopilot (same AI as the others).

## Direction and strength 0..1 of the run.
var move := Vector2.ZERO
## True while the child is steering; false = autopilot.
var active := false
var manual := false
var assist_idle := false
var idle_seconds := 0.0
var held := 0.0
var last_heading := Vector2.ZERO
var flick_age := 0.0
var skill_left := 0.0
var recovery := 0.0
var protecting := false
var stride := 0.0
var _pass_point: Variant = null
var _shoot := false
var _tackle := false
var _slide := false
var _call := false


func ask_for_ball() -> void:
	_call = true


func take_call() -> bool:
	var wanted := _call
	_call = false
	return wanted


## Sets the run direction (length 0..1). A non-zero move turns autopilot off.
func set_move(direction: Vector2) -> void:
	move = direction.limit_length(1.0)
	if move.length() > 0.05:
		active = true
		idle_seconds = 0.0


## Asks for a pass toward `point` (the nearest teammate to it receives).
func request_pass(point: Vector2) -> void:
	_pass_point = point
	active = true
	idle_seconds = 0.0


## Asks for a shot.
func request_shot() -> void:
	_shoot = true
	active = true
	idle_seconds = 0.0


## Asks for a standing tackle.
func request_slide() -> void:
	_slide = true
	active = true
	idle_seconds = 0.0


func take_slide() -> bool:
	var wanted := _slide
	_slide = false
	return wanted


func request_tackle() -> void:
	_tackle = true
	active = true
	idle_seconds = 0.0


## Everything the controller holds, to replay the same inputs later.
func capture() -> Dictionary:
	return {"call": _call, "held": held, "heading": last_heading, "age": flick_age, "skill": skill_left,
		"recovery": recovery, "protect": protecting, "stride": stride, "manual": manual, "assist_idle": assist_idle, "idle_seconds": idle_seconds, "move": move, "active": active, "pass": _pass_point, "shoot": _shoot, "tackle": _tackle, "slide": _slide}


## Puts back what capture() returned.
func restore(data: Dictionary) -> void:
	_call = bool(data.get("call", false))
	held = float(data.get("held", 0.0))
	last_heading = data.get("heading", Vector2.ZERO)
	flick_age = float(data.get("age", 0.0))
	skill_left = float(data.get("skill", 0.0))
	recovery = float(data.get("recovery", 0.0))
	protecting = bool(data.get("protect", false))
	stride = float(data.get("stride", 0.0))
	manual = bool(data.get("manual", false))
	assist_idle = bool(data.get("assist_idle", false))
	idle_seconds = float(data.get("idle_seconds", 0.0))
	move = data["move"]
	active = data["active"]
	_pass_point = data["pass"]
	_shoot = data["shoot"]
	_tackle = data["tackle"]
	_slide = data.get("slide", false)


## Returns and clears the pending pass point (null if none).
func take_pass() -> Variant:
	var point: Variant = _pass_point
	_pass_point = null
	return point


## Returns and clears the pending shot request.
func take_shot() -> bool:
	var wanted := _shoot
	_shoot = false
	return wanted


## Returns and clears the pending tackle request.
func take_tackle() -> bool:
	var wanted := _tackle
	_tackle = false
	return wanted
