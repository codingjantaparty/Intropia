extends RefCounted
# Street-level interpretation of the city-centre tiles from Building City Dashboards.
const Kit=preload("res://kit.gd")
const Map=preload("res://dublin/map.gd")
const IRON="26353b"
const STONE="d8c7a9"
const WHITE="ede4c8"
const GOLD="f6bc49"
var k
var host
var rng=RandomNumberGenerator.new()

func build(parent):
	host=parent
	k=Kit.new(parent)
	rng.seed=2157
	parent.combat.world.box(Vector3(0,-.16,0),Vector3(768,.32,768),"CONCRETE")
	boulevard()
	quays()
	viaduct()
	landmarks()
	frontages()
	stall()
	k.finish()

func obstacle(p,size,material="CONCRETE"):
	host.combat.world.box(p,size,material)
	host.combat.world.boxes.back()["nav"]=true

func strip(a,b,width,color,y=.012):
	var delta=b-a
	var p=(a+b)*.5
	k.put(p.x,y,p.y,width,.009,delta.length(),color,"box",0,atan2(delta.x,delta.y))

func boulevard():
	# Sandstone kerbs, tram tracks, bus lanes, pedestrian refuges and crossings.
	for s in [-1,1]:
		for z in range(-364,207,8):
			if abs(z+127)<12 or abs(z-35)<12 or abs(z-123)<10 or abs(z-200)<9:continue
			k.put(10.3*s,.008,z,.11,.012,7.95,GOLD)
			k.put(10.05*s,.008,z,.11,.012,7.95,GOLD)
			k.put(6.98*s,.009,z,.135,.012,4.25,WHITE)
			k.put(.22*s,.008,z,.121,.012,7.97,WHITE)
			for x in [7.82,9.26]:k.put(x*s,.015,z,.084,.02,7.98,"bdbcc4")
		for z in range(-302,102,28):
			if abs(z+127)<9 or abs(z-34)<9:continue
			var point=Vector3(s*11.95,0,z)
			var light=point+Vector3(-s*1.8,5.88,0)
			obstacle(point+Vector3.UP*3.65,Vector3(.19,7.3,.19),"METAL")
			host.combat.world.boxes.back().support=light
			host.cycle.lamps.append(light)
			if (z<-100 or z> -65 or s==1) and abs(z)>20 and abs(z-32)>17 and not (s==1 and z==62):
				tree(s*13.6,z+7)
		for z in [-239,-166,-112,-58,-12,54,108]:
			k.put(11.35*s,3.05,z,.1,6.1,.1,IRON,"round")
			k.put(11.35*s,5.58,z,.34,.94,.24,IRON)
			for i in 3:k.put(11.35*s,5.26+.28*i,z+.121,.175,.175,.06,["48ceb1","cc791b","9a2730"][i],"lit")

			for i in 3:k.put(11.35*s,4.71-i*.55,z,.12,.55,.86,["159758","fff6e7","ef832d"][i])
		for z in range(-300,112,28):
			k.put(8.53*s,6.26,z,.028,.028,28,IRON)
			k.put(0,6.3,z,23.7,.024,.024,IRON)
	for z in [-201,-139,-116,21,47,112,132,195]:
		for x in range(-10,11,2):k.put(x,.016,z,.93,.011,3.1,"d5d2c6")
	for z in [-127,35]:
		for x in range(-342,343,7):
			if abs(x)>15:k.put(x,.012,z if z<0 or x>0 else z+maxf(-22,.066*x),2.9,.015,.1,WHITE)
	for z in [-282,-211,-159,-101,-72,-30,1,68,98]:
		if abs(z-95)<8:continue
		for s in [-1,1]:
			k.put(s*4.4,.012,z,.16,.014,3,WHITE)
			for t in [-1,1]:k.put(s*4.4+.28*t,.013,z+1.16*s,.16,.014,1.07,WHITE,"box",0,-t*s*.58)
	for z in [-280,-231,-181,-99,-61,-7,76]:
		for x in [-1,1]:k.put(x*10.55,.012,z,.26,.009,1.45,GOLD)

func tree(x,z):
	if Map.normal(Vector3(x,0,z),.7)!=Vector3.ZERO:return
	k.put(x,.055,z,1.35,.11,1.35,"766556","round")
	k.put(x,1.69,z,.28,3.36,.28,"6a4836","round")
	for i in 6:
		var a=i*TAU/6.
		var size=rng.randf_range(1.88,2.65)
		k.put(x+cos(a)*.89,3.87+rng.randf_range(-.38,.71),z+sin(a)*.89,size,size*1.25,size,["577648","66834b","7b9145","89a04f","435f41","566e3c"][i],"orb")
	k.put(x,5.2,z,2.57,2.54,2.63,"84974e","orb")

func baluster(x,z):
	k.put(x,.53,z,.48,1.08,.48,STONE)
	k.put(x,1.16,z,.64,.19,.64,WHITE)
	k.put(x,2.96,z,.14,3.54,.14,IRON,"round")
	k.put(x,1.71,z,.27,.87,.27,IRON,"round")
	for side in [-1,0,1]:
		k.put(x+.56*side,4.31,z,.68,.074,.075,IRON)
		k.put(x+.57*side,4.69+.36*(1-abs(side)),z,.38,.56,.38,"ffebba","lamp")
		k.put(x+.57*side,5.05+.36*(1-abs(side)),z,.58,.27,.58,IRON,"cap")

func quays():
	for line in [Map.NORTH,Map.SOUTH]:
		for x in range(-380,380,2):
			var z=Map.bank_at(line,float(x))
			var open=false
			for passway in Map.CROSSINGS:
				if abs(x-passway.x)<=passway.y:open=true
			if open:continue
			var a=Vector2(x-1,Map.bank_at(line,x-1))
			var b=Vector2(x+1,Map.bank_at(line,x+1))
			strip(a,b,.51,"958973",.29)
			k.put(x,.38,z,.55,.76,2.03,"897d71","box",0,atan2(b.x-a.x,b.y-a.y))
			k.put(x,.82,z,.68,.14,2.08,STONE,"box",0,atan2(b.x-a.x,b.y-a.y))
			if x%24==0:
				baluster(x,z)
				tree(x,z+(-2 if line==Map.NORTH else 2))
	for passway in Map.CROSSINGS:
		for side in [-1,1]:
			var x=passway.x+passway.y*side
			var a=Map.bank_at(Map.NORTH,x)
			var b=Map.bank_at(Map.SOUTH,x)
			var hue="f6edda" if passway.x==-263 else STONE
			for y in [.14,.97]:k.put(x,y,(a+b)*.5,.41,.21,b-a,hue)
			var n=ceili((b-a)*2.)
			for i in n:
				var z=lerpf(a,b,i*1./n)
				if i%26==0:baluster(x,z)
				else:k.put(x,.55,z,.199,.84,.199,hue,"round")
		if passway.x==-263:
			for s in [-1,1]:
				for z in [165,184,202]:
					for j in 16:
						var a=j*PI/16.
						var b=(j+1)*PI/16.
						k.bar(Vector3(-263+2.35*s,1+4*sin(a),z-8*cos(a)),Vector3(-263+2.35*s,1+4*sin(b),z-8*cos(b)),.17,WHITE)
					k.put(-263,5,z,4.93,.14,.16,WHITE)
	for bank in [Map.NORTH,Map.SOUTH]:
		for x in range(-314,315,6):
			var y=Map.bank_at(bank,x)+(-10 if bank==Map.NORTH else 10)
			if abs(x)>21 and abs(x-125)>12:strip(Vector2(x,y),Vector2(x+2.8,y+Map.bank_at(bank,x+2.8)-Map.bank_at(bank,x)),.14,WHITE)
	for x in [-237,-132,-65,54,210,284]:
		var y=Map.bank_at(Map.SOUTH,x)-5.
		k.put(x,.22,y,9.4,.89,2.87,"293749","cap")
		k.put(x,.86,y,6.7,.73,2.32,WHITE)
		k.put(x,1.46,y,3.95,.63,2.05,"477283")
		k.put(x,1.82,y,4.17,.16,2.28,"bf5337")

func viaduct():
	# Open steel girders carry the railway over the quays at the eastern edge.
	for s in [-1,1]:
		var x=312+s*4.1
		for y in [6.9,10.6]:k.put(x,y,156,.38,.42,136,"374a43")
		for j in 34:
			k.put(x,8.75,90+4*j,.23,5.31,.22,"4a5a50","box",.823 if j%2 else -.823)
			k.put(x,8.75,88+4*j,.28,3.76,.28,"273930")
		for z in [134,155,176]:k.put(x,3.4,z,2.4,6.8,3.9,"887764","round")
	k.put(312,6.72,156,8.44,.64,136,"394846")

func landmarks():
	# Tapered 120 m Spire with a lit tip at Henry Street.
	k.put(0,.11,-127,5.3,.22,5.3,"7c807e","round")
	k.put(0,60,-127,3.,120.,3.,"dce3df","needle")
	k.put(0,118.4,-127,.115,3.25,.115,"fbf6db","lamp")
	obstacle(Vector3(0,60,-127),Vector3(3,120,3),"METAL")
	# O'Connell monument on the central island.
	for level in [[0.21,6.,.42],[.67,5.,.52],[1.28,4.15,.73],[2.52,3.36,1.81],[4.16,2.57,1.48],[5.,3.,.32]]:
		k.put(0,level[0],95,level[1],level[2],level[1],"a69682","round")
	k.put(0,6.36,95,1.19,2.73,1.09,"354e46","cap")
	k.put(0,7.91,95,.59,.74,.68,"43554c","orb")
	obstacle(Vector3(0,3.5,95),Vector3(5.,7,5.))
	# The GPO entrance sits over the measured portico footprint.
	k.frame=Transform3D(Basis(Vector3.UP,PI/2),Vector3(-13.59,0,-86))
	k.put(0,7.55,0,27.7,15.1,.64,"c7b79f")
	for x in [-11,-6.6,-2.2,2.2,6.6,11]:
		k.put(x,6.11,.88,1.25,12.22,1.25,"e7d7b7","round")
		for y in [.33,11.78]:k.put(x,y,.88,1.84,.67,1.84,STONE)
	for x in [-8.8,-4.4,0,4.4,8.8]:
		k.put(x,3.06,.38,2.47,6.12,.15,"273d41")
		k.put(x,8.22,.38,2.47,2.85,.15,"4e6269")
	k.put(0,12.95,.75,27,1.77,2.73,STONE)
	k.sign_at(0,12.96,2.14,"G E N E R A L    P O S T    O F F I C E",.74,"40392d")
	for i in range(-25,26):
		var h=4.72-.182*abs(i)
		k.put(i*.51,13.81+h*.5,.81,.52,h,1.85,"c1ad92")
	for s in [-1,1]:k.put(6.8*s,16.,1.06,14.6,.46,2.82,WHITE,"box",0,0,-s*.344)
	k.put(0,21.51,0,.10,7.45,.10,IRON)
	for i in 3:k.put(1.43*i+.76,24.05,0,1.44,2.06,.095,["159759","fffdf2","f88a35"][i])
	k.frame=Transform3D.IDENTITY
	obstacle(Vector3(-13.18,6,-86),Vector3(2.4,12,27.7))

func frontages():
	var names=["LIFFEY BOOKS","THE HARP","BREW & CO.","DUBLIN POST","THE PRINT ROOM","CLADDAGH","DUBLIN  •  GIFTS","THE NORTH STAR","O'NEILL'S","THE QUAYS","FÁILTE","RIVER COFFEE","THE ARCADE","CAMDEN MUSIC","PHARMACY","DUBLIN BAKERY"]
	var i=0
	for side in [-1,1]:
		for z in [-283,-259,-231,-211,-179,-161,-110,-68,-28,1,15,56,75,89,105]:
			var x=10.
			while x<28 and Map.normal(Vector3(x*side,0,z),.1)==Vector3.ZERO:x+=.1
			if x>=28:continue
			k.frame=Transform3D(Basis(Vector3.UP,-PI/2*side),Vector3((x-.32)*side,0,z))
			var color=["11413b","682934","273746","19352f","4d2839"][i%5]
			k.put(0,3.6,0,9.28,1.09,.48,color)
			k.put(0,4.18,0,9.42,.15,.66,STONE)
			k.put(0,3.04,0,9.42,.115,.61,GOLD)
			k.sign_at(0,3.6,.255,names[i%names.size()],.56,"ffdc8b")
			for j in [-1,1]:k.put(j*4.43,1.5,0,.34,3.,.45,color)
			if i%3!=0:
				for j in range(-8,9):
					k.put(.48*j,2.84,.64,.48,.104,1.27,WHITE if j%2 else color,"box",.28)
					k.put(.48*j,2.55,1.23,.48,.28,.085,WHITE if j%2 else color)
			if i%4==1:
				k.bar(Vector3(3,4.65,0),Vector3(3,6.1,2.81),.052,IRON)
				for j in 3:k.put(3,4.97+.29*j,1.35+j*.56,.055,1.23,.56,["1c864d","fff9db","ed7d31"][j])
			for j in [-1,1]:
				k.put(j*3.1,.32,.71,.72,.64,.72,"674530","cap",PI)
				k.put(j*3.1,.94,.71,.87,.89,.87,"4f712d","orb")
			i+=1
	k.frame=Transform3D.IDENTITY
	for s in [-1,1]:
		for pos in [[-128,"HENRY ST"],[35,"ABBEY ST"],[115,"O'CONNELL BRIDGE"]]:
			var x=s*12.2
			k.put(x,1.89,pos[0],.09,3.78,.09,IRON)
			k.put(x,3.64,pos[0],3.55,.69,.108,"214473")
			k.sign_at(x,3.66,pos[0]+.064,pos[1],.253,"fff9e2")
			k.sign_at(x,3.66,pos[0]-.064,pos[1],.253,"fff9e2",PI)

func stall():
	k.frame=Transform3D(Basis(Vector3.UP,PI/2),Vector3(Map.STALL.x,0,Map.STALL.y))
	k.put(0,.65,0,3.8,1.3,1.46,"1a584f")
	k.put(0,1.34,0,4,.1,1.68,STONE)
	for s in [-1,1]:k.put(1.8*s,1.64,0,.1,3.28,.1,IRON)
	for i in range(-5,6):k.put(.38*i,2.89,0,.38,.15,2.04,"215d50" if i%2 else WHITE,"box",.11)
	k.put(0,3.28,0,4.3,.76,.25,"113328")
	k.sign_at(0,3.29,.135,"LIFFEY  •  CHAI",.44,"ffda86")
	for i in 5:k.put(i*.44-.87,1.53,.3,.15,.25,.15,WHITE,"cap",PI)
	obstacle(Vector3(Map.STALL.x,.74,Map.STALL.y),Vector3(1.55,1.48,4.),"WOOD_SOLID")
	k.frame=Transform3D.IDENTITY

