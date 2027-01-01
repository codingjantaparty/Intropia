extends Control
signal solo
const Avatar=preload("res://net/avatar.gd")
const Hero=preload("res://hero.gd")
const PREVIEWS=preload("res://assets/Characters/appearance_previews.png")
# Cheek colors sampled from the five rows of the portrait sheet.
const SWATCHES=[
	["ffb392","ffcba3","ffa579","e1845e","a55c41"],
	["ffbaa2","ffd3b4","ffac86","e58968","a85f47"],
	["ffc8a0","ffe4b2","ffb984","f19265","af6444"],
]
const INK=Color("131418")
const TILE=Color("1c1e24")
const LINE=Color("2e313b")
const MUTED=Color("9297a5")
const WHITE=Color("f2ece1")
const MINT=Color("7bc7a0")
const GOLD=Color("d8b46d")
var room
var ping_labels={}
var page
var stage
var portrait
var actor
var motion=preload("res://motion.gd").new()
var heavy=SystemFont.new()
var regular=SystemFont.new()
var heading=SystemFont.new()
var choice=Vector3i.ZERO
var character=0
var player_buttons=[]
var hair_label
var hair_choices=[0,0,0]
var female_model=1
var model_picker:Control
var model_name:Label
var preview_camera:Camera3D
var zoom_button:Button
var close_up=false
var outfit_label:Label
var hair_buttons=[]
var tone_buttons=[]
var appearance_controls=[]
var joining=false
var mode=0 # 0 = Online Server, 1 = Host LAN, 2 = Join IP
var server_cfg={"ws_url":"","health_url":"","default_room":"Dublin"}
var health_req:HTTPRequest
var rooms_req:HTTPRequest
var health_label="Checking server..."
var max_online_players=50
var active_rooms=[]
var rooms_box:Control
var server_header:Label
var nick=Hero.NAMES[0]
var address=""
var room_title="O'Connell Street"
var port="27960"
var input_name
var input_target
var input_port
var status
var turning=false
var target_angle=PI-.39
var ips=[]

func box(c,border=Color.TRANSPARENT,radius=4):
	var b=StyleBoxFlat.new()
	b.bg_color=c
	b.set_corner_radius_all(radius)
	if border!=Color.TRANSPARENT:
		b.border_color=border
		b.set_border_width_all(1)
	return b

func put(parent,node,x,y,w,h):
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func rule(parent,x,y,w,h=1,c=LINE):
	var r=ColorRect.new()
	r.color=c
	r.mouse_filter=MOUSE_FILTER_IGNORE
	return put(parent,r,x,y,w,h)

func panel(parent,x,y,w,h,c,border=Color.TRANSPARENT,radius=4):
	var p=Panel.new()
	p.add_theme_stylebox_override("panel",box(c,border,radius))
	p.mouse_filter=MOUSE_FILTER_IGNORE
	return put(parent,p,x,y,w,h)

func font(node,size_pt,bold):
	node.add_theme_font_override("font",heavy if bold else regular)
	node.add_theme_font_size_override("font_size",size_pt)

func text(parent,str_value,x,y,w,h,sz,color=WHITE,bold=false,align=0):
	var l=Label.new()
	font(l,sz,bold)
	l.text=str_value
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment=align
	l.add_theme_color_override("font_color",color)
	l.clip_text=true
	l.mouse_filter=MOUSE_FILTER_IGNORE
	return put(parent,l,x,y,w,h)

func button(parent,value,x,y,w,h,action,bg=TILE,fg=WHITE,sz=15,border=Color.TRANSPARENT):
	var b=Button.new()
	b.text=value
	font(b,sz,true)
	b.add_theme_stylebox_override("normal",box(bg,border,4))
	b.add_theme_stylebox_override("hover",box(bg.lightened(.08) if bg.a>0.05 else Color(1,1,1,.06),border,4))
	b.add_theme_stylebox_override("pressed",box(bg.darkened(.1) if bg.a>0.05 else Color(1,1,1,.12),border,4))
	b.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,GOLD,4))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(state,fg)
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.pressed.connect(action)
	return put(parent,b,x,y,w,h)

func field(value,hint,x,y,w,limit):
	var f=LineEdit.new()
	font(f,16,false)
	f.text=value
	f.max_length=limit
	f.placeholder_text=hint
	f.select_all_on_focus=true
	f.add_theme_color_override("font_color",WHITE)
	f.add_theme_color_override("font_placeholder_color",MUTED.darkened(.18))
	f.add_theme_color_override("caret_color",GOLD)
	for state in ["normal","focus"]:
		var style=box(TILE,GOLD if state=="focus" else LINE,4)
		style.content_margin_left=14
		style.content_margin_right=12
		f.add_theme_stylebox_override(state,style)
	f.text_submitted.connect(func(_s):connect_room())
	return put(page,f,x,y,w,46)

func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	regular.font_names=PackedStringArray(["Segoe UI","Arial"])
	regular.font_weight=450
	heavy.font_names=regular.font_names
	heavy.font_weight=650
	heading.font_names=PackedStringArray(["Georgia","Cambria","Times New Roman","Segoe UI"])
	heading.font_weight=700
	var bg=ColorRect.new()
	bg.color=INK
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stage=put(self,Control.new(),0,0,1280,720)
	stage.clip_contents=true
	resized.connect(fit)
	fit()
	put(stage,preload("res://net/skyline.gd").new(),0,0,752,488)
	# Soft vertical seam dividing showcase and classic lobby panel.
	rule(stage,751,0,1,720,LINE)
	make_preview()
	var logo=text(stage,ProjectSettings.get_setting("application/config/name").to_upper(),42,26,340,56,42,WHITE,true)
	logo.add_theme_font_override("font",heading)
	rule(stage,44,86,44,2,GOLD)
	text(stage,"SOCIAL ISLAND",98,74,260,24,11,WHITE.darkened(.08),true)

	panel(stage,29,112,170,222,Color("131418e0"),Color("ffffff25"),8)
	text(stage,"CHARACTER",42,124,140,22,11,WHITE,true)
	for i in 2:
		var pick=button(stage,Hero.NAMES[i],42,151+i*46,144,40,select_gender.bind(i),TILE,WHITE,14,LINE)
		player_buttons.append(pick)
		appearance_controls.append(pick)
	text(stage,"OUTFIT",42,254,144,22,11,WHITE,true)
	panel(stage,42,281,144,40,Color(INK.r,INK.g,INK.b,.9),LINE)
	outfit_label=text(stage,"",72,281,84,40,14,WHITE,true,1)
	for s in [-1,1]:
		appearance_controls.append(button(stage,"‹" if s<0 else "›",42 if s<0 else 154,281,32,40,cycle.bind(0,s),Color.TRANSPARENT,GOLD,20))
	model_picker=panel(stage,29,341,170,84,Color("131418e0"),Color("ffffff25"),8)
	text(model_picker,"FEMALE MODEL",13,5,144,22,11,WHITE,true)
	panel(model_picker,13,31,144,40,Color(INK.r,INK.g,INK.b,.9),LINE)
	model_name=text(model_picker,"",45,31,80,40,14,WHITE,true,1)
	for s in [-1,1]:
		appearance_controls.append(button(model_picker,"‹" if s<0 else "›",13 if s<0 else 125,31,32,40,cycle_model,Color.TRANSPARENT,GOLD,20))
	panel(stage,590,435,120,36,Color(INK.r,INK.g,INK.b,.82))
	text(stage,"Drag to rotate",590,435,120,36,12,WHITE,false,1)
	zoom_button=button(stage,"Close-up",42,435,144,36,toggle_zoom,TILE,GOLD,14,LINE)
	make_picker()
	refresh_character()
	if FileAccess.file_exists("res://config/server_config.json"):
		var parsed=JSON.parse_string(FileAccess.get_file_as_string("res://config/server_config.json"))
		if parsed is Dictionary:server_cfg=parsed
	room_title=str(server_cfg.get("default_room","Island"))
	if str(server_cfg.get("ws_url","")).is_empty():mode=1
	health_req=HTTPRequest.new()
	add_child(health_req)
	health_req.request_completed.connect(_on_health)
	rooms_req=HTTPRequest.new()
	add_child(rooms_req)
	rooms_req.request_completed.connect(_on_rooms)
	probe_server()
	for ip in IP.get_local_addresses():
		if ip.count(".")==3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			if ip.begins_with("192.168."):ips.push_front(ip)
			else:ips.append(ip)
	ips.append("127.0.0.1")
	show_menu()

func fit():
	var k=minf(size.x/1280.,size.y/720.)
	stage.scale=Vector2.ONE*k
	stage.position=(size-Vector2(1280,720)*k)*.5

func make_picker():
	panel(stage,0,488,751,232,INK,Color.TRANSPARENT,0)
	rule(stage,0,488,751,1,LINE)
	hair_label=text(stage,"",42,496,240,22,11,MUTED,true)
	text(stage,"SKIN TONE",42,630,240,22,11,MUTED,true)
	for i in Avatar.options(0,1).size():
		var pick=option_button(1,i,524,100)
		var image=TextureRect.new()
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter=MOUSE_FILTER_IGNORE
		var atlas=AtlasTexture.new()
		atlas.atlas=PREVIEWS
		atlas.filter_clip=true
		image.texture=atlas
		var backdrop=panel(pick,2,2,99,70,Color("888291"),Color.TRANSPARENT,3)
		put(backdrop,image,0,0,99,70)
		hair_buttons.append({"button":pick,"backdrop":backdrop,"image":image})
	for i in Avatar.SKIN.size():
		var pick=option_button(2,i,657,46)
		var swatch=panel(pick,12,9,28,28,WHITE,Color("ffffff44"),14)
		tone_buttons.append({"button":pick,"swatch":swatch})

func option_button(field_id,index,y,h):
	var pick=button(stage,"",0,y,100,h,choose.bind(field_id,index),TILE,WHITE,14,LINE)
	pick.toggle_mode=true
	for state in ["normal","hover","pressed","hover_pressed"]:
		var selected=state in ["pressed","hover_pressed"]
		var bg=GOLD if selected else TILE
		var hover=state.begins_with("hover")
		var style=box(bg.lightened(.09) if hover else bg,GOLD if hover or selected else LINE,5)
		if field_id==1:style.content_margin_top=72
		else:style.content_margin_left=35
		pick.add_theme_stylebox_override(state,style)
	pick.add_theme_color_override("font_pressed_color",INK)
	pick.add_theme_color_override("font_hover_pressed_color",INK)
	appearance_controls.append(pick)
	return pick

func make_preview():
	var view=SubViewport.new()
	view.size=Vector2i(752,488)
	view.transparent_bg=true
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	var frame=put(stage,SubViewportContainer.new(),0,0,752,488)
	frame.add_child(view)
	frame.mouse_default_cursor_shape=CURSOR_DRAG
	frame.gui_input.connect(spin)
	var cam=Camera3D.new()
	preview_camera=cam
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=2.17
	cam.environment=Environment.new()
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color=Color("ffefe5")
	cam.environment.ambient_light_energy=.68
	view.add_child(cam)
	cam.position=Vector3(0,.922,4)
	for i in 2:
		var light=DirectionalLight3D.new()
		view.add_child(light)
		light.rotation_degrees=Vector3(-34,[36,150][i],0)
		light.light_energy=[1.20,1.4][i]
		light.light_color=Color("fff1e4" if i==0 else "ffb579")
	actor=Hero.new(character)
	view.add_child(actor)
	actor.rotation.y=target_angle
	Avatar.apply(actor,choice)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	portrait=view

func spin(e):
	if e is InputEventMouseButton and e.button_index==1:turning=e.pressed
	if turning and e is InputEventMouseMotion:target_angle+=e.relative.x*.013

func toggle_zoom():
	set_close_up(not close_up)

func set_close_up(enabled:bool):
	close_up=enabled
	zoom_button.text="Full body" if close_up else "Close-up"

func _process(dt):
	if not visible:return
	for id in ping_labels:ping_labels[id].text=room.latency(id)
	actor.rotation.y=lerp_angle(actor.rotation.y,target_angle,1-exp(-dt*12))
	var zoom=1-exp(-dt*15)
	preview_camera.size=lerpf(preview_camera.size,0.595 if close_up else 2.17,zoom)
	preview_camera.position.y=lerpf(preview_camera.position.y,[1.615,1.455,1.485][character] if close_up else 0.922,zoom)
	actor.pose(motion,dt)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):turning=false

func mark_option(pick:Button,selected:bool):
	pick.set_pressed_no_signal(selected)
	pick.add_theme_stylebox_override("disabled",pick.get_theme_stylebox("pressed" if selected else "normal"))
	pick.add_theme_color_override("font_disabled_color",INK if selected else WHITE)
	pick.add_theme_color_override("font_focus_color",INK if selected else WHITE)

func refresh_options():
	outfit_label.text=Avatar.options(character,0)[choice.x]
	hair_label.text=["HAIRSTYLE","HAIR / HAT","HAIR COLOUR"][character]
	var names=Avatar.options(character,1)
	var cell=Vector2(PREVIEWS.get_size())/Vector2(Avatar.hair_column(Hero.MODELS.size()),Avatar.SKIN.size())
	for i in hair_buttons.size():
		var tile=hair_buttons[i]
		var pick=tile.button
		pick.visible=i<names.size()
		if not pick.visible:continue
		var width=678/names.size()
		pick.position.x=42+i*width
		pick.size.x=width-10
		pick.text=names[i]
		mark_option(pick,i==choice.y)
		tile.backdrop.get_theme_stylebox("panel").bg_color=Color("e6be91") if i==choice.y else Color("888291")
		tile.backdrop.size.x=pick.size.x-4
		tile.image.size.x=tile.backdrop.size.x
		var column=i+Avatar.hair_column(character)
		tile.image.texture.region=Rect2(Vector2(column,choice.z)*cell,cell)
	for i in tone_buttons.size():
		var tile=tone_buttons[i]
		tile.button.position.x=42+136*i
		tile.button.size.x=124
		tile.button.text=Avatar.options(character,2)[i]
		mark_option(tile.button,i==choice.z)
		tile.swatch.get_theme_stylebox("panel").bg_color=Color(SWATCHES[character][i])

func refresh_character():
	model_picker.visible=character!=0
	model_name.text="Zoya" if character==Hero.ZOYA else "Classic"
	refresh_options()
	for i in 2:
		var on=mini(character,1)==i
		var pick=player_buttons[i]
		var bg=GOLD if on else Color(INK.r,INK.g,INK.b,0.72)
		var bdr=GOLD if on else LINE
		pick.add_theme_stylebox_override("normal",box(bg,bdr,4))
		pick.add_theme_stylebox_override("hover",box(bg.lightened(.08),GOLD if on else MUTED,4))
		pick.add_theme_stylebox_override("pressed",box(bg.darkened(.1),bdr,4))
		for state in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
			pick.add_theme_color_override(state,INK if on else WHITE)
		pick.add_theme_stylebox_override("disabled",box(bg,bdr,4))

func probe_server():
	var url=str(server_cfg.get("health_url",""))
	if url.is_empty():return
	if is_instance_valid(health_req) and health_req.get_http_client_status()==HTTPClient.STATUS_DISCONNECTED:
		health_req.request(url,[],HTTPClient.METHOD_GET)
	var rurl=str(server_cfg.get("rooms_url",""))
	if rurl.is_empty() and url.ends_with("/health"):
		rurl=url.trim_suffix("/health")+"/rooms"
	if not rurl.is_empty() and is_instance_valid(rooms_req) and rooms_req.get_http_client_status()==HTTPClient.STATUS_DISCONNECTED:
		rooms_req.request(rurl,[],HTTPClient.METHOD_GET)

func _on_health(result,code,_headers,body):
	if result==HTTPRequest.RESULT_SUCCESS and code==200:
		var data=JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("ok",false):
			var n=int(data.get("players",0))
			max_online_players=maxi(20,int(data.get("maxPlayersPerRoom",50)))
			health_label="● Online · %d playing"%n
			if mode==0 and is_instance_valid(server_header):
				server_header.text="MULTIPLAYER  ·  UP TO %d PLAYERS"%max_online_players
			if mode==0 and is_instance_valid(status) and not room.online and not room.peer:
				status.text=health_label
				status.add_theme_color_override("font_color",MINT)
			return
	health_label="Server waking up — click Play Online"
	if mode==0 and is_instance_valid(status) and not room.online and not room.peer:
		status.text=health_label

func _on_rooms(result,code,_headers,body):
	if result==HTTPRequest.RESULT_SUCCESS and code==200:
		var data=JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("rooms") is Array:
			active_rooms=data.rooms
			render_active_rooms()
			return

func render_active_rooms():
	if not is_instance_valid(rooms_box):return
	for c in rooms_box.get_children():c.queue_free()
	if active_rooms.is_empty():
		var empty=text(rooms_box,"No live rooms right now — start one below.",14,18,404,40,13,MUTED,false,1)
		empty.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		return
	var shown=mini(active_rooms.size(),2)
	for i in shown:
		var rm=active_rooms[i]
		var rtitle=str(rm.get("title","Dublin"))
		var rcount=int(rm.get("players",0))
		var rlimit=int(rm.get("limit",max_online_players))
		var ry=8+i*35
		text(rooms_box,rtitle,14,ry,220,28,14,WHITE,true)
		text(rooms_box,"%d / %d"%[rcount,rlimit],236,ry,76,28,13,MUTED,false,2)
		button(rooms_box,"Join",328,ry,88,28,join_existing_room.bind(rtitle),Color.TRANSPARENT,GOLD,13,GOLD)
		if i==0 and shown>1:rule(rooms_box,14,41,404,1,LINE)

func join_existing_room(rtitle:String):
	remember()
	room_title=rtitle
	if is_instance_valid(input_target):input_target.text=rtitle
	connect_room()

func select_gender(index:int):
	select_player(0 if index==0 else female_model)

func cycle_model():
	select_player(1 if female_model==Hero.ZOYA else Hero.ZOYA)

func select_player(char_id):
	var target=clampi(int(char_id),0,Hero.MODELS.size()-1)
	if room.peer or room.online or character==target:return
	var old_default=Hero.NAMES[character]
	var new_default=Hero.NAMES[target]
	if is_instance_valid(input_name) and input_name.text==old_default:
		nick=new_default
		input_name.text=nick
	hair_choices[character]=choice.y
	character=target
	if character!=0:female_model=character
	choice.y=hair_choices[character]
	set_close_up(false)
	var angle=actor.rotation.y
	actor.hide()
	actor.queue_free()
	actor=Hero.new(character)
	portrait.add_child(actor)
	actor.rotation.y=angle
	refresh_character()
	Avatar.apply(actor,choice)

func cycle(i,s):
	choose(i,posmod(choice[i]+s,Avatar.options(character,i).size()))

func choose(i,index):
	if room.peer or room.online:return
	choice[i]=index
	set_close_up(i!=0)
	refresh_options()
	Avatar.apply(actor,choice)

func clear_page(locked):
	ping_labels.clear()
	if page:
		page.hide()
		page.queue_free()
	page=put(stage,Control.new(),752,0,528,720)
	var fill=ColorRect.new()
	fill.color=INK
	put(page,fill,0,0,528,720)
	for a in appearance_controls:a.disabled=locked
	turning=false

func remember():
	if not is_instance_valid(input_name):return
	nick=input_name.text.strip_edges()
	if is_instance_valid(input_port):port=input_port.text.strip_edges()
	if is_instance_valid(input_target):
		if mode==2:address=input_target.text.strip_edges()
		else:room_title=input_target.text.strip_edges()

func tab(new_mode):
	remember()
	mode=int(new_mode)
	joining=mode==2
	if mode==0:probe_server()
	show_menu()

func show_menu(message=""):
	clear_page(false)
	server_header=text(page,"MULTIPLAYER  ·  UP TO %d PLAYERS"%(max_online_players if mode==0 else 20),52,48,424,22,11,GOLD,true)
	var head=text(page,"City Lobby",52,70,424,58,42,WHITE,true)
	head.add_theme_font_override("font",heading)
	rule(page,52,144,424,1,LINE)
	# Minimal underline tab bar.
	var tab_labels=["Play Online","Host LAN","Join IP"]
	for i in 3:
		var active=mode==i
		var tx=52+i*141
		button(page,tab_labels[i],tx,158,136,40,tab.bind(i),Color.TRANSPARENT,WHITE if active else MUTED,14)
		if active:rule(page,tx+12,198,112,2,GOLD)
	rule(page,52,200,424,1,LINE)
	if mode==0:
		input_port=null
		text(page,"DISPLAY NAME",52,226,424,22,11,MUTED,true)
		input_name=field(nick,"Your name",52,250,424,16)
		text(page,"ROOM NAME  ·  MATCH FRIENDS",52,312,424,22,11,MUTED,true)
		input_target=field(room_title,"Island",52,336,424,26)
		text(page,"LIVE ROOMS",52,400,140,24,11,MUTED,true)
		status=text(page,message if message else health_label,164,400,236,24,12,GOLD if message else MINT,false,2)
		button(page,"Refresh",408,399,68,26,probe_server,Color.TRANSPARENT,GOLD,12)
		rooms_box=panel(page,52,428,424,80,TILE,LINE,4)
		render_active_rooms()
		button(page,"Play Online",52,534,424,52,connect_room,GOLD,INK,17)
	else:
		rooms_box=null
		text(page,"DISPLAY NAME",52,232,424,22,11,MUTED,true)
		input_name=field(nick,"Your name",52,256,424,16)
		text(page,"HOST IP ADDRESS" if joining else "ROOM NAME",52,324,295,22,11,MUTED,true)
		text(page,"UDP PORT",366,324,110,22,11,MUTED,true)
		input_target=field(address if joining else room_title,"192.168.1.10" if joining else "O'Connell Street",52,348,300,64 if joining else 26)
		input_port=field(port,"27960",366,348,110,5)
		status=text(page,message if message else ("Enter the address your host shared." if joining else "Share your address after creating the room."),52,418,424,48,13,GOLD if message else MUTED)
		status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button(page,"Join Room" if joining else "Create Room",52,534,424,52,connect_room,GOLD,INK,17)
	button(page,"Play Solo",52,606,274,48,play_solo,TILE,WHITE,15,LINE)
	button(page,"Terms & Rules",340,606,136,48,show_rules,Color.TRANSPARENT,MUTED,13,LINE)

func show_rules(pending_connect=false):
	clear_page(false)
	text(page,"SAFETY & PRIVACY",52,48,424,22,11,GOLD,true)
	var rhead=text(page,"Terms & Rules",52,70,424,56,38,WHITE,true)
	rhead.add_theme_font_override("font",heading)
	rule(page,52,138,424,1,LINE)
	panel(page,52,154,424,330,TILE,LINE,4)
	var body=text(page,room.safety.RULES_TEXT,68,168,392,302,14,WHITE.darkened(.04))
	body.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if room.safety.requires_age_gate():
		text(page,"18+ Age Gate: Confirm you are 18 or older to continue.",52,498,424,32,13,GOLD)
		var accept_adult=func():
			room.safety.age_confirmed=true
			room.safety.rules_accepted=true
			if pending_connect:connect_room()
			else:show_menu("Rules accepted")
		button(page,"I am 18+ & Agree",52,536,424,52,accept_adult,GOLD,INK,16)
	else:
		var accept=func():
			room.safety.rules_accepted=true
			if pending_connect:connect_room()
			else:show_menu("Rules accepted")
		button(page,"I Agree",52,534,424,52,accept,GOLD,INK,17)
	button(page,"Back",52,606,424,48,func():show_menu(),TILE,WHITE,15,LINE)

func play_solo():
	remember()
	solo.emit()

func connect_room():
	if room.peer or room.online:return
	remember()
	nick=room.clean(nick,16)
	if nick.is_empty():return show_menu("Enter a display name.")
	if room.safety.contains_private_info(nick):return show_menu("Display name cannot include phone, email, or IP.")
	if not room.safety.can_enter_multiplayer():return show_rules(true)
	var person={"nick":nick,"look":choice,"character":character}
	if mode==0:
		var url=str(server_cfg.get("ws_url",""))
		if url.is_empty():return show_menu("No online server URL configured.")
		if room_title.is_empty():room_title="Island"
		var err=room.join_online(url,room_title,person)
		if err!=OK:return show_menu("Could not connect to online server.")
		clear_page(true)
		var chead=text(page,"Connecting...",52,240,424,56,34,WHITE,true)
		chead.add_theme_font_override("font",heading)
		text(page,"Room: "+room_title,52,306,424,30,15,GOLD)
		button(page,"Cancel",52,390,424,48,room.leave,TILE,WHITE,15,LINE)
		return
	if not port.is_valid_int() or int(port)<1024 or int(port)>65535:return show_menu("Use a UDP port from 1024 to 65535.")
	if joining and address.contains(":") and address.count(":")==1:
		port=address.get_slice(":",1)
		address=address.get_slice(":",0)
		if not port.is_valid_int() or int(port)<1024 or int(port)>65535:return show_menu("Check the port in the address.")
	if joining and not address.is_valid_ip_address() and address!="localhost":return show_menu("Enter the host IP address, such as 192.168.1.10.")
	if not joining and room_title.is_empty():return show_menu("Give your room a name.")
	var err=room.join(address,int(port),person) if joining else room.host(int(port),room_title,person)
	if err!=OK:return show_menu("Connection failed. Check the address." if joining else "Could not host on that port. Try another port.")
	if joining:
		clear_page(true)
		var chead2=text(page,"Connecting...",52,240,424,56,34,WHITE,true)
		chead2.add_theme_font_override("font",heading)
		text(page,address+"  ·  "+port,52,306,424,30,15,MUTED)
		button(page,"Cancel",52,390,424,48,room.leave,TILE,WHITE,15,LINE)

func roster():
	if room.running:return
	clear_page(true)
	text(page,"ROOM LOBBY",52,38,220,24,11,GOLD,true)
	text(page,"%d / 20"%room.members.size(),316,38,160,24,14,MUTED,true,2)
	var rtitle=text(page,room.title,52,62,424,50,32,WHITE,true)
	rtitle.add_theme_font_override("font",heading)
	rule(page,52,120,424,1,LINE)
	var endpoints=ips if room.hosting else [address]
	var pick=OptionButton.new()
	font(pick,15,true)
	for ip in endpoints:pick.add_item(ip+":"+str(room.port))
	pick.add_theme_stylebox_override("normal",box(TILE,LINE,4))
	put(page,pick,52,138,310,44)
	var copy=button(page,"Copy",374,138,102,44,func():DisplayServer.clipboard_set(pick.text),TILE,GOLD,14,LINE)
	copy.pressed.connect(func():copy.text="Copied")
	text(page,"Trusted friends only — never post IPs, phones, or real names." if room.hosting else "Connected to the host  ·  Display names only",52,190,424,26,12,MUTED)
	var i=0
	for id in room.members:
		var p=room.members[id]
		var x=52+(i/10)*214
		var y=232+(i%10)*30
		var color=GOLD if id==1 else (MINT if id==room.me else WHITE)
		text(page,("HOST" if id==1 else ("YOU" if id==room.me else "%02d"%(p.slot+1))),x,y,42,28,11,color,true)
		text(page,p.nick,x+42,y,108,28,14,color,true).tooltip_text=p.nick
		ping_labels[id]=text(page,room.latency(id),x+150,y,56,28,12,MUTED,false,2)
		i+=1
	if room.hosting:button(page,"Start Game",52,554,424,52,room.launch,GOLD,INK,17)
	else:text(page,"Waiting for host to start...",52,554,424,52,15,MUTED,false,1)
	button(page,"Close Room" if room.hosting else "Leave Room",52,618,424,48,room.leave,TILE,WHITE,15,LINE)
