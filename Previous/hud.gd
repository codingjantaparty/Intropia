extends Control
var game
var font=SystemFont.new()
var title=SystemFont.new()
const DARK=Color("171426eb")
const GOLD=Color("ffcd58")
const MINT=Color("58efdb")
const PINK=Color("fa487d")
const WHITE=Color("fff5db")

func _ready():
	font.font_names=PackedStringArray(["Segoe UI","Nirmala UI"])
	font.font_weight=650
	title.font_names=PackedStringArray(["Arial Black","Arial"])
	title.font_weight=900
	title.font_italic=true
	mouse_filter=MOUSE_FILTER_IGNORE

func text(x,y,s,h=16,c=WHITE,heavy=false):
	draw_string(title if heavy else font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,h,c)

func panel(x,y,w,h,c=DARK):
	var style=StyleBoxFlat.new()
	style.bg_color=c
	style.set_corner_radius_all(9)
	draw_style_box(style,Rect2(x,y,w,h))

func radar(g):
	var center=Vector2(122,size.y-143)
	draw_circle(center,92,DARK)
	draw_circle(center,91,WHITE,false,2.5,true)
	for off in [-62,0,62]:
		draw_line(center+Vector2(-68,off),center+Vector2(68,off),Color("564960"),13)
		draw_line(center+Vector2(off,-68),center+Vector2(off,68),Color("564960"),13)
	var target=center+Vector2(g.goal.x,g.goal.z)*1.19
	draw_circle(target,7,GOLD)
	if not g.driving:draw_circle(center+Vector2(g.car.position.x,g.car.position.z)*1.19,5,MINT)
	var origin=center+Vector2(g.pos.x,g.pos.z)*1.19
	var d=Vector2(-sin(g.yaw),-cos(g.yaw))
	draw_colored_polygon(PackedVector2Array([origin+11*d,origin-8*d+d.orthogonal()*7,origin-4*d,origin-8*d-d.orthogonal()*7]),Color.WHITE)
	text(center.x-5,center.y-72,"N",12)

func _draw():
	var g=game
	var w=size.x
	var h=size.y
	text(31,65,"MCV",41,PINK,true)
	text(29,62,"MCV",41,MINT,true)
	text(142,62,"CITY",41,WHITE,true)
	text(32,85,"G U L A B P U R     /     E V E N I N G   S H I F T",11)
	panel(30,105,307,96)
	draw_rect(Rect2(30,115,4,76),GOLD)
	text(48,130,"CHAI RUN    /    0"+str(mini(3,g.stage+1))+" OF 03",13,GOLD)
	text(48,157,["Meet the chai vendor","Deliver to Nagar Palika","Return to your car","Shift complete"][g.stage],21)
	text(48,183,g.hint,15,MINT)
	panel(w-249,28,219,80)
	text(w-229,58,"₹ "+str(g.cash),21,MINT)
	text(w-130,56,str(int(Engine.get_frames_per_second()))+" FPS",15)
	text(w-230,97,["LOW","MEDIUM","HIGH"][g.quality]+"    /    F2   GRAPHICS",13)
	radar(g)
	if g.driving:
		panel(w-220,h-153,190,93)
		text(w-202,h-97,"%03d" % abs(g.speed*3.6),44,WHITE,true)
		text(w-91,h-98,"KM/H",14,GOLD)
		draw_rect(Rect2(w-201,h-83,151,6),Color("584051"))
		draw_rect(Rect2(w-201,h-83,151*abs(g.speed)/24,6),GOLD)
	var guide="WASD   Drive      SPACE   Brake      H   Horn      E   Exit      R   Reset" if g.driving else "WASD   Move      SHIFT   Sprint      SPACE   Jump      E   Enter car      R   Reset"
	panel(w/2-298,h-64,596,42)
	text(w/2-278,h-37,guide,15)
	if g.notice_time>0:
		panel(w/2-213,h-135,426,45)
		text(w/2-194,h-106,g.notice,17,GOLD)
	if g.paused:
		draw_rect(Rect2(Vector2.ZERO,size),Color("19152aaa"))
		panel(w/2-238,h/2-160,476,320)
		text(w/2-205,h/2-97,"EVENING SHIFT",31,GOLD,true)
		text(w/2-205,h/2-48,"Mouse   Look around       Wheel   Zoom",18)
		text(w/2-205,h/2-12,"F2   Graphics       F11   Fullscreen",18)
		text(w/2-205,h/2+24,"M   Sound "+("on" if g.sound else "off")+"        R   Reset position",18)
		text(w/2-205,h/2+97,"ESC   Resume             Q   Quit",20,MINT)

