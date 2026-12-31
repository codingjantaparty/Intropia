extends SceneTree
# Generates crisp ground.png (2048x2048) and radar.png (512x512) directly from Layout.
# Stage A visual pass: feathered district pads (no hard rectangles), continuous
# sand/rock shoreline with a smooth wet-sand fringe, promenade banding, radial
# plaza paving and zebra crossings at the four ring-road junctions.
const L=preload("res://island/layout.gd")
const SIZE=2048
const SPAN=L.MAP_SPAN

# House plots mirrored from island/builder.gd; the bool is the facing direction.
const HOUSES=[
	[Rect2(-264,-8,34,28),true],
	[Rect2(-216,-4,32,26),true],
	[Rect2(-170,0,32,26),true],
	[Rect2(-128,6,30,24),true],
	[Rect2(-264,48,34,28),false],
	[Rect2(-216,50,32,26),false],
	[Rect2(-170,52,32,26),false],
	[Rect2(-128,54,30,24),false],
]

static func slabs(col:Color,x:float,z:float,cell:float,strength:float)->Color:
	var cx=absf(fmod(x/cell+0.5,1.0)-0.5)
	var cz=absf(fmod(z/cell+0.5,1.0)-0.5)
	if maxf(cx,cz)>0.5-0.030:
		return col.darkened(strength)
	return col

# Signed distance to an axis-aligned box: negative inside.
static func box_sd(p:Vector2,c:Vector2,half:Vector2)->float:
	var q=Vector2(absf(p.x-c.x),absf(p.y-c.y))-half
	return Vector2(maxf(q.x,0.0),maxf(q.y,0.0)).length()+minf(maxf(q.x,q.y),0.0)

# Feathered pad weight: 1 well inside, fading to 0 over `feather` metres.
static func pad_w(p:Vector2,c:Vector2,half:Vector2,feather:float)->float:
	return clampf(-box_sd(p,c,half)/feather,0.0,1.0)

static func smin(a:float,b:float,k:float)->float:
	var h=clampf(0.5+0.5*(b-a)/k,0.0,1.0)
	return lerpf(b,a,h)-k*h*(1.0-h)

static func seg_sdf(p:Vector2,a:Vector2,b:Vector2,hw:float)->float:
	var ab=b-a
	var t=clampf((p-a).dot(ab)/ab.length_squared(),0.0,1.0)
	return p.distance_to(a+ab*t)-hw

static func ang_dist(a:float,b:float)->float:
	return absf(fposmod(a-b+PI,TAU)-PI)

static func seg_marking_alpha(p:Vector2,a:Vector2,b:Vector2,hw:float,z0:Vector2,z1:Vector2,dash_lo:float,dash_hi:float,d_other:float)->float:
	var ab=b-a
	var length=ab.length()
	var dir=ab/length
	var rel=p-a
	var along=rel.dot(dir)
	if along<-0.5 or along>length+0.5:return 0.0
	var across=absf(rel.dot(Vector2(-dir.y,dir.x)))
	if across>hw:return 0.0
	var aa=0.18
	var m=0.0
	var span_mask=1.0-smoothstep(hw-1.18-aa,hw-1.18+aa,across)
	if span_mask>0.001:
		var in_z0=smoothstep(z0.x-aa,z0.x+aa,along)*(1.0-smoothstep(z0.y-aa,z0.y+aa,along))
		var in_z1=smoothstep(z1.x-aa,z1.x+aa,along)*(1.0-smoothstep(z1.y-aa,z1.y+aa,along))
		var in_z=maxf(in_z0,in_z1)
		if in_z>0.001:
			var cell=absf(fposmod(across/1.24+0.5,1.0)-0.5)*1.24
			var stripe=1.0-smoothstep(0.31-aa,0.31+aa,cell)
			m=maxf(m,in_z*span_mask*stripe)
	if d_other>2.2:
		var line_c=1.0-smoothstep(0.24-aa,0.24+aa,across)
		var range_m=smoothstep(dash_lo-aa,dash_lo+aa,along)*(1.0-smoothstep(dash_hi-aa,dash_hi+aa,along))
		if line_c*range_m>0.001:
			var dcell=absf(fposmod((along-dash_lo)/8.2+0.5,1.0)-0.5)*8.2
			var dash=1.0-smoothstep(2.05-aa,2.05+aa,dcell)
			m=maxf(m,line_c*range_m*dash)
	return m

const ROAD_MARKS=[
	[Vector2(18,22),Vector2(221,225),25.0,218.0],
	[Vector2(7,11),Vector2(205,209),14.0,202.0],
	[Vector2(9,13),Vector2(224,228),16.0,221.0],
	[Vector2(9,13),Vector2(224,228),16.0,221.0],
	[Vector2(8,12),Vector2(92,96),15.0,89.0],
	[Vector2(14,18),Vector2(135,139),21.0,132.0],
	[Vector2(8,12),Vector2(92,96),15.0,89.0],
	[Vector2(14,18),Vector2(135,139),21.0,132.0],
	[Vector2(14,18),Vector2(134,138),21.0,131.0],
	[Vector2(24,28),Vector2(144,148),31.0,141.0],
]

func _init():
	var img=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	# The shader blends continuous coverages independently of the painted
	# colors. RGB = turf, earth, timber. The remainder is hardscape.
	var mask=Image.create(SIZE,SIZE,false,Image.FORMAT_RGB8)
	const GRASS=Color(1,0,0)
	const DIRT=Color(0,1,0)
	const WOOD=Color(0,0,1)
	const HARD=Color.BLACK
	var rad_src=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var c_grass_a=Color("6cb04f")
	var c_grass_b=Color("57933f")
	var c_grass_c=Color("7cbe5b")
	var c_park=Color("4d9140")
	var c_park_deep=Color("407d35")
	var c_sand=Color("eed7a3")
	var c_sand_wet=Color("c9ae80")
	var c_rock=Color("8c877f")
	var c_rock_light=Color("a29c92")
	var c_road=Color("353942")
	var c_shoulder=Color("292d35")
	var c_line=Color("f5f3ec")
	var c_curb=Color("ebe5d8")
	var c_walk=Color("d9cfbc")
	var c_walk_dark=Color("c3b8a2")
	var c_promenade=Color("d8ccb2")
	var c_plaza=Color("e5dac6")
	var c_plaza_ring=Color("c5b69d")
	var c_trail=Color("cbb38a")
	var c_amuse=Color("e7d6af")
	var c_amuse_b=Color("dfcaa1")
	var c_club_plaza=Color("3b3656")
	var c_club_floor=Color("1d1930")
	var c_pool_deck=Color("eae3d5")
	var c_pool_coping=Color("f7f3ea")
	var c_pool_bed=Color("1c9fd6")
	var park=preload("res://island/park_plan.gd").new()
	var c_deck_wood=Color("ba8754")
	var c_deck_dark=Color("99693d")
	var c_shop_plaza=Color("ded2bc")
	var c_lawn_plot=Color("72b053")
	var c_drive=Color("cfc9bd")

	var inv=SPAN/float(SIZE)
	for py in SIZE:
		var z=(py+0.5)*inv-SPAN*0.5
		for px in SIZE:
			var x=(px+0.5)*inv-SPAN*0.5
			var p=Vector2(x,z)
			var sd=L.island_sdf(p)
			if sd>1.8:
				img.set_pixel(px,py,Color(0.0,0.0,0.0,0.0))
				rad_src.set_pixel(px,py,Color(0.0,0.0,0.0,0.0))
				continue

			# --- 1. Base meadow with a feathered park boundary (no straight seams).
			var n1=sin(x*0.055)*cos(z*0.049)*0.5+0.5
			var n2=sin(x*0.017+1.7)*cos(z*0.021-0.6)*0.5+0.5
			var drift=sin((x*0.008+z*0.011)+2.1)*0.5+0.5
			var meadow=c_grass_a.lerp(c_grass_b,n1*0.6+n2*0.4)
			meadow=meadow.lerp(c_grass_c,drift*0.22)
			var park_line=Vector2(-40.0,-26.0)
			var park_edge=(x-park_line.x)*0.62+(z-park_line.y)*0.78
			var park_w=clampf(-park_edge/26.0,0.0,1.0)
			var park_col=c_park.lerp(c_park_deep,n1*0.5+n2*0.5).lerp(c_grass_c,drift*0.14)
			var col=meadow.lerp(park_col,park_w)
			var cover=GRASS

			# --- 2. District floors, blended with soft edges instead of hard rectangles.
			# Amusement park (NE)
			var w_am=pad_w(p,Vector2(154,-155),Vector2(108,95),3.0)
			if w_am>0.0:
				var diag=((int(floor((x+z)*0.085))+int(floor((x-z)*0.085)))%2)==0
				var am=c_amuse if diag else c_amuse_b
				var spine=minf(L.dist_to_segment(p,Vector2(64,-70),Vector2(100,-88)),
					L.dist_to_segment(p,Vector2(100,-88),Vector2(142,-96)))
				if spine<6.0:am=slabs(c_walk,x,z,2.4,0.09)
				elif spine<7.4:am=c_walk_dark
				col=col.lerp(am,w_am)
				cover=cover.lerp(HARD,w_am)
			# Residential lots (W)
			var w_ho=pad_w(p,Vector2(-182,44),Vector2(90,60),10.0)
			if w_ho>0.0:
				var lawn=c_lawn_plot.lerp(c_grass_a,0.24)
				for h in HOUSES:
					var hr:Rect2=h[0]
					var front:bool=h[1]
					var ctr=hr.get_center()
					var hw=hr.size.x-5.0
					var hd=hr.size.y-5.0
					if hr.grow(3.6).has_point(p):lawn=c_lawn_plot.lerp(c_grass_c,0.30)
					var ddx=ctr.x+(hw*0.26 if front else -hw*0.26)
					var ddz=ctr.y+((hd*0.5+4.6) if front else -(hd*0.5+4.6))
					if Rect2(ddx-3.4,ddz-3.9,6.8,7.8).has_point(p):lawn=slabs(c_drive,x,z,2.0,0.10)
					var pxo=ctr.x-(hw*0.14 if front else -hw*0.14)
					var pz0=ctr.y+((hd*0.5+1.4) if front else -(hd*0.5+1.4))
					var pz1=ctr.y+((hd*0.5+6.6) if front else -(hd*0.5+6.6))
					if absf(x-pxo)<1.2 and z>minf(pz0,pz1) and z<maxf(pz0,pz1):
						if int(floor((z-pz0)*1.1))%2==0:lawn=c_walk_dark
				col=col.lerp(lawn,w_ho)
				cover=cover.lerp(GRASS if lawn.g>lawn.r else HARD,w_ho)
			# Nightclub apron (E)
			var w_cl=pad_w(p,Vector2(199,35),Vector2(65,59),8.0)
			if w_cl>0.0:
				var cl=c_club_plaza
				if x>130 and x<152 and z>26 and z<46:cl=c_club_plaza.lerp(Color("5a3f86"),0.55)
				col=col.lerp(cl,w_cl)
				cover=cover.lerp(HARD,w_cl)
			# Nightclub interior floor (hard edge is correct here: it is a building)
			if x>150 and x<195 and z>6 and z<66:
				col=c_club_floor
				cover=HARD
			# Pool resort deck (SW)
			var w_po=pad_w(p,Vector2(-200,198),Vector2(72,72),10.0)
			if w_po>0.0:
				var deck=slabs(c_pool_deck,x,z,3.0,0.045)
				if (x<-246 and z>120 and z<210) or (x<-246 and z>226 and z<258):
					deck=c_lawn_plot.lerp(c_grass_c,0.2)
				col=col.lerp(deck,w_po)
				cover=cover.lerp(GRASS if deck.g>deck.r else HARD,w_po)
			# Shopping street (S-C)
			var w_sh=pad_w(p,Vector2(0,191),Vector2(110,77),9.0)
			if w_sh>0.0:
				var shp=slabs(c_shop_plaza,x,z,3.4,0.04)
				if absf(x)<15.0 or absf(z-158.0)<9.0 or absf(z-213.0)<7.5:
					shp=slabs(c_walk,x,z,2.2,0.08)
				col=col.lerp(shp,w_sh)
				cover=cover.lerp(HARD,w_sh)
			# Waterfront timber deck (SE)
			var w_dk=pad_w(p,Vector2(206,256),Vector2(72,30),5.0)
			if w_dk>0.0:
				var dk=c_deck_wood if int(floor(z*0.95))%2==0 else c_deck_dark
				col=col.lerp(dk,w_dk)
				cover=cover.lerp(WOOD,w_dk)

			# --- 3. Park trails.
			for tr in L.TRAILS:
				var dt=L.dist_to_segment(p,tr[0],tr[1])
				cover=cover.lerp(DIRT,1.-smoothstep(2.93,3.47,dt))
				if dt<3.2:
					col=c_trail
					if dt>2.7:col=c_trail.darkened(0.10)

			# --- 4. Swimming pool.
			var pd_sdf=L.pool_sdf(p)
			if pd_sdf<1.8:cover=HARD
			if pd_sdf<1.8 and pd_sdf>=0.0:
				col=c_pool_coping
			elif pd_sdf<0.0:
				var dt=clampf(-pd_sdf/14.0,0.0,1.0)
				col=Color("42d4f5").lerp(c_pool_bed,dt)
				if -pd_sdf<1.2:col=Color("7fe4f8")

			# Park paths, glades and unfilled basins use the same curved outlines
			# that govern tree placement. Leave the future water footprint bare.
			if x< -8. and z< -23.:
				var speck=sin(x*2.72+cos(z*1.13))*cos(z*2.99)
				var mottling=sin(x*.42+sin(z*.34)+3.*n2)*cos(z*.38+2.*sin(x*.12))
				var edge=.22*mottling+.075*speck
				var trail=park.trail_distance(p)
				for pad in park.CLEARINGS:
					if pad[0]!=park.PICNIC:trail=minf(trail,p.distance_to(pad[0])-pad[1])
				if park.in_bed(p):
					cover=DIRT
					col=Color("a88d69").lerp(Color("c3b28a"),.48+.26*n1+.17*mottling+.06*speck)
					for bridge in park.BRIDGES:
						var local=(p-bridge[0]).rotated(bridge[1])
						if absf(local.x)<bridge[2] and absf(local.y)<bridge[3]:col=c_deck_dark
				elif trail<.75:
					var path_col=Color("dfbb87").lerp(Color("ba935f"),.32+.2*mottling+.12*speck)
					path_col=path_col.darkened(.11*smoothstep(-.75,0.,trail))
					var glade=smoothstep(5.,12.,p.distance_to(park.PICNIC))
					var path_weight=glade*(1.-smoothstep(-.2,.25,trail+edge))
					col=col.lerp(path_col,path_weight)
					cover=cover.lerp(DIRT,path_weight)
				elif x< -18. and z< -54.:
					var leafy=Color("356f3b").lerp(Color("7ba744"),.45+.24*mottling+.24*n2+.052*speck)
					col=col.lerp(leafy,.68*smoothstep(0.,15.,minf(-x-18.,-z-54.)))

			# --- 6. Roads, curbs, lane markings, zebra crossings (union SDF, matching ground.gdshader).
			# ground.png keeps clean asphalt/curb/sidewalk with no baked white lines so
			# ground.gdshader renders infinitely sharp lines without ghost fringes;
			# radar_src adds anti-aliased lines for the 512x512 minimap.
			var pr=p.length()
			var r_mid=(L.RING_IN+L.RING_OUT)*0.5
			var r_hw=(L.RING_OUT-L.RING_IN)*0.5
			var d_ring=absf(pr-r_mid)-r_hw
			var d_segs=999.0
			var seg_ds=PackedFloat32Array()
			seg_ds.resize(L.ROADS.size())
			for ri in L.ROADS.size():
				var r=L.ROADS[ri]
				var dr=seg_sdf(p,r[0],r[1],r[2])
				seg_ds[ri]=dr
				if dr<d_segs:d_segs=dr
			var d_union=smin(d_ring,d_segs,1.5)
			var on_road=d_union<0.0
			var paint_alpha=0.0
			if d_union<3.4:
				var sw_c=c_curb if d_union<0.46 else slabs(c_walk,x,z,1.6,0.055)
				var rd_c=c_shoulder if d_union>-0.56 else c_road
				var aa_u=0.30
				var road_m=1.0-smoothstep(-aa_u,aa_u,d_union)
				col=sw_c.lerp(rd_c,road_m)
				if d_union<0.0:
					paint_alpha=smoothstep(-0.86-aa_u,-0.86+aa_u,d_union)*(1.0-smoothstep(-0.56-aa_u,-0.56+aa_u,d_union))
					if d_ring<0.0:
						var ring_c=1.0-smoothstep(0.16-aa_u,0.16+aa_u,absf(pr-r_mid))
						if ring_c>0.001:
							var ang=atan2(p.y,p.x)
							var mouth=false
							for ma in [-1.5707963,1.5707963,-3.0509349,-0.0906577,2.3561945,0.7853982]:
								if ang_dist(ang,ma)<0.255:
									mouth=true
									break
							if not mouth:
								var seg_ang=TAU/32.0
								var u=(ang+PI)/seg_ang
								var arc_d=absf(fposmod(u,1.0)-0.5)*seg_ang*r_mid
								var dash=1.0-smoothstep(2.05-aa_u,2.05+aa_u,arc_d)
								paint_alpha=maxf(paint_alpha,ring_c*dash)
					if d_segs<0.0:
						for ri in L.ROADS.size():
							if seg_ds[ri]>=0.0:continue
							var o=d_ring
							for rj in L.ROADS.size():
								if rj!=ri and seg_ds[rj]<o:o=seg_ds[rj]
							var r=L.ROADS[ri]
							var rm=ROAD_MARKS[ri]
							paint_alpha=maxf(paint_alpha,seg_marking_alpha(p,r[0],r[1],r[2],rm[0],rm[1],rm[2],rm[3],o))

			# --- 7. Spawn plaza rings and radial joints.
			if not on_road and pr<=L.PLAZA_R+2.0:
				cover=HARD
				var seg=atan2(p.y,p.x)
				var band=int(floor(pr/3.6))
				col=c_plaza if band%2==0 else c_plaza.lerp(Color("dbcfb8"),0.65)
				if pr>L.PLAZA_R-1.8:col=c_plaza_ring
				elif pr>18.0 and pr<20.2:col=c_plaza_ring
				elif pr>11.8 and pr<13.2:col=c_plaza_ring
				var joint=absf(fmod(seg+PI*4.0,TAU/24.0)-TAU/48.0)
				if joint<0.010 and pr>13.4:col=c_plaza_ring
				if pr<L.FOUNTAIN_R:col=c_pool_bed

			# --- 8. Continuous shoreline built from distance bands, not rectangles.
			# South and east coasts are sandy with a promenade; north and west are rocky.
			var shore=-sd
			if shore<22.0:
				var sand_w=clampf(maxf(
					smoothstep(30.0,95.0,z),
					smoothstep(10.0,85.0,z+x*0.6)),0.0,1.0)
				var rn=sin(x*0.09)*cos(z*0.11)+sin((x+z)*0.05)*0.5
				var rockc=c_rock.lerp(c_rock_light,clampf(rn*0.4+0.45,0.0,1.0))
				var beachc=c_sand
				if shore<4.4:
					# Wet fringe at the waterline, sand or rock depending on the coast.
					col=col.lerp(c_sand_wet,smoothstep(4.4,0.2,shore)*(0.55+0.40*sand_w))
					col=col.lerp(rockc.darkened(0.18),smoothstep(4.4,0.2,shore)*(1.0-sand_w)*0.70)
				elif shore<10.5:
					# Wide dry beach on the sunny coasts, exposed rock shelf on the others.
					var band=rockc.lerp(beachc,smoothstep(4.0,8.5,shore)*sand_w)
					band=band.lerp(beachc,sand_w*0.55)
					col=col.lerp(band,0.94)
					if sand_w>0.5:
						var grain=sin(x*0.9)*cos(z*0.85)*0.5+0.5
						col=col.lerp(c_sand.lerp(c_sand_wet,0.22),grain*0.30*sand_w)
				elif shore<14.0:
					# Promenade path: pale paving on the beaches, a stone path elsewhere.
					var pave=slabs(c_promenade,x,z,2.2,0.07).lerp(beachc,sand_w*0.30)
					var stone=slabs(c_promenade.darkened(0.22),x,z,1.8,0.10)
					col=pave.lerp(stone,1.0-sand_w)
				elif shore<16.5:
					# Narrow grass verge holding the promenade off the town lots.
					col=col.lerp(rockc.lerp(c_grass_b,0.75)*(1.0-sand_w)+c_grass_b*sand_w,0.55)

			mask.set_pixel(px,py,cover)
			img.set_pixel(px,py,Color(col.r,col.g,col.b,1.0))
			var rcol=col.lerp(c_line,paint_alpha) if shore>=14.0 else col
			rad_src.set_pixel(px,py,Color(rcol.r,rcol.g,rcol.b,1.0))

	mask.save_png("res://island/terrain_weights.png")
	img.save_png("res://island/ground.png")
	# Exact 2-step 4x4 box downsample so thin vertical/horizontal road lines never drop out.
	rad_src.resize(1024,1024,Image.INTERPOLATE_BILINEAR)
	rad_src.resize(512,512,Image.INTERPOLATE_BILINEAR)
	rad_src.save_png("res://island/radar.png")
	print("BAKED island/ground.png (2048x2048) and island/radar.png (512x512)")
	quit()
