extends SceneTree
# Run after bake_island.gd. The render mesh and suspension collider use the
# same 2 m samples. Fine surface detail lives in a separate repeating texture.
const L=preload("res://island/layout.gd")
const Plan=preload("res://island/park_plan.gd")
const OUT="res://island/"
const STEP=2
const SIDE=int(L.MAP_SPAN/STEP)+1
const SIZE=512
var plan=Plan.new()
var rng=RandomNumberGenerator.new()
var field=FastNoiseLite.new()
var macro_noise=FastNoiseLite.new()
var trail_noise=FastNoiseLite.new()
var mask:Image
var heights=PackedFloat32Array()
var park_pads=[]

func _initialize():
	rng.seed=62034
	mask=Image.new()
	var err=mask.load_png_from_buffer(FileAccess.get_file_as_bytes(OUT+"terrain_weights.png"))
	if err!=OK:
		push_error(error_string(err))
		quit(1)
		return
	assert(mask!=null and mask.get_width()==2048)
	field.seed=255
	field.frequency=.044
	field.fractal_octaves=2
	macro_noise.seed=412
	macro_noise.frequency=.015
	macro_noise.fractal_octaves=2
	trail_noise.seed=719
	trail_noise.frequency=.026
	trail_noise.fractal_octaves=2
	# Precompute natural plateau heights for inland clearings and benches so
	# tables, stone rings, and seats sit level while trails slope between them.
	for pad in [Plan.CLEARINGS[0],Plan.CLEARINGS[2],Plan.CLEARINGS[3],Plan.CLEARINGS[4]]:
		var c:Vector2=pad[0]
		var py=park_base_y(c)
		if c==Plan.TERRACE:py=minf(py,1.75)
		park_pads.append([c,pad[1]+.5,pad[1]+13.,py])
	for seat in Plan.SECLUDED+Plan.BANK_SEATS:
		park_pads.append([seat,2.1,6.5,park_base_y(seat)])
	heights.resize(SIDE*SIDE)
	var peak=0.
	for z in SIDE:
		for x in SIDE:
			var p=Vector2(x*STEP,z*STEP)-Vector2.ONE*L.MAP_SPAN*.5
			var h=elevation(p)
			heights[z*SIDE+x]=h
			peak=maxf(peak,h)
	var shape=HeightMapShape3D.new()
	shape.map_width=SIDE
	shape.map_depth=SIDE
	# Scale the collision shape uniformly at runtime.
	var scaled=heights.duplicate()
	for i in scaled.size():scaled[i]/=STEP
	shape.map_data=scaled
	store_resource(shape,"relief.res")
	bake_mesh()
	bake_detail()
	print("Baked terrain, highest point ",peak," m")
	quit()

func store_resource(resource,file):
	var err=ResourceSaver.save(resource,OUT+file,ResourceSaver.FLAG_COMPRESS)
	if err!=OK:push_error(error_string(err))

func road_fade(p:Vector2,coast:float)->float:
	var margin=absf(p.length()-41.5)-7.5
	for road in L.ROADS:
		margin=minf(margin,L.dist_to_segment(p,road[0],road[1])-road[2])
	return smoothstep(6.,16.,margin)*smoothstep(16.,27.,-coast)

func bridge_dist(p:Vector2)->float:
	var best=INF
	for b in Plan.BRIDGES:
		var q=(p-b[0]).rotated(b[1])
		var dx=maxf(0.,absf(q.x)-(b[2]+1.5))
		var dz=maxf(0.,absf(q.y)-(b[3]+1.5))
		best=minf(best,Vector2(dx,dz).length())
	return best

func deck_dist(p:Vector2)->float:
	var r=Plan.DECK
	var dx=maxf(0.,maxf(r.position.x-p.x,p.x-r.end.x))
	var dz=maxf(0.,maxf(r.position.y-p.y,p.y-r.end.y))
	return Vector2(dx,dz).length()

func park_mask(p:Vector2,fade:float)->float:
	if plan.in_bed(p):return 0.
	var m=fade*smoothstep(0.,16.,-p.y-43.)
	# Smooth X blend east of x=-156 so north home plots stay flat without a step seam.
	var plot_w=smoothstep(-132.,-156.,p.x)
	m*=lerpf(1.,smoothstep(0.,16.,-p.y-79.),plot_w)
	m*=smoothstep(0.,18.,plan.shore_distance(p))
	m*=smoothstep(9.,22.,p.distance_to(Plan.GAZEBO))
	m*=smoothstep(.5,12.,deck_dist(p))
	m*=smoothstep(23.,40.,p.distance_to(Plan.FALLS))
	m*=smoothstep(5.,18.,p.distance_to(Plan.LOOKOUT))
	m*=smoothstep(0.,14.,bridge_dist(p))
	for islet in Plan.ISLETS:
		m*=smoothstep(0.,6.,p.distance_to(islet[0])-islet[1])
	return m

func park_macro(p:Vector2)->float:
	# Broad woodland swells (~38-70 m wavelength) flowing naturally under
	# both public paths and off-path turf.
	var n1=macro_noise.get_noise_2dv(p)
	var n2=trail_noise.get_noise_2dv(p)
	var ridge=sin(p.x*.046-p.y*.032)*.60+cos(p.x*.031+p.y*.054)*.50
	return clampf(1.95+ridge+n1*1.90+n2*1.05,.25,3.85)

func park_base_y(p:Vector2)->float:
	var m=park_mask(p,road_fade(p,L.island_sdf(p)))
	return m*park_macro(p)

func elevation(p:Vector2)->float:
	var coast=L.island_sdf(p)
	# One continuous sloping beach replaces the disconnected perimeter skirt.
	if coast>0.:
		return -2.55*smoothstep(.85,9.5,coast)
	# A low approach reaches the timber lip, then falls away below the pier.
	var apron=absf(p.x-L.DOCK_RECT.get_center().x)-L.DOCK_RECT.size.x*.5
	var offset=p.y-L.DOCK_RECT.position.y
	if apron<3. and absf(offset)<5.:
		return L.DOCK_HEIGHT*(1.-smoothstep(0.,3.,apron))*(1.-smoothstep(0.,5.,absf(offset)))
	if coast> -16.:return 0.
	var uv=Vector2i((p/L.MAP_SPAN+Vector2.ONE*.5)*mask.get_width())
	var weight=mask.get_pixelv(uv)
	var in_park=(p.x< -15. and p.y< -40.)
	# Inside Nature Park both grass (r) and clay paths (g) follow the hills.
	if in_park:
		if weight.r+weight.g<.95:return 0.
	elif weight.r<.98:return 0.
	var fade=road_fade(p,coast)
	if fade<=0.:return 0.
	if in_park:
		var m=park_mask(p,fade)
		if m<=.0001:return 0.
		var macro=park_macro(p)
		var trail_d=plan.trail_distance(p)
		# Richer off-path woodland mounds/swales rise immediately past the path edge.
		var off_w=smoothstep(0.,8.5,trail_d)
		var mound=field.get_noise_2dv(p)*1.8+sin(p.x*.108+p.y*.076)*.52+cos(p.x*.085-p.y*.122)*.32
		var h=maxf(0.,macro+off_w*mound)*m
		var bank_w=smoothstep(0.,10.,plan.shore_distance(p))
		for pad in park_pads:
			var d=p.distance_to(pad[0])
			if d<pad[2]:
				var w=(1.-smoothstep(pad[1],pad[2],d))*bank_w
				h=lerpf(h,pad[3],w)
		return h
	# Soft landscaped berms in empty lawns only. Pads, service areas, the
	# undeveloped home plots and ride footprints stay at their original datum.
	var h=0.
	for hill in BERMS:
		var q=(p-Vector2(hill.x,hill.y))/Vector2(hill.z,hill.w)
		h+=.85*(1.-smoothstep(.05,1.,q.length()))
	for trail in L.TRAILS:
		fade*=smoothstep(6.5,13.,L.dist_to_segment(p,trail[0],trail[1]))
	return fade*h

const BERMS=[
	Vector4(196,145,24,14),Vector4(231,173,23,15),
	Vector4(162,199,17,16),Vector4(252,198,15,11),
	Vector4(92,42,27,21),Vector4(111,72,20,16),
	Vector4(-81,24,16,18),Vector4(29,-132,14,38),
	Vector4(30,-204,12,44),Vector4(190,-39,43,14)
]

func bake_mesh():
	var verts=PackedVector3Array()
	var norms=PackedVector3Array()
	var tris=PackedInt32Array()
	verts.resize(heights.size())
	norms.resize(heights.size())
	for z in SIDE:
		for x in SIDE:
			var i=z*SIDE+x
			verts[i]=Vector3(x*STEP-L.MAP_SPAN*.5,heights[i],z*STEP-L.MAP_SPAN*.5)
			norms[i]=Vector3.UP
			if x*z>0 and x<SIDE-1 and z<SIDE-1:
				norms[i]=Vector3(heights[i-1]-heights[i+1],2*STEP,heights[i-SIDE]-heights[i+SIDE]).normalized()
	# Flat blocks share one planar fan. Keep every boundary vertex so the
	# triangulation has no open seams against the detailed neighbouring blocks.
	for z in range(0,SIDE-1,8):
		for x in range(0,SIDE-1,8):
			var a=z*SIDE+x
			var flat=true
			for row in 9:
				for col in 9:
					if heights[a+row*SIDE+col]!=0.:
						flat=false
						break
				if not flat:break
			if flat:
				var middle=a+4*SIDE+4
				for k in 8:
					for side in [[a,1],[a+8,SIDE],[a+8*SIDE+8,-1],[a+8*SIDE,-SIDE]]:
						var start=side[0]+k*side[1]
						tris.append_array(PackedInt32Array([middle,start,start+side[1]]))
			else:
				for row in 8:
					for col in 8:
						var i=a+row*SIDE+col
						tris.append_array(PackedInt32Array([i,i+1,i+SIDE,i+1,i+SIDE+1,i+SIDE]))
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=norms
	data[Mesh.ARRAY_INDEX]=tris
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	store_resource(mesh,"land.res")
	print(tris.size()/3," ground triangles")

func noise_map(freq,seed_value):
	var noise=FastNoiseLite.new()
	noise.seed=seed_value
	noise.frequency=freq
	noise.fractal_octaves=4
	return noise.get_seamless_image(SIZE,SIZE,false,false,.14)

# A tile of fine lawn blades, small pebbles, mineral grain and variation
# at a wider scale. Channels are linear data, not display colors.
func bake_detail():
	var img=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var base=noise_map(.034,334)
	var texture=noise_map(.18,48)
	var patches=noise_map(.011,512)
	for y in SIZE:
		for x in SIZE:
			var n=base.get_pixel(x,y).r-.5
			var f=texture.get_pixel(x,y).r-.5
			var grit=rng.randf_range(-.22,.22)
			img.set_pixel(x,y,Color(.43+n*.42+f*.45,.45+n*.33+f*.4+grit*.5,.5+f*.59+grit,patches.get_pixel(x,y).r))
	for j in 21000:
		var x=rng.randi_range(0,SIZE-1)
		var y=rng.randi_range(0,SIZE-1)
		var direction=Vector2.from_angle(base.get_pixel(x,y).r*4.+rng.randf_range(-1.6,1.6))
		var length=rng.randi_range(3,10)
		var tone=rng.randf_range(-.23,.39)
		for k in length:
			var pt=Vector2i(direction*k)+Vector2i(x,y)
			var px=Vector2i(posmod(pt.x,SIZE),posmod(pt.y,SIZE))
			var c=img.get_pixelv(px)
			c.r=clampf(c.r*.45+.55*(.5+tone)+.11*k/length,0.,1.)
			img.set_pixelv(px,c)
	for j in 850:
		var x=rng.randi_range(0,SIZE-1)
		var y=rng.randi_range(0,SIZE-1)
		var r=rng.randf_range(1.2,4.6)
		var tint=rng.randf_range(.26,.77)
		for dz in range(-5,6):
			for dx in range(-5,6):
				if Vector2(dx,dz*1.4).length()>r:continue
				var px=Vector2i(posmod(x+dx,SIZE),posmod(y+dz,SIZE))
				var c=img.get_pixelv(px)
				c.g=tint-.18*dz/r
				img.set_pixelv(px,c)
	var err=img.save_png(OUT+"ground_detail.png")
	if err!=OK:push_error(error_string(err))
