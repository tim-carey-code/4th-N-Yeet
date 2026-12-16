// Arena wall look (issue #799, Haymaker): brick for concrete walls, padded
// steel for padded walls. Procedural in world space, so any wall length tiles
// without stretching and no texture is needed. Colours and sizes come from
// ArenaLook (data/arenas/arena_look.tres) through WallLook.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 0 = brick (ArenaData.WallSurface.CONCRETE), 1 = padded steel (PADDED).
uniform int style = 0;
uniform float wall_height = 3.0;
uniform float wear : hint_range(0.0, 1.0) = 0.6;
uniform vec3 grime_color : source_color = vec3(0.07, 0.06, 0.05);

uniform vec3 brick_a : source_color = vec3(0.55, 0.16, 0.1);
uniform vec3 brick_b : source_color = vec3(0.72, 0.3, 0.14);
uniform vec3 mortar_color : source_color = vec3(0.3, 0.28, 0.26);
uniform vec3 plaster_color : source_color = vec3(0.78, 0.74, 0.66);
uniform vec2 brick_size = vec2(0.6, 0.24);

uniform vec3 pad_a : source_color = vec3(0.95, 0.4, 0.06);
uniform vec3 pad_b : source_color = vec3(0.1, 0.17, 0.28);
uniform vec3 steel_color : source_color = vec3(0.22, 0.23, 0.25);
uniform vec3 bare_steel : source_color = vec3(0.6, 0.61, 0.63);
uniform vec3 hazard_color : source_color = vec3(1.0, 0.78, 0.05);
uniform float pad_width = 2.4;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = p * 2.03 + vec2(17.1, 9.4);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Grime at the foot of the wall and long drip streaks from the top.
vec3 grime(vec3 col, vec2 p) {
	float foot = 1.0 - smoothstep(0.0, 1.0, p.y);
	float streak = smoothstep(0.55, 0.9, value_noise(vec2(p.x * 2.5, p.y * 0.2)))
			* smoothstep(0.0, wall_height, wall_height - p.y + 0.6);
	float amount = clamp(foot * 0.6 * wear + streak * 0.4 * wear, 0.0, 0.85);
	return mix(col, grime_color, amount);
}

void brick(vec2 p, out vec3 col, out float rough, out float metal) {
	float row = floor(p.y / brick_size.y);
	float shift = mod(row, 2.0) * 0.5;
	float across = p.x / brick_size.x + shift;
	vec2 cell = vec2(floor(across), row);
	vec2 f = vec2(fract(across), fract(p.y / brick_size.y));
	vec2 to_edge = min(f, 1.0 - f) * brick_size;
	float e = min(to_edge.x, to_edge.y);
	float mortar = 1.0 - smoothstep(0.012, 0.024, e);
	float h = hash12(cell);
	col = mix(brick_a, brick_b, h) * (0.8 + 0.4 * hash12(cell + 7.3));
	// Chunky bevel: darker toward each brick's edge.
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.07, e));
	col = mix(col, mortar_color, mortar);
	// Plaster patches where the bricks show through worn whitewash.
	float n = fbm(p * 0.55 + vec2(3.7, 1.1));
	float bare = smoothstep(0.7 - 0.2 * wear, 0.74 - 0.2 * wear, n);
	col = mix(col, plaster_color * (0.85 + 0.2 * value_noise(p * 5.0)), bare * (1.0 - mortar * 0.5));
	// Concrete cap along the top.
	float cap = smoothstep(wall_height - 0.2, wall_height - 0.18, p.y);
	col = mix(col, plaster_color * 0.7, cap);
	rough = mix(0.92, 0.85, bare);
	metal = 0.0;
}

void padded(vec2 p, out vec3 col, out float rough, out float metal) {
	float index = floor(p.x / pad_width);
	float into = fract(p.x / pad_width) * pad_width;
	float to_post = min(into, pad_width - into);
	float post_w = 0.16;
	float foot_h = 0.42;
	float top_h = 0.24;
	bool is_post = to_post < post_w * 0.5;
	bool is_foot = p.y < foot_h;
	bool is_top = p.y > wall_height - top_h;
	if (is_foot) {
		// Hazard chevrons along the foot.
		float stripe = step(0.5, fract((p.x + p.y) / 0.6));
		col = mix(vec3(0.03), hazard_color, stripe);
		rough = 0.6;
		metal = 0.3;
	} else if (is_post || is_top) {
		col = steel_color;
		rough = 0.45;
		metal = 0.75;
		// Rivets down each post and along the top rail.
		vec2 rivet = is_post ? vec2(to_post, mod(p.y, 0.32) - 0.16)
				: vec2(mod(p.x, 0.4) - 0.2, p.y - (wall_height - top_h * 0.5));
		float r = length(rivet);
		col = mix(col, bare_steel, 1.0 - smoothstep(0.022, 0.03, r));
	} else {
		// The cushion: a bold team-ish colour, darker toward its seams so it reads
		// as padded, with one big diagonal slash.
		float d = min(to_post - post_w * 0.5, min(p.y - foot_h, wall_height - top_h - p.y));
		col = mod(index, 2.0) < 1.0 ? pad_a : pad_b;
		float slash = abs((into - pad_width * 0.5) + (p.y - wall_height * 0.5) * 0.9);
		col = mix(col, vec3(0.93, 0.9, 0.84), 1.0 - smoothstep(0.16, 0.18, slash));
		col *= mix(0.5, 1.0, smoothstep(0.0, 0.2, d));
		rough = 0.55;
		metal = 0.0;
	}
	// Chipped paint showing bare steel, worse low down where players hit.
	float chips = fbm(p * 2.4 + vec2(11.0, 4.0));
	float low = 1.0 - smoothstep(0.0, wall_height, p.y);
	float chip = smoothstep(0.72 - 0.25 * wear * low, 0.74 - 0.25 * wear * low, chips);
	col = mix(col, bare_steel * 0.9, chip);
	metal = mix(metal, 0.8, chip);
	rough = mix(rough, 0.4, chip);
}

void fragment() {
	// Face coordinates in meters: along the wall, and height above the turf.
	vec3 n = world_nrm;
	vec2 p;
	if (abs(n.y) > 0.5) {
		p = vec2(world_pos.x + world_pos.z, wall_height - 0.05);
	} else if (abs(n.x) > abs(n.z)) {
		p = vec2(world_pos.z, world_pos.y);
	} else {
		p = vec2(world_pos.x, world_pos.y);
	}
	vec3 col;
	float rough;
	float metal;
	if (style == 1) {
		padded(p, col, rough, metal);
	} else {
		brick(p, col, rough, metal);
	}
	ALBEDO = grime(col, p);
	ROUGHNESS = rough;
	METALLIC = metal;
}
