extends RefCounted
# Profile rows are [height, half width, half depth, forward offset, lateral offset].
# All pieces on a joint share one indexed surface, including the patterned fabric.
var st=SurfaceTool.new()
var count=0
static var material:StandardMaterial3D

func _init():
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if material==null:
		material=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.roughness=0.83
		# One tile with a plain white sample in its centre for unpatterned pieces.
		var tile=Image.create(128,128,true,Image.FORMAT_RGB8)
		for i in 128:
			for j in 128:
				var shade=1.0
				for n in [i,j]:
					var d=mini(n,128-n)
					if d<23:shade*=0.74
					if d<3 or abs(d-32)<2:shade*=0.66
					if abs(d-12)<2:shade*=1.48
				tile.set_pixel(i,j,Color(shade,shade,shade))
		tile.generate_mipmaps()
		material.albedo_texture=ImageTexture.create_from_image(tile)
	st.set_material(material)

func index3(a,b,c):
	st.add_index(a)
	st.add_index(b)
	st.add_index(c)

func shape(col,rows,origin=Vector3.ZERO,rot=Vector3.ZERO,power=1.0,cloth=false,n=16):
	var turn=Basis.from_euler(rot)
	var start=count
	for j in rows.size():
		var row=rows[j]
		var z=row[3] if row.size()>3 else 0.0
		var x=row[4] if row.size()>4 else 0.0
		for i in n:
			var t=i*TAU/n
			var sx=sin(t)
			var sz=-cos(t)
			var v=Vector3(x+row[1]*signf(sx)*pow(absf(sx),power),row[0],z+row[2]*signf(sz)*pow(absf(sz),power))
			st.set_color(Color(col))
			st.set_uv(Vector2(v.x+v.z*0.31,v.y)*10.8 if cloth else Vector2(0.5,0.5))
			st.add_vertex(origin+turn*v)
			count+=1
			if j>0:
				var a=start+(j-1)*n+i
				var b=start+(j-1)*n+(i+1)%n
				index3(a,b,a+n)
				index3(b,b+n,a+n)
	for i in range(1,n-1):
		index3(start,start+i+1,start+i)
		index3(count-n,count-n+i,count-n+i+1)

func oval(col,x,y,z,w,h,d,rot=Vector3.ZERO,n=12):
	var rows=[]
	for i in 9:
		var a=lerpf(-1.55,1.55,i/8.0)
		rows.append([sin(a)*h,cos(a)*w,cos(a)*d])
	shape(col,rows,Vector3(x,y,z),rot,1.0,false,n)

func pad(col,x,y,z,w,h,d,rot=Vector3.ZERO):
	shape(col,[[-h,w*0.87,d*0.84],[-h*0.85,w,d],[h*0.85,w,d],[h,w*0.87,d*0.84]],Vector3(x,y,z),rot,0.32)

func seam(col,points,r,depth=1.0):
	for i in range(1,points.size()):
		var a:Vector3=points[i-1]
		var b:Vector3=points[i]
		var mid=(a+b)/2
		var turn=Quaternion(Vector3.UP,(b-a).normalized()).get_euler()
		oval(col,mid.x,mid.y,mid.z,r,a.distance_to(b)*0.61,r*depth,turn,8)

func attach(parent):
	st.generate_normals()
	var obj=MeshInstance3D.new()
	obj.mesh=st.commit()
	parent.add_child(obj)
	return obj
