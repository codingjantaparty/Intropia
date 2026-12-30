extends Node
# Only the loading artwork is needed on the first frame.
const Loading=preload("res://net/loading.gd")
const ROOM="res://net/room.gd"
const LOBBY="res://net/lobby.gd"
const CITY="res://main.tscn"
const REPLICAS="res://net/replicas.gd"
var room
var lobby
var game
var city_scene
var replicas
var loading
var entering=false
var interrupted=null

func _ready():
	var args=OS.get_cmdline_user_args()
	# Capture and verification tools expect a world on their first frame.
	for arg in args:
		if arg in ["verify","motion-demo","preview","bat-preview","drive-preview","day-reel","character","noon","night","dusk","dawn"]:
			game=load(CITY).instantiate()
			add_child(game)
			return

	var canvas=CanvasLayer.new()
	canvas.layer=120
	add_child(canvas)
	loading=Loading.new()
	canvas.add_child(loading)
	await loading.begin("Starting Intropia")
	var solo=args.has("solo")
	var room_script=await loading.fetch(ROOM,"Preparing the session",0.,5.)
	if not room_script:return
	room=room_script.new()
	room.name="Room"
	add_child(room)
	room.roster_changed.connect(update_list)
	room.launched.connect(open_city.bind(true),CONNECT_DEFERRED)
	room.closed.connect(back)

	var lobby_script
	if not solo:
		lobby_script=await loading.fetch(LOBBY,"Loading characters",5.,32.)
		if not lobby_script:return
		replicas=await loading.fetch(REPLICAS,"Loading vehicles",32.,53.)
		if not replicas:return
	city_scene=await loading.fetch(CITY,"Loading island scenery",5. if solo else 53.,50. if solo else 94.)
	if not city_scene:return
	if solo:
		loading.baseline=50.
		await open_city(false)
		return
	await loading.stage(96.,"Preparing the lobby")
	lobby=lobby_script.new()
	lobby.room=room
	add_child(lobby)
	lobby.solo.connect(open_city.bind(false),CONNECT_DEFERRED)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	await loading.finish()

func update_list():
	if lobby and not game and not entering:lobby.roster()

func open_city(online):
	if entering or game or (online and not room.running):return
	entering=true
	interrupted=null
	if lobby:
		lobby.hide()
		lobby.portrait.render_target_update_mode=SubViewport.UPDATE_DISABLED
		await loading.begin("Joining the island" if online else "Preparing the island")
		if interrupted!=null:
			entering=false
			loading.hide()
			back(interrupted)
			return
	var world=city_scene.instantiate()
	world.staged=true
	world.process_mode=Node.PROCESS_MODE_DISABLED
	# Keep unplaced vehicles and unfinished lighting out of the render pass.
	world.hide()
	if online:world.room=room
	if lobby:
		world.look=lobby.choice
		world.character=lobby.character
		world.return_to_lobby.connect(exit_city,CONNECT_DEFERRED)
	add_child(world)
	await world.setup(loading)
	if interrupted==null:
		if online:
			var view=replicas.new()
			view.name="Replicas"
			world.add_child(view)
			view.setup(world,room)
		world.show()
		await loading.finish()
	entering=false
	# A network close may arrive while construction is yielding to frames.
	# Never publish a partial world to the room or simulation.
	if interrupted!=null:
		world.queue_free()
		loading.hide()
		back(interrupted)
		return
	game=world
	if online:room.world=game
	game.process_mode=Node.PROCESS_MODE_INHERIT

func exit_city():
	if room.peer or room.online:room.leave()
	else:back("")

func back(message):
	if entering:
		interrupted=message
		return
	if game:
		game.process_mode=Node.PROCESS_MODE_DISABLED
		game.hide()
		game.hud.hide()
		game.queue_free()
		game=null
	Engine.time_scale=1.0
	AudioServer.set_bus_mute(0,false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if lobby:
		lobby.portrait.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		lobby.show()
		lobby.show_menu(message)
		lobby.probe_server()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and room and (room.peer or room.online):room.leave()
