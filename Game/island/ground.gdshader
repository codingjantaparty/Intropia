shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grove_shade : filter_linear, repeat_disable;
uniform float map_span = 640.0;
varying vec2 wp;

const float RING_IN = 34.0;
const float RING_OUT = 49.0;
const float RING_MID = 41.5;
const float RING_HW = 7.5;
const float ROAD_PI = 3.14159265359;
const float ROAD_TAU = 6.28318530718;

float island_sdf(vec2 p) {
	float wob = sin(p.x * 0.031 + 0.4) * 3.2 + cos(p.y * 0.027 - 0.8) * 3.0 + sin((p.x + p.y) * 0.019) * 2.4;
	vec2 q = abs(p) - vec2(272.0, 262.0);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 20.0;
	return d + wob;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// Signed distance to a capsule road segment (negative inside asphalt).
float seg_sdf(vec2 p, vec2 a, vec2 b, float hw) {
	vec2 ab = b - a;
	float l2 = dot(ab, ab);
	float t = clamp(dot(p - a, ab) / l2, 0.0, 1.0);
	return length(p - (a + ab * t)) - hw;
}

// Coverage (0..1) of a centered dashed centerline and up to two zebra crossings on one road segment.
float seg_markings(vec2 p, vec2 a, vec2 b, float hw, vec2 z0, vec2 z1, float dash_lo, float dash_hi, float d_other, float aa_iso) {
	vec2 ab = b - a;
	float len = length(ab);
	vec2 dir = ab / len;
	vec2 rel = p - a;
	float along = dot(rel, dir);
	if (along < -0.5 || along > len + 0.5) {
		return 0.0;
	}
	vec2 perp = vec2(-dir.y, dir.x);
	float across = abs(dot(rel, perp));
	if (across > hw) {
		return 0.0;
	}

	float aa_a = clamp(max(fwidth(along), aa_iso), 0.008, 0.45);
	float aa_c = clamp(max(fwidth(across), aa_iso), 0.008, 0.45);
	float m = 0.0;

	// Zebra crossings (perpendicular to road, symmetric around centerline, inside edge lines)
	float span_mask = 1.0 - smoothstep(hw - 1.18 - aa_c, hw - 1.18 + aa_c, across);
	if (span_mask > 0.001) {
		float in_z0 = smoothstep(z0.x - aa_a, z0.x + aa_a, along) * (1.0 - smoothstep(z0.y - aa_a, z0.y + aa_a, along));
		float in_z1 = smoothstep(z1.x - aa_a, z1.x + aa_a, along) * (1.0 - smoothstep(z1.y - aa_a, z1.y + aa_a, along));
		float in_z = max(in_z0, in_z1);
		if (in_z > 0.001) {
			float pitch = 1.24;
			float stripe_half = 0.31;
			// Centered at across == 0 for exact left-right symmetry; aa_c comes from unwrapped coordinate.
			float cell = abs(fract(across / pitch + 0.5) - 0.5) * pitch;
			float stripe = 1.0 - smoothstep(stripe_half - aa_c, stripe_half + aa_c, cell);
			m = max(m, in_z * span_mask * stripe);
		}
	}

	// Dashed centerline (stops cleanly before zebra crossings and intersections)
	if (d_other > 2.2) {
		float line_c = 1.0 - smoothstep(0.16 - aa_c, 0.16 + aa_c, across);
		float range_m = smoothstep(dash_lo - aa_a, dash_lo + aa_a, along) * (1.0 - smoothstep(dash_hi - aa_a, dash_hi + aa_a, along));
		if (line_c * range_m > 0.001) {
			float dpitch = 8.2;
			float dhalf = 2.05;
			float dcell = abs(fract((along - dash_lo) / dpitch + 0.5) - 0.5) * dpitch;
			float dash = 1.0 - smoothstep(dhalf - aa_a, dhalf + aa_a, dcell);
			m = max(m, line_c * range_m * dash);
		}
	}
	return m;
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

float ang_dist(float a, float b) {
	return abs(mod(a - b + ROAD_PI, ROAD_TAU) - ROAD_PI);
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
	bool is_grass = (col.g > col.r * 1.12 && col.g > col.b * 1.18);
	bool is_pave = (sat < 0.12 && lum > 0.42 && !is_grass);
	bool is_water = (col.b > col.r * 1.28 && col.b > 0.25);

	float rough = 0.88;
	float spec = 0.18;

	if (is_grass) {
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

	// --- Infinite-resolution procedural roads, curbs, edge lines, dashes & zebra crossings ---
	float shore = -sd;
	float road_zone = smoothstep(13.6, 14.3, shore);
	if (road_zone > 0.001) {
		float pr = length(wp);
		float d_ring = abs(pr - RING_MID) - RING_HW;

		float d0 = seg_sdf(wp, vec2(0.0, -278.0), vec2(0.0, -46.0), 8.5);
		float d1 = seg_sdf(wp, vec2(0.0, 46.0), vec2(0.0, 268.0), 8.5);
		float d2 = seg_sdf(wp, vec2(-44.0, -4.0), vec2(-280.0, -38.0), 8.0);
		float d3 = seg_sdf(wp, vec2(44.0, -4.0), vec2(280.0, -38.0), 8.0);
		float d4 = seg_sdf(wp, vec2(-32.0, 32.0), vec2(-118.0, 116.0), 8.0);
		float d5 = seg_sdf(wp, vec2(-118.0, 116.0), vec2(-118.0, 266.0), 8.0);
		float d6 = seg_sdf(wp, vec2(32.0, 32.0), vec2(118.0, 116.0), 8.0);
		float d7 = seg_sdf(wp, vec2(118.0, 116.0), vec2(118.0, 266.0), 8.0);
		float d8 = seg_sdf(wp, vec2(-280.0, 108.0), vec2(-118.0, 108.0), 7.5);
		float d9 = seg_sdf(wp, vec2(118.0, 108.0), vec2(280.0, 108.0), 7.5);

		float d_segs = min(min(min(d0, d1), min(d2, d3)), min(min(d4, d5), min(min(d6, d7), min(d8, d9))));
		float d_union = smin(d_ring, d_segs, 1.5);

		if (d_union < 3.6) {
			float aa_iso = clamp(0.5 * (length(dFdx(wp)) + length(dFdy(wp))), 0.005, 0.45);
			float aa_u = clamp(max(fwidth(d_union), aa_iso), 0.006, 0.45);

			// Sidewalk & curb base
			vec3 c_curb = vec3(0.922, 0.898, 0.847) * 0.72;
			vec3 c_walk = vec3(0.851, 0.812, 0.737) * 0.72;
			vec2 scell = abs(fract(wp / 1.6) - 0.5);
			float sjoint = smoothstep(0.455, 0.492, max(scell.x, scell.y)) * near;
			float sspeck = (vnoise(wp * 4.2) - 0.5) * 0.025 * near;
			vec3 walk_col = c_walk * (1.0 - sjoint * 0.075) + sspeck;
			float is_curb = 1.0 - smoothstep(0.46 - aa_u, 0.46 + aa_u, d_union);
			vec3 sw_col = mix(walk_col, c_curb + sspeck * 0.5, is_curb);
			float sw_mask = 1.0 - smoothstep(3.4 - aa_u, 3.4 + aa_u, d_union);

			// Rich aggregate asphalt micro-grain
			float grain = vnoise(wp * 3.8) * 0.6 + vnoise(wp * 11.5) * 0.4;
			float patch = vnoise(wp * 0.22);
			float tar = smoothstep(0.975, 0.995, abs(sin(wp.x * 0.18 + patch * 1.4))) * 0.028;
			vec3 c_road = vec3(0.208, 0.224, 0.259) * 0.72;
			vec3 c_shoulder = vec3(0.161, 0.176, 0.208) * 0.72;
			vec3 asphalt = c_road * mix(0.84, 0.96, patch) + (grain - 0.5) * 0.065 * (0.35 + 0.65 * near) - vec3(tar * near);
			vec3 shoulder = c_shoulder * mix(0.88, 0.98, patch) + (grain - 0.5) * 0.045 * near;

			// Dark shoulder right inside road edge (-0.56 .. 0.0)
			float in_shoulder = smoothstep(-0.56 - aa_u, -0.56 + aa_u, d_union);
			vec3 rd_col = mix(asphalt, shoulder, in_shoulder);

			// Razor-sharp white outer/inner edge line (-0.86 .. -0.56) along the exact union contour!
			float paint = smoothstep(-0.86 - aa_u, -0.86 + aa_u, d_union) * (1.0 - smoothstep(-0.56 - aa_u, -0.56 + aa_u, d_union));

			// Ring road center dashed line (32 equal arcs around r=41.5, paused at all 6 avenue mouths)
			if (d_ring < 0.0) {
				float aa_r = clamp(max(fwidth(pr), aa_iso), 0.006, 0.45);
				float ring_c = 1.0 - smoothstep(0.16 - aa_r, 0.16 + aa_r, abs(pr - RING_MID));
				if (ring_c > 0.001) {
					float ang = atan(wp.y, wp.x);
					float mouth = 0.0;
					mouth = max(mouth, step(ang_dist(ang, -1.5707963), 0.255));
					mouth = max(mouth, step(ang_dist(ang,  1.5707963), 0.255));
					mouth = max(mouth, step(ang_dist(ang, -3.0509349), 0.255));
					mouth = max(mouth, step(ang_dist(ang, -0.0906577), 0.255));
					mouth = max(mouth, step(ang_dist(ang,  2.3561945), 0.255));
					mouth = max(mouth, step(ang_dist(ang,  0.7853982), 0.255));
					if (mouth < 0.5) {
						float seg_ang = ROAD_TAU / 32.0;
						float u = (ang + ROAD_PI) / seg_ang;
						float arc_d = abs(fract(u) - 0.5) * seg_ang * RING_MID;
						// Use continuous isotropic aa_iso so wrap at +/-PI never creates a seam
						float dash = 1.0 - smoothstep(2.05 - aa_iso, 2.05 + aa_iso, arc_d);
						paint = max(paint, ring_c * dash);
					}
				}
			}

			// Straight road zebra crossings & dashed centerlines (each checked against all other roads)
			if (d_segs < 0.0) {
				float o;
				o = min(d_ring, min(min(d1, min(d2, d3)), min(min(d4, d5), min(min(d6, d7), min(d8, d9)))));
				if (d0 < 0.0) paint = max(paint, seg_markings(wp, vec2(0.0, -278.0), vec2(0.0, -46.0), 8.5, vec2(18.0, 22.0), vec2(221.0, 225.0), 25.0, 218.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d2, d3)), min(min(d4, d5), min(min(d6, d7), min(d8, d9)))));
				if (d1 < 0.0) paint = max(paint, seg_markings(wp, vec2(0.0, 46.0), vec2(0.0, 268.0), 8.5, vec2(7.0, 11.0), vec2(205.0, 209.0), 14.0, 202.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d3)), min(min(d4, d5), min(min(d6, d7), min(d8, d9)))));
				if (d2 < 0.0) paint = max(paint, seg_markings(wp, vec2(-44.0, -4.0), vec2(-280.0, -38.0), 8.0, vec2(9.0, 13.0), vec2(224.0, 228.0), 16.0, 221.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d4, d5), min(min(d6, d7), min(d8, d9)))));
				if (d3 < 0.0) paint = max(paint, seg_markings(wp, vec2(44.0, -4.0), vec2(280.0, -38.0), 8.0, vec2(9.0, 13.0), vec2(224.0, 228.0), 16.0, 221.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d5), min(min(d6, d7), min(d8, d9)))));
				if (d4 < 0.0) paint = max(paint, seg_markings(wp, vec2(-32.0, 32.0), vec2(-118.0, 116.0), 8.0, vec2(8.0, 12.0), vec2(92.0, 96.0), 15.0, 89.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d4), min(min(d6, d7), min(d8, d9)))));
				if (d5 < 0.0) paint = max(paint, seg_markings(wp, vec2(-118.0, 116.0), vec2(-118.0, 266.0), 8.0, vec2(14.0, 18.0), vec2(135.0, 139.0), 21.0, 132.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d4), min(min(d5, d7), min(d8, d9)))));
				if (d6 < 0.0) paint = max(paint, seg_markings(wp, vec2(32.0, 32.0), vec2(118.0, 116.0), 8.0, vec2(8.0, 12.0), vec2(92.0, 96.0), 15.0, 89.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d4), min(min(d5, d6), min(d8, d9)))));
				if (d7 < 0.0) paint = max(paint, seg_markings(wp, vec2(118.0, 116.0), vec2(118.0, 266.0), 8.0, vec2(14.0, 18.0), vec2(135.0, 139.0), 21.0, 132.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d4), min(min(d5, d6), min(d7, d9)))));
				if (d8 < 0.0) paint = max(paint, seg_markings(wp, vec2(-280.0, 108.0), vec2(-118.0, 108.0), 7.5, vec2(14.0, 18.0), vec2(134.0, 138.0), 21.0, 131.0, o, aa_iso));
				o = min(d_ring, min(min(d0, min(d1, d2)), min(min(d3, d4), min(min(d5, d6), min(d7, d8)))));
				if (d9 < 0.0) paint = max(paint, seg_markings(wp, vec2(118.0, 108.0), vec2(280.0, 108.0), 7.5, vec2(24.0, 28.0), vec2(144.0, 148.0), 31.0, 141.0, o, aa_iso));
			}

			// Slight road paint weathering so stripes sit naturally on asphalt
			vec3 c_line = vec3(0.96, 0.95, 0.92) * 0.78 + (grain - 0.5) * 0.025 * near;
			rd_col = mix(rd_col, c_line, paint);

			// Blend sidewalk -> road asphalt seamlessly across d_union == 0
			float road_mask = 1.0 - smoothstep(-aa_u, aa_u, d_union);
			vec3 full_road = mix(sw_col, rd_col, road_mask);
			float any_mask = max(sw_mask, road_mask) * road_zone;
			col = mix(col, full_road, any_mask);
			float road_r = mix(0.82, mix(mix(0.68, 0.84, grain), 0.78, paint), road_mask);
			float road_s = mix(0.22, mix(0.28, 0.16, paint), road_mask);
			rough = mix(rough, road_r, any_mask);
			spec = mix(spec, road_s, any_mask);
		}
	}

	// Darken wet edge right at the natural sandy/rocky shoreline
	if (sd > -3.5) {
		float wet = smoothstep(-3.5, 0.5, sd);
		col = mix(col, col * 0.72, wet * 0.55);
		rough = mix(rough, 0.35, wet * 0.5);
	}
	if (wp.x < 0.0 && wp.y < 0.0) {
		float shade = texture(grove_shade, wp / 300.0 + 1.0).r;
		col *= 1.0 - shade * vec3(0.50, 0.42, 0.45);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough;
	SPECULAR = spec;
}
