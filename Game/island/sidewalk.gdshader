shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying float v_is_top;
varying float v_inner;

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float seam(float distance_m, float width, float aa) {
	return (1.0 - smoothstep(width - aa, width + aa, abs(distance_m))) * min(1.0, width / max(aa, 0.001) * 1.45);
}

vec3 paving(vec2 p, vec2 size, vec3 stone, float grain, float aa) {
	vec2 t = p / size;
	t.x += 0.5 * mod(floor(t.y), 2.0);
	vec2 joints = (0.5 - abs(fract(t) - 0.5)) * size;
	float dist = min(joints.x, joints.y);
	float piece = hash(floor(t));
	float joint = seam(dist, 0.012, aa);
	float lip = seam(dist, 0.028, aa);
	float tone = 1.0 + (piece - 0.5) * 0.092 + grain * 0.14;
	return stone * (tone - 0.34 * joint + 0.09 * (lip - joint));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_is_top = COLOR.r;
	v_inner = COLOR.g;
}

void fragment() {
	vec2 xz = wp.xz;
	float px = clamp(0.5 * (length(dFdx(xz)) + length(dFdy(xz))), 0.002, 0.48);
	vec4 fine = texture(detail_map, xz / 3.2);
	vec4 secondary = texture(detail_map, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * xz / 5.87);
	float grain = (fine.b - 0.5) + 0.56 * (secondary.b - 0.5);

	if (v_is_top > 0.5) {
		float d_union = UV.x;
		float aa_u = clamp(max(fwidth(d_union), px), 0.006, 0.45);
		vec3 walk_col = paving(xz, vec2(1.20, 0.80), vec3(0.48, 0.462, 0.43), grain, px);
		float curb = 1.0 - smoothstep(0.36 - aa_u, 0.36 + aa_u, d_union);
		float rim = seam(d_union - 0.34, 0.017, aa_u);
		vec3 stone = vec3(0.565, 0.542, 0.494) + grain * 0.085;
		vec3 col = mix(walk_col, stone, curb);
		col *= 1.0 - 0.38 * rim;
		ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
		ROUGHNESS = 0.82;
		SPECULAR = 0.22;
	} else {
		// Vertical concrete curb face (50 cm) with block joints, top edge bevel, and base AO.
		float h = clamp(wp.y / 0.50, 0.0, 1.0);
		float along = xz.x + xz.y;
		float cell = abs(fract(along / 1.25) - 0.5) * 1.25;
		float joint = seam(cell, 0.014, max(px, 0.006));
		vec3 wall_base = mix(vec3(0.39, 0.37, 0.34), vec3(0.50, 0.475, 0.435), v_inner);
		wall_base += grain * 0.075;
		float base_ao = mix(0.60, 1.0, smoothstep(0.0, 0.32, h));
		float top_lip = 1.0 + 0.14 * smoothstep(0.84, 1.0, h);
		vec3 col = wall_base * base_ao * top_lip * (1.0 - 0.32 * joint);
		ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
		ROUGHNESS = 0.88;
		SPECULAR = 0.16;
	}
}
