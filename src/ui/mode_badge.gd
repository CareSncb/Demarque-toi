extends Control
var kind: String
var accent: Color


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	draw_set_transform(Vector2(24, size.y * 0.5 - 1))
	var c := accent.lightened(0.38)
	match kind:
		"learn":
			draw_polyline(PackedVector2Array([Vector2(-12, -5), Vector2(0, -11), Vector2(12, -5), Vector2(0, 1), Vector2(-12, -5)]), c, 2.3, true)
			draw_polyline(PackedVector2Array([Vector2(-8, 0), Vector2(-8, 6), Vector2(0, 9), Vector2(8, 6), Vector2(8, 0)]), c, 2.3, true)
		"train":
			draw_colored_polygon(PackedVector2Array([Vector2(-9, 8), Vector2(0, -12), Vector2(9, 8)]), c)
			draw_line(Vector2(-12, 10), Vector2(12, 10), c, 3)
			draw_line(Vector2(-5, 2), Vector2(5, 2), Color("#153454"), 3)
		"challenge":
			for radius: float in [4.0, 10.0]:
				draw_arc(Vector2.ZERO, radius, 0, TAU, 28, c, 2.4, true)
			draw_line(Vector2.ZERO, Vector2(12, -12), c, 2.4, true)
		"moments":
			draw_arc(Vector2.ZERO, 10.0, -2.6, 2.8, 32, c, 2.5, true)
			draw_colored_polygon(PackedVector2Array([Vector2(-12, -11), Vector2(-12, -2), Vector2(-3, -4)]), c)
			draw_colored_polygon(PackedVector2Array([Vector2(-3, -5), Vector2(-3, 5), Vector2(5, 0)]), c)
