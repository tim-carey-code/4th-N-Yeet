// Yeet mode ribbon trail (issue #813): a camera-facing strip built each frame by
// YeetRibbon. Vertex colour carries the head-to-tail colour and fade; UV.x runs
// tail (0) to head (1), UV.y across the strip. Additive, so it burns brighter where
// ribbons cross.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity : hint_range(0.0, 8.0) = 2.0;
uniform float core_white : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float edge = 1.0 - across * across;
	float core = pow(edge, 6.0) * core_white * UV.x;
	vec3 col = mix(COLOR.rgb, vec3(1.0), core);
	ALBEDO = col * edge * COLOR.a * intensity;
}
