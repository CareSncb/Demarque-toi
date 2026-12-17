shader_type spatial;
// Cel-shaded manga hair: two flat tones and a bright "angel ring" highlight
// band that follows the view, like painted anime hair.
render_mode specular_disabled;

uniform vec4 hair_color : source_color = vec4(0.18, 0.12, 0.2, 1.0);
// Brightness of the "angel ring" highlight, mixed from the hair colour to white.
uniform float highlight_whiteness = 0.3;
uniform float highlight_strength = 0.0;
uniform float light_band = 0.05;
uniform float band_softness = 0.03;
uniform float rim_strength = 0.25;

varying vec3 local_normal;
varying vec3 root;

void vertex() {
	local_normal = NORMAL;
	root = VERTEX;
}

void fragment() {
	ALBEDO = hair_color.rgb * (0.67 + 0.33 * smoothstep(-0.3, 0.8, local_normal.y));
	// Tapered bands of strands fade out before they become subpixel.
	float close_view = 1.0 - smoothstep(1.7, 4.0, -VERTEX.z);
	if (close_view > 0.0) {
		float strand = dot(root, vec3(421.0, 75.0, 357.0)) + 6.0*sin(root.y * 28.0);
		ALBEDO *= 1.0 + close_view*(0.066*sin(strand) + 0.034*sin(strand*2.7));
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Anime "angel ring": a band at a fixed latitude of the head, on the side
	// facing the viewer.
	float latitude = local_normal.y;
	float band = smoothstep(0.5, 0.54, latitude) * (1.0 - smoothstep(0.66, 0.7, latitude)) * smoothstep(0.3, 0.6, facing);
	float rim = pow(1.0 - facing, 3.0);
	vec3 shine = mix(hair_color.rgb, vec3(1.0), highlight_whiteness);
	EMISSION = shine * band * highlight_strength + hair_color.rgb * rim * rim_strength;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp(0.19 + ndl * 0.81, 0.0, 1.0);
	float shadow = smoothstep(0.4, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
