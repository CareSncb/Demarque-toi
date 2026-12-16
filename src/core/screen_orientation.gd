class_name ScreenOrientation
extends RefCounted
## Menus are portrait, the match is landscape. Switches the device orientation
## and the 2D design size together; on a computer the window is resized.

const PORTRAIT_SIZE := Vector2i(390, 844)
const LANDSCAPE_SIZE := Vector2i(844, 390)
const DESKTOP_SCALE := 1.5
const ODIN_SIZE := Vector2i(1920, 1080)

## The orientation the current screen wants.
static var wanted := DisplayServer.SCREEN_PORTRAIT


static func handheld() -> bool:
	return OS.has_feature("android") or "--odin=1" in OS.get_cmdline_user_args()


## Portrait for iPhone, landscape on the Odin.
static func portrait(tree: SceneTree) -> void:
	if handheld():
		landscape(tree)
		return
	_apply(tree, PORTRAIT_SIZE, DisplayServer.SCREEN_PORTRAIT)


## Landscape for the match.
static func landscape(tree: SceneTree) -> void:
	_apply(tree, LANDSCAPE_SIZE, DisplayServer.SCREEN_LANDSCAPE)


## A web page on a touch screen cannot turn the device: it asks the child.
static func asks_to_turn() -> bool:
	return OS.has_feature("web") and DisplayServer.is_touchscreen_available()


## True when the device is held the other way from what the screen wants.
static func wrong_way(window: Vector2) -> bool:
	return asks_to_turn() and (wanted == DisplayServer.SCREEN_LANDSCAPE) != (window.x > window.y)


static func _apply(tree: SceneTree, design: Vector2i, orientation: DisplayServer.ScreenOrientation) -> void:
	wanted = orientation
	if handheld():
		design = Vector2i(848, 477)
	tree.root.content_scale_size = design
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(orientation)
	elif OS.has_feature("web") or "--web=1" in OS.get_cmdline_user_args():
		# The page fills the browser window: nothing to resize. The upright
		# menus keep their shape (dark bands at the sides of a wide window);
		# the match spreads over the whole window.
		tree.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP if orientation == DisplayServer.SCREEN_PORTRAIT \
			else Window.CONTENT_SCALE_ASPECT_EXPAND
		RenderingServer.set_default_clear_color(Color("#07142a"))
	elif DisplayServer.get_name() != "headless":
		var size := Vector2i(Vector2(design) * DESKTOP_SCALE)
		if handheld():
			# The Odin 2 screen: measure on a computer at the console's resolution.
			size = ODIN_SIZE
		DisplayServer.window_set_size(size)
		var screen := DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
