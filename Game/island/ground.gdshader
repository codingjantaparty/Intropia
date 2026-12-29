shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float map_span = 640.0;
varying vec2 wp;

float island_sdf(vec2 p) {
	float wob = sin(p.x * 0.031 + 0.4) * 3.2 + cos(p.y * 0.027 - 0.8) * 3.0 + sin((p.x + p.y) * 0.019) * 2.4;
	vec2 q = abs(p) - vec2(272.0, 262.0);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 20.0;
	return d + wob;
}

void vertex() {
	wp = VERTEX.xz;
}

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	float sd = island_sdf(wp);
	// Clip cleanly right at the organic island shoreline (eliminates outer square halo!)
	if (sd > 1.2) {
		discard;
	}
	vec2 uv = wp / map_span + 0.5;
	vec3 col = texture(atlas, uv).rgb * 0.72;
	float cam_d = distance(CAMERA_POSITION_WORLD.xz, wp);
	float near = 1.0 - smoothstep(28.0, 130.0, cam_d);

	// Detect material class from baked albedo for infinite-resolution procedural texture!
	float sat = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	bool is_road = (sat < 0.042 && lum > 0.11 && lum < 0.31);
	bool is_grass = (col.g > col.r * 1.12 && col.g > col.b * 1.18);
	bool is_pave = (sat < 0.12 && lum > 0.42 && !is_grass);
	bool is_water = (col.b > col.r * 1.28 && col.b > 0.25);

	float rough = 0.88;
	float spec = 0.18;

	if (is_road) {
		// Rich aggregate asphalt micro-grain + subtle sheen & tar-seam texture
		float grain = vnoise(wp * 3.8) * 0.6 + vnoise(wp * 11.5) * 0.4;
		float patch = vnoise(wp * 0.22);
		float tar = smoothstep(0.975, 0.995, abs(sin(wp.x * 0.18 + patch * 1.4))) * 0.028;
		col *= mix(0.84, 0.96, patch);
		col += (grain - 0.5) * 0.065 * (0.35 + 0.65 * near);
		col -= vec3(tar * near);
		rough = mix(0.68, 0.84, grain);
		spec = 0.28;
	} else if (is_grass) {
		// Natural meadow blades & sun-dappled lawn variation
		float clumps = vnoise(wp * 0.16);
		float fine = vnoise(wp * 2.4);
		col *= mix(0.88, 1.09, clumps);
		col += (fine - 0.5) * 0.048 * near;
		rough = 0.94;
		spec = 0.10;
	} else if (is_water) {
		// Recessed pool/lake bed tint underneath real translucent 3D water planes
		float caust = sin(wp.x * 0.65 + TIME * 1.1) * cos(wp.y * 0.65 - TIME * 0.9);
		col += vec3(0.04, 0.08, 0.10) * smoothstep(0.15, 0.85, caust);
		rough = 0.20;
		spec = 0.65;
	} else if (is_pave) {
		// Crisp sidewalk / courtyard / pool deck slab joints
		vec2 cell = abs(fract(wp * 0.5) - 0.5);
		float joint = smoothstep(0.455, 0.49, max(cell.x, cell.y)) * near;
		float speck = (vnoise(wp * 4.2) - 0.5) * 0.032 * near;
		col = col * (1.0 - joint * 0.10) + speck;
		rough = 0.82;
		spec = 0.22;
	} else {
		// Wood decking / sand / trails micro-grain
		float fine = (vnoise(wp * 3.1) - 0.5) * 0.04 * near;
		col += fine;
		rough = 0.88;
	}

	// Darken wet edge right at the natural sandy/rocky shoreline
	if (sd > -3.5) {
		float wet = smoothstep(-3.5, 0.5, sd);
		col = mix(col, col * 0.72, wet * 0.55);
		rough = mix(rough, 0.35, wet * 0.5);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough;
	SPECULAR = spec;
}
