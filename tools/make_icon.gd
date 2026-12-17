extends SceneTree
## Draws the app icon (assets/icon-1024.png) from scratch: a striped green
## pitch, the halfway line and circle, the child's blue player in his yellow
## ring and the coach's green circle (the better place) with its arrow, as on
## the match screen.
##   godot --headless --path . -s res://tools/make_icon.gd

const SIZE := 1024


func _init() -> void:
	if "--mask-only" in OS.get_cmdline_user_args():
		_make_monochrome()
		quit()
		return
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var grass_a := Color("#3f9b4a")
	var grass_b := Color("#378a41")
	var white := Color(1, 1, 1, 0.92)
	var yellow := Color("#ffd23f")
	var green := Color("#3ddc84")
	var blue := Color("#2f7de1")
	var child := Vector2(330, 650)
	var better := Vector2(700, 360)
	var dir := (better - child).normalized()
	var arrow_from := child + dir * 120.0
	var arrow_to := better - dir * 235.0
	var side := dir.orthogonal()
	var head := [arrow_to + dir * 70.0, arrow_to - dir * 10.0 + side * 62.0, arrow_to - dir * 10.0 - side * 62.0]
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var c := grass_a if int(x / 128) % 2 == 0 else grass_b
			# Halfway line and centre circle.
			c = _over(c, white, _band(absf(p.y - 512.0), 9.0))
			c = _over(c, white, _band(absf(p.distance_to(Vector2(512, 512)) - 190.0), 9.0))
			# The better place: a thick green ring, and the arrow to it.
			c = _over(c, green, _band(absf(p.distance_to(better) - 110.0), 20.0))
			c = _over(c, green, _band(_segment_distance(p, arrow_from, arrow_to), 22.0))
			c = _over(c, green, _inside_triangle(p, head[0], head[1], head[2]))
			# The child: shadow, yellow ring, blue player.
			c = _over(c, Color(0, 0, 0, 0.3), _disc(p.distance_to(child + Vector2(10, 14)), 104.0))
			c = _over(c, yellow, _disc(p.distance_to(child), 104.0))
			c = _over(c, blue, _disc(p.distance_to(child), 74.0))
			c = _over(c, Color(1, 1, 1, 0.35), _disc(p.distance_to(child + Vector2(-22, -24)), 26.0))
			img.set_pixel(x, y, c)
	var path := ProjectSettings.globalize_path("res://assets/icon-1024.png")
	print("icon -> ", error_string(img.save_png(path)))
	_make_monochrome()
	quit()


## Android themed launcher mask, centred in the adaptive icon safe area.
static func _make_monochrome() -> void:
	var mask := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	var child := Vector2(157, 261)
	var spot := Vector2(280, 164)
	var direction := child.direction_to(spot)
	var side := direction.orthogonal()
	var tip := spot - direction * 52.0
	for y in 432:
		for x in 432:
			var p := Vector2(x, y)
			var a := _disc(p.distance_to(child), 37.0)
			a = maxf(a, _band(absf(p.distance_to(spot) - 33.0), 8.0))
			a = maxf(a, _band(_segment_distance(p, child + direction * 55.0, tip - direction * 18.0), 8.0))
			a = maxf(a, _inside_triangle(p, tip, tip - direction * 26.0 + side * 23.0, tip - direction * 26.0 - side * 23.0))
			mask.set_pixel(x, y, Color(1, 1, 1, a))
	mask.save_png("res://assets/odin-mask.png")


## Coverage of a line of half-width `half` at distance d (smooth edge).
static func _band(d: float, half: float) -> float:
	return clampf(half + 0.75 - d, 0.0, 1.0)


static func _disc(d: float, radius: float) -> float:
	return clampf(radius + 0.75 - d, 0.0, 1.0)


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _inside_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> float:
	return 1.0 if Geometry2D.point_is_inside_triangle(p, a, b, c) else 0.0


static func _over(base: Color, top: Color, cover: float) -> Color:
	if cover <= 0.0:
		return base
	var a := top.a * cover
	return Color(base.r + (top.r - base.r) * a, base.g + (top.g - base.g) * a, base.b + (top.b - base.b) * a, 1.0)
