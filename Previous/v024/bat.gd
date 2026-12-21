extends RefCounted
# Local +Y runs from handle to toe. The origin is near the centre of mass.
const Kit=preload("res://kit.gd")
const GRIP=0.46
const HALF=0.55

static func create(parent):
	var root=Node3D.new()
	parent.add_child(root)
	var path=OS.get_executable_path().get_base_dir().path_join("CricketBat.glb")
	if FileAccess.file_exists(path) and load_glb(root,path):
		root.set_meta("custom",true)
		return root
	var k=Kit.new(root)
	k.put(0,-0.415,0,0.04,0.314,0.04,"163c50","round")
	for i in 14:
		k.put(0,-0.556+0.019*i,0,0.042,0.006,0.042,"37b8aa","round")
	k.put(0,-0.563,0,0.048,0.021,0.048,"ffad39","round")
	k.put(0,-0.292,0,0.049,0.079,0.049,"e8bc78","round")
	k.put(0,0.036,0,0.116,0.556,0.048,"efc284")
	k.put(0,-0.254,0,0.115,0.045,0.048,"e6b778","cap")
	k.put(0,0.314,0,0.114,0.014,0.047,"9f582d")
	for s in [-1,1]:
		for i in range(-3,4):k.put(i*0.014,0.104,s*0.024,0.0013,0.395,0.001,"cd965c")
		k.put(0,-0.121,s*0.026,0.10,0.211,0.002,"173546")
		for j in 3:k.put(0,-0.095+j*0.031,s*0.028,0.081,0.017,0.002,"48dbce","box",0,0,0.27*s)
		k.put(0,0.244,s*0.026,0.102,0.033,0.003,"d24a34")
	k.finish()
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
