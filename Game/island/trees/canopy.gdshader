shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 shade : source_color;
uniform vec3 sunlit : source_color;
uniform float cutoff = 0.32;
uniform float midpoint = 0.45;
varying float crown_light;

void vertex() {
	crown_light = smoothstep(0.28, 1.05, VERTEX.y);
}

void fragment() {
	// The red channel distinguishes leaf sprays from bark. Instance
	// tint varies across trees without needing a material per plant.
	bool foliage = COLOR.r > 0.5;
	vec4 texel = foliage ? texture(leaves, UV) : texture(bark, UV);
	vec3 color = texel.rgb;
	if (foliage) {
		float luma = dot(color, vec3(0.28, 0.6, 0.12));
		float light = clamp((luma - midpoint) * 1.38 + 0.27 + crown_light * 0.4, 0.0, 1.0);
		color = mix(mix(shade, sunlit, light), color, 0.27);
		if (!FRONT_FACING) NORMAL = -NORMAL;
		BACKLIGHT = color * 0.17;
	} else {
		color *= vec3(1.04, 0.94, 0.82);
	}
	ALBEDO = color * vec3(COLOR.g, COLOR.g, COLOR.b);
	ROUGHNESS = 0.94;
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
}
