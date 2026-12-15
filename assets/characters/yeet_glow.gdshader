// Yeet mode glow (issue #789): an additive rim light laid over a player's own
// materials (GeometryInstance3D.material_overlay) while his team is in Yeet mode.
// Edges facing away from the camera glow hardest, with a slow pulse.
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.45, 0.05);
uniform float strength : hint_range(0.0, 4.0) = 1.2;
uniform float rim_power : hint_range(0.5, 8.0) = 2.0;
uniform float pulse_hz = 1.6;
uniform float pulse_share : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	float pulse = 1.0 + pulse_share * sin(TIME * pulse_hz * 6.2831853);
	ALBEDO = glow_color * rim * strength * pulse;
}
