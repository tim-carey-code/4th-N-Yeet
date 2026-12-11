// Dusk sky for the arena (issue #455): purple-orange gradient with a low sun
// glow, soft cloud streaks and a few stars near the top. One sky shader, no
// textures, nothing per frame beyond the sky draw. Colours are tuned to
// art/concept/Neon Raccoon Boardwalk Arena.png.
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.03, 0.025, 0.14);
uniform vec3 mid_color : source_color = vec3(0.28, 0.08, 0.34);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.36, 0.2);
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.24);
uniform vec3 ground_color : source_color = vec3(0.1, 0.045, 0.16);
// Where the sun sits (a direction, it is only the glow, not a light).
uniform vec3 sun_dir = vec3(0.35, 0.03, -0.94);
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.55;
uniform float star_amount : hint_range(0.0, 1.0) = 0.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
			mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	// Gradient: horizon orange, a purple band, deep blue overhead.
	float t_mid = smoothstep(0.0, 0.22, h);
	float t_top = smoothstep(0.12, 0.8, h);
	vec3 col = mix(horizon_color, mid_color, t_mid);
	col = mix(col, zenith_color, t_top);
	// Sun glow, wide and warm, strongest on the horizon.
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	col += glow_color * (pow(s, 6.0) * 0.5 + pow(s, 64.0) * 0.8) * (1.0 - smoothstep(0.0, 0.5, h));
	// Cloud streaks: stretched noise lit orange underneath, purple on top.
	vec2 cp = d.xz / max(h + 0.18, 0.12);
	float c = vnoise(cp * vec2(1.4, 4.0)) * 0.6 + vnoise(cp * vec2(3.2, 9.0)) * 0.4;
	float cloud = smoothstep(0.5, 0.82, c) * cloud_amount * smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(0.5, 0.85, h));
	vec3 cloud_col = mix(vec3(1.0, 0.4, 0.45), vec3(0.4, 0.16, 0.5), smoothstep(0.05, 0.4, h));
	col = mix(col, cloud_col, cloud * 0.75);
	// Stars, only high up.
	vec2 sp = floor(d.xz / max(h, 0.2) * 90.0);
	float star = step(0.9965, hash21(sp)) * smoothstep(0.45, 0.8, h) * star_amount;
	col += vec3(star);
	// Below the horizon: a dark purple that matches the ground disc and fog.
	col = mix(col, ground_color, smoothstep(0.0, -0.04, h));
	COLOR = col;
}
