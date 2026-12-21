extends "res://tailor.gd"

# Smooth sections from elbow through the wrist and the metacarpals.
func arm(s,short=false):
	var rows=[[-.344,.018,.034,0,-s*.005],[-.332,.024,.041,0,-s*.003],
		[-.315,.025,.043],[-.293,.026,.041],[-.271,.027,.036],
		[-.25,.027,.031],[-.228,.028,.033],[-.185,.037,.043],
		[-.128,.046,.053],[-.086,.055,.058,.002],[-.06,.056,.059,.004],
		[-.025,.051,.054,.007],[.036,.046,.051]]
	shape("88553d",rows.slice(5) if short else rows,Vector3.ZERO,Vector3.ZERO,.93,false,24)

func hand(s):
	for j in 4:
		var z=-.031+j*.0205
		var length=[.072,.081,.076,.059][j]
		var r=[.0103,.0105,.0098,.0086][j]
		var rings=[]
		for row in [[1,.25,-.031],[.96,.67,-.029],[.87,.82,-.026],[.73,.83,-.021],[.60,.91,-.016],[.51,.97,-.013],[.38,.91,-.01],[.12,1.08,-.005],[0,1.14,-.004]]:
			rings.append([-.327-row[0]*length,r*row[1],r*row[1],z*(1+.12*row[0]),row[2]*s])
		shape("89563e",rings)
		oval("a77359",-s*.018,-.327-length*.86,z*1.1,.0016,.006,.005,Vector3(0,0,-s*.5))
	shape("8e5b42",[[-.357,.005,.006,-.061,-s*.023],[-.352,.011,.011,-.061,-s*.021],
		[-.333,.012,.013,-.058,-s*.018],[-.312,.015,.018,-.047,-s*.015],
		[-.297,.017,.019,-.037,-s*.01],[-.272,.009,.012,-.025,-s*.008]])

# In grip space +Y follows the bat, +Z points towards the wrist.
# Handle radius measured from the bundled bat is 21-22 mm.
func wrapped():
	oval("89563e",.015,0,.061,.029,.034,.032)
	oval("89563e",.024,0,.03,.02,.041,.035,Vector3(0,.32,0))
	oval("88553d",.032,0,.006,.013,.041,.025)
	for j in 4:
		var y=.0315-j*.021
		var r=.0112-j*.00035
		var path=[]
		for k in 15:
			var a=lerpf(-.26,3.36-.12*j,k/14.0)
			var radius=.032-.0006*j
			var p=Vector3(cos(a)*radius,y-.002*sin(a),-sin(a)*radius)
			path.append(p)
		curl(path,r)
	curl([Vector3(.009,.019,.046),Vector3(-.009,.028,.035),Vector3(-.024,.032,.024),Vector3(-.034,.032,.009),Vector3(-.041,.025,-.005),Vector3(-.04,.015,-.018),Vector3(-.032,.007,-.029)],.013)
	oval("ae7b60",-.042,.011,-.027,.002,.007,.008,Vector3(0,-.56,.25))

func curl(path,r):
	var n=10
	var base=count
	for i in path.size():
		var tangent=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var side=tangent.cross(Vector3.UP).normalized()
		var up=side.cross(tangent)
		var radius=r*lerpf(1.04,.87,float(i)/(path.size()-1))
		for j in n:
			var angle=TAU*j/n
			st.set_color(Color("8c5840"))
			st.set_uv(Vector2(.5,.5))
			st.add_vertex(path[i]+radius*(up*cos(angle)+side*sin(angle)))
			if i:
				var a=base+(i-1)*n+j
				var b=base+(i-1)*n+(j+1)%n
				index3(a,a+n,b)
				index3(b,a+n,b+n)
			count+=1
	var tip=path.back()
	oval("8c5840",tip.x,tip.y,tip.z,r*.87,r*.87,r*.87)
