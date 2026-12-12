shader_type spatial;
// Mown grass with the painted lines of a 5-a-side pitch. The pitch is centred
// on the world origin: x runs goal to goal, z across. All sizes in metres.
render_mode specular_disabled;

uniform vec4 grass_light : source_color = vec4(0.36, 0.66, 0.27, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.30, 0.57, 0.22, 1.0);
uniform vec4 line_color : source_color = vec4(0.97, 0.97, 0.94, 1.0);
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
	return 1.0 - smoothstep(line_width * 0.5 - 0.015, line_width * 0.5 + 0.015, abs(d));
}

void fragment() {
	vec2 p = world_position.xz;
	vec2 a = abs(p);
	float stripe = mod(floor((p.x + half_length) / stripe_width), 2.0);
	vec3 grass = mix(grass_light.rgb, grass_dark.rgb, stripe);
	float grain = fract(sin(dot(floor(p * 7.0), vec2(12.9898, 78.233))) * 43758.5453);
	grass *= 0.95 + grain * 0.07;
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
	grass *= 1.0 - outside * 0.12;
	ALBEDO = mix(grass, line_color.rgb, lines);
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(0.0, 0.05, dot(NORMAL, LIGHT));
	float shadow = mix(0.55, 1.0, smoothstep(0.4, 0.6, ATTENUATION));
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * shadow / PI;
}
