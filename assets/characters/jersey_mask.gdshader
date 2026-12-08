// Jersey colour-mask shader (issue #127).
// One mesh and one texture serve every team: the mask texture says which texels
// are primary (R), secondary (G) and trim (B) and how bright each one should
// be relative to its region (A, 0.5 = unchanged). Everything outside the mask
// keeps the original base colour. Cost: three texture reads and a few mixes,
// no loops and no branches, so it is safe on the Deck and the Compatibility
// renderer. Works with skinned meshes, nothing here touches vertices.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D mask_texture : filter_linear_mipmap, repeat_disable;

uniform vec3 primary_color : source_color = vec3(0.17, 0.18, 0.2);
uniform vec3 secondary_color : source_color = vec3(0.91, 0.35, 0.05);
uniform vec3 trim_color : source_color = vec3(0.65, 0.68, 0.7);

// Average linear brightness of the primary, secondary and trim regions in the base
// texture, printed by tools/art/bake_jersey_mask.py.
uniform vec3 detail_reference = vec3(0.1719, 0.0170, 0.7235);

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	vec4 m = texture(mask_texture, UV);
	// Keep the cloth's folds: brightness relative to the region average.
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float ref = dot(m.rgb, detail_reference) / max(m.r + m.g + m.b, 0.001);
	float detail = clamp(luma / max(ref, 0.001), 0.55, 1.45);
	vec3 team = primary_color * m.r + secondary_color * m.g + trim_color * m.b;
	float amount = clamp(m.r + m.g + m.b, 0.0, 1.0);
	ALBEDO = mix(base, team * detail, amount);
	ROUGHNESS = roughness_value;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}
