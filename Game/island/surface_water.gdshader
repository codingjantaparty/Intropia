shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx;
uniform int water_kind = 0; // 0 = swimming pool, 1 = natural lake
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

float smin_k(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float lake_sdf(vec2 p) {
	float d0 = (length((p - vec2(-116.0, -168.0)) / vec2(32.0, 24.0)) - 1.0) * 24.0;
	float d1 = (length((p - vec2(-146.0, -152.0)) / vec2(22.0, 18.0)) - 1.0) * 18.0;
	float d2 = (length((p - vec2(-94.0, -146.0)) / vec2(18.0, 14.0)) - 1.0) * 14.0;
	float d3 = (length((p - vec2(-216.0, -222.0)) / vec2(19.0, 14.0)) - 1.0) * 14.0;
	float d4 = (length((p - vec2(-236.0, -238.0)) / vec2(15.0, 12.0)) - 1.0) * 12.0;
	float b = smin_k(d0, d1, 8.0);
	b = smin_k(b, d2, 8.0);
	b = smin_k(b, d3, 8.0);
	b = smin_k(b, d4, 8.0);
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
	float sd = (water_kind == 0) ? pool_sdf(wp) : lake_sdf(wp);
	if (sd > 0.0) {
		discard;
	}
	float depth_t = clamp(-sd / 14.0, 0.0, 1.0);
	float t = TIME;
	float h0 = ripple_h(wp, t);
	float hx = ripple_h(wp + vec2(0.35, 0.0), t);
	float hz = ripple_h(wp + vec2(0.0, 0.35), t);
	vec3 wn = normalize(vec3((h0 - hx) * 3.8, 1.0, (h0 - hz) * 3.8));

	// Silky organic ripple caustic web (no polka dots!)
	float w_a = sin(wp.x * 0.42 + wp.y * 0.24 + t * 1.35);
	float w_b = cos(wp.y * 0.39 - wp.x * 0.28 - t * 1.15);
	float w_c = sin((wp.x * 0.31 - wp.y * 0.33) + t * 0.85);
	float caustic = smoothstep(0.62, 0.98, 1.0 - abs(w_a + w_b) * 0.52) * (0.55 + 0.45 * w_c);
	float edge_foam = 1.0 - smoothstep(0.0, 1.5, -sd);

	if (water_kind == 0) {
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
	} else {
		// Clear emerald-cerulean natural park lake (zero internal seams!)
		vec3 shallow_c = vec3(0.16, 0.62, 0.72);
		vec3 deep_c = vec3(0.06, 0.36, 0.58);
		vec3 col = mix(shallow_c, deep_c, depth_t);
		col += vec3(0.10, 0.16, 0.18) * caustic * 0.28;
		col = mix(col, vec3(0.84, 0.94, 0.94), edge_foam * 0.38);
		ALBEDO = col;
		ALPHA = mix(0.72, 0.88, depth_t);
		ROUGHNESS = 0.14;
		SPECULAR = 0.72;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
