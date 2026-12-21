extends RefCounted
const Kit=preload("res://kit.gd")
const BLACK="211d2b"
const GLASS="263950"
const SILVER="b0a9a1"
const TYRE="171722"
const SKIN="b76b45"

static func human(parent,shirt):
	var k=Kit.new(parent)
	k.put(0,1.15,0,0.51,0.62,0.32,shirt,"cap",PI,0,0)
	k.put(0,1.16,0,0.46,0.56,0.28,shirt)
	k.put(0,1.4,0,0.58,0.22,0.34,shirt,"orb")
	k.put(0,0.9,0,0.43,0.12,0.29,BLACK)
	k.put(0,1.51,0,0.17,0.21,0.17,SKIN,"round")
	k.put(0,1.69,-0.02,0.32,0.4,0.33,SKIN,"orb")
	k.put(0,1.78,0.01,0.35,0.31,0.36,BLACK,"orb")
	k.put(-0.045,1.87,-0.075,0.33,0.15,0.25,BLACK,"orb",0,0,-0.23)
	k.put(0,1.69,0.09,0.29,0.21,0.16,BLACK,"orb")
	k.put(0,1.65,-0.18,0.05,0.064,0.039,SKIN)
	k.put(0,1.588,-0.155,0.11,0.023,0.018,"492833")
	for s in [-1,1]:
		k.put(s*0.154,1.67,0,0.051,0.092,0.066,SKIN,"orb")
		k.put(s*0.068,1.695,-0.169,0.036,0.024,0.019,BLACK)
		k.put(s*0.07,1.734,-0.163,0.069,0.015,0.018,BLACK)
	var body=k.finish()
	for s in [-1,1]:
		var leg=Kit.new(body)
		leg.put(0,-0.195,0,0.192,0.45,0.245,"27354b")
		leg.put(0,-0.583,0,0.166,0.41,0.192,"30415b")
		leg.put(0,-0.793,-0.046,0.19,0.147,0.318,"603a2e")
		leg.put(0,-0.853,-0.046,0.2,0.036,0.332,"e8ccb0")
		leg.finish().position=Vector3(s*0.116,0.88,0)
		var arm=Kit.new(body)
		arm.put(0,-0.12,0,0.15,0.335,0.202,shirt)
		arm.put(0,-0.278,0,0.158,0.066,0.211,shirt)
		arm.put(0,-0.419,-0.025,0.109,0.276,0.132,SKIN,"box",0.18)
		arm.put(0,-0.586,-0.058,0.119,0.185,0.149,SKIN,"orb")
		arm.finish().position=Vector3(s*0.294,1.403,0)
	return body

static func walk(body,phase,weight,jump=false):
	for i in 4:
		var limb=body.get_child(body.get_child_count()-4+i)
		var sign_dir=1 if i in [0,3] else -1
		limb.rotation.x=sign_dir*(sin(phase)*weight if not jump else 0.55)
		if i%2:limb.rotation.z=(1 if i==3 else -1)*(0.97 if jump else 0.09)

static func car(parent):
	var vehicle=preload("res://vehicles/kamraz.glb").instantiate()
	vehicle.name="Kamraz"
	parent.add_child(vehicle)
	var trim=Kit.new(vehicle.get_node("Body"))
	trim.sign_at(0,0.816,2.157,"K A M R A Z",0.064,"201f26")
	for side in [-1,1]:
		var z=2.215 if side==1 else -2.164
		var h=0.423 if side==1 else 0.482
		trim.put(0,h,z,0.535,0.136,0.025,"191a25")
		trim.put(0,h,z+side*0.014,0.518,0.119,0.009,"f5f1df","lit")
		trim.put(-side*0.241,h,z+side*0.02,0.035,0.115,0.005,"31568e")
		trim.sign_at(0.017*side,h,z+side*0.024,"GP 04  2718",0.081,"17202c",0.0 if side==1 else PI)
	trim.finish()
	return vehicle

static func auto(parent):
	# Keep the source FBX-to-glTF correction under the traffic heading.
	var vehicle=Node3D.new()
	parent.add_child(vehicle)
	var rickshaw=preload("res://vehicles/auto.glb").instantiate()
	vehicle.add_child(rickshaw)
	rickshaw.scale*=1.09
	rickshaw.position.y-=0.009
	return vehicle
