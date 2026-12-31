shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D coverage : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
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

// Repeating stone joints, analytically filtered at grazing angles. The
// shorter edges are staggered to avoid long lines through the whole plaza.
float seam(float distance_m, float width, float aa) {
	return (1.0-smoothstep(width-aa, width+aa, abs(distance_m)))*min(1.,width/max(aa,.001)*1.45);
}

vec3 paving(vec2 p, vec2 size, vec3 stone, float grain, float aa) {
	vec2 t = p/size;
	t.x += .5*mod(floor(t.y),2.);
	vec2 joints = (.5-abs(fract(t)-.5))*size;
	float dist = min(joints.x,joints.y);
	float piece = hash(floor(t));
	float joint = seam(dist,.012,aa);
	float lip = seam(dist,.028,aa);
	float tone = 1.+(piece-.5)*.092 + grain*.14;
	return stone*(tone-.34*joint+.09*(lip-joint));
}

vec3 plaza(vec2 p, float grain, float aa) {
	float radius = length(p);
	float a = atan(p.y,p.x)/ROAD_TAU;
	// A ring of cut sandstone around the fountain and a second along
	// the furniture circle, with narrow brass-colored edging.
	float ring = min(min(abs(radius-12.5),abs(radius-19.1)),abs(radius-31.65));
	float inset = 1.-smoothstep(.47-aa,.47+aa,ring);
	float trim = seam(abs(ring-.53),.045,aa);
	float row=floor(radius/.8);
	float count=8.*max(1.,floor((row+.5)*.46));
	vec2 t=vec2(a*count+mod(row,2.)*.5,radius/.8);
	vec2 joints=(.5-abs(fract(t)-.5))*vec2(radius*ROAD_TAU/count,.8);
	float block=hash(vec2(mod(floor(t.x),count),row));
	float d=min(joints.x,joints.y);
	float grout=seam(d,.012,aa);
	vec3 base=mix(vec3(.524,.459,.381),vec3(.609,.557,.471),block);
	base=mix(base,vec3(.392,.279,.208),inset);
	base=mix(base,vec3(.68,.51,.274),trim);
	return base*(1.+grain*.14-.31*grout+.083*(seam(d,.03,aa)-grout));
}

vec3 timber(vec2 p, float grain, float aa) {
	float row=floor(p.y/.265);
	vec2 t=vec2((p.x+hash(vec2(7.,row))*3.4)/3.4,p.y/.265);
	vec2 d=(.5-abs(fract(t)-.5))*vec2(3.4,.265);
	float split=seam(min(d.x,d.y),.008,aa);
	float fibers=vnoise(p*vec2(.9,32.));
	vec3 board=mix(vec3(.342,.193,.111),vec3(.523,.33,.188),hash(floor(t)));
	return board*(.96+.13*fibers+.1*grain-.53*split);
}

void fragment() {
	float sd=island_sdf(wp);
	float shore=-sd;
	vec2 uv=wp/map_span+.5;
	float cam_d=distance(CAMERA_POSITION_WORLD.xz,wp);
	float near=1.-smoothstep(28.,130.,cam_d);
	float px=clamp(.5*(length(dFdx(wp))+length(dFdy(wp))),.002,.48);
	// A 3.2 m tile holds blade strokes, fine stones and mineral grain.
	// A rotated second scale breaks up repetition at walking distance.
	vec4 fine=texture(detail_map,wp/3.2);
	vec4 secondary=texture(detail_map,mat2(vec2(.8,.6),vec2(-.6,.8))*wp/5.87);
	vec4 broad=texture(detail_map,wp/25.6);
	float grain=(fine.b-.5)+.56*(secondary.b-.5);
	float flecks=(fine.g-.45)+.65*(secondary.g-.45);
	float patchiness=(broad.a-.5)*.84+(secondary.a-.5)*.32;
	vec2 bend=vec2(broad.g-.45,broad.b-.5)*1.75+vec2(flecks,grain)*.45;
	vec3 weight=texture(coverage,uv+bend/map_span).rgb;
	vec3 paint_base=texture(atlas,uv).rgb;
	float soil=weight.r+weight.g;
	float cover=smoothstep(.07,.93,soil+grain*.22);
	float path=smoothstep(.04,.96,weight.g/max(soil,.001)+flecks*.26);
	float turf=cover*(1.-path);
	float rough=.87;
	float spec=.14;
	float pr=length(wp);
	vec3 col;
	if (pr<34.2) {
		col=plaza(wp,grain,px);
	} else if (wp.x>150. && wp.x<195. && wp.y>6. && wp.y<66.) {
		col=paving(wp,vec2(1.5),vec3(.092,.08,.145),grain,px);
	} else if (wp.x< -120. && wp.y>122. && paint_base.b>paint_base.r*1.25) {
		// Preserve the underwater bed and the pool's separate ripple surface.
		col=paint_base*.69;
		rough=.24;
		spec=.44;
	} else {
		vec3 base=vec3(.538,.495,.429);
		vec2 size=vec2(1.28,.78);
		if (wp.x>16. && wp.y< -38.) {
			// Warm midway, with darker inset bands along the tile modules.
			vec2 band=abs(fract((wp+2.)/8.)-.5)*8.;
			float border=1.-smoothstep(.19-px,.19+px,min(band.x,band.y));
			base=mix(vec3(.561,.448,.306),vec3(.431,.305,.206),border);
			size=vec2(1.,.5);
		} else if (wp.x< -120. && wp.y>110.) {
			base=vec3(.558,.527,.477);
			size=vec2(.92,.61);
		} else if (wp.x>120. && wp.y<100.) {
			base=vec3(.233,.209,.31);
		}
		col=paving(wp,size,base,grain,px);
		if (weight.b>.001) col=mix(col,timber(wp,grain,px),weight.b);
		if (cover>.001) {
			// The outer blade tips are warmer, with broken soil showing
			// through along worn trail shoulders.
			float forest=smoothstep(12.,39.,-wp.x)*smoothstep(40.,85.,-wp.y);
			vec3 grass=mix(vec3(.233,.386,.158),vec3(.185,.322,.144),forest);
			float blade=(fine.r-.46)+.65*(secondary.r-.46);
			grass+=vec3(.145,.16,.056)*patchiness+vec3(.20,.239,.078)*blade;
			grass+=vec3(.046,.035,.004)*(broad.r-.4);
			float border=1.-smoothstep(.0,.89,abs(weight.r-.5)*2.);
			grass=mix(grass,vec3(.307,.264,.131)+grain*.085,border*.69);
			vec3 clay=mix(vec3(.475,.342,.216),vec3(.617,.477,.295),clamp(.45+patchiness,.0,1.));
			if (wp.x< -15. && wp.y< -40.) clay=mix(clay,paint_base*.665,.37);
			clay+=vec3(.19,.17,.134)*flecks+vec3(.088)*grain;
			col=mix(col,mix(grass,clay*(1.-border*.12),path),cover);
			rough=mix(rough,.96,turf);
			spec=mix(spec,.08,turf);
		}
	}
	if (shore<17.) {
		float beach=max(smoothstep(30.,95.,wp.y),smoothstep(10.,85.,wp.y+wp.x*.6));
		float edge=shore+bend.x*.89+patchiness*.5;
		float damp=1.-smoothstep(.3,5.6,edge);
		vec3 sand=mix(vec3(.618,.508,.348),vec3(.365,.273,.173),damp);
		sand+=grain*.091+flecks*.095+patchiness*.084;
		vec3 rock=vec3(.314,.295,.264)+flecks*.22+grain*.128+patchiness*.155;
		vec3 bank=mix(rock,sand,beach);
		vec3 walk=paving(wp,vec2(1.42,.71),vec3(.44,.388,.322),grain,px);
		bank=mix(bank,walk,smoothstep(10.,10.5,edge));
		col=mix(bank,col,smoothstep(13.7,15.4,edge));
		rough=mix(rough,.43,damp);
		spec=mix(spec,.34,damp);
	}
	float road_zone = smoothstep(13.6, 14.3, shore);
	if (road_zone > 0.001) {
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
			float aa_iso = clamp(px, 0.005, 0.45);
			float aa_u = clamp(max(fwidth(d_union), aa_iso), 0.006, 0.45);

			// Staggered pavement, jointed edging and a recessed dark gutter.
			vec3 walk_col=paving(wp,vec2(1.20,.80),vec3(.48,.462,.43),grain,px);
			float curb=1.-smoothstep(.36-aa_u,.36+aa_u,d_union);
			float rim=seam(d_union-.34,.017,aa_u);
			float reveal=seam(d_union-.063,.028,aa_u);
			vec3 stone=vec3(.565,.542,.494)+grain*.085;
			vec3 sw_col=mix(walk_col,stone,curb);
			sw_col*=1.-.38*rim+.105*reveal;
			float sw_mask=1.-smoothstep(3.4-aa_u,3.4+aa_u,d_union);
			float gutter=smoothstep(-.26-aa_u,-.26+aa_u,d_union);
			vec3 asphalt=vec3(.083,.091,.106)*(1.+.38*patchiness);
			asphalt+=vec3(.067*grain+.037*flecks);
			vec3 shoulder=asphalt*.77+vec3(.035,.022,.01)*patchiness;
			// Dark shoulder right inside road edge (-0.56 .. 0.0)
			float in_shoulder = smoothstep(-0.56 - aa_u, -0.56 + aa_u, d_union);
			vec3 rd_col = mix(asphalt, shoulder, in_shoulder);
			rd_col=mix(rd_col,vec3(.121,.116,.112)+grain*.075,gutter);
			rd_col*=1.-.52*seam(d_union+.03,.065,aa_u);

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
			vec3 c_line = vec3(.616,.606,.56)+grain*.13;
			paint*=1.-.32*smoothstep(.19,.45,flecks+grain*.62)*near;
			rd_col = mix(rd_col, c_line, paint);

			// Blend sidewalk -> road asphalt seamlessly across d_union == 0
			float road_mask = 1.0 - smoothstep(-aa_u, aa_u, d_union);
			vec3 full_road = mix(sw_col, rd_col, road_mask);
			float any_mask = max(sw_mask, road_mask) * road_zone;
			col = mix(col, full_road, any_mask);
			float road_r = mix(0.82, mix(mix(0.68, 0.84, grain+.5), 0.78, paint), road_mask);
			float road_s = mix(0.22, mix(0.21, 0.13, paint), road_mask);
			rough = mix(rough, road_r, any_mask);
			spec = mix(spec, road_s, any_mask);
		}
	}

	if (wp.x < 0.0 && wp.y < 0.0) {
		float shade = texture(grove_shade, wp / 300.0 + 1.0).r;
		col *= 1.0 - shade * vec3(0.50, 0.42, 0.45);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough;
	SPECULAR = spec;
}
