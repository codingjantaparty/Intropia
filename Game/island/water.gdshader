shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform float time_scale = 1.0;
varying vec2 wp;

// Exact match with Layout.island_sdf so foam & turquoise shallows hug the true curved coast!
float island_sdf(vec2 p) {
	float wob = sin(p.x * 0.031 + 0.4) * 3.2 + cos(p.y * 0.027 - 0.8) * 3.0 + sin((p.x + p.y) * 0.019) * 2.4;
	vec2 q = abs(p) - vec2(272.0, 262.0);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 20.0;
	return d + wob;
}

float wave_h(vec2 p, float t) {
	float w1 = sin(p.x * 0.068 + p.y * 0.028 + t * 1.15) * 0.14;
	float w2 = cos(p.y * 0.061 - p.x * 0.034 - t * 0.92) * 0.11;
	float w3 = sin((p.x + p.y) * 0.11 + t * 1.55) * 0.04;
	return w1 + w2 + w3;
}

vec3 wave_hg(vec2 p, float t) {
	float a1 = p.x * 0.068 + p.y * 0.028 + t * 1.15;
	float a2 = p.y * 0.061 - p.x * 0.034 - t * 0.92;
	float a3 = (p.x + p.y) * 0.11 + t * 1.55;
	float c1 = cos(a1) * 0.14;
	float s2 = sin(a2) * 0.11;
	float c3 = cos(a3) * 0.04;
	float h = sin(a1) * 0.14 + cos(a2) * 0.11 + sin(a3) * 0.04;
	float dhdx = c1 * 0.068 + s2 * 0.034 + c3 * 0.11;
	float dhdz = c1 * 0.028 - s2 * 0.061 + c3 * 0.11;
	return vec3(h, dhdx, dhdz);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y += wave_h(wp, TIME * time_scale);
}

void fragment() {
	float t = TIME * time_scale;
	float sd = island_sdf(wp);
	float shallow = 1.0 - smoothstep(0.0, 72.0, max(0.0, sd));

	// Single-pass analytical wave normal for crisp reflections & sun glint!
	vec3 hgd = wave_hg(wp, t);
	float h0 = hgd.x;
	vec3 wn = normalize(vec3(-hgd.y * 1.615, 1.0, -hgd.z * 1.615));
	float ripple = sin(wp.x * 0.42 + wp.y * 0.25 + t * 1.8) * cos(wp.y * 0.37 - wp.x * 0.18 - t * 1.4);

	vec3 deep = vec3(0.03, 0.20, 0.44);
	vec3 mid = vec3(0.06, 0.42, 0.68);
	vec3 lagoon = vec3(0.14, 0.66, 0.78);
	vec3 col = mix(deep, mid, smoothstep(0.0, 0.65, shallow));
	col = mix(col, lagoon, smoothstep(0.50, 1.0, shallow));

	// Broad sun-kissed swell bands + crisp sparkling highlights
	float swell = smoothstep(0.02, 0.22, h0);
	col += vec3(0.035, 0.065, 0.088) * swell;
	col += vec3(0.028, 0.052, 0.066) * max(0.0, ripple) * (0.4 + 0.6 * shallow);

	// Dual animated white surf foam bands hugging the exact curved island shoreline
	float foam = 0.0;
	if (sd < 24.0) {
		float swash = sd - 6.0 + h0 * 2.4;
		float surf1 = smoothstep(0.35, 0.85, sin(swash * 0.42 - t * 1.65 + ripple * 0.4));
		float foam_band = (1.0 - smoothstep(-1.0, 14.0, swash)) * surf1;
		float shore_lip = 1.0 - smoothstep(0.0, 2.6, abs(swash - 0.6 + ripple * 0.65));
		foam = clamp(foam_band * 0.62 + shore_lip * 0.68, 0.0, 0.85);
		col = mix(col, vec3(0.88, 0.96, 1.0), foam);
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.16, 0.55, foam);
	SPECULAR = 0.62;
}
