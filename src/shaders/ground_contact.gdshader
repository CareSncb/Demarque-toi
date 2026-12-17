shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, depth_draw_never;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = vec3(0.013, 0.046, 0.037);
	ALPHA = 0.52 * (1.0 - smoothstep(0.02, 1.0, dot(p, p)));
}
