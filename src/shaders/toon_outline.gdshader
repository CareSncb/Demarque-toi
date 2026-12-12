shader_type spatial;
// Ink outline drawn as a grown back-face shell (inverted hull). The shell is
// grown in screen space: `outline_width` metres, converted to pixels at the
// vertex depth and clamped between min_pixels and max_pixels, so the line
// stays visible on a small phone view and never turns into a thick band in
// close-ups.
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.07, 0.05, 0.09, 1.0);
uniform float outline_width = 0.007;
uniform float min_pixels = 1.0;
uniform float max_pixels = 3.2;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 screen_dir = vec2(view_normal.x * PROJECTION_MATRIX[0][0] * VIEWPORT_SIZE.x, view_normal.y * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float dir_length = length(screen_dir);
	screen_dir = dir_length > 0.00001 ? screen_dir / dir_length : vec2(0.0);
	float w = max(clip.w, 0.00001);
	float pixels = outline_width * PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y / w;
	pixels = clamp(pixels, min_pixels, max_pixels);
	clip.xy += screen_dir * pixels * 2.0 / VIEWPORT_SIZE * w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
