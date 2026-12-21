extends RefCounted
const Kit=preload("res://kit.gd")
const BLACK="211d2b"
const GLASS="263950"
const SILVER="b0a9a1"
const TYRE="171722"
const SKIN="b76b45"

static func human(parent,shirt,hero=false):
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
		if hero:
			k.put(s*0.176,1.25,0,0.055,0.48,0.34,BLACK)
			k.put(s*0.17,1.46,0,0.065,0.075,0.24,"51423d")
	if hero:
		for i in 5:
			k.put(0,1.0+i*0.1,0,0.464,0.017,0.285,"80b4c6")
			k.put((i-2)*0.092,1.19,0,0.014,0.49,0.289,"80b4c6")
		k.put(0,1.22,0.213,0.4,0.51,0.21,"392e37")
		k.put(0,1.45,0.21,0.4,0.14,0.22,"392e37","orb")
		k.put(0,1.16,0.326,0.328,0.24,0.075,"604239")
		k.put(0,1.24,0.368,0.33,0.016,0.011,"ce8851")
		k.put(0,1.38,0.326,0.11,0.065,0.014,"ffb648")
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
		arm.put(0,-0.278,0,0.158,0.066,0.211,"87b6d4" if hero else shirt)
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

static func wheel(k,x,z,r):
	k.put(x,r,z,r*2,0.25,r*2,TYRE,"round",0,0,PI/2)
	for s in [-1,1]:
		k.put(x+s*0.13,r,z,r*1.34,0.023,r*1.34,SILVER,"round",0,0,PI/2)
		k.put(x+s*0.144,r,z,r*0.95,0.02,r*0.95,BLACK,"round",0,0,PI/2)

static func car(parent):
	var base=Node3D.new()
	parent.add_child(base)
	var k=Kit.new(base)
	var paint="ff9b16"
	k.put(0,0.48,0,1.85,0.36,3.94,paint)
	k.put(0,0.804,0,1.93,0.34,3.86,paint)
	k.put(0,0.29,0,1.86,0.124,3.97,BLACK)
	k.put(0,1.238,0.19,1.69,0.55,1.96,GLASS)
	k.put(0,1.216,-1.014,1.68,0.092,0.788,GLASS,"box",-0.82)
	k.put(0,1.222,1.375,1.69,0.089,0.764,GLASS,"box",0.912)
	k.put(0,1.52,0.204,1.74,0.105,1.911,BLACK)
	k.put(0,1.528,1.21,1.835,0.07,0.34,paint)
	k.put(0,0.73,1.944,1.86,0.275,0.05,BLACK)
	k.put(0,0.739,1.982,0.633,0.155,0.041,"fff6cb")
	k.sign_at(0,0.738,2.01,"GP 04  2718",0.105,BLACK)
	k.put(0,0.58,-1.978,1.078,0.35,0.06,BLACK)
	for s in [-1,1]:
		k.put(s*0.845,1.23,-1.012,0.079,0.124,0.82,paint,"box",-0.82)
		k.put(s*0.845,1.22,1.37,0.096,0.135,0.81,paint,"box",0.912)
		k.put(s*0.85,1.22,0.205,0.046,0.56,0.106,BLACK)
		k.put(s*0.98,1.075,-0.775,0.246,0.131,0.194,BLACK)
		k.put(s*0.965,0.889,0.064,0.033,0.05,0.18,BLACK)
		k.put(s*0.707,0.764,1.98,0.444,0.129,0.035,"ff3535","lit")
		k.put(s*0.723,0.781,-1.971,0.393,0.166,0.049,"fff6c7","lit")
		k.put(s*0.693,0.351,1.996,0.23,0.105,0.073,SILVER)
		k.put(s*0.172,0.981,-1.603,0.222,0.02,0.621,BLACK)
	k.finish()
	for s in [-1,1]:
		for end in [-1,1]:
			var w=Kit.new(base)
			wheel(w,0,0,0.365)
			w.finish().position=Vector3(s*0.914,0,end*1.257)
	return base

static func auto(parent):
	var k=Kit.new(parent)
	k.put(0,0.62,0,1.53,0.743,2.61,"13835b")
	k.put(0,1.38,0.243,1.58,1.009,2.192,BLACK)
	k.put(0,1.477,-1.065,1.356,0.738,0.118,GLASS,"box",-0.36)
	k.put(0,1.855,0.116,1.67,0.29,2.583,"ffb51a")
	k.put(0,1.43,1.34,1.585,0.87,0.08,"ffb51a")
	k.put(0,1.42,1.395,1.06,0.456,0.05,BLACK)
	k.put(0,0.65,1.324,0.52,0.179,0.05,"ffd649")
	k.put(0,0.793,-1.336,0.289,0.282,0.094,"fff1c3","light")
	for s in [-1,1]:
		wheel(k,s*0.718,0.856,0.316)
		k.put(s*0.623,0.71,1.33,0.172,0.218,0.065,"ff4939","lit")
		k.put(s*0.735,1.377,-1.066,0.081,0.844,0.089,"ffba27","box",0.36)
		k.put(s*0.803,1.137,0.44,0.068,0.27,1.16,"91644d")
	wheel(k,0,-1.221,0.312)
	return k.finish()
