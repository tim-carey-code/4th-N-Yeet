shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 slot_color : source_color;
uniform vec4 turbo_color : source_color;
uniform vec4 active_color : source_color;
uniform vec4 low_color : source_color;
uniform vec4 track_color : source_color;
uniform vec4 low_track_color : source_color;
uniform float low_threshold : hint_range(0.0, 1.0);
uniform float turbo_fraction : hint_range(0.0, 1.0);
uniform bool turbo_active = false;

void fragment() {
	// UV.x is the clockwise progress around the ring. UV.y selects the outer band.
	vec3 color = slot_color.rgb;
	if (UV.y > 0.5) {
		bool low = turbo_fraction <= low_threshold;
		vec3 fill = low ? low_color.rgb : (turbo_active ? active_color.rgb : turbo_color.rgb);
		vec3 track = low ? low_track_color.rgb : track_color.rgb;
		float edge_width = max(fwidth(UV.x), 0.0001);
		float fill_mask = 1.0 - smoothstep(turbo_fraction - edge_width, turbo_fraction + edge_width, UV.x);
		if (turbo_fraction <= 0.0) {
			fill_mask = 0.0;
		} else if (turbo_fraction >= 1.0) {
			fill_mask = 1.0;
		}
		color = mix(track, fill, fill_mask);
	}
	ALBEDO = color;
}
