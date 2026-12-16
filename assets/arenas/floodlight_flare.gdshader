// Floodlight lamp-bank flare (issue #799, Haymaker): a camera-facing card with a
// hot core and soft falloff, brighter than 1.0 so the match glow blooms it.
// Additive and unshaded; it never darkens what is behind it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 flare_color : source_color = vec3(1.0, 0.86, 0.62);
uniform float energy = 4.0;

void vertex() {
	// Billboard: keep the card's scale, face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	// UV 0..1 across the card; an elliptical hot core and a wide halo.
	vec2 d = (UV - 0.5) * 2.0;
	float r = length(d);
	float core = 1.0 - smoothstep(0.0, 0.35, r);
	float halo = pow(max(1.0 - r, 0.0), 2.5);
	ALBEDO = flare_color * energy * (core * 1.5 + halo * 0.6);
}
