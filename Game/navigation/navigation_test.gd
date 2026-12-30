extends "res://perf/npc_fixture.gd"

const Walker=preload("res://navigation/walker.gd")
var agents=[]
var testing=false
var steps=0
var closest=INF

func _ready():
	super._ready()
	test=true
	testing=OS.get_cmdline_user_args().has("nav-test")
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	hud.hide()
	player.hide()
	for n in people:n.hide()
	for vehicle in fleet:vehicle.hide()
	pos=Vector3(-8,0,22.5)
	district.update_at(pos,true)
	var officer=Actors.human(self,Actors.OFFICER)
	combat.register_actor(officer)
	for i in 2:
		var n=people[0] if i==0 else officer
		n.show()
		n.position=Vector3(-8.2,.155,27.5 if i==0 else 17.5)
		var agent=Walker.new()
		agent.setup(self,n,Vector3(-8.2,.155,17.5 if i==0 else 27.5),1.65+i*.5)
		agents.append(agent)
	cam.position=Vector3(3,9,24)
	cam.look_at(pos+Vector3.UP*.6)
	var label=Label.new()
	add_child(label)
	label.position=Vector2(22,18)
	label.text="DUBLIN   /   Navigation test     |     Civilian + Officer     |     Esc to exit"
	label.add_theme_font_size_override("font_size",18)
	label.add_theme_constant_override("outline_size",7)

func _input(event):
	if event.is_action_pressed("ui_cancel"):get_tree().quit()

func _physics_process(dt):
	if not test:return
	if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)==0:return
	steps+=1
	if steps==140 and OS.get_cmdline_user_args().has("nav-preview"):
		capture.call_deferred()
	for a in agents:
		a.tree.update(dt)
		if testing and not clear_at(a.actor.position,.2):
			push_error("Agent entered blocked space")
			get_tree().quit(1)
	closest=minf(closest,agents[0].actor.position.distance_to(agents[1].actor.position))
	if testing and agents.all(func(a):return a.arrivals>=4 and a.longest_path>2):
		print("Minimum spacing ",closest)
		if closest<.48:
			push_error("Agents overlapped")
			get_tree().quit(1)
			return
		print("PASS LimboAI patrol and Godot Navigation: both rigs completed four legs around the cart in ",steps," ticks")
		get_tree().quit()
	elif testing and steps>=2800:
		for a in agents:print(a.actor.position," arrivals ",a.arrivals," path ",a.nav.get_current_navigation_path())
		push_error("Navigation test timed out")
		get_tree().quit(1)


func capture():
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/navigation.png"))
	get_tree().quit()
