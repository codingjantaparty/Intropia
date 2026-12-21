extends "res://tailor.gd"
# Local measurements in millimetres. +Y is up, the face looks down -Z.
const PROFILE=[
	[-4,18,25,-69],[0,32,44,-58],[7,44,58,-48],[14,54,68,-40],
	[23,63,75,-30],[31,69,81,-22],[43,74,87,-16],[57,78,92,-10],
	[77,83,98,-5],[94,88,102,-3],[112,86,103,-1],[125,86,104,0],
	[139,88,107,-1],[151,89,108,0],[168,90,108,3],
	[186,92,108,3],[205,87,102,4],[223,77,90,4],[240,56,68,3],[252,26,37,3],[255,1,1,3]]
static var complexion:StandardMaterial3D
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
		if mesh==skin_mesh:obj.material_override=skin_material()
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
			var prev=PROFILE[maxi(i-2,0)]
			var next=PROFILE[mini(i+1,PROFILE.size()-1)]
			var p=Vector3(l[1],l[2],l[3])
			var q=Vector3(r[1],r[2],r[3])
			return p.cubic_interpolate(q,Vector3(prev[1],prev[2],prev[3]),Vector3(next[1],next[2],next[3]),t)
	return Vector3(1,1,3)

func bump(x:float,y:float,w:float,h:float):
	return exp(-x*x/(w*w)-y*y/(h*h))

func relief(x,y):
	var u=absf(x)
	var cheek=3.4*bump(u-51,y-94,25,15)-2.2*bump(u-58,y-62,18,18)
	var socket=5.6*bump(u-36,y-116,23,12)
	var brow=5.4*bump(u-36,y-135,31,10)
	var bridge=11*bump(x,y-103,11,26)+4*bump(x,y-117,10,18)
	var nose=bridge+14*bump(x,y-86,12,11)+7*bump(u-13,y-81,8,7)
	var line=44-.003*u*u
	var lips=3.5*bump(x,y-line-4,23,4.6)+3.7*bump(x,y-line+5,20,5.1)
	var mouth=5*bump(x,y-52,33,17)+lips-1.7*bump(x,y-line,26,1.6)
	return cheek+brow+nose-socket+mouth+2*bump(x,y-14,26,9)

func surface(x,y):
	var r=section(y)
	var f=pow(maxf(0,1.0-pow(absf(x)/r.x,2.55)),1.0/2.55)
	return r.z-r.y*f-relief(x,y)*smoothstep(0.0,0.65,f)

# Only hair uses the reference. Skin is shaded under the same lights as the body.
var source:Image
func sample_at(x,y):
	var i=floori(x)
	var j=floori(y)
	var a=source.get_pixel(i,j).lerp(source.get_pixel(i+1,j),x-i)
	var b=source.get_pixel(i,j+1).lerp(source.get_pixel(i+1,j+1),x-i)
	return a.lerp(b,y-j)

const BASE=Color("89563e")
func skin(x,y,z,f):
	var u=absf(x)
	var front=smoothstep(.08,.64,f)
	var c=BASE.lerp(Color("995943"),.37*bump(u-53,y-89,24,17)*front)
	var grain=fposmod(sin(x*12.9898+y*78.233)*43758.54,1.0)-.5
	var jaw=1-smoothstep(23,55,y-.0075*u*u)
	var beard=jaw*(1-.8*bump(x,y-44,31,15))
	var moustache=.96*bump(u-12,y-61+.01*u*u,18,7)+.72*bump(u-28,y-49,8,12)
	beard=maxf(beard,moustache*front)
	c=c.lerp(Color("382926"),clampf((.51+grain*.19)*beard,0,.72)*smoothstep(-.52,.12,f))
	c=c.lerp(Color("663729"),front*.56*bump(u-36,y-118,24,12))
	var brow=132+5*sin((u-14)*.061)
	c=c.lerp(Color("2b1e1a"),front*.94*bump(u-36,y-brow,24,4.7))
	var line=44-.003*u*u
	var lips=(1-smoothstep(20,30,u))*front
	c=c.lerp(Color("884234"),lips*bump(x,y-line,44,7.6))
	c=c.lerp(Color("45221c"),lips*bump(x,y-line,36,1.7))
	c=c.lerp(Color("553028"),front*.77*bump(u-10,y-77,5,2.2))
	return c.darkened(grain*.027+.08*(1-smoothstep(0,16,y)))

static func neck(parent):
	var m=new()
	# Height, half-width, front and back, contact shading below the chin.
	var rows=[
		[.402,.003,-.138,-.114,.16],[.414,.021,-.135,-.096,.11],
		[.427,.034,-.132,-.083,.06],[.44,.048,-.128,-.068,.03],
		[.463,.062,-.115,-.005,.035],[.483,.068,-.1,.046,.025],
		[.502,.071,-.085,.072,.045],[.515,.067,-.078,.072,.09],
		[.526,.064,-.073,.07,.17],[.54,.062,-.072,.07,.24],
		[.557,.062,-.073,.071,.24],[.575,.064,-.076,.07,.16],
		[.608,.068,-.08,.065,.07]]
	const N=48
	for j in rows.size():
		var r=rows[j]
		for i in N:
			var a=TAU*i/N
			var front=cos(a)
			var t=lerpf(pow((1-front)*.5,1.75),(1-front)*.5,smoothstep(.44,.514,r[0]))
			var z=lerpf(r[2],r[3],t)
			var x=r[1]*sin(a)
			var tendon=m.bump(absf(x)-(.021+.32*(r[0]-.45)),r[0]-.503,.009,.054)
			z-=.003*tendon*maxf(front,0)
			var ao=r[4]*(.48+.52*maxf(front,0))
			m.vertex(Vector3(x,r[0],z),BASE.darkened(ao))
			if j:
				var l=(j-1)*N+i
				var b=(j-1)*N+(i+1)%N
				m.quad(l,b,l+N,b+N)
	var neck_mesh=m.attach(parent)
	neck_mesh.material_override=skin_material()

# Keep the same diffuse response across the moving jaw and stationary neck.
static func skin_material():
	if complexion==null:
		complexion=material.duplicate()
		complexion.diffuse_mode=BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		complexion.metallic_specular=.17
		complexion.roughness=.78
	return complexion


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
		oval("69392c",s*99,104,-4,6.8,20,12,Vector3(-0.25,0,0))
		oval("905941",s*103,101,-11,4,9,5)
		lock([[s*100,86,3,1],[s*103,104,13,3],[s*100,123,10,3],[s*98,128,-3,3],[s*101,116,-12,1]],"905941",Vector3.RIGHT*s,.8)
		for i in 22:
			var x=16+i*2
			var y=130+5*sin(i*.13)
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
				var z=surface(x,116+y)-.75-arc*(2.7+1.8*sin(PI*h))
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
				path.append([s*x,y,surface(x,116+y)-.7-2.8*arc,0.4+1.55*arc])
			lock(path,"432723" if band>0 else "85503a",Vector3.FORWARD,0.7)

func comb():
	source=preload("res://wardrobe.jpg").get_image()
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
