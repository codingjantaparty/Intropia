extends RefCounted
enum SurfaceType { FLESH, CONCRETE, METAL, CAR_BODY, CAR_GLASS, WOOD_SOLID, GENERIC_SOLID }
const Hurtbox=preload("res://melee/hurtbox.gd")
var boxes=[]
var grid={}
var mobile=[]
const GRID=16.0

func tile(p):
	return Vector2i(floori(p.x/GRID),floori(p.z/GRID))

func build_grid():
	for shape in boxes:
		var h=shape.half
		var b=shape.basis
		var span=b.x.abs()*h.x+b.y.abs()*h.y+b.z.abs()*h.z
		var lo=tile(shape.center-span)
		var hi=tile(shape.center+span)
		for x in range(lo.x,hi.x+1):
			for z in range(lo.y,hi.y+1):
				var key=Vector2i(x,z)
				if not grid.has(key):grid[key]=[]
				grid[key].append(shape)

func candidates(a,b,r):
	if grid.is_empty():return boxes
	var lo=tile(a.min(b)-Vector3.ONE*r)
	var hi=tile(a.max(b)+Vector3.ONE*r)
	if lo==hi:return grid.get(lo,[])+mobile
	if (hi.x-lo.x+1)*(hi.y-lo.y+1)>6:return boxes
	var near=mobile.duplicate()
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):near.append_array(grid.get(Vector2i(x,z),[]))
	return near

var hurtboxes={}
var game

func box(center,size,surface="GENERIC_SOLID",parent=null,rotation=Basis.IDENTITY):
	assert(SurfaceType.has(surface))
	boxes.append({"center":center,"half":size*.5,"surfaceType":surface,"parent":parent,"basis":rotation})

	if not grid.is_empty():mobile.append(boxes.back())

func register(entity):
	var shapes=[]
	var id=entity.get_instance_id()
	hurtboxes[id]=shapes
	if entity==game.player:
		shapes.append(Hurtbox.new(entity,entity.head,-1,Vector3.UP*.115,.155,"HEAD"))
		for y in [.06,.29]:shapes.append(Hurtbox.new(entity,entity.torso,-1,Vector3.UP*y,.245,"TORSO"))
		for limb in entity.hips+entity.knees+entity.elbows:
			shapes.append(Hurtbox.new(entity,limb,-1,Vector3.DOWN*.18,.175,"LIMBS"))
	else:
		var rig=entity.get_meta("rig")
		var height=entity.get_meta("height")
		# Imported nine-bone skins have a common root for the chest and skull.
		shapes.append(Hurtbox.new(entity,rig,0,Vector3.UP*(height-.135),.155,"HEAD"))
		for y in [.52,.645,.76]:shapes.append(Hurtbox.new(entity,rig,0,Vector3.UP*(height*y),.22,"TORSO"))
		for j in range(1,rig.get_bone_count()):
			var leg=j in [1,2,5,6]
			for t in [.24,.72]:
				shapes.append(Hurtbox.new(entity,rig,j,Vector3.DOWN*t*(.42 if leg else .28),.126 if leg else .094,"LIMBS"))

func vehicles(fleet):
	for vehicle in fleet:
		var half=game.Actors.size_of(vehicle)
		var car=half.y>2
		var compact=vehicle.get_meta("compact",false)
		var sill=1.19 if compact else (.95 if car else 1.02)
		vehicle.set_meta("surfaceType","CAR_BODY")
		box(Vector3.UP*sill*.5,Vector3(half.x*2,sill,half.y*2),"CAR_BODY",vehicle)
		if compact:
			# Side windows and inclined panes follow the actual roofline.
			box(Vector3(0,1.425,.485),Vector3(1.62,.47,2.13),"CAR_GLASS",vehicle)
			box(Vector3(0,1.439,-.739),Vector3(1.48,.925,.045),"CAR_GLASS",vehicle,Basis(Vector3.RIGHT,.99))
			box(Vector3(0,1.455,1.838),Vector3(1.36,.51,.036),"CAR_GLASS",vehicle,Basis(Vector3.RIGHT,-.80))
			box(Vector3(0,1.692,.57),Vector3(1.51,.092,2.15),"CAR_BODY",vehicle)
		else:box(Vector3(0,1.16,.48 if car else -.6),Vector3(1.62,.42,2.85) if car else Vector3(1.28,1.12,1),"CAR_GLASS",vehicle)
		if not car:box(Vector3(0,1.35,.64),Vector3(1.34,.68,1.12),"CAR_BODY",vehicle)

# Swept sphere against oriented boxes using the expanded slab intervals.
func solid(a,b,r,static_only=false,exclude=null,sight=false):
	var nearest={}
	var best=1.001
	for shape in candidates(a,b,r):
		if shape.get("broken",false):continue
		var node=shape.parent
		if sight and shape.surfaceType=="CAR_GLASS":continue
		if node and (node==exclude or not node.visible):continue
		if static_only and node!=null:continue
		var center=node.to_global(shape.center) if node else shape.center
		var basis=node.global_basis*shape.basis if node else shape.basis
		var half=shape.half
		if center.distance_squared_to(a)>pow(half.length()+r+a.distance_to(b),2):continue
		var p=(a-center)*basis
		var d=(b-a)*basis
		var bounds=half+Vector3.ONE*r
		var enter=0.0
		var leave=1.0
		var normal=Vector3.ZERO
		for i in 3:
			if absf(d[i])<.000001:
				if absf(p[i])>bounds[i]:
					leave=-1
					break
				continue
			var near=(-signf(d[i])*bounds[i]-p[i])/d[i]
			var far=(signf(d[i])*bounds[i]-p[i])/d[i]
			if near>enter:
				enter=near
				normal=Vector3.ZERO
				normal[i]=-signf(d[i])
			leave=minf(far,leave)
			if leave<enter:break
		if enter>leave or enter>=best:continue
		if normal==Vector3.ZERO:
			var axis=(bounds-p.abs()).min_axis_index()
			normal[axis]=1 if p[axis]>=0 else -1
		var point=(p+d*enter).clamp(-half,half)
		var face=normal.abs().max_axis_index()
		point[face]=normal[face]*half[face]
		best=enter
		nearest={"fraction":best,"hitPoint":center+basis*point,"hitNormal":basis*normal,"surfaceType":shape.surfaceType,"hitZone":"SURFACE","targetId":node.get_instance_id() if node else game.get_instance_id()}
	return nearest

func trace(attacker,a,b,r):
	var results=[]
	var wall=solid(a,b,r)
	if wall:results.append(wall)
	for id in hurtboxes:
		if id==attacker.get_instance_id():continue
		if attacker!=game.player and id!=game.player.get_instance_id():continue
		var entity=instance_from_id(id)
		if not entity.visible or entity.global_position.distance_to(a)>2.5+a.distance_to(b):continue
		var nearest={}
		for shape in hurtboxes[id]:
			var hit=shape.sweep(a,b,r)
			if hit and (nearest.is_empty() or hit.fraction<nearest.fraction):nearest=hit
		if nearest:results.append(nearest)
	return results

