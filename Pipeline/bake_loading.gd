extends SceneTree
# Render the original title illustration once so the engine splash and
# interactive loader can share a single texture, even on a cold launch.
# godot --path Game --script ../Pipeline/bake_loading.gd
func _initialize():
	bake.call_deferred()

func bake():
	var target=SubViewport.new()
	target.size=Vector2i(3200,1800)
	target.disable_3d=true
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var art=Postcard.new()
	art.scale=Vector2(2,2)
	root.add_child(target)
	target.add_child(art)
	for tick in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image=target.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(1600,900,Image.INTERPOLATE_LANCZOS)
	var result=image.save_png("res://net/island_dusk.png")
	print("Title artwork ",image.get_size()," ",error_string(result))
	quit(result)

class Postcard extends Node2D:
	const SUN=Vector2(800,496)
	const CREAM=Color("fff1d4")
	const GOLD=Color("ffd495")
	const INK=Color("101328")
	var rng=RandomNumberGenerator.new()

	func rect(x,y,w,h,c):
		draw_rect(Rect2(x,y,w,h),c)

	func stroke(a,b,col,w=1.):
		draw_line(a,b,col,w,true)

	func wash(y1,y2,top,bottom):
		for y in range(y1,y2):
			rect(0,y,1600,1,top.lerp(bottom,float(y-y1)/(y2-y1)))

	func glow(p,r,c,steps=20):
		for i in steps:
			var t=(i+1.)/steps
			draw_circle(p,r*t,Color(c,c.a*2.2*(1.-t)/steps))

	func skyline(lo,hi,base,peak,col,lights):
		var x=float(lo)
		while x<hi:
			var w=rng.randf_range(12,47)
			var y=base-rng.randf_range(15,peak)*(.32+.68*absf(sin(x*.011+.6)))
			rect(x,y,w,base-y,col)
			if rng.randf()<.7:rect(x+3,y-6,w*.51,6,col)
			if rng.randf()<.25:stroke(Vector2(x+7,y),Vector2(x+7,y-18),col,1.6)
			for row in range(int(y+6),int(base-4),10):
				for j in range(int(x+5),int(x+w-2),8):
					if rng.randf()<.26:rect(j,row,3.5,4.5,Color(GOLD,rng.randf_range(.19,lights)))
			x+=w-1

	func headland(x1,x2,y,height,col):
		var pts=PackedVector2Array([Vector2(x1,y)])
		for x in range(x1,x2+1,6):
			var t=float(x-x1)/(x2-x1)
			pts.append(Vector2(x,y-3-height*pow(sin(t*PI),.7)*(.69+.2*sin(.023*x)+.12*sin(.064*x)+rng.randf_range(-.03,.03))))
		pts.append(Vector2(x2,y))
		draw_colored_polygon(pts,col)

	func wheel(center,r):
		var c=Color("472946")
		for side in [-1,1]:
			var a=center+Vector2(r*.46*side,r*1.31)
			stroke(center,a,c,8.)
			stroke(center+Vector2(0,4),a+Vector2(0,4),Color("f08c68"),1.5)
		for k in 32:
			var d=Vector2.from_angle(k*TAU/32.)
			stroke(center,center+d*r,Color("8f4556"),1.4)
			stroke(center+d*r*.18,center+d.rotated(.39)*r*.97,Color("864055"),1.)
			var p=center+d*(r+2)
			stroke(p,p+Vector2.DOWN*6,c,2.)
			rect(p.x-6,p.y+5,12,10,c)
			rect(p.x-4,p.y+7,8,3,GOLD if k%3 else Color("ffa067"))
			draw_circle(p,2,GOLD)
		for radius in [r,r-6.,r*.18,12.]:
			draw_arc(center,radius,0,TAU,128,c,2.8,true)
		draw_circle(center,12,c)
		draw_circle(center,6,GOLD)
		for k in 96:
			draw_circle(center+Vector2.from_angle(k*TAU/96.)*(r-3),1.6,GOLD)

	func coaster():
		var prev=Vector2.ZERO
		for x in range(972,1600,6):
			var p=Vector2(x,526.+10.*sin(x*.031)-147.*exp(-pow((x-1390.)/91.,2))-44.*exp(-pow((x-1160.)/76.,2)))
			if x%24==0:
				stroke(p,Vector2(x,591),Color("5a304c"),3.)
				stroke(p,Vector2(x-24,583),Color("5a304c"),1.3)
			if prev!=Vector2.ZERO:
				stroke(prev,p,Color("502c47"),5.)
				stroke(prev+Vector2.DOWN*8,p+Vector2.DOWN*8,Color("502c47"),2.)
				stroke(prev,p+Vector2.DOWN*8,Color("6f394f"),1.5)
				if x%18==0:draw_circle(p-Vector2.DOWN*2,1.7,GOLD)
			prev=p

	func sailboat(x,y,scale_factor,color):
		draw_set_transform(Vector2(x,y),0,Vector2.ONE*scale_factor)
		draw_colored_polygon(PackedVector2Array([Vector2(-27,0),Vector2(29,-2),Vector2(19,6),Vector2(-18,6)]),color)
		stroke(Vector2(2,1),Vector2(2,-60),color,1.8)
		draw_colored_polygon(PackedVector2Array([Vector2(-2,-54),Vector2(-2,-5),Vector2(-24,-5)]),color)
		draw_colored_polygon(PackedVector2Array([Vector2(6,-44),Vector2(6,-5),Vector2(23,-5)]),color)
		draw_set_transform(Vector2.ZERO)

	func palm(base,tip,length_m,c):
		var prev=base
		for i in range(1,25):
			var t=i/24.
			var p=base.lerp(tip,t)+Vector2(signf(base.x-tip.x)*sin(t*PI)*32.,0)
			stroke(prev,p,c,lerpf(33.,11.,t))
			draw_circle(p,lerpf(16.5,5.5,t),c)
			prev=p
		for i in 12:
			var side=1 if i%2==0 else -1
			var reach=length_m*rng.randf_range(.71,1.04)
			var f=(i/2)/5.
			var end=Vector2(side*reach*(.56+.39*sin(PI*f)),reach*(f*1.27-.51))
			var arc=reach*(.19+.19*f)
			prev=tip
			for j in range(1,39):
				var t=j/38.
				var p=tip+end*t-Vector2.DOWN*arc*4.*t*(1.-t)
				var width=reach*pow(sin(PI*t),.72)*rng.randf_range(.09,.205)
				stroke(prev,p,c,lerpf(6.,.8,t))
				for flip in [-1,1]:
					var edge=p+Vector2(side*width*(.34+.6*t),width*(.54+flip*.68))
					draw_colored_polygon(PackedVector2Array([prev,p,edge]),c)
				prev=p
		for i in 5:draw_circle(tip+Vector2(rng.randf_range(-14,14),rng.randf_range(1,15)),7.,c)

	var logo=SystemFont.new()
	var small=SystemFont.new()

	func title():
		logo.font_names=PackedStringArray(["Georgia","Cambria","Times New Roman"])
		logo.font_weight=700
		small.font_names=PackedStringArray(["Segoe UI","Arial"])
		small.font_weight=600
		draw_string(logo,Vector2(0,258),"INTROPIA",HORIZONTAL_ALIGNMENT_CENTER,1600,126,Color("40224066"))
		draw_string(logo,Vector2(0,252),"INTROPIA",HORIZONTAL_ALIGNMENT_CENTER,1600,126,CREAM)
		draw_string(small,Vector2(0,308),"S O C I A L   I S L A N D",HORIZONTAL_ALIGNMENT_CENTER,1600,22,GOLD)
		for sign_x in [-1,1]:
			var a=Vector2(800+sign_x*162,300)
			var b=a+Vector2(sign_x*88,0)
			stroke(a,b,GOLD,1.5)
			draw_circle(b,2.6,GOLD)


	func _draw():
		rng.seed=7091
		wash(0,286,Color("111633"),Color("553555"))
		wash(286,453,Color("553555"),Color("e56b60"))
		wash(453,580,Color("e56b60"),Color("ffbc70"))
		for i in 150:
			var p=Vector2(rng.randf_range(0,1600),rng.randf_range(0,340))
			if p.x>441 and p.x<1159 and p.y>125:continue
			var alpha=rng.randf_range(.12,.66)
			draw_circle(p,rng.randf_range(.4,1.75),Color(CREAM,alpha))
			if i%12==0:
				stroke(p-Vector2(0,5),p+Vector2(0,5),Color(CREAM,alpha),1.1)
				stroke(p-Vector2(4,0),p+Vector2(4,0),Color(CREAM,alpha),1.1)
		glow(SUN,425,Color("ff854c60"),50)
		draw_circle(SUN,113,Color("ffbd7245"),true,-1,true)
		draw_circle(SUN,95,Color("ffdf8b"),true,-1,true)
		draw_circle(SUN,93,Color("fff2be"),true,-1,true)
		for i in 41:
			var x=rng.randf_range(-120,1510)
			var y=rng.randf_range(343,548)
			var w=rng.randf_range(35.,220.)
			draw_ellipse_line(Vector2(x,y),w,rng.randf_range(1.,5.),Color("ffae7842"))
		for i in 6:
			var p=Vector2(914+i*25,411+sin(i*1.31)*19-i*6)
			var size=rng.randf_range(5.,11.)
			for side in [-1,1]:
				stroke(p,p+Vector2(side*size*.55,-size*.42),Color("582d49"),2.2)
				stroke(p+Vector2(side*size*.55,-size*.42),p+Vector2(side*size,-size*.48),Color("582d49"),1.6)
		headland(-80,863,580,96,Color("b05b60"))
		headland(832,1650,580,108,Color("ba5656"))
		headland(608,918,580,13,Color("b05758"))
		skyline(-20,637,581,155,Color("8e4859"),.65)
		skyline(925,1620,581,118,Color("904055"),.56)
		skyline(-30,565,587,102,Color("502c47"),.95)
		var tower=Color("472941")
		rect(383,401,42,178,tower)
		rect(378,397,52,9,tower)
		draw_colored_polygon(PackedVector2Array([Vector2(377,398),Vector2(404,351),Vector2(431,398)]),tower)
		stroke(Vector2(404,376),Vector2(404,321),tower,3.)
		draw_circle(Vector2(404,321),2.7,GOLD)
		draw_circle(Vector2(404,427),13,GOLD)
		stroke(Vector2(404,427),Vector2(404,418),tower,2.)
		stroke(Vector2(404,427),Vector2(410,429),tower,2.)
		for i in 3:rect(391+i*10,452,5,29,Color("ffbb68"))
		coaster()
		wheel(Vector2(1189,440),113.)
		skyline(1068,1630,587,65,Color("46243e"),.87)
		wash(578,694,Color("bd5c61"),Color("422843"))
		wash(694,849,Color("422843"),INK)
		rect(0,849,1600,51,INK)
		for side in [-1,1]:
			var start=0 if side<0 else 919
			rect(start,571,681,13,Color("422340"))
			for j in 18:
				var x=start+j*38+12
				rect(x,559,2,17,Color("432841"))
				draw_circle(Vector2(x+1,558),2.4,CREAM)
				glow(Vector2(x+1,558),10,Color("ffb859aa"),6)
				for k in 11:
					rect(x+rng.randf_range(-6.,5.),rng.randf_range(585,634),rng.randf_range(4.,15.),1.4,Color("ffad6252"))
		for i in 625:
			var t=pow(rng.randf(),1.65)
			var x=rng.randf_range(-120.,1600.)
			var y=578.+t*162.
			var w=rng.randf_range(9.,94.)
			draw_ellipse_line(Vector2(x,y),w,1.+t*2.,Color(Color("fbb57a") if i%3==0 else INK,(1.-t)*.28))
		for i in 92:
			var d=rng.randf()
			var span=100.-52.*d
			var w=rng.randf_range(14.,143.)*(1.-d*.75)
			var a=Vector2(800.+rng.randf_range(-span,span)*.72,578.+134.*d)
			draw_ellipse_line(a,w,rng.randf_range(.5,3.4),Color(GOLD,(1.-d)*.9))
		sailboat(662,618,1.25,Color("341e38"))
		sailboat(913,594,.64,Color("612e44"))
		headland(-430,415,681,126,Color("231936"))
		headland(1250,1840,675,106,Color("241935"))
		palm(Vector2(42,670),Vector2(197,215),283.,Color("17162d"))
		palm(Vector2(1533,673),Vector2(1460,265),230.,Color("1d162f"))
		palm(Vector2(1688,702),Vector2(1536,108),316.,Color("12142a"))
		headland(-610,589,766,132,INK)
		headland(1023,2083,766,140,INK)
		for i in 160:
			var x=rng.randf_range(-30,368)
			var h=635.+x*.26+rng.randf_range(-19.,11.)
			draw_circle(Vector2(x,h),rng.randf_range(12.,48.),INK)
			draw_circle(Vector2(1600.-x,h),rng.randf_range(12.,48.),INK)
		wash(660,817,Color(INK,0.),INK)
		rect(0,817,1600,83,INK)
		title()

	func draw_ellipse_line(p,w,h,c):
		draw_colored_polygon(PackedVector2Array([p-Vector2(w*.5,0),p-Vector2(0,h*.5),p+Vector2(w*.5,0),p+Vector2(0,h*.5)]),c)

