shader_type spatial;
// Club scenery (lot 29): vertex colours as albedo, like the former
// StandardMaterial3D. Spectators (UV.y = 1, UV.x = their own phase) sway a
// little at rest and jump when `excitement` rises (goals, near misses).
uniform float excitement = 0.0;
uniform float idle = 0.022;
uniform float jump = 0.26;

void vertex() {
	if (UV.y > 0.5) {
		float phase = UV.x * 6.2831853;
		float sway = idle * sin(TIME * 1.7 + phase);
		float hop = jump * excitement * max(0.0, sin(TIME * 9.0 + phase));
		VERTEX.y += sway + hop;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
