shader_type spatial;
// Goal net: a see-through square mesh drawn from UV, both faces.
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled;

uniform vec4 net_color : source_color = vec4(1.0, 1.0, 1.0, 0.55);
uniform vec2 cells = vec2(26.0, 12.0);
uniform float thread = 0.06;

uniform float ripple = 0.0;
void vertex() {
	float bulge = sin(UV.x * 3.14159) * sin(UV.y * 3.14159);
	VERTEX.z += bulge * ripple * abs(MODEL_MATRIX[2].x);
}

void fragment() {
	vec2 grid = abs(fract(UV * cells) - 0.5);
	float on_thread = smoothstep(0.5 - thread, 0.5 - thread * 0.4, max(grid.x, grid.y));
	ALBEDO = net_color.rgb;
	ALPHA = net_color.a * on_thread;
}
