extends Control
## Artwork is a single frame rendered with the game's own stadium and rig.
const PHOTO := preload("res://assets/ui/kickoff.jpg")
const TYPE := preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
var progress := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_enter, 0.0, 1.0, 0.52)


func _enter(t: float) -> void:
	progress = t
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ink := Color("#0a2853")
	var lime := Color("#d6ff42")
	draw_rect(Rect2(Vector2.ZERO, size), ink)
	var width := h * 1.77778
	draw_texture_rect(PHOTO, Rect2(w - width + 0.080 * width + 18.0 * (1.0 - progress), 0, width, h), false)
	var seam := w - width * 0.64
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(seam + 28, 0),
		Vector2(seam - 15, h), Vector2(0, h)]), ink)
	for i in 3:
		var x := seam + 28.0 + i * 7.0
		draw_line(Vector2(x, 0), Vector2(x - 43, h), lime if i == 0 else Color("#2772e3"), 4.0 if i == 0 else 2.0, true)
	var x0 := 12.0 - 20.0 * (1.0 - progress)
	draw_string(TYPE, Vector2(x0, h * 0.19), "5  ×  5     /     BELGIQUE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#74eedd"))
	var parts := GameData.text("title").to_upper().split("-", true, 1)
	var font_size := mini(43, int((seam - 10) / TYPE.get_string_size(parts[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x * 40))
	draw_string(TYPE, Vector2(x0, h * 0.53), parts[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	if parts.size() > 1:
		draw_string(TYPE, Vector2(x0, h * 0.89), "-" + parts[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 60, lime)
