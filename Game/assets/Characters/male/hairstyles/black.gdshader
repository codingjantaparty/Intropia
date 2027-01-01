shader_type spatial;
render_mode cull_disabled;

uniform sampler2D strands : source_color, filter_linear_mipmap;

void fragment() {
	// Keep the painted strand highlights while removing the original pigment.
	float value = dot(texture(strands, UV).rgb, vec3(0.299, 0.587, 0.114));
	float black = 0.035 + 0.14 * value * value;
	if (!OUTPUT_IS_SRGB) {
		black = 0.003 + 0.023 * value;
	}
	ALBEDO = vec3(black);
	ROUGHNESS = 0.62;
	SPECULAR = 0.26;
}
