extends RefCounted
const Rest=preload("res://rest.gd")
const Moves=preload("res://net/gestures.gd")
const Motion=preload("res://motion.gd")
var idle=Motion.new()
var view
var g
var room
var net
var menu=false
var player_menu=false
var target=0
var field=LineEdit.new()
var history=[]
var nearby={}
var next_check=0

func _init(replicas):
	view=replicas
	g=view.g
	room=view.room
	net=room.social
	if g.hangouts:net.places=g.hangouts
	net.changed.connect(change)
	net.hint.connect(g.tell)
	net.message.connect(receive)
	g.hud.add_child(field)
	field.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	field.position=Vector2(26,g.hud.size.y-76)
	field.size=Vector2(520,42)
	field.max_length=96
	field.placeholder_text="Room chat     Enter to send    /    Esc to close"
	field.add_theme_font_override("font",g.hud.font)
	field.add_theme_font_size_override("font_size",17)
	field.text_submitted.connect(submit)
	field.hide()

func busy():
	return net.actions.has(room.me)

func riding():
	return net.actions.get(room.me,{}).get("kind","")=="ride"

func reset():
	menu=false
	player_menu=false
	submit("")
	g.player.scale=Vector3.ONE
	g.player.grip(false)
	next_check=0

func submit(line):
	field.release_focus()
	field.hide()
	field.clear()
	if not line.is_empty():net.say(line)

func receive(id,line):
	if room.safety and room.safety.is_blocked(id):return
	var original=line
	line=room.members[id].nick+"   "+line
	var lines=PackedStringArray()
	while g.hud.font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>476:
		var n=mini(55,line.length())
		while n>1 and g.hud.font.get_string_size(line.left(n),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>476:n-=1
		lines.append(line.left(n))
		line=line.substr(n)
	lines.append(line)
	history.append({"lines":lines,"text":original,"at":Time.get_ticks_msec()})
	if history.size()>6:history.pop_front()

func change(id,a,p,facing):
	next_check=0
	if id!=room.me:
		if view.replicas.has(id):
			var rig=view.replicas[id].rig
			rig.scale=Vector3.ONE
			rig.grip(false)
			rig.position=p
			rig.rotation=Vector3(0,facing,0)
		return
	menu=false
	player_menu=false
	g.combat.cancel()
	g.motion=Motion.new()
	g.pos=Vector3(p.x,0,p.z)
	g.ground=g.combat.floor_y(p)
	g.player.transform=Transform3D(Basis(Vector3.UP,facing),g.pos+Vector3.UP*g.ground)
	g.player.pose(idle,0)
	g.player.show()
	if g.driving:
		g.driving=false
		g.engine.stop()
		g.speed=0
	g.camera_update(0)

func nearest():
	var result={}
	var index=net.places.nearest(g.player.position,net)
	if index>=0:return {"cmd":"seat","index":index,"label":"Sit  /  "+net.places.seats[index].label}
	var best=3.32
	for id in view.replicas:
		if room.safety and room.safety.is_blocked(id):continue
		var r=view.replicas[id]
		if not r.driving:continue
		var rv=view.active_vehicle(id)
		if not is_instance_valid(rv):continue
		var distance=g.pos.distance_to(rv.position)
		if distance<best and absf(room.samples[id][15])<=net.BOARD_SPEED:
			best=distance
			result={"cmd":"ride","index":id,"label":"Ride with "+room.members[id].nick if net.vacancy(id) else "Car is full"}
	if result:return result
	# Online player proximity interaction (on foot, within REACH)
	var pbest=net.REACH
	for id in view.replicas:
		if room.safety and room.safety.is_blocked(id):continue
		var r=view.replicas[id]
		if r.driving or net.actions.has(id):continue
		var pd=g.player.position.distance_to(r.rig.position)
		if pd<pbest:
			pbest=pd
			result={"cmd":"player","index":id,"label":"Interact  /  "+room.members[id].nick}
	return result

func candidates():
	var list=[]
	for id in view.replicas:
		if room.safety and room.safety.is_blocked(id):continue
		var r=view.replicas[id]
		if not r.driving and not net.actions.has(id) and g.pos.distance_to(r.rig.position)<=net.REACH:
			list.append(id)
	list.sort_custom(func(a,b):return g.pos.distance_squared_to(view.replicas[a].rig.position)<g.pos.distance_squared_to(view.replicas[b].rig.position))
	return list

func pick(direction=0):
	var list=candidates()
	if list.is_empty():target=0
	elif target not in list or direction==0:target=list[0]
	else:target=list[posmod(list.find(target)+direction,list.size())]

func handle(e):
	if field.visible:
		if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:submit("")
		return true
	if e is InputEventMouseButton:
		if player_menu and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			var px=g.hud.size.x*.5-214
			var mp=e.position
			for i in 6:
				var r=Rect2(px+20+(i%2)*198,196+floori(i*.5)*46,188,38)
				if r.has_point(mp):
					do_player_action(i)
					return true
			for i in 3:
				var r2=Rect2(px+20+i*132,350,124,36)
				if r2.has_point(mp):
					do_player_safety(i)
					return true
			player_menu=false
			return true
		if menu and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			var mx=g.hud.size.x*.5-208
			var mp=e.position
			for i in net.EMOTES.size():
				var r=Rect2(mx+20+(i%2)*192,176+floori(i*.5)*48,181,40)
				if r.has_point(mp):
					menu=false
					if can_act() and (i!=5 or g.ground_clear()):net.send("emote",i)
					return true
			for i in net.PAIRS.size():
				var r2=Rect2(mx+20+(i%2)*192,366+floori(i*.5)*48,181,40)
				if r2.has_point(mp):
					menu=false
					if not target:g.tell("Stand near a friend on foot")
					elif can_act():net.send("pair",i,target)
					return true
		return busy() or menu or player_menu
	if not (e is InputEventKey and e.pressed and not e.echo):return false
	var key=e.keycode
	if net.pending and key in [KEY_Y,KEY_N]:
		if key==KEY_N:net.send("no",net.pending.ticket)
		elif net.pending.target==room.me and can_act():net.send("yes",net.pending.ticket)
		return true
	if key==KEY_Y:
		menu=false
		player_menu=false
		field.show()
		field.grab_focus()
		g.get_viewport().set_input_as_handled()
		return true
	if busy():
		var a=net.actions[room.me]
		if Rest.active(a):
			if key==KEY_L and a.kind=="emote" and not a.has("lie"):
				if g.ground_clear(true):net.send("lie")
			elif key in [KEY_E,KEY_C,KEY_L,KEY_SPACE,KEY_W,KEY_A,KEY_S,KEY_D]:net.send("rise")
		elif key in [KEY_E,KEY_Z,KEY_C]:net.send("stop")
		return key not in [KEY_ESCAPE,KEY_T,KEY_F2,KEY_M,KEY_F11]
	if g.driving or g.city.body.down:return false
	if player_menu:
		if key in [KEY_ESCAPE,KEY_E,KEY_B]:
			player_menu=false
			return true
		if key in [KEY_LEFT,KEY_RIGHT]:
			pick(1 if key==KEY_RIGHT else -1)
			return true
		if key>=KEY_1 and key<=KEY_6:
			do_player_action(key-KEY_1)
			return true
		if key==KEY_M:do_player_safety(0); return true
		if key==KEY_K:do_player_safety(1); return true
		if key==KEY_R:do_player_safety(2); return true
		return true
	# Direct one-press hotkeys for Dance (Z) and Sit (C)
	if key==KEY_Z:
		menu=false
		player_menu=false
		if can_act():net.send("emote",2)
		return true
	if key in [KEY_C,KEY_L]:
		menu=false
		if not can_act():return true
		if key==KEY_L:
			if g.ground_clear():net.send("emote",5)
		else:
			var index=net.places.nearest(g.player.position,net)
			if index>=0:net.send("seat",index)
			else:g.tell("Move closer to an open seat")
		return true
	if key==KEY_B:
		player_menu=false
		menu=not menu
		pick()
		return true
	if menu:
		if key in [KEY_ESCAPE,KEY_E]:
			menu=false
			return true
		if key in [KEY_LEFT,KEY_RIGHT]:pick(1 if key==KEY_RIGHT else -1)
		if key in [KEY_7,KEY_8,KEY_9,KEY_0]:
			menu=false
			if not target:g.tell("Stand near a friend on foot")
			elif can_act():net.send("pair",3 if key==KEY_0 else key-KEY_7,target)
			return true
		if key>=KEY_1 and key<=KEY_6:
			menu=false
			if can_act() and (key!=KEY_6 or g.ground_clear()):net.send("emote",key-KEY_1)
		return true
	if key==KEY_E:
		var option=nearest()
		if option:
			if option.cmd=="player":
				if can_act():
					target=option.index
					menu=false
					player_menu=true
				return true
			if can_act():net.send(option.cmd,option.index)
			return true
	return false

func do_player_action(idx:int):
	player_menu=false
	if idx<4:
		if not target or target not in view.replicas:
			g.tell("Move closer to a player on foot")
			return
		if can_act():net.send("pair",idx,target)
	elif idx==4:
		if can_act():net.send("emote",2)
	elif idx==5:
		if can_act():net.send("emote",0)

func do_player_safety(idx:int):
	if not target or not room.members.has(target):
		player_menu=false
		return
	var nick=room.members[target].nick
	if idx==0 and room.voice:
		var muted=not room.voice.is_peer_muted(target)
		room.voice.set_peer_muted(target,muted)
		g.tell(("Muted " if muted else "Unmuted ")+nick)
	elif idx==1 and room.safety:
		var blocked=not room.safety.is_blocked(target)
		room.safety.set_blocked(target,blocked)
		g.tell(("Blocked " if blocked else "Unblocked ")+nick)
		if blocked:player_menu=false
	elif idx==2 and room.safety:
		room.safety.submit_report(target,0,"Reported from player interaction")
		player_menu=false

func can_act():
	if g.motion.jump_time>=0 or g.combat.action!="" or g.city.body.down or g.driving:
		g.tell("Stand still on foot to interact")
		return false
	return true

# Run after every remote vehicle has been interpolated. A passenger uses the
# driver's exact rendered chassis transform, without a second smoothing pass.
func update(dt):
	var time=Time.get_ticks_msec()
	if time>next_check:
		next_check=time+130
		if net.pending or g.city.respawn.mode!="":
			menu=false
			player_menu=false
		if (menu or player_menu) and target not in candidates():
			pick()
			if not target:player_menu=false
		nearby=nearest() if not busy() and not g.driving else {}
	var clock=net.now()
	for id in net.actions:
		var a=net.actions[id]
		var local=id==room.me
		if not local and not view.replicas.has(id):continue
		var h=g.player if local else view.replicas[id].rig
		var tag=view.own_tag if local else view.replicas[id].label
		var shade=g.shadow if local else view.replicas[id].shadow
		if a.kind=="ride":
			if a.driver!=room.me and not view.replicas.has(a.driver):continue
			var vehicle=g.car if a.driver==room.me else view.active_vehicle(a.driver)
			if not is_instance_valid(vehicle):continue
			var seat=net.CAR_SEATS[a.index]
			var body=g.chassis if a.driver==room.me else view.active_body(a.driver)
			h.global_transform=body.global_transform*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.89),seat-Vector3.UP*(.888*.89))
			if local:
				g.pos=vehicle.position
				g.yaw=vehicle.rotation.y
				g.ground=0.
				if not g.studio:g.camera_update(0)
			var gap=maxf(.25,vehicle.position.distance_to(g.cam.global_position)*.038)
			tag.position=vehicle.position+Vector3.UP*(2.32+gap*a.index)
			tag.pixel_size=clampf(tag.position.distance_to(g.cam.global_position)*.00068,.0012,.012)
			shade.hide()
		else:
			if a.kind=="seat" and net.places.get_seat(a.index):
				a.pos.y=net.places.seats[a.index].pos.y
			h.transform=Transform3D(Basis(Vector3.UP,a.yaw),a.pos)
			var height=2.04
			if a.kind=="seat":height=1.73
			elif a.kind=="emote" and a.index==5:height=1.29
			tag.position=h.position+Vector3.UP*height
			tag.pixel_size=clampf(tag.position.distance_to(g.cam.global_position)*.00074,.0012,.012)
			shade.position=h.position+Vector3.UP*.025
		h.visible=local or h.global_position.distance_squared_to(g.pos)<2500
		if h.visible:
			h.pose(idle,dt)
			Moves.animate(h,a,clock,net.places)
			if Rest.active(a):
				var y=h.skel.get_bone_global_pose(h.bone_ids.Head).origin.y*h.skel_scale
				tag.position=h.position+Vector3.UP*(y+.43)
				shade.position=h.position+Vector3.UP*.025

func guide():
	if field.visible:return ""
	if busy():
		var a=net.actions[room.me]
		if a.kind=="ride":
			var driver=room.members.get(a.driver,{}).get("nick","Driver")
			return "Riding with "+driver+"       E   Leave when stopped       Y   Chat"
		if a.kind=="pair":return net.PAIRS[a.index]+"       E   End together       Y   Room chat"
		if Rest.active(a) and a.kind=="emote" and not a.has("lie"):return "L   Lie down       E   Stand up       Y   Room chat"
		return "E   Stand up / Stop       Y   Room chat       Mouse   Look around"
	if g.driving:
		var count=1
		for a in net.actions.values():
			if a.get("driver",0)==room.me:count+=1
		return "W  Gas   S  Brake/Rev   A/D  Steer   SPACE  Handbrake   E  Exit   Y  Chat   T  Reset   Seats %d/4"%count
	if nearby:return "E   "+nearby.label+"        B   Social        Y   Chat        O   Voice"
	return "WASD   Move     SHIFT   Run     SPACE   Jump     B   Social     Y   Chat     O   Voice"

func guide_items():
	if field.visible:return []
	if busy():
		var a=net.actions[room.me]
		if a.kind=="ride":
			return [["E","Leave car"],["Y","Chat"],["O","Voice"]]
		if a.kind=="pair":
			return [["E","End pair"],["Y","Chat"],["O","Voice"]]
		if Rest.active(a):return Rest.guide(a)+[["Y","Chat"],["O","Voice"]]
		return [["E","Stand up"],["Y","Chat"],["O","Voice"]]
	if g.driving:
		return [["W/S","Gas/Brk/Rev"],["A/D","Steer"],["SPACE","Handbrk"],["H","Horn"],["E","Exit"],["Y","Chat"],["T","Reset"]]
	var rows=[["WASD","Move"],["SHIFT","Run"],["SPACE","Jump"],["Z","Dance"],["C","Furniture"],["L","Ground sit"]]
	if nearby and nearby.cmd=="seat":rows[4][1]=net.places.seats[nearby.index].label
	elif nearby:rows.append(["E",nearby.label.left(13)])
	rows.append(["B","Social"])
	rows.append(["Y","Chat"])
	rows.append(["O","Voice"])
	rows.append(["T","Reset"])
	return rows

func draw(h,w,height):
	if g.paused:return
	var chat_x=196 if h.guide_showing() else 26
	var y=height-92
	for i in range(history.size()-1,-1,-1):
		var msg=history[i]
		if not field.visible and Time.get_ticks_msec()-msg.at>8500:break
		var lines=msg.lines
		y-=lines.size()*21+11
		if y<305:break
		h.panel(chat_x,y,502,lines.size()*21+8)
		for j in lines.size():h.text(chat_x+12,y+20+21*j,lines[j],16,h.MINT if j==0 else h.WHITE)
	if net.pending and room.safety and room.safety.is_blocked(net.pending.get("sender",0)):
		net.send("no",net.pending.ticket)
		net.pending={}
	if net.pending:
		var invite=net.pending
		var incoming=invite.target==room.me
		var name=room.members.get(invite.sender if incoming else invite.target,{}).get("nick","Player")
		var label=net.PAIRS[invite.index]+" with "+name
		var seconds=ceili(maxf(0,invite.expires-net.now())*.001)
		h.panel(w*.5-219,67,438,84)
		h.text(w*.5-198,98,label,19,h.GOLD,true)
		h.text(w*.5-198,130,"Y   Accept        N   Decline" if incoming else "Waiting for reply        N   Cancel",16,h.MINT)
		h.text(w*.5+151,130,"%d s"%seconds,16)
		return
	if player_menu and target and room.members.has(target) and view.replicas.has(target):
		var px=w*.5-214
		var pinfo=room.members[target]
		var dist_m=g.pos.distance_to(view.replicas[target].rig.position)
		var char_name=preload("res://hero.gd").NAMES[clampi(int(pinfo.get("character",0)),0,1)]
		var muted=room.voice and room.voice.is_peer_muted(target)
		var blocked=room.safety and room.safety.is_blocked(target)
		h.panel(px,118,428,312)
		h.text(px+22,154,pinfo.nick,22,h.GOLD,true)
		h.text(px+22,178,"%s   •   %.1f m   •   %s"%[char_name,dist_m,room.latency(target)],14,h.MINT)
		if candidates().size()>1:h.text(px+304,154,"<  Switch  >",13,h.MINT)
		var labels=["Handshake","Hug","High-five","Fist bump","Dance","Wave"]
		for i in 6:
			var bx=px+20+(i%2)*198
			var by=196+floori(i*.5)*46
			h.panel(bx,by,188,38,Color("233e47") if i<4 else Color("32374d"))
			h.text(bx+12,by+25,str(i+1),15,h.MINT,true)
			h.text(bx+42,by+25,labels[i],16,h.WHITE)
		h.panel(px+20,350,124,36,Color("3c334f") if not muted else Color("6e2b42"))
		h.text(px+32,374,"M  "+("Unmute" if muted else "Mute"),14,h.WHITE)
		h.panel(px+152,350,124,36,Color("3c334f") if not blocked else Color("7d2438"))
		h.text(px+164,374,"K  "+("Unblock" if blocked else "Block"),14,h.WHITE)
		h.panel(px+284,350,124,36,Color("4f2933"))
		h.text(px+298,374,"R  Report",14,h.PINK)
		h.text(px+22,412,"Click or press key    •    Esc / E   Close",13,h.MINT)
		return
	if nearby and nearby.get("cmd","")=="player" and not menu and not player_menu:
		var pname=room.members.get(nearby.index,{}).get("nick","Player")
		var label="E   Interact with "+pname
		var pw=maxf(250.0,label.length()*10.2+40.0)
		h.panel(w*.5-pw*.5,height-154,pw,40)
		h.text(w*.5-pw*.5+20,height-128,label,16,h.MINT,true)
	if not menu:return
	var x=w*.5-208
	h.panel(x,121,416,405)
	h.text(x+22,158,"QUICK EMOTES",20,h.GOLD,true)
	for i in net.EMOTES.size():
		var left=x+20+(i%2)*192
		var top=176+floori(i*.5)*48
		h.panel(left,top,181,40,Color("32374d"))
		h.text(left+14,top+26,str(i+1),16,h.MINT,true)
		h.text(left+52,top+26,net.EMOTES[i],17)
	h.text(x+22,348,"TOGETHER",17,h.GOLD,true)
	var contact=room.members.get(target,{}).get("nick","Move closer")
	h.text(x+173,348,"<  "+contact+"  >" if target else contact,16,h.MINT)
	for i in net.PAIRS.size():
		var left=x+20+(i%2)*192
		var top=366+floori(i*.5)*48
		h.panel(left,top,181,40,Color("233e47"))
		h.text(left+14,top+26,str((i+7)%10),16,h.MINT,true)
		h.text(left+52,top+26,net.PAIRS[i],17,h.WHITE if target else Color("92a6b6"))
	h.text(x+22,497,"Z  Dance    C  Seat    L  Ground    B  Close",14,h.MINT)

