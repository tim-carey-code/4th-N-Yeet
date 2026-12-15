// Yeet mode afterimage ghost (issue #813): a baked copy of the player's pose that
// glows hot at its edges and cools from hot_color to cool_color as it fades. Alpha
// blended (not additive) so the molten colour holds over the teal turf.
// YeetTrail sets age (0 fresh, 1 gone) on each ghost's own material.
shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 hot_color : source_color = vec3(1.0, 0.85, 0.4);
uniform vec3 cool_color : source_color = vec3(1.0, 0.3, 0.0);
uniform float alpha : hint_range(0.0, 1.0) = 0.6;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 8.0) = 1.5;
uniform float rim_power : hint_range(0.5, 8.0) = 2.0;
uniform float fill : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	float heat = 1.0 - age;
	vec3 col = mix(cool_color, hot_color, heat * heat);
	float glow = fill + (1.0 - fill) * rim;
	ALBEDO = col * (0.7 + 0.3 * rim) * intensity;
	ALPHA = clamp(glow * alpha * heat, 0.0, 1.0);
}
