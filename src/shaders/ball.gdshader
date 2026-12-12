shader_type spatial;
// Classic football: white panels and twelve dark pentagons, cel-shaded.
render_mode specular_disabled;

uniform vec4 panel_color : source_color = vec4(0.98, 0.98, 0.96, 1.0);
uniform vec4 patch_color : source_color = vec4(0.1, 0.12, 0.18, 1.0);
uniform float patch_size = 0.9;

varying vec3 object_normal;

void vertex() {
	object_normal = normalize(VERTEX);
}

void fragment() {
	// The 12 vertices of an icosahedron mark the pentagon centres.
	float g = 0.5257311;
	float h = 0.8506508;
	vec3 dirs[6] = vec3[](vec3(0.0, g, h), vec3(0.0, -g, h), vec3(g, h, 0.0), vec3(-g, h, 0.0), vec3(h, 0.0, g), vec3(h, 0.0, -g));
	float best = 0.0;
	for (int i = 0; i < 6; i++) {
		best = max(best, abs(dot(object_normal, dirs[i])));
	}
	float on_patch = smoothstep(patch_size - 0.01, patch_size + 0.01, best);
	ALBEDO = mix(panel_color.rgb, patch_color.rgb, on_patch);
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.05, 0.05, dot(NORMAL, LIGHT));
	float shadow = mix(0.6, 1.0, smoothstep(0.4, 0.6, ATTENUATION));
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.55, 1.0, lit) * shadow / PI;
}
