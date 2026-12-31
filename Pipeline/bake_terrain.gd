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
	bake_river()
	bake_sidewalks()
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

func islet_dist(p:Vector2)->float:
	var d=INF
	for islet in Plan.ISLETS:
		d=minf(d,p.distance_to(islet[0])-islet[1])
	return d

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
	var in_park=(p.x< -15. and p.y< -40.)
	if in_park:
		# Carve the waterfall basin, stream, central lake, and pond below RIVER_WATER_Y
		# while keeping the three lake islets gently crowned above water.
		var d_islet=islet_dist(p)
		if d_islet<=0.:
			return .18*smoothstep(0.,2.2,-d_islet)
		if plan.in_bed(p):
			var d_edge=minf(plan.shore_distance(p),d_islet)
			return -.88*smoothstep(0.,4.2,d_edge)
	var uv=Vector2i((p/L.MAP_SPAN+Vector2.ONE*.5)*mask.get_width())
	var weight=mask.get_pixelv(uv)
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

func river_flow(p:Vector2)->Vector2:
	# Downstream flow from waterfall plunge pool -> west bridge -> central lake.
	const SPINE=[
		Vector2(-241,-236),Vector2(-224,-220),Vector2(-210,-207),
		Vector2(-196,-200),Vector2(-176,-190),Vector2(-148,-182),
		Vector2(-118,-185),Vector2(-86,-188),Vector2(-64,-180)
	]
	if p.y> -132.:
		return Vector2(.45,.15).normalized()
	var best_d=INF
	var dir=Vector2(1,0)
	for i in range(1,SPINE.size()):
		var q=Geometry2D.get_closest_point_to_segment(p,SPINE[i-1],SPINE[i])
		var d=p.distance_squared_to(q)
		if d<best_d:
			best_d=d
			dir=(SPINE[i]-SPINE[i-1]).normalized()
	return dir

func river_signed_dist(p:Vector2,bed:PackedVector2Array)->float:
	var inside=Geometry2D.is_point_in_polygon(p,bed)
	var d_bank=INF
	for i in bed.size():
		d_bank=minf(d_bank,p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,bed[i-1],bed[i])))
	d_bank=sqrt(d_bank)
	if not inside:return -d_bank
	var d_islet=islet_dist(p)
	return minf(d_bank,d_islet)

func bake_river():
	# Trimmed coast-water mesh covering Nature Park's waterfall basin, winding
	# stream, central lake, and small southern pond. Vertices overhang the sloped
	# banks by ~2.5 m underneath y=0 so terrain clips a crisp organic shoreline.
	var verts=PackedVector3Array()
	var norms=PackedVector3Array()
	var uvs=PackedVector2Array()
	var cols=PackedColorArray()
	var tris=PackedInt32Array()
	var specs=[[plan.beds[0],1.5],[plan.beds[1],1.25]]
	for spec in specs:
		var bed:PackedVector2Array=spec[0]
		var step:float=spec[1]
		var lo=Vector2(1e9,1e9); var hi=Vector2(-1e9,-1e9)
		for pt in bed:
			lo=lo.min(pt); hi=hi.max(pt)
		lo-=Vector2.ONE*4.0
		hi+=Vector2.ONE*4.0
		var nx=int(ceil((hi.x-lo.x)/step))+1
		var nz=int(ceil((hi.y-lo.y)/step))+1
		var sd_grid=PackedFloat32Array()
		sd_grid.resize(nx*nz)
		var idx_map=PackedInt32Array()
		idx_map.resize(nx*nz)
		idx_map.fill(-1)
		for gz in nz:
			for gx in nx:
				var p=Vector2(lo.x+gx*step,lo.y+gz*step)
				sd_grid[gz*nx+gx]=river_signed_dist(p,bed)
		var add_v=func(gx:int,gz:int)->int:
			var k=gz*nx+gx
			if idx_map[k]>=0:return idx_map[k]
			var p=Vector2(lo.x+gx*step,lo.y+gz*step)
			var f=river_flow(p)
			idx_map[k]=verts.size()
			verts.append(Vector3(p.x,0.,p.y))
			norms.append(Vector3.UP)
			uvs.append(Vector2(sd_grid[k],0.))
			cols.append(Color(f.x*.5+.5,f.y*.5+.5,1.,1.))
			return idx_map[k]
		for gz in nz-1:
			for gx in nx-1:
				var s00=sd_grid[gz*nx+gx]
				var s10=sd_grid[gz*nx+gx+1]
				var s01=sd_grid[(gz+1)*nx+gx]
				var s11=sd_grid[(gz+1)*nx+gx+1]
				if maxf(maxf(s00,s10),maxf(s01,s11))<-2.6:continue
				var a=add_v.call(gx,gz)
				var b=add_v.call(gx+1,gz)
				var c=add_v.call(gx,gz+1)
				var d=add_v.call(gx+1,gz+1)
				tris.append_array(PackedInt32Array([a,b,c,b,d,c]))
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=norms
	data[Mesh.ARRAY_TEX_UV]=uvs
	data[Mesh.ARRAY_COLOR]=cols
	data[Mesh.ARRAY_INDEX]=tris
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	store_resource(mesh,"river.res")
	print(tris.size()/3," river triangles, ",verts.size()," verts")

func _edge_cross(a:Vector2,b:Vector2,va:float,vb:float)->Vector2:
	# Deterministic bisection strictly along the shared edge so adjacent quads
	# produce bitwise-identical boundary vertices (zero cracks or T-junctions).
	if a.x>b.x or (a.x==b.x and a.y>b.y):
		var tp=a; a=b; b=tp
		var tv=va; va=vb; vb=tv
	var lo=a; var hi=b
	var vlo=va
	for _i in 6:
		var mid=(lo+hi)*0.5
		var vm=L.sidewalk_sdf(mid)
		if (vlo<=0.)==(vm<=0.):
			lo=mid; vlo=vm
		else:
			hi=mid
	return (lo+hi)*0.5

func _emit_sw_tri(verts:PackedVector3Array,norms:PackedVector3Array,uvs:PackedVector2Array,cols:PackedColorArray,tris:PackedInt32Array,a:Vector2,b:Vector2,c:Vector2):
	# Ensure clockwise winding when viewed from +Y (front-facing UP in Godot).
	var ab=b-a; var ac=c-a
	if ab.x*ac.y-ab.y*ac.x<0.:
		var tmp=b; b=c; c=tmp
	var base=verts.size()
	for p in [a,b,c]:
		verts.append(Vector3(p.x,L.SIDEWALK_Y,p.y))
		norms.append(Vector3.UP)
		uvs.append(Vector2(maxf(0.,L.road_union_sdf(p)),L.SIDEWALK_Y))
		cols.append(Color(1.,0.,1.,1.))
	tris.append_array(PackedInt32Array([base,base+1,base+2]))

func _emit_sw_wall(verts:PackedVector3Array,norms:PackedVector3Array,uvs:PackedVector2Array,cols:PackedColorArray,tris:PackedInt32Array,a:Vector2,b:Vector2):
	var d=b-a
	if d.length_squared()<0.0001:return
	# Pick the outward horizontal normal pointing toward sidewalk_sdf > 0.
	var n2=Vector2(d.y,-d.x).normalized()
	var mid=(a+b)*0.5
	if L.sidewalk_sdf(mid+n2*0.18)<L.sidewalk_sdf(mid-n2*0.18):
		n2=-n2
		var tmp=a; a=b; b=tmp
	var n=Vector3(n2.x,0.,n2.y)
	var is_inner=1.0 if L.road_union_sdf(mid)<0.8 else 0.0
	var y_bot=-0.05
	var y_top=L.SIDEWALK_Y
	var ua=maxf(0.,L.road_union_sdf(a))
	var ub=maxf(0.,L.road_union_sdf(b))
	var base=verts.size()
	verts.append(Vector3(a.x,y_top,a.y)); verts.append(Vector3(b.x,y_top,b.y))
	verts.append(Vector3(b.x,y_bot,b.y)); verts.append(Vector3(a.x,y_bot,a.y))
	for _k in 4:
		norms.append(n)
		cols.append(Color(0.,is_inner,0.,1.))
	uvs.append(Vector2(ua,y_top)); uvs.append(Vector2(ub,y_top))
	uvs.append(Vector2(ub,y_bot)); uvs.append(Vector2(ua,y_bot))
	# Check cross((v1-v0),(v2-v0)) against outward normal; Godot uses CW front faces.
	var cross=(verts[base+1]-verts[base]).cross(verts[base+2]-verts[base])
	if cross.dot(n)>0.:
		tris.append_array(PackedInt32Array([base,base+2,base+1,base,base+3,base+2]))
	else:
		tris.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))

func bake_sidewalks():
	# Crisp 50 cm elevated pedestrian footpath with vertical concrete curbs
	# extracted directly from Layout.sidewalk_sdf via Marching Squares.
	var step=1.0
	var lo=-290.0; var hi=290.0
	var n=int((hi-lo)/step)
	var verts=PackedVector3Array()
	var norms=PackedVector3Array()
	var uvs=PackedVector2Array()
	var cols=PackedColorArray()
	var tris=PackedInt32Array()
	for gz in n:
		var z=lo+gz*step
		for gx in n:
			var x=lo+gx*step
			var c=Vector2(x+step*0.5,z+step*0.5)
			# Quick reject far from any road corridor (saves ~90% of cells).
			if L.sidewalk_sdf(c)>2.2:continue
			var p=[Vector2(x,z),Vector2(x+step,z),Vector2(x+step,z+step),Vector2(x,z+step)]
			var v=[L.sidewalk_sdf(p[0]),L.sidewalk_sdf(p[1]),L.sidewalk_sdf(p[2]),L.sidewalk_sdf(p[3])]
			var inside=[v[0]<=0.,v[1]<=0.,v[2]<=0.,v[3]<=0.]
			var mask_idx=(1 if inside[0] else 0)|(2 if inside[1] else 0)|(4 if inside[2] else 0)|(8 if inside[3] else 0)
			if mask_idx==0:continue
			if mask_idx==15:
				_emit_sw_tri(verts,norms,uvs,cols,tris,p[0],p[1],p[2])
				_emit_sw_tri(verts,norms,uvs,cols,tris,p[0],p[2],p[3])
				continue
			# Build clipped interior polygon(s) and wall segments along the 4 edges.
			# Edge e connects corner e -> (e+1)%4.
			var cross_pt=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
			for e in 4:
				var e2=(e+1)%4
				if inside[e]!=inside[e2]:
					cross_pt[e]=_edge_cross(p[e],p[e2],v[e],v[e2])
			var cnt=(1 if inside[0] else 0)+(1 if inside[1] else 0)+(1 if inside[2] else 0)+(1 if inside[3] else 0)
			if cnt==2 and ((inside[0] and inside[2]) or (inside[1] and inside[3])):
				var center_in=L.sidewalk_sdf(c)<=0.
				if inside[0] and inside[2]:
					if center_in:
						var poly=[p[0],cross_pt[0],cross_pt[1],p[2],cross_pt[2],cross_pt[3]]
						for k in range(1,poly.size()-1):_emit_sw_tri(verts,norms,uvs,cols,tris,poly[0],poly[k],poly[k+1])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[0],cross_pt[1])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[2],cross_pt[3])
					else:
						_emit_sw_tri(verts,norms,uvs,cols,tris,p[0],cross_pt[0],cross_pt[3])
						_emit_sw_tri(verts,norms,uvs,cols,tris,p[2],cross_pt[2],cross_pt[1])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[0],cross_pt[3])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[2],cross_pt[1])
				else:
					if center_in:
						var poly=[cross_pt[0],p[1],cross_pt[1],cross_pt[2],p[3],cross_pt[3]]
						for k in range(1,poly.size()-1):_emit_sw_tri(verts,norms,uvs,cols,tris,poly[0],poly[k],poly[k+1])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[1],cross_pt[2])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[3],cross_pt[0])
					else:
						_emit_sw_tri(verts,norms,uvs,cols,tris,p[1],cross_pt[1],cross_pt[0])
						_emit_sw_tri(verts,norms,uvs,cols,tris,p[3],cross_pt[3],cross_pt[2])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[1],cross_pt[0])
						_emit_sw_wall(verts,norms,uvs,cols,tris,cross_pt[3],cross_pt[2])
				continue
			# All remaining 1-, 2-adjacent-, and 3-corner cases have one simple loop.
			var poly=[]
			var wall_pts=[]
			for e in 4:
				var e2=(e+1)%4
				if inside[e]:poly.append(p[e])
				if inside[e]!=inside[e2]:
					poly.append(cross_pt[e])
					wall_pts.append(cross_pt[e])
			for k in range(1,poly.size()-1):
				_emit_sw_tri(verts,norms,uvs,cols,tris,poly[0],poly[k],poly[k+1])
			if wall_pts.size()==2:
				_emit_sw_wall(verts,norms,uvs,cols,tris,wall_pts[0],wall_pts[1])
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=norms
	data[Mesh.ARRAY_TEX_UV]=uvs
	data[Mesh.ARRAY_COLOR]=cols
	data[Mesh.ARRAY_INDEX]=tris
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	store_resource(mesh,"sidewalks.res")
	print(tris.size()/3," sidewalk triangles, ",verts.size()," verts")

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
