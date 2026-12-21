extends RefCounted
# Local +Y runs from handle to toe. The origin is near the centre of mass.
const KIT_BAT=preload("res://equipment/cricket_batsports.glb")
const GRIP=0.46
const HALF=0.55

static func create(parent):
	var root=Node3D.new()
	parent.add_child(root)
	var path=OS.get_executable_path().get_base_dir().path_join("CricketBat.glb")
	if FileAccess.file_exists(path) and load_glb(root,path):
		root.set_meta("custom",true)
		return root
	# The GLB carries a tilted Sketchfab presentation transform. Use the
	# blade's coordinate frame to preserve the relative grip and materials.
	var scene=KIT_BAT.instantiate()
	root.add_child(scene)
	var blade=scene.find_child("Bat_Material_002_0",true,false)
	var local=Transform3D.IDENTITY
	var node=blade
	while node!=root:
		local=node.transform*local
		node=node.get_parent()
	var scale_factor=0.895/(2.02645+2.78825)
	var fit=Basis(Vector3.RIGHT,PI-0.05).scaled(Vector3.ONE*scale_factor)
	var grip_point=Vector3(0.001,1.416,0.034)
	var grip=Transform3D(fit,Vector3.DOWN*GRIP-fit*grip_point)
	scene.transform=grip*local.affine_inverse()*scene.transform
	root.set_meta("bundled",true)
	return root

# Read mesh surfaces only. Fit the longest dimension and detect the thinner end.
static func load_glb(root,path):
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	if doc.append_from_file(path,state)!=OK:return false
	var scene=doc.generate_scene(state)
	if not scene:return false
	var holder=Node3D.new()
	var bounds=AABB()
	var pts=PackedVector3Array()
	var stack=[[scene,Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair=stack.pop_back()
		var node=pair[0]
		var xf=pair[1]
		if node is Node3D:xf=xf*node.transform
		if node is MeshInstance3D and node.mesh:
			var instance=MeshInstance3D.new()
			instance.mesh=node.mesh
			holder.add_child(instance)
			instance.transform=xf
			for v in node.mesh.get_faces():
				var p=xf*v
				bounds=AABB(p,Vector3.ZERO) if pts.is_empty() else bounds.expand(p)
				pts.append(p)
		for child in node.get_children():stack.append([child,xf])
	scene.free()
	var axis=bounds.get_longest_axis()
	var length=bounds.get_longest_axis_size()
	if length<0.00001 or pts.is_empty():
		holder.free()
		return false
	var ends=[0.0,0.0]
	for p in pts:
		var d=p-bounds.get_center()
		if absf(d.dot(axis))>length*0.31:
			var index=int(d.dot(axis)>0)
			ends[index]=maxf(ends[index],d.slide(axis).length())
	if ends[0]>ends[1]:axis=-axis
	var basis=Basis(Quaternion(axis,Vector3.UP))
	var size=(Transform3D(basis,Vector3.ZERO)*bounds).size
	if size.z>size.x:basis=Basis(Vector3.UP,PI/2)*basis
	basis=basis.scaled(Vector3.ONE*0.895/length)
	holder.transform=Transform3D(basis,Vector3.DOWN*0.126-basis*bounds.get_center())
	root.add_child(holder)
	return true


# Same socket and release convention as the optional cricket bat.
static func baseball(parent):
	var root=Node3D.new()
	parent.add_child(root)
	var lathe=preload("res://tailor.gd").new()
	lathe.shape("c1844c",[[-.565,.023,.023],[-.56,.029,.029],[-.55,.029,.029],
		[-.544,.019,.019],[-.26,.019,.019],[-.13,.024,.024],[.08,.034,.034],
		[.285,.035,.035],[.303,.032,.032],[.31,.022,.022]],Vector3.ZERO,Vector3.ZERO,1,false,24)
	lathe.shape("35232a",[[-.544,.021,.021],[-.3,.021,.021]],Vector3.ZERO,Vector3.ZERO,1,false,24)
	for i in 14:
		var y=-.54+i*.017
		lathe.shape("583b33",[[y,.0214,.0214],[y+.002,.0214,.0214]])
	for y in [.18,.2]:
		lathe.shape("873435",[[y,.0355,.0355],[y+.011,.0355,.0355]])
	lathe.attach(root)
	root.set_meta("baseball",true)
	return root
