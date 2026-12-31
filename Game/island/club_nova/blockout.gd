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

static func build(parent,layout,places):
	var club=MODEL.instantiate()
	club.transform=FRAME
	parent.add_child(club)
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
