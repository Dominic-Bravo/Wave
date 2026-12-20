shader_type spatial;
render_mode unshaded;

uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float flash_emission_strength : hint_range(0.0, 10.0) = 5.0;

void fragment() {
	ALBEDO = flash_color.rgb;
	EMISSION = flash_color.rgb * flash_amount * flash_emission_strength;
	ALPHA = flash_amount * flash_color.a;
}
