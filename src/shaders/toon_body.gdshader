shader_type spatial;
// Footballer with soft skin lighting, rim light and the kit painted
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
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float rim_strength = 0.17;
uniform float rim_power = 3.5;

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
	if (ax < 0.36 && (p.y < 1.53 || ax > 0.108)) return 3;
	return 4;
}

uniform sampler2D digits : filter_linear_mipmap, repeat_disable;

float digit(int d, vec2 uv) {
	return texture(digits, vec2((float(d) + clamp(uv.x, 0.015, 0.985)) * 0.1, uv.y)).a;
}

void fragment() {
	int region = region_for(rest);
	float x = rest.x;
	float y = rest.y;
	float detail = 1.0 - smoothstep(4.0, 12.0, -VERTEX.z);
	vec3 trim = dot(shirt_main.rgb, vec3(0.21, 0.72, 0.07)) > 0.43 ? vec3(0.012, 0.028, 0.066) : vec3(0.92, 0.93, 0.88);
	bool back = kit.a > 0.5;
	vec3 albedo = skin_color.rgb;
	if (region == 0) {
		albedo = boots_color.rgb;
	} else if (region == 1) {
		albedo = y > 0.42 ? shirt_secondary.rgb : socks_color.rgb;
		if (abs(y - 0.394) < 0.008) albedo = shirt_secondary.rgb;
	} else if (region == 2) {
		albedo = shorts_color.rgb;
		if (abs(x) > 0.184 + (y - 0.63) * 0.08 || abs(y - 0.629) < 0.009) albedo = shirt_main.rgb;
	} else if (region == 3) {
		albedo = shirt_main.rgb;
		float ax = abs(x);
		// The back stays plain so the number reads at a glance.
		if (ax < 0.26 && !back) {
			if (pattern == 1 && abs((back ? -x : x) * 0.9 + (y - 1.24) * 1.0) < 0.055) albedo = shirt_secondary.rgb;
			if (pattern == 2 && fract((x + 1.0) / 0.12) < 0.5) albedo = shirt_secondary.rgb;
			if (pattern == 3 && fract(y / 0.11) < 0.5) albedo = shirt_secondary.rgb;
		}
		// Raglan inserts and ribbed sleeve edges, aligned in rest space.
		float seam = y - 1.53 + 0.73 * (ax - 0.105);
		if (ax > 0.105 && seam > 0.0) albedo = shirt_secondary.rgb;
		if (ax > 0.12 && abs(seam + 0.012) < 0.004) albedo = mix(albedo, trim, 0.62);
		if (ax > 0.328 || y < 1.045) albedo = shirt_secondary.rgb;
		if (abs(ax - 0.338) < 0.005 || abs(y - 1.054) < 0.003) albedo = trim;
		float collar = length(vec2(x, (y - 1.54) * (back ? 1.88 : 1.12)));
		if (collar < 0.116) albedo *= 0.77;
		if (collar < 0.110) albedo = shirt_secondary.rgb;
		if (collar < 0.091) albedo *= 0.74;
		if (collar < 0.084) albedo = skin_color.rgb * (0.98 - 0.26 * smoothstep(0.04, 0.084, collar));
		if (detail > 0.0) {
			float seam_fold = sin(87.0*y + 18.0*abs(x) + 1.7*sin(x*39.0));
			float ribs = sin(193.0*x + 3.0*sin(y*55.0));
			albedo *= 1.0 + detail * (0.023*ribs + 0.048*seam_fold*(1.0-smoothstep(1.05,1.31,y)));
		}
		if (!back) {
			// A stitched, original academy shield with a gold sun.
			vec2 badge = vec2(x - 0.082, y - 1.357);
			float edge = max(abs(badge.x), max(badge.y, -badge.y + 0.56*abs(badge.x) - 0.012));
			if (edge < 0.029) albedo = vec3(0.98, 0.62, 0.15);
			if (edge < 0.024) albedo = mix(vec3(0.007, 0.041, 0.082), shirt_main.rgb, 0.16);
			if (edge < 0.022 && badge.y < -0.008 && abs(badge.x) < 0.006) albedo = shirt_secondary.rgb;
			if (length(badge - vec2(0,0.004)) < 0.011) albedo = vec3(1.0, 0.59, 0.035);
			if (abs(badge.y+0.013) < 0.0025 && abs(badge.x) < 0.018) albedo = trim;
			if (abs(x+0.082) < 0.022 && abs(y-1.355+abs(x+0.082)*0.45) < 0.005) albedo = trim;
		}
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
			albedo = mix(albedo, trim, ink);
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
	float ndl = dot(NORMAL, LIGHT);
	float lit = head ? clamp(0.28 + ndl * 0.72, 0.0, 1.0) : clamp(0.15 + ndl * 0.85, 0.0, 1.0);
	// Soften cast shadows on faces.
	float shadow = smoothstep(0.4, 0.6, ATTENUATION);
	if (head) shadow = mix(1.0, shadow, 0.35);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
