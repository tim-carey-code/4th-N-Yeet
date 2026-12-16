// Chain-link fence look (issue #799, Haymaker): see-through diamond wire between
// galvanized posts and rails, so a player can tell from the camera that this wall
// takes no wall runs. Procedural in world space. Far away, where single wires
// would shimmer, the wire fades to its average cover so the fence still reads.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

uniform float wall_height = 3.0;
uniform vec3 wire_color : source_color = vec3(0.66, 0.7, 0.74);
uniform vec3 post_color : source_color = vec3(0.5, 0.52, 0.55);
uniform float link_size = 0.14;
uniform float wire_width = 0.018;
uniform float post_spacing = 3.0;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = world_nrm;
	vec2 p = abs(n.x) > abs(n.z) ? vec2(world_pos.z, world_pos.y) : vec2(world_pos.x, world_pos.y);
	// Posts, the top rail and the bottom rail are solid.
	float to_post = abs(fract(p.x / post_spacing + 0.5) - 0.5) * post_spacing;
	bool solid = abs(n.y) > 0.5 || to_post < 0.06 || p.y > wall_height - 0.09 || p.y < 0.07;
	if (solid) {
		ALBEDO = post_color;
		ALPHA = 1.0;
		METALLIC = 0.7;
		ROUGHNESS = 0.4;
	} else {
		// Diamond wire: two sets of diagonal lines.
		vec2 q = vec2(p.x + p.y, p.x - p.y) / (link_size * 1.41421);
		vec2 g = abs(fract(q) - 0.5);
		float dist = (0.5 - max(g.x, g.y)) * link_size * 1.41421;
		float aa = max(fwidth(dist), 0.0005);
		float cover = 1.0 - smoothstep(wire_width * 0.5 - aa, wire_width * 0.5 + aa, dist);
		// Average cover of the mesh, a bit heavier so it reads as a fence.
		float average = clamp(2.0 * wire_width / link_size * 1.6, 0.0, 1.0);
		float cells_per_px = fwidth(q.x);
		cover = mix(cover, average, smoothstep(0.15, 0.45, cells_per_px));
		ALBEDO = wire_color;
		ALPHA = cover;
		METALLIC = 0.8;
		ROUGHNESS = 0.45;
	}
}
