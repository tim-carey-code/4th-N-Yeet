// Street cage fence: a diamond wire lattice cut out of a flat quad with alpha
// scissor (no sorting, no transparency cost). Coordinates come from the world
// position along `along`, so one material fits every fence span (issue #841).
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform vec3 along = vec3(1.0, 0.0, 0.0);
uniform float cell_m : hint_range(0.05, 0.5) = 0.11;
uniform float wire_m : hint_range(0.004, 0.05) = 0.014;
uniform vec3 wire_color : source_color = vec3(0.55, 0.58, 0.62);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(dot(v_world, normalize(along)), v_world.y) / cell_m;
	// Two sets of diagonal wires.
	float d1 = abs(fract((p.x + p.y) * 0.5) - 0.5) * 2.0;
	float d2 = abs(fract((p.x - p.y) * 0.5) - 0.5) * 2.0;
	float w = wire_m / cell_m * 2.0;
	float wire = step(min(d1, d2), w);
	if (wire < 0.5) {
		discard;
	}
	ALBEDO = wire_color;
	ROUGHNESS = 0.5;
	METALLIC = 0.7;
}
