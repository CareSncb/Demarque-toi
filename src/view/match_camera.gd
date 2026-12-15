class_name MatchCamera
extends Camera3D
## Side-on "TV" camera for the landscape match: placed beyond the near touch
## line, it slides along the pitch to follow the ball and the child's player.
## Home team attacks to the right of the screen.

var _target_x := 0.0
## Opening shot: seconds left, and its full length.
var _intro_left := 0.0
var _intro_length := 1.0
## Next replay_view jumps straight to its spot (a cut, as on TV).
var _cut := false


## Starts centred on the pitch.
func setup() -> void:
	fov = GameData.view("camera_fov")
	near = 0.3
	far = 200.0
	_target_x = 0.0
	_place(0.0)


## Starts the opening shot: high and wide over the pitch, it swoops down to
## the usual side camera in `seconds` (it fits in the kickoff wait).
func start_intro(seconds: float) -> void:
	_intro_left = seconds
	_intro_length = maxf(seconds, 0.01)


func in_intro() -> bool:
	return _intro_left > 0.0


## Follows a weighted point between the ball and the child's player.
func follow(ball: Vector2, human: Vector2, delta: float, child: Variant = null, goal := 0.0, action_zoom := 0.0) -> void:
	var weight := lerpf(GameData.view("camera_follow_ball"), 0.95, goal)
	var wanted := lerpf(human.x, ball.x, weight)
	var limit := GameData.view("camera_x_limit") + 5.0 * goal
	var smoothing := 1.0 - exp(-delta * GameData.view("camera_smoothing"))
	_target_x = lerpf(_target_x, clampf(wanted, -limit, limit), smoothing)
	_place(_target_x)
	var actual: Vector2 = human if child == null else child
	var close := 1.0 - smoothstep(3.0, 11.0, ball.distance_to(actual))
	var target := GameData.view("camera_fov") - 2.7 * close - maxf(5.0 * goal, action_zoom)
	# Fit both feet and heads using the camera-space frustum, even on narrow screens.
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	var required := 0.0
	for point: Vector2 in [ball, actual, human]:
		for height: float in [0.0, 2.1]:
			var local := to_local(Vector3(point.x, height, point.y))
			var extent := maxf(absf(local.y), absf(local.x) / aspect)
			required = maxf(required, rad_to_deg(2.0 * atan2(extent, -local.z * 0.93)))
	fov = clampf(maxf(required, lerpf(fov, target, smoothing)), 30.0, 105.0)
	if _intro_left > 0.0:
		_intro_left = maxf(0.0, _intro_left - delta)
		_blend_intro(smoothstep(0.0, 1.0, _intro_left / _intro_length))


## Mixes the usual pose with the opening shot (w = 1: all opening shot).
func _blend_intro(w: float) -> void:
	var play_pos := position
	var play_look := Vector3(_target_x, 0.0, GameData.view("camera_target_z"))
	var turn := GameData.view("intro_turn") * w
	var wide := Vector3(sin(turn) * GameData.view("intro_distance"), GameData.view("intro_height"),
		cos(turn) * GameData.view("intro_distance"))
	position = play_pos.lerp(wide, w)
	look_at(play_look.lerp(Vector3.ZERO, w), Vector3.UP)
	fov = lerpf(fov, GameData.view("intro_fov"), w)


## Goal replay: a camera low behind the goal line corner on the scoring
## side, looking at the ball (a broadcast replay angle).
func cut() -> void:
	_cut = true


func replay_view(ball: Vector3, side: float, delta: float, cfg: SimConfig) -> void:
	var spot := Vector3(side * (cfg.half_length + GameData.view("replay_camera_back")), GameData.view("replay_camera_height"), cfg.half_width * 0.6)
	var smoothing := 1.0 - exp(-delta * GameData.view("camera_smoothing"))
	position = spot if _cut else position.lerp(spot, smoothing)
	look_at(Vector3(ball.x, ball.y * 0.5 + 0.4, ball.z), Vector3.UP)
	fov = GameData.view("replay_camera_fov") if _cut else lerpf(fov, GameData.view("replay_camera_fov"), smoothing)
	_cut = false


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
