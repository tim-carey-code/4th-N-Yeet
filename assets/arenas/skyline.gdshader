// Distant city building (issue #455). Unshaded: a dark silhouette that fades
// to a warm haze near the ground, with a procedural grid of lit windows. Used
// on one MultiMesh of boxes whose origin is the bottom centre; the instance
// scale is the building size, so the window grid is in real metres.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 wall_color : source_color = vec3(0.03, 0.02, 0.07);
uniform vec3 haze_color : source_color = vec3(0.5, 0.18, 0.3);
uniform float haze_height = 45.0;
uniform vec2 cell = vec2(3.6, 4.4);
uniform float lit_chance : hint_range(0.0, 1.0) = 0.3;
uniform vec3 warm : source_color = vec3(1.0, 0.7, 0.32);
uniform vec3 pink : source_color = vec3(1.0, 0.35, 0.65);
uniform vec3 teal : source_color = vec3(0.3, 0.9, 0.85);

varying vec2 mpos;
varying vec2 size_xy;
varying float seed;
varying float roof;
varying float world_y;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 p = VERTEX * sc;
	vec3 n = abs(NORMAL);
	bool x_face = n.x > 0.5;
	mpos = vec2((x_face ? p.z : p.x) + 0.5 * (x_face ? sc.z : sc.x), p.y + 0.5 * sc.y);
	size_xy = vec2(x_face ? sc.z : sc.x, sc.y);
	roof = n.y > 0.5 ? 1.0 : 0.0;
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float haze = exp(-max(world_y, 0.0) / haze_height) * 0.65;
	vec3 col = mix(wall_color, haze_color, haze);
	if (roof < 0.5) {
		vec2 id = floor(mpos / cell);
		vec2 f = fract(mpos / cell);
		bool in_window = f.x > 0.2 && f.x < 0.8 && f.y > 0.25 && f.y < 0.75;
		bool inside = mpos.x > 1.6 && mpos.x < size_xy.x - 1.6 && mpos.y > 3.0 && mpos.y < size_xy.y - 2.0;
		float r = hash21(id + seed * 91.7);
		if (in_window && inside && r < lit_chance) {
			float k = hash21(id + 7.3 + seed * 13.1);
			vec3 wc = k < 0.7 ? warm : (k < 0.88 ? pink : teal);
			col = mix(wc, col, haze * 0.5) * (0.65 + 0.5 * hash21(id + 3.1));
		}
	}
	ALBEDO = col;
}
