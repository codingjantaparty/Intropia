extends Node3D
# Enhanced stylized 3D models for the 600 m x 600 m Ultimate Social Town island.
# Visual craft inspired by modern open-source low-poly packs (Quaternius / Kenney):
# multi-cluster foliage, ribbed curved palms, recessed multi-pane windows, striped
# awnings, pitched eaves & porches, truss coaster, Club Nova, yacht decks,
# arched bridge, and parabolic fountain jets — all batched via Kit MultiMesh draws.
const Kit=preload("res://kit.gd")
const L=preload("res://island/layout.gd")
const Map=preload("res://island/map.gd")

var game
var ferris_wheel:Node3D
var ferris_cabins=[]
var carousel_rot:Node3D
var swing_rot:Node3D
var dance_rings=[]
var cafe=L.Cafe.new()
var boat_node:Node3D
const COASTER_SCENE=preload("res://island/rides/roller_coaster.glb")
const COASTER_POS=Vector3(128.0,0.0,-214.0)
const COASTER_SCALE=290.0
const COASTER_YAW=PI
# Ground-level support & station column colliders in scaled (x290) unrotated coaster space.
const COASTER_PILLARS=[
	[0.74,-16.17,0.86],[0.81,-25.12,0.45],[0.32,-17.53,0.45],[32.56,13.56,0.62],
	[33.74,15.61,0.63],[25.44,17.43,0.62],[25.61,19.79,0.63],[39.14,3.97,0.63],
	[32.17,4.47,0.65],[30.14,-6.34,0.63],[27.79,0.25,0.65],[23.61,2.04,0.63],
	[14.56,-5.27,0.63],[-23.9,22.65,0.62],[-24.17,25.0,0.63],[-31.32,13.39,0.62],
	[-32.61,15.37,0.63],[-39.67,10.03,0.62],[-40.12,12.35,0.63],[-47.96,10.31,0.62],
	[-47.69,12.65,0.63],[-57.86,14.3,0.62],[-57.15,16.55,0.63],[-45.21,34.98,0.62],
	[-43.64,36.74,0.63],[-57.79,34.84,0.62],[-59.01,36.86,0.63],[-64.69,26.24,0.62],
	[-62.33,26.21,0.63],[-43.98,24.57,0.62],[-41.84,23.58,0.63],[-52.81,19.37,0.72],
	[-52.16,18.43,0.45],[-51.08,16.8,0.63],[-60.01,11.61,0.45],[-62.46,15.33,0.45],
	[-65.48,5.44,0.45],[-69.82,7.15,0.45],[-66.84,-2.63,0.45],[-71.59,-2.95,0.45],
	[-65.84,-9.01,0.45],[-69.82,-11.01,0.45],[-61.57,-19.02,0.62],[-60.27,-17.05,0.63],
	[-45.53,-21.75,0.62],[-45.51,-19.4,0.64],[-34.73,-21.75,0.62],[-34.73,-19.39,0.63],
	[-19.39,-21.75,0.62],[-19.39,-19.39,0.63],[-9.7,-18.21,0.45],[-9.66,-22.93,0.45],
	[20.49,7.42,0.63],[8.88,8.24,0.63],[40.3,14.03,0.63],[42.96,20.49,0.65],
	[45.6,5.89,0.63],[51.19,10.09,0.65],[31.6,18.91,0.61],[31.6,24.87,0.6],
	[56.03,-4.82,0.63],[46.13,-4.35,0.61],[55.59,-18.57,0.61],[41.24,-8.06,0.61],
	[47.88,-28.72,0.61],[37.79,-9.51,0.61],[29.7,-29.6,0.72],[29.67,-11.81,0.74],
	[35.21,-7.85,0.63],[35.21,-33.54,0.63],[15.97,-28.69,0.74],[16.01,-12.42,0.75],
	[-4.4,26.7,0.45],[-6.15,21.34,0.45],[2.33,22.07,0.45],[0.58,16.71,0.45],
	[14.6,18.14,0.45],[16.65,12.89,0.45],
	[-43.18,-29.84,0.65],[-43.18,-21.46,0.65],[-20.23,-20.27,0.65],[-43.19,-19.88,0.65],
	[-20.22,-16.13,0.65],[-20.23,-21.86,0.65],[-20.23,-29.84,0.65],[-43.19,-16.13,0.65],
]
const FERRIS_SCENE=preload("res://island/rides/ferris_wheel.glb")
const FERRIS_POS=Vector3(230.0,0.0,-158.0)
const FERRIS_SCALE=0.90
const FERRIS_YAW=PI*0.5
const FERRIS_LEGS=[
	[-6.14,-6.17],[-10.37,-8.4],[-6.13,-3.02],[-10.37,-2.95],
	[10.37,-8.4],[6.14,-6.17],[10.37,-2.95],[6.13,-3.02],
	[-10.37,8.4],[-6.14,6.17],[-10.37,2.95],[-6.13,3.02],
	[6.14,6.17],[10.37,8.4],[6.13,3.02],[10.37,2.95],
]
var coaster_root:Node3D
var coaster_anim:AnimationPlayer
var ferris_root:Node3D
var fountain_jets=[]
var park=preload("res://island/nature_park.gd").new()
const NaturePark=preload("res://island/nature_park.gd")
const EXT_TREE_NEAR=48.0
var _ext_tree_batches={}
var _ext_tree_meshes={}
var _ext_tree_mats={}
var _ext_tree_rng=RandomNumberGenerator.new()
var _ext_near:Array[MultiMeshInstance3D]=[]
var _ext_far:Array[MultiMeshInstance3D]=[]
var _ext_shadows:Array[MultiMeshInstance3D]=[]
var _coast_tiles={}
var _coast_objs:Array[MultiMeshInstance3D]=[]
var _coaster_meshes:Array[MeshInstance3D]=[]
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
	_flush_ext_trees(kit.node)
	for child in kit.node.get_children():
		if child is MultiMeshInstance3D and not child.name.begins_with("ExtTrees_") and not child.name.begins_with("ExtTreeShadow_"):
			child.visibility_range_end=0.0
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
			return "Coaster train speeds up • hold on"
		"club":
			club_boost=6.0
			return "Club NOVA • dance floor is live"
	return ""

# Nearest ride key within reach of a world position, or "" when out of range.
# Roller coaster boarding is strictly limited to standing near one of the actual coaster carts
# (up on the station platform when the train is present), never the outer structure or ground gate.
func nearest_ride(pos:Vector3)->String:
	var best=""; var best_d=Map.RIDE_RANGE
	for key in Map.RIDES:
		if key=="coaster":continue
		var rp:Vector3=Map.RIDES[key]
		var d=Vector2(pos.x-rp.x,pos.z-rp.z).length()
		if d<best_d:best_d=d; best=key
	# Allow boarding directly from the Ferris wheel front apron/queue.
	var df=Vector2(pos.x-FERRIS_POS.x,pos.z-FERRIS_POS.z).length()
	if df<23.0 and (best=="" or df<best_d):
		best="ferris"
		best_d=df
	if near_coaster_cart(pos):
		return "coaster"
	return best

func coaster_lead_cart()->Node3D:
	return coaster_root.find_child("Dummy008",true,false) as Node3D if is_instance_valid(coaster_root) else null

func coaster_carts()->Array:
	var out=[]
	if not is_instance_valid(coaster_root):return out
	for nm in ["Dummy008","Dummy009","Dummy010"]:
		var n=coaster_root.find_child(nm,true,false) as Node3D
		if n:out.append(n)
	return out

func near_coaster_cart(pos:Vector3)->bool:
	var world_y=(game.ground+pos.y) if game else pos.y
	var p3=Vector3(pos.x,world_y,pos.z)
	for cart in coaster_carts():
		var cp:Vector3=cart.global_position
		if absf(cp.y-world_y)<=2.8 and cp.distance_to(p3)<=4.5:
			return true
	return false

func lowest_ferris_cabin()->Node3D:
	var best:Node3D=null
	var best_y:=1e20
	for cab in ferris_cabins:
		if not is_instance_valid(cab):continue
		if cab.global_position.y<best_y:
			best_y=cab.global_position.y
			best=cab
	return best

# Island-side E interaction: claims a flagged plot, boards rides, or boosts them. Runs before
# main.gd handles the same key, so a nearby plot/ride always wins over vehicles.
func _input(e):
	if not (e is InputEventKey) or not e.pressed or e.echo:return
	if e.keycode!=KEY_E or not game:return
	if game.paused or game.driving or game.city.body.down or (game.has_method("riding") and game.riding()):return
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
	if ride=="coaster" or ride=="ferris":
		if game.ride.start(game,ride):
			get_viewport().set_input_as_handled()
		return
	if ride!="":
		_notice(use_ride(ride))
		get_viewport().set_input_as_handled()

func _notice(msg:String):
	if game.has_method("tell"):game.tell(msg)

func build(host,loading=null):
	game=host
	Map.builder=self
	name="SocialIsland"
	L.reset_props()
	_ext_tree_batches.clear()
	_ext_tree_rng.seed=4042026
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

	if loading:await loading.stage(6.,"Building Spawn Plaza")
	build_spawn_plaza(k_plaza)
	if loading:await loading.stage(9.,"Growing Nature Park")
	await park.build(self,k_park,loading)
	# Resume the island generator at the original post-park state so park
	# density changes never reshuffle props in other districts.
	rng.state=-6604453643748465938
	if loading:await loading.stage(40.,"Building the amusement park")
	build_amusement_park(k_amuse,rng)
	if loading:await loading.stage(45.,"Building the neighborhood")
	build_housing(k_house,rng)
	if loading:await loading.stage(51.,"Preparing the waterfront")
	dance_rings=L.Nova.build(k_club.node,L,game.hangouts)
	club_grounds(k_club)
	build_pool_resort(k_pool,rng)
	if loading:await loading.stage(56.,"Opening shops and cafés")
	build_shops(k_shop,rng)
	build_relax_zone(k_relax,rng)
	if loading:await loading.stage(62.,"Connecting the streets")
	build_roads_and_coast(k_env,rng)
	build_walkway_detail(k_env,rng)
	game.hangouts.reserve_gardens(plots.size())

	if loading:await loading.stage(68.,"Preparing island scenery")
	for kit in [k_env,k_plaza,k_park,k_amuse,k_house,k_club,k_pool,k_shop,k_relax]:
		kit.finish()
		_flush_ext_trees(kit.node)
	_flush_coast_rocks()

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

func _ensure_ext_tree_assets(species:int):
	if _ext_tree_meshes.has(species):return
	var scene:PackedScene=NaturePark.MODELS[species]
	var obj=scene.instantiate()
	_ext_tree_meshes[species]=[obj.get_node("CrownNear").mesh,obj.get_node("CrownFar").mesh]
	obj.free()
	_ext_tree_mats[species]=NaturePark.tree_material(species)

func _add_ext_tree(k,x:float,z:float,h:float,species:int):
	var w_mult=[1.0,0.96,0.72,0.80][species]
	var h_scale=[1.42,1.26,1.0,1.15][species]
	var th=h*h_scale
	var w=th*w_mult*_ext_tree_rng.randf_range(0.90,1.08)
	var radius=maxf(0.28,w*[0.038,0.145,0.12,0.045][species])
	var depth=[0.045,th*0.01,0.028,0.035][species]
	var angle=_ext_tree_rng.randf_range(0.0,TAU)
	_solid_circle(k,x,z,radius,th*0.72)
	var xf=k.frame*Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(w,th,w)),Vector3(x,-depth,z))
	var tint=Color.from_hsv(_ext_tree_rng.randf_range(0.09,0.30),_ext_tree_rng.randf_range(0.0,0.13),_ext_tree_rng.randf_range(0.84,1.0))
	var bucket=_ext_tree_batches.get(k.node)
	if bucket==null:
		bucket={}
		_ext_tree_batches[k.node]=bucket
	if not bucket.has(species):bucket[species]=[]
	bucket[species].append([xf,tint])

func _flush_ext_trees(parent_node:Node3D):
	var bucket=_ext_tree_batches.get(parent_node)
	if bucket==null:return
	_ext_tree_batches.erase(parent_node)
	for species in bucket:
		_ensure_ext_tree_assets(species)
		var batch:Array=bucket[species]
		if batch.is_empty():continue
		var lo=Vector3(1e9,1e9,1e9)
		var hi=Vector3(-1e9,-1e9,-1e9)
		for item in batch:
			var o:Vector3=item[0].origin
			lo=lo.min(o)
			hi=hi.max(o)
		var origin=(lo+hi)*0.5
		origin.y=0.0
		var box=AABB(lo-origin-Vector3(18,2,18),(hi-lo)+Vector3(36,34,36))
		for lod in 2:
			var m=MultiMesh.new()
			m.transform_format=MultiMesh.TRANSFORM_3D
			m.use_colors=true
			m.mesh=_ext_tree_meshes[species][lod]
			m.instance_count=batch.size()
			for i in batch.size():
				var xf:Transform3D=batch[i][0]
				xf.origin-=origin
				m.set_instance_transform(i,xf)
				m.set_instance_color(i,batch[i][1])
			var obj=MultiMeshInstance3D.new()
			obj.multimesh=m
			obj.material_override=_ext_tree_mats[species]
			obj.position=origin
			obj.name="ExtTrees_%d_%d"%[species,lod]
			obj.custom_aabb=box
			obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod==0:
				obj.visibility_range_end=EXT_TREE_NEAR
				_ext_near.append(obj)
			else:
				var shadow=MultiMeshInstance3D.new()
				shadow.name="ExtTreeShadow_%d"%species
				shadow.position=origin
				shadow.multimesh=m
				shadow.material_override=_ext_tree_mats[species]
				shadow.custom_aabb=box
				shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				shadow.visibility_range_end=42.0
				parent_node.add_child(shadow)
				_ext_shadows.append(shadow)
				obj.visibility_range_begin=EXT_TREE_NEAR
				obj.visibility_range_end=320.0
				_ext_far.append(obj)
			parent_node.add_child(obj)

func _coast_cover(parent_node:Node3D,x:float,z:float):
	var key=Vector2i(floori(x/52.0),floori(z/52.0))
	if not _coast_tiles.has(key):
		var group=Kit.new(parent_node)
		group.node.name="CoastRocks_%d_%d"%[key.x,key.y]
		var origin=Vector3((key.x+0.5)*52.0,0.0,(key.y+0.5)*52.0)
		group.node.position=origin
		group.frame=Transform3D(Basis.IDENTITY,-origin)
		_coast_tiles[key]=group
	return _coast_tiles[key]

func _flush_coast_rocks():
	for group in _coast_tiles.values():
		group.finish()
		for obj in group.node.get_children():
			if obj is MultiMeshInstance3D:
				obj.visibility_range_end=115.0
				_coast_objs.append(obj)
	_coast_tiles.clear()

func apply_quality(q:int)->void:
	park.apply_quality(q)
	L.Nova.apply_quality(q)
	var near=[16.0,30.0,EXT_TREE_NEAR][q]
	var far=[150.0,220.0,320.0][q]
	var sh=[0.0,30.0,42.0][q]
	var rock_vr=[65.0,90.0,115.0][q]
	for obj in _ext_near:obj.visibility_range_end=near
	for obj in _ext_far:
		obj.visibility_range_begin=near
		obj.visibility_range_end=far
	for obj in _ext_shadows:
		obj.visible=q>0
		obj.visibility_range_end=sh
	for obj in _coast_objs:
		obj.visibility_range_end=rock_vr
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if q==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if coaster_root:
		var c_vr=[195.0,260.0,0.0][q]
		for ch in _coaster_meshes:
			ch.visibility_range_end=c_vr

func tree(k,x,z,h=7.2,_col="3d8a37",_trunk="6b482d",style=0):
	# Replace non-Nature-Park trees with green baked GLB species only (0=jungle, 1=banyan).
	# Ember (species 2, orange) is intentionally excluded.
	var species=0
	if style==1 and int(absf(x+z))%3==0:
		species=1
	elif absf(x)>130.0 and z<-70.0 and int(absf(x-z))%3==0:
		species=1
	_add_ext_tree(k,x,z,h,species)

func palm(k,x,z,h=8.8):
	# Replace non-Nature-Park palms with green stylized palm GLB (species 3).
	_add_ext_tree(k,x,z,h,3)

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
				bench(k,q.x,q.y,yaw,wood,metal,L.sidewalk_height(q))
				return

func bench(k,x,z,yaw,wood="a86c3e",metal="2a323b",floor_height=0.):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,floor_height,z))
	_solid_box(k,0.0,0.0,1.20,0.29,0.90+floor_height)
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

func umbrella(k,x,z,c1="f26e63",c2="fff6e6",floor_height=0.):
	_solid_circle(k,x,z,0.36,0.20+floor_height)
	k.put(x,0.08+floor_height,z,0.75,0.16,0.75,"595550","round")
	k.put(x,1.35+floor_height,z,0.09,2.7,0.09,"d8cfc0","round")
	k.put(x,2.48+floor_height,z,4.0,0.45,4.0,c1,"cap")
	k.put(x,2.60+floor_height,z,2.9,0.46,2.9,c2,"cap")
	k.put(x,2.72+floor_height,z,1.8,0.42,1.8,c1,"cap")
	k.put(x,2.96+floor_height,z,0.28,0.28,0.28,"f2d16b","orb")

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
	var by=L.sidewalk_height(Vector2(x,z))
	_solid_circle(k,x,z,0.26,5.6+by)
	k.put(x,by+0.20,z,0.52,0.40,0.52,"2a3038","round")
	k.put(x,by+0.48,z,0.34,0.20,0.34,"363e48","cap")
	k.put(x,by+2.55,z,0.16,4.4,0.16,"2e353f","round")
	k.put(x,by+4.70,z,0.44,0.12,0.44,"2a3038","round")
	k.put(x,by+5.02,z,0.52,0.54,0.52,"ffe8ad","lamp")
	for cs in [-0.26,0.26]:
		k.put(x+cs,by+5.02,z,0.05,0.58,0.05,"242930")
	k.put(x,by+5.38,z,0.78,0.22,0.78,"242930","cap")
	k.put(x,by+5.56,z,0.18,0.22,0.18,"d8b46d","orb")
	if real_light and game.cycle:
		game.cycle.add_lamp(self,Vector3(x,by+4.90,z))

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
	var by=L.sidewalk_height(Vector2(x,z))
	_solid_circle(k,x,z,0.18,0.98+by)
	k.put(x,by+0.34,z,0.30,0.68,0.30,"3a4048","round")
	k.put(x,by+0.72,z,0.40,0.16,0.40,"2e343c","round")
	k.put(x,by+0.86,z,0.30,0.24,0.30,col,"lit")

func rock(k,x,z,s=2.0,col="7f7e78"):
	if x< -12. and z< -34.:
		park.coast_rock(_coast_cover(k.node,x,z),x,z,s)
		return
	_solid_circle(k,x,z,s*0.66,s*0.66)
	_solid_circle(k,x+s*0.48,z-s*0.32,s*0.44,s*0.45)
	_solid_circle(k,x-s*0.42,z+s*0.30,s*0.37,s*0.36)
	k.put(x,s*0.30,z,s*1.55,s*0.72,s*1.28,col,"orb")
	k.put(x+s*0.48,s*0.20,z-s*0.32,s*0.95,s*0.50,s*0.92,shade_hex(col,-0.10),"orb")
	k.put(x-s*0.42,s*0.16,z+s*0.30,s*0.80,s*0.40,s*0.78,shade_hex(col,0.08),"orb")

func picnic_table(k,x,z,yaw=0.0,floor_height=0.):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,floor_height,z))
	_solid_box(k,0.0,0.0,1.15,0.97,0.78+floor_height)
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
	var by=L.sidewalk_height(Vector2(x,z))
	_solid_circle(k,x,z,0.36,1.20+by)
	k.put(x,by+0.55,z,0.62,1.1,0.62,col,"round")
	k.put(x,by+1.14,z,0.72,0.12,0.72,"2a323b","round")
	k.put(x,by+1.02,z,0.36,0.10,0.36,"8fa39a","round")

func cafe_table(k,x,z,yaw=0.0,col="f5efe4",leg="4a4640",seat="c9c1b1",floor_height=0.):
	k.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,floor_height,z))
	_solid_circle(k,0.0,0.0,0.75,0.79+floor_height)
	k.put(0,0.74,0,1.5,0.09,1.5,col,"round")
	k.put(0,0.38,0,0.14,0.72,0.14,leg,"round")
	k.put(0,0.06,0,0.86,0.12,0.86,leg,"round")
	for i in 3:
		var a=float(i)*TAU/3.0+0.4
		var cx=cos(a)*1.32; var cz=sin(a)*1.32
		var cyaw=atan2(-cos(a),-sin(a))
		_solid_box(k,cx,cz,0.31,0.32,1.01+floor_height,cyaw)
		var chair_root=Node3D.new()
		var rest_pos=k.frame*Vector3(cx,0.0,cz)
		chair_root.position=rest_pos
		k.node.add_child(chair_root)
		var ck=Kit.new(chair_root)
		ck.frame=Transform3D(k.frame.basis,Vector3.ZERO)
		ck.put(0.0,0.44,0.0,0.62,0.12,0.62,seat,"box",0.0,cyaw,0.0)
		ck.put(cos(a)*0.27,0.72,sin(a)*0.27,0.60,0.58,0.09,seat,"box",0.0,cyaw,0.0)
		for lx in [-0.22,0.22]:
			for lz in [-0.22,0.22]:
				ck.put(lx,0.20,lz,0.07,0.40,0.07,leg)
		var cnode=ck.finish()
		for mm in cnode.find_children("*","MultiMeshInstance3D",true,false):
			mm.visibility_range_end=70.0
		var to_table=(k.frame.basis*Vector3(-cos(a),0.0,-sin(a))).normalized()
		game.hangouts.add("Chair",k.frame,Vector3(cx,.50,cz),cyaw+PI,{
			"table_top_y":0.785,
			"table_edge_dist":0.57,
			"table_depth":1.50,
			"chair_node":chair_root,
			"chair_rest":rest_pos,
			"chair_dir":to_table,
		})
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

	# Imported 3D Roller Coaster (optimized runtime GLB from Pipeline/coaster.py)
	coaster_root=COASTER_SCENE.instantiate()
	coaster_root.name="RollerCoaster"
	coaster_root.position=COASTER_POS
	coaster_root.rotation.y=COASTER_YAW
	coaster_root.scale=Vector3.ONE*COASTER_SCALE
	add_child(coaster_root)
	# Disable shadow casting only on thin cross-ties (~85k tris) to halve coaster shadow cost.
	_coaster_meshes.clear()
	for ch in coaster_root.find_children("*","MeshInstance3D",true,false):
		if ch.name.begins_with("1A_track_LightBlue"):
			ch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_coaster_meshes.append(ch)
	coaster_anim=coaster_root.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if coaster_anim and coaster_anim.get_animation_list().size()>0:
		var anim_name=coaster_anim.get_animation_list()[0]
		var anim=coaster_anim.get_animation(anim_name)
		if anim:anim.loop_mode=Animation.LOOP_LINEAR
		coaster_anim.play(anim_name)
		coaster_anim.seek(0.0,true)
	k.frame=Transform3D(Basis(Vector3.UP,COASTER_YAW),COASTER_POS)
	for p in COASTER_PILLARS:
		_solid_circle(k,p[0],p[1],p[2],2.6)
	k.frame=Transform3D.IDENTITY

	# Imported 3D Ferris Wheel (optimized runtime GLB from Pipeline/ferris.py)
	ferris_root=FERRIS_SCENE.instantiate()
	ferris_root.name="FerrisWheel"
	ferris_root.position=FERRIS_POS
	ferris_root.rotation.y=FERRIS_YAW
	ferris_root.scale=Vector3.ONE*FERRIS_SCALE
	add_child(ferris_root)
	ferris_wheel=ferris_root.find_child("WheelHub",true,false) as Node3D
	ferris_cabins.clear()
	if ferris_wheel:
		for ch in ferris_wheel.get_children():
			if ch.name.begins_with("Gondola_"):
				ferris_cabins.append(ch)
	k.frame=Transform3D(Basis(Vector3.UP,FERRIS_YAW),FERRIS_POS)
	for leg in FERRIS_LEGS:
		_solid_circle(k,leg[0],leg[1],0.58,2.6)
	k.frame=Transform3D.IDENTITY
	var cab_cols=["ff627b","48c6f0","ffd447","73e6a0","b47bff","ff9950"]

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
	ride_gate(k,210.0,-158.0,-PI*0.5,"FERRIS WHEEL","2f7fd4","9fe6ff")
	ride_gate(k,86.0,-142.0,0.55,"SWING TOWER","8a3fb8","f0a6ff")
	ride_gate(k,155.0,-175.5,0.0,"ROLLER COASTER","d94141","ffd979")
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

# --- 5. Street furniture outside Club Nova ---
func club_grounds(k):
	for pt in [Vector2(143,2),Vector2(143,70),Vector2(256,8),Vector2(256,64)]:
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
	cafe.build(self,k,L)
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
	for pt in [Vector2(-82,158),Vector2(38,158),Vector2(80,158)]:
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
		if pt2.x!=-30:planter_pot(k,pt2.x,pt2.y,"c96e4b")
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
	# Flush, weathered cross planks over a continuous supporting beam.
	k.put(dr.get_center().x,.17,dr.get_center().y,dr.size.x,.34,dr.size.y,"684831")
	var boards=["ad7952","a8744c","b47f56","a57653","aa7750"]
	var step=dr.size.y/148.
	for i in 148:
		k.put(dr.get_center().x,L.DOCK_HEIGHT-.05,dr.position.y+(i+.5)*step,dr.size.x,.1,step-.009,boards[(i*37+i/7)%boards.size()])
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
		var lo=220.0; var hi=440.0 if dir.x<0. and dir.y<0. else 310.0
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
			else:
				var h=rng.randf_range(7.2,10.8)
				var tp=edge*0.96
				if (edge.x>=0. or edge.y>=-80.) and not Rect2(66,-256,142,78).has_point(tp):
					tree(k,tp.x,tp.y,h,"44913d","66482d",i%2)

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
		var lo=220.0; var hi=440.0 if dir.x<0. and dir.y<0. else 310.0
		for _j in 10:
			var mid=(lo+hi)*0.5
			if L.island_sdf(dir*mid)<0.0:lo=mid
			else:hi=mid
		var p2=dir*(lo-6.2)
		if L.DOCK_RECT.has_point(p2) or _road_sdf(p2)<2.2:continue
		if i%2==0:
			rock(k,p2.x,p2.y,rng.randf_range(1.2,2.4),"8f887e")
		else:
			var scale_factor=rng.randf_range(1.0,1.5)
			if p2.x< -12. and p2.y< -34.:park.coast_grass(k,p2.x,p2.y,scale_factor)
			else:bush(k,p2.x,p2.y,scale_factor,"3f7f38")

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
	var wm=game.world_manager if game else null
	var on_ferris=game and game.has_method("riding") and game.riding() and game.ride.kind=="ferris"
	var ferris_speed=0.11 if on_ferris else (0.18+(1.2 if ferris_boost>0.0 else 0.0))
	var carousel_speed=0.65+(2.4 if carousel_boost>0.0 else 0.0)
	if is_instance_valid(ferris_wheel) and (on_ferris or not wm or not wm.is_anim_sleeping(ferris_wheel)):
		ferris_wheel.rotation.z+=dt*ferris_speed
		for cab in ferris_cabins:cab.rotation.z=-ferris_wheel.rotation.z
	if is_instance_valid(carousel_rot) and (not wm or not wm.is_anim_sleeping(carousel_rot)):carousel_rot.rotation.y+=dt*carousel_speed
	if is_instance_valid(swing_rot) and (not wm or not wm.is_anim_sleeping(swing_rot)):swing_rot.rotation.y+=dt*1.05
	if is_instance_valid(boat_node) and (not wm or not wm.is_anim_sleeping(boat_node)):
		boat_node.position.y=L.BOAT_POS.y+sin(anim_time*1.3)*0.18
		boat_node.rotation.z=sin(anim_time*0.9)*0.035
		boat_node.rotation.x=cos(anim_time*0.7)*0.025
	if is_instance_valid(coaster_anim):
		coaster_anim.speed_scale=2.0 if coaster_boost>0.0 else 1.0
	if game and game.pos.distance_squared_to(L.Nova.ORIGIN)<65.*65.:
		for i in dance_rings.size():
			dance_rings[i].emission_energy_multiplier=1.+(.15+.21*club_boost)*(1.+sin(anim_time*3.4+i*1.8))
	if game and game.pos.distance_squared_to(Vector3.ZERO)<75.*75.:
		for i in fountain_jets.size():
			fountain_jets[i].scale.y=0.92+0.10*sin(anim_time*6.0+i)
