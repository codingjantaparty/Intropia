shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx;
varying vec2 wp;

// Exact lobe definitions matching Layout.gd
float pool_sdf(vec2 p) {
	float b = 999.0;
	vec4 l0 = vec4(-196.0, 214.0, 34.0, 22.0);
	vec4 l1 = vec4(-218.0, 194.0, 20.0, 16.0);
	vec4 l2 = vec4(-168.0, 228.0, 18.0, 14.0);
	float d0 = (length((p - l0.xy) / l0.zw) - 1.0) * 22.0;
	float d1 = (length((p - l1.xy) / l1.zw) - 1.0) * 16.0;
	float d2 = (length((p - l2.xy) / l2.zw) - 1.0) * 14.0;
	float k = 7.0;
	float h = clamp(0.5 + 0.5 * (d1 - d0) / k, 0.0, 1.0);
	b = mix(d1, d0, h) - k * h * (1.0 - h);
	h = clamp(0.5 + 0.5 * (d2 - b) / k, 0.0, 1.0);
	b = mix(d2, b, h) - k * h * (1.0 - h);
	return b;
}

float ripple_h(vec2 p, float t) {
	return sin(p.x * 0.55 + t * 1.9) * cos(p.y * 0.52 - t * 1.5) * 0.025
		+ sin((p.x - p.y) * 0.92 + t * 2.4) * 0.012;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y += ripple_h(wp, TIME) * 0.65;
}

void fragment() {
	float sd = pool_sdf(wp);
	if (sd > 0.0) {
		discard;
	}
	float depth_t = clamp(-sd / 14.0, 0.0, 1.0);
	float t = TIME;
	float ax = wp.x * 0.55 + t * 1.9;
	float az = wp.y * 0.52 - t * 1.5;
	float ad = (wp.x - wp.y) * 0.92 + t * 2.4;
	float cd = cos(ad) * 0.012 * 0.92;
	float dhdx = cos(ax) * cos(az) * 0.025 * 0.55 + cd;
	float dhdz = -sin(ax) * sin(az) * 0.025 * 0.52 - cd;
	vec3 wn = normalize(vec3(-dhdx * 1.33, 1.0, -dhdz * 1.33));

	// Silky organic ripple caustic web (no polka dots!)
	float w_a = sin(wp.x * 0.42 + wp.y * 0.24 + t * 1.35);
	float w_b = cos(wp.y * 0.39 - wp.x * 0.28 - t * 1.15);
	float w_c = sin((wp.x * 0.31 - wp.y * 0.33) + t * 0.85);
	float caustic = smoothstep(0.62, 0.98, 1.0 - abs(w_a + w_b) * 0.52) * (0.55 + 0.45 * w_c);
	float edge_foam = 1.0 - smoothstep(0.0, 1.5, -sd);

	// Crystal-clear sparkling tropical swimming pool
	vec3 shallow_c = vec3(0.20, 0.82, 0.96);
	vec3 deep_c = vec3(0.07, 0.54, 0.88);
	vec3 col = mix(shallow_c, deep_c, depth_t);
	col += vec3(0.18, 0.28, 0.30) * caustic * 0.48;
	col = mix(col, vec3(0.92, 0.98, 1.0), edge_foam * 0.52);
	ALBEDO = col;
	ALPHA = mix(0.68, 0.84, depth_t);
	ROUGHNESS = 0.08;
	SPECULAR = 0.82;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
