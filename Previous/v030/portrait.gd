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
	var nose=10*bump(x,y-105,13,30)+14*bump(x,y-87,14,11)+10*bump(u-13,y-81,9,8)
	return cheek+brow+ nose-socket+7*bump(x,y-51,33,16)-2.6*bump(x,y-43,26,2)+3*bump(x,y-38,19,4)+3*bump(x,y-12,23,10)

func surface(x,y):
	var r=section(y)
	var f=pow(maxf(0,1.0-pow(absf(x)/r.x,2.55)),1.0/2.55)
	return r.z-r.y*f-relief(x,y)*smoothstep(0.0,0.65,f)

# Bake the front and side reference into the shared mesh just once.
var source=preload("res://wardrobe.jpg").get_image()
func sample_at(x,y):
	var i=floori(x)
	var j=floori(y)
	var a=source.get_pixel(i,j).lerp(source.get_pixel(i+1,j),x-i)
	var b=source.get_pixel(i,j+1).lerp(source.get_pixel(i+1,j+1),x-i)
	return a.lerp(b,y-j)

func skin(x,y,z,f):
	var u=absf(x)
	var py=clampf(163.6-y*.36,89,161)
	var cheek=sample_at(177.8-x*.305,py)
	cheek=cheek.lerp(Color("87553e"),bump(u-37,y-116,21,6)*.85)
	var side=sample_at(clampf(487.5-z*.315,465,508),clampf(py,91,154))
	var c=side.lerp(cheek,smoothstep(.19,.62,f))
	c=c.lerp(Color("ac7250"),.32*bump(u-40,y-91,17,15))
	c=c.lerp(Color("975f44"),.48*smoothstep(55,72,u)*smoothstep(101,118,py)*(1-smoothstep(145,158,py)))
	if y<55 and f<.35:c=c.lerp(Color("754e39"),smoothstep(0,28,55-y)*(1-smoothstep(.05,.35,f)))
	var beard=1-smoothstep(42,82,y-.005*u*u)
	var grain=fposmod(sin(x*12.9898+y*78.233)*43758.54,1.0)-.5
	var shade=.765+grain*(.035+.15*beard)
	return Color(c.r*shade,c.g*shade,c.b*shade).lerp(Color("875b43"),.15)

func sculpt():
	var n=192
	for j in 181:
		var y=lerpf(-4,255,j/180.0)
		var r=section(y)
		for i in n:
			var a=i*TAU/n
			a-=0.66*sin(a)
			var x=r.x*signf(sin(a))*pow(absf(sin(a)),2.0/2.55)
			var z=surface(x,y) if cos(a)>0 else r.z+r.y*absf(cos(a))
			if cos(a)<0:
				z-=34*(1-smoothstep(25,84,y))*absf(cos(a))
				x*=1-0.22*(1-smoothstep(30,87,y))*absf(cos(a))
			vertex(Vector3(x,y,z),skin(x,y,z,cos(a)))
			if j:
				var l=(j-1)*n+i
				var b=(j-1)*n+(i+1)%n
				quad(l,b,l+n,b+n)
	for i in range(1,n-1):index3(0,i+1,i)
	for s in [-1,1]:
		oval("81503b",s*89,102,1,16,32,19,Vector3(-0.21,0,0),20)
		oval("8d4634",s*99,104,-4,6.8,19,12,Vector3(-0.25,0,0))
		oval("915e44",s*101,101,-11,5,10,6)
		oval("492c24",s*10,77,-114,3.4,1.3,2.3,Vector3(.14,0,s*.22))
		for i in 22:
			var x=16+i*2
			var y=130+4*sin(i*.13)
			lock([[s*x,y,surface(x,y)-.7,.2],[s*(x+3),y+3,surface(x+3,y+3)-.8,.64],[s*(x+7),y+4,surface(x+7,y+4)-.5,.1]],"362620",Vector3.FORWARD,.6,2,5)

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
			var x=36+u*17
			var arc=pow(maxf(0,1-u*u),0.78)
			var mid=1.2*u
			for j in 31:
				var h=j/30.0
				var y=mid+lerpf(-4.1,5.1,h)*arc
				var z=surface(x,116+y)-1.55-arc*(4.6+3.0*sin(PI*h))
				var d=Vector2(x-37,y-1.1).length()
				var c=Color("73655c").lerp(Color("673e2d"),absf(u)*0.58)
				if d<7.4:c=Color("2c1e23")
				if d<6.2:c=Color("432d20").lerp(Color("804e30"),clampf(-y/7.0,0,1))
				if d<4.7:c=Color("17121d")
				if h>0.69:c=c.darkened(0.25)
				if j>=28 or j==0:c=Color("3a2023" if j>0 else "84402d")
				if Vector2((x-37)*s+2.8,y-3.8).length()<.84:c=Color("cec4b0")
				vertex(Vector3(x*s,y,z),c)
				if i and j:
					var a=base+(i-1)*31+j-1
					quad(a,a+31,a+1,a+32,s<0)
		for band in [-1,1]:
			var path=[]
			for i in 11:
				var u=i/5.0-1
				var x=36+u*17
				var arc=pow(maxf(0,1-u*u),0.78)
				var y=1.6*u+(5.6 if band>0 else -4.5)*arc
				path.append([s*x,y,surface(x,116+y)-1.45-4.5*arc,0.4+1.55*arc])
			lock(path,"432723" if band>0 else "85503a",Vector3.FORWARD,0.7)

func comb():
	# Short tapered sides meet a widow's peak in front and a low rounded nape.
	var n=192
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
			var wave=a*19+t*6+1.3*sin(a*4-t*9)
			var volume=1.027+sin(t*PI)*(.108+.018*cos(wave)+.014*cos(wave*2.14))
			var rear=sample_at(800+x*.304,clampf(162-y*.35,79,143))
			var side=sample_at(487-z*.28,clampf(160-y*.345,81,111))
			var c=side.lerp(rear,smoothstep(.23,.86,-f))
			if f>.48:c=sample_at(177-x*.29,clampf(160-y*.35,81,92))
			c=c.lerp(Color("1b1614"),.34)
			if c.v>.34:c=Color("251f1a")
			c=c.darkened(.12+.16*sin(wave*3.2))
			var fringe=smoothstep(.27,.86,f)
			var puff=sin(t*PI)*fringe*(1+.31*sin(a*4))
			var vx=x*volume-7*puff
			var vy=y+7*t+13*puff
			var vz=z*volume-16*puff
			var flow=vy+11*sin(.043*vx+vy*.022)+4*sin(vx*.058+vy*.063)
			var strand=sin(flow*1.68)*.52+sin(flow*2.79)*.29+sin(flow*.75)*.19
			var highlight=sample_at(clampf(177-vx*.26,151,202),clampf(91-t*13+3*sin(a*5),79,92))
			if highlight.v>.35:highlight=Color("211b17")
			c=c.lerp(highlight,fringe*.8).darkened(.09+strand*.24)
			vertex(Vector3(vx,vy,vz-fringe*strand*.83),c)
			if j:
				var l=(j-1)*n+i
				var b=(j-1)*n+(i+1)%n
				quad(l,b,l+n,b+n)
	var rng=RandomNumberGenerator.new()
	rng.seed=514
	var palette=["171311","241c18","171516","30231c","201a17"]
	for s in [-1,1]:
		for i in 9:
			var h=i*2.3
			lock([[s*83,98+h,-43+h,.2],[s*87,125,-42+h,4],[s*91,151,-37+h,5],[s*86,182,-43+h,1]],palette[i%5],Vector3.RIGHT*s,.6,3,6,.04)
		for i in 25:
			var h=rng.randf_range(-9,57)
			var q=rng.randf_range(-7,5)
			var w=rng.randf_range(.2,1.35)
			lock([[s*79,157+h,-55,.1],[s*92,163+h-q,-40,w],[s*(98+q),149+h,-10,w],[s*(97+q),143+h+q,32,w],[s*81,123+h,65,w*.6],[s*44,112+h,94,.1]],palette[i%5],Vector3.RIGHT*s,.61,4,7,.03)
	for i in 80:
		var x=rng.randf_range(-78,78)
		var u=absf(x)
		var q=rng.randf_range(-13,13)
		var z=121-.006*u*u
		var w=rng.randf_range(1.3,5.2)
		lock([[x*.48+15,257-u*.24,0,.1],[x*.7+9,243-u*.3,70,w],[x*.94+q,215-u*.24,z-11,w],[x-4,175+q,z,w],[x*.94+q,135+q,z-3,w],[x*.88-6,92+u*.3,z-13,w*.6],[x*.83+q,52+u*.55+q,z-34,.1]],palette[i%5],Vector3.BACK,.8,3,7,.037)
	lock([[-69,207,-83,1],[-54,219,-109,3],[-26,204,-119,3],[-14,185,-117,1.4],[-9,172,-109,.1]],palette[0],Vector3.FORWARD,.7,4,7,.05)
