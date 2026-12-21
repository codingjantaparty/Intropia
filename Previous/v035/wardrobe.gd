extends "res://tailor.gd"
# Each horizontal section gives local y, radii, centre x/z and a strip of
# the supplied turnaround (image row, centre, half span) for each side.
static var fabric:StandardMaterial3D

func _init():
	super()
	if fabric==null:
		fabric=StandardMaterial3D.new()
		fabric.albedo_texture=preload("res://wardrobe.jpg")
		fabric.vertex_color_use_as_albedo=true
		fabric.roughness=0.91
		fabric.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.set_material(fabric)

func panel(rows,power=1.0,tint=Color.WHITE,profile=false,shirt_front=false):
	const N=20
	for side in [-1,1]:
		var start=count
		var spans=[Vector2i(0,4),Vector2i(4,16),Vector2i(16,N)] if profile else [Vector2i(0,N)]
		for span in spans:
			var stride=span.y-span.x+1
			var base=count
			for row in rows:
				var k=8 if side==1 and row.size()>8 else 5
				for i in range(span.x,span.y+1):
					var a=PI*(float(i)/N-0.5)
					var u=signf(sin(a))*pow(absf(sin(a)),power)
					var v=pow(maxf(0,cos(a)),power)
					var fold=0.0
					if profile or row[5] in [275,279,282,297,301,310,320,329]:
						fold=sin(row[0]*91+u*3+side)*.0027+sin(u*8-row[0]*53)*.0015
					var shade=0.82+0.18*v+fold*13
					st.set_color(tint*Color(shade,shade,shade))
					var uv=Vector2(row[k+1]+u*row[k+2],row[k])
					# The reference contains skin inside the open shirt. Use check
					# fabric across the upper panel behind the physical collar.
					if shirt_front and side<0 and row[0]>=.39:
						uv=Vector2(177+u*row[7],201-(row[0]-.39)*28)
					if profile and span.x!=4:
						var y=row[5]
						var x=lerpf(473,481,smoothstep(420,535,y))
						var radius=lerpf(24,14,smoothstep(410,520,y))
						uv=Vector2(x-side*v*radius,y)
					st.set_uv(uv/Vector2(1280,720))
					st.add_vertex(Vector3(row[3]+(row[1]+fold)*u,row[0]+fold,row[4]+side*(row[2]+fold)*v))
					if i>span.x and count-base>=stride:
						var b=count-stride
						if side<0:
							index3(b-1,b,count-1)
							index3(b,count,count-1)
						else:
							index3(b,b-1,count-1)
							index3(count,b,count-1)
					count+=1
		# Close the ends so bent knees and lifted sleeves never expose a hole.
		for edge in [0,1]:
			var first=start+edge*(rows.size()-1)*(N+1)
			if profile:
				# Cap across the three strips using their shared perimeter.
				var rim=[]
				var base=start
				for span in spans:
					var width=span.y-span.x+1
					for i in range(0 if rim.is_empty() else 1,width):rim.append(base+edge*(rows.size()-1)*width+i)
					base+=rows.size()*width
				for i in range(1,N):
					if (side<0)==(edge==0):index3(rim[0],rim[i+1],rim[i])
					else:index3(rim[0],rim[i],rim[i+1])
				continue
			for i in range(1,N):
				if (side<0)==(edge==0):index3(first,first+i+1,first+i)
				else:index3(first,first+i,first+i+1)

func waist():
	panel([[.807,.09,.086,0,.006,410,177,-26,416,800,26],
		[.841,.153,.121,0,.005,398,177,-47,403,800,47],
		[.88,.184,.134,0,.006,383,177,-55,388,800,55],
		[.912,.187,.132,0,.006,368,177,-55,374,800,55],
		[.93,.18,.125,0,.006,358,177,-53,365,800,53]],.78,Color("bdcde0"))

func shirt():
	panel([
		[-0.036,.162,.115,0,0,334,177,-50,269,464,16],
		[-0.018,.186,.134,0,0,329,177,-55,263,464,16],
		[.004,.188,.14,0,0,320,177,-56,255,464,16],
		[.035,.18,.131,0,0,310,177,-53,247,464,16],
		[.098,.175,.128,0,0,290,177,-53,262,462,13],
		[.186,.18,.131,0,-.002,260,177,-52,237,462,13],
		[.30,.2,.14,0,-.004,222,177,-56,206,465,14],
		[.39,.218,.132,0,0,194,177,-60,193,465,13],
		[.44,.21,.113,0,0,182,177,-58,203,465,13],
		[.468,.171,.096,0,0,176,177,-48,215,465,13],
		[.495,.092,.083,0,0,176,177,-24,226,465,13],
		[.508,.076,.076,0,0,172,177,-22,229,465,13]],.86,Color("b5c9e0"),false,true)
	# Rounded main compartment and a projecting zip pocket.
	panel([
		[-.024,.113,.046,0,.195,335,800,32],
		[-.011,.149,.081,0,.195,330,800,43],
		[.012,.157,.096,0,.195,321,800,46],
		[.14,.162,.103,0,.195,280,800,47],
		[.268,.154,.101,0,.195,238,800,45],
		[.345,.132,.091,0,.195,211,800,38],
		[.391,.099,.071,0,.195,206,800,28],
		[.413,.056,.043,0,.195,204,800,16],
		[.418,.001,.001,0,.195,203,800,1]],.62,Color("c9ced0"))
	panel([[.006,.115,.011,0,.28,328,800,33],[.028,.134,.038,0,.281,320,800,38],
		[.128,.134,.041,0,.284,284,800,38],[.175,.126,.028,0,.282,269,800,37],
		[.181,.12,.009,0,.281,267,800,36]],.52,Color("c9ced0"))

func sleeve(s):
	panel([[-.32,.056,.062,s*.021,0,301,469,12],[-.309,.066,.072,s*.021,0,297,469,17],
		[-.267,.068,.076,s*.02,0,282,466,17],[-.26,.061,.072,s*.02,0,279,466,17],
		[-.247,.069,.075,s*.02,0,275,465,17],[-.216,.066,.077,s*.018,0,263,464,17],
		[-.19,.072,.081,s*.017,0,254,463,18],[-.128,.073,.083,s*.013,0,232,463,19],
		[-.05,.079,.092,s*.007,0,208,465,19],[0,.072,.086,0,0,193,467,16],
		[.033,.055,.066,-s*.011,0,185,468,11],[.05,.03,.042,-s*.02,0,181,469,7],
		[.06,.001,.001,-s*.024,0,179,470,1]],1.0,Color("a7bed6"))

func denim(rows,s):
	var rings=[]
	for r in rows:
		var width=r[7]
		rings.append([r[0],r[1],r[2],r[3]*s,r[4],r[5],r[6],-width*s,r[5]+6,r[8],width*s])
	panel(rings,.92,Color("bdcde0"),true)

func thigh(s):
	denim([[-.45,.049,.061,.016,-.006,531,220,14,843],
		[-.419,.067,.079,.015,-.011,522,220,18,843],
		[-.393,.065,.076,.015,-.012,512,220,17,842],
		[-.36,.069,.081,.014,-.008,500,219,18,841],
		[-.277,.074,.09,.014,-.004,474,216,20,839],
		[-.18,.084,.103,.009,0,441,213,24,835],
		[-.10,.094,.117,.003,.003,414,211,27,833],
		[-.03,.099,.121,0,.008,391,210,27,832],
		[.023,.086,.103,0,.007,370,209,26,831],
		[.031,.075,.093,0,.005,366,209,24,831]],s)

func shin(s):
	denim([[-.369,.057,.066,.016,.011,627,223,15,844],
		[-.35,.064,.071,.016,.011,621,224,17,845],
		[-.334,.061,.068,.016,.012,615,224,17,845],
		[-.316,.066,.071,.015,.012,608,224,17,845],
		[-.289,.059,.067,.015,.013,601,224,16,845],
		[-.21,.064,.074,.014,.019,576,222,17,844],
		[-.132,.068,.081,.008,.022,550,221,18,843],
		[-.075,.071,.079,.004,.013,532,220,19,843],
		[-.04,.068,.076,0,.003,521,220,18,843],
		[-.015,.065,.079,0,-.006,513,220,17,843],
		[.022,.061,.071,0,0,501,219,16,841],
		[.05,.045,.049,0,0,494,219,14,841]],s)

