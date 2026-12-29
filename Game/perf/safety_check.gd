extends "res://perf/room_check.gd"
var sf
var alerts=[]

func run():
	port=31998
	server=service()
	sf=server.safety
	sf.report_received.connect(func(e):alerts.append(e))
	check(server.host(port,"Call +91 98765 43210",{"nick":"Max","look":Vector3i.ZERO})==OK,"host")
	check(not server.title.contains("98765"),"room title redacts phone number")

	# 1. Terms & Rules gate + optional 18+ age gate contract.
	check(not sf.DATING_ENABLED and not sf.requires_age_gate(),"no dating features & age gate inactive")
	check(not sf.rules_accepted and not sf.can_enter_multiplayer(),"rules required before online")
	sf.rules_accepted=true
	check(sf.can_enter_multiplayer(),"accepted rules unlocks multiplayer")

	# 2. Privacy filtering (phone, email, IPv4).
	check(sf.contains_private_info("call +91 98765-43210"),"detects phone")
	check(sf.contains_private_info("me@example.com"),"detects email")
	check(sf.contains_private_info("192.168.1.10"),"detects IPv4")
	var redacted=sf.sanitize_privacy("Reach me at +91 98765-43210 or foo@bar.io or 10.0.0.5")
	check(not redacted.contains("98765") and not redacted.contains("foo@bar") and not redacted.contains("10.0.0.5"),"redacts all contact info")

	# 3. Display name privacy rejection on join.
	var bad=service()
	check(bad.join("127.0.0.1",port,{"nick":"9876543210","look":Vector3i.ZERO})==OK,"bad join attempts")
	check(await until(func():return not bad.peer) and server.members.size()==1,"phone display name denied")

	var a=client()
	var b=client()
	check(await until(func():return a.members.size()==3 and b.members.size()==3),"joined")
	server.launch()
	check(await until(func():return a.running and b.running),"launched")

	# 4. Chat privacy redaction over ENet.
	var seen=[]
	a.social.message.connect(func(_id,line):seen.append(line))
	b.social.say("my email is secret@test.org and ip 192.168.2.2")
	check(await until(func():return seen.size()==1),"chat delivered")
	check(not seen[0].contains("secret@test.org") and not seen[0].contains("192.168.2.2"),"chat strips email & IP")

	# 5. Block mutes voice & clears cleanly on unblock.
	server.voice.set_enabled(true)
	a.voice.set_enabled(true)
	b.voice.set_enabled(true)
	check(await until(func():return server.voice.peer_states.get(a.me,{}).get("opted",false)),"voice opted in")
	sf.set_blocked(a.me,true)
	check(sf.is_blocked(a.me) and server.voice.effective_gain(a.me,1.0)==0.0,"block zeros voice gain")
	sf.set_blocked(a.me,false)
	check(not sf.is_blocked(a.me) and is_equal_approx(server.voice.effective_gain(a.me,1.0),1.0),"unblock restores voice gain")

	# 6. One-click local Mute All & Party Host Mute All.
	server.voice.mute_all_local(true)
	check(server.voice.all_peers_muted() and server.voice.effective_gain(a.me,1.0)==0.0 and server.voice.effective_gain(b.me,1.0)==0.0,"local mute all mutes everyone")
	server.voice.mute_all_local(false)
	server.voice.send_cmd("create","Safe Squad")
	check(await until(func():return not server.voice.my_group().is_empty()),"party created")
	var code=server.voice.my_group().code
	a.voice.send_cmd("join",code)
	b.voice.send_cmd("join",code)
	check(await until(func():return a.voice.in_same_group(1,a.me) and b.voice.in_same_group(1,b.me)),"both joined party")
	server.voice.send_cmd("mute_all","1")
	check(await until(func():return server.voice.is_host_muted(a.me) and server.voice.is_host_muted(b.me)),"host mute all party enforced")
	server.voice.send_cmd("mute_all","0")
	check(await until(func():return not server.voice.is_host_muted(a.me) and not server.voice.is_host_muted(b.me)),"host unmute all party")

	# 7. Report submission, privacy stripping, host alert, and cooldown rate-limit.
	a.safety.submit_report(b.me,0,"called 087 555 1234 rude")
	check(await until(func():return alerts.size()==1),"host received sanitized report")
	check(alerts[0].target==b.members[b.me].nick and alerts[0].reason=="Harassment / Abuse","report metadata accurate")
	check(not alerts[0].note.contains("555 1234") and alerts[0].note.contains("[hidden]"),"report note redacts phone")
	a.safety.submit_report(b.me,1,"spam report immediately")
	await get_tree().create_timer(.15).timeout
	check(alerts.size()==1,"report rate-limit blocks rapid spam")

	# 8. Disconnect cleans up block list.
	sf.set_blocked(b.me,true)
	b.leave()
	check(await until(func():return not server.members.has(b.me) and not sf.is_blocked(b.me)),"disconnect cleans block entry")

	server.leave()
	await until(func():return not server.peer and not a.peer)
	print("Safety verification failures ",failures)
	get_tree().quit(int(failures>0))
