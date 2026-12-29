extends RefCounted
# Build one instanced draw per primitive type for each moving object or city block.
var node=Node3D.new()
var batches={}
static var meshes={}
static var font:SystemFont
var frame=Transform3D.IDENTITY

func _init(parent:Node3D):
	parent.add_child(node)
	if meshes.is_empty():
		var tube=CylinderMesh.new()
		tube.radial_segments=12
		tube.rings=1
		tube.height=1
		var cap=CylinderMesh.new()
		cap.radial_segments=10
		cap.top_radius=0.22
		cap.height=1
		cap.rings=1
		var needle=cap.duplicate()
		needle.top_radius=.009
		needle.radial_segments=20
		var orb=SphereMesh.new()
		orb.radial_segments=12
		orb.rings=6
		meshes={"needle":needle,"box":BoxMesh.new(),"round":tube,"orb":orb,"cap":cap,"lit":BoxMesh.new(),"light":orb.duplicate(),"lamp":BoxMesh.new(),"window":BoxMesh.new()}
		for key in meshes:
			var mat=StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo=true
			mat.roughness=0.86
			if key=="lit":mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			meshes[key].material=mat
		font=SystemFont.new()
		font.font_names=PackedStringArray(["Nirmala UI","Arial"])
		font.font_weight=800

func put(x,y,z,w,h,d,color,kind="box",rx=0.0,ry=0.0,rz=0.0):
	var basis=Basis.from_euler(Vector3(rx,ry,rz))*Basis.from_scale(Vector3(w,h,d))
	add(kind,Transform3D(basis,Vector3(x,y,z)),color)

func add(kind,t,col):
	if not batches.has(kind):batches[kind]=[]
	batches[kind].append([frame*t,Color(col)])

func bar(a:Vector3,b:Vector3,r,col,kind="box"):
	var axis=(b-a).normalized()
	var right=axis.cross(Vector3.FORWARD if abs(axis.z)<0.95 else Vector3.UP).normalized()
	add(kind,Transform3D(Basis(right*r,axis*a.distance_to(b),right.cross(axis)*r),(a+b)*0.5),col)

func sign_at(x,y,z,text,height,color="fff1bd",angle=0.0):
	var l=Label3D.new()
	node.add_child(l)
	l.transform=frame*Transform3D(Basis(Vector3.UP,angle),Vector3(x,y,z))
	l.text=text
	l.font=font
	l.font_size=64
	l.pixel_size=height/64.0
	l.outline_size=0
	l.modulate=Color(color)
	l.double_sided=false
	l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.visibility_range_end=66
	return l

func finish():
	if node.get_parent().has_method('bake_batch'):
		node.get_parent().bake_batch(self)
		return node
	for key in batches:
		var items=batches[key]
		var m=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.use_colors=true
		m.mesh=meshes[key]
		m.instance_count=items.size()
		for i in items.size():
			m.set_instance_transform(i,items[i][0])
			m.set_instance_color(i,items[i][1])
		var obj=MultiMeshInstance3D.new()
		obj.multimesh=m
		if key in ["lit","light","lamp","window"]:obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(obj)
	batches.clear()
	return node

