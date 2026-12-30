extends Node3D
# Enhanced stylized 3D models for the 600 m x 600 m Ultimate Social Town island.
# Visual craft inspired by modern open-source low-poly packs (Quaternius / Kenney):
# multi-cluster foliage, ribbed curved palms, recessed multi-pane windows, striped
# awnings, pitched eaves & porches, truss coaster, faceted disco ball, yacht decks,
# arched bridge, and parabolic fountain jets — all batched via Kit MultiMesh draws.
const Kit=preload("res://kit.gd")
const L=preload("res://island/layout.gd")
const Map=preload("res://island/map.gd")

var game
var ferris_wheel:Node3D
var ferris_cabins=[]
var carousel_rot:Node3D
var swing_rot:Node3D
var disco_ball:Node3D
var dance_tiles=[]
var eq_bars=[]
var boat_node:Node3D
var coaster_train:Node3D
var coaster_pts=[]
var coaster_t=0.0
var fountain_jets=[]
var waterfall_sheets=[]
var anim_time=0.0
var plots=[]
var built_plots={}
var carousel_boost=0.0
var ferris_boost=0.0
var coaster_boost=0.0
var club_boost=0.0
var _collider_tag=""

func _solid_circle(k,x:float,z:float,r:float,top_y:float=1.0,tag_override=null):
	var wp=k.frame*Vector3(x,0.0,z)
	L.add_prop_circle(Vector2(wp.x,wp.z),r,top_y,_collider_tag if tag_override==null else tag_override)

func _solid_box(k,x:float,z:float,hw:float,hd:float,top_y:float=1.0,yaw:float=0.0,tag_override=null):
	var xf=k.frame*Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0.0,z))
	L.add_prop_box(xf,Vector2.ZERO,Vector2(hw,hd),top_y,_collider_tag if tag_override==null else tag_override)

func _solid_seg(k,p0:Vector3,p1:Vector3,half_thick:float,top_y:float=1.16,tag_override=null):
	var wp0=k.frame*p0
	var wp1=k.frame*p1
	L.add_prop_segment(Vector2(wp0.x,wp0.z),Vector2(wp1.x,wp1.z),half_thick,top_y,_collider_tag if tag_override==null else tag_override)

func _road_sdf(p:Vector2)->float:
	var r_mid=(L.RING_IN+L.RING_OUT)*0.5
	var r_hw=(L.RING_OUT-L.RING_IN)*0.5
	var d=absf(p.length()-r_mid)-r_hw
	for seg in L.ROADS:
		var ab:Vector2=seg[1]-seg[0]
		var t=clampf((p-seg[0]).dot(ab)/ab.length_squared(),0.0,1.0)
		d=minf(d,p.distance_to(seg[0]+ab*t)-float(seg[2]))
	return d

# --- Stage B: claimable home plots, ride interactions, nightclub interior ---------
# Returns the index of the flagged plot nearest to a world position, or -1.
func nearest_plot(pos:Vector3,max_dist=13.0)->int:
	var best=-1; var best_d=max_dist
	for i in plots.size():
		if plots[i].claimed:continue
		var d=Vector2(pos.x-plots[i].pos.x,pos.z-plots[i].pos.z).length()
		if d<best_d:best_d=d; best=i
	return best

# Four owner-selectable house styles cycled with E after a plot is claimed.
const HOUSE_STYLES=[
	{"name":"Coastal Villa","wall":"f5f1e8","roof":"394252","accent":"5c8ab5","two":true,"pitched":false,"tex":"stucco"},
	{"name":"Garden Cottage","wall":"e8efe6","roof":"4f7358","accent":"3f6e5b","two":false,"pitched":true,"tex":"siding"},
	{"name":"Sunset Bungalow","wall":"ebd9bf","roof":"6b4f3d","accent":"385a64","two":false,"pitched":false,"tex":"stucco"},
	{"name":"Brick Townhouse","wall":"c97b63","roof":"3b4252","accent":"e8b85e","two":true,"pitched":true,"tex":"brick"},
]

# Nearest claimed plot within reach, used to cycle its house style.
func nearest_owned_plot(pos:Vector3,max_dist=13.0)->int:
	var best=-1; var best_d=max_dist
	for i in plots.size():
		if not plots[i].claimed:continue
		var d=Vector2(pos.x-plots[i].pos.x,pos.z-plots[i].pos.z).length()
		if d<best_d:best_d=d; best=i
	return best

func _build_plot_house(i:int,style:int):
	var pl=plots[i]
	if built_plots.has(i) and is_instance_valid(built_plots[i]):
		built_plots[i].queue_free()
	L.clear_prop_tag("plot_sale_"+str(i))
	L.clear_prop_tag("plot_"+str(i))
	_collider_tag="plot_"+str(i)
	var st=HOUSE_STYLES[style%HOUSE_STYLES.size()]
	var kit=Kit.new(self)
	kit.node.name="ClaimedPlot"+str(i)
	build_house(kit,Rect2(pl.pos.x-14,pl.pos.z-10,28,20),st.wall,st.roof,st.accent,st.two,st.pitched,st.tex,true)
	_solid_box(kit,pl.pos.x,pl.pos.z,11.9,7.9,10.2 if st.two else 5.8)
	game.hangouts.begin_garden(i)
	_plot_garden(kit,pl)
	game.hangouts.plot_slot=-1
	kit.finish()
	for child in kit.node.get_children():
		if child is MultiMeshInstance3D:child.visibility_range_end=0.0
	built_plots[i]=kit.node
	_collider_tag=""
	if game and game.city and game.city.island_physics and game.city.island_physics.is_node_ready():
		game.city.island_physics.rebuild_prop_tag("plot_sale_"+str(i))
		game.city.island_physics.rebuild_prop_tag("plot_"+str(i))

# Garden furniture placed around a claimed plot so it reads as a lived-in home.
func _plot_garden(k,pl):
	var c=pl.pos
	k.put(c.x,0.10,c.z-9.4,25.0,0.16,4.6,"c9c3b5")            # driveway apron
	k.put(c.x-9.0,0.14,c.z-9.4,3.0,0.18,4.2,"b7b1a3")          # car pad
	cafe_table(k,c.x+9.6,c.z+10.2,0.6)
	bench(k,c.x-9.8,c.z+10.0,PI/2,"b98a5c","4b3b2c")
	litter_bin(k,c.x+12.4,c.z+2.0)
	flowerbed(k,c.x-6.0,c.z+8.2,4.0,2.0,"f78fb3","ffd452")
	for sx in [-12.0,12.0]:
		tree(k,c.x+sx,c.z+7.4,6.4,"4ea142","6b482d",0)
	lamp_post(k,c.x-13.0,c.z+2.0,false)

# Builds the starter house on a claimed plot and returns its world position.
func claim_plot(i:int,style:int=0)->Vector3:
	if i<0 or i>=plots.size() or plots[i].claimed:return Vector3.INF
	var pl=plots[i]
	pl.claimed=true
	pl.style=style
	_build_plot_house(i,style)
	if game and not game.driving and not game.clear_at(game.pos,0.34):
		var safe=Vector3(pl.pos.x,0.0,pl.pos.z+11.2)
		if game.clear_at(safe,0.34):game.pos=safe
	return pl.pos

# Cycles a claimed plot through the available house styles; returns its name.
func cycle_house_style(i:int)->String:
	if i<0 or i>=plots.size() or not plots[i].claimed:return ""
	plots[i].style=(int(plots[i].style)+1)%HOUSE_STYLES.size()
	_build_plot_house(i,plots[i].style)
	return HOUSE_STYLES[plots[i].style].name

# Interactive ride placed on the midway: returns a short status string.
func use_ride(which:String)->String:
	match which:
		"carousel":
			carousel_boost=6.0
			return "Carousel spins up • hold on"
		"ferris":
			ferris_boost=6.0
			return "Ferris wheel takes you around the bay"
		"coaster":
			coaster_boost=6.0
			return "Coaster train leaves in 3 seconds"
		"club":
			club_boost=6.0
			return "Club NOVA • dance floor is live"
	return ""

# Nearest ride key within reach of a world position, or "" when out of range.
func nearest_ride(pos:Vector3)->String:
	var best=""; var best_d=Map.RIDE_RANGE
	for key in Map.RIDES:
		var rp:Vector3=Map.RIDES[key]
		var d=Vector2(pos.x-rp.x,pos.z-rp.z).length()
		if d<best_d:best_d=d; best=key
	return best

# Island-side E interaction: claims a flagged plot or starts a ride. Runs before
# main.gd handles the same key, so a nearby plot/ride always wins over vehicles.
func _input(e):
	if not (e is InputEventKey) or not e.pressed or e.echo:return
	if e.keycode!=KEY_E or not game:return
	if game.paused or game.driving or game.city.body.down:return
	if game.solo_action or (game.social and (game.social.busy() or game.social.field.visible)):return
	var p=game.pos
	var plot=nearest_plot(p,Map.PLOT_RANGE)
	if plot>=0:
		claim_plot(plot)
		_notice("Home plot claimed • "+HOUSE_STYLES[0].name+" built • press E to restyle")
		get_viewport().set_input_as_handled()
		return
	# An owned plot swaps to the next house style on each press.
	var owned=nearest_owned_plot(p,Map.PLOT_RANGE)
	if owned>=0:
		var label=cycle_house_style(owned)
		_notice("House restyled • "+label)
		get_viewport().set_input_as_handled()
		return
	var ride=nearest_ride(p)
	if ride!="":
		_notice(use_ride(ride))
		get_viewport().set_input_as_handled()

func _notice(msg:String):
	if game.has_method("tell"):game.tell(msg)

func build(host):
	game=host
	name="SocialIsland"
	L.reset_props()
	game.hangouts.seats.clear()
	_collider_tag=""
	var rng=RandomNumberGenerator.new()
	rng.seed=2026
	var k_env=Kit.new(self); k_env.node.name="Landscape"
	var k_plaza=Kit.new(self); k_plaza.node.name="SpawnPlaza"
	var k_park=Kit.new(self); k_park.node.name="NaturePark"
	var k_amuse=Kit.new(self); k_amuse.node.name="AmusementPark"
	var k_house=Kit.new(self); k_house.node.name="HousingArea"
	var k_club=Kit.new(self); k_club.node.name="Nightclub"
	var k_pool=Kit.new(self); k_pool.node.name="PoolResort"
	var k_shop=Kit.new(self); k_shop.node.name="ShopsCafes"
	var k_relax=Kit.new(self); k_relax.node.name="RelaxZone"

	build_spawn_plaza(k_plaza)
	build_nature_park(k_park,rng)
	build_amusement_park(k_amuse,rng)
	build_housing(k_house,rng)
	build_nightclub(k_club,rng)
	build_pool_resort(k_pool,rng)
	build_shops(k_shop,rng)
	build_relax_zone(k_relax,rng)
	build_roads_and_coast(k_env,rng)
	build_walkway_detail(k_env,rng)
	game.hangouts.reserve_gardens(plots.size())

	for kit in [k_env,k_plaza,k_park,k_amuse,k_house,k_club,k_pool,k_shop,k_relax]:
		kit.finish()
		for child in kit.node.get_children():
			if child is MultiMeshInstance3D:
				child.visibility_range_end=0.0

# --- Procedural textures for crisp hero landmarks & realistic house facades ---
func disco_texture():
	var img=Image.create(64,32,false,Image.FORMAT_RGBA8)
	for y in 32:
		for x in 64:
			var tile_x=x/4; var tile_y=y/4
			var gap=(x%4==0) or (y%4==0)
			if gap:
				img.set_pixel(x,y,Color("1c1930"))
			else:
				var tone=0.72+float((tile_x*7+tile_y*13)%5)*0.07
				var tint=Color(tone*0.95,tone*0.92,1.0)
				if (tile_x+tile_y)%5==0:tint=Color(1.0,0.72,0.98)
				elif (tile_x+tile_y)%7==0:tint=Color(0.62,0.96,1.0)
				img.set_pixel(x,y,tint)
	return ImageTexture.create_from_image(img)

var _mat_cache={}

func make_textured_mat(base_hex:String,pattern:String)->StandardMaterial3D:
	var key=base_hex+"|"+pattern
	if _mat_cache.has(key):return _mat_cache[key]
	var base=Color(base_hex)
	var img=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var c=base
			if pattern=="siding":
				# Crisp horizontal lap siding clapboards with subtle shadow lips
				var band=y%8
				var shade=0.90 if band==0 else (1.06 if band==7 else lerpf(0.95,1.03,float(band)/7.0))
				var seam=((x+((y/8)*19))%32)==0
				c=Color(base.r*shade,base.g*shade,base.b*shade)
				if seam:c=c.darkened(0.08)
			elif pattern=="brick":
				var row=y/8
				var ox=(x+(row%2)*8)%16
				var oy=y%8
				if oy==0 or ox==0:
					c=Color("cdc6b8")
				else:
					var h=((x/16+row*7)%5)*0.03-0.06
					c=base.lightened(h) if h>0 else base.darkened(-h)
			elif pattern=="stucco":
				var n=sin(x*0.55)*cos(y*0.48)*0.5+sin((x+y)*0.9)*0.25
				var f=n*0.035
				c=base.lightened(f) if f>0 else base.darkened(-f)
			elif pattern=="shingle":
				var row=y/8
				var ox=(x+(row%2)*8)%16
				var oy=y%8
				var tone=0.90+float(((x/16)*5+row*11)%4)*0.045
				c=Color(base.r*tone,base.g*tone,base.b*tone)
				if oy==0:c=c.darkened(0.24)
				elif ox==0:c=c.darkened(0.14)
			elif pattern=="garage":
				var gy=y%16
				c=base.darkened(0.22) if gy==0 or x==0 or x==63 else (base.lightened(0.05) if gy>12 else base)
				if y>6 and y<16 and (x%16)>2 and (x%16)<14:
					c=Color("7cbce0")
			img.set_pixel(x,y,c)
	var tex=ImageTexture.create_from_image(img)
	var m=StandardMaterial3D.new()
	m.albedo_texture=tex
	m.roughness=0.84 if pattern!="garage" else 0.58
	m.uv1_triplanar=true
	m.uv1_world_triplanar=true
	m.uv1_scale=Vector3(0.28,0.28,0.28) if pattern!="garage" else Vector3(0.5,0.5,0.5)
	_mat_cache[key]=m
	return m

func textured_box(parent:Node3D,pos:Vector3,size:Vector3,hex:String,pattern:String,rx=0.0):
	var mi=MeshInstance3D.new()
	var bm=BoxMesh.new()
	bm.size=size
	bm.material=make_textured_mat(hex,pattern)
	mi.mesh=bm
	mi.position=pos
	mi.rotation.x=rx
	parent.add_child(mi)
	return mi

# --- Open-source-inspired stylized prop & nature helpers ---
func shade_hex(hex:String,f:float):
	var c=Color(hex)
	return (c.lightened(f) if f>0 else c.darkened(-f)).to_html(false)

func tree(k,x,z,h=7.2,col="3d8a37",trunk="6b482d",style=0):
	var r=h*0.085
	_solid_circle(k,x,z,maxf(0.28,h*0.055),h*0.7)
	if style==1:
		# Detailed 4-tier stylized evergreen pine with warm highlight tips
		k.bar(Vector3(x,0,z),Vector3(x,h*0.42,z),r*1.15,trunk,"round")
		k.put(x,h*0.36,z,h*0.58,h*0.30,h*0.58,shade_hex(col,-0.18),"cap")
		k.put(x,h*0.56,z,h*0.48,h*0.30,h*0.48,shade_hex(col,-0.06),"cap")
		k.put(x,h*0.76,z,h*0.36,h*0.28,h*0.36,col,"cap")
		k.put(x,h*0.94,z,h*0.24,h*0.26,h*0.24,shade_hex(col,0.14),"cap")
	elif style==2:
		# Sculpted cherry/blossom tree with forked limbs & 5-cluster layered crown
		k.bar(Vector3(x,0,z),Vector3(x+0.12,h*0.46,z-0.08),r*1.1,"59424f","round")
		k.bar(Vector3(x+0.08,h*0.34,z-0.05),Vector3(x-h*0.18,h*0.58,z+h*0.12),r*0.6,"59424f","round")
		k.bar(Vector3(x+0.08,h*0.36,z-0.05),Vector3(x+h*0.19,h*0.60,z-h*0.10),r*0.6,"59424f","round")
		k.put(x,h*0.70,z,h*0.46,h*0.36,h*0.46,col,"orb")
		k.put(x-h*0.20,h*0.62,z+h*0.13,h*0.34,h*0.26,h*0.34,shade_hex(col,-0.10),"orb")
		k.put(x+h*0.21,h*0.64,z-h*0.12,h*0.36,h*0.28,h*0.34,shade_hex(col,0.12),"orb")
		k.put(x+h*0.04,h*0.80,z+h*0.06,h*0.28,h*0.22,h*0.28,shade_hex(col,0.20),"orb")
		k.put(x-h*0.06,h*0.60,z-h*0.18,h*0.30,h*0.24,h*0.28,shade_hex(col,-0.06),"orb")
	else:
		# Quaternius-style broadleaf oak: root flare, forked branch, 5-cluster shaded canopy
		k.put(x,h*0.05,z,r*3.0,h*0.10,r*3.0,shade_hex(trunk,-0.12),"cap")
		k.bar(Vector3(x,0,z),Vector3(x+0.08,h*0.48,z),r*1.12,trunk,"round")
		k.bar(Vector3(x+0.04,h*0.34,z),Vector3(x-h*0.16,h*0.58,z+h*0.10),r*0.55,trunk,"round")
		k.bar(Vector3(x+0.04,h*0.36,z),Vector3(x+h*0.18,h*0.58,z-h*0.08),r*0.55,trunk,"round")
		k.put(x,h*0.72,z,h*0.48,h*0.40,h*0.48,col,"orb")
		k.put(x-h*0.20,h*0.63,z+h*0.11,h*0.35,h*0.28,h*0.33,shade_hex(col,-0.14),"orb")
		k.put(x+h*0.22,h*0.65,z-h*0.10,h*0.36,h*0.30,h*0.34,shade_hex(col,-0.05),"orb")
		k.put(x-h*0.06,h*0.63,z-h*0.19,h*0.30,h*0.26,h*0.30,shade_hex(col,-0.10),"orb")
		k.put(x+h*0.05,h*0.84,z+h*0.05,h*0.30,h*0.24,h*0.28,shade_hex(col,0.16),"orb")

func palm(k,x,z,h=8.8):
	# Curved segmented ribbed trunk + coconuts + 2-tier 10-frond lush tropical crown
	_solid_circle(k,x,z,0.26,h*0.85)
	var dir_a=x*0.37+z*0.19
	var bend=Vector3(cos(dir_a)*0.9,0,sin(dir_a)*0.9)
	var prev=Vector3(x,0,z)
	for s in range(1,7):
		var t=float(s)/6.0
		var next=Vector3(x,h*t,z)+bend*(t*t)
		var rad=lerpf(0.32,0.18,t)
		k.bar(prev,next,rad,"875e3c" if s%2 else "9a6f49","round")
		prev=next
	var top=prev
	# Cluster of coconuts tucked right beneath the fronds
	for c in 3:
		var ca=c*TAU/3.0
		k.put(top.x+cos(ca)*0.34,top.y-0.30,top.z+sin(ca)*0.34,0.42,0.38,0.42,"5c3c22","orb")
	# Lower drooping fronds (6)
	for i in 6:
		var a=i*TAU/6.0+x*0.1
		var mid=top+Vector3(cos(a)*2.2,0.22,sin(a)*2.2)
		var tip=mid+Vector3(cos(a)*1.9,-1.35,sin(a)*1.9)
		k.bar(top,mid,0.20,"3a8f40","box")
		k.bar(mid,tip,0.12,"4eb04c","box")
	# Upper bright arching fronds (4)
	for i in 4:
		var a=i*TAU/4.0+0.4+z*0.1
		var mid=top+Vector3(cos(a)*1.5,0.85,sin(a)*1.5)
		var tip=mid+Vector3(cos(a)*1.4,-0.35,sin(a)*1.4)
		k.bar(top,mid,0.18,"4eb04c","box")
		k.bar(mid,tip,0.11,"62c456","box")

func bush(k,x,z,s=1.1,col="438a39"):
	_solid_circle(k,x,z,s*0.58,s*0.74)
	k.put(x,s*0.36,z,s*1.25,s*0.76,s*1.12,col,"orb")
	k.put(x+s*0.38,s*0.26,z+s*0.24,s*0.78,s*0.56,s*0.74,shade_hex(col,-0.10),"orb")
	k.put(x-s*0.30,s*0.30,z-s*0.26,s*0.68,s*0.52,s*0.68,shade_hex(col,0.12),"orb")

func flowerbed(k,x,z,w,d,c1="f26e8a",c2="ffd159"):
	_solid_box(k,x,z,(w+0.5)*0.5,(d+0.5)*0.5,0.58)
	k.put(x,0.14,z,w+0.3,0.28,d+0.3,"a89f90")
	k.put(x,0.30,z,w+0.5,0.08,d+0.5,"cdc3b2")
	k.put(x,0.26,z,w-0.25,0.12,d-0.25,"3f7833")
	var nx=maxi(2,int(w/1.3))
	var nz=maxi(1,int(d/1.3))
	for ix in nx:
		for iz in nz:
			var fx=x-w*0.5+0.7+ix*(w-1.4)/maxf(1,nx-1) if nx>1 else x
			var fz=z-d*0.5+0.7+iz*(d-1.4)/maxf(1,nz-1) if nz>1 else z
			k.put(fx,0.37,fz,0.48,0.22,0.48,"4c943e","orb")
			k.put(fx,0.49,fz,0.28,0.18,0.28,c1 if (ix+iz)%2==0 else c2,"orb")

# Procedural trails can cross ponds and ride foundations. Move only
# obstructed trail furniture to the nearest clear patch on the same bank.
func trail_bench(k,p,yaw,wood="a86c3e",metal="2a323b"):
	for r in range(0,31):
		for i in (1 if r==0 else 16):
			var q=p+Vector2.RIGHT.rotated(i*TAU/16)*r
			if _road_sdf(q)<2. or L.island_sdf(q)>-3.5:continue
			var clear=true
			for x in [-1.,0.,1.]:
				for z in [0.,-.83]:
					var at=Vector3(q.x,0,q.y)+Vector3(x,0,z).rotated(Vector3.UP,yaw)
					if L.collision_normal(at,.49)!=Vector3.ZERO or L.water_depth(Vector2(at.x,at.z))>.02:
						clear=false
						break
				if not clear:break
			if clear:
				bench(k,q.x,q.y,yaw,wood,metal)
				return

func bench(k,x,z,yaw,wood="a86c3e",metal="2a323b"):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0,z))
	_solid_box(k,0.0,0.0,1.20,0.29,0.90)
	for slot in [-.61,0.,.61]:game.hangouts.add("Bench",k.frame,Vector3(slot,.47,-.045))
	for s in [-0.98,0.98]:
		k.put(s,0.22,0,0.12,0.44,0.56,metal)
		k.put(s,0.54,-0.02,0.12,0.08,0.54,metal) # armrest
		k.put(s,0.68,0.26,0.09,0.56,0.09,metal)
	for j in 3:
		k.put(0,0.44,-0.16+j*0.16,2.40,0.06,0.13,wood if j%2==0 else shade_hex(wood,0.08))
	for j in 2:
		k.put(0,0.66+j*0.17,0.25,2.40,0.13,0.065,wood)
	k.frame=Transform3D.IDENTITY

func umbrella(k,x,z,c1="f26e63",c2="fff6e6"):
	_solid_circle(k,x,z,0.36,0.20)
	k.put(x,0.08,z,0.75,0.16,0.75,"595550","round")
	k.put(x,1.35,z,0.09,2.7,0.09,"d8cfc0","round")
	k.put(x,2.48,z,4.0,0.45,4.0,c1,"cap")
	k.put(x,2.60,z,2.9,0.46,2.9,c2,"cap")
	k.put(x,2.72,z,1.8,0.42,1.8,c1,"cap")
	k.put(x,2.96,z,0.28,0.28,0.28,"f2d16b","orb")

func lounger(k,x,z,yaw,col="fff6ea"):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0,z))
	_solid_box(k,0.0,0.0,0.43,1.04,0.80)
	game.hangouts.add("Lounger",k.frame,Vector3(0,.41,-.29),PI)
	for lx in [-0.34,0.34]:
		for lz in [-0.82,0.82]:
			k.put(lx,0.14,lz,0.08,0.28,0.08,"8a6342")
	k.put(0,0.28,0,0.86,0.10,2.08,"bd9465")
	k.put(0,0.36,0.18,0.76,0.10,1.42,col)
	k.put(0,0.58,-0.74,0.76,0.10,0.64,col,"box",0.58,0,0)
	k.put(0,0.72,-0.88,0.58,0.14,0.24,"4ab8e0","orb") # cozy headrest pillow
	k.frame=Transform3D.IDENTITY

func lamp_post(k,x,z,real_light=false):
	# Ornate classic coastal lamp with fluted base, collar & glass cage lantern
	_solid_circle(k,x,z,0.26,5.6)
	k.put(x,0.20,z,0.52,0.40,0.52,"2a3038","round")
	k.put(x,0.48,z,0.34,0.20,0.34,"363e48","cap")
	k.put(x,2.55,z,0.16,4.4,0.16,"2e353f","round")
	k.put(x,4.70,z,0.44,0.12,0.44,"2a3038","round")
	k.put(x,5.02,z,0.52,0.54,0.52,"ffe8ad","lamp")
	for cs in [-0.26,0.26]:
		k.put(x+cs,5.02,z,0.05,0.58,0.05,"242930")
	k.put(x,5.38,z,0.78,0.22,0.78,"242930","cap")
	k.put(x,5.56,z,0.18,0.22,0.18,"d8b46d","orb")
	if real_light and game.cycle:
		game.cycle.add_lamp(self,Vector3(x,4.90,z))

# Ride entrance: ticket gate, turnstile and lit marquee, with a short queue rail.
func ride_gate(k,x,z,yaw,label,c1="e64b4b",c2="ffd154"):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0,z))
	k.put(0,0.09,0,5.2,0.18,4.2,"d6cdbd")                     # gate apron
	for sx in [-2.4,2.4]:                                      # gate pillars
		_solid_box(k,sx,0.0,0.20,0.20,3.5)
		k.put(sx,1.65,0,0.36,3.3,0.36,c1)
		k.put(sx,3.36,0,0.52,0.24,0.52,c2,"lit")
	k.put(0,3.05,0,4.9,0.55,0.5,c1)                            # marquee beam
	k.put(0,3.05,0.28,4.1,0.34,0.10,c2,"lit")
	k.sign_at(0,3.05,0.36,label,0.60,"fff3cf")
	# Turnstile arms at the entry line.
	for i in 3:
		k.bar(Vector3(0,1.02,0),Vector3(0,1.02,0).rotated(Vector3.UP,i*TAU/3.0)*1.0+Vector3(0,1.02,0),0.075,"9aa4b2")
	_solid_circle(k,0.0,0.0,0.18,1.47)
	k.put(0,1.02,0,0.30,0.90,0.30,"5c646f","round")
	# Serpentine queue: paired posts joined by rope on the approach side.
	for q in 5:
		var qz=1.9+q*1.5
		for sx2 in [-1.9,1.9]:
			_solid_circle(k,sx2,qz,0.10,1.38)
			k.put(sx2,0.62,qz,0.14,1.24,0.14,"e2d8c6","round")
			k.put(sx2,1.30,qz,0.26,0.16,0.26,c2,"lit")
		k.bar(Vector3(-1.9,1.14,qz),Vector3(1.9,1.14,qz),0.045,"c2479e" if q%2==0 else "48c6f0")
	k.frame=Transform3D.IDENTITY

# Warm lit bollard used to line promenades and decks after dark.
func lit_bollard(k,x,z,col="ffe7a8"):
	_solid_circle(k,x,z,0.18,0.98)
	k.put(x,0.34,z,0.30,0.68,0.30,"3a4048","round")
	k.put(x,0.72,z,0.40,0.16,0.40,"2e343c","round")
	k.put(x,0.86,z,0.30,0.24,0.30,col,"lit")

func rock(k,x,z,s=2.0,col="7f7e78"):
	_solid_circle(k,x,z,s*0.66,s*0.66)
	_solid_circle(k,x+s*0.48,z-s*0.32,s*0.44,s*0.45)
	_solid_circle(k,x-s*0.42,z+s*0.30,s*0.37,s*0.36)
	k.put(x,s*0.30,z,s*1.55,s*0.72,s*1.28,col,"orb")
	k.put(x+s*0.48,s*0.20,z-s*0.32,s*0.95,s*0.50,s*0.92,shade_hex(col,-0.10),"orb")
	k.put(x-s*0.42,s*0.16,z+s*0.30,s*0.80,s*0.40,s*0.78,shade_hex(col,0.08),"orb")

func picnic_table(k,x,z,yaw=0.0):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0,z))
	_solid_box(k,0.0,0.0,1.15,0.97,0.78)
	for j in 3:
		k.put(0,0.74,-0.32+j*0.32,2.30,0.08,0.28,"b87b48" if j%2==0 else "a86e3e")
	for s in [-0.80,0.80]:
		for slot in [-.58,0.,.58]:game.hangouts.add("Picnic bench",k.frame,Vector3(slot,.4575,s),PI if s<0 else 0.)
		k.put(0,0.42,s,2.30,0.075,0.34,"9e6739")
		k.put(-0.88,0.37,s*0.48,0.12,0.74,0.12,"633f22")
		k.put(0.88,0.37,s*0.48,0.12,0.74,0.12,"633f22")
		k.bar(Vector3(-0.88,0.35,-s*0.8),Vector3(-0.88,0.35,s*0.8),0.09,"633f22")
		k.bar(Vector3(0.88,0.35,-s*0.8),Vector3(0.88,0.35,s*0.8),0.09,"633f22")
	k.frame=Transform3D.IDENTITY

# Crisp multi-pane framed window in local k.frame (facing +Z)
func window_unit(k,x,y,z,w,h,frame_col="f5f2eb",glass_col="8ecde8",shutters="",kind="window"):
	k.put(x,y,z,w,h,0.18,glass_col,kind)
	# Outer frame rails
	k.put(x,y+h*0.5,z+0.08,w+0.26,0.16,0.24,frame_col)
	k.put(x,y-h*0.52,z+0.14,w+0.38,0.18,0.36,frame_col) # projecting sill
	for sx in [-w*0.5,0.0,w*0.5]:
		k.put(x+sx,y,z+0.08,0.13,h+0.12,0.22,frame_col)
	k.put(x,y,z+0.08,w+0.10,0.10,0.22,frame_col)
	if not shutters.is_empty():
		for sx in [-1,1]:
			k.put(x+sx*(w*0.5+0.32),y,z+0.09,0.44,h+0.06,0.12,shutters)

# Striped scalloped canvas awning in local k.frame (facing +Z)
func striped_awning(k,x,y,z,w,d,c1,c2="f7f3ea",stripes=6):
	var sw=w/float(stripes)
	for i in stripes:
		var sx=x-w*0.5+sw*(i+0.5)
		k.put(sx,y,z+d*0.5,sw-0.02,0.14,d,c1 if i%2==0 else c2,"box",0.28,0,0)
		k.put(sx,y-d*0.24,z+d,sw-0.02,0.36,0.12,c1 if i%2==0 else c2)

func litter_bin(k,x,z,col="3f4a44"):
	_solid_circle(k,x,z,0.36,1.20)
	k.put(x,0.55,z,0.62,1.1,0.62,col,"round")
	k.put(x,1.14,z,0.72,0.12,0.72,"2a323b","round")
	k.put(x,1.02,z,0.36,0.10,0.36,"8fa39a","round")

func cafe_table(k,x,z,yaw=0.0,col="f5efe4",leg="4a4640",seat="c9c1b1"):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0,z))
	_solid_circle(k,0.0,0.0,0.75,0.79)
	k.put(0,0.74,0,1.5,0.09,1.5,col,"round")
	k.put(0,0.38,0,0.14,0.72,0.14,leg,"round")
	k.put(0,0.06,0,0.86,0.12,0.86,leg,"round")
	for i in 3:
		var a=float(i)*TAU/3.0+0.4
		var cx=cos(a)*1.32; var cz=sin(a)*1.32
		var cyaw=atan2(-cos(a),-sin(a))
		_solid_box(k,cx,cz,0.31,0.32,1.01,cyaw)
		game.hangouts.add("Chair",k.frame,Vector3(cx,.50,cz),cyaw+PI)
		k.put(cx,0.44,cz,0.62,0.12,0.62,seat,"box",0.0,cyaw,0.0)
		k.put(cx+cos(a)*0.27,0.72,cz+sin(a)*0.27,0.60,0.58,0.09,seat,"box",0.0,cyaw,0.0)
		for lx in [-0.22,0.22]:
			for lz in [-0.22,0.22]:
				k.put(cx+lx,0.20,cz+lz,0.07,0.40,0.07,leg)
	k.frame=Transform3D.IDENTITY

# Sagging catenary of warm bulbs between two posts: cheap, reads great at night.
func string_lights(k,a:Vector3,b:Vector3,h=4.3,col="2e353f",bulb="ffe7a8"):
	_solid_circle(k,a.x,a.z,0.15,h+0.2)
	_solid_circle(k,b.x,b.z,0.15,h+0.2)
	k.put(a.x,0.20,a.z,0.30,0.40,0.30,col,"round")
	k.put(a.x,h*0.5,a.z,0.15,h,0.15,col,"round")
	k.put(a.x,h+0.10,a.z,0.26,0.20,0.26,col,"round")
	k.put(b.x,0.20,b.z,0.30,0.40,0.30,col,"round")
	k.put(b.x,h*0.5,b.z,0.15,h,0.15,col,"round")
	k.put(b.x,h+0.10,b.z,0.26,0.20,0.26,col,"round")
	var n=7
	for i in n:
		var t0=float(i)/n; var t1=float(i+1)/n
		var p0=a.lerp(b,t0)+Vector3(0,h-0.75*sin(t0*PI),0)
		var p1=a.lerp(b,t1)+Vector3(0,h-0.75*sin(t1*PI),0)
		k.bar(p0,p1,0.030,col)
		if i<n-1:
			k.put(p0.x,p0.y-0.17,p0.z,0.20,0.20,0.20,bulb,"lamp")

func planter_pot(k,x,z,col="c96e4b"):
	_solid_circle(k,x,z,0.46,1.34)
	k.put(x,0.32,z,0.82,0.64,0.82,col,"cap")
	k.put(x,0.68,z,0.92,0.14,0.92,shade_hex(col,-0.12),"round")
	k.put(x,0.98,z,0.82,0.72,0.82,"42913a","orb")

# --- 1. Central Spawn Plaza ---
func build_spawn_plaza(k):
	# Grand octagonal molded stone fountain with glowing inner LED ring
	k.put(0,0.22,0,15.8,0.44,15.8,"cfc6b6","round")
	k.put(0,0.58,0,14.8,0.42,14.8,"e6dfd2","round")
	k.put(0,0.76,0,13.4,0.28,13.4,"3bc2ed","round")
	k.put(0,0.84,0,11.0,0.08,11.0,"6de6ff","round") # subtle glowing rim under water
	k.put(0,1.75,0,3.9,2.4,3.9,"e6dfd2","round")
	k.put(0,2.15,0,4.5,0.28,4.5,"cfc6b6","round")
	k.put(0,2.95,0,7.2,0.48,7.2,"e6dfd2","round")
	k.put(0,3.18,0,6.1,0.20,6.1,"5cd6ff","round")
	k.put(0,4.55,0,2.0,2.8,2.0,"e6dfd2","round")
	k.put(0,5.85,0,3.8,0.44,3.8,"cfc6b6","round")
	k.put(0,6.15,0,2.8,0.22,2.8,"5cd6ff","round")
	k.put(0,6.85,0,1.0,1.2,1.0,"82eaff","lamp")

	# Parabolic multi-segment animated water jet arcs!
	for i in 8:
		var a=i*TAU/8.0
		var jet_root=Node3D.new()
		add_child(jet_root)
		var jm=StandardMaterial3D.new()
		jm.albedo_color=Color(0.65,0.95,1.0,0.78)
		jm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		jm.emission_enabled=true; jm.emission=Color("85ecff"); jm.emission_energy_multiplier=0.55
		for s in 5:
			var t=float(s)/4.0
			var rr=lerpf(1.4,5.4,t)
			var yy=3.25+sin(t*PI)*2.0-t*2.1
			var seg=MeshInstance3D.new()
			var sm=SphereMesh.new(); sm.radius=lerpf(0.18,0.28,t); sm.height=sm.radius*2.0
			sm.material=jm; seg.mesh=sm
			seg.position=Vector3(cos(a)*rr,yy,sin(a)*rr)
			seg.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			jet_root.add_child(seg)
		fountain_jets.append(jet_root)

	# 8 radial benches, ornate lampposts, flowerbeds & sculpted multi-cluster trees
	for i in 8:
		var a=i*TAU/8.0+PI/8.0
		bench(k,cos(a)*15.5,sin(a)*15.5,atan2(-cos(a),-sin(a)))
		lamp_post(k,cos(a)*24.0,sin(a)*24.0,i%2==0)
		var fa=i*TAU/8.0
		if i%2==1:
			flowerbed(k,cos(fa)*22.5,sin(fa)*22.5,4.4,2.8,"fa7fa0","ffdd66")
			tree(k,cos(fa)*28.5,sin(fa)*28.5,6.8,"4ea142" if i==1 else "42943e","6b482d",0)

	# Social furniture ring: cafe tables on the eight diagonals plus bins between them.
	for i in 8:
		var a=i*TAU/8.0+PI/8.0+0.28
		cafe_table(k,cos(a)*19.4,sin(a)*19.4,atan2(-cos(a),-sin(a)))
	for i in 4:
		var a=i*TAU/4.0+PI/4.0
		litter_bin(k,cos(a)*26.6,sin(a)*26.6)
	# Two catenary light runs cross the plaza inside the ring road curb (r ~= 30.8 m).
	string_lights(k,Vector3(-21.8,0,-21.8),Vector3(21.8,0,21.8))
	string_lights(k,Vector3(21.8,0,-21.8),Vector3(-21.8,0,21.8))
	# Low information kiosk facing the south avenue.
	k.frame=Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,29.0))
	_solid_box(k,0.0,0.0,2.6,1.3,2.87)
	k.put(0,0.16,0,5.2,0.32,2.6,"b8b2a4")
	k.put(0,1.35,0,4.4,2.4,1.8,"e8e2d4")
	k.put(0,2.72,0,5.0,0.30,2.4,"c05a4a")
	k.put(0,1.75,0.94,3.4,1.1,0.12,"5f9fc4")
	k.put(0,2.15,0.96,3.6,0.34,0.14,"f2e6c9")
	k.frame=Transform3D.IDENTITY

# --- 2. NW Nature Park ---
func build_nature_park(k,rng):
	# Terraced rocky waterfall cliff with moss caps
	k.put(-258,7.2,-256,36.0,14.5,32.0,"6e6a62","orb")
	k.put(-242,4.6,-242,22.0,9.4,20.0,"7f7c73","orb")
	k.put(-268,10.0,-248,20.0,20.0,20.0,"625f58","orb")
	k.put(-254,14.2,-254,24.0,3.2,22.0,"498c3a","orb")
	k.put(-244,9.2,-244,14.0,2.2,14.0,"4f9440","orb")
	for i in 3:
		var wf=MeshInstance3D.new()
		var pm=BoxMesh.new(); pm.size=Vector3(3.4,12.0,0.7)
		var wm=StandardMaterial3D.new()
		wm.albedo_color=Color(0.58,0.90,1.0,0.85)
		wm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.emission_enabled=true; wm.emission=Color("72d9ff"); wm.emission_energy_multiplier=0.55
		pm.material=wm; wf.mesh=pm
		wf.position=Vector3(-242+i*3.0,5.2,-240-i*2.0)
		wf.rotation.y=0.72
		wf.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wf)
		waterfall_sheets.append(wf)
	# Foaming plunge mist & riverside boulders
	for i in 9:
		var a=i*TAU/9.0
		rock(k,-233+cos(a)*14.0,-233+sin(a)*12.0,rng.randf_range(1.6,3.2))
	# Decorative lily pads floating gently on the irregular lake
	for pt in [Vector2(-108,-160),Vector2(-128,-172),Vector2(-148,-148),Vector2(-98,-142),Vector2(-120,-156)]:
		k.put(pt.x,0.06,pt.y,2.2,0.06,2.2,"4fa64a","round")
		k.put(pt.x+0.3,0.12,pt.y,0.45,0.22,0.45,"f79ec0","orb")

	# Real arched wooden bridge with stone abutments & curved handrails
	k.frame=Transform3D(Basis(Vector3.UP,L.BRIDGE_ANGLE),Vector3(L.BRIDGE_CENTER.x,0,L.BRIDGE_CENTER.y))
	for sx in [-9.2,9.2]:
		k.put(sx,0.45,0,2.2,1.1,7.6,"969084")
	for i in range(-9,10):
		var t=float(i)/9.0
		var ay=0.55+(1.0-t*t)*0.95
		k.put(i*0.98,ay,0,0.92,0.18,6.8,"b88454" if i%2 else "9c6d42")
		if abs(i)%3==0:
			for sz in [-3.1,3.1]:
				k.put(i*0.98,ay+0.68,sz,0.22,1.35,0.22,"5c3c22")
	for sz in [-3.1,3.1]:
		for i in range(-9,9):
			var t0=float(i)/9.0; var t1=float(i+1)/9.0
			var y0=1.22+(1.0-t0*t0)*0.95; var y1=1.22+(1.0-t1*t1)*0.95
			k.bar(Vector3(i*0.98,y0,sz),Vector3((i+1)*0.98,y1,sz),0.10,"6e4a2b")
	k.frame=Transform3D.IDENTITY

	# Detailed Octagonal Wooden Gazebo with steps, knee braces, shingled roof & finial
	var gx=-68.0; var gz=-128.0
	k.put(gx,0.18,gz,14.2,0.36,14.2,"a67a50","round")
	k.put(gx,0.46,gz,12.8,0.42,12.8,"ba8e60","round")
	for i in 8:
		var a=i*TAU/8.0
		var px=gx+cos(a)*5.5; var pz=gz+sin(a)*5.5
		_solid_circle(k,px,pz,0.18,4.6)
		k.put(px,2.5,pz,0.36,4.2,0.36,"664024","round")
		# Decorative diagonal knee braces
		k.bar(Vector3(px,3.6,pz),Vector3(gx+cos(a)*4.1,4.55,gz+sin(a)*4.1),0.14,"7a4f2c")
		if i%2==0:
			var a2=(i+1)*TAU/8.0
			k.bar(Vector3(px,1.25,pz),Vector3(gx+cos(a2)*5.5,1.25,gz+sin(a2)*5.5),0.12,"7a4f2c")
	k.put(gx,4.65,gz,13.8,0.46,13.8,"754528","round")
	k.put(gx,5.85,gz,14.8,2.2,14.8,"a85832","cap")
	k.put(gx,7.15,gz,8.8,1.6,8.8,"b8683e","cap")
	k.put(gx,8.35,gz,0.75,0.95,0.75,"d8b46d","orb")
	k.put(gx,4.15,gz,0.85,0.55,0.85,"ffe4a0","lamp")
	for i in 4:
		var a=i*TAU/4.0
		bench(k,gx+cos(a)*3.4,gz+sin(a)*3.4,atan2(-cos(a),-sin(a)),"a86d3f","543822")

	# Park seating & flowers
	bench(k,-112,-130,0.0)
	bench(k,-146,-126,0.4)
	bench(k,-178,-160,1.2)
	bench(k,-92,-196,2.8)
	bench(k,-150,-214,3.1)
	picnic_table(k,-60,-188,0.2)
	picnic_table(k,-196,-94,-0.3)
	picnic_table(k,-232,-112,0.4)
	# Romantic two-seat spots and tucked-away benches along the quieter trails.
	for pt in [Vector2(-96,-124),Vector2(-132,-138),Vector2(-166,-142),Vector2(-200,-186),Vector2(-124,-206)]:
		bench(k,pt.x,pt.y,0.7,"a86d3f","543822")
	for pt2 in [Vector2(-232,-232),Vector2(-170,-152),Vector2(-88,-160)]:
		litter_bin(k,pt2.x,pt2.y,"4b5a44")
	# Traceable stepping path from the gazebo to the waterfall overlook.
	for i in 8:
		var t=float(i)/7.0
		var sx=lerpf(-70.0,-228.0,t); var sz=lerpf(-146.0,-226.0,t)
		k.put(sx,0.10,sz,2.6,0.16,2.2,"cbb38a","round")
	flowerbed(k,-68,-112,5.0,2.4,"f78fb3","ffdd66")
	flowerbed(k,-126,-116,4.2,2.2,"70e0a8","ffdd66")

	# Lush multi-cluster forest across NW Nature Park
	var placed=0
	for _try in 420:
		if placed>=92:break
		var tx=rng.randf_range(-276.0,-22.0)
		var tz=rng.randf_range(-272.0,-46.0)
		var p=Vector2(tx,tz)
		if L.island_sdf(p)>-10.0:continue
		if L.in_lake(p) or p.distance_to(L.BRIDGE_CENTER)<14.0:continue
		if p.distance_to(Vector2(gx,gz))<13.0 or p.distance_to(Vector2(-252,-250))<26.0:continue
		if p.distance_to(Vector2(-60,-188))<6.0 or p.distance_to(Vector2(-196,-94))<6.0:continue
		var near_road=false
		for r in L.ROADS:
			if L.dist_to_segment(p,r[0],r[1])<r[2]+6.5:near_road=true; break
		if near_road:continue
		var near_trail=false
		for tr in L.TRAILS:
			if L.dist_to_segment(p,tr[0],tr[1])<5.2:near_trail=true; break
		if near_trail:continue
		var style=0 if placed%3!=0 else 1
		var gcol=["3c8734","4a9c3d","2f7530","62a842","f2a3be" if placed%14==0 else "429139"][placed%5]
		if placed%14==0:style=2
		tree(k,tx,tz,rng.randf_range(7.0,12.8),gcol,"694a2e",style)
		if placed%2==0:bush(k,tx+rng.randf_range(-3.0,3.0),tz+rng.randf_range(-3.0,3.0),rng.randf_range(0.95,1.55))
		if placed%6==0:rock(k,tx+rng.randf_range(-4.0,4.0),tz+rng.randf_range(-4.0,4.0),rng.randf_range(0.9,1.8))
		placed+=1

# --- 3. NE Amusement Park ---
func build_amusement_park(k,rng):
	# Grand entrance arch with towers & striped bunting
	k.frame=Transform3D(Basis(Vector3.UP,0.65),Vector3(60,0,-66))
	for sx in [-6.2,6.2]:
		_solid_box(k,sx,0.0,0.9,0.9,9.7)
		k.put(sx,4.4,0,1.2,8.8,1.2,"e64c4c")
		k.put(sx,0.6,0,1.8,1.2,1.8,"f5efe2")
		k.put(sx,9.0,0,1.8,1.4,1.8,"ffd154","cap")
	k.put(0,8.2,0,13.6,2.0,1.1,"264682")
	k.put(0,7.1,0,13.2,0.24,1.25,"ffd154","lit")
	k.sign_at(0,8.2,0.62,"AMUSEMENT PARK",0.72,"ffe48a")
	k.sign_at(0,8.2,-0.62,"AMUSEMENT PARK",0.72,"ffe48a",PI)
	k.frame=Transform3D.IDENTITY

	# Detailed ticket booth & striped snack stalls
	k.put(77,1.8,-63,9.2,3.6,5.2,"f5f0e1")
	k.frame=Transform3D(Basis.IDENTITY,Vector3(77,0,-63))
	window_unit(k,0,2.0,2.6,5.2,1.6,"e64b4b","7dcbe6")
	striped_awning(k,0,3.5,2.6,9.6,1.8,"e64b4b","fff6e6",6)
	k.frame=Transform3D.IDENTITY
	k.sign_at(77,4.5,-60.0,"TICKETS",0.48,"293847")
	for i in 2:
		var sx=179.0+i*16.0
		k.put(sx,1.7,-69,8.6,3.4,5.2,"fff3de")
		k.frame=Transform3D(Basis.IDENTITY,Vector3(sx,0,-69))
		striped_awning(k,0,3.3,2.6,9.2,1.9,"29b09c" if i==0 else "ec6890","fff8ee",6)
		window_unit(k,0,1.9,2.6,5.0,1.5,"f7efe2","9ed8ed")
		k.frame=Transform3D.IDENTITY
		k.sign_at(sx,4.3,-66.0,"SNACKS" if i==0 else "COTTON CANDY",0.40,"293847")

	# Smooth continuous Roller Coaster with dual parallel rails, cross-ties & camelback hills!
	var n_pts=96
	for i in n_pts:
		var t=float(i)/n_pts*TAU
		var px=124.0+cos(t)*68.0
		var pz=-206.0+sin(t)*42.0+sin(t*3.0)*6.5
		var py=7.0+pow(maxf(0.0,sin(t*2.0+0.6)),1.35)*25.0+pow(maxf(0.0,cos(t*3.0-0.4)),2.0)*9.5
		coaster_pts.append(Vector3(px,py,pz))
	for i in coaster_pts.size():
		var a=coaster_pts[i]
		var b=coaster_pts[(i+1)%coaster_pts.size()]
		var dir=(b-a).normalized()
		var side=dir.cross(Vector3.UP).normalized()
		if side.is_zero_approx():side=Vector3.RIGHT
		k.bar(a+side*0.65,b+side*0.65,0.28,"e63e3e")
		k.bar(a-side*0.65,b-side*0.65,0.28,"e63e3e")
		k.bar(a+Vector3(0,-0.75,0),b+Vector3(0,-0.75,0),0.34,"ffd257")
		k.bar(a-side*0.65,a+side*0.65,0.16,"f7f0e2") # cross-tie sleeper
		if i%3==0:
			k.bar(Vector3(a.x,0,a.z),a+Vector3(0,-0.65,0),0.38,"35528f","round")
			_solid_box(k,a.x,a.z,0.65,0.65,maxf(0.7,a.y))
			k.put(a.x,0.35,a.z,1.3,0.7,1.3,"c9c6be") # concrete footing
	coaster_train=Node3D.new()
	add_child(coaster_train)
	for c in 4:
		var car_m=MeshInstance3D.new()
		var bm=BoxMesh.new(); bm.size=Vector3(2.3,1.35,3.2)
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color("ffd147" if c%2==0 else "48a8f0")
		bm.material=mat; car_m.mesh=bm
		car_m.position.z=-c*3.8
		coaster_train.add_child(car_m)

	# Large Double-Ring Lattice Ferris Wheel with glowing star hub & detailed cabins
	var fw_pos=Vector3(228,0,-158)
	for side in [-5.2,5.2]:
		k.bar(fw_pos+Vector3(side,0,-12),fw_pos+Vector3(side,32,0),0.82,"e8eef5","round")
		k.bar(fw_pos+Vector3(side,0,12),fw_pos+Vector3(side,32,0),0.82,"e8eef5","round")
		k.bar(fw_pos+Vector3(side,14,-6.5),fw_pos+Vector3(side,14,6.5),0.35,"cbd3e3")
	k.put(fw_pos.x,0.6,fw_pos.z,15.2,1.2,26.0,"8f99ad")
	k.put(fw_pos.x,1.3,fw_pos.z,14.2,0.28,24.8,"e6dfd2")
	ferris_wheel=Node3D.new()
	ferris_wheel.position=fw_pos+Vector3(0,32,0)
	add_child(ferris_wheel)
	var wheel_k=Kit.new(ferris_wheel)
	var radius=24.0
	wheel_k.put(0,0,0,11.2,3.4,3.4,"ffd45e","round")
	wheel_k.put(0,0,0,11.8,2.2,2.2,"ff627b","round")
	for i in 24:
		var a1=i*TAU/24.0; var a2=(i+1)*TAU/24.0
		for sx in [-2.8,2.8]:
			wheel_k.bar(Vector3(sx,cos(a1)*radius,sin(a1)*radius),Vector3(sx,cos(a2)*radius,sin(a2)*radius),0.46,"f7d45e" if i%2 else "e65578")
			wheel_k.bar(Vector3(sx,cos(a1)*(radius-2.8),sin(a1)*(radius-2.8)),Vector3(sx,cos(a2)*(radius-2.8),sin(a2)*(radius-2.8)),0.28,"48c6f0")
		if i%2==0:
			wheel_k.bar(Vector3(-2.8,0,0),Vector3(-2.8,cos(a1)*radius,sin(a1)*radius),0.20,"ffffff")
			wheel_k.bar(Vector3(2.8,0,0),Vector3(2.8,cos(a1)*radius,sin(a1)*radius),0.20,"ffffff")
			wheel_k.put(0,cos(a1)*radius,sin(a1)*radius,0.85,0.85,0.85,"fff0b0","lamp")
	wheel_k.finish()
	var cab_cols=["ff627b","48c6f0","ffd447","73e6a0","b47bff","ff9950"]
	for i in 12:
		var a=i*TAU/12.0
		var cab=Node3D.new()
		cab.position=Vector3(0,cos(a)*radius,sin(a)*radius)
		ferris_wheel.add_child(cab)
		var ck_cab=Kit.new(cab)
		ck_cab.put(0,-0.8,0,3.8,1.5,3.4,cab_cols[i%cab_cols.size()])
		ck_cab.put(0,1.2,0,4.0,0.45,3.6,cab_cols[i%cab_cols.size()])
		for sx in [-1.6,1.6]:
			for sz in [-1.4,1.4]:
				ck_cab.put(sx,0.2,sz,0.16,2.0,0.16,"f5f2eb")
		ck_cab.finish()
		ferris_cabins.append(cab)

	# Traditional Striped Carousel with stepped deck & ornate roof valance
	var cr_pos=Vector3(142,0,-96)
	k.put(cr_pos.x,0.3,cr_pos.z,24.0,0.6,24.0,"dbd3c4","round")
	k.put(cr_pos.x,0.75,cr_pos.z,21.6,0.5,21.6,"f7f1e6","round")
	k.put(cr_pos.x,5.2,cr_pos.z,2.6,9.0,2.6,"d93f3f","round")
	carousel_rot=Node3D.new()
	carousel_rot.position=cr_pos
	add_child(carousel_rot)
	var ck=Kit.new(carousel_rot)
	ck.put(0,9.2,0,24.6,1.0,24.6,"e63e3e","round")
	ck.put(0,8.7,0,24.8,0.36,24.8,"ffd454","round")
	ck.put(0,12.2,0,25.2,5.6,25.2,"f7efe1","cap")
	for i in 12:
		var a=i*TAU/12.0
		ck.bar(Vector3(cos(a)*12.68,9.4,sin(a)*12.68),Vector3(cos(a)*5.62,15.06,sin(a)*5.62),0.44,"e63e3e" if i%2==0 else "ffd454")
		ck.put(cos(a)*12.1,9.0,sin(a)*12.1,0.72,0.72,0.72,"ffe89e","lamp")
	for i in 8:
		var a=i*TAU/8.0
		var hx=cos(a)*7.8; var hz=sin(a)*7.8
		ck.put(hx,5.0,hz,0.16,8.2,0.16,"ffd257","round")
		ck.put(hx,2.6+sin(i)*0.4,hz,1.3,1.2,2.4,cab_cols[i%cab_cols.size()],"orb")
		ck.put(hx,3.3+sin(i)*0.4,hz-0.8,0.7,1.0,0.9,"fff6e8","orb")
	ck.put(0,15.8,0,1.2,1.8,1.2,"ffd257","orb")
	ck.finish()

	# Spinning Swing Tower Ride
	var sw_pos=Vector3(58,0,-132)
	k.put(sw_pos.x,0.6,sw_pos.z,9.6,1.2,9.6,"4b5e8f","round")
	k.put(sw_pos.x,8.5,sw_pos.z,2.5,17.0,2.5,"f07198","round")
	swing_rot=Node3D.new()
	swing_rot.position=sw_pos+Vector3(0,16.5,0)
	add_child(swing_rot)
	var sk=Kit.new(swing_rot)
	sk.put(0,0.6,0,14.6,2.0,14.6,"ffd452","cap")
	sk.put(0,0.0,0,14.8,0.3,14.8,"e64878","round")
	for i in 8:
		var a=i*TAU/8.0
		var p1=Vector3(cos(a)*6.2,-0.2,sin(a)*6.2)
		var p2=Vector3(cos(a)*9.8,-8.5,sin(a)*9.8)
		sk.bar(p1,p2,0.08,"d9d9e0")
		sk.put(p2.x,p2.y,p2.z,1.3,0.85,1.3,cab_cols[i%cab_cols.size()])
	sk.finish()

	# Ticket gates on each attraction approach, angled to face the midway spine.
	ride_gate(k,112.0,-76.0,-0.62,"CAROUSEL","e64b4b","ffd154")
	ride_gate(k,212.0,-132.0,-0.52,"FERRIS WHEEL","2f7fd4","9fe6ff")
	ride_gate(k,86.0,-142.0,0.55,"SWING TOWER","8a3fb8","f0a6ff")
	ride_gate(k,110.0,-186.0,0.10,"ROLLER COASTER","d94141","ffd979")
	for pt in [Vector2(104,-74),Vector2(168,-132),Vector2(184,-86),Vector2(98,-126)]:
		bench(k,pt.x,pt.y,rng.randf_range(0,TAU))
	# Midway seating, bins and festoon lighting joining the entrance arch to the carousel.
	for pt2 in [Vector2(80,-82),Vector2(112,-92),Vector2(132,-100),Vector2(156,-108),Vector2(120,-70),Vector2(150,-132)]:
		cafe_table(k,pt2.x,pt2.y,rng.randf_range(0.0,TAU),"fdf3df","5c5058","f2c14e")
	for pt3 in [Vector2(70,-78),Vector2(96,-108),Vector2(124,-84),Vector2(160,-98)]:
		litter_bin(k,pt3.x,pt3.y,"4a4356")
	string_lights(k,Vector3(66,0,-72),Vector3(104,0,-86),4.8,"3d3550","ffe38a")
	string_lights(k,Vector3(104,0,-86),Vector3(144,0,-96),4.8,"3d3550","ffd968")
	string_lights(k,Vector3(86,0,-100),Vector3(120,0,-124),4.8,"3d3550","ffd968")
	lamp_post(k,106,-78,true)
	lamp_post(k,178,-128,true)
	lamp_post(k,194,-92,false)
	for pt in [Vector2(44,-82),Vector2(86,-168),Vector2(256,-106),Vector2(262,-220),Vector2(226,-78)]:
		tree(k,pt.x,pt.y,rng.randf_range(7.0,10.0),"4ba142" if rng.randf()>0.3 else "f29ec0","694a2e",0 if rng.randf()>0.3 else 2)

# --- 4. W Residential Housing Area (Detailed Picket Fences, Porches & Multi-Pane Windows!) ---
func picket_fence(k,p0:Vector3,p1:Vector3,col="ede9df"):
	_solid_seg(k,p0,p1,0.11,1.16)
	var dist=p0.distance_to(p1)
	k.bar(p0+Vector3(0,0.92,0),p1+Vector3(0,0.92,0),0.09,col)
	k.bar(p0+Vector3(0,0.35,0),p1+Vector3(0,0.35,0),0.08,col)
	var n=maxi(2,int(dist/1.8))
	for i in range(n+1):
		var at=p0.lerp(p1,float(i)/n)
		k.put(at.x,0.58,at.z,0.20,1.16,0.20,col if i%3 else shade_hex(col,-0.08))

func build_house(k,rect:Rect2,wall:String,roof:String,accent:String,two_storey:bool,pitched:bool,wall_style="siding",face_south=false):
	var cx=rect.get_center().x; var cz=rect.get_center().y
	var w=rect.size.x; var d=rect.size.y
	var h=10.2 if two_storey else 5.8
	var hw=w-5.0; var hd=d-5.0
	var fp=rect.grow(3.6)
	# Open white picket fence with neat front gap
	picket_fence(k,Vector3(fp.position.x,0,fp.position.y),Vector3(fp.end.x,0,fp.position.y))
	picket_fence(k,Vector3(fp.position.x,0,fp.position.y),Vector3(fp.position.x,0,fp.end.y))
	picket_fence(k,Vector3(fp.end.x,0,fp.position.y),Vector3(fp.end.x,0,fp.end.y))
	if not face_south:
		picket_fence(k,Vector3(fp.position.x,0,fp.end.y),Vector3(cx-4.2,0,fp.end.y))
		picket_fence(k,Vector3(cx+4.2,0,fp.end.y),Vector3(fp.end.x,0,fp.end.y))
	# Base foundation plinth & real textured exterior walls!
	k.put(cx,0.42,cz,hw+0.8,0.84,hd+0.8,"948d82")
	var house_root=Node3D.new()
	house_root.position=Vector3(cx,0,cz)
	add_child(house_root)
	textured_box(house_root,Vector3(0,h*0.5,0),Vector3(hw,h,hd),wall,wall_style)
	if pitched:
		# Architectural rectangular pitched shingle roof (two sloped eaves + ridge + brick chimney)
		var rw=hw+2.4; var rd=hd+2.6; var pitch=0.38
		k.put(cx,h+0.12,cz,rw,0.42,rd,shade_hex(roof,-0.18))
		var slope_d=rd*0.56
		textured_box(house_root,Vector3(0,h+2.05,-rd*0.25),Vector3(rw+0.3,0.48,slope_d),roof,"shingle",-pitch)
		textured_box(house_root,Vector3(0,h+2.05,rd*0.25),Vector3(rw+0.3,0.48,slope_d),shade_hex(roof,-0.08),"shingle",pitch)
		# Stepped gable end infill tucked cleanly beneath the roof slopes + crisp ridge cap
		textured_box(house_root,Vector3(0,h+1.20,0),Vector3(hw-0.1,1.9,hd*0.48),wall,wall_style)
		textured_box(house_root,Vector3(0,h+2.35,0),Vector3(hw-0.1,1.0,hd*0.18),wall,wall_style)
		k.put(cx,h+4.05,cz,rw+0.4,0.45,0.68,shade_hex(roof,-0.24))
		textured_box(house_root,Vector3(w*0.20,h+4.0,-d*0.16),Vector3(2.2,3.6,2.2),"8c4e3e","brick")
		k.put(cx+w*0.20,h+5.9,cz-d*0.16,2.6,0.42,2.6,"5e3329")
		k.put(cx+w*0.20,h+6.3,cz-d*0.16,0.75,0.55,0.75,"c4b8a8","round")
	else:
		# Modern textured parapet eaves & cantilevered upper terrace
		k.put(cx,h+0.45,cz,hw+2.2,0.9,hd+2.2,roof)
		k.put(cx,h+0.95,cz,hw+0.8,0.3,hd+0.8,shade_hex(roof,-0.16))
		if two_storey:
			textured_box(house_root,Vector3(-3.0,h+2.6,-1.6),Vector3(w*0.48,4.2,d*0.54),accent,"stucco")
			k.put(cx-3.0,h+4.9,cz-1.6,w*0.55,0.68,d*0.60,roof)
			# Crisp framed blue-glass balcony railing (non-emissive!) on the street-facing side
			var bz=cz+(hd*0.44 if face_south else -hd*0.44)
			k.put(cx+2.0,h+1.40,bz,hw*0.48,0.96,0.16,"7ab8d9")
			k.put(cx+2.0,h+1.94,bz,hw*0.50,0.14,0.28,"394252")
			for bp in [-0.24,0.0,0.24]:
				k.put(cx+2.0+hw*bp,h+1.42,bz,0.24,1.12,0.24,"394252")
	# Front porch, door, garage, multi-pane windows, shutters & flower boxes facing South (+Z) or North (-Z)
	var front_yaw=0.0 if face_south else PI
	var fd=hd*0.5
	k.frame=Transform3D(Basis(Vector3.UP,front_yaw),Vector3(cx,0,cz))
	# Driveway slab & garden stepping stones
	k.put(hw*0.26,0.06,fd+4.6,6.8,0.12,7.8,"b8b3aa")
	for step_i in 3:
		k.put(-hw*0.14,0.08,fd+2.8+step_i*1.9,2.4,0.12,1.2,"d8d1c2")
	# Panelled garage door aligned cleanly with the driveway on both street rows!
	var gx_off=hw*0.26 if face_south else -hw*0.26
	var g_mi=textured_box(house_root,Vector3(gx_off,2.05,fd+0.08 if face_south else -fd-0.08),Vector3(5.6,3.8,0.22),"edeae2","garage")
	g_mi.rotation.y=0.0 if face_south else PI
	k.put(hw*0.26,4.05,fd+0.20,6.2,0.26,0.42,roof)
	# Covered front entry porch & sconce
	k.put(-hw*0.16,0.24,fd+1.15,5.8,0.48,2.4,"cfc6b6")
	k.put(-hw*0.16,3.62,fd+1.2,6.2,0.30,2.6,roof)
	for px in [-hw*0.16-2.6,-hw*0.16+2.6]:k.put(px,1.92,fd+2.1,0.28,3.35,0.28,"f5f2eb")
	k.put(-hw*0.16,1.75,fd+0.12,2.2,3.1,0.24,accent)
	k.put(-hw*0.16,1.75,fd+0.18,2.55,3.35,0.12,"f5f2eb")
	k.put(-hw*0.16,1.75,fd+0.24,2.1,3.0,0.14,accent)
	k.put(-hw*0.16+1.45,2.35,fd+0.24,0.28,0.36,0.28,"ffe39e","lamp")
	# Front window + blooming window flower box!
	window_unit(k,-hw*0.36,2.6,fd+0.08,3.2,2.1,"f5f2eb","8bcbe6",accent if pitched else "")
	k.put(-hw*0.36,1.42,fd+0.34,3.4,0.36,0.52,"8c583a")
	k.put(-hw*0.36,1.72,fd+0.34,3.0,0.34,0.38,"499640")
	k.put(-hw*0.36-0.8,1.88,fd+0.38,0.34,0.24,0.34,"f27ea6","orb")
	k.put(-hw*0.36+0.8,1.88,fd+0.38,0.34,0.24,0.34,"ffdd66","orb")
	if two_storey:
		for wx in [-hw*0.28,hw*0.22]:
			window_unit(k,wx,7.4,fd+0.08,4.0,2.3,"f5f2eb","8bcbe6")
	# Rear windows so backs of houses look complete
	for wx in [-hw*0.26,hw*0.26]:
		window_unit(k,wx,2.6,-fd-0.08,3.2,2.1,"f5f2eb","8bcbe6")
		if two_storey:
			window_unit(k,wx,7.4,-fd-0.08,3.6,2.2,"f5f2eb","8bcbe6")
	# Cute mailbox near driveway
	k.put(hw*0.26+3.8,0.75,fd+4.6,0.14,1.5,0.14,"6e5846")
	k.put(hw*0.26+3.8,1.55,fd+4.6,0.68,0.45,0.42,accent)
	k.frame=Transform3D.IDENTITY
	# Side windows facing East & West
	for side_s in [-1.0,1.0]:
		k.frame=Transform3D(Basis(Vector3.UP,side_s*PI/2),Vector3(cx,0,cz))
		window_unit(k,0,2.6,hw*0.5+0.08,3.2,2.1,"f5f2eb","8bcbe6")
		if two_storey:
			window_unit(k,0,7.4,hw*0.5+0.08,3.4,2.2,"f5f2eb","8bcbe6")
	k.frame=Transform3D.IDENTITY
	bush(k,fp.position.x+2.0,fp.end.y-1.6,1.05,"478a3b")
	bush(k,fp.end.x-2.0,fp.position.y+1.6,1.0,"3f7d38")

func build_housing(k,rng):
	# 8 varied, textured suburban homes arranged along 2 neat streets (+ 1 empty customizable plot!)
	# Upper row (facing South toward the central avenue)
	build_house(k,Rect2(-264,-8,34,28),"f5f1e8","394252","5c8ab5",true,false,"stucco",true)
	build_house(k,Rect2(-216,-4,32,26),"e8efe6","4f7358","3f6e5b",false,true,"siding",true)
	build_house(k,Rect2(-170,0,32,26),"ebd9bf","6b4f3d","385a64",false,false,"stucco",true)
	build_house(k,Rect2(-128,6,30,24),"e2ece9","2e3645","c96a4b",true,false,"siding",true)
	# Lower row (facing North across the central residential lane!)
	build_house(k,Rect2(-264,48,34,28),"f2e4d0","a64d36","4d6b53",false,true,"stucco",false)
	build_house(k,Rect2(-216,50,32,26),"f7ebbc","2f466b","d46a4e",false,true,"siding",false)
	build_house(k,Rect2(-170,52,32,26),"e4e8e6","455a5e","d68449",false,false,"siding",false)
	build_house(k,Rect2(-128,54,30,24),"c97b63","3b4252","e8b85e",true,true,"brick",false)
	# Buildable plots (north of West Ave): three flagged lots that can be claimed in play.
	for pi in 3:
		var vx=-268.0+pi*40.0; var vz=-64.0
		k.put(vx,0.08,vz,32.0,0.12,24.0,"86bf62")
		picket_fence(k,Vector3(vx-16,0,vz-12),Vector3(vx+16,0,vz-12),"e8e4da")
		picket_fence(k,Vector3(vx-16,0,vz-12),Vector3(vx-16,0,vz+4),"e8e4da")
		picket_fence(k,Vector3(vx+16,0,vz-12),Vector3(vx+16,0,vz+4),"e8e4da")
		# Surveyor stakes and a foundation outline mark each empty lot.
		for sx in [-11.0,11.0]:
			for sz in [-7.0,7.0]:
				k.put(vx+sx,0.55,vz+sz,0.22,1.1,0.22,"f2e7c8")
		k.put(vx,0.16,vz,22.4,0.10,14.4,"d8d2c4")
		_solid_circle(k,vx,vz+11.0,0.16,3.6,"plot_sale_"+str(pi))
		k.put(vx,1.5,vz+11.0,0.22,3.0,0.22,"7a5436")
		k.put(vx,2.6,vz+11.0,7.2,2.0,0.24,"fff6e5")
		k.sign_at(vx,2.6,vz+11.18,"FOR SALE  •  PLOT "+str(pi+1),0.50,"293847")
		k.sign_at(vx,2.6,vz+10.82,"FOR SALE  •  PLOT "+str(pi+1),0.50,"293847",PI)
		plots.append({"pos":Vector3(vx,0,vz),"claimed":false,"style":0})
	# Neatly placed street trees & cozy warm lamps along the center residential boulevard
	for pt in [Vector2(-224,36),Vector2(-178,38),Vector2(-136,42),Vector2(-268,94),Vector2(-180,94),Vector2(-118,94)]:
		tree(k,pt.x,pt.y,rng.randf_range(6.4,8.2),"4a9c42","6b482d",0)
	lamp_post(k,-244,36,true)
	lamp_post(k,-196,38,false)
	lamp_post(k,-148,42,true)
	lamp_post(k,-196,94,false)

# --- 5. E Nightclub (Faceted Disco Ball, Architectural Ribs, Equalizer Wall!) ---
func build_nightclub(k,rng):
	var h=14.0
	k.put(198,h*0.5,-4,96,h,4,"1e1c33")
	k.put(198,h*0.5,76,96,h,4,"1e1c33")
	k.put(244,h*0.5,36,4,h,84,"1e1c33")
	k.put(152,h*0.5,12,4,h,36,"221f3d")
	k.put(152,h*0.5,60,4,h,36,"221f3d")
	k.put(152,11.0,36,4.2,6.0,14.0,"221f3d")
	k.put(198,h+0.8,36,99,1.6,87,"17142b")
	for rz in [-7.4,79.4]:k.put(198,h+1.2,rz,100,0.68,0.68,"b454ff","lit")
	for rx in [148.8,247.2]:k.put(rx,h+1.2,36,0.68,0.68,88,"48d6ff","lit")
	for z in [0.0,12.0,22.0,50.0,60.0,72.0]:
		k.put(149.4,6.8,z,1.1,11.4,3.8,"2a3a8a")
		k.put(148.8,6.8,z-2.0,0.4,11.6,0.4,"e64cff","lit")
		k.put(148.8,6.8,z+2.0,0.4,11.6,0.4,"48e0ff","lit")
	# Double-tier glowing entrance marquee
	k.put(146,5.8,36,9.5,1.2,16.4,"2c1d4c")
	k.put(145,7.2,36,7.0,0.9,14.0,"392461")
	k.put(141.2,5.8,36,0.45,0.45,16.6,"48e0ff","lit")
	k.put(141.4,7.2,36,0.42,0.42,14.2,"f054ff","lit")
	var c_sign=k.sign_at(140.4,9.8,36,"CLUB  •  NOVA",1.48,"f2a3ff",-PI/2)
	c_sign.visibility_range_end=220
	k.put(144,0.08,36,16.0,0.12,8.5,"6c2a8c")
	for sz in [31.5,40.5]:
		for sx in [138,144,150]:k.put(sx,0.6,sz,0.16,1.2,0.16,"ffd154","round")

	# Faceted Mosaic Mirror Disco Ball on roof!
	k.put(198,h+2.6,36,2.2,2.8,2.2,"4e4d66","round")
	disco_ball=Node3D.new()
	disco_ball.position=Vector3(198,h+8.6,36)
	add_child(disco_ball)
	var db_mesh=MeshInstance3D.new()
	var sm=SphereMesh.new(); sm.radius=5.8; sm.height=11.6; sm.radial_segments=20; sm.rings=12
	var dmat=StandardMaterial3D.new()
	dmat.albedo_texture=disco_texture()
	dmat.metallic=0.92; dmat.roughness=0.12
	dmat.emission_enabled=true; dmat.emission_texture=dmat.albedo_texture; dmat.emission_energy_multiplier=0.55
	sm.material=dmat; db_mesh.mesh=sm
	disco_ball.add_child(db_mesh)

	# Interior pulsing RGB dance floor
	var df_cols=["ff48b0","48d9ff","a84cff","54ffb8"]
	for ix in 5:
		for iz in 5:
			var tile=MeshInstance3D.new()
			var bm=BoxMesh.new(); bm.size=Vector3(5.6,0.18,5.6)
			var tmat=StandardMaterial3D.new()
			var c=Color(df_cols[(ix+iz)%4])
			tmat.albedo_color=c
			tmat.emission_enabled=true; tmat.emission=c; tmat.emission_energy_multiplier=1.1
			bm.material=tmat; tile.mesh=bm
			tile.position=Vector3(184+ix*6.0,0.12,24+iz*6.0)
			tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(tile)
			dance_tiles.append(tmat)
	# DJ stage, speaker towers & animated LED equalizer wall!
	k.put(231,1.1,36,10,2.2,24,"2e224d")
	k.put(226.4,2.5,36,2.2,1.6,10,"ff48c4","lit")
	for sz in [26.0,46.0]:
		k.put(232,4.4,sz,3.2,6.2,3.4,"1a1a24")
		k.put(230.3,5.2,sz,0.3,1.8,1.8,"48d6ff","round")
	for i in 9:
		var bar=MeshInstance3D.new()
		var bm=BoxMesh.new(); bm.size=Vector3(0.5,4.0,1.6)
		var em=StandardMaterial3D.new()
		var ec=Color(df_cols[i%4])
		em.albedo_color=ec; em.emission_enabled=true; em.emission=ec; em.emission_energy_multiplier=1.35
		bm.material=em; bar.mesh=bm
		bar.position=Vector3(241.0,4.5,24.0+i*3.0)
		bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
		eq_bars.append(bar)
	# Bar counter + backlit bottle shelf + stools
	k.put(190,0.9,2,28,1.8,4,"332454")
	k.put(190,1.85,2,28.4,0.2,4.4,"48e0ff","lit")
	k.put(190,4.2,-1.6,24,3.4,0.6,"2a1c47")
	k.put(190,4.2,-1.2,22,2.4,0.2,"f078ff","lit")
	# Bottle row on the backlit shelf.
	for bi in 12:
		var bx=179.0+bi*2.0
		k.put(bx,4.85,-1.25,0.30,0.9,0.30,"ffd166" if bi%3==0 else ("7cf0ff" if bi%3==1 else "ff8ad8"),"round")
	# Bar stools facing the counter.
	for si in 9:
		var sx2=178.0+si*3.0
		_solid_circle(k,sx2,4.6,0.36,0.67)
		game.hangouts.add("Bar stool",k.frame,Vector3(sx2,.67,4.6))
		k.put(sx2,0.62,4.6,0.72,0.10,0.72,"e64cff","round")
		k.put(sx2,0.30,4.6,0.16,0.62,0.16,"cfc6e6","round")
		k.put(sx2,0.08,4.6,0.62,0.08,0.62,"8a7cb8","round")
	for i in 6:
		_solid_circle(k,178+i*4.6,6.2,0.425,1.1)
		game.hangouts.add("Tall stool",k.frame,Vector3(178+i*4.6,1.10,6.08))
		k.put(178+i*4.6,0.55,6.2,0.85,1.1,0.85,"e64cff","round")
	for vx in [178.0,202.0,224.0]:
		_solid_box(k,vx,64.0,6.0,1.4,1.10)
		_solid_box(k,vx,65.2,6.0,.35,1.75)
		for slot in range(-5,6):game.hangouts.add("Booth",k.frame,Vector3(vx+slot,1.1,62.84))
		k.put(vx,0.55,64,12.0,1.1,2.8,"6e268c")
		k.put(vx,1.15,65.2,12.0,1.2,0.7,"9632bf")
		_solid_box(k,vx,58.5,2.5,1.2,0.95)
		for slot in range(-2,3):game.hangouts.add("Booth",k.frame,Vector3(vx+slot,.95,57.54))
		k.put(vx,0.55,58.5,5.0,0.8,2.4,"3e2e66")
		# VIP booth table, bottle bucket and glowing centrepiece.
		_solid_box(k,vx,60.62,1.8,0.95,1.03)
		k.put(vx,0.95,60.62,3.6,0.16,1.9,"c9a6ef","round")
		k.put(vx,0.48,60.62,0.42,0.96,0.42,"7a63b8","round")
		k.put(vx+1.5,1.22,60.62,0.42,0.62,0.42,"ffd166","round")
		k.put(vx-1.2,1.30,60.62,0.55,0.55,0.55,"ff6ad5","lamp")
	# Queue rope posts at the door plus wall-wash neon strips.
	for qz in [30.0,33.0,39.0,42.0]:
		_solid_circle(k,147.8,qz,0.15,1.23)
		k.put(146.6+1.2,0.55,qz,0.14,1.1,0.14,"d9cdf5","round")
		k.put(146.6+1.2,1.15,qz,0.30,0.16,0.30,"ffd154","round")
		k.bar(Vector3(147.8,0.95,30.0),Vector3(147.8,0.95,33.0),0.045,"c2479e")
		k.bar(Vector3(147.8,0.95,39.0),Vector3(147.8,0.95,42.0),0.045,"48c6f0")
	for nz in [20.0,52.0]:
		k.put(153.2,8.4,nz,0.30,9.2,0.30,"f054ff","lit")
		k.put(153.2,3.2,nz+6.0,0.30,4.0,0.30,"48e0ff","lit")
	for lz in [14.0,36.0,58.0]:
		k.put(198,12.8,lz,56.0,0.35,0.6,"c95eff" if lz!=36.0 else "48e5ff","lit")
	if game.cycle:game.cycle.add_lamp(self,Vector3(196,12.0,36))

	for pt in [Vector2(138,14),Vector2(138,58),Vector2(256,8),Vector2(256,64)]:
		tree(k,pt.x,pt.y,7.8,"e070e8","4e4054",2)
	bench(k,136,24,PI/2,"4c3b6b","2a2538")
	bench(k,136,48,PI/2,"4c3b6b","2a2538")
	lamp_post(k,138,28,true)
	lamp_post(k,138,44,false)

# --- 6. SW Swimming Pool & Resort ---
func build_pool_resort(k,rng):
	k.put(-255,4.2,164,32,8.4,46,"f5f2ec")
	k.put(-255,8.7,164,34.4,0.85,48.4,"36a3c9")
	k.put(-255,9.3,164,32.0,0.35,45.6,"2a87a8")
	k.frame=Transform3D(Basis(Vector3.UP,PI/2),Vector3(-239.0,0,164))
	window_unit(k,-11,3.4,0,8.2,4.4,"f5f2ec","8cd8f0")
	window_unit(k,11,3.4,0,8.2,4.4,"f5f2ec","8cd8f0")
	striped_awning(k,0,5.6,0,34.0,2.8,"2eb8d4","f7f9fc",10)
	k.frame=Transform3D.IDENTITY
	k.sign_at(-238.5,7.4,164,"RESORT  •  SPA",0.58,"ffffff",PI/2)
	# Juice bar cabana
	k.put(-254,2.4,242,18,4.8,14,"f7efe2")
	k.put(-254,5.2,242,20.8,1.3,16.8,"28b0c9","cap")
	k.frame=Transform3D(Basis(Vector3.UP,PI/2),Vector3(-245.0,0,242))
	striped_awning(k,0,3.6,0,12.0,1.8,"f5a342","fff8ee",6)
	k.frame=Transform3D.IDENTITY
	k.sign_at(-244.4,4.2,242,"JUICE BAR",0.44,"ffe794",PI/2)
	# Detailed diving board with handrails + chrome pool entry ladder!
	k.put(-224,1.25,214,7.4,0.28,1.6,"f2f5f7")
	_solid_box(k,-227.0,214.0,0.6,0.8,1.25)
	k.put(-227,0.62,214,1.2,1.25,1.6,"3fa3cc")
	for sz in [-0.7,0.7]:
		k.bar(Vector3(-227.4,1.2,214+sz),Vector3(-224.2,1.8,214+sz),0.06,"d8dfe6")
	# Chrome poolside ladder on the north-east shallow deck edge
	for lx in [-182.0,-180.6]:
		k.bar(Vector3(lx,0.0,192.2),Vector3(lx,1.05,192.2),0.07,"dce4ed","round")
		k.bar(Vector3(lx,1.05,192.2),Vector3(lx,1.05,190.8),0.07,"dce4ed","round")
		k.bar(Vector3(lx,0.0,190.8),Vector3(lx,1.05,190.8),0.07,"dce4ed","round")
	for i in 4:
		var lx=-216.0+i*14.0
		lounger(k,lx,176.0,0.0)
		if i%2==0:umbrella(k,lx+7.0,174.0,"f26e63" if i==0 else "39b8e6")
		lounger(k,lx,250.0,PI)
		if i%2==1:umbrella(k,lx-7.0,252.0,"ffd452" if i==1 else "4ad69d")
	for pt in [Vector2(-268,136),Vector2(-232,136),Vector2(-148,152),Vector2(-134,196),Vector2(-136,252),Vector2(-236,262),Vector2(-268,262)]:
		palm(k,pt.x,pt.y,rng.randf_range(8.0,10.8))
	lamp_post(k,-160,176,true)
	lamp_post(k,-234,242,false)

# --- 7. South-Central Shopping & Cafes (Detailed Multi-Pane Storefronts & Striped Awnings!) ---
func shop_building(k,rect:Rect2,wall:String,awning:String,title:String,face_dir:float):
	var cx=rect.get_center().x; var cz=rect.get_center().y
	var w=rect.size.x; var d=rect.size.y
	var h=7.8
	k.put(cx,0.35,cz,w+0.4,0.7,d+0.4,shade_hex(wall,-0.16)) # plinth
	k.put(cx,h*0.5,cz,w,h,d,wall)
	k.put(cx,h+0.45,cz,w+1.0,0.9,d+1.0,shade_hex(wall,-0.08)) # cornice
	k.put(cx,h+0.95,cz,w+1.2,0.36,d+1.2,awning)
	k.put(cx-w*0.2,h+1.45,cz-d*0.18,2.2,1.1,2.0,"d2d6de") # subtle rooftop AC unit
	k.frame=Transform3D(Basis(Vector3.UP,face_dir),Vector3(cx,0,cz))
	var fd=(d if absf(cos(face_dir))>0.5 else w)*0.5
	var sw=minf(w,d)*0.82
	window_unit(k,0,2.35,fd+0.06,sw,3.6,"f7f4ec","86cce6")
	striped_awning(k,0,4.55,fd,sw+1.2,2.4,awning,"fff9f0",8)
	k.put(0,6.25,fd+0.24,sw+0.4,1.35,0.34,"222630")
	var sl=k.sign_at(0,6.25,fd+0.48,title,0.58,"ffe9a8")
	sl.visibility_range_end=180
	# Subtle rear service door & high transom windows so backs of shops look finished
	k.put(0,1.65,-fd-0.08,2.2,3.1,0.18,shade_hex(wall,-0.30))
	k.put(-sw*0.26,5.2,-fd-0.08,sw*0.22,1.1,0.16,"789ab0")
	k.put(sw*0.26,5.2,-fd-0.08,sw*0.22,1.1,0.16,"789ab0")
	planter_pot(k,-sw*0.56,fd+1.0)
	planter_pot(k,sw*0.56,fd+1.0)
	k.frame=Transform3D.IDENTITY

func build_shops(k,rng):
	shop_building(k,Rect2(-96,128,28,22),"ebe1ce","3b7d5e","COFFEE SHOP",0.0)
	shop_building(k,Rect2(-56,128,32,22),"f0d2b8","c44f3d","RESTAURANT",0.0)
	shop_building(k,Rect2(24,128,28,22),"fce6ef","f27ea6","ICE CREAM",0.0)
	shop_building(k,Rect2(64,128,32,22),"f7e3c6","e6403e","FAST FOOD",0.0)
	shop_building(k,Rect2(-96,178,26,22),"f2e4cc","d48642","BAKERY",0.0)
	shop_building(k,Rect2(-54,178,28,22),"e6e8f2","344573","BOUTIQUE",0.0)
	shop_building(k,Rect2(24,178,30,22),"e6f2f0","278a82","CLOTHING",0.0)
	shop_building(k,Rect2(66,178,26,22),"f7e8e3","d96f5b","ACCESSORIES",0.0)
	shop_building(k,Rect2(-86,232,36,24),"efe6fa","8f65c4","BEAUTY SALON",PI)
	shop_building(k,Rect2(36,232,42,24),"f7f0cf","336fb5","MARKET",PI)
	flowerbed(k,-13.0,214,4.2,12.0,"f78fb3","ffd452")
	flowerbed(k,13.0,214,4.2,12.0,"70e0a8","ffd452")
	tree(k,-13.0,202,7.0,"4ca344","6b4a2e",0)
	tree(k,13.0,226,7.0,"4ca344","6b4a2e",0)
	bench(k,-10.35,214,-PI/2)
	bench(k,10.35,214,PI/2)
	for pt in [Vector2(-82,158),Vector2(-40,158),Vector2(38,158),Vector2(80,158)]:
		umbrella(k,pt.x,pt.y,"d95b43" if pt.x<0 else "42b8a4")
		_solid_circle(k,pt.x,pt.y,0.825,0.80)
		k.put(pt.x,0.75,pt.y,1.65,0.10,1.65,"f2eee6","round")
		# Outdoor dining set under each parasol so the patios read as seating areas.
		cafe_table(k,pt.x,pt.y,0.6 if pt.x<0 else -0.4)
		cafe_table(k,pt.x+4.6,pt.y+0.4,1.3,"f7f1e6")
	# Pedestrian spine furniture: bins, planters and a short light run across the street.
	for pz in [166.0,184.0,200.0,228.0,244.0]:
		planter_pot(k,-17.5,pz,"b96a48" if int(pz)%2==0 else "4e8f84")
		planter_pot(k,17.5,pz,"4e8f84" if int(pz)%2==0 else "b96a48")
	for pz2 in [172.0,206.0,236.0]:
		litter_bin(k,-16.4,pz2)
		litter_bin(k,16.4,pz2+4.0)
	# Second row of storefront planters along the upper lane.
	for pt2 in [Vector2(-74,150),Vector2(-30,150),Vector2(48,150),Vector2(86,150)]:
		planter_pot(k,pt2.x,pt2.y,"c96e4b")
		bench(k,pt2.x+9.0,pt2.y,PI)
	string_lights(k,Vector3(-18,0,186),Vector3(18,0,186),4.6)
	string_lights(k,Vector3(-18,0,224),Vector3(18,0,224),4.6)
	# Night lighting along both shop-street verges.
	for pz3 in range(140,262,12):
		lit_bollard(k,-19.2,float(pz3))
		lit_bollard(k,19.2,float(pz3),"d9e6ff")
	lamp_post(k,-24,158,true)
	lamp_post(k,24,158,true)

# --- 8. SE Waterfront Relaxation Zone (Multi-Deck Yacht & Detailed Pier!) ---
func build_relax_zone(k,rng):
	var dr=L.DOCK_RECT
	k.put(dr.get_center().x,0.22,dr.get_center().y,dr.size.x,0.44,dr.size.y,"b58454")
	for z in range(int(dr.position.y)+4,int(dr.end.y)+1,8):
		for x in [dr.position.x+1.2,dr.end.x-1.2]:
			k.put(x,-1.0,z,0.78,3.2,0.78,"6b482c","round")
			k.put(x,0.85,z,0.48,1.2,0.48,"4d3522","round")
		if z<int(dr.end.y):
			for x in [dr.position.x+1.2,dr.end.x-1.2]:
				k.bar(Vector3(x,1.1,z),Vector3(x,1.1,z+8),0.08,"d8cbb0") # rope rail
	lamp_post(k,dr.position.x+1.6,dr.position.y+18,true)
	lamp_post(k,dr.end.x-1.6,dr.end.y-3,false)

	# Sleek multi-deck luxury white & navy yacht bobbing beside the pier
	boat_node=Node3D.new()
	boat_node.position=L.BOAT_POS
	add_child(boat_node)
	var bk=Kit.new(boat_node)
	bk.put(0,0.32,0,5.8,1.45,14.2,"f7f9fc")
	bk.put(0,0.32,-9.3,5.8,4.6,1.45,"f7f9fc","cap",-PI/2,0,0) # sleek forward-pointed bow
	bk.put(0,-0.28,0,6.0,0.44,14.6,"1e5c94")
	bk.put(0,-0.28,-9.3,6.0,4.7,0.44,"1e5c94","cap",-PI/2,0,0)
	bk.put(0,1.65,0.6,4.4,1.6,6.8,"f2f5fa")
	bk.put(0,1.85,-2.85,4.0,1.05,0.32,"5cbbe8")
	bk.put(0,2.80,1.4,3.4,1.1,4.2,"f7f9fc") # upper sun deck bridge
	bk.put(0,3.50,2.2,3.6,0.22,0.22,"256ea8")
	bk.put(0,4.90,0.2,0.24,5.6,0.24,"d9dce3","round")
	bk.put(0,7.70,0.2,0.52,0.52,0.52,"ffd257","lamp")
	bk.finish()

	for px in [168.0,248.0]:
		k.put(px,0.18,248.0,11.4,0.32,9.4,"a8764c")
		for sx in [-4.6,4.6]:
			for sz in [-3.6,3.6]:
				_solid_box(k,px+sx,248.0+sz,0.17,0.17,4.3)
				k.put(px+sx,2.2,248.0+sz,0.34,4.2,0.34,"6b4426")
		for b_i in 5:
			k.put(px,4.35,244.4+b_i*1.8,12.6,0.24,0.85,"8a5832") # open pergola rafters
		bench(k,px,246.0,0.0,"c9986a","4a3322")
	for pt in [Vector2(184,218),Vector2(218,210),Vector2(250,218),Vector2(190,260),Vector2(236,262)]:
		umbrella(k,pt.x,pt.y,"4cc4e6" if int(pt.x)%2==0 else "f5a358")
		lounger(k,pt.x+2.4,pt.y+0.6,0.3)
		lounger(k,pt.x-2.4,pt.y+0.6,-0.3)
	for pt in [Vector2(146,148),Vector2(168,176),Vector2(204,162),Vector2(246,148),Vector2(266,184),Vector2(154,234),Vector2(268,236),Vector2(236,248)]:
		palm(k,pt.x,pt.y,rng.randf_range(7.8,11.0))
	flowerbed(k,188,186,6.0,2.8,"ff90b0","ffe066")
	flowerbed(k,232,190,5.2,2.8,"7ce8b0","ffd452")
	# Boardwalk furniture: cafe tables, bins and a lit strand along the promenade edge.
	for pt3 in [Vector2(176,238),Vector2(206,250),Vector2(232,240),Vector2(258,252)]:
		cafe_table(k,pt3.x,pt3.y,0.8,"f3ead9","5a4632","d8cdb8")
	for pt4 in [Vector2(164,260),Vector2(198,266),Vector2(244,264)]:
		litter_bin(k,pt4.x,pt4.y,"5b4630")
	string_lights(k,Vector3(160,0,240),Vector3(196,0,240),4.4)
	string_lights(k,Vector3(212,0,240),Vector3(252,0,240),4.4)
	bench(k,158,252,PI/2,"c9986a","4a3322")
	bench(k,262,244,-PI/2,"c9986a","4a3322")
	lamp_post(k,178,236,true)
	lamp_post(k,236,232,false)
	# Boardwalk night lighting: bollards trace the water edge of the timber deck.
	for bx in range(146,278,13):
		lit_bollard(k,float(bx),266.0,"ffe0a8")
	for bz in range(230,268,13):
		lit_bollard(k,140.0,float(bz),"ffe0a8")
		lit_bollard(k,272.0,float(bz),"d9e6ff")

# --- 9. Roadside streetlights, coastal rocks & outer perimeter trees ---
func build_roads_and_coast(k,rng):
	for z in [-210,-150,-90,90,150,210]:
		lamp_post(k,-10.5,z,false)
		lamp_post(k,10.5,z,z in [-90,90])
	var edges=[]
	for i in 64:
		var ang=float(i)/64.0*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var lo=220.0; var hi=310.0
		for _j in 10:
			var mid=(lo+hi)*0.5
			if L.island_sdf(dir*mid)<0.0:lo=mid
			else:hi=mid
		edges.append([dir,lo])
		var edge=dir*(lo-3.5)
		if L.DOCK_RECT.grow(10.0).has_point(edge):continue
		if absf(edge.x)<18.0 and edge.y>240.0:continue
		if i%2==0:
			rock(k,edge.x,edge.y,rng.randf_range(1.6,3.4),"88847d" if edge.y<190 else "c9bc9d")
		else:
			if edge.y>160.0:palm(k,edge.x*0.97,edge.y*0.97,rng.randf_range(7.2,9.8))
			else:tree(k,edge.x*0.96,edge.y*0.96,rng.randf_range(7.2,10.8),"44913d","66482d",i%2)

	# --- Promenade furniture: benches, bins and parasols along the south/east coast.
	for i in 64:
		var ang=float(i)/64.0*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var shore_r=edges[i][1]
		var sandy=(dir.y>0.45) or (dir.x>0.35 and dir.y>0.15)
		var prom=shore_r-11.5
		if prom<236.0:continue
		var pos=dir*prom
		if L.DOCK_RECT.grow(7.0).has_point(pos):continue
		# Keep all road corridors and aprons open where roads meet the promenade.
		if absf(pos.x)<16.0 and pos.y>0.0:continue
		if absf(pos.x+118.0)<12.0 and pos.y>100.0:continue
		if absf(pos.x-118.0)<12.0 and pos.y>100.0:continue
		if _road_sdf(pos)<2.2:continue
		if L.island_sdf(pos)>-3.0:continue
		var yaw=atan2(-dir.x,-dir.y)
		if i%4==0:
			trail_bench(k,pos,yaw,"b98a5c" if sandy else "a8804f","4b3b2c")
		elif i%4==2:
			litter_bin(k,pos.x,pos.y,"5d6a5c" if sandy else "4f5852")
		elif sandy and i%4==1:
			umbrella(k,pos.x*0.985,pos.y*0.985,"f26e63" if (i/4)%2==0 else "49b8d6")
			lounger(k,pos.x*0.955-dir.x*2.4,pos.y*0.955-dir.y*2.4,yaw+PI/2 if false else yaw)
		elif i%4==3:
			if sandy:palm(k,pos.x*0.975,pos.y*0.975,rng.randf_range(7.4,10.0))
			else:rock(k,pos.x,pos.y,rng.randf_range(1.4,2.6),"8a857c")

	# --- Night lighting: lit bollards mark the promenade edge after dark.
	for i in 64:
		if i%2==1:continue
		var ang=float(i)/64.0*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var shore_r=edges[i][1]
		var prom=shore_r-9.6
		if prom<232.0:continue
		var pos=dir*prom
		if L.DOCK_RECT.grow(4.0).has_point(pos):continue
		if absf(pos.x)<16.0 and pos.y>0.0:continue
		if absf(pos.x+118.0)<12.0 and pos.y>100.0:continue
		if absf(pos.x-118.0)<12.0 and pos.y>100.0:continue
		if _road_sdf(pos)<1.2:continue
		if L.island_sdf(pos)>-3.0:continue
		lit_bollard(k,pos.x,pos.y,"ffe7a8" if pos.y>0.0 else "d9e6ff")

	# --- Extra inner rock shelf on the north and west coast for variety.
	for i in 24:
		var ang=PI+float(i)/24.0*PI
		var dir=Vector2(cos(ang),sin(ang))
		var lo=220.0; var hi=310.0
		for _j in 10:
			var mid=(lo+hi)*0.5
			if L.island_sdf(dir*mid)<0.0:lo=mid
			else:hi=mid
		var p2=dir*(lo-6.2)
		if L.DOCK_RECT.has_point(p2) or _road_sdf(p2)<2.2:continue
		if i%2==0:
			rock(k,p2.x,p2.y,rng.randf_range(1.2,2.4),"8f887e")
		else:
			bush(k,p2.x,p2.y,rng.randf_range(1.0,1.5),"3f7f38")

# Stage D: pedestrian-path furniture spread evenly along every walking trail.
func build_walkway_detail(k,rng):
	for tr in L.TRAILS:
		var a:Vector2=tr[0]
		var b:Vector2=tr[1]
		var seg=b-a
		var length=seg.length()
		if length<6.0:continue
		var dir=seg/length
		var normal=Vector2(-dir.y,dir.x)
		var steps=maxi(1,int(length/17.0))
		for s in range(steps+1):
			var t=(float(s)+0.5)/float(steps+1)
			var base=a+seg*t
			var yaw=atan2(-dir.x,-dir.y)
			var kind=s%3
			if kind==0:
				var p=base+normal*3.1
				if L.island_sdf(p)<-6.0 and _road_sdf(p)>2.8:trail_bench(k,p,yaw)
			elif kind==1:
				var p2=base-normal*2.6
				if L.island_sdf(p2)<-6.0 and _road_sdf(p2)>2.8:
					litter_bin(k,p2.x,p2.y,"5d6a5c")
			else:
				var p3=base+normal*2.9
				if L.island_sdf(p3)<-6.0 and _road_sdf(p3)>2.8:lamp_post(k,p3.x,p3.y,false)

func _process(dt):
	anim_time+=dt
	ferris_boost=maxf(0.0,ferris_boost-dt)
	carousel_boost=maxf(0.0,carousel_boost-dt)
	coaster_boost=maxf(0.0,coaster_boost-dt)
	club_boost=maxf(0.0,club_boost-dt)
	var ferris_speed=0.22+(2.1 if ferris_boost>0.0 else 0.0)
	var carousel_speed=0.65+(2.4 if carousel_boost>0.0 else 0.0)
	var coaster_speed=10.5+(14.0 if coaster_boost>0.0 else 0.0)
	var club_energy=0.85+(0.9 if club_boost>0.0 else 0.0)
	if is_instance_valid(ferris_wheel):
		ferris_wheel.rotation.x+=dt*ferris_speed
		for cab in ferris_cabins:cab.rotation.x=-ferris_wheel.rotation.x
	if is_instance_valid(carousel_rot):carousel_rot.rotation.y+=dt*carousel_speed
	if is_instance_valid(swing_rot):swing_rot.rotation.y+=dt*(1.05+2.0*club_boost/6.0)
	if is_instance_valid(disco_ball):disco_ball.rotation.y+=dt*(0.85+2.6*club_boost/6.0)
	if is_instance_valid(boat_node):
		boat_node.position.y=L.BOAT_POS.y+sin(anim_time*1.3)*0.18
		boat_node.rotation.z=sin(anim_time*0.9)*0.035
		boat_node.rotation.x=cos(anim_time*0.7)*0.025
	if is_instance_valid(coaster_train) and coaster_pts.size()>1:
		coaster_t=fmod(coaster_t+dt*coaster_speed,float(coaster_pts.size()))
		var i0=int(coaster_t); var i1=(i0+1)%coaster_pts.size()
		var f=coaster_t-i0
		var pos=coaster_pts[i0].lerp(coaster_pts[i1],f)
		var dir=(coaster_pts[i1]-coaster_pts[i0]).normalized()
		coaster_train.position=pos+Vector3.UP*1.1
		if not dir.is_zero_approx():coaster_train.look_at(coaster_train.position+dir,Vector3.UP)
	if dance_tiles.size():
		var pulse=club_energy+0.45*sin(anim_time*(5.2+2.4*club_boost/6.0))
		for i in dance_tiles.size():
			dance_tiles[i].emission_energy_multiplier=pulse+(0.35 if (i+int(anim_time*3.0))%4==0 else 0.0)
	for i in eq_bars.size():
		eq_bars[i].scale.y=0.35+0.75*absf(sin(anim_time*4.8+i*0.85))
	for i in fountain_jets.size():
		fountain_jets[i].scale.y=0.92+0.10*sin(anim_time*6.0+i)
	for i in waterfall_sheets.size():
		waterfall_sheets[i].scale.x=0.94+0.08*sin(anim_time*4.5+i*1.7)
