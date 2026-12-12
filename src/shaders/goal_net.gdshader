shader_type spatial;
// Goal net: a see-through square mesh drawn from UV, both faces.
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled;

uniform vec4 net_color : source_color = vec4(1.0, 1.0, 1.0, 0.75);
uniform vec2 cells = vec2(40.0, 14.0);
uniform float thread = 0.06;

void fragment() {
	vec2 grid = abs(fract(UV * cells) - 0.5);
	float on_thread = 1.0 - smoothstep(0.5 - thread, 0.5 - thread * 0.4, max(grid.x, grid.y));
	ALBEDO = net_color.rgb;
	ALPHA = net_color.a * on_thread;
}
