extends SceneTree
# Run offline. Keep the ground, skyline and structural collision data resident.
class BakeHost extends Node3D:
	const SIZE=16.0
	var combat={"world":preload("res://melee/combat_world.gd").new()}
	var cycle={"lamps":[]}
	var cells={}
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
				var metro=p.z<=-57 and p.z>=-61 and (p.y>=7 or size.y>=8)
				var batch=shell if skyline or metro else cell(p)
				if not batch.batches.has(kind):batch.batches[kind]=PackedFloat32Array()
				batch.batches[kind].append_array(PackedFloat32Array([
					b.x.x,b.y.x,b.z.x,p.x,b.x.y,b.y.y,b.z.y,p.y,b.x.z,b.y.z,b.z.z,p.z,c.r,c.g,c.b,c.a]))
		k.batches.clear()

func _initialize():
	var host=BakeHost.new()
	preload("res://city.gd").new().build(host)
	var file=FileAccess.open("res://stream/gulabpur.bin",FileAccess.WRITE)
	file.store_64(0)
	var index={}
	for key in host.cells:
		index[key]=file.get_position()
		file.store_var(host.cells[key])
	var at=file.get_position()
	file.store_var([host.SIZE,index,host.shell,host.combat.world.boxes])
	file.seek(0)
	file.store_64(at)
	file.close()
	print("Baked ",index.size()," cells and ",host.combat.world.boxes.size()," collision proxies")
	host.free()
	quit()

