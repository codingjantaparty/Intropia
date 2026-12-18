extends RefCounted
const Kit=preload("res://kit.gd")
const DARK="312637"
const IVORY="ffe2b8"
const GLASS="314156"
const WALLS=["cf715b","81bdb3","efad63","df8875","86aabb","e9bc86","d89090"]
const SHOPS=[
 ["चाय टपरी","CHAI TAPRI","14796a"],["राजा सिनेमा","RAJA CINEMA","9c2952"],
 ["भारत वस्त्र","BHARAT TEXTILES","255a95"],["शर्मा स्वीट्स","SHARMA SWEETS","be323e"],
 ["गुलाब ढाबा","GULAB DHABA","db4d21"],["मोती ज्वेलर्स","MOTI JEWELLERS","79274b"],
 ["किराना स्टोर","KIRANA STORE","267657"],["लक्ष्मी मोटर्स","LAXMI MOTORS","2d486f"]]
var rng=RandomNumberGenerator.new()
func build(parent):
	rng.seed=529
	var world=parent.combat.world
	world.box(Vector3(0,-.15,0),Vector3(240,.3,240),"CONCRETE")
	world.box(Vector3(-8.49,.72,4.9),Vector3(1.52,1.38,4),"WOOD_SOLID")
	world.box(Vector3(-16,10,-16),Vector3(8,20,8),"CONCRETE",null,Basis(Vector3.UP,PI/4))
	for column in [-55,-31,-10,10,31,55]:
		world.box(Vector3(column,4,-59),Vector3(1.21,8,1.38),"CONCRETE")
	var k=Kit.new(parent)
	k.put(0,-0.15,0,240,0.3,240,"514d58")
	for side in 2:
		k.frame=Transform3D(Basis(Vector3.UP,side*PI/2),Vector3.ZERO)
		for x in [-52,0,52]:
			for z in [-26,26]:
				for j in range(-15,16,5):
					k.put(x,0.013,z+j,0.14,0.018,2.31,IVORY)
				for s in [-1,1]:
					k.put(x+s*6.66,0.014,z,0.107,0.014,36,"ffcc62")
					for j in range(-18,18):
						k.put(x+s*7.22,0.095,z+j+0.5,0.32,0.19,1,DARK if j%2 else "ffb73e")
					for j in range(-5,6):
						k.put(x+j*1.14,0.013,z+s*16.6,0.56,0.014,2.43,"ddd0b7")
				# sagging phone cables on concrete utility poles
				for s in [-1,1]:
					var px=x+8.1*s
					for j in [-14,14]:
						world.box(k.frame*Vector3(px,3.65,z+j),Vector3(.19,7.3,.19),"METAL")
						k.put(px,3.65,z+j,0.19,7.3,0.19,"655458")
						k.put(px,6.7,z+j,1.65,0.14,0.12,DARK)
						k.bar(Vector3(px,5,z+j),Vector3(px-s*1.75,5.97,z+j),0.085,DARK)
						k.put(px-s*1.8,6.04,z+j,0.87,0.11,0.43,DARK)
						k.put(px-s*1.8,5.95,z+j,0.79,0.09,0.35,"eee7d7","lamp")
						parent.cycle.lamps.append(k.frame*Vector3(px-s*1.8,5.88,z+j))
					for line in 3:
						var last=Vector3(px+line*0.53-0.51,6.79,z-14)
						for j in range(1,11):
							var p=Vector3(last.x,6.79-sin(j*PI/10)*(1.12+line*0.28),z-14+j*2.8)
							k.bar(last,p,0.036,DARK)
							last=p
		# row of buildings around the playable streets
		for s in [-1,1]:
			for j in range(-7,8):
				var h=rng.randf_range(6,18)
				world.box(k.frame*Vector3(69*s,h*.5,j*9),Vector3(12,h,8.95),"CONCRETE",null,k.frame.basis)
				k.put(69*s,h*0.5,j*9,12,h,8.95,WALLS[rng.randi()%7])
				k.put(69*s,h,j*9,12.4,0.36,9,IVORY)
				for y in range(2,int(h),3):
					for w in [-2.6,0,2.6]:
						k.put(62.97*s,y,j*9+w,0.15,1.65,1.63,GLASS)
						k.put(62.85*s,y+0.86,j*9+w,0.6,0.1,1.93,IVORY)
			for z in [-52,0,52]:
				for i in range(-6,7):
					k.put(z+i,0.47,60*s,0.96,0.9,0.62,"fcac32" if i%2 else DARK)
	k.frame=Transform3D.IDENTITY
	for x in [-26,26]:
		for z in [-26,26]:
			k.put(x,0.078,z,37.6,0.15,37.6,"c39983")
			world.box(Vector3(x,.078,z),Vector3(37.6,.15,37.6),"CONCRETE")
			world.box(Vector3(x,3,z),Vector3(31.4,6,31.4),"CONCRETE")
			block(parent,x,z)
	for z in [15,-36,39]:
		for i in range(-14,15):
			var x=i*0.68
			var y=5.7+x*x*0.019
			k.put(x,y,z,0.73,0.028,0.049,DARK,"box",0,0,x*0.038)
			k.put(x,y-0.27,z,0.54,0.56,0.046,["ff5949","ffbd36","109888","ea3960"][(i+14)%4],"cap",PI)
			if i%2:k.put(x,y+0.08,z,0.143,0.15,0.143,"fff5a1","light")
	for x in [-1,1]:
		for z in [-1,1]:
			palm(k,x*9.28,z*19)
			palm(k,x*36,z*9.2)
	tower(k)
	metro(k)
	stall(k)
	for p in [Vector3(-8.19,0,22.5),Vector3(8.19,0,-31.6),Vector3(43.8,0,18)]:
		world.box(p+Vector3.UP*.68,Vector3(1.42,1.35,2.42),"WOOD_SOLID")
		fruit_cart(k,p)
	k.finish()

func fruit_cart(k,p):
	k.frame=Transform3D(Basis.IDENTITY,p)
	for s in [-1,1]:
		for t in [-1,1]:
			k.put(s*0.56,0.53,t*0.85,0.78,0.105,0.78,DARK,"round",0,0,PI/2)
			k.put(s*0.56,0.53,t*0.85,0.58,0.119,0.58,"d89b68","round",0,0,PI/2)
		k.put(0,1.46,s*1.04,0.068,2.45,0.068,DARK)
	k.put(0,0.997,0,1.39,0.26,2.37,"b06235")
	k.put(0,2.76,0,1.98,0.18,2.75,"ea5840")
	for i in range(-3,4):k.put(0,2.61,i*0.388,1.97,0.19,0.386,"ffbe38" if i%2 else "da4834")
	for j in 3:
		var col=["f04c30","ffb52a","88b638"][j]
		for x in 6:
			for z in 3:k.put(x*0.207-0.51,1.23,j*0.73+z*0.214-0.95,0.219,0.213,0.22,col,"orb")
		for x in 5:k.put(x*0.207-0.407,1.38,j*0.73-0.75,0.221,0.22,0.22,col,"orb")
	k.frame=Transform3D.IDENTITY

func block(parent,x,z):
	var k=Kit.new(parent)
	k.put(x,3,z,31.4,6,31.4,"ab6e62")
	for face in 4:
		var a=face*PI/2
		var basis=Basis(Vector3.UP,a)
		for j in [-1,0,1]:
			var center=Vector3(x,0,z)+basis*Vector3(10.42*j,0,15.66)
			k.frame=Transform3D(basis,center)
			var floors=rng.randi_range(1,3)
			if center.z>0 and abs(center.x)<11:floors=1 if j==1 else 2
			var h=4+floors*3.12
			var c=WALLS[rng.randi()%7]
			var shop=SHOPS[rng.randi()%8]
			if x==26 and z==26 and face==3:shop=SHOPS[j+1]
			if x==-26 and z==26 and face==1:shop=SHOPS[j+4]
			parent.combat.world.box(k.frame*Vector3(0,h/2,-3.21),Vector3(10.39,h,6.42),"CONCRETE",null,k.frame.basis)
			k.put(0,h/2,-3.21,10.39,h,6.42,c)
			k.put(0,h,-3.1,10.54,0.29,6.93,IVORY)
			k.put(0,h+0.49,0,10.38,0.9,0.2,c)
			if rng.randf()>0.4:
				k.put(2,h+1.08,-1.98,1.91,2.07,1.91,DARK,"round")
				for yy in [0.4,1.6]:k.put(2,h+yy,-1.98,2,0.1,2,"54414a","round")
			for f in floors:
				var y=5.55+f*3.12
				for w in [-3.28,0,3.28]:
					k.put(w,y,0.048,1.97,2.04,0.12,IVORY)
					var occupied=rng.randf()<0.32
					k.put(w,y,0.14,1.77,1.86,0.093,GLASS,"window" if occupied else "box")
					k.put(w,y,0.2,0.08,1.93,0.064,DARK)
					k.put(w,y+1.06,0.31,2.29,0.12,0.66,IVORY)
				if f%2==0:
					k.put(0,y-1.26,0.56,10.42,0.17,1.36,IVORY)
					for off in [-0.9,-0.34]:k.put(0,y+off,1.17,10.33,0.066,0.064,DARK)
					for n in range(-10,11):k.put(n*0.51,y-0.76,1.175,0.037,0.9,0.037,DARK)
					k.put(2,y-1,0.82,0.6,0.47,0.53,"b25231","cap",PI)
					k.put(2,y-0.61,0.82,1.03,0.74,0.81,"488555","orb")
			k.put(0,1.54,0.047,9.58,2.88,0.16,DARK)
			for w in [-3.18,3.18]:
				k.put(w,1.41,0.16,2.86,2.46,0.1,"476571")
				for n in 3:
					k.put(w,0.61+n*0.62,0.27,2.91,0.092,0.34,"915a40")
					for t in 5:k.put(w-1+t*0.47,0.8+n*0.62,0.27,0.29,0.34,0.24,["ffb633","c34a2c","61945c","e4c689"][(t+n)%4])
			k.put(0,3.49,0.278,10.13,1.638,0.43,shop[2])
			k.sign_at(0,3.76,0.512,shop[0],0.76)
			k.sign_at(0,3.081,0.517,shop[1],0.42)
			for t in range(-6,7):
				var stripe=shop[2] if t%2 else IVORY
				k.put(t*0.762,2.588,0.922,0.762,0.116,1.91,stripe,"box",0.218)
				k.put(t*0.762,2.302,1.83,0.762,0.237,0.101,stripe)
	k.finish()

func palm(k,x,z):
	k.put(x,4,z,0.43,8,0.43,"774830","cap")
	for i in 11:
		var r=i*TAU/11
		var v=Vector3(sin(r),0,cos(r))
		var top=Vector3(x,7.87,z)
		var mid=top+v*1.74+Vector3.UP*(0.61+i%3*0.28)
		var col="267054" if i%2 else "5c823b"
		k.bar(top,mid,0.33,col)
		k.put(mid.x,mid.y,mid.z,0.9,0.23,2.5,col,"orb",0.11,r)
		var p=mid+v*1.26-Vector3.UP*0.58
		k.put(p.x,p.y,p.z,0.61,0.2,1.78,col,"orb",0.79,r)

func tower(k):
	k.frame=Transform3D(Basis(Vector3.UP,PI/4),Vector3(-16,0,-16))
	for spec in [[10,8,20,"be674a"],[13,9,0.45,IVORY],[19,9,0.5,IVORY],[21,6,4,"d88959"],[23,7,0.55,IVORY]]:
		k.put(0,spec[0],0,spec[1],spec[2],spec[1],spec[3])
	for s in [-1,1]:
		k.put(s*3.58,10,4,0.51,20,0.5,IVORY)
		k.put(s*3.58,20.42,3.65,1.25,2.3,1.25,"cb764f","round")
		k.put(s*3.58,21.75,3.65,1.56,1.72,1.56,IVORY,"orb")
	for x in [-2,0,2]:
		k.put(x,21,3,1.15,2.3,0.14,GLASS)
		k.put(x,22.17,3,1.15,1.15,0.17,GLASS,"orb")
	k.put(0,23.31,0,6.8,6.35,6.8,"ffb66d","orb")
	k.put(0,27.21,0,0.19,2.78,0.19,"da8339","cap")
	k.put(0,16,4.12,5.08,0.29,5.08,DARK,"round",PI/2)
	k.put(0,16,4.31,4.69,0.12,4.69,"ffdf95","round",PI/2)
	for j in 12:k.put(2*sin(j*PI/6),16+2*cos(j*PI/6),4.4,0.1,0.24,0.07,DARK,"box",0,0,-j*PI/6)
	k.bar(Vector3(0,16,4.43),Vector3(-0.45,17.78,4.43),0.139,DARK)
	k.bar(Vector3(0,16,4.44),Vector3(1.14,16.75,4.44),0.17,DARK)
	k.put(0,7,4.07,5.6,8,0.18,GLASS)
	k.sign_at(0,11.84,4.31,"NAGAR PALIKA",0.59)
	k.frame=Transform3D.IDENTITY

func metro(k):
	for x in [-55,-31,-10,10,31,55]:
		k.put(x,4,-59,1.21,8,1.38,"a5908a")
		k.put(x,7.6,-59,2,1.4,4.15,"c1a694")
	k.put(0,8.7,-59,164,1.08,4.89,"c8b3a1")
	for x in [-32,-20,-8,4]:
		k.put(x,10.9,-59,11.78,3.2,3.12,"e9e5d7")
		k.put(x,10.02,-57.39,11.78,0.36,0.16,"2777a8")
		for t in range(-3,4):k.put(x+t*1.55,11.33,-57.39,1.11,1.13,0.1,GLASS)

func stall(k):
	k.frame=Transform3D(Basis(Vector3.UP,PI/2),Vector3(-8.49,0,4.9))
	k.put(0,0.71,0,3.85,1.15,1.41,"218882")
	k.put(0,1.29,0,4,0.16,1.52,"865238")
	for x in [-1.82,1.82]:
		k.put(x,1.69,0,0.097,3.2,0.1,DARK)
	for t in range(-5,6):k.put(t*0.399,2.88,0,0.399,0.142,2.15,"ff8951" if t%2 else IVORY,"box",0.13)
	k.put(0,3.33,0,3.9,0.79,0.24,"ffe796")
	k.sign_at(0,3.33,0.14,"CHAI TAPRI",0.56,"913128")
	for x in [-1.2,-0.6]:k.put(x,1.687,0,0.502,0.64,0.52,"c5b4a0","round")
	for x in range(5):k.put(0.24*x+0.31,1.49,0.33,0.15,0.225,0.15,IVORY,"cap",PI)
	k.frame=Transform3D.IDENTITY

