extends RefCounted
# Front is local +Z. The former Restaurant's centre stays fixed, aimed at the plaza.
const MODEL=preload("res://island/cafe/GardenCafe.glb")
const Kit=preload("res://kit.gd")
const StaffMgr=preload("res://island/cafe/cafe_staff_manager.gd")
const ORIGIN=Vector3(-40,0,139)
const YAW=atan2(40.,-139.)
const FRAME=Transform3D(Basis(Vector3.UP,YAW),ORIGIN)
const FLOOR=.32
const PATIO=.035
const END=sqrt(40.*40.+139.*139.)-52.4
const START=FRAME*Vector3(0,0,32)
static var start_here=OS.get_cmdline_user_args().has("cafe") and OS.get_cmdline_user_args().has("solo")

# Keep the normal chair slide animation while rendering every matching chair in one draw.
class Chair extends Node3D:
	var batch:MultiMesh
	var index:int
	func _notification(what):
		if what==NOTIFICATION_LOCAL_TRANSFORM_CHANGED and batch:
			batch.set_instance_transform(index,transform)

static func floor_y(p:Vector3)->float:
	var v=p*FRAME
	if v.z>=19. and v.z<END and absf(v.x)<=2.25:
		return lerpf(PATIO,.50,clampf((v.z-END+5.)/5.,0.,1.))
	if absf(v.x)>20. or v.z< -13. or v.z>19.:return 0.
	if absf(v.x)<=12. and absf(v.z)<=9.:return FLOOR
	if v.z>=9. and v.z<=10.3:
		if absf(v.x)<=3.7:return FLOOR if v.z<=9.74 else .178
		if v.x>3.7 and v.x<=7.25:return lerpf(FLOOR,PATIO,(v.x-3.7)/3.55)
	return PATIO

var materials={}
var lights=[]
var walk_material:StandardMaterial3D
var staff_mgr:StaffMgr

func build(host,kit,layout):
	var cafe=MODEL.instantiate()
	cafe.transform=FRAME
	kit.node.add_child(cafe)
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://island/cafe/layout.json"))
	for row in data.obstacles:
		var pose=Transform3D(Basis(Vector3.UP,-row[5]),Vector3(row[0],0,row[1]))
		layout.add_prop_box(FRAME*pose,Vector2.ZERO,Vector2(row[2],row[3])*.5,row[4])
	for mesh in cafe.find_children("*","MeshInstance3D",true,false):
		if mesh.name in ["Bar details","Botanicals"]:mesh.visibility_range_end=65.
		if mesh.name=="Dining":mesh.visibility_range_end=80.
		for i in mesh.mesh.get_surface_count():
			var mat=mesh.get_active_material(i)
			materials[mat.resource_name]=mat
			mat.metallic_specular=.17
			if mat.resource_name in ["Pool","Halo"]:
				mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
				mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.emission_enabled=false
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			if mat.resource_name=="Sign":mat.emission_energy_multiplier=1.15
	_seating(cafe,host.game.hangouts,data.seats)
	_lighting(cafe,data.lamps)
	_garden(cafe,host,kit,data.beds)
	_approach(cafe)
	staff_mgr=StaffMgr.new()
	cafe.add_child(staff_mgr)
	staff_mgr.setup(FRAME,data,host.game.hangouts)
	for z in [25.,39.,53.,67.,81.]:
		for side in [-1.,1.]:
			var pt=FRAME*Vector3(2.62*side,0,z)
			host.lit_bollard(kit,pt.x,pt.z)

static func _seating(cafe,places,rows):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=cafe.find_child("Chair00",true,false).mesh
	mm.instance_count=rows.filter(func(row):return row[6]!="").size()
	var chairs=MultiMeshInstance3D.new()
	chairs.name="CafeChairs"
	chairs.multimesh=mm
	chairs.visibility_range_end=80.
	cafe.add_child(chairs)
	var n=0
	for row in rows:
		var meta={"cafe":true}
		if row[6]!="":
			var original=cafe.find_child(row[6],true,false)
			var chair=Chair.new()
			chair.index=n
			chair.batch=mm
			chair.transform=original.transform
			mm.set_instance_transform(n,chair.transform)
			original.free()
			chair.name=row[6]
			cafe.add_child(chair)
			chair.set_notify_local_transform(true)
			meta.merge({"table_top_y":.785,"table_edge_dist":row[7],"table_depth":row[8],
				"chair_node":chair,"chair_rest":chair.position,"chair_dir":chair.basis*Vector3.FORWARD})
			n+=1
		else:meta.slot=row[9]
		places.add(row[0],FRAME.translated(Vector3.UP*row[3]),Vector3(row[1],row[5],row[2]),row[4],meta)

# The island uses the compatibility renderer. Compensate only these materials for
# midday exposure and keep the menu, wood and paving legible as the sun sets.
func set_day(day:float,dusk:float,night:float):
	var sun=clampf(day+.29*dusk,0.,1.)
	for name in materials:
		var mat=materials[name]
		if name in ["Light","glass","clear"]:continue
		if name in ["Pool","Halo"]:
			var strength=.71-.5*sun if name=="Pool" else .28*(1.-sun)
			mat.albedo_color=Color(1.,1.,1.,strength)
			continue
		var scale=.94-.21*sun
		match name:
			"Inside":scale=.84-.39*sun
			"Outside":scale=.86-.308*sun
			"Render":scale=.96-.31*sun
			"Sign":scale=.82-.26*sun
			"Oak":scale=1.-.18*sun
		mat.albedo_color=Color(scale,scale,scale)
	if walk_material:
		var tint=.91-.313*sun
		walk_material.albedo_color=Color(tint,tint,tint)
	for item in lights:
		item[0].light_energy=item[1]*(.26*day+.99*dusk+1.49*night)

func _lighting(cafe,rows):
	for row in rows:
		var light=OmniLight3D.new()
		cafe.add_child(light)
		light.position=Vector3(row[0],row[1],row[2])
		light.light_color=Color("ffb573")
		lights.append([light,row[3]])
		light.light_energy=row[3]
		light.omni_range=row[4]
		light.omni_attenuation=.7
		light.distance_fade_enabled=true
		light.distance_fade_begin=38.
		light.distance_fade_length=26.

static func _garden(cafe,host,kit,beds):
	# Reuse the actual tree GLB LOD pairs and all nine original grass sprays.
	# Keep the rest of the island's seeded placement sequence intact.
	var state=host._ext_tree_rng.state
	kit.frame=FRAME
	for s in [[-18.78,-7.5,6.7,0],[18.77,-6.6,6.3,0],[-18.88,5.33,5.82,0],
			[-14.95,18.18,8.4,3],[16.16,18.05,8.9,3],[18.68,4.2,7.6,3]]:
		host._add_ext_tree(kit,s[0],s[1],s[2],s[3])
	kit.frame=Transform3D.IDENTITY
	host._ext_tree_rng.state=state
	var batch=Kit.new(cafe)
	batch.node.name="Garden beds"
	var models=host.park.MODELS_GROUND
	var rng=RandomNumberGenerator.new()
	rng.seed=94876
	for bed in beds:
		var nx=ceili(bed[2]*2.04)
		var nz=ceili(bed[3]*2.04)
		for i in nx*nz:
			var x=bed[0]+bed[2]*((i%nx+rng.randf_range(.1,.9))/nx-.5)
			var z=bed[1]+bed[3]*((floorf(float(i)/nx)+rng.randf_range(.1,.9))/nz-.5)
			var id=rng.randi_range(1,9)
			var s=rng.randf_range(.73,1.18)
			var basis=Basis(Vector3.UP,rng.randf_range(0.,TAU)).scaled(Vector3(s,s*1.12,s))
			batch.add(models.get_item_name(id),Transform3D(basis,Vector3(x,.19,z)),
				["a1b784","8cac78","a5b789","a6bf87"][i%4])
	for item in [[-7.97,9.83,1.05],[10.22,9.53,.73],[-12.65,-2.44,1.16],[12.61,3.88,.91],
			[11.81,18.08,1.18],[-11.72,18.,.96],[-18.49,-2.72,1.34]]:
		var xf=Transform3D(Basis(Vector3.UP,item[0]).scaled(Vector3.ONE*item[2]),Vector3(item[0],.13,item[1]))
		batch.add(models.get_item_name(rng.randi_range(10,12)),xf,"fff4dd")
	batch.finish()
	for mesh in batch.node.get_children():
		mesh.visibility_range_end=76.
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# A five-metre incline meets the raised pavement on the outer ring.
func _approach(cafe):
	var path=SurfaceTool.new()
	path.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish=StandardMaterial3D.new()
	finish.albedo_texture=preload("res://island/cafe/GardenCafe_CafeLimestone.png")
	walk_material=finish
	finish.roughness=.89
	finish.metallic_specular=.16
	finish.vertex_color_use_as_albedo=true
	path.set_material(finish)
	for section in [[19.,END-5.,PATIO,PATIO],[END-5.,END+.04,PATIO,.5]]:
		for strip in [[-2.25,-2.04],[-2.04,2.04],[2.04,2.25]]:
			var a=Vector3(strip[0],section[2],section[0])
			var b=Vector3(strip[1],section[2],section[0])
			var c=Vector3(strip[1],section[3],section[1])
			var d=Vector3(strip[0],section[3],section[1])
			for p in [a,b,c,a,c,d]:
				path.set_normal(Vector3.UP)
				path.set_color(Color.WHITE if strip[1]-strip[0]>1. else Color("988473"))
				path.set_uv(Vector2(p.x,p.z)*.25)
				path.add_vertex(p)
			if strip[1]-strip[0]<1.:
				var edge=[a,d] if strip[0]<0 else [c,b]
				var l=edge[0]
				var r=edge[1]
				var u=l.slide(Vector3.UP)
				var v=r.slide(Vector3.UP)
				for p in [l,r,u,r,v,u]:
					path.set_color(Color("897568"))
					path.set_normal(Vector3.LEFT if strip[0]<0 else Vector3.RIGHT)
					path.set_uv(Vector2(p.y,p.z)*.25)
					path.add_vertex(p)
	var mesh=MeshInstance3D.new()
	mesh.name="Plaza walk"
	mesh.mesh=path.commit()
	cafe.add_child(mesh)
