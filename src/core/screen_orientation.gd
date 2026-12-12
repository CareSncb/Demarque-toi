class_name ScreenOrientation
extends RefCounted
## Menus are portrait, the match is landscape. Switches the device orientation
## and the 2D design size together; on a computer the window is resized.

const PORTRAIT_SIZE := Vector2i(390, 844)
const LANDSCAPE_SIZE := Vector2i(844, 390)
const DESKTOP_SCALE := 1.5


## Portrait for menus.
static func portrait(tree: SceneTree) -> void:
	_apply(tree, PORTRAIT_SIZE, DisplayServer.SCREEN_PORTRAIT)


## Landscape for the match.
static func landscape(tree: SceneTree) -> void:
	_apply(tree, LANDSCAPE_SIZE, DisplayServer.SCREEN_LANDSCAPE)


static func _apply(tree: SceneTree, design: Vector2i, orientation: DisplayServer.ScreenOrientation) -> void:
	tree.root.content_scale_size = design
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(orientation)
	elif DisplayServer.get_name() != "headless":
		var size := Vector2i(Vector2(design) * DESKTOP_SCALE)
		DisplayServer.window_set_size(size)
		var screen := DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
