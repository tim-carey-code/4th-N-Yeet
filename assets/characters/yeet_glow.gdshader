// Yeet mode glow (issue #789, hotter in #813): an additive rim light laid over a
// player's own materials (GeometryInstance3D.material_overlay) while his team is in
// Yeet mode. Edges facing away from the camera glow hardest and burn towards
// hot_color; `fill` washes the whole body, heat bands climb it and the glow pulses.
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.45, 0.05);
uniform vec3 hot_color : source_color = vec3(1.0, 0.85, 0.4);
uniform float strength : hint_range(0.0, 4.0) = 1.2;
uniform float rim_power : hint_range(0.5, 8.0) = 2.0;
uniform float pulse_hz = 1.6;
uniform float pulse_share : hint_range(0.0, 1.0) = 0.3;
uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float band_share : hint_range(0.0, 1.0) = 0.0;
uniform float band_spacing_m = 0.8;
uniform float band_speed_mps = 1.5;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	float pulse = 1.0 + pulse_share * sin(TIME * pulse_hz * 6.2831853);
	float phase = fract((world_y - TIME * band_speed_mps) / band_spacing_m);
	float band = smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.15, 0.45, phase));
	rim = fill + (1.0 - fill) * rim;
	float heat = rim * (1.0 - band_share) + band_share * band * (0.35 + rim);
	vec3 col = mix(glow_color, hot_color, clamp(rim * rim * 1.5, 0.0, 1.0));
	ALBEDO = col * heat * strength * pulse;
}
