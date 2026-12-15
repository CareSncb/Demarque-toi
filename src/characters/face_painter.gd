extends RefCounted
class_name FacePainter
## Draws manga faces (eyes, brows, mouth, blush, nose tape) as SVG, rasterised
## into a texture that a Decal projects on the head. One texture per
## combination of look and expression, cached and shared between players.
##
## Canvas: 256 x 256 px covering the face from brow to chin, seen from the
## front. Eyes are centred at y = 70, x = 128 ± 52; the mouth at y = 186.

const SIZE: int = 256
const INK: String = "#1a1220"

## Eye shapes: half width, half height, outer-corner lift, iris width factor.
const EYE_STYLES: Dictionary = {
	"sharp": {"w": 38.0, "h": 24.0, "tilt": 8.0, "iris": 0.52},
	"round": {"w": 36.0, "h": 32.0, "tilt": 0.0, "iris": 0.6},
	"narrow": {"w": 38.0, "h": 21.0, "tilt": 4.0, "iris": 0.5},
	"bright": {"w": 37.0, "h": 34.0, "tilt": 3.0, "iris": 0.62}
}
## Brow stroke width and resting angle (degrees, positive = inner end lower).
const BROW_STYLES: Dictionary = {
	"thick": {"width": 9.0, "angle": 4.0},
	"thin": {"width": 5.0, "angle": 0.0},
	"angled": {"width": 7.0, "angle": 12.0}
}
## Per expression: eye openness, iris scale, extra brow angle, brow lift, mouth.
const EXPRESSION_SHAPES: Dictionary = {
	"blink": {"open": 0.0, "iris": 1.0, "brow": 0.0, "lift": 0.0, "mouth": "rest"},
	"neutral": {"open": 1.0, "iris": 1.0, "brow": 0.0, "lift": 0.0, "mouth": "rest"},
	"focused": {"open": 0.85, "iris": 1.0, "brow": 10.0, "lift": -3.0, "mouth": "line"},
	"fierce": {"open": 0.68, "iris": 0.85, "brow": 24.0, "lift": -6.0, "mouth": "teeth"},
	"shout": {"open": 1.12, "iris": 0.7, "brow": 28.0, "lift": -4.0, "mouth": "shout"},
	"joy": {"open": 0.0, "iris": 1.0, "brow": -12.0, "lift": 6.0, "mouth": "smile"},
	"sad": {"open": 0.6, "iris": 1.0, "brow": -22.0, "lift": 2.0, "mouth": "frown"}
}

static var _cache: Dictionary = {}
## Faces drawn so far and the time it took (milliseconds), for profiling.
static var painted_count: int = 0
static var painted_ms: float = 0.0

## Texture for a face. `look` is PlayerData.look; missing keys use defaults.
static func texture_for(look: Dictionary, expression: String) -> Texture2D:
	var key := "%s|%s|%s|%s|%s|%s" % [look.get("eyes", "round"), look.get("brows", "thin"), look.get("eye_color", ""), look.get("hair_color", ""), look.get("accessory", ""), expression]
	if _cache.has(key):
		return _cache[key]
	var started := Time.get_ticks_usec()
	var image := Image.new()
	var error := image.load_svg_from_string(svg_for(look, expression), 1.0)
	if error != OK:
		push_error("FacePainter: SVG failed for %s (%s)" % [key, error_string(error)])
		image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_cache[key] = texture
	painted_count += 1
	painted_ms += float(Time.get_ticks_usec() - started) / 1000.0
	return texture

## The SVG source of a face (public for tests and art review).
static func svg_for(look: Dictionary, expression: String) -> String:
	var shape: Dictionary = EXPRESSION_SHAPES.get(expression, EXPRESSION_SHAPES["neutral"])
	var eye: Dictionary = EYE_STYLES.get(String(look.get("eyes", "round")), EYE_STYLES["round"])
	var brow: Dictionary = BROW_STYLES.get(String(look.get("brows", "thin")), BROW_STYLES["thin"])
	var iris_color := Color(String(look.get("eye_color", "#5a3a26")))
	var hair_color := Color(String(look.get("hair_color", "#2a1f33")))
	var parts: PackedStringArray = []
	parts.append('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % [SIZE, SIZE, SIZE, SIZE])
	parts.append('<defs><linearGradient id="iris" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#%s"/><stop offset="0.55" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>' % [
		iris_color.darkened(0.55).to_html(false), iris_color.to_html(false), iris_color.lightened(0.35).to_html(false)])
	if expression == "joy" or expression == "shout":
		for side: float in [-1.0, 1.0]:
			parts.append('<ellipse cx="%.1f" cy="118" rx="22" ry="9" fill="#ff7b8a" opacity="0.35"/>' % (128.0 + side * 62.0))
	for side: float in [-1.0, 1.0]:
		parts.append(_eye(128.0 + side * 54.0, 72.0, side, eye, shape))
		parts.append(_brow(128.0 + side * 54.0, 37.0 - float(shape["lift"]), side, eye, brow, shape, hair_color))
	# Soft modelling under the eyes and a small paired nostril shadow.
	parts.append('<path d="M56 94 Q75 101 94 93 M162 93 Q181 101 200 94" fill="none" stroke="#833f32" stroke-width="3" opacity=".17"/>')
	parts.append('<path d="M110 128 Q115 125 121 130 M135 130 Q141 125 146 128" fill="none" stroke="#572d22" stroke-width="4" opacity=".55" stroke-linecap="round"/>')
	parts.append('<path d="M119 137 Q128 140 137 137" fill="none" stroke="#643125" stroke-width="3" opacity=".25"/>')
	if shape.mouth in ["rest", "line"]:
		parts.append('<path d="M92 188 Q114 179 128 183 Q142 179 164 188 Q128 212 92 188Z" fill="#923f3c" opacity=".36"/><path d="M110 196 Q128 201 146 196" stroke="#ffe0cc" stroke-width="3" opacity=".45" fill="none"/>')
	parts.append('<g transform="translate(0 10)">%s</g>' % _mouth(String(shape["mouth"])))
	if String(look.get("accessory", "")) == "nose_tape":
		parts.append('<rect x="104" y="118" width="48" height="14" rx="3" fill="#f4efe6" stroke="%s" stroke-width="2"/>' % INK)
		parts.append('<path d="M 116 121 L 116 129 M 140 121 L 140 129" stroke="#c9c1b4" stroke-width="2"/>')
	parts.append('</svg>')
	return "".join(parts)

## One eye. `side` is -1 or 1; the outer corner is on the `side` side.
static func _eye(cx: float, cy: float, side: float, eye: Dictionary, shape: Dictionary) -> String:
	var w := float(eye["w"]) * 0.78
	var h := float(eye["h"]) * 0.69
	var tilt := float(eye["tilt"]) * 0.5
	var open := float(shape["open"])
	var inner_x := cx - side * w
	var outer_x := cx + side * w
	var inner_y := cy + 4.0
	var outer_y := cy - tilt
	if open <= 0.01:
		# Closed happy eye: a thick upward arc.
		return '<path d="M %.1f %.1f Q %.1f %.1f %.1f %.1f" fill="none" stroke="%s" stroke-width="7" stroke-linecap="round"/>' % [
			inner_x, cy + 6.0, cx, cy + h * 0.50 if shape.mouth == "rest" else cy - h * 0.44, outer_x, cy + 2.0, INK]
	var top := cy - h * open
	var bottom := cy + h * 0.85
	var white := 'M %.1f %.1f Q %.1f %.1f %.1f %.1f Q %.1f %.1f %.1f %.1f Z' % [
		inner_x, inner_y, cx, top - 4.0, outer_x, outer_y, cx + side * w * 0.2, bottom + 4.0, inner_x, inner_y]
	var iris_rx := w * float(eye["iris"]) * float(shape["iris"])
	var iris_ry := h * 1.05 * maxf(float(shape["iris"]), 0.8)
	var iris_cy := cy + h * 0.12
	var clip_id := "clip%d" % int(cx)
	var svg := PackedStringArray()
	svg.append('<clipPath id="%s"><path d="%s"/></clipPath>' % [clip_id, white])
	svg.append('<path d="%s" fill="#f3eade"/>' % white)
	svg.append('<g clip-path="url(#%s)">' % clip_id)
	svg.append('<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="url(#iris)" stroke="%s" stroke-width="2"/>' % [cx, iris_cy, iris_rx, iris_ry, INK])
	svg.append('<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="%s"/>' % [cx, iris_cy + 2.0, iris_rx * 0.45, iris_ry * 0.5, INK])
	svg.append('<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="#ffffff"/>' % [cx - side * iris_rx * 0.35, iris_cy - iris_ry * 0.42, iris_rx * 0.22, iris_ry * 0.17])
	svg.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#ffffff" opacity="0.9"/>' % [cx + side * iris_rx * 0.4, iris_cy + iris_ry * 0.42, iris_rx * 0.14])
	# Upper lid shadow inside the eye.
	svg.append('<path d="M %.1f %.1f Q %.1f %.1f %.1f %.1f L %.1f %.1f Q %.1f %.1f %.1f %.1f Z" fill="%s" opacity="0.18"/>' % [
		inner_x, inner_y, cx, top - 4.0, outer_x, outer_y, outer_x, outer_y + 8.0, cx, top + 6.0, inner_x, inner_y + 6.0, INK])
	svg.append('</g>')
	# Upper lash line, thick, with a flick at the outer corner.
	svg.append('<path d="M %.1f %.1f Q %.1f %.1f %.1f %.1f L %.1f %.1f" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>' % [
		inner_x - side * 2.0, inner_y + 1.0, cx, top - 6.0, outer_x, outer_y, outer_x + side * 2.0, outer_y - 1.0, INK])
	# Short lower lash on the outer half.
	svg.append('<path d="M %.1f %.1f Q %.1f %.1f %.1f %.1f" fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round"/>' % [
		cx + side * w * 0.15, bottom + 3.0, cx + side * w * 0.7, bottom + 1.0, outer_x - side * 2.0, outer_y + 8.0, INK])
	return "".join(svg)

static func _brow(cx: float, cy: float, side: float, eye: Dictionary, brow: Dictionary, shape: Dictionary, hair_color: Color) -> String:
	var length := float(eye["w"]) * 0.92
	var angle := deg_to_rad(float(brow["angle"]) + float(shape["brow"]))
	var inner := Vector2(cx - side * length, cy + sin(angle) * length)
	var outer := Vector2(cx + side * length * 0.95, cy - sin(angle) * length * 0.6)
	var middle := (inner + outer) * 0.5 + Vector2(0.0, -6.0)
	var color := hair_color.darkened(0.39).to_html(false)
	return '<path d="M %.1f %.1f Q %.1f %.1f %.1f %.1f" fill="none" stroke="#%s" stroke-width="%.1f" stroke-linecap="round"/>' % [
		inner.x, inner.y, middle.x, middle.y, outer.x, outer.y, color, float(brow["width"])]

static func _mouth(kind: String) -> String:
	match kind:
		"line":
			return '<path d="M 97 179 Q 128 175 159 179" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % INK
		"teeth":
			return '<path d="M95 182 Q124 171 161 182 Q132 199 95 182Z" fill="#eee5d9" stroke="#713b31" stroke-width="4"/>'
		"shout":
			return '<path d="M 100 172 Q 128 164 156 172 L 148 214 Q 128 224 108 214 Z" fill="#5a1420" stroke="%s" stroke-width="4" stroke-linejoin="round"/><path d="M 104 173 Q 128 166 152 173 L 151 181 Q 128 175 105 181 Z" fill="#ffffff"/><ellipse cx="128" cy="210" rx="15" ry="7" fill="#e0606e"/>' % INK
		"smile":
			return '<path d="M 102 176 Q 128 182 154 176 Q 150 208 128 210 Q 106 208 102 176 Z" fill="#5a1420" stroke="%s" stroke-width="4" stroke-linejoin="round"/><path d="M 106 178 Q 128 184 150 178 L 149 185 Q 128 190 107 185 Z" fill="#ffffff"/><ellipse cx="128" cy="202" rx="12" ry="5" fill="#e0606e"/>' % INK
		"frown":
			return '<path d="M 110 194 Q 128 180 146 194" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % INK
	return '<path d="M 93 178 Q 113 183 128 181 Q 143 183 163 178" fill="none" stroke="%s" stroke-width="3.5" stroke-linecap="round"/>' % INK
