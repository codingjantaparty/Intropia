extends RefCounted
# In-game Voice & Party UI (O key), Push-to-Talk (V), and above-head mic indicators.
const DARK=Color("171426f2")
const TILE=Color("262c42")
const MINT=Color("58efdb")
const GOLD=Color("ffcd58")
const PINK=Color("fa487d")
const WHITE=Color("fff5db")
const MUTED=Color("a8b2c7")

var view
var g
var room
var voice
var safety
var open=false
var panel:PanelContainer
var content:VBoxContainer
var status_pill:Label
var own_mic:Label3D
var peer_mics={}
var group_name_input:LineEdit
var code_input:LineEdit
var rename_input:LineEdit
var report_note_input:LineEdit
var report_target=0
var report_reason=0
var showing_rules=false
var refresh_due=0
var dirty=true

func _init(replicas):
	view=replicas
	g=view.g
	room=view.room
	voice=room.voice
	safety=room.safety
	voice.state_changed.connect(func():dirty=true)
	voice.groups_changed.connect(func():dirty=true)
	safety.changed.connect(func():dirty=true)
	safety.hint.connect(g.tell)
	voice.hint.connect(g.tell)
	voice.invite_received.connect(func(info):
		g.tell("Party invite from "+info.from+" — Press O")
		dirty=true)
	own_mic=make_mic_tag(g)
	build_ui()

func make_mic_tag(parent):
	var label=Label3D.new()
	label.text=""
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.0034
	label.font_size=34
	label.outline_size=10
	label.outline_modulate=Color("101625")
	label.visibility_range_end=42
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.hide()
	parent.add_child(label)
	return label

func style_box(color,radius=9):
	var s=StyleBoxFlat.new()
	s.bg_color=color
	s.set_corner_radius_all(radius)
	s.content_margin_left=12
	s.content_margin_right=12
	s.content_margin_top=8
	s.content_margin_bottom=8
	return s

func build_ui():
	panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",style_box(DARK,12))
	panel.custom_minimum_size=Vector2(470,0)
	panel.anchor_left=0.5
	panel.anchor_top=0.5
	panel.anchor_right=0.5
	panel.anchor_bottom=0.5
	panel.offset_left=-235
	panel.offset_top=-280
	panel.offset_right=235
	panel.offset_bottom=210
	panel.hide()
	g.hud.add_child(panel)
	var scroll=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(446,450)
	panel.add_child(scroll)
	content=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",8)
	scroll.add_child(content)
	var pill_box=PanelContainer.new()
	var pill_style=style_box(DARK,8)
	pill_style.content_margin_top=4
	pill_style.content_margin_bottom=4
	pill_box.add_theme_stylebox_override("panel",pill_style)
	pill_box.position=Vector2(34,274)
	g.hud.add_child(pill_box)
	status_pill=Label.new()
	status_pill.add_theme_font_override("font",g.hud.font)
	status_pill.add_theme_font_size_override("font_size",13)
	status_pill.add_theme_color_override("font_color",MINT)
	pill_box.add_child(status_pill)

func lbl(parent,txt,sz=14,color=WHITE):
	var l=Label.new()
	l.text=txt
	l.add_theme_font_override("font",g.hud.font)
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func btn(parent,txt,action,bg=TILE,fg=WHITE):
	var b=Button.new()
	b.text=txt
	b.add_theme_font_override("font",g.hud.font)
	b.add_theme_font_size_override("font_size",14)
	b.add_theme_color_override("font_color",fg)
	b.add_theme_color_override("font_hover_color",fg)
	b.add_theme_stylebox_override("normal",style_box(bg,7))
	b.add_theme_stylebox_override("hover",style_box(bg.lightened(.12),7))
	b.add_theme_stylebox_override("pressed",style_box(bg.darkened(.12),7))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func inp(parent,hint_txt,limit=24):
	var e=LineEdit.new()
	e.placeholder_text=hint_txt
	e.max_length=limit
	e.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font",g.hud.font)
	e.add_theme_font_size_override("font_size",14)
	e.add_theme_color_override("font_color",WHITE)
	e.add_theme_stylebox_override("normal",style_box(TILE,7))
	parent.add_child(e)
	return e

func rebuild():
	dirty=false
	for c in content.get_children():
		c.queue_free()
	var head=HBoxContainer.new()
	head.add_theme_constant_override("separation",6)
	content.add_child(head)
	var title=lbl(head,"VOICE & SAFETY",19,GOLD)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn(head,"Rules",func():
		showing_rules=not showing_rules
		report_target=0
		dirty=true,TILE,GOLD)
	btn(head,"Close (O)",func():toggle(false),TILE,MINT)

	if showing_rules:
		lbl(content,"TERMS & COMMUNITY RULES",14,GOLD)
		lbl(content,safety.RULES_TEXT,13,WHITE)
		btn(content,"Back to Voice & Safety",func():
			showing_rules=false
			dirty=true,MINT,Color("111523"))
		return

	if report_target>0 and room.members.has(report_target):
		var rnick=room.members[report_target].nick
		lbl(content,"REPORT "+rnick.to_upper(),15,PINK)
		lbl(content,"Choose a reason (sent privately to room host — no IPs or contact info logged):",12,MUTED)
		for i in safety.REPORT_REASONS.size():
			var sel=report_reason==i
			btn(content,("●  " if sel else "○  ")+safety.REPORT_REASONS[i],func():
				report_reason=i
				dirty=true,Color("3c2842") if sel else TILE,GOLD if sel else WHITE)
		report_note_input=inp(content,"Optional note (no personal info)",96)
		var act=HBoxContainer.new()
		act.add_theme_constant_override("separation",8)
		content.add_child(act)
		btn(act,"Submit Report",func():
			safety.submit_report(report_target,report_reason,report_note_input.text)
			report_target=0
			report_reason=0
			dirty=true,PINK,WHITE)
		btn(act,"Cancel",func():
			report_target=0
			dirty=true,TILE,WHITE)
		return

	# Provider status readout
	lbl(content,"Provider: "+voice.adapter.readiness_label(),12,MUTED)

	# Opt-in safety gate (off by default)
	if not voice.enabled:
		var box=PanelContainer.new()
		box.add_theme_stylebox_override("panel",style_box(Color("24223a"),9))
		content.add_child(box)
		var vb=VBoxContainer.new()
		vb.add_theme_constant_override("separation",6)
		box.add_child(vb)
		lbl(vb,"Voice chat is OFF by default for safety and low-end device performance.",14,WHITE)
		btn(vb,"Enable Voice Chat (Opt In)",func():voice.set_enabled(true),MINT,Color("111523"))
		lbl(content,"You can still Mute, Block, or Report any player below.",12,MUTED)
	else:
		# Mic mode & quick Mute-All controls
		var row=HBoxContainer.new()
		row.add_theme_constant_override("separation",6)
		content.add_child(row)
		btn(row,"Mode: "+("PTT (Hold V)" if voice.push_to_talk else "Open Mic"),
			func():voice.set_push_to_talk(not voice.push_to_talk),TILE,MINT)
		btn(row,"Unmute Mic" if voice.self_muted else "Mute Mic",
			func():voice.set_self_muted(not voice.self_muted),PINK if voice.self_muted else TILE,WHITE)
		var all_m=voice.all_peers_muted()
		btn(row,"Unmute All" if all_m else "Mute All",
			func():voice.mute_all_local(not all_m),Color("492638") if not all_m else TILE,GOLD if all_m else WHITE)
		btn(row,"Off",func():voice.set_enabled(false),TILE,MUTED)
		if voice.is_host_muted(room.me):
			lbl(content,"You are muted by your party host.",13,PINK)

	# Incoming invite card
	if voice.pending_invite:
		var inv=voice.pending_invite
		var card=PanelContainer.new()
		card.add_theme_stylebox_override("panel",style_box(Color("243b42"),8))
		content.add_child(card)
		var iv=VBoxContainer.new()
		card.add_child(iv)
		lbl(iv,"%s invited you to \"%s\""%[inv.from,inv.name],14,GOLD)
		var ir=HBoxContainer.new()
		ir.add_theme_constant_override("separation",8)
		iv.add_child(ir)
		btn(ir,"Accept",func():
			voice.send_cmd("accept",str(inv.group_id))
			voice.pending_invite.clear()
			dirty=true,MINT,Color("111523"))
		btn(ir,"Decline",func():
			voice.send_cmd("decline",str(inv.group_id))
			voice.pending_invite.clear()
			dirty=true,TILE,WHITE)

	# Party / Group controls
	lbl(content,"PARTY VOICE (TALK ANYWHERE ON MAP)",13,GOLD)
	var grp=voice.my_group()
	if grp.is_empty():
		var cr=HBoxContainer.new()
		cr.add_theme_constant_override("separation",6)
		content.add_child(cr)
		group_name_input=inp(cr,"Party name (e.g. Dublin Crew)",24)
		btn(cr,"Create",func():voice.send_cmd("create",group_name_input.text),MINT,Color("111523"))
		var jr=HBoxContainer.new()
		jr.add_theme_constant_override("separation",6)
		content.add_child(jr)
		code_input=inp(jr,"Invite code or intropia://party/...",40)
		btn(jr,"Join",func():voice.send_cmd("join",code_input.text),TILE,MINT)
	else:
		var is_owner=grp.owner==room.me
		lbl(content,"%s   ·   Code: %s   ·   %d member%s"%[grp.name,grp.code,grp.members.size(),"" if grp.members.size()==1 else "s"],15,MINT)
		var link_row=HBoxContainer.new()
		link_row.add_theme_constant_override("separation",6)
		content.add_child(link_row)
		btn(link_row,"Copy Invite Link",func():
			DisplayServer.clipboard_set(voice.invite_link(grp.code))
			g.tell("Copied "+voice.invite_link(grp.code)),TILE,GOLD)
		if is_owner:
			btn(link_row,"New Code",func():voice.send_cmd("regen"),TILE,WHITE)
			btn(link_row,"Mute All Party",func():voice.send_cmd("mute_all","1"),Color("492638"),GOLD)
		btn(link_row,"Leave",func():voice.send_cmd("leave"),PINK,WHITE)
		if is_owner:
			var rn=HBoxContainer.new()
			rn.add_theme_constant_override("separation",6)
			content.add_child(rn)
			rename_input=inp(rn,"New party name",24)
			btn(rn,"Rename",func():voice.send_cmd("rename",rename_input.text),TILE,MINT)
		for mid in grp.members:
			var mrow=HBoxContainer.new()
			mrow.add_theme_constant_override("separation",6)
			content.add_child(mrow)
			var mnick=room.members.get(mid,{}).get("nick","Player")
			var role="  [HOST]" if mid==grp.owner else ("  [MUTED]" if grp.muted.get(mid,false) else "")
			var ml=lbl(mrow,mnick+role,14,GOLD if mid==grp.owner else WHITE)
			ml.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			if is_owner and mid!=room.me:
				var hm=bool(grp.muted.get(mid,false))
				btn(mrow,"Unmute" if hm else "Mute",func():voice.send_cmd("mute","0" if hm else "1",mid),TILE,MINT if hm else GOLD)
				btn(mrow,"Kick",func():voice.send_cmd("kick","",mid),PINK,WHITE)

	# Room players mixer (per-player mute & volume + party invite)
	lbl(content,"PLAYERS (PROXIMITY %d–%dm / PARTY)"%[int(voice.near_m),int(voice.far_m)],13,GOLD)
	var any_other=false
	for id in room.members:
		if id==room.me:continue
		any_other=true
		var p=room.members[id]
		var same=voice.in_same_group(room.me,id)
		var dist=-1.0
		if room.samples.has(room.me) and room.samples.has(id):
			var a=room.samples[room.me]
			var b=room.samples[id]
			dist=Vector2(a[2],a[4]).distance_to(Vector2(b[2],b[4]))
		var prow=VBoxContainer.new()
		content.add_child(prow)
		var top=HBoxContainer.new()
		top.add_theme_constant_override("separation",6)
		prow.add_child(top)
		var mode="PARTY" if same else ("PROX %dm"%roundi(dist) if dist>=0 else "PROX")
		var blk=safety.is_blocked(id)
		var badge="  [BLOCKED]" if blk else ""
		var nl=lbl(top,"%s   ·   %s%s"%[p.nick,mode,badge],14,PINK if blk else (GOLD if same else WHITE))
		nl.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not grp.is_empty() and not same and not blk:
			btn(top,"Invite",func():voice.send_cmd("invite","",id),TILE,MINT)
		var pm=voice.is_peer_muted(id)
		btn(top,"Unmuted" if not pm else "Muted",func():voice.set_peer_muted(id,not pm),PINK if pm else TILE,WHITE)
		var srow=HBoxContainer.new()
		srow.add_theme_constant_override("separation",6)
		prow.add_child(srow)
		var slider=HSlider.new()
		slider.min_value=0.0
		slider.max_value=200.0
		slider.step=5.0
		slider.value=roundf(voice.get_peer_volume(id)*100.0)
		slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var pct=Label.new()
		pct.text="%d%%"%int(slider.value)
		pct.add_theme_font_override("font",g.hud.font)
		pct.add_theme_font_size_override("font_size",13)
		pct.add_theme_color_override("font_color",MUTED)
		pct.custom_minimum_size=Vector2(42,0)
		slider.value_changed.connect(func(val):
			pct.text="%d%%"%int(val)
			voice.set_peer_volume(id,val/100.0))
		srow.add_child(slider)
		srow.add_child(pct)
		btn(srow,"Unblock" if blk else "Block",func():safety.set_blocked(id,not blk),Color("492638") if blk else TILE,WHITE)
		btn(srow,"Report",func():
			report_target=id
			report_reason=0
			dirty=true,Color("3a222b"),PINK)
	if not any_other:
		lbl(content,"No other players in the room yet.",13,MUTED)

func _typing():
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):return true
	for e in [group_name_input,code_input,rename_input,report_note_input]:
		if is_instance_valid(e) and e.has_focus():return true
	return false

func toggle(flag:bool):
	open=flag
	panel.visible=open
	if open:
		dirty=true
		rebuild()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	elif not g.paused and not g.studio:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func handle(e):
	if g.social and g.social.field.visible:return false
	if not (e is InputEventKey):return false
	if e.keycode==KEY_V and not open:
		voice.set_ptt_held(e.pressed)
		return voice.enabled and voice.push_to_talk
	if e.pressed and not e.echo:
		if e.keycode==KEY_O:
			toggle(not open)
			g.get_viewport().set_input_as_handled()
			return true
		if open and e.keycode==KEY_ESCAPE:
			toggle(false)
			g.get_viewport().set_input_as_handled()
			return true
	return open

func apply_indicator(label:Label3D,anchor:Vector3,opted:bool,muted:bool,speaking:bool,party:bool):
	if not opted:
		label.hide()
		return
	if muted:
		label.text="✕ MUTE"
		label.modulate=PINK
	elif speaking:
		label.text="● PARTY MIC" if party else "● MIC"
		label.modulate=GOLD if party else MINT
	else:
		label.hide()
		return
	label.position=anchor
	label.pixel_size=clampf(anchor.distance_to(g.cam.global_position)*.00062,.0012,.012)
	label.show()

func update(_dt):
	var now=Time.get_ticks_msec()
	if open and dirty and not _typing():
		rebuild()
	if now>=refresh_due:
		refresh_due=now+250
		if not voice.enabled:
			status_pill.text="VOICE: OFF  (O)"
			status_pill.add_theme_color_override("font_color",MUTED)
		elif voice.is_host_muted(room.me) or voice.self_muted:
			status_pill.text="MIC: MUTED  (O)"
			status_pill.add_theme_color_override("font_color",PINK)
		elif voice.is_transmitting():
			var mode="PARTY" if not voice.my_group().is_empty() else "PROX"
			status_pill.text="● LIVE · %s  (O)"%mode
			status_pill.add_theme_color_override("font_color",GOLD if mode=="PARTY" else MINT)
		else:
			status_pill.text=("PTT: Hold V  (O)" if voice.push_to_talk else "OPEN MIC  (O)")
			status_pill.add_theme_color_override("font_color",MINT)
	# Own head mic indicator
	var show_own=g.studio==null and g.city.respawn.mode==""
	if show_own:
		apply_indicator(own_mic,view.own_tag.position+Vector3.UP*.28,voice.enabled,voice.self_muted or voice.is_host_muted(room.me),voice.is_transmitting(),not voice.my_group().is_empty())
	elif own_mic.visible:own_mic.hide()
	# Remote players head mic indicators
	for id in peer_mics.keys():
		if not view.replicas.has(id):
			if is_instance_valid(peer_mics[id]):peer_mics[id].queue_free()
			peer_mics.erase(id)
	for id in view.replicas:
		var r=view.replicas[id]
		if not peer_mics.has(id):peer_mics[id]=make_mic_tag(r.root)
		var ps=voice.peer_states.get(id,{})
		var muted=voice.is_peer_muted(id) or bool(ps.get("muted",false)) or voice.is_host_muted(id)
		var same=voice.in_same_group(room.me,id)
		var opted=bool(ps.get("opted",false))
		apply_indicator(peer_mics[id],r.label.position+Vector3.UP*.28,opted,muted,bool(ps.get("speaking",false)),same)
