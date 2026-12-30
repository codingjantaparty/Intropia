extends Control
# Dublin sunset illustration behind the real, interactive character rig.
func rect(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),c)

func line(a,b,c,w=2):
	draw_line(a,b,c,w,true)

func _draw():
	var rng=RandomNumberGenerator.new()
	rng.seed=81
	var top=Color("433561")
	var apricot=Color("ff9071")
	var gold=Color("ffdb88")
	var dark=Color("181b32")
	var ink=Color("30213c")
	for y in range(0,488,2):
		var c=top.lerp(apricot,smoothstep(-40,195,y)) if y<195 else apricot.lerp(gold,smoothstep(195,340,y))
		rect(0,y,766,2,c)
	draw_circle(Vector2(378,206),148,Color("ffde943c"))
	draw_circle(Vector2(378,206),132,Color("ffe5a0"))
	for i in 36:
		var x=rng.randi_range(-100,720)
		var y=rng.randi_range(96,367)
		rect(x,y,rng.randf_range(37,183),rng.randf_range(1,5),Color("ffd49844"))
	for i in 8:
		var p=Vector2(rng.randi_range(490,641),rng.randi_range(95,163))
		line(p-Vector2(8,4),p,ink,1.5)
		line(p,p+Vector2(7,-6),ink,1.5)
	# Bring the stage and skyline up to the shorter character viewport.
	draw_set_transform(Vector2(0,-124))
	for layer in 3:
		var x=-10
		var c=[Color("ce6964"),Color("994c5d"),Color("633858")][layer]
		while x<760:
			var w=rng.randi_range(34,80)
			var y=rng.randi_range(278,394)+layer*47
			rect(x,y,w,560-y,c)
			rect(x-3,y,w+6,4,c)
			rect(x+7,y-15,16,15,c)
			if rng.randf()<.46:line(Vector2(x+26,y),Vector2(x+26,y-34),c)
			for j in range(x+7,x+w-7,13):
				for k in range(y+13,526,21):
					rect(j,k,6,10,Color("ffce7e") if rng.randf()<.2 else Color("401c413f"))
			x+=w+1
	# The Spire and the roofs facing the Liffey.
	var tower=Color("733c4c")
	draw_colored_polygon(PackedVector2Array([Vector2(131,231),Vector2(125,421),Vector2(137,421)]),tower)
	rect(62,339,206,90,tower)
	draw_colored_polygon(PackedVector2Array([Vector2(54,339),Vector2(165,297),Vector2(276,339)]),tower)
	for i in 6:
		rect(76+i*32,346,18,67,Color("f8ad70"))
		rect(72+i*32,346,26,6,Color("ffcf88"))
	rect(0,427,755,110,Color("64405b"))
	for i in 53:
		rect(rng.randf_range(0,720),rng.randf_range(430,535),rng.randf_range(16,68),2,Color("bd7166"))
	for x in [105,368,630]:
		draw_arc(Vector2(x,496),134,PI,TAU,44,ink,8,true)
		for i in range(-116,117,18):
			var y=496-sqrt(134*134-i*i)
			line(Vector2(x+i,y),Vector2(x+i,473),ink,3)
		rect(x-12,471,24,27,ink)
	rect(0,469,755,12,ink)
	for x in range(0,760,75):
		rect(x,433,4,37,ink)
		draw_circle(Vector2(x+2,432),5,Color("ffde93"))
	rect(0,536,760,184,dark)
	for j in 12:rect(64*j,535,61,5,Color("aa8c78") if j%2 else Color("432a43"))
	for i in 6:rect(142*i-60,566,94,3,Color("d59a77"))
	for i in range(84):
		var c=Color("171829")
		c.a=i/84.
		rect(0,548+i,760,1,c)
	draw_set_transform(Vector2(375,451),0,Vector2(1,.132))
	draw_circle(Vector2.ZERO,191,Color("0b1222"))
	draw_arc(Vector2.ZERO,186,0,TAU,80,Color("a95a54"),5,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
