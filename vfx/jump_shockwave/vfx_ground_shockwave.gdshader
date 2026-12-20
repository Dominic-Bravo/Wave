shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform float ring_radius : hint_range(0.05, 0.45) = 0.34;
uniform float ring_thickness : hint_range(0.01, 0.25) = 0.06;
uniform float edge_softness : hint_range(0.005, 0.25) = 0.04;
uniform float intensity : hint_range(0.0, 8.0) = 2.5;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);

	float outer_edge = 1.0 - smoothstep(ring_radius + ring_thickness - edge_softness, ring_radius + ring_thickness + edge_softness, dist);
	float inner_edge = smoothstep(ring_radius - ring_thickness - edge_softness, ring_radius - ring_thickness + edge_softness, dist);
	float ring_mask = clamp(outer_edge * inner_edge, 0.0, 1.0);

	float radial_fade = 1.0 - smoothstep(0.38, 0.5, dist);
	float alpha = ring_mask * radial_fade * ring_color.a * v_color.a;

	ALBEDO = ring_color.rgb * v_color.rgb * intensity;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
