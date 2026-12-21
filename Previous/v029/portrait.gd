extends "res://tailor.gd"
# Local measurements in millimetres. +Y is up, the face looks down -Z.
const PROFILE=[
	[-4,21,29,-58],[1,36,53,-46],[10,49,71,-32],[23,62,80,-20],
	[37,74,85,-16],[57,80,91,-11],[80,85,98,-5],[97,89,102,-3],
	[114,88,105,-1],[128,87,105,0],[143,89,107,0],[162,92,108,1],
	[186,92,108,3],[205,87,102,4],[223,77,90,4],[240,56,68,3],[252,26,37,3],[255,1,1,3]]
static var skin_mesh:ArrayMesh
static var eye_mesh:ArrayMesh
static var hair_mesh:ArrayMesh

static func mount(parent):
	if skin_mesh==null:
		var face=new()
		face.sculpt()
		skin_mesh=face.bake()
		var lids=new()
		lids.eyes()
		eye_mesh=lids.bake()
		var hair=new()
		hair.comb()
		hair_mesh=hair.bake()
	var pivot
	for mesh in [skin_mesh,hair_mesh,eye_mesh]:
		var obj=MeshInstance3D.new()
		parent.add_child(obj)
		obj.mesh=mesh
		obj.scale=Vector3.ONE*0.001
		if mesh==eye_mesh:
			obj.position.y=0.116
			pivot=obj
	return pivot

func bake():
	st.generate_normals()
	return st.commit()

func vertex(p,c):
	st.set_color(c)
	st.set_uv(Vector2(0.5,0.5))
	st.add_vertex(p)
	count+=1

func quad(a,b,c,d,flip=false):
	if flip:
		index3(a,c,b)
		index3(b,c,d)
	else:
		index3(a,b,c)
		index3(b,d,c)

func section(y):
	for i in range(1,PROFILE.size()):
		var r=PROFILE[i]
		if r[0]>=y:
			var l=PROFILE[i-1]
			var t=inverse_lerp(l[0],r[0],y)
			return Vector3(l[1],l[2],l[3]).lerp(Vector3(r[1],r[2],r[3]),t)
	return Vector3(1,1,3)

func bump(x,y,w,h):
	return exp(-x*x/(w*w)-y*y/(h*h))

func relief(x,y):
	var u=absf(x)
	var cheek=5*bump(u-50,y-94,26,15)
	var socket=6*bump(u-38,y-118,23,13)
	var brow=5*bump(u-37,y-139,32,11)
	var nose=15*bump(x,y-105,12,30)+17*bump(x,y-87,14,11)+10*bump(u-13,y-81,9,8)
	return cheek+brow+ nose-socket+4*bump(x,y-53,33,16)+3*bump(x,y-12,23,10)

func surface(x,y):
	var r=section(y)
	var f=pow(maxf(0,1.0-pow(absf(x)/r.x,2.55)),1.0/2.55)
	return r.z-r.y*f-relief(x,y)*smoothstep(0.0,0.65,f)

func skin(x,y,front):
	var u=absf(x)
	var c=Color("945f47").lerp(Color("b17a59"),front*0.81)
	c=c.lerp(Color("994e38"),0.4*bump(u-55,y-89,26,16))
	c=c.lerp(Color("884233"),0.6*bump(u-37,y-118,30,15))
	c=c.lerp(Color("a25338"),0.27*bump(u-13,y-78,12,6))
	var edge=26+0.38*u+0.0086*u*u+5*sin(u*0.085)
	var beard=smoothstep(-4,7,edge-y)
	beard*=1.0-smoothstep(32,42,y)*(1.0-smoothstep(26,44,u))
	beard=maxf(beard,0.88*bump(x,y-32,15,7))
	var grain=sin(41*x+17*y)*cos(13*y)
	return c.lerp(Color("382329"),beard*(0.48+0.22*(1.0-smoothstep(12,54,y))+grain*0.038))

func sculpt():
	var n=128
	for j in 131:
		var y=lerpf(-4,255,j/130.0)
		var r=section(y)
		for i in n:
			var a=i*TAU/n
			a-=0.66*sin(a)
			var x=r.x*signf(sin(a))*pow(absf(sin(a)),2.0/2.55)
			var z=surface(x,y) if cos(a)>0 else r.z+r.y*absf(cos(a))
			if cos(a)<0:
				z-=34*(1-smoothstep(25,84,y))*absf(cos(a))
				x*=1-0.22*(1-smoothstep(30,87,y))*absf(cos(a))
			vertex(Vector3(x,y,z),skin(x,y,maxf(0,cos(a))))
			if j:
				var l=(j-1)*n+i
				var b=(j-1)*n+(i+1)%n
				quad(l,b,l+n,b+n)
	for i in range(1,n-1):index3(0,i+1,i)
	for s in [-1,1]:
		oval("99634b",s*89,102,1,16,32,19,Vector3(-0.21,0,0),20)
		oval("8d4634",s*99,104,-4,6.8,19,12,Vector3(-0.25,0,0))
		oval("b88060",s*101,101,-11,5,10,6)
		oval("a0694d",s*15,81,-105.7,6.8,5.9,6.2)
		oval("572d28",s*11,77.5,-114.8,3.4,1.35,2.1,Vector3(0.11,0,s*0.23))
		# Shaped eyebrows and brushed moustache.
		facial_arc(s,[[12,133,1],[20,136,5.1],[44,142,5.3],[58,141,3.2],[71,135,0.25]],"2b1e22",2.9)
		facial_arc(s,[[0,64,1.3],[8,65,3.7],[19,63,4.9],[29,58,4.0],[34,51,2.1],[37,41,0.2]],"422a26",2.9)
		for t in 6:
			var x=6+t*4
			facial_arc(s,[[x,68-t*0.81,0.3],[x+5,65-t*0.99,0.8],[x+8,62-t*1.22,0.12]],"644033",4.8)
	# Upper and lower lip contours, with a recessed centre line.
	for band in [-1,1]:
		var base=count
		for i in 37:
			var x=(i-18)*1.78
			var t=absf(x)/32.1
			var fade=1-t*t
			var mid=49.5+0.9*t-0.54*cos(t*PI*2)
			for j in 5:
				var h=j*0.25
				var y=mid+band*h*fade*(6.1 if band<0 else 4.4+1.9*sin(PI*t*2))
				var z=surface(x,y)-1.1-fade*(1.3+sin(h*PI)*1.84)
				var col=Color("49252a").lerp(Color("b05b49" if band<0 else "914137"),minf(1,h*3))
				vertex(Vector3(x,y,z),col)
				if i and j:
					var a=base+(i-1)*5+j-1
					quad(a,a+5,a+1,a+6,band<0)

func facial_arc(s,points,col,out):
	var path=[]
	for p in points:path.append([s*p[0],p[1],surface(s*p[0],p[1])-out,p[2]])
	lock(path,col,Vector3.FORWARD,0.7,3,8)

# Parallel sections along a Catmull-Rom curve, with independently tapered tips.
func lock(path,col,normal,depth,steps=4,sides=12,shine=0.0):
	var base=count
	var pts=[]
	for p in path:pts.append(Vector3(p[0],p[1],p[2]))
	var total=(pts.size()-1)*steps
	for j in total+1:
		var k=mini(j/steps,pts.size()-2)
		var t=float(j-k*steps)/steps
		var p=pts[k]
		var q=pts[k+1]
		var before=pts[maxi(0,k-1)]
		var after=pts[mini(k+2,pts.size()-1)]
		var center=p.cubic_interpolate(q,before,after,t)
		var tangent=(p.cubic_interpolate(q,before,after,t+0.002)-p.cubic_interpolate(q,before,after,t-0.002)).normalized()
		var cross_axis=tangent.cross(normal).normalized()
		var up=cross_axis.cross(tangent)
		var radius=lerpf(path[k][3],path[k+1][3],t)
		for i in sides:
			var a=i*TAU/sides
			var v=center+radius*(cross_axis*sin(a)+up*cos(a)*depth)
			var lobe=maxf(0,cos(a+0.35))*sin(PI*j/total)
			var color=Color(col).lightened(shine*lobe*(0.72+0.28*cos(a*6)))
			vertex(v,color)
			if j:
				var l=base+(j-1)*sides+i
				var b=base+(j-1)*sides+(i+1)%sides
				quad(l,b,l+sides,b+sides,true)

func eyes():
	for s in [-1,1]:
		# Almond-shaped ocular patch. Colour is sampled on a local grid to clip
		# the iris against both eyelids even when viewed in profile.
		var base=count
		for i in 57:
			var u=i/28.0-1
			var x=38+u*22
			var arc=pow(maxf(0,1-u*u),0.78)
			var mid=1.45*u
			for j in 31:
				var h=j/30.0
				var y=mid+lerpf(-5.8,7.0,h)*arc
				var z=surface(x,116+y)-1.55-arc*(4.6+3.0*sin(PI*h))
				var d=Vector2(x-37,y-1.1).length()
				var c=Color("fbe7ce").lerp(Color("a56c56"),absf(u)*0.58)
				if d<8.1:c=Color("2c1e23")
				if d<6.9:c=Color("67381f").lerp(Color("bd7437"),clampf(-y/7.0,0,1))
				if d<4.7:c=Color("17121d")
				if h>0.84:c=c.darkened(0.25)
				if j>=28 or j==0:c=Color("3a2023" if j>0 else "84402d")
				if Vector2((x-37)*s+2.8,y-3.8).length()<1.7:c=Color("fffde9")
				vertex(Vector3(x*s,y,z),c)
				if i and j:
					var a=base+(i-1)*31+j-1
					quad(a,a+31,a+1,a+32,s<0)
		for band in [-1,1]:
			var path=[]
			for i in 11:
				var u=i/5.0-1
				var x=38+u*22
				var arc=pow(maxf(0,1-u*u),0.78)
				var y=1.6*u+(7.6 if band>0 else -6.6)*arc
				path.append([s*x,y,surface(x,116+y)-1.45-4.5*arc,0.4+1.55*arc])
			lock(path,"8c4633" if band>0 else "ce7b53",Vector3.FORWARD,0.7)

func comb():
	# Short tapered sides meet a widow's peak in front and a low rounded nape.
	var n=128
	for j in 25:
		var t=j/24.0
		for i in n:
			var a=TAU*i/n
			var f=cos(a)
			var bottom=50+84*smoothstep(-0.95,0.05,f)+48*smoothstep(0.04,0.63,f)
			bottom+=9*sin(a*4+0.8)*maxf(f,0)+2*sin(17*a)
			var y=lerpf(bottom,255,t)
			var r=section(y)
			var x=r.x*signf(sin(a))*pow(absf(sin(a)),2.0/2.55)
			var z=surface(x,y) if f>0 else r.z+r.y*absf(f)
			var volume=1.014+0.07*smoothstep(0,0.65,t)+0.004*cos(a*27+t*10)
			var c=Color("48302c").lerp(Color("1e1921"),smoothstep(0,0.34,t))
			vertex(Vector3(x*volume,y+7*t,z*volume),c)
			if j:
				var l=(j-1)*n+i
				var b=(j-1)*n+(i+1)%n
				quad(l,b,l+n,b+n)
	for s in [-1,1]:
		lock([[s*84,107,-42,1],[s*86,131,-40,11],[s*89,158,-33,17],[s*83,190,-36,14],[s*75,212,-26,2]],"261c21",Vector3.RIGHT*s,0.55)
		for i in 7:
			var h=i*6.2
			lock([[s*(80-i*1.7),153+h,-51+i*0.5,0.5],[s*90,162+h,-38,6],[s*(96-i*0.57),158+h,-7,9],[s*94,147+h,29+i,8],[s*78,132+h,66,6],[s*46,115+h,96,0.3]],"241c23",Vector3.RIGHT*s,0.61,4,12,0.058)
		# Temple wisps and ear-side fade.
		for i in 4:
			lock([[s*85,113+i*4,-47+i*4,0.2],[s*88,139,-43+i*4,3.5],[s*93,160,-34+i*5,4],[s*94,172,-10,0.4]],"362426",Vector3.RIGHT*s,0.74)
	# Broad crown, swept fringe, and finer ridges travelling along each wave.
	for i in 8:
		var z=42-i*15
		var y=sin(i*PI/8)*9
		lock([[83,171,z-7,1],[81,207,z,21],[52,242,z-5,28],[13,254+y,z-9,34],[-27,252+y,z-2,31],[-65,229,z+9,26],[-88,192,z+20,2]],"191619",Vector3.UP,0.79,4,16,0.046)
	for i in 10:
		var t=i/9.0
		var y=t*57
		var path=[[69,180+0.52*y,-78+t*11,1],[52,193+y*0.73,-103+t*19,12],[17,203+y,-116+t*29,13],[-22,216+y,-116+t*34,13],[-57,225+0.65*y,-102+t*34,14],[-83,211+0.46*y,-68+t*27,9],[-95,188+y*0.41,-34+t*16,0.8]]
		lock(path,["191516","221b18","211b23"][i%3],Vector3.FORWARD,0.85,5,16,0.077)
		var ridge=[]
		for p in path:ridge.append([p[0],p[1]-1,p[2]-p[3]*0.86,p[3]*0.056])
		lock(ridge,"392729",Vector3.FORWARD,0.65,5,8,0.048)
	for i in 4:
		lock([[61,200+i*5,-91,1],[75,209+i*4,-85,11],[86,201+i*4,-66,12],[94,173+i*4,-47,6],[94,157+i*5,-31,0.3]],"251b21",Vector3.FORWARD,0.89,5,12,0.09)
	# Directional flow from temples into the crown and nape.
	for s in [-1,1]:
		for i in 6:
			var h=8*i
			var strand=[[s*(67-i),183+h*0.68,-81+i*2,0.4],[s*84,192+h*0.76,-51,8],[s*(96-i*1.8),186+h,-7+i*2,12],[s*(95-i),170+h,37,13],[s*(73-i),150+h,81,9],[s*39,122+h,108,0.2]]
			lock(strand,"191619",Vector3.RIGHT*s,0.8,5,12,0.05)
	for i in range(-6,7):
		var x=i*12
		var u=absf(x)
		lock([[x*0.52+17,265-u*0.2,21,1],[x*0.76+12,250-u*0.27,76-u*0.21,20],[x*0.96+4,220-u*0.23,105-0.004*u*u,19],[x-4,182-u*0.1,118-0.005*u*u,16],[x*0.93-6,153+u*0.04,116-0.005*u*u,12],[x*0.9-7,119+u*0.17+6*sin(i),105-0.004*u*u,5],[x*0.85-7,92+u*0.34,92-0.004*u*u,0.3]],"191619",Vector3.BACK,0.66,5,12,0.052)
	# A loose pair of curls breaks the edge of the hairline.
	lock([[-78,214,-79,1],[-48,222,-110,8],[-19,206,-117,6],[3,191,-121,4],[19,188,-115,0.1]],"241a21",Vector3.FORWARD,0.95,6,12,0.068)
	lock([[-57,219,-92,1],[-65,211,-96,6],[-67,193,-93,4],[-61,177,-93,0.15]],"292027",Vector3.FORWARD,0.8)


