class_name MatchCamera
extends Camera3D
## Side-on "TV" camera for the landscape match: placed beyond the near touch
## line, it slides along the pitch to follow the ball and the child's player.
## Home team attacks to the right of the screen.

var _target_x := 0.0


## Starts centred on the pitch.
func setup() -> void:
	fov = GameData.view("camera_fov")
	near = 0.3
	far = 200.0
	_target_x = 0.0
	_place(0.0)


## Follows a weighted point between the ball and the child's player.
func follow(ball: Vector2, human: Vector2, delta: float) -> void:
	var weight := GameData.view("camera_follow_ball")
	var wanted := ball.x * weight + human.x * (1.0 - weight)
	var limit := GameData.view("camera_x_limit")
	wanted = clampf(wanted, -limit, limit)
	_target_x = lerpf(_target_x, wanted, clampf(delta * GameData.view("camera_smoothing"), 0.0, 1.0))
	_place(_target_x)


func _place(x: float) -> void:
	var look := Vector3(x, 0.0, GameData.view("camera_target_z"))
	position = Vector3(x, GameData.view("camera_height"), GameData.view("camera_distance"))
	look_at(look, Vector3.UP)


## Ground point (field coordinates) under a screen position, or null.
func field_point(screen: Vector2) -> Variant:
	var origin := project_ray_origin(screen)
	var normal := project_ray_normal(screen)
	if absf(normal.y) < 0.0001:
		return null
	var distance := -origin.y / normal.y
	if distance < 0.0:
		return null
	var hit := origin + normal * distance
	return Vector2(hit.x, hit.z)


## Converts a joystick vector (screen space, y down) into a field direction,
## following what the child sees: up on the screen = away from the camera.
func screen_to_field_direction(stick: Vector2) -> Vector2:
	return screen_vector_to_field(stick, global_basis)


## Pure version of screen_to_field_direction for a camera basis (tests).
static func screen_vector_to_field(stick: Vector2, camera_basis: Basis) -> Vector2:
	var right := Vector3(camera_basis.x.x, 0.0, camera_basis.x.z).normalized()
	var forward := Vector3(-camera_basis.z.x, 0.0, -camera_basis.z.z).normalized()
	var world := right * stick.x + forward * -stick.y
	return Vector2(world.x, world.z).limit_length(1.0) if stick.length() > 0.0 else Vector2.ZERO
