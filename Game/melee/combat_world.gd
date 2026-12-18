extends RefCounted
enum SurfaceType { FLESH, CONCRETE, METAL, CAR_BODY, CAR_GLASS, WOOD_SOLID, GENERIC_SOLID }
const Hurtbox=preload("res://melee/hurtbox.gd")
var boxes=[]
var hurtboxes={}
var game

func box(center,size,surface="GENERIC_SOLID",parent=null,rotation=Basis.IDENTITY):
	assert(SurfaceType.has(surface))
	boxes.append({"center":center,"half":size*.5,"surfaceType":surface,"parent":parent,"basis":rotation})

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
		var sill=.95 if car else 1.02
		vehicle.set_meta("surfaceType","CAR_BODY")
		box(Vector3.UP*sill*.5,Vector3(half.x*2,sill,half.y*2),"CAR_BODY",vehicle)
		box(Vector3(0,1.16,.48 if car else -.6),Vector3(1.62,.42,2.85) if car else Vector3(1.28,1.12,1),"CAR_GLASS",vehicle)
		if not car:box(Vector3(0,1.35,.64),Vector3(1.34,.68,1.12),"CAR_BODY",vehicle)

# Swept sphere against oriented boxes using the expanded slab intervals.
func solid(a,b,r,static_only=false):
	var nearest={}
	var best=1.001
	for shape in boxes:
		var node=shape.parent
		if node and not node.visible:continue
		if static_only and node!=null:continue
		var center=node.to_global(shape.center) if node else shape.center
		var basis=node.global_basis if node else shape.basis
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

