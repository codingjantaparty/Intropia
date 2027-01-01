extends RefCounted
const Terrain=preload("res://island/terrain.gd")
const Plan=preload("res://island/park_plan.gd")
const L=preload("res://island/layout.gd")
const Kit=preload("res://kit.gd")
const MODELS=[
	preload("res://island/trees/jungle.glb"),preload("res://island/trees/banyan.glb"),
	preload("res://island/trees/ember.glb"),preload("res://island/trees/palm.glb")]
const TARGET=[132,132,88,88]
const TILE=36.
const NEAR_RANGE=40.
const WOOD=["93542e","ae693a","ba7843","a16038","b57342"]
const MODELS_GROUND=preload("res://island/undergrowth/models.res")
const MOSS=10
const GRANITE=11
const STONE=12
const TUFTS=[1,2,2,3,7]
const FOREST=[3,3,4,6,6,7,8]
const BANK=[3,3,4,6,6,8]
const SUN=[1,4,5,7,8,9]
const ROCK_TINT=["fff6ed","e8e3dd","f1f4ea","e9e1d7","dddcd4"]
const GRASS_TINT=["d0e1bb","d6e8c9","bddace","e4eac3","bcd5ad"]
var plan=Plan.new()
var rng=RandomNumberGenerator.new()
var trees=[]
var counts=[0,0,0,0]
var host
var k
var tiles={}
var clear_spots=[]
var groundcover={}
var forest_near:Array[MultiMeshInstance3D]=[]
var forest_far:Array[MultiMeshInstance3D]=[]
var forest_shadows:Array[MultiMeshInstance3D]=[]
var understory_rocks:Array[MultiMeshInstance3D]=[]
var understory_grass:Array[MultiMeshInstance3D]=[]
var cliff_objs:Array[MultiMeshInstance3D]=[]

func build(builder,kit,loading=null):
	host=builder
	k=kit
	rng.seed=772031
	register_meshes()
	for spec in Plan.BRIDGES:bridge(spec)
	gazebo()
	social_spaces()
	cliff()
	await forest(loading)
	if loading:await loading.stage(24.)
	await scatter(loading)
	if loading:await loading.stage(33.)
	draw_forest()
	if loading:await loading.stage(36.)
	await shade_ground(loading)
	# The builder owns the static geometry after batching.
	host=null
	k=null
	tiles.clear()
	groundcover.clear()

func pick(values):
	return values[rng.randi_range(0,values.size()-1)]

func unit(a):
	return Vector2(cos(a),sin(a))

func at(p,y=0.):
	return Vector3(p.x,y,p.y)

func frame(p,yaw=0.):
	return Transform3D(Basis(Vector3.UP,yaw),at(p))

func register_meshes():
	if Kit.meshes.has("park_roof"):return
	for key in ["park_roof","park_octagon"]:
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.roughness=.92
		var drum=CylinderMesh.new()
		drum.radial_segments=8
		drum.rings=1
		drum.height=1.
		if key=="park_roof":drum.top_radius=.01
		drum.material=mat
		Kit.meshes[key]=drum

	# The shared atlas keeps all nine original, double-sided grass sprays
	# on one material. Rocks retain their separate base and normal maps.
	var grass=ShaderMaterial.new()
	grass.shader=preload("res://island/undergrowth/grass.gdshader")
	grass.set_shader_parameter("atlas",preload("res://island/undergrowth/grass.png"))
	const ALBEDOS=[preload("res://island/undergrowth/moss.jpg"),preload("res://island/undergrowth/rock.jpg"),preload("res://island/undergrowth/stone.jpg")]
	const NORMALS=[null,preload("res://island/undergrowth/rock_normal.png"),preload("res://island/undergrowth/stone_normal.png")]
	for id in MODELS_GROUND.get_item_list():
		var mesh=MODELS_GROUND.get_item_mesh(id)
		if id<MOSS:
			mesh.surface_set_material(0,grass)
		else:
			var mat=StandardMaterial3D.new()
			mat.albedo_texture=ALBEDOS[id-MOSS]
			mat.vertex_color_use_as_albedo=true
			mat.roughness=.94
			mat.metallic_specular=.18
			if NORMALS[id-MOSS]:
				mat.normal_enabled=true
				mat.normal_texture=NORMALS[id-MOSS]
				mat.normal_scale=.64
			mesh.surface_set_material(0,mat)
		Kit.meshes[MODELS_GROUND.get_item_name(id)]=mesh

func bridge(spec):
	var origin=spec[0]
	var yaw=spec[1]
	var half=spec[2]
	var width=spec[3]
	k.frame=frame(origin,yaw)
	var count=int(half*6)
	for i in count:
		var x=-half+(i+.5)/3.
		var y=.048+.49*(1.-pow(x/half,2))
		k.put(x,y-.075,0,.331,.15,width*2+.25,pick(WOOD),"box",0,0,-.98*x/(half*half))
		for side in [-1.,1.]:
			k.put(x,y+.006,side*(width-.26),.045,.012,.045,"493427","round")
	for side in [-1.,1.]:
		var z=side*width
		var prev=Vector3.ZERO
		for i in 13:
			var x=lerpf(-half,half,i/12.)
			var y=.048+.49*(1.-pow(x/half,2))
			var base=Vector3(x,y,z)
			k.put(x,y+.52,z,.17,1.22,.17,"653820")
			k.put(x,y+1.16,z,.235,.075,.235,"d29456")
			if i%6==0:k.put(x,y+1.27,z,.14,.17,.14,"ffe3a6","lamp")
			if i:
				for h in [-.11,.42,1.02]:
					k.bar(prev+Vector3.UP*h,base+Vector3.UP*h,.16 if h!=.42 else .083,"6e3b25" if h<.8 else "bf7e44")
			prev=base
		host._solid_seg(k,Vector3(-half,0,z),Vector3(half,0,z),.105,1.7)
	k.frame=Transform3D.IDENTITY

func gazebo():
	var g=Plan.GAZEBO
	k.frame=frame(g)
	k.put(0,.052,0,13.5,.245,13.5,"794023","park_octagon")
	k.put(0,.008,0,14.5,.14,14.5,"865330","park_octagon")
	for i in range(-16,17):
		var x=i*.37
		var span=minf(6.18,8.73-absf(x))
		k.put(x,.16,0,.365,.04,span*2,pick(WOOD))
	# Shingle courses, beams, braces and hanging lanterns.
	for j in 7:
		var f=j/7.
		var diam=16.4*(1.-f)
		var h=(1.-f)*4.12
		k.put(0,4.28+f*4.43+h*.5,0,diam,h,diam,"9a5028" if j%2==0 else "b56631","park_roof")
	k.put(0,8.77,0,.24,.95,.24,"683721","round")
	k.put(0,9.27,0,.35,.43,.35,"deb271","orb")
	for j in 8:
		var p=unit((j+.5)*PI/4.)*5.72
		var q=unit((j+1.5)*PI/4.)*5.72
		host._solid_circle(k,p.x,p.y,.24,4.35)
		k.put(p.x,2.27,p.y,.39,4.36,.39,"6d351f","round")
		k.put(p.x,.45,p.y,.54,.54,.54,"a6693b","round")
		k.bar(at(p,4.2),at(q,4.2),.34,"562e22")
		k.bar(at(p,3.15),at(p.lerp(q,.25),4.2),.17,"854622")
		k.bar(at(q,3.15),at(q.lerp(p,.25),4.2),.17,"854622")
		var lamp=(p+q)*.5
		k.put(lamp.x,3.82,lamp.y,.044,.58,.044,"3b302c")
		k.put(lamp.x,3.47,lamp.y,.35,.5,.35,"ffd698","lamp")
		for h in [3.18,3.74]:k.put(lamp.x,h,lamp.y,.47,.08,.47,"462c22")
		var tip=unit(j*PI/4.)*8.15
		k.bar(at(tip,4.33),Vector3(0,8.82,0),.145,"edaa61")
	k.frame=Transform3D.IDENTITY
	for j in 24:
		k.put(g.x-5.1-.37*j,.11,g.y,.364,.14,4.05,pick(WOOD))
	for i in [-1.,1.]:
		for j in 4:
			var x=g.x-7.2-j*2.19
			k.put(x,.58,g.y+i*1.98,.17,1.22,.17,"71422a")
		var p=g+Vector2(0,4.5*i)
		host.bench(k,p.x,p.y,0. if i>0 else PI,"af6837","542e21",.18)
		L.add_prop_segment(g+Vector2(-7.,i*2.),g+Vector2(-14.,i*2.),.09,1.18)
		k.bar(at(g+Vector2(-7.,i*2.),1.1),at(g+Vector2(-14.,i*2.),1.1),.135,"995633")

func ring(p,radius,count,floor_height=0.):
	for i in count:
		var angle=TAU*i/count
		var q=p+unit(angle)*radius
		host.bench(k,q.x,q.y,atan2(cos(angle),sin(angle)),"af7648","533b2b",floor_height)

func social_spaces():
	var g=Plan.BANYAN
	var by=Terrain.height(g)
	plant(g,1,23.8)
	# A low stone circle with radial joints and an open root well.
	for row in 5:
		var r=6.4+row*1.55
		var count=32+8*row
		for j in count:
			var a=(j+.5*(row%2))*TAU/count
			var q=g+unit(a)*r
			k.put(q.x,by+.008,q.y,1.59,.046,TAU*r/count*1.026,pick(["b69a76","ac906f","c6aa89","c2a582"]),"box",0,-a)
	ring(g,10.8,8,by)
	var ny=Terrain.height(Plan.NORTH)
	ring(Plan.NORTH,6.45,6,ny)
	k.put(Plan.NORTH.x,ny+.045,Plan.NORTH.y,5.1,.09,5.1,"a88c72","round")
	plant(Plan.NORTH,1,12.4)
	for j in 2:
		var p=Plan.PICNIC+Vector2(-5.+j*10.,3.-j*6.)
		host.picnic_table(k,p.x,p.y,-.54+j*.87,Terrain.height(p))
	for j in 4:
		var p=Plan.TERRACE+Vector2(-5.+10.*(j%2),-5.+floor(j/2.)*10.)
		var ty=Terrain.height(p)
		host.cafe_table(k,p.x,p.y,j*.83,"f1d19c","4e392a","edb674",ty)
		host.umbrella(k,p.x,p.y,"f6b966" if j%2 else "eee4cc","fff4df",ty)
	for delta in [-1.,1.]:
		var bp=Vector2(Plan.TERRACE.x+delta*9.5,Plan.TERRACE.y)
		host.bench(k,bp.x,bp.y,delta*PI/2,"a86c3e","2a323b",Terrain.height(bp))
	for spot in Plan.SECLUDED:
		host.bench(k,spot.x,spot.y,PI if spot.y> -100. else 0.,"a86c3e","2a323b",Terrain.height(spot))
		clear_spots.append(spot)
	for spot in Plan.BANK_SEATS:
		host.bench(k,spot.x,spot.y,PI if spot.y< -190. else 0.,"a86c3e","2a323b",Terrain.height(spot))
		clear_spots.append(spot)

func cliff():
	# Raised stone shoulders flank a bare central chute for the future falls.
	var f=Plan.FALLS
	var cg=Kit.new(k.node)
	cg.node.name="CliffRocks"
	var corigin=Vector3(f.x,0.,f.y)
	cg.node.position=corigin
	cg.frame=Transform3D(Basis.IDENTITY,-corigin)
	for row in 3:
		for col in range(-4,5):
			if abs(col)<1 and row>0:continue
			var x=f.x+col*4.8+rng.randf_range(-1.,1.)
			var z=f.y-8.+row*4.3+abs(col)*1.25
			var h=19.5-abs(col)*1.55-row*2.35+rng.randf_range(-1.7,1.7)
			var size=rng.randf_range(6.5,8.3)
			# Interlock ledges at natural proportions instead of stretching
			# a single field stone over the whole cliff face.
			var tint=pick(ROCK_TINT)
			var yaw=rng.randf_range(0,TAU)
			var layers=ceili(h/(size*.61))
			var step=h/layers
			for j in layers:
				var kind=GRANITE if (col+row+j)%3!=0 else STONE
				var key=MODELS_GROUND.get_item_name(kind)
				var d=size*(1.19-.22*j/layers)
				cg.put(x+sin(yaw+j)*.55,step*(j-.31),z-j*.53,d,step*2.2,d,tint,key,.04,yaw+2.4*j,.022*col)
			cg.put(x,h-size*.19,z-layers*.5,size*.94,size*.78,size*.87,"e3e3ce",MODELS_GROUND.get_item_name(MOSS),.04,yaw,.035*col)
			L.add_prop_circle(Vector2(x,z),size*.44,h)
	cg.finish()
	for obj in cg.node.get_children():
		if obj is MultiMeshInstance3D:
			obj.visibility_range_end=260.
			cliff_objs.append(obj)
	for i in 4:
		var p=Plan.LOOKOUT+Vector2(-3.,-3.+2.*i)
		k.put(p.x,.56,p.y,.15,1.12,.15,"693f2a")
	var a=Plan.LOOKOUT+Vector2(-3.,-3.)
	var b=Plan.LOOKOUT+Vector2(-3.,3.)
	k.bar(at(a,1.),at(b,1.),.14,"ad6a36")
	L.add_prop_segment(a,b,.08,1.1)

func plant(p,type,h):
	var w=h*[1.,1.,.72,.79][type]*rng.randf_range(.87,1.1)
	var radius=w*[.034,.156,.127,.042][type]
	var angle=rng.randf_range(0,TAU)
	var depth=[.045,h*.008,h*.028,.035][type]
	var y=Terrain.height(p)
	# Keep trunks upright, sinking the uphill root flare into the grade.
	depth+=minf(.15,radius*(1.-Terrain.normal(p).y)*2.)
	var xf=Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(w,h,w)),at(p,y-depth))
	var tint=Color.from_hsv(rng.randf_range(.09,.3),rng.randf_range(0.,.13),rng.randf_range(.84,1.))
	var tile=Vector3i(floori(p.x/TILE),type,floori(p.y/TILE))
	if not tiles.has(tile):tiles[tile]=[]
	tiles[tile].append([xf,tint])
	counts[type]+=1
	trees.append([p,type,h,w])
	L.add_prop_circle(p,radius,y+h*.72)

func available(p,margin):
	if p.x> -16 or p.x< -276 or p.y< -266 or p.y> -43:return false
	if p.x< -161 and p.y> -80:return false
	if L.island_sdf(p)>-14. or host._road_sdf(p)<4.+margin:return false
	if Plan.DECK.grow(margin+1.).has_point(p):return false
	if plan.trail_distance(p)<margin or plan.in_bed(p):return false
	for pad in Plan.CLEARINGS:
		if p.distance_to(pad[0])<pad[1]+margin:return false
	for spot in clear_spots:
		if p.distance_to(spot)<2.65+margin:return false
	return L.prop_normal(at(p),maxf(.32,margin))==Vector3.ZERO

func forest(loading):
	for spec in Plan.ISLETS:plant(spec[0],0 if spec[1]>5 else 3,spec[1]*1.72)
	var groves=[Vector2(-261,-195),Vector2(-167,-252),Vector2(-192,-156),Vector2(-117,-72),Vector2(-44,-116),Vector2(-86,-224),Vector2(-238,-99),Vector2(-267,-229),Vector2(-102,-137)]
	var banyans=[Vector2(-224,-133),Vector2(-170,-88),Vector2(-135,-240),Vector2(-225,-225),Vector2(-48,-199),Vector2(-115,-81),Vector2(-192,-166)]
	# Priority species first. A fixed seed keeps the layout identical on every peer.
	for type in [3,2,1,0]:
		var attempts=0
		while counts[type]<TARGET[type] and attempts<5500:
			if loading and attempts%32==0:await loading.stage(10.+13.*trees.size()/440.)
			attempts+=1
			var p=Vector2(rng.randf_range(-273.,-18.),rng.randf_range(-264.,-51.))
			if type==3 and attempts<650:
				if rng.randf()<.55:
					var seg=pick(plan.edges)
					p=seg[0]+unit(rng.randf_range(0,TAU))*rng.randf_range(3.,12.)
				else:
					var pad=pick(Plan.CLEARINGS.slice(1))
					p=pad[0]+unit(rng.randf_range(0,TAU))*(pad[1]+rng.randf_range(1.,9.))
			elif type==2 and attempts<750:
				p=pick(groves)+unit(rng.randf_range(0,TAU))*rng.randf_range(1.,23.)
			elif type==1 and attempts<850:
				p=pick(banyans)+unit(rng.randf_range(0,TAU))*rng.randf_range(9.,47.)
			var h=rng.randf_range([11.,10.,7.,9.][type],[19.,16.,12.,16.][type])
			var gap=[1.75,3.5,2.7,1.2][type]
			if not available(p,gap):continue
			if type!=3 and p.distance_to(Plan.BANYAN)<21.:continue
			if p.x< -42. and p.x> -67. and absf(p.y+183.)<10.:continue
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,Plan.LOOKOUT,Plan.FALLS))<7.:continue
			if type==1 and plan.trail_distance(p)<h*.36:continue
			if plan.shore_distance(p)<gap+.8:continue
			var room=true
			for tree in trees:
				var min_space=6.9 if tree[1]!=3 and type!=3 else 4.6
				if tree[1]==type and type in [2,3]:min_space=9.5
				if attempts>2800:min_space*=.74
				if p.distance_squared_to(tree[0])<min_space*min_space:
					room=false
					break
			if room:plant(p,type,h)
		assert(counts[type]==TARGET[type],"Insufficient clear ground for forest")

static func tree_material(species):
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://island/trees/canopy.gdshader")
	const LEAVES=[preload("res://island/trees/jungle_leaves.png"),preload("res://island/trees/banyan_leaves.png"),
		preload("res://island/trees/ember_leaves.png"),preload("res://island/trees/palm_leaves.png")]
	const BARK=[preload("res://island/trees/jungle_bark.jpg"),preload("res://island/trees/banyan_bark.jpg"),
		preload("res://island/trees/ember_bark.jpg"),LEAVES[3]]
	mat.set_shader_parameter("leaves",LEAVES[species])
	mat.set_shader_parameter("bark",BARK[species])
	mat.set_shader_parameter("shade",Color(["183c28","163922","83331b","1f4525"][species]))
	mat.set_shader_parameter("sunlit",Color(["73a443","7baa4e","e08b38","94b942"][species]))
	mat.set_shader_parameter("midpoint",[.24,.34,.47,.37][species])
	mat.set_shader_parameter("cutoff",[.19,.32,.22,.31][species])
	return mat

func draw_forest():
	var meshes=[]
	var materials=[]
	for scene in MODELS:
		var obj=scene.instantiate()
		var pair=[obj.get_node("CrownNear").mesh,obj.get_node("CrownFar").mesh]
		materials.append(tree_material(meshes.size()))
		meshes.append(pair)
		obj.free()
	for tile in tiles:
		var batch=tiles[tile]
		var origin=Vector3((tile.x+.5)*TILE,0,(tile.z+.5)*TILE)
		for lod in 2:
			var m=MultiMesh.new()
			m.transform_format=MultiMesh.TRANSFORM_3D
			m.use_colors=true
			m.mesh=meshes[tile.y][lod]
			m.instance_count=batch.size()
			for i in batch.size():
				var xf=batch[i][0]
				xf.origin-=origin
				m.set_instance_transform(i,xf)
				m.set_instance_color(i,batch[i][1])
			var obj=MultiMeshInstance3D.new()
			obj.multimesh=m
			obj.material_override=materials[tile.y]
			obj.position=origin
			obj.name="Forest_%d_%d_%d_%d"%[tile.x,tile.z,tile.y,lod]
			# Tile bounds handle frustum culling. Both LODs use the same bounds
			# so a threshold crossing can never leave an empty tile.
			obj.custom_aabb=AABB(Vector3(-32,-1,-32),Vector3(64,28,64))
			obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod==0:
				obj.visibility_range_end=NEAR_RANGE
				forest_near.append(obj)
			else:
				# The shadow pass only needs the silhouette. Share the light
				# mesh and instance buffer between the sun and distant views.
				var shadow=MultiMeshInstance3D.new()
				shadow.name="CanopyShadow_%d_%d_%d"%[tile.x,tile.z,tile.y]
				shadow.position=origin
				shadow.multimesh=m
				shadow.material_override=materials[tile.y]
				shadow.custom_aabb=obj.custom_aabb
				shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				shadow.visibility_range_end=42.
				k.node.add_child(shadow)
				forest_shadows.append(shadow)
				obj.visibility_range_begin=NEAR_RANGE
				obj.visibility_range_end=320.
				forest_far.append(obj)
			k.node.add_child(obj)

func shade_ground(loading):
	# Soft ambient shade stays at the tree bases beyond the sun shadow range.
	var ground=host.get_parent().get_node("IslandGround")
	var atlas=Image.create(300,300,false,Image.FORMAT_R8)
	for i in trees.size():
		if loading and i%64==0:await loading.stage(36.+3.*i/trees.size())
		var tree=trees[i]
		var center=tree[0]+Vector2(300,300)
		var radius=tree[3]*[.58,.6,.86,.36][tree[1]]
		for y in range(maxi(0,floori(center.y-radius)),mini(300,ceili(center.y+radius))):
			for x in range(maxi(0,floori(center.x-radius)),mini(300,ceili(center.x+radius))):
				var d=Vector2(x+.5,y+.5).distance_to(center)/radius
				if d>=1.:continue
				var shade=(1.-smoothstep(0.,1.,d))*.65+.3*exp(-d*10.)
				var prior=atlas.get_pixel(x,y).r
				atlas.set_pixel(x,y,Color(prior+shade*(1.-prior),0,0))
	ground.material_override.set_shader_parameter("grove_shade",ImageTexture.create_from_image(atlas))

func cover(p):
	var key=Vector2i((p/52.).floor())
	if not groundcover.has(key):
		var group=Kit.new(k.node)
		group.node.name="Understory"
		var origin=Vector3((key.x+0.5)*52.,0.,(key.y+0.5)*52.)
		group.node.position=origin
		group.frame=Transform3D(Basis.IDENTITY,-origin)
		groundcover[key]=group
	return groundcover[key]

func tuft(batch,p,id,s,yaw,tint):
	var key=MODELS_GROUND.get_item_name(id)
	var basis=Basis(Quaternion(Vector3.UP,Terrain.normal(p)))*Basis(Vector3.UP,yaw)
	batch.add(key,Transform3D(basis.scaled(Vector3.ONE*s),at(p,Terrain.height(p)-.021*s)),tint)

func patch(p,palette,scale,count):
	# Clumps of related plants read as one patch. Neighbouring sprays vary
	# in angle and size. Leave the dry beds, deck and worn trail surface bare.
	var species=pick(palette)
	var tint=pick(GRASS_TINT)
	var angle=rng.randf_range(0.,TAU)
	for i in count:
		var q=p+unit(angle+i*2.4)*sqrt(float(i))*.39*scale
		if plan.in_bed(q) or Plan.DECK.grow(.5).has_point(q):continue
		var id=species if i%3!=1 else pick(palette)
		var s=scale*rng.randf_range(.78,1.27)
		var radius=MODELS_GROUND.get_item_mesh(id).get_aabb().size.x*s*.48
		if plan.trail_distance(q)<radius:continue
		tuft(cover(q),q,id,s,rng.randf_range(0.,TAU),tint)

func place_rock(batch,p,size,id,yaw,tint):
	var key=MODELS_GROUND.get_item_name(id)
	# The baked models have a unit footprint and rest on y=0. Sink the
	# uneven undersides just into the turf without burying their texture.
	var depth=.11 if id!=MOSS else .065
	var height=MODELS_GROUND.get_item_mesh(id).get_aabb().size.y
	var base=Terrain.height(p)
	var basis=Basis(Quaternion(Vector3.UP,Terrain.normal(p)))*Basis(Vector3.UP,yaw)
	batch.add(key,Transform3D(basis.scaled(Vector3.ONE*size),at(p,base-size*depth)),tint)
	L.add_prop_circle(p,size*.43,base+size*(height-depth))

func stone(p,size,id):
	place_rock(cover(p),p,size,id,rng.randf_range(0.,TAU),pick(ROCK_TINT))

func coast_rock(batch,x,z,size):
	place_rock(batch,Vector2(x,z),size*1.44,pick([GRANITE,STONE,MOSS]),rng.randf_range(0.,TAU),pick(ROCK_TINT))

func coast_grass(batch,x,z,size):
	for i in 3:
		var p=Vector2(x,z)+unit(i*TAU/3.)*size*.36
		tuft(batch,p,pick(SUN),size,rng.randf_range(0.,TAU),pick(GRASS_TINT))

func scatter(loading):
	# Moss grows around the shaded, future waterline. Leave gaps where
	# players can walk up to the bank from the trail and both bridges.
	for i in range(0,plan.edges.size(),2):
		var edge=plan.edges[i]
		var p=edge[0]
		var n=(edge[1]-p).orthogonal().normalized()
		if plan.in_bed(p+n):n=-n
		p+=n*1.65
		if not available(p,1.) or i%17<4:continue
		var size=rng.randf_range(1.2,2.65)
		if plan.trail_distance(p)<size*.55:continue
		stone(p,size,pick([MOSS,MOSS,GRANITE,STONE]))
		var q=p+n*(size*.53+.24)
		if available(q,.44):patch(q,BANK,1.16,6)
	for pad in Plan.ISLETS:
		for i in 8:
			var p=pad[0]+unit(i*PI/4.)*(pad[1]-.94)
			if i%3:patch(p,BANK,.94,4)
			else:stone(p,1.48,pick([MOSS,STONE]))
	for pad in Plan.CLEARINGS:
		for i in 26:
			var p=pad[0]+unit(TAU*i/26.)*(pad[1]+rng.randf_range(.68,1.3))
			if available(p,.52):patch(p,TUFTS,1.08,5)
	for i_tree in trees.size():
		if loading and i_tree%24==0:await loading.stage(25.+4.*i_tree/trees.size())
		var tree=trees[i_tree]
		var pos=tree[0]
		var palette=SUN if tree[1]==2 else FOREST
		for i in 5:
			var p=pos+unit(rng.randf_range(0.,TAU))*rng.randf_range(1.45,5.9)
			if not available(p,.88):continue
			if i==0 and rng.randf()<.42:
				stone(p,rng.randf_range(.54,1.67),pick([MOSS,MOSS,STONE,GRANITE]))
			else:patch(p,palette,rng.randf_range(.86,1.47),rng.randi_range(3,6))
		if tree[1]==1 and rng.randf()<.6:
			var p=pos+Vector2(3.,0)
			if available(p,1.5):
				var end=p+Vector2(1.38,.64)
				var fork=p+Vector2(.8,.34)
				var tip=p+Vector2(1.24,-.22)
				cover(p).bar(at(p,Terrain.height(p)+.14),at(end,Terrain.height(end)+.09),.19,"664023","round")
				cover(p).bar(at(fork,Terrain.height(fork)+.11),at(tip,Terrain.height(tip)+.07),.09,"6c492b","round")
	for j in plan.trails.size():
		if loading:await loading.stage(29.+2.*j/plan.trails.size())
		var trail=plan.trails[j]
		var line=trail[0]
		for i in range(1,line.size()):
			var n=(line[i]-line[i-1]).orthogonal().normalized()
			for side in [-1.,1.]:
				if rng.randf()<.26:continue
				var p=line[i]+n*side*(trail[1]+rng.randf_range(.55,1.35))
				if not available(p,.38):continue
				patch(p,TUFTS,rng.randf_range(.83,1.15),rng.randi_range(2,5))
				if rng.randf()<.13:
					var q=p+n*side*.95
					if available(q,.64):stone(q,rng.randf_range(.42,1.15),pick([STONE,STONE,MOSS]))
	for i in 14:
		var q=Plan.BANYAN+unit(i*TAU/14.)*4.96
		if i%3!=1:patch(q,FOREST,.95,5)
		else:stone(q,.95,MOSS)
	# A broken natural rim inside the existing north/west shoreline.
	for i in 148:
		if i<140:
			var p=Vector2(-273.+i*1.78,-264.+rng.randf_range(-1.,1.))
			if available(p,.82):stone(p,rng.randf_range(1.7,3.65),pick([GRANITE,GRANITE,STONE]))
		var q=Vector2(-274.+rng.randf_range(-.9,.9),-263.+i*1.22)
		if available(q,.82):stone(q,rng.randf_range(1.68,3.45),pick([GRANITE,STONE]))
	if loading:await loading.stage(32.)
	for group in groundcover.values():
		group.finish()
		for obj in group.node.get_children():
			var rock=obj.multimesh.mesh.resource_name.begins_with("forest_")
			obj.visibility_range_end=115. if rock else 72.
			if rock:understory_rocks.append(obj)
			else:
				obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				understory_grass.append(obj)

func apply_quality(q:int)->void:
	var near=[12.,24.,NEAR_RANGE][q]
	var far=[96.,190.,320.][q]
	var sh=[0.,30.,42.][q]
	var rock_vr=[52.,84.,115.][q]
	var grass_vr=[28.,48.,72.][q]
	var cliff_vr=[120.,180.,260.][q]
	for obj in forest_near:obj.visibility_range_end=near
	for obj in forest_far:
		obj.visibility_range_begin=near
		obj.visibility_range_end=far
	for obj in forest_shadows:
		obj.visible=q>0
		obj.visibility_range_end=sh
	for obj in understory_rocks:
		obj.visibility_range_end=rock_vr
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if q==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for obj in understory_grass:obj.visibility_range_end=grass_vr
	for obj in cliff_objs:
		obj.visibility_range_end=cliff_vr
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if q==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

