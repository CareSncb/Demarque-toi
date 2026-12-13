class_name SituationDiagram
extends Control
## A small pitch seen from above, drawn from a coach snapshot: everybody where
## they were at the moment of the error, the child with his yellow ring, the
## better place (green circle) and the arrow to it. Reused later by the replay
## and the parent area.

const GRASS := Color("#3f9b4a")
const GRASS_DARK := Color("#378a41")
const LINE := Color(1, 1, 1, 0.9)
const CHILD := Color("#ffd23f")
const BETTER := Color("#3ddc84")

var snapshot: Dictionary = {}
var pitch_length := 35.0
var pitch_width := 25.0
var team_colors: Array[Color] = [Color("#2f7de1"), Color("#e2453c")]
var label_you := "Toi"
var label_better := "Meilleure place"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Draws `snap` (EducationalFeedback.snapshot()).
func show_snapshot(snap: Dictionary) -> void:
	snapshot = snap
	queue_redraw()


## Screen position of field point (x, y), keeping the pitch's proportions.
func to_screen(field: Vector2) -> Vector2:
	var area := _pitch_rect()
	return area.position + Vector2(
		(field.x / pitch_length + 0.5) * area.size.x,
		(field.y / pitch_width + 0.5) * area.size.y)


func _pitch_rect() -> Rect2:
	var margin := 10.0
	var avail := size - Vector2(margin, margin) * 2.0
	var scale := minf(avail.x / pitch_length, avail.y / pitch_width)
	var dims := Vector2(pitch_length, pitch_width) * scale
	return Rect2((size - dims) * 0.5, dims)


func _draw() -> void:
	var area := _pitch_rect()
	draw_rect(area.grow(6.0), GRASS_DARK)
	var stripes := 7
	for i in stripes:
		var stripe := Rect2(area.position + Vector2(area.size.x * i / stripes, 0), Vector2(area.size.x / stripes, area.size.y))
		draw_rect(stripe, GRASS if i % 2 == 0 else GRASS_DARK)
	draw_rect(area, LINE, false, 2.0)
	var mid_top := to_screen(Vector2(0, -pitch_width * 0.5))
	draw_line(mid_top, to_screen(Vector2(0, pitch_width * 0.5)), LINE, 2.0)
	draw_arc(to_screen(Vector2.ZERO), 3.0 * area.size.x / pitch_length, 0, TAU, 32, LINE, 2.0)
	for side: float in [-1.0, 1.0]:
		var box_a := to_screen(Vector2(side * pitch_length * 0.5, -6.0))
		var box_b := to_screen(Vector2(side * (pitch_length * 0.5 - 6.0), 6.0))
		draw_rect(Rect2(Vector2(minf(box_a.x, box_b.x), box_a.y), Vector2(absf(box_b.x - box_a.x), box_b.y - box_a.y)), LINE, false, 2.0)
		var goal_a := to_screen(Vector2(side * pitch_length * 0.5, -1.5))
		var goal_b := to_screen(Vector2(side * pitch_length * 0.5, 1.5))
		draw_line(goal_a, goal_b, Color.WHITE, 6.0)
	if snapshot.is_empty():
		return
	var unit := area.size.x / pitch_length
	var child_at := Vector2.INF
	for p: Dictionary in snapshot.get("players", []):
		var at := to_screen(Vector2(float(p["x"]), float(p["y"])))
		var color := team_colors[int(p["team"])]
		if p.get("keeper", false):
			color = color.lightened(0.35)
		if p.get("human", false):
			child_at = at
			draw_circle(at, unit * 1.25, CHILD)
		draw_circle(at, unit * 0.85, Color(0, 0, 0, 0.35))
		draw_circle(at, unit * 0.75, color)
	var ball: Array = snapshot.get("ball", [0.0, 0.0])
	var ball_at := to_screen(Vector2(float(ball[0]), float(ball[1])))
	draw_circle(ball_at, unit * 0.45, Color.BLACK)
	draw_circle(ball_at, unit * 0.35, Color.WHITE)
	var ideal_raw: Array = snapshot.get("ideal", [])
	if ideal_raw.size() == 2 and child_at != Vector2.INF:
		var ideal := to_screen(Vector2(float(ideal_raw[0]), float(ideal_raw[1])))
		draw_arc(ideal, unit * 1.6, 0, TAU, 32, BETTER, 4.0)
		var dir := (ideal - child_at)
		if dir.length() > unit * 3.0:
			var from := child_at + dir.normalized() * unit * 1.5
			var to := ideal - dir.normalized() * unit * 1.8
			draw_line(from, to, BETTER, 5.0)
			var side := dir.normalized().orthogonal() * unit * 0.8
			var back := to - dir.normalized() * unit * 1.2
			draw_colored_polygon(PackedVector2Array([to + dir.normalized() * unit * 0.4, back + side, back - side]), BETTER)
		var font := get_theme_default_font()
		# Kept inside the drawing, even for a place near the side.
		var label_at := Vector2(clampf(ideal.x - 60.0, 0.0, maxf(0.0, size.x - 120.0)), ideal.y - unit * 2.2)
		draw_string_outline(font, label_at, label_better, HORIZONTAL_ALIGNMENT_CENTER, 120, 15, 5, Color.BLACK)
		draw_string(font, label_at, label_better, HORIZONTAL_ALIGNMENT_CENTER, 120, 15, BETTER)
		draw_string_outline(font, child_at + Vector2(-40, unit * 3.0), label_you, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, 5, Color.BLACK)
		draw_string(font, child_at + Vector2(-40, unit * 3.0), label_you, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, CHILD)
