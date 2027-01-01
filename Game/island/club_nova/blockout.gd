extends RefCounted
# Both normal play and the optional direct launch use this same building.
static var start_here=OS.get_cmdline_user_args().has("club-base") and OS.get_cmdline_user_args().has("solo")
const MODEL=preload("res://island/club_nova/ClubNova.glb")
const SITE=Rect2(139.,3.,59.,66.)
const UPPER_BOUNDS=Rect2(147.5,3.5,50.,65.)
const ORIGIN=Vector3(172.5,0,36)
const FRAME=Transform3D(Basis(Vector3.UP,-PI/2),ORIGIN)
const PLINTH=.64
const GALLERY=6.30
const START=Vector3(123,0,36)

static var lights:Array[OmniLight3D]=[]

static func build(parent,layout,places):
	lights.clear()
	var club=MODEL.instantiate()
	club.transform=FRAME
	parent.add_child(club)
	_merge_static(club)
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://island/club_nova/blockout.json")):
		var pose=Transform3D(Basis(Vector3.UP,-row[6]),Vector3(row[0],0,row[1]))
		# Upper partitions must never block someone walking underneath.
		var bottom=PLINTH+row[4]-.21 if row[4]>=3.4 else 0.
		layout.add_prop_box(FRAME*pose,Vector2.ZERO,Vector2(row[2],row[3])*.5,PLINTH+row[5],"",bottom)
	# The base of each seat follows its floor. The pose rig expects just
	# the cushion height relative to that floor, including on the mezzanine.
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://island/club_nova/seats.json")):
		var level=FRAME.translated(Vector3.UP*(PLINTH+row[3]))
		places.add(row[0],level,Vector3(row[1],row[4],row[2]),row[5])
	# Keep the temporary architectural lighting local to the club.
	for row in [[0,10,-2,"ffcaef",2.1,21],[-13,9,-10,"aa9bff",2.,17],[14,9,-10,"86cbff",2.,17],
			[0,4.7,13,"ffceab",1.7,14],[0,5,29,"ffb499",2.,23],[20,4,15,"ffaa98",3.,16],
			[-20,4,15,"ffa693",3.,16],[-23,4,-5,"ffcb8b",2.2,15],[22,4,-6,"d89eff",2.,16],
			[0,10,16,"efb7ff",2.,19]]:
		var light=OmniLight3D.new()
		club.add_child(light)
		light.position=Vector3(row[0],row[1],row[2])
		light.light_color=Color(row[3])
		light.light_energy=row[4]
		light.omni_range=row[5]
		light.omni_attenuation=.53
		light.distance_fade_enabled=true
		light.distance_fade_begin=64
		light.distance_fade_length=26
		lights.append(light)
	# Give the existing E interaction its own copies of the floor inlays.
	# The same materials on the signs and ceiling remain steady.
	var rings=[]
	var floor_mesh=club.find_child("22 x 18",true,false)
	if floor_mesh:
		for i in floor_mesh.mesh.get_surface_count():
			var mat=floor_mesh.get_active_material(i)
			if mat is StandardMaterial3D and mat.emission_enabled:
				var instance=mat.duplicate()
				floor_mesh.set_surface_override_material(i,instance)
				rings.append(instance)
	return rings

static func apply_quality(q:int)->void:
	# Keep all 10 interior OmniLights on High (matches original).
	# Trim redundant fill lights on Medium (4) and Low (2) for GL Compatibility mobile/iGPU GPUs.
	var keep=[0,4] if q==0 else ([0,1,2,4] if q==1 else [])
	var fade_b=[32.0,48.0,64.0][q]
	var fade_l=[12.0,20.0,26.0][q]
	for i in lights.size():
		var l:OmniLight3D=lights[i]
		if not is_instance_valid(l):continue
		l.visible=(q==2) or (i in keep)
		l.distance_fade_begin=fade_b
		l.distance_fade_length=fade_l

static func floor_y(p:Vector3)->float:
	# Match the two 18-riser flights, 1.2 m intermediate landing and the
	# mezzanine opening in Pipeline/club_nova.py. Heights here are world Y.
	var x=absf(p.z-ORIGIN.z)
	var z=ORIGIN.x-p.x
	if x>30. or z< -22.5:
		var back=x>=16.3 and x<=32.28 and z>=-24.8 and z<=-22.5
		var around=x>=30. and x<=32.28 and z>=-22.5 and z<=-5.76
		return PLINTH+GALLERY if (back or around) and p.y>PLINTH+GALLERY-.95 else 0.
	if z>31.9:return 0.
	var gallery=z>=7.5 or x>=13.7
	if z>22.5:gallery=x>=10.24 and x<=24.62 and z<=24.9
	if x>=13.7 and x<=16.95 and z>=-4.5 and z<=7.5:
		var run=7.5-z
		var climb=clampf(run,0.,5.4)+clampf(run-6.6,0.,5.4)
		return PLINTH+climb*GALLERY/10.8
	if gallery and p.y>PLINTH+GALLERY-.95:return PLINTH+GALLERY
	if z>22.5:
		if x<=8.55 and z<=29.42:return PLINTH
		if x<=5.9 and z>29.42:return clampf((31.9-z)*PLINTH/2.48,0.,PLINTH)
		return 0.
	if x<=9. and z<=-14.8 and z>=-21.8:return PLINTH+1.
	if x<=5.9 and z>=-14.8 and z< -12.7:return PLINTH+(-12.7-z)/2.1
	if x<=11. and z>=-11.5 and z<=6.5:return PLINTH+.037
	return PLINTH

# Merge the 58 static Club Nova sub-meshes (281 surfaces -> ~21 surfaces) while keeping
# the animated dance floor ("22 x 18") separate for E-key LED ring overrides.
static func _merge_static(club:Node3D)->void:
	var opaque_sts:Dictionary={}
	var fx_sts:Dictionary={}
	var to_remove:Array[MeshInstance3D]=[]
	for mi in club.find_children("*","MeshInstance3D",true,false):
		if mi.name=="22 x 18" or mi.mesh==null:continue
		var rel:=Transform3D.IDENTITY
		var cur:Node=mi
		while cur!=null and cur!=club:
			if cur is Node3D:
				rel=cur.transform*rel
			cur=cur.get_parent()
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(si)!=Mesh.PRIMITIVE_TRIANGLES:continue
			var mat=mi.get_active_material(si)
			var is_fx:bool=mat is StandardMaterial3D and (mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.emission_enabled)
			var arr:Array=mi.mesh.surface_get_arrays(si)
			var fmt:int=0
			if arr.size()>Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL]!=null:fmt|=1
			if arr.size()>Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV]!=null:fmt|=2
			if arr.size()>Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR]!=null:fmt|=4
			if arr.size()>Mesh.ARRAY_TANGENT and arr[Mesh.ARRAY_TANGENT]!=null:fmt|=8
			var key:=str(mat.get_rid().get_id() if mat else 0)+"_"+str(fmt)
			var bucket:Dictionary=fx_sts if is_fx else opaque_sts
			if not bucket.has(key):
				var st:=SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if mat:st.set_material(mat)
				bucket[key]=st
			bucket[key].append_from(mi.mesh,si,rel)
		to_remove.append(mi)
	if not opaque_sts.is_empty():
		var m_op:=ArrayMesh.new()
		for st in opaque_sts.values():
			st.commit(m_op)
		var ni:=MeshInstance3D.new()
		ni.name="ClubMergedOpaque"
		ni.mesh=m_op
		ni.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		club.add_child(ni)
	if not fx_sts.is_empty():
		var m_fx:=ArrayMesh.new()
		for st in fx_sts.values():
			st.commit(m_fx)
		var nf:=MeshInstance3D.new()
		nf.name="ClubMergedFX"
		nf.mesh=m_fx
		nf.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		club.add_child(nf)
	for mi in to_remove:
		mi.get_parent().remove_child(mi)
		mi.free()
