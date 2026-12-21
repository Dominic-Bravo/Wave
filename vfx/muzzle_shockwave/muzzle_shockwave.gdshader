shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 shock_color : source_color = vec4(0.35, 0.85, 1.0, 1.0);
uniform sampler2D shock_texture : source_color, filter_linear_mipmap;
uniform float texture_mix : hint_range(0.0, 1.0) = 0.75;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float max_radius : hint_range(0.05, 5.0) = 0.45;
uniform float min_radius : hint_range(0.0, 2.0) = 0.05;
uniform float ring_thickness : hint_range(0.01, 0.5) = 0.08;
uniform float edge_softness : hint_range(0.005, 0.25) = 0.03;

void fragment() {
	// UV is 0..1 across the quad; map to -1..1 centered at the muzzle origin
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);

	// Expand the ring radius as progress goes from 0.0 to 1.0
	float current_radius = mix(min_radius, max_radius, progress);

	// Distance from the ring band
	float ring_dist = abs(dist - current_radius);
	float ring_mask = 1.0 - smoothstep(
		max(0.0, ring_thickness - edge_softness),
		ring_thickness + edge_softness,
		ring_dist
	);

	// Sample texture using the mesh's standard UV (0..1)
	vec4 tex_sample = texture(shock_texture, UV);

	// Blend between pure ring mask and textured ring mask
	float tex_strength = mix(1.0, tex_sample.r * tex_sample.a, texture_mix);
	float fade = 1.0 - smoothstep(0.55, 1.0, progress);

	ALBEDO = shock_color.rgb * mix(vec3(1.0), tex_sample.rgb, texture_mix);
	ALPHA = ring_mask * tex_strength * fade * shock_color.a;
}
