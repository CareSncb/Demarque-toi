class_name ScoreChart
extends Control
## The overall tactical score of the last matches as a line (0 to 100).
## A match without a score (-1) leaves a gap in the line.

var values: Array[int] = []
var ink := Color.WHITE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300, 170)


## Shows `scores`, oldest first.
func show_values(scores: Array[int]) -> void:
	values = scores
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var left := 34.0
	var area := Rect2(left, 10.0, size.x - left - 10.0, size.y - 22.0)
	for level: int in [0, 50, 100]:
		var y := area.end.y - area.size.y * level / 100.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(ink, 0.25), 1.0)
		draw_string(font, Vector2(0, y + 5.0), str(level), HORIZONTAL_ALIGNMENT_RIGHT, left - 6.0, 13, Color(ink, 0.7))
	if values.is_empty():
		return
	var step := area.size.x / maxf(values.size() - 1, 1)
	var previous := Vector2.INF
	for i in values.size():
		var v := values[i]
		if v < 0:
			previous = Vector2.INF
			continue
		var x := area.position.x + (step * i if values.size() > 1 else area.size.x * 0.5)
		var point := Vector2(x, area.end.y - area.size.y * v / 100.0)
		if previous != Vector2.INF:
			draw_line(previous, point, Color("#ffd23f"), 3.0, true)
		previous = point
	for i in values.size():
		var v := values[i]
		if v < 0:
			continue
		var x := area.position.x + (step * i if values.size() > 1 else area.size.x * 0.5)
		var point := Vector2(x, area.end.y - area.size.y * v / 100.0)
		var last := i == values.size() - 1
		draw_circle(point, 7.0 if last else 5.0, Color("#ffd23f") if last else Color.WHITE)
		if last:
			draw_string(font, point + Vector2(-20, -12), str(v), HORIZONTAL_ALIGNMENT_CENTER, 40, 16, Color("#ffd23f"))
