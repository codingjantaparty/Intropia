extends "res://perf/room_check.gd"
var hv

func run():
	port=31997
	server=service()
	hv=server.voice
	check(server.host(port,"VoiceHub",{"nick":"Max","look":Vector3i.ZERO})==OK,"host")
	var a=client()
	var b=client()
	var c=client()
	check(await until(func():return a.members.size()==4 and b.members.size()==4 and c.members.size()==4),"joined")
	server.launch()
	check(await until(func():return a.running and b.running and c.running),"launched")

	# 1. Voice OFF by default for every new player (opt-in safety & low-end phones).
	check(not hv.enabled and not a.voice.enabled and not b.voice.enabled,"voice off by default")
	check(hv.effective_gain(a.me,2.0)==0.0,"no gain while opted out")
	check(hv.adapter.readiness_label().length()>0,"LiveKit adapter reports status cleanly")

	# 2. Opt in + proximity attenuation curve (near=6m, far=28m).
	hv.set_enabled(true)
	a.voice.set_enabled(true)
	b.voice.set_enabled(true)
	check(await until(func():return hv.peer_states.get(a.me,{}).get("opted",false) and hv.peer_states.get(b.me,{}).get("opted",false)),"opt-in state replicated")
	check(is_equal_approx(hv.proximity_gain(0.0),1.0) and is_equal_approx(hv.proximity_gain(6.0),1.0),"full gain within 6m")
	check(is_equal_approx(hv.proximity_gain(17.0),0.5),"50% gain at midpoint 17m")
	check(is_equal_approx(hv.proximity_gain(28.0),0.0) and is_equal_approx(hv.proximity_gain(120.0),0.0),"zero gain beyond 28m")
	check(hv.effective_gain(a.me,100.0)==0.0,"proximity mutes distant non-party player")

	# 3. Push-to-talk vs Open Mic + speaking replication.
	check(hv.push_to_talk and not hv.is_transmitting(),"PTT defaults to silent until held")
	hv.set_ptt_held(true)
	check(hv.is_transmitting(),"PTT transmits while held")
	hv.set_ptt_held(false)
	hv.set_push_to_talk(false)
	check(hv.is_transmitting(),"open mic transmits")
	check(await until(func():return a.voice.peer_states.get(1,{}).get("speaking",false)),"speaking indicator replicated")
	hv.set_self_muted(true)
	check(not hv.is_transmitting(),"self mute stops transmit")
	hv.set_self_muted(false)

	# 4. Per-player mute and volume slider.
	hv.set_peer_volume(a.me,1.5)
	check(is_equal_approx(hv.effective_gain(a.me,3.0),1.5),"per-player volume 150%")
	hv.set_peer_muted(a.me,true)
	check(hv.effective_gain(a.me,1.0)==0.0,"per-player mute zeros gain")
	hv.set_peer_muted(a.me,false)
	hv.set_peer_volume(a.me,1.0)

	# 5. Customizable Party Group: create, code, invite link, join by code, talk anywhere.
	hv.send_cmd("create","Dublin Crew")
	check(await until(func():return not hv.my_group().is_empty()),"group created")
	var gid=hv.my_group().id
	var code=hv.my_group().code
	check(code.length()==6 and hv.invite_link(code)=="intropia://party/"+code,"6-char code and invite link")
	check(await until(func():return a.voice.groups.has(gid)),"group synced to peers")
	a.voice.send_cmd("join",hv.invite_link(code).to_lower())
	check(await until(func():return a.voice.in_same_group(1,a.me) and hv.in_same_group(1,a.me)),"join by lowercase link/code")
	check(is_equal_approx(hv.effective_gain(a.me,250.0),1.0),"party voice works map-wide (250m)")

	# 6. Host controls: rename, regenerate code, mute (server-enforced), non-host kick denied, host kick allowed.
	hv.send_cmd("rename","Car Meet Squad")
	check(await until(func():return a.voice.groups[gid].name=="Car Meet Squad"),"host renamed group")
	var old_code=code
	hv.send_cmd("regen")
	check(await until(func():return hv.groups[gid].code!=old_code),"host regenerated invite code")
	a.voice.send_cmd("kick","",1)
	await get_tree().create_timer(.12).timeout
	check(hv.in_same_group(1,a.me),"non-host kick rejected")
	hv.send_cmd("mute","1",a.me)
	check(await until(func():return hv.is_host_muted(a.me) and a.voice.is_host_muted(a.me)),"host muted member")
	check(hv.effective_gain(a.me,1.0)==0.0,"host mute zeros effective gain")
	hv.send_cmd("mute","0",a.me)
	check(await until(func():return not hv.is_host_muted(a.me)),"host unmuted member")

	# 7. Invite flow & host departure promotes next member.
	hv.send_cmd("invite","",b.me)
	check(await until(func():return not b.voice.pending_invite.is_empty()),"friend received invite")
	b.voice.send_cmd("accept",str(gid))
	check(await until(func():return b.voice.in_same_group(1,b.me)),"accepted invite joins party")
	hv.send_cmd("kick","",a.me)
	check(await until(func():return not hv.in_same_group(1,a.me)),"host kicked member")
	hv.send_cmd("leave")
	check(await until(func():return hv.my_group().is_empty() and hv.groups.get(gid,{}).get("owner",0)==b.me),"host leave promotes next member")

	# 8. Late joiner receives group state & disconnect cleans up.
	var late=client()
	check(await until(func():return late.members.size()==5 and late.voice.groups.has(gid)),"late joiner receives party state")
	b.leave()
	check(await until(func():return not server.members.has(b.me) and not hv.groups.has(gid)),"disconnect removes member & empty group")

	server.leave()
	await until(func():return not server.peer and not a.peer)
	print("Voice verification failures ",failures)
	get_tree().quit(int(failures>0))
