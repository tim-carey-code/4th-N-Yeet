// Jersey colour-mask shader (issue #127).
// One mesh and one texture serve every team: the mask texture says which texels
// are primary (R), secondary (G) and trim (B) and how bright each one should
// be relative to its region (A, 0.5 = unchanged). Everything outside the mask
// keeps the original base colour. An optional atlas sample prints a number on
// the jersey using its rest-pose coordinates, so it moves with the fabric.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D mask_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D digit_atlas : filter_linear_mipmap, repeat_disable;

uniform vec3 primary_color : source_color = vec3(0.17, 0.18, 0.2);
uniform vec3 secondary_color : source_color = vec3(0.91, 0.35, 0.05);
uniform vec3 trim_color : source_color = vec3(0.65, 0.68, 0.7);
uniform vec3 number_color : source_color = vec3(1.0);
uniform int jersey_number = -1;
uniform int digit_row = 0;
// Where the number sits on the rest-pose torso (m): top of the digits, their height and the
// width of the front and back panels. The defaults suit the slim body; the bulky body sets its own.
uniform float print_top = 1.445;
uniform float print_drop = 0.23;
uniform vec2 print_width = vec2(0.24, 0.27);

// Average linear brightness of the primary, secondary and trim regions in the base
// texture, printed by tools/art/bake_jersey_mask.py.
uniform vec3 detail_reference = vec3(0.1914, 0.0203, 0.0455);

// Skin tone (#889): white texels in skin_mask_texture are skin and take skin_color,
// keeping the painted shading (brightness over skin_reference, the mean linear brightness
// of the skin texels, printed by tools/art/bake_skin_mask.py). skin_amount 0 = as painted.
uniform sampler2D skin_mask_texture : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec3 skin_color : source_color = vec3(0.82, 0.6, 0.45);
uniform float skin_reference = 0.341;
uniform float skin_amount : hint_range(0.0, 1.0) = 0.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;

// Rim light (issue #799, Haymaker): a hot edge on every player's silhouette so
// bodies pop off the turf and walls under the floodlights. Bright enough to
// bloom with the match glow. GUESS, over-tuned on purpose.
uniform vec3 rim_color : source_color = vec3(0.78, 0.9, 1.0);
uniform float rim_strength : hint_range(0.0, 4.0) = 1.8;
// Only the outer edge glows: the rim starts at this share of the way from facing
// the camera to edge-on, so far players keep their team colours.
uniform float rim_start : hint_range(0.0, 1.0) = 0.62;

varying vec3 print_position;

void vertex() {
	print_position = CUSTOM0.xyz;
}

float jersey_print(vec3 position) {
	// Center the front and back panels on the torso. Flip horizontal direction
	// for the opposite side so the observer reads both prints left to right.
	float width = position.z < 0.0 ? print_width.y : print_width.x;
	float across = position.x * sign(position.z) / width;
	float down = (print_top - position.y) / print_drop;
	// Center a single digit without a leading zero.
	float column = across * 2.0 + (jersey_number < 10 ? 0.5 : 1.0);
	int digit = column < 1.0 && jersey_number >= 10 ? jersey_number / 10 : jersey_number % 10;
	vec2 cell = vec2(fract(column), down);
	vec2 atlas_uv = (vec2(float(digit), float(digit_row)) + cell) / vec2(10.0, 2.0);
	// Explicit derivatives avoid sampling a blurrier mip at the digit seam.
	vec2 gradient_uv = vec2(column, down) / vec2(10.0, 2.0);
	float ink = textureGrad(digit_atlas, atlas_uv, dFdx(gradient_uv), dFdy(gradient_uv)).a;
	float inside = step(0.0, column) * (1.0 - step(jersey_number < 10 ? 1.0 : 2.0, column))
			* step(0.0, down) * (1.0 - step(1.0, down));
	return ink * inside * smoothstep(0.045, 0.075, abs(position.z));
}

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
	if (skin_amount > 0.0) {
		float skin = texture(skin_mask_texture, UV).r * skin_amount;
		float shade = clamp(luma / max(skin_reference, 0.001), 0.35, 1.3);
		ALBEDO = mix(ALBEDO, skin_color * shade, skin);
	}
	if (jersey_number >= 0) {
		ALBEDO = mix(ALBEDO, number_color, jersey_print(print_position));
	}
	ROUGHNESS = roughness_value;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION = rim_color * rim_strength * smoothstep(rim_start, 1.0, 1.0 - facing);
}
