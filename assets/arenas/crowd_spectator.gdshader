// Crowd spectator material (issue #219). One MultiMesh draws the whole crowd.
// The mesh carries one flat colour per triangle in vertex RGB (linear) and a
// tint mask in vertex alpha (1 on the grey hoodie). Each instance's custom data
// (MultiMesh.use_custom_data) holds its hoodie colour; masked triangles take
// that colour, scaled by the baked brightness so the folds still read.
shader_type spatial;
render_mode cull_back;

// Linear brightness of the baked hoodie grey that maps to the plain tint colour.
uniform float hoodie_reference = 0.55;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;

varying vec3 tint;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 base = COLOR.rgb;
	float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
	vec3 hoodie = tint * clamp(lum / hoodie_reference, 0.6, 1.3);
	ALBEDO = mix(base, hoodie, COLOR.a);
	ROUGHNESS = roughness_value;
}
