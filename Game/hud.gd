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
	var center=Vector2(122,118)
	draw_circle(center,92,DARK)
	draw_circle(center,91,WHITE,false,2.5,true)
	for off in [-62,0,62]:
		draw_line(center+Vector2(-68,off),center+Vector2(68,off),Color("564960"),13)
		draw_line(center+Vector2(off,-68),center+Vector2(off,68),Color("564960"),13)
	if not g.driving:draw_circle(center+Vector2(g.car.position.x,g.car.position.z)*1.19,5,MINT)
	var origin=center+Vector2(g.pos.x,g.pos.z)*1.19
	var d=Vector2(-sin(g.yaw),-cos(g.yaw))
	draw_colored_polygon(PackedVector2Array([origin+11*d,origin-8*d+d.orthogonal()*7,origin-4*d,origin-8*d-d.orthogonal()*7]),Color.WHITE)
	text(center.x-5,center.y-72,"N",12)
	panel(center.x-67,center.y+97,134,30)
	draw_string(title,center+Vector2(-67,118),"GULABPUR",HORIZONTAL_ALIGNMENT_CENTER,134,15,MINT)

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
		var target=route.last_target
		panel(24,258,381,120)
		text(38,283,"HP %d   %s" % [g.health,combat.weapon_id()],15,MINT)
		text(38,309,"Phase  "+combat.melee.State.keys()[combat.melee.state],15)
		text(38,333,route.last.get("surfaceType","-")+"  /  "+route.last.get("hitZone","-"),15,GOLD)
		if target:text(38,358,"NPC %d HP  /  %d hits  /  %s" % [target.health.hp,target.health.meleeHitsTaken,target.state],14)
		var pop=g.city.population
		var cfg=g.city.cfg
		panel(24,384,381,142)
		var stream=g.district
		text(38,508,"Detail %dm   Cells %d / %d   Released %d"%[stream.radius,stream.live.size(),stream.index.size(),stream.evictions],14,MINT)
		text(38,407,"Peds %d   Cars %d   Ring %d-%dm   Reused %d"%[pop.ped_count,pop.car_count,cfg.minSpawnRadius,cfg.maxSpawnRadius,pop.recycled],14,MINT)
		text(38,431,"Witness %dm   Report %.1fs   Heat %d"%[cfg.witnessRange,g.city.heat.left,g.city.heat.level],14)
		text(38,455,"F4 Rush    F5 Night    F7 Traffic",14)
		text(38,479,"F9 Chai    F10 Heat +1    F8 Close",14,GOLD)
		var impacts=g.city.impacts
		var hit=impacts.last
		var x=w-396
		var y=260
		panel(x,y,366,124)
		var v=impacts.test_vehicle if impacts.test_vehicle else hit.get("vehicle",g.car)
		if g.driving:v=g.car
		text(x+12,y+23,"VEHICLE  %3.0f km/h    %s"%[g.city.vehicle_velocity(v).length()*3.6,"MANUAL" if g.driving else ("AUTO BRAKE" if impacts.stops.has(v) else "AI / IDLE")],15,MINT)
		text(x+12,y+49,"Last  %3.1f km/h    %s    Tier %d"%[hit.get("kmh",0),hit.get("zone","-"),hit.get("tier",0)],14)
		text(x+12,y+75,"HP lost %d   Wall +%d   Brake %s"%[hit.get("loss",0),hit.get("wall_damage",0),"YES" if hit.get("auto_brake",false) else "NO"],14)
		text(x+12,y+103,"[  ]  %d km/h    F12  Launch test car"%impacts.cfg.presets[impacts.preset],14,GOLD)
	var heat=g.city.heat
	if heat.level>0:
		panel(w-268,166,238,42)
		var line="HEAT   %d / %d"%[heat.level,g.city.cfg.maxHeat]
		if heat.hidden>0:line+="    %.1fs"%(heat.cooldown()-heat.hidden)
		if heat.cornered>0:line="X   Surrender  /  Move away"
		text(w-249,193,line,16,PINK if heat.hidden==0 or sin(g.elapsed*9)>0 else GOLD,true)
	panel(w-268,26,238,134)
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
	draw_rect(Rect2(left+28,96,133,5),Color("504059"))
	draw_rect(Rect2(left+28,96,133*g.city.body.stamina/g.city.cfg.staminaMax,5),MINT)
	if not g.driving and g.pos.distance_to(g.city.stall.point)<=g.city.cfg.chaiRange:text(w/2-96,h-180,"E   CHAI   Rs %d"%g.city.cfg.chaiCost,17,MINT)
	text(left,124,"₹ "+str(g.cash),17,MINT)
	text(w-134,124,str(int(Engine.get_frames_per_second()))+" FPS",14)
	text(left,147,["LOW","MEDIUM","HIGH"][g.quality]+"    /    F2   GRAPHICS",12)
	radar(g)
	if not g.driving:weapons(g.combat,w,h)
	if g.driving:
		var condition=g.city.damage[g.car]
		panel(w-220,h-199,190,139)
		text(w-201,h-177,"Vehicle HP   %d / %d"%[ceili(condition.hp),condition.max_hp],14,MINT if condition.tier<2 else GOLD)
		text(w-201,h-150,("PATROL" if g.car==g.city.population.patrol else ("K A M R A Z" if g.chassis else "AUTO-RICKSHAW")),13,MINT)
		text(w-202,h-97,"%03d" % abs(g.speed*3.6),44,WHITE,true)
		text(w-91,h-98,"KM/H",14,GOLD)
		draw_rect(Rect2(w-201,h-83,151,6),Color("584051"))
		draw_rect(Rect2(w-201,h-83,151*abs(g.speed)/g.city.impacts.top_speed(),6),GOLD)
		if condition.active_damage:
			var lowest=condition.zone_hp.min()
			var zone=["Front","Rear","Left","Right"][condition.zone_hp.find(lowest)]
			panel(w-220,h-232,190,31)
			text(w-201,h-211,"%s %d   Engine %d"%[zone,ceili(lowest),ceili(condition.engine_hp)],14,GOLD)
		if condition.fire_countdown>0:text(w/2-135,h-188,"E   Exit before fire   %.1fs"%condition.fire_countdown,20,GOLD,true)
		elif condition.stall_seconds>0:text(w/2-118,h-188,"Restarting   %.1fs"%condition.stall_seconds,20,GOLD,true)
		elif condition.stalled or condition.engine_dead:text(w/2-138,h-188,"Engine disabled    E   Exit",20,GOLD,true)
		elif condition.fire>0:text(w/2-122,h-188,"E   BAIL OUT    %.1fs"%g.city.damage[g.car].fire,22,GOLD,true)
	var entry="Vehicle"
	if not g.driving:
		var nearby=g.nearest_vehicle()
		if nearby:entry="Car" if nearby.has_node("Body") else "Auto"
	var guide="WASD   Drive      SPACE   Brake      H   Horn      E   Exit      R   Reset" if g.driving else "WASD   Move      SHIFT   Sprint      SPACE   Jump      E   %s      R   Reset" % entry
	panel(w/2-298,h-64,596,42)
	text(w/2-278,h-37,guide,15)
	if g.notice_time>0:
		panel(w/2-213,h-178,426,45)
		text(w/2-194,h-149,g.notice,17,GOLD)
	var bill=g.city.respawn
	if bill.mode!="":
		draw_rect(Rect2(Vector2.ZERO,size),Color(.055,.04,.1,minf(1,bill.fade*2)))
		text(w/2-116,h/2,bill.mode,52,PINK,true)
		text(w/2-175,h/2+49,"%s   Rs %d"%[g.city.cfg.messages[bill.mode],bill.fee],18,GOLD)
	if g.paused:
		draw_rect(Rect2(Vector2.ZERO,size),Color("19152aaa"))
		panel(w/2-238,h/2-160,476,320)
		text(w/2-205,h/2-97,"EVENING SHIFT",31,GOLD,true)
		text(w/2-205,h/2-48,"Mouse   Look around       Wheel   Zoom",18)
		text(w/2-205,h/2-12,"F2   Graphics       F11   Fullscreen",18)
		text(w/2-205,h/2+24,"F3   Character     M   Sound "+("on" if g.sound else "off")+"",18)
		text(w/2-205,h/2+57,"F6   Advance one hour in game",16)
		text(w/2-205,h/2+97,"ESC   Resume             Q   Quit",20,MINT)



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
	panel(base-10,h-124,342,52)
	for i in 6:
		var x=base+i*54
		var chosen=c.selected==i
		panel(x,h-117,49,38,MINT if chosen else Color("383347"))
		text(x+5,h-103,str(i+1),11,DARK if chosen else WHITE)
		if c.slots[i]!="":bat_icon(Vector2(x+28,h-98),DARK if chosen else GOLD)
		else:draw_line(Vector2(x+21,h-97),Vector2(x+31,h-97),Color("82798e"),2)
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



