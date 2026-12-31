extends Control
var game
var font=SystemFont.new()
var title=SystemFont.new()
var guide_pinned=false
var guide_until=0
var last_guide_mode=""
var _cached_guide_items=[]
var _next_guide_check=0
var _styles={}
var _radar_unit=PackedVector2Array()
var _radar_ring=PackedVector2Array()
var _radar_uv=PackedVector2Array()
var _radar_color=PackedColorArray([Color.WHITE])
var _arrow_poly=PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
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
	guide_until=Time.get_ticks_msec()+5000
	_radar_unit.resize(64)
	_radar_ring.resize(64)
	_radar_uv.resize(64)
	for i in 64:
		_radar_unit[i]=Vector2.RIGHT.rotated(i*TAU/64.0)*90.0

func toggle_guide():
	if guide_showing() and guide_pinned:
		guide_pinned=false
		guide_until=0
	elif guide_showing() and not guide_pinned:
		guide_pinned=false
		guide_until=0
	else:
		guide_pinned=true
		guide_until=0

func guide_alpha():
	if guide_pinned:return 1.0
	var left=guide_until-Time.get_ticks_msec()
	if left<=0:return 0.0
	return clampf(left/450.0,0.0,1.0)

func guide_showing():
	return guide_alpha()>0.01

func guide_items(g):
	var items=[]
	if g.social:
		items=g.social.guide_items()
	elif g.has_method("riding") and g.riding():
		items=[["MOUSE","Look"],["WHEEL","Zoom"],["V","Camera"],["E","Exit Ride"],["T","Reset"]]
	elif g.Rest.active(g.solo_action):
		items=g.Rest.guide(g.solo_action)
	elif g.driving:
		items=[["W/S","Gas/Brk"],["A/D","Steer"],["R","Gear"],["SPACE","Handbrk"],["H","Horn"],["E","Exit"],["T","Reset"]]
	else:
		var entry="Vehicle"
		var nearby=g.nearest_vehicle()
		if nearby:entry="Taxi" if nearby.get_meta("taxi",false) else "Car"
		var idx=g.hangouts.nearest(g.player.position)
		var seat=g.hangouts.get_seat(idx)
		items=[["WASD","Move"],["SHIFT","Sprint"],["SPACE","Jump"],["Z","Dance"],["C",seat.label if seat else "Furniture"],["L","Ground sit"],["B","Emotes"],["E",entry],["T","Reset"]]
	return items

func draw_corner_guide(g,h):
	var now=Time.get_ticks_msec()
	if now>=_next_guide_check or _cached_guide_items.is_empty():
		_next_guide_check=now+150
		_cached_guide_items=guide_items(g)
		var mode=str(_cached_guide_items)
		if mode!=last_guide_mode:
			last_guide_mode=mode
			if not guide_pinned:guide_until=now+5000
	var items=_cached_guide_items
	if items.is_empty():return
	var alpha=guide_alpha()
	if alpha<=0.01:
		panel(18,h-48,92,30,Color(DARK.r,DARK.g,DARK.b,0.78))
		text(30,h-28,"F1  Keys",13,MINT)
		return
	var row_h=23
	var pad_top=30
	var box_w=162
	var box_h=pad_top+items.size()*row_h+10
	var x=18
	var y=h-18-box_h
	panel(x,y,box_w,box_h,Color(DARK.r,DARK.g,DARK.b,DARK.a*alpha))
	text(x+12,y+20,"KEYS",12,Color(GOLD.r,GOLD.g,GOLD.b,alpha))
	text(x+box_w-34,y+20,"F1",11,Color(MINT.r,MINT.g,MINT.b,alpha))
	for i in items.size():
		var ry=y+pad_top+14+i*row_h
		text(x+12,ry,items[i][0],13,Color(MINT.r,MINT.g,MINT.b,alpha))
		text(x+68,ry,items[i][1],13,Color(WHITE.r,WHITE.g,WHITE.b,alpha))

func text(x,y,s,h=16,c=WHITE,heavy=false):
	draw_string(title if heavy else font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,h,c)

func panel(x,y,w,h,c=DARK):
	var key=c.to_rgba32()
	var style=_styles.get(key)
	if style==null:
		style=StyleBoxFlat.new()
		style.bg_color=c
		style.set_corner_radius_all(9)
		_styles[key]=style
	draw_style_box(style,Rect2(x,y,w,h))

const Island=preload("res://island/map.gd")
func radar(g):
	var center=Vector2(122,118)
	var here=Vector2(g.pos.x,g.pos.z)
	var scale_m=.44 if not g.driving else .34
	var map_span=Island.Layout.MAP_SPAN
	var inv_scale=1.0/(scale_m*map_span)
	var uv_base=here/map_span+Vector2(0.5,0.5)
	for i in 64:
		var p=_radar_unit[i]
		_radar_ring[i]=center+p
		_radar_uv[i]=uv_base+p*inv_scale
	draw_circle(center,93,DARK)
	if Island.radar:draw_polygon(_radar_ring,_radar_color,_radar_uv,Island.radar)
	draw_circle(center,91,WHITE,false,2.5,true)
	var places=g.social.net.places if g.social else g.hangouts
	if places:
		for spot in places.spots:
			var sp=spot.pos
			var delta=((sp if sp is Vector2 else Vector2(sp.x,sp.z))-here)*scale_m
			if delta.length_squared()>7056:continue
			draw_circle(center+delta,5.2,DARK)
			draw_circle(center+delta,3.8,spot.color)
	if not g.driving:
		var delta=(Vector2(g.car.position.x,g.car.position.z)-here)*scale_m
		draw_circle(center+delta.limit_length(84),4.7,MINT)
	var d=Vector2(-sin(g.yaw),-cos(g.yaw))
	var orth=d.orthogonal()*7.0
	_arrow_poly[0]=center+11*d
	_arrow_poly[1]=center-8*d+orth
	_arrow_poly[2]=center-4*d
	_arrow_poly[3]=center-8*d-orth
	draw_colored_polygon(_arrow_poly,Color.WHITE)
	text(center.x+17,center.y-70,"N",12)
	panel(center.x-88,center.y+97,176,48)
	draw_string(title,center+Vector2(-67,118),"SOCIAL TOWN",HORIZONTAL_ALIGNMENT_CENTER,134,15,MINT)
	draw_string(font,center+Vector2(-86,137),Island.location(g.pos),HORIZONTAL_ALIGNMENT_CENTER,172,14,WHITE)

func _draw():
	var g=game
	var w=size.x
	var h=size.y
	var combat=g.combat
	if combat.router.damage_flash>0:
		for i in 18:
			draw_rect(Rect2(i*2,i*2,w-4*i,h-4*i),Color(1,.03,.05,combat.router.damage_flash*2*(1-i/18.0)),false,2)
	if g.debug_combat:
		var route=combat.router
		panel(24,258,381,168)
		text(38,283,"HP %d   %s" % [g.health,combat.weapon_id()],15,MINT)
		text(38,309,"Phase  "+combat.melee.State.keys()[combat.melee.state],15)
		text(38,333,route.last.get("surfaceType","-")+"  /  "+route.last.get("hitZone","-"),15,GOLD)
		var stream=g.district
		text(38,357,"Detail %dm   Cells %d / %d   Released %d"%[stream.radius,stream.live.size(),stream.index.size(),stream.evictions],14,MINT)
		text(38,381,"Vehicles %d   Parked %d"%[g.fleet.size(),g.fleet.size()-int(g.driving)],14)
		text(38,405,"F4 Morning    F5 Night    F9 Chai    F8 Close",14,GOLD)
		var impacts=g.city.impacts
		var hit=impacts.last
		var x=w-396
		var y=260
		panel(x,y,366,92)
		var v=impacts.test_vehicle if impacts.test_vehicle else hit.get("vehicle",g.car)
		if g.driving:v=g.car
		text(x+12,y+23,"VEHICLE  %3.0f km/h    %s"%[g.city.vehicle_velocity(v).length()*3.6,"MANUAL" if g.driving else ("AUTO BRAKE" if impacts.stops.has(v) else "PARKED")],15,MINT)
		text(x+12,y+49,"Last  %3.1f km/h    %s    Tier %d"%[hit.get("kmh",0),hit.get("zone","-"),hit.get("tier",0)],14)
		text(x+12,y+75,"HP lost %d   Wall +%d   Brake %s"%[hit.get("loss",0),hit.get("wall_damage",0),"YES" if hit.get("auto_brake",false) else "NO"],14)
	panel(w-268,26,238,126)
	var left=w-249
	text(left,61,g.cycle.clock_text(),28,WHITE,true)
	text(w-133,57,g.cycle.period(),14,GOLD)
	# Heart, continuous health fill and exact value beneath the clock.
	draw_circle(Vector2(left+5,80),5.2,PINK)
	draw_circle(Vector2(left+13,80),5.2,PINK)
	draw_colored_polygon(PackedVector2Array([Vector2(left,81),Vector2(left+18,81),Vector2(left+9,91)]),PINK)
	draw_rect(Rect2(left+28,78,133,10),Color("504059"))
	draw_rect(Rect2(left+28,78,133*g.health/100.0,10),PINK if g.health>25 else Color("ff542e"))
	text(left+171,88,str(ceili(g.health)),15)
	var riding_now=g.has_method("riding") and g.riding()
	if not g.driving and not riding_now and not g.solo_action and not (g.social and (g.social.busy() or g.social.nearby)) and g.pos.distance_to(g.city.stall.point)<=g.city.cfg.chaiRange:text(w/2-96,h-180,"E   CHAI   Rs %d"%g.city.cfg.chaiCost,17,MINT)
	elif riding_now:
		var mode_lbl="3rd Person" if g.ride.pov else "1st Person"
		var pill_y=68 if (g.room and g.room.running) else 24
		panel(w/2-176,pill_y,352,38)
		text(w/2-154,pill_y+25,"E   Exit Ride      •      V   %s"%mode_lbl,16,MINT,true)
	elif not g.driving and not g.solo_action and not (g.social and (g.social.busy() or g.social.field.visible)):
		var isl=Island.builder
		if isl and isl.has_method("nearest_ride"):
			var nr=isl.nearest_ride(g.pos)
			if nr=="coaster" or nr=="ferris":
				var rlabel="ROLLER COASTER" if nr=="coaster" else "FERRIS WHEEL"
				panel(w/2-155,h-194,310,38)
				text(w/2-135,h-169,"E   RIDE %s"%rlabel,16,MINT,true)
	text(left,116,"₹ "+str(g.cash),17,MINT)
	text(w-134,116,str(int(Engine.get_frames_per_second()))+" FPS",14)
	text(left,139,["LOW","MEDIUM","HIGH"][g.quality]+"    /    F2   GRAPHICS",12)
	radar(g)
	if not g.driving and not riding_now and not g.solo_action and not (g.social and (g.social.busy() or g.social.menu or g.social.player_menu or g.social.field.visible)):weapons(g.combat,w,h)
	if g.driving:
		var condition=g.city.damage[g.car]
		var top_mps=g.city.top_speed(g.car)
		var shown_mps=g.car.forward_speed() if g.car is RigidBody3D else g.speed
		panel(w-220,h-199,190,139)
		text(w-201,h-177,"Vehicle HP   %d / %d"%[ceili(condition.hp),condition.max_hp],14,MINT if condition.tier<2 else GOLD)
		text(w-201,h-150,("PATROL" if g.car==g.city.population.patrol else ("TAXI" if g.car.get_meta("taxi",false) else "K A M R A Z")),13,MINT)
		text(w-66,h-150,"R" if g.reverse_gear else "D",15,GOLD if g.reverse_gear else MINT,true)
		if g.is_handbrake_latched() or (g.car is RigidBody3D and g.car.handbrake):
			text(w-201,h-129,"HANDBRAKE",12,PINK,true)
		text(w-202,h-97,"%03d" % abs(shown_mps*3.6),44,WHITE,true)
		text(w-91,h-98,"KM/H",14,GOLD)
		draw_rect(Rect2(w-201,h-83,151,6),Color("584051"))
		draw_rect(Rect2(w-201,h-83,151*clampf(abs(shown_mps)/maxf(0.1,top_mps),0.0,1.0),6),GOLD)
		if condition.active_damage:
			var lowest=condition.zone_hp.min()
			var zone=["Front","Rear","Left","Right"][condition.zone_hp.find(lowest)]
			panel(w-220,h-232,190,31)
			text(w-201,h-211,"%s %d   Engine %d"%[zone,ceili(lowest),ceili(condition.engine_hp)],14,GOLD)
		if condition.fire_countdown>0:text(w/2-135,h-188,"E   Exit before fire   %.1fs"%condition.fire_countdown,20,GOLD,true)
		elif condition.stall_seconds>0:text(w/2-118,h-188,"Restarting   %.1fs"%condition.stall_seconds,20,GOLD,true)
		elif condition.stalled or condition.engine_dead:text(w/2-138,h-188,"Engine disabled    E   Exit",20,GOLD,true)
		elif condition.fire>0:text(w/2-122,h-188,"E   BAIL OUT    %.1fs"%g.city.damage[g.car].fire,22,GOLD,true)
	if not (g.social and g.social.field.visible):
		draw_corner_guide(g,h)
	if not g.social and g.solo_menu and not g.paused and not g.driving and not riding_now:
		var ex=w*.5-208
		panel(ex,121,416,256)
		text(ex+22,158,"QUICK EMOTES",20,GOLD,true)
		for i in g.EMOTE_NAMES.size():
			var card_x=ex+20+(i%2)*192
			var card_y=176+floori(i*.5)*48
			panel(card_x,card_y,181,40,Color("32374d"))
			text(card_x+14,card_y+26,str(i+1),16,MINT,true)
			text(card_x+52,card_y+26,g.EMOTE_NAMES[i],17)
		text(ex+22,348,"Z  Dance    C  Seat    L  Ground    B  Close",14,MINT)
	if g.notice_time>0:
		panel(w/2-213,h-138,426,45)
		text(w/2-194,h-109,g.notice,17,GOLD)
	var bill=g.city.respawn
	if bill.mode!="":
		draw_rect(Rect2(Vector2.ZERO,size),Color(.055,.04,.1,minf(1,bill.fade*2)))
		text(w/2-116,h/2,bill.mode,52,PINK,true)
		text(w/2-175,h/2+49,"%s   Rs %d"%[g.city.cfg.messages[bill.mode],bill.fee],18,GOLD)
	if g.room and g.room.running:
		panel(w*.5-185,21,370,36)
		text(w*.5-165,45,"ONLINE    %d / %d      %s       TAB   Players"%[g.room.members.size(),g.room.max_players if g.room.online else g.room.LIMIT,g.room.latency(g.room.me)],15,MINT)
		if g.social:g.social.draw(self,w,h)
		if Input.is_key_pressed(KEY_TAB) and not g.paused:
			panel(w*.5-322,69,644,404)
			text(w*.5-298,105,g.room.title,23,GOLD,true)
			var i=0
			for id in g.room.members:
				var p=g.room.members[id]
				var tag_mark="  *" if id==g.room.me else ("  [BLOCKED]" if g.room.safety.is_blocked(id) else ("  [MUTED]" if g.room.voice.is_peer_muted(id) else ""))
				var x=w*.5-298+floori(i*.1)*307
				var y=147+(i%10)*31
				draw_string(font,Vector2(x,y),("HOST   " if id==g.room.host_id else "%02d   "%(p.slot+1))+p.nick+tag_mark,HORIZONTAL_ALIGNMENT_LEFT,216,16,PINK if g.room.safety.is_blocked(id) else (MINT if id==g.room.me else WHITE))
				text(x+222,y,g.room.latency(id),14,MINT)
				i+=1
	if g.paused:
		draw_rect(Rect2(Vector2.ZERO,size),Color("19152aaa"))
		panel(w/2-238,h/2-160,476,320)
		text(w/2-205,h/2-97,ProjectSettings.get_setting("application/config/name").to_upper(),31,GOLD,true)
		text(w/2-205,h/2-48,"Mouse   Look around       Wheel   Zoom",18)
		text(w/2-205,h/2-12,"F2   Graphics       F11   Fullscreen",18)
		text(w/2-205,h/2+24,"F3   Character     M   Sound "+("on" if g.sound else "off")+"",18)
		text(w/2-205,h/2+57,"F1   Controls     O   Voice & Safety",16)
		var action="Quit"
		if g.return_to_lobby.get_connections().size():action="Lobby"
		if g.room:action="Leave server" if g.room.online else ("Close room" if g.room.hosting else "Leave room")
		text(w/2-205,h/2+97,"ESC   Resume       Q   "+action,20,MINT)



func bat_icon(p,col):
	var dir=Vector2(0.59,-0.81)
	var side=dir.orthogonal()
	draw_line(p-dir*14,p+dir*12,col,3,true)
	draw_line(p-dir*3,p+dir*14,col,8,true)
	draw_line(p+dir*3-side*4,p+dir*3+side*4,DARK,2,true)

func weapons(c,w,h):
	var center=Vector2(w,h)*0.5
	if c.aiming:
		for point in c.arc_points:
			if not game.cam.is_position_behind(point):
				var dot=game.cam.unproject_position(point)
				if dot.distance_to(center)>16:
					draw_circle(dot,3.3,DARK)
					draw_circle(dot,2.1,GOLD)
	var col=MINT if c.aim_actor else Color.WHITE
	if c.flash>0:col=GOLD
	for i in 4:
		var dir=Vector2.RIGHT.rotated(i*PI/2+(PI/4 if c.flash>0 else 0.0))
		draw_line(center+dir*5,center+dir*13,DARK,4,true)
		draw_line(center+dir*5,center+dir*13,col,2,true)
	draw_circle(center,2,col)
	var base=w/2-161
	panel(base-10,h-76,342,52)
	for i in 6:
		var x=base+i*54
		var chosen=c.selected==i
		panel(x,h-69,49,38,MINT if chosen else Color("383347"))
		text(x+5,h-55,str(i+1),11,DARK if chosen else WHITE)
		if c.slots[i]!="":bat_icon(Vector2(x+28,h-50),DARK if chosen else GOLD)
		else:draw_line(Vector2(x+21,h-49),Vector2(x+31,h-49),Color("82798e"),2)
	panel(w-265,h-166,235,108)
	text(w-248,h-139,"BASEBALL BAT" if c.equipped() else "FISTS",17,GOLD,true)
	text(w-248,h-116,"LMB   Swing     G   Drop" if c.equipped() else "LMB   Punch     1–6   Select",14)
	text(w-248,h-94,("Release RMB to throw" if c.aiming else "Hold RMB to aim throw") if c.equipped() else ("1   Equip bat" if c.carrying() else "F   Pick up nearby bat"),14,MINT)
	text(w-248,h-73,"0   Fists",13)
	if not c.carrying() and not c.airborne:
		var pos=c.bat.position+Vector3.UP*0.45
		if not game.cam.is_position_behind(pos):
			var p=game.cam.unproject_position(pos)
			var hint="F   Pick up bat" if c.pickup_range() else "Bat   "+str(roundi(game.pos.distance_to(pos)))+" m"
			panel(p.x-59,p.y-19,118,29)
			text(p.x-48,p.y+1,hint,14,MINT)
		var mark=Vector2(122,h-143)+Vector2(pos.x,pos.z)*1.19
		draw_circle(mark,5,PINK)



