extends Node
const City=preload("res://main.tscn")
const Lobby=preload("res://net/lobby.gd")
var room=preload("res://net/room.gd").new()
var lobby
var game

func _ready():
	room.name="Room"
	add_child(room)
	room.roster_changed.connect(update_list)
	room.launched.connect(open_city.bind(true),CONNECT_DEFERRED)
	room.closed.connect(back)
	# Preserve the existing command-line verification and capture modes.
	var args=OS.get_cmdline_user_args()
	for arg in args:
		if arg in ["verify","motion-demo","preview","bat-preview","drive-preview","day-reel","character","solo","noon","night","dusk","dawn"]:
			open_city(false)
			return
	lobby=Lobby.new()
	lobby.room=room
	add_child(lobby)
	lobby.solo.connect(open_city.bind(false),CONNECT_DEFERRED)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func update_list():
	if lobby and not game:lobby.roster()

func open_city(online):
	if game or (online and not room.running):return
	if lobby:
		lobby.hide()
		lobby.portrait.render_target_update_mode=SubViewport.UPDATE_DISABLED
	game=City.instantiate()
	if online:game.room=room
	if lobby:
		game.look=lobby.choice
		game.character=lobby.character
		game.return_to_lobby.connect(exit_city,CONNECT_DEFERRED)
	add_child(game)
	if online:
		room.world=game
		var view=preload("res://net/replicas.gd").new()
		view.name="Replicas"
		game.add_child(view)
		view.setup(game,room)

func exit_city():
	if room.peer or room.online:room.leave()
	else:back("")

func back(message):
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
