// Yeet mode glow pool on the turf under a trailing player (issue #813). A flat quad
// with a soft radial falloff and a slow pulse, added over the field.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.45, 0.05);
uniform float strength : hint_range(0.0, 4.0) = 1.0;
uniform float pulse_hz = 1.6;
uniform float pulse_share : hint_range(0.0, 1.0) = 0.25;
// 0..1, set by YeetGroundFx as the player leaves the ground.
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float fall = clamp(1.0 - r, 0.0, 1.0);
	fall = fall * fall;
	float ring = exp(-pow((r - 0.62) * 9.0, 2.0)) * 0.5;
	float pulse = 1.0 + pulse_share * sin(TIME * pulse_hz * 6.2831853);
	ALBEDO = glow_color * (fall + ring) * strength * pulse * fade;
}
