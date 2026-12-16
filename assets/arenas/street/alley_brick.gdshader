// Alley building face: worn brick with a grid of windows, a few lit. World-space
// mapping along `along`, so one material fits every facade (issue #841).
shader_type spatial;
render_mode shadows_disabled;

uniform vec3 along = vec3(0.0, 0.0, 1.0);
uniform vec3 brick_color : source_color = vec3(0.30, 0.17, 0.13);
uniform vec3 mortar_color : source_color = vec3(0.16, 0.15, 0.15);
uniform vec3 window_color : source_color = vec3(0.04, 0.05, 0.07);
uniform vec3 lit_color : source_color = vec3(1.0, 0.72, 0.36);
uniform float lit_energy = 1.6;
uniform float lit_share : hint_range(0.0, 1.0) = 0.22;
uniform vec2 window_pitch = vec2(3.2, 3.4);
uniform vec2 window_size = vec2(1.3, 1.9);
uniform float ground_clear_m = 2.5;

varying vec3 v_world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = vec2(dot(v_world, normalize(along)), v_world.y);
	// Bricks: 0.22 x 0.07 m with a half-brick offset on alternate courses.
	vec2 b = vec2(w.x / 0.22, w.y / 0.07);
	float row = floor(b.y);
	b.x += mod(row, 2.0) * 0.5;
	vec2 bf = fract(b);
	float mortar = step(bf.x, 0.06) + step(bf.y, 0.12);
	float tint = 0.75 + 0.5 * hash(vec2(floor(b.x), row));
	vec3 col = mix(brick_color * tint, mortar_color, clamp(mortar, 0.0, 1.0));
	// Soot toward the bottom.
	col *= mix(0.6, 1.0, smoothstep(0.0, 6.0, w.y));
	vec3 emit = vec3(0.0);
	if (w.y > ground_clear_m) {
		vec2 cell = floor(w / window_pitch);
		vec2 local = mod(w, window_pitch) - (window_pitch - window_size) * 0.5;
		if (local.x > 0.0 && local.y > 0.0 && local.x < window_size.x && local.y < window_size.y) {
			col = window_color;
			if (hash(cell + 3.7) < lit_share) {
				emit = lit_color * lit_energy;
				col = lit_color * 0.2;
			}
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	EMISSION = emit;
}
