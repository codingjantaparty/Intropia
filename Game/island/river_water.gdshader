shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform float time_scale = 1.0;
varying vec2 wp;

// Matches the coast water palette, specular sheen, and animated surf foam
// from water.gdshader, scaled to the Nature Park river stream, lake, and pond.
vec3 wave_hg(vec2 p, float t) {
	float a1 = p.x * 0.24 + p.y * 0.11 + t * 1.35;
	float a2 = p.y * 0.22 - p.x * 0.13 - t * 1.05;
	float a3 = (p.x + p.y) * 0.34 + t * 1.75;
	float c1 = cos(a1) * 0.022;
	float s2 = sin(a2) * 0.017;
	float c3 = cos(a3) * 0.008;
	float h = sin(a1) * 0.022 + cos(a2) * 0.017 + sin(a3) * 0.008;
	float dhdx = c1 * 0.24 + s2 * 0.13 + c3 * 0.34;
	float dhdz = c1 * 0.11 - s2 * 0.22 + c3 * 0.34;
	return vec3(h, dhdx, dhdz);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Subtle vertical swell stays safely below y=0 banks and bridge planks.
	vec2 flow = (COLOR.rg - 0.5) * 2.0;
	VERTEX.y += wave_hg(wp - flow * (TIME * time_scale * 1.25), TIME * time_scale).x * 0.65;
}

void fragment() {
	float t = TIME * time_scale;
	// Signed distance inward from the nearest riverbank or islet edge (m).
	float sd = UV.x;
	vec2 flow = (COLOR.rg - 0.5) * 2.0;
	vec2 fp = wp - flow * (t * 1.35);

	float shallow = 1.0 - smoothstep(0.0, 12.5, max(0.0, sd));
	vec3 hgd = wave_hg(fp, t);
	float h0 = hgd.x;
	vec3 wn = normalize(vec3(-hgd.y * 7.2, 1.0, -hgd.z * 7.2));
	float ripple = sin(fp.x * 0.72 + fp.y * 0.42 + t * 1.9) * cos(fp.y * 0.66 - fp.x * 0.34 - t * 1.5);

	vec3 deep = vec3(0.03, 0.20, 0.44);
	vec3 mid = vec3(0.06, 0.42, 0.68);
	vec3 lagoon = vec3(0.14, 0.66, 0.78);
	vec3 col = mix(deep, mid, smoothstep(0.0, 0.65, shallow));
	col = mix(col, lagoon, smoothstep(0.45, 1.0, shallow));

	// Broad sun-kissed swell bands and crisp sky reflections matching the coast.
	float swell = smoothstep(0.004, 0.035, h0);
	col += vec3(0.035, 0.065, 0.088) * swell;
	col += vec3(0.028, 0.052, 0.066) * max(0.0, ripple) * (0.4 + 0.6 * shallow);

	// Animated white surf foam bands hugging curved banks, bridge narrows, and islets.
	float foam = 0.0;
	if (sd < 4.5) {
		float swash = sd + h0 * 8.0;
		float surf = smoothstep(0.35, 0.85, sin(swash * 1.45 - t * 1.65 + ripple * 0.45));
		float foam_band = (1.0 - smoothstep(0.0, 3.0, swash)) * surf;
		float shore_lip = 1.0 - smoothstep(0.0, 0.72, abs(swash - 0.12 + ripple * 0.16));
		foam = clamp(foam_band * 0.52 + shore_lip * 0.68, 0.0, 0.84);
	}

	// Plunge-pool froth where the stream emerges below the cliff chute.
	float falls_d = distance(wp, vec2(-241.0, -236.0));
	if (falls_d < 12.0) {
		float churn = 0.55 + 0.45 * sin(falls_d * 1.35 - t * 3.1 + ripple * 0.9);
		float froth = (1.0 - smoothstep(1.5, 11.5, falls_d)) * churn;
		foam = clamp(max(foam, froth * 0.82), 0.0, 0.90);
	}

	col = mix(col, vec3(0.88, 0.96, 1.0), foam);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.16, 0.55, foam);
	SPECULAR = 0.62;
}
