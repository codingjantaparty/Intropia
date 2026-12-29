extends SceneTree
# Run offline. Keep the ground, skyline and structural collision data resident.
class BakeHost extends Node3D:
	const SIZE=32.0
	var combat={"world":preload("res://melee/combat_world.gd").new()}
	var cycle={"lamps":[]}
	var cells={}
	var outlines=[]
	func import_blocks():
		var file=FileAccess.open("res://../Pipeline/dublin.dat",FileAccess.READ)
		assert(file!=null,"Run Pipeline/dublin.py to regenerate building geometry")
		var buildings=file.get_32()
		var count=file.get_32()
		var groups=file.get_32()
		for j in count:
			var n=file.get_32()
			var points=file.get_buffer(n*8).to_float32_array()
			var loop=PackedVector3Array()
			for i in n:loop.append(Vector3(points[2*i],0,points[2*i+1]))
			outlines.append(loop)
			for i in n:
				var a=loop[i-1]
				var b=loop[i]
				var mid=(a+b)*.5
				if maxf(absf(mid.x),absf(mid.z))>355:continue
				var angle=atan2(a.z-b.z,b.x-a.x)
				var map=preload("res://dublin/map.gd")
				var water=mid.z>=map.bank_at(map.NORTH,mid.x)-1. and mid.z<=map.bank_at(map.SOUTH,mid.x)+1.
				var h=1. if water else 15.
				combat.world.box(mid+Vector3.UP*h*.5,Vector3(a.distance_to(b),h,.18),"CONCRETE",null,Basis(Vector3.UP,angle))
		for j in groups:
			var x=file.get_32()
			var z=file.get_32()
			if x>2147483647:x-=4294967296
			if z>2147483647:z-=4294967296
			var slot=cell(Vector3(x*SIZE+1,0,z*SIZE+1))
			var n=file.get_32()
			var arrays=[]
			arrays.resize(Mesh.ARRAY_MAX)
			for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:
				var flat=file.get_buffer(12*n).to_float32_array()
				var arr=PackedVector3Array()
				arr.resize(n)
				for k in n:arr[k]=Vector3(flat[3*k],flat[3*k+1],flat[3*k+2])
				arrays[channel]=arr
			for channel in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				var flat=file.get_buffer(8*n).to_float32_array()
				var arr=PackedVector2Array()
				arr.resize(n)
				for k in n:arr[k]=Vector2(flat[2*k],flat[2*k+1])
				arrays[channel]=arr
			slot["mesh"]=arrays
		var distant=preload("res://kit.gd").new(self)
		for z in 96:
			for x in 96:
				var h=file.get_8()-.8
				if h>2.:
					distant.put(8*x-380,h*.5,8*z-380,8.,h,8.,"927b70")
		distant.finish()
		print("Dublin buildings ",buildings," in ",groups," mesh cells")
	var shell={"batches":{},"signs":[],"lights":[]}
	func cell(p):
		var key=Vector2i(floori(p.x/SIZE),floori(p.z/SIZE))
		if not cells.has(key):cells[key]={"batches":{},"signs":[],"lights":[]}
		return cells[key]
	func bake_batch(k):
		for lamp in cycle.lamps:cell(lamp).lights.append(lamp)
		cycle.lamps.clear()
		for label in k.node.get_children():
			cell(label.position).signs.append([label.transform,label.text,label.pixel_size,label.modulate])
		for kind in k.batches:
			for pair in k.batches[kind]:
				var t=pair[0]
				var b=t.basis
				var p=t.origin
				var c=pair[1]
				var size=b.get_scale().abs()
				# Long silhouettes must survive when their midpoint is outside the detail ring.
				var skyline=size.x>=8 or size.z>=8 or size.y>8 or p.y>=14
				var batch=shell if skyline else cell(p)
				if not batch.batches.has(kind):batch.batches[kind]=PackedFloat32Array()
				batch.batches[kind].append_array(PackedFloat32Array([
					b.x.x,b.y.x,b.z.x,p.x,b.x.y,b.y.y,b.z.y,p.y,b.x.z,b.y.z,b.z.z,p.z,c.r,c.g,c.b,c.a]))
		k.batches.clear()

func _initialize():
	var host=BakeHost.new()
	host.import_blocks()
	preload("res://city.gd").new().build(host)
	var file=FileAccess.open("res://stream/dublin.bin",FileAccess.WRITE)
	file.store_64(0)
	var index={}
	for key in host.cells:
		index[key]=file.get_position()
		file.store_var(host.cells[key])
	var at=file.get_position()
	file.store_var([host.SIZE,index,host.shell,host.combat.world.boxes,host.outlines])
	file.seek(0)
	file.store_64(at)
	file.close()
	print("Baked ",index.size()," cells and ",host.combat.world.boxes.size()," collision proxies")
	host.free()
	quit()

