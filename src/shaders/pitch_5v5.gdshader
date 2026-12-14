shader_type spatial;
// Mown grass with the painted lines of a 5-a-side pitch. The pitch is centred
// on the world origin: x runs goal to goal, z across. All sizes in metres.
render_mode specular_disabled;

uniform vec4 grass_light : source_color = vec4(0.245, 0.62, 0.405, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.20, 0.565, 0.358, 1.0);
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

void fragment() {
	vec2 p = world_position.xz;
	vec2 a = abs(p);
	float stripe = mod(floor((p.x + half_length) / stripe_width), 2.0);
	vec3 grass = mix(grass_light.rgb, grass_dark.rgb, stripe);
	float grain = fract(sin(dot(floor(p * 7.0), vec2(12.9898, 78.233))) * 43758.5453);
	float blades = fract(sin(dot(floor(p * vec2(16.0, 10.0)), vec2(3.47, 21.76))) * 3345.03);
	grass *= 0.94 + grain * 0.08 + blades * 0.055;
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
	// Outside the lines the grass is a little darker.
	float outside = 1.0 - step(a.x, half_length) * step(a.y, half_width);
	float edge = max(a.x - half_length, a.y - half_width);
	grass = mix(grass, vec3(0.043, 0.202, 0.119), outside * 0.8);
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
	float lit = smoothstep(0.24, 0.94, dot(NORMAL, LIGHT));
	float shadow = mix(0.55, 1.0, smoothstep(0.4, 0.6, ATTENUATION));
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
