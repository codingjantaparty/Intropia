extends SceneTree
# godot --headless --path Game --script res://perf/loading_check.gd
var app

func _initialize():
	run.call_deferred()

func wait_until(condition):
	for i in 2400:
		if condition.call():return
		assert(not app.loading.failed,"Background resource load failed")
		await process_frame
	push_error("Startup timed out at "+app.loading.caption)
	quit(1)

func run():
	app=load("res://net/start.tscn").instantiate()
	root.add_child(app)
	assert(app.loading.visible and not app.game)
	await wait_until(func():return app.lobby and not app.loading.visible)
	var menu=app.lobby
	# This is a local fixture. Reopening the menu needs no server polls.
	menu.server_cfg.health_url=""
	assert(menu.visible and app.loading.percent==100.)
	menu.select_player(1)
	menu.play_solo()
	menu.play_solo()
	await wait_until(func():return app.entering)
	assert(app.loading.visible and not menu.visible)
	var previous=0.
	while app.entering:
		assert(not app.game and app.loading.percent>=previous)
		previous=app.loading.percent
		await process_frame
	assert(app.game.character==1 and app.game.can_process() and not app.loading.visible)
	assert(app.game.district.builder.park.trees.size()==440)
	app.exit_city()
	await process_frame
	assert(app.lobby==menu and menu.visible and not app.game)
	print("PASS startup, repeated Play, character selection, island and return to lobby")

	# A local roster drives the same launch signal without a live server.
	var room=app.room
	for interrupt in [true,false]:
		room.hosting=true
		room.me=1
		room.admit(1,"Host",menu.choice,menu.character)
		room.launch()
		await wait_until(func():return app.entering and app.loading.percent>=9.)
		assert(not room.world)
		if interrupt:room._close("Connection closed")
		await wait_until(func():return not app.entering)
		if not interrupt:
			assert(app.game and app.game.has_node("Replicas") and room.world==app.game)
			room._close("")
		await process_frame
		assert(menu.visible and not app.loading.visible and not app.game and not room.world)
	print("PASS interrupted join, retry and room setup")
	app.queue_free()
	for i in 3:await process_frame
	quit()
