extends "res://perf/npc_fixture.gd"

var subject
var failures=0
var events=[]
var fx
var render_test=false

func _ready():
	super()
	test=true
	screenshot=true
	render_test=DisplayServer.get_name()!="headless"
	debug_combat=true
	subject=combat.brain(people[0])
	combat.router.impact_event.connect(record)
	fx=combat.router.fx
	run_checks.call_deferred()

func record(event):
	events.append(event)

func check(ok,label):
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func frames_for(n):
	for i in n:
		if combat.melee.freeze<=0:player.pose(motion,0)
		combat.tick(1.0/60)

func prepare(p,y,bat):
	reset()
	health=100
	pos=p
	player.position=p
	player.rotation.y=y
	yaw=y
	if combat.equipped()!=bat:combat.choose(0)
	cam.position=p+Vector3.UP*1.35+player.basis.z*3
	cam.look_at(p+Vector3.UP*1.35)
	frames_for(1)

func attack(bat):
	var press=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	combat.handle(press)
	frames_for(54 if bat else 31)

func has_sound(prefix):
	for sound in fx.played:
		if sound.begins_with(prefix):return true
	return false

func sequence(bat):
	var before=failures
	prepare(Vector3(-3,0,31),0,bat)
	subject.actor.position=pos+Vector3.FORWARD*(1.22 if bat else .74)
	var crime=combat.router.crimes
	var count=5 if bat else 12
	for i in range(1,count+1):
		var blood=fx.blood_count
		var decals=fx.splatter_count
		fx.played.clear()
		events.clear()
		attack(bat)
		var label=("bat" if bat else "jab")+" "+str(i)
		check(subject.health.meleeHitsTaken==i and subject.health.hp==120-i*(24 if bat else 10),label+" HP and dedup")
		check(has_sound("crack") and has_sound("thump"),label+" sound")
		check(fx.blood_count==blood+int(i>=3) and fx.splatter_count==decals+int(i>=3) and has_sound("shout")==(i>=3),label+" threshold")
		if i==1:
			check(subject.state=="RETALIATE_COMBAT" and combat.router.crimes==crime+1,label+" crime and aggro")
			frames_for(67)
			check(health==90,label+" counterpunch")
		if i==3 and render_test:
			check(not fx.bursts.is_empty() and fx.bursts.back().emitting,"GPU burst started")
			check(fx.voices.back().playing,"spatial playback started")
			for j in 3:await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/melee-check.png"))
	check(subject.state=="DEAD" and has_sound("ko") and has_sound("groan"),"death audio")
	frames_for(60)
	check(subject.fall==1 and not combat.world.hurtboxes.has(subject.actor.get_instance_id()),"fall and disable")
	attack(bat)
	check(subject.health.meleeHitsTaken==count and combat.router.crimes==crime+1,"dead cannot react")
	if failures==before:print("PASS ",("5" if bat else "1-3")," first hit, retaliation, third hit threshold and death at ",count)

func solids(bat):
	var before=failures
	for row in [["CONCRETE",Vector3(23.63,0,9),-PI/2,"stone"],["METAL",Vector3(11.95,0,6.71),0,"clang"],["CAR_BODY",Vector3(-.63,0,31.98),0,"door"]]:
		prepare(row[1],row[2],bat)
		if row[0]=="CAR_BODY":cam.look_at(pos+Vector3(0,.72,-.74))
		events.clear()
		fx.played.clear()
		var count=fx.burst_count
		attack(bat)
		var label=row[0]+(" bat" if bat else " punch")
		check(events.size()==1 and events[0].surfaceType==row[0],label+" once "+str(events))
		check(health==(100 if bat else 95),label+" HP "+str(health))
		check(has_sound(row[3]) and fx.burst_count==count+1,label+" response")
	if failures==before:print("PASS ",("6" if bat else "4")," concrete, pole, car, HP cost ",0 if bat else 5)

func run_checks():
	await sequence(false)
	solids(false)
	await sequence(true)
	solids(true)
	prepare(Vector3(0,0,24),0,false)
	combat.begin("jab")
	frames_for(20)
	var first=combat.melee.left
	combat.begin("jab")
	frames_for(7)
	check(combat.action=="jab" and combat.melee.left!=first,"buffered jab-cross")
	prepare(Vector3(-3,0,31),0,true)
	var other=combat.brain(people[1])
	subject.actor.position=pos+Vector3(.12,0,-1.1)
	other.actor.position=pos+Vector3(-.26,0,-1.1)
	attack(true)
	check(subject.health.meleeHitsTaken==1 and other.health.meleeHitsTaken==1,"two targets, one impact each")
	prepare(Vector3(-3,0,31),0,false)
	subject.actor.position=pos+Vector3.FORWARD*.74
	combat.begin("jab")
	frames_for(5)
	check(subject.health.hp==120 and combat.melee.state==combat.Melee.State.WINDUP,"windup is harmless")
	combat.begin("jab")
	check(not combat.melee.buffered,"no early input buffer")
	frames_for(30)
	check(subject.health.hp==110,"one hit during active window")
	var hit=combat.world.solid(Vector3(-.63,1.13,26),Vector3(-.63,1.13,30),.02)
	check(hit and hit.surfaceType=="CAR_BODY","compact bonnet at 1.13 m")
	hit=combat.world.solid(Vector3(-.63,1.4,26),Vector3(-.63,1.4,30),.02)
	check(hit and hit.surfaceType=="CAR_GLASS" and hit.hitNormal.z<-.4,"inclined windshield")
	hit=combat.world.solid(Vector3(-.63,1.4,32),Vector3(-.63,1.4,29),.02)
	check(hit and hit.surfaceType=="CAR_GLASS" and hit.hitNormal.z>.4,"rear glass")
	var thin=combat.world.solid(Vector3(11.95,1,4),Vector3(11.95,1,8),.05)
	check(thin and thin.surfaceType=="METAL","fast trace through thin pole")
	if not failures:print("PASS buffer, jab-cross, multi-target dedup, windup, glass and thin-pole sweep")
	print("Combat verification failures: ",failures)
	get_tree().quit(1 if failures else 0)


