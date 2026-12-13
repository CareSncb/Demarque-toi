class_name FieldMap
extends SituationDiagram
## The pitch seen from above for the parent area: a heat map (where the child
## stood, from yellow to red) and/or the mistakes as dots (yellow: small
## placement mistake, orange: bad decision, red: mistake that cost the team).
## The child's team always attacks to the right.

const LEVEL_COLORS: Array[Color] = [Color.WHITE, Color("#ffd23f"), Color("#ff9800"), Color("#e53935")]

## Heat cells, row by row (heat_cols x heat_rows), already turned.
var heat_cells: Array = []
var heat_cols := 12
var heat_rows := 8
## Mistakes: [{x, y, level}], already turned.
var points: Array = []
## Written above the pitch, pointing to the right.
var arrow_text := ""


func _draw() -> void:
	super._draw()
	var area := _pitch_rect()
	var top := 0
	for v in heat_cells:
		top = maxi(top, int(v))
	if top > 0 and heat_cells.size() == heat_cols * heat_rows:
		var cell := Vector2(area.size.x / heat_cols, area.size.y / heat_rows)
		for row in heat_rows:
			for col in heat_cols:
				var value := float(heat_cells[row * heat_cols + col]) / top
				if value <= 0.0:
					continue
				var color := Color("#ffeb3b").lerp(Color("#e53935"), value)
				color.a = 0.25 + 0.55 * value
				draw_rect(Rect2(area.position + Vector2(col * cell.x, row * cell.y), cell), color)
	var unit := area.size.x / pitch_length
	for p: Dictionary in points:
		var at := to_screen(Vector2(float(p["x"]), float(p["y"])))
		var level := clampi(int(p.get("level", 1)), 1, 3)
		draw_circle(at, unit * 0.62, Color(0, 0, 0, 0.45))
		draw_circle(at, unit * 0.5, LEVEL_COLORS[level])
	if not arrow_text.is_empty():
		var font := get_theme_default_font()
		var at := Vector2(area.end.x - 130, area.position.y + 18)
		draw_string_outline(font, at, arrow_text, HORIZONTAL_ALIGNMENT_RIGHT, 124, 15, 5, Color.BLACK)
		draw_string(font, at, arrow_text, HORIZONTAL_ALIGNMENT_RIGHT, 124, 15, Color.WHITE)
