shader_type spatial;
// Cel-shaded footballer body: two flat tones, a soft rim, and the kit painted
// from the rest position baked by KitMesh (UV2 = rest x, y in metres of the
// reference body; COLOR.a = 1 on the back). Regions are recomputed per pixel
// with the same thresholds as KitMesh.region_for(), so borders are clean:
//   0 boots, 1 socks, 2 shorts, 3 shirt, 4 skin, 6 head
render_mode specular_disabled;

uniform vec4 skin_color : source_color = vec4(0.93, 0.74, 0.6, 1.0);
uniform vec4 shirt_main : source_color = vec4(0.84, 0.32, 0.21, 1.0);
uniform vec4 shirt_secondary : source_color = vec4(1.0, 0.84, 0.42, 1.0);
uniform vec4 shorts_color : source_color = vec4(0.11, 0.15, 0.22, 1.0);
uniform vec4 socks_color : source_color = vec4(0.84, 0.32, 0.21, 1.0);
uniform vec4 boots_color : source_color = vec4(0.08, 0.08, 0.1, 1.0);
uniform vec4 gloves_color : source_color = vec4(0.95, 0.95, 0.92, 1.0);
// 0 plain, 1 sash, 2 vertical stripes, 3 hoops
uniform int pattern = 0;
uniform int shirt_number = 10;
uniform bool keeper_gloves = false;
uniform float light_band = 0.08;
uniform float band_softness = 0.03;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float rim_strength = 0.17;
uniform float rim_power = 3.5;
// Faces stay lit: anime faces are rarely cut in half by shadow.
uniform float face_light_band = -0.45;

varying vec4 kit;
varying vec2 rest;

void vertex() {
	kit = COLOR;
	rest = UV2;
}

// Same thresholds as KitMesh.region_for().
int region_for(vec2 p) {
	float ax = abs(p.x);
	if (p.y < 0.115) return 0;
	if (p.y < 0.47) return 1;
	if (p.y < 0.60) return 4;
	if (p.y < 1.02 && ax < 0.3) return 2;
	if (p.y >= 1.58) return 6;
	if (p.y < 1.53 && ax < 0.36) return 3;
	return 4;
}

// Seven-segment digit d (0-9) in uv (0-1 box); returns coverage.
float segment(vec2 uv, vec2 a, vec2 b, float w) {
	vec2 pa = uv - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return step(length(pa - ba * h), w);
}
float digit(int d, vec2 uv) {
	// segments: a top, b top-right, c bottom-right, d bottom, e bottom-left, f top-left, g middle
	int masks[10] = int[](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
	int m = masks[clamp(d, 0, 9)];
	float w = 0.155;
	vec2 tl = vec2(0.15, 0.1), tr = vec2(0.85, 0.1), ml = vec2(0.15, 0.5), mr = vec2(0.85, 0.5), bl = vec2(0.15, 0.9), br = vec2(0.85, 0.9);
	float c = 0.0;
	if ((m & 1) != 0) c = max(c, segment(uv, tl, tr, w));
	if ((m & 2) != 0) c = max(c, segment(uv, tr, mr, w));
	if ((m & 4) != 0) c = max(c, segment(uv, mr, br, w));
	if ((m & 8) != 0) c = max(c, segment(uv, bl, br, w));
	if ((m & 16) != 0) c = max(c, segment(uv, ml, bl, w));
	if ((m & 32) != 0) c = max(c, segment(uv, tl, ml, w));
	if ((m & 64) != 0) c = max(c, segment(uv, ml, mr, w));
	return c;
}

void fragment() {
	int region = region_for(rest);
	float x = rest.x;
	float y = rest.y;
	bool back = kit.a > 0.5;
	vec3 albedo = skin_color.rgb;
	if (region == 0) {
		albedo = boots_color.rgb;
	} else if (region == 1) {
		albedo = y > 0.42 ? shirt_secondary.rgb : socks_color.rgb;
	} else if (region == 2) {
		albedo = shorts_color.rgb;
	} else if (region == 3) {
		albedo = shirt_main.rgb;
		float ax = abs(x);
		// The back stays plain so the number reads at a glance.
		if (ax < 0.26 && !back) {
			if (pattern == 1 && abs((back ? -x : x) * 0.9 + (y - 1.24) * 1.0) < 0.055) albedo = shirt_secondary.rgb;
			if (pattern == 2 && fract((x + 1.0) / 0.12) < 0.5) albedo = shirt_secondary.rgb;
			if (pattern == 3 && fract(y / 0.11) < 0.5) albedo = shirt_secondary.rgb;
		}
		if (ax > 0.307 || (y > 1.46 && ax > 0.16)) albedo = shirt_secondary.rgb;
		if (y < 1.055 || (length(vec2(x, (y - 1.54) * 1.3)) < 0.105)) albedo = shirt_secondary.rgb;
		if (!back && length(vec2(x - 0.087, y - 1.375)) < 0.035) albedo = vec3(1.0, 0.57, 0.04);                 // sleeve cuffs
		if (y > 1.5 && ax < 0.16) albedo = shirt_secondary.rgb;      // collar
		if (back && ax < 0.13 && y > 1.08 && y < 1.38) {             // number on the back
			// Seen from behind, the character's left (+x) is on the viewer's left.
			float u = 1.0 - (x + 0.13) / 0.26;
			float v = (1.38 - y) / 0.3;
			int tens = shirt_number / 10;
			int ones = shirt_number % 10;
			float ink = 0.0;
			if (tens > 0) {
				ink = u < 0.5 ? digit(tens, vec2(u * 2.0, v)) : digit(ones, vec2((u - 0.5) * 2.0, v));
			} else if (u > 0.25 && u < 0.75) {
				ink = digit(ones, vec2((u - 0.25) * 2.0, v));
			}
			vec3 number_color = dot(shirt_main.rgb, vec3(0.21, 0.72, 0.07)) > 0.43 ? vec3(0.012, 0.028, 0.066) : vec3(1.0, 0.96, 0.78);
			albedo = mix(albedo, number_color, ink);
		}
	} else if (region == 4 && keeper_gloves && abs(x) > 0.68) {
		albedo = gloves_color.rgb;
	}
	if (region == 3) {
		float fold = sin(48.0 * y + 7.0 * sin(11.0 * x));
		albedo *= 0.96 + 0.065 * fold * (1.0 - smoothstep(1.02, 1.42, y));
	}
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_color.rgb * rim * rim_strength * albedo;
}

void light() {
	bool head = rest.y >= 1.58;
	float band = head ? face_light_band : light_band;
	float ndl = dot(NORMAL, LIGHT);
	float lit = mix(smoothstep(band - band_softness, band + band_softness, ndl), clamp(0.24 + 0.82 * ndl, 0.0, 1.0), 0.78);
	// Shadows (hair, other players) give a flat shade too, softened on faces.
	float shadow = smoothstep(0.4, 0.6, ATTENUATION);
	if (head) shadow = mix(1.0, shadow, 0.35);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
