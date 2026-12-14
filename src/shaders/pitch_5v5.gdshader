shader_type spatial;
// Mown grass with the painted lines of a 5-a-side pitch. The pitch is centred
// on the world origin: x runs goal to goal, z across. All sizes in metres.
render_mode specular_disabled;

uniform vec4 grass_light : source_color = vec4(0.318, 0.532, 0.241, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.224, 0.454, 0.205, 1.0);
uniform vec4 line_color : source_color = vec4(0.94, 0.96, 0.82, 1.0);
uniform float stripe_width = 3.5;
uniform float line_width = 0.1;
uniform float half_length = 17.5;
uniform float half_width = 12.5;
uniform float area_depth = 6.0;
uniform float area_half_width = 6.0;
uniform float circle_radius = 3.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float d) {
	float aa = max(fwidth(d) * 0.58, 0.009);
	return 1.0 - smoothstep(line_width * 0.5 - aa, line_width * 0.5 + aa, abs(d));
}

float hash21(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float patch_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash21(cell), hash21(cell + vec2(1,0)), t.x),
		mix(hash21(cell + vec2(0,1)), hash21(cell + vec2(1,1)), t.x), t.y);
}

void fragment() {
	vec2 p = world_position.xz;
	vec2 a = abs(p);
	float grain = patch_noise(p * 4.7);
	float turf = patch_noise(p * 0.71) * 0.63 + grain * 0.37;
	float stripe = smoothstep(-0.04, 0.04, sin((p.x + half_length) * PI / stripe_width + grain * 0.024));
	float crosscut = smoothstep(-0.06, 0.06, sin(p.y * PI / 3.125));
	vec3 grass = mix(grass_light.rgb, grass_dark.rgb, stripe * 0.78 + crosscut * 0.22);
	float blades = hash21(floor(vec2(p.x + p.y * 0.43, p.y) * vec2(64.0, 24.0)));
	float flecks = hash21(floor(p * vec2(19.0, 36.0)));
	grass *= 0.64 + turf * 0.42 + flecks * 0.13 + blades * 0.17;
	grass += vec3(0.038, 0.018, 0.002) * smoothstep(0.54, 0.91, turf);
	float worn = length((a - vec2(half_length - 0.8, 0.0)) / vec2(2.4, 3.2));
	grass = mix(grass, vec3(0.39, 0.31, 0.095), (1.0 - smoothstep(0.1, 1.15, worn + grain * 0.2)) * (0.28 + 0.4 * blades));
	grass *= 1.0 - 0.13 * smoothstep(0.25, 0.95, length(p / vec2(half_length, half_width)));
	float inside_x = step(a.x, half_length + line_width);
	float inside_z = step(a.y, half_width + line_width);
	float lines = 0.0;
	// Touch lines and goal lines.
	lines = max(lines, band(a.y - half_width) * inside_x);
	lines = max(lines, band(a.x - half_length) * inside_z);
	// Halfway line, centre circle and spot.
	lines = max(lines, band(p.x) * inside_z);
	lines = max(lines, band(length(p) - circle_radius));
	lines = max(lines, 1.0 - smoothstep(0.1, 0.13, length(p)));
	// Keeper areas: depth from each goal line, width area_half_width * 2.
	float in_depth = step(half_length - area_depth, a.x) * step(a.x, half_length);
	lines = max(lines, band(a.y - area_half_width) * in_depth);
	lines = max(lines, band(a.x - (half_length - area_depth)) * step(a.y, area_half_width));
	lines = max(lines, band(length(a - vec2(half_length, half_width)) - 0.72) * inside_x * inside_z);
	lines = max(lines, 1.0 - smoothstep(0.09, 0.15, length(a - vec2(half_length - area_depth, 0.0))));
	// Outside the lines the grass is a little darker.
	float outside = 1.0 - step(a.x, half_length) * step(a.y, half_width);
	float edge = max(a.x - half_length, a.y - half_width);
	grass = mix(grass, vec3(0.043, 0.131, 0.046), outside * 0.8);
	grass = mix(grass, vec3(0.48, 0.205, 0.10) * (0.92 + grain * 0.12), smoothstep(1.38, 1.43, edge));
	grass = mix(grass, vec3(0.073, 0.234, 0.145), smoothstep(4.5, 4.6, edge));
	grass += vec3(0.32, 0.32, 0.21) * band(edge - 1.65);
	grass *= 1.0 - 0.38 * smoothstep(2.05, 2.45, edge) * (1.0 - smoothstep(2.6, 3.25, edge));
	float shade = 0.27 + 0.11 * sin(p.x * 1.2) + 0.09 * sin(p.x * 2.9 + p.y);
	grass *= 1.0 - shade * smoothstep(half_width - 1.4, half_width + 3.7, -p.y);
	NORMAL = normalize(NORMAL + vec3(blades - 0.5, grain - 0.5, 0.0) * 0.12);
	ALBEDO = mix(grass, line_color.rgb, lines);
	ROUGHNESS = 1.0;
}

void light() {
	float lit = clamp(0.28 + 0.72 * dot(NORMAL, LIGHT), 0.0, 1.0);
	float shadow = mix(0.09, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
