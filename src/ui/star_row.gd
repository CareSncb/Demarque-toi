class_name StarRow
extends Control
## A row of stars, `lit` of them filled (drawn, so no font needs a star glyph).

var count := 3:
	set(value):
		count = value
		queue_redraw()
var lit := 0:
	set(value):
		lit = value
		queue_redraw()
var star_size := 44.0:
	set(value):
		star_size = value
		custom_minimum_size = Vector2(star_size * count * 1.15, star_size)
		queue_redraw()

const FILL := Color("#ffd23f")
const EMPTY := Color(1, 1, 1, 0.25)
const EDGE := Color("#7a5a00")


func _init(stars: int = 3, size_px: float = 44.0) -> void:
	count = stars
	star_size = size_px
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var step := star_size * 1.15
	var start := (size.x - step * count) * 0.5 + step * 0.5
	for i in count:
		var centre := Vector2(start + step * i, size.y * 0.5)
		var points := PackedVector2Array()
		for k in 10:
			var radius := star_size * (0.5 if k % 2 == 0 else 0.22)
			var angle := -PI / 2.0 + k * PI / 5.0
			points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, FILL if i < lit else EMPTY)
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, EDGE if i < lit else Color(0, 0, 0, 0.3), 2.0, true)
