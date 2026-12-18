extends SceneTree
var game
var c
func _initialize():run.call_deferred()
func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.hud.hide()
	c=game.combat
	assert(c.bat.has_meta("baseball"))
	await shot("held")
	c.aiming=true
	await shot("aim")
	c.aiming=false
	c.begin("swing")
	c.clock=c.DURATION.swing*.46
	await shot("swing")
	quit()
func shot(title):
	game.player.pose(game.motion,0)
	c.tick(0)
	var focus=c.bat.to_global(Vector3.DOWN*c.Bat.GRIP)
	game.cam.position=focus+Vector3(.34,-.23,-.28)
	if title=="aim":game.cam.position=focus+Vector3(-.22,.05,-.42)
	if title=="swing":game.cam.position=focus+Vector3(.39,.28,-.18)
	game.cam.fov=31
	game.cam.look_at(focus)
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/"+title+".png"))
