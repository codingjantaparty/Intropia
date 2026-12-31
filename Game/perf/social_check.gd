extends "res://perf/room_check.gd"
var net
var messages=[]

func place(id,p):
	var f=server.samples[id]
	net.pin(f,p,0)
	server.guards[id].last=f

func run():
	port=31996
	server=service()
	net=server.social
	# This network-only fixture has no island builder. Give it deterministic slots.
	for i in 27:
		net.places.add("Bench",Transform3D.IDENTITY,Vector3(i-13,.47,16))
	check(server.host(port,"Courtyard",{"nick":"Max","look":Vector3i.ZERO})==OK,"host")
	var a=client()
	var b=client()
	var c=client()
	var d=client()
	if not check(await until(func():return a.members.size()==5 and b.members.size()==5 and c.members.size()==5 and d.members.size()==5),"joined"):
		print(reasons)
		get_tree().quit(1)
		return
	check(await until(func():return a.pings.size()==5 and server.pings.size()==5 and b.synced),"latency displayed for all lobby members")
	server.launch()
	await until(func():return a.running and b.running and d.running)
	var spot=net.places.seats[6]
	place(a.me,spot.pos)
	place(b.me,spot.pos)
	a.social.send("seat",6)
	check(await until(func():return b.social.taken("seat",6)),"reserved bench spot")
	b.social.send("seat",6)
	await get_tree().create_timer(.15).timeout
	check(not net.actions.has(b.me),"one sitter per slot")
	place(b.me,net.places.seats[7].pos)
	b.social.send("seat",7)
	check(await until(func():return d.social.taken("seat",7)),"two occupied spots")
	b.social.message.connect(func(id,line):messages.append([id,line]))
	a.social.say("  Namaste!\n ")
	a.social.say("duplicate")
	await get_tree().create_timer(.12).timeout
	check(messages==[[a.me,"Namaste!"]],"chat, sanitization and duplicate limit")
	var late=client()
	check(await until(func():return late.social.actions.size()==2),"late guest sees occupied spots")
	a.social.send("stop")
	b.social.send("stop")
	await until(func():return net.actions.is_empty())
	for index in [1,11,14,20,26]:
		place(a.me,net.places.seats[index].pos)
		await get_tree().create_timer(.12).timeout
		a.social.send("seat",index)
		check(await until(func():return net.taken("seat",index)),"hangout seat %d (%s)"%[index,net.places.seats[index].label])
		a.social.send("stop")
		await until(func():return not net.actions.has(a.me))
	# A gallery seat is directly above an accessible ground floor.
	var upper=Transform3D(Basis.IDENTITY,Vector3(174,6.94,56))
	var booth=net.places.seats.size()
	net.places.add("Booth",upper,Vector3(0,.48,0))
	place(a.me,upper.origin+Vector3.RIGHT)
	await get_tree().create_timer(.12).timeout
	a.social.send("seat",booth)
	check(await until(func():return b.social.taken("seat",booth) and is_equal_approx(b.social.actions[a.me].pos.y,6.94)),"gallery seat replicated at the right height")
	a.social.send("stop")
	check(await until(func():return not net.actions.has(a.me) and is_equal_approx(server.samples[a.me][3],6.94)),"gallery exit stays upstairs")
	var v=server.samples[1]
	v[11]=1
	v[2]=v[12]
	v[4]=v[13]
	for client_room in [a,b,c,d]:place(client_room.me,net.car(v)+Vector3.RIGHT*1.6)
	await get_tree().create_timer(.12).timeout
	for client_room in [a,b,c,d]:client_room.social.send("ride",1)
	check(await until(func():return late.social.actions.size()==3) and net.vacancy(1)==0,"three riders plus driver and full car")
	var rider=net.actions.keys()[0]
	var passenger=clients.filter(func(r):return r.me==rider)[0]
	v[15]=16
	v[13]-=14
	v[4]=v[13]
	var sample=server.samples[rider].duplicate()
	sample[1]=2
	server.accept_sample(rider,sample,net.revisions[rider])
	check(server.samples[rider][4]==v[13] and server.rejected==0,"driver anchors passenger across packet gap")
	passenger.social.send("stop")
	await get_tree().create_timer(.18).timeout
	check(net.actions.has(rider),"moving exit blocked")
	var old_revision=net.revisions[rider]
	v[15]=0
	v[11]=0
	net.unload(1)
	await until(func():return late.social.actions.is_empty())
	var exit=net.pos(server.samples[rider])
	check(exit.distance_to(net.car(v))<3.6 and exit.distance_to(net.car(v))>=1.5,"all riders exit beside car")
	sample[1]=3
	server.accept_sample(rider,sample,old_revision)
	check(net.pos(server.samples[rider])==exit,"stale rider sample ignored")
	var car=server.samples[b.me]
	car[11]=1
	place(c.me,net.car(car))
	c.social.send("ride",b.me)
	await until(func():return net.actions.has(c.me))
	var driver=b.me
	b.leave()
	check(await until(func():return not server.members.has(driver) and c.social.actions.is_empty()),"driver departure releases rider")
	for index in 6:
		await get_tree().create_timer(.12).timeout
		a.social.send("emote",index)
		check(await until(func():return c.social.taken("emote",index)),"replicated "+net.EMOTES[index])
		if index==5:
			a.social.send("lie")
			check(await until(func():return c.social.actions.get(a.me,{}).has("lie")),"replicated side recline")
			a.social.send("rise")
			check(await until(func():return not net.actions.has(a.me)),"ground rise")
		else:a.social.send("stop")
		await until(func():return net.actions.is_empty())
	await delay()
	place(a.me,Vector3(-.82,0,15))
	place(c.me,Vector3(.82,0,15))
	a.social.send("pair",0,c.me)
	check(await until(func():return c.social.pending and a.social.pending) and not d.social.pending,"private prompt")
	var token=c.social.pending.ticket
	a.social.send("yes",token)
	d.social.send("yes",token)
	await delay()
	check(net.actions.is_empty() and net.invitations.size()==2,"only recipient can accept")
	c.social.send("no",token)
	check(await until(func():return not a.social.pending and not c.social.pending) and not net.actions,"decline clears both sides")
	net.last_invite.clear()
	a.social.send("pair",1,c.me)
	await until(func():return not c.social.pending.is_empty())
	net.tick(net.now()+10500)
	check(await until(func():return not c.social.pending),"timeout")
	await delay()
	net.last_invite.clear()
	a.social.send("pair",2,c.me)
	await until(func():return not c.social.pending.is_empty())
	place(c.me,Vector3(7,0,15))
	c.social.send("yes",c.social.pending.ticket)
	check(await until(func():return not c.social.pending) and not net.actions,"recheck range at acceptance")
	place(c.me,Vector3(.82,0,15))
	for i in 4:
		await delay()
		net.last_invite.clear()
		a.social.send("pair",i,c.me)
		await until(func():return not c.social.pending.is_empty())
		c.social.send("yes",c.social.pending.ticket)
		if not check(await until(func():return d.social.actions.size()==2 and a.social.actions.size()==2 and c.social.actions.size()==2),"both players and observer see "+net.PAIRS[i]):break
		var one=a.social.actions[a.me]
		var two=c.social.actions[c.me]
		check(one.start==two.start and absf(one.pos.distance_to(two.pos)-net.SPACING[i])<.001 and absf(absf(angle_difference(one.yaw,two.yaw))-PI)<.001,"shared clock, distance and facing")
		if i==0:net.tick(one.end+1)
		elif i==1:a.social.send("stop")
		elif i==2:c.social.send("stop")
		else:c.leave()
		check(await until(func():return net.actions.is_empty() and not a.social.actions and not d.social.actions),"paired cleanup")
	server.leave()
	await until(func():return not server.peer and not a.peer)
	print("Social verification failures ",failures)
	get_tree().quit(int(failures>0))


func delay():
	await get_tree().create_timer(.15).timeout
