class_name TacticalBars
extends Control
## The six tactical scores as bars: name, bar (red, orange or green), value,
## and the difference with an earlier match when one is given. A score of -1
## (not enough seen) shows "—" and no bar.

const ROW := 29.0
const LOW := Color("#ef5350")
const MID := Color("#ffb300")
const HIGH := Color("#43a047")

var scores: Dictionary = {}
var previous: Dictionary = {}
var font_size := 17
var ink := Color("#1b2a3a")
var label_width := 170.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(340, ROW * MatchStatistics.AXES.size())


## Shows `values`, compared with `before` (empty: no comparison).
func show_scores(values: Dictionary, before: Dictionary = {}) -> void:
	scores = values
	previous = before
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var value_width := 44.0
	var delta_width := 40.0 if not previous.is_empty() else 0.0
	var bar_width := maxf(size.x - label_width - value_width - delta_width - 12.0, 40.0)
	for i in MatchStatistics.AXES.size():
		var axis: String = MatchStatistics.AXES[i]
		var y := i * ROW
		var baseline := y + ROW * 0.5 + font_size * 0.35
		draw_string(font, Vector2(0, baseline), GameData.text("stats.axes.%s" % axis),
			HORIZONTAL_ALIGNMENT_LEFT, label_width - 6.0, font_size, ink)
		var bar := Rect2(label_width, y + ROW * 0.25, bar_width, ROW * 0.5)
		draw_rect(bar, Color(0, 0, 0, 0.08))
		var value := int(scores.get(axis, -1))
		var text := "—"
		if value >= 0:
			var color := HIGH if value >= 70 else (MID if value >= 40 else LOW)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * value / 100.0, bar.size.y)), color)
			text = str(value)
		draw_string(font, Vector2(label_width + bar_width + 6.0, baseline), text,
			HORIZONTAL_ALIGNMENT_RIGHT, value_width, font_size, ink)
		var before := int(previous.get(axis, -1))
		if delta_width > 0.0 and value >= 0 and before >= 0 and value != before:
			var delta := value - before
			draw_string(font, Vector2(label_width + bar_width + value_width + 10.0, baseline),
				("+%d" % delta) if delta > 0 else str(delta), HORIZONTAL_ALIGNMENT_LEFT, delta_width,
				font_size - 3, HIGH if delta > 0 else LOW)
