class_name TrophyIcon
extends Control
## A drawn reward: a cup (trophy), a medal on its ribbon, a star badge or a
## title ribbon. In grey while not won yet.

var kind := "badge"
var tint := Color("#ffd23f")
var earned := false


func _init(icon_kind: String = "badge", color: Color = Color("#ffd23f"), won: bool = false) -> void:
	kind = icon_kind
	tint = color
	earned = won
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64, 64)


func _draw() -> void:
	var main := tint if earned else Color("#9aa5ad")
	var dark := main.darkened(0.35)
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	match kind:
		"trophy":
			# Cup: bowl, handles, stem and base.
			var bowl := PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.75), c + Vector2(r * 0.55, -r * 0.75),
				c + Vector2(r * 0.4, r * 0.05), c + Vector2(-r * 0.4, r * 0.05)])
			draw_arc(c + Vector2(-r * 0.55, -r * 0.4), r * 0.28, PI * 0.5, PI * 1.5, 12, dark, r * 0.12)
			draw_arc(c + Vector2(r * 0.55, -r * 0.4), r * 0.28, -PI * 0.5, PI * 0.5, 12, dark, r * 0.12)
			draw_colored_polygon(bowl, main)
			draw_rect(Rect2(c + Vector2(-r * 0.1, r * 0.05), Vector2(r * 0.2, r * 0.4)), dark)
			draw_rect(Rect2(c + Vector2(-r * 0.45, r * 0.45), Vector2(r * 0.9, r * 0.25)), dark)
		"medal":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r), c + Vector2(-r * 0.15, -r),
				c + Vector2(r * 0.1, -r * 0.1), c + Vector2(-r * 0.25, -r * 0.1)]), Color("#2f7de1") if earned else Color("#c2c9ce"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.55, -r), c + Vector2(r * 0.15, -r),
				c + Vector2(-r * 0.1, -r * 0.1), c + Vector2(r * 0.25, -r * 0.1)]), Color("#e2453c") if earned else Color("#b0b8bd"))
			draw_circle(c + Vector2(0, r * 0.3), r * 0.62, dark)
			draw_circle(c + Vector2(0, r * 0.3), r * 0.5, main)
		"title":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r, -r * 0.3), c + Vector2(r, -r * 0.3),
				c + Vector2(r * 0.8, 0), c + Vector2(r, r * 0.3), c + Vector2(-r, r * 0.3), c + Vector2(-r * 0.8, 0)]), dark)
			draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.3), Vector2(r * 1.4, r * 0.6)), main)
			_star(c + Vector2(0, -r * 0.62), r * 0.32, main.lightened(0.3))
		_:
			draw_circle(c, r * 0.95, dark)
			_star(c, r * 0.75, main)


func _star(at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var angle := -PI * 0.5 + i * PI / 5.0
		points.append(at + Vector2(cos(angle), sin(angle)) * (radius if i % 2 == 0 else radius * 0.45))
	draw_colored_polygon(points, color)
