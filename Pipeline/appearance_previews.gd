extends SceneTree
# Run Godot with --path Game --script ../Pipeline/appearance_previews.gd
# Each row is a skin tone. Columns follow the lobby's male then female options.
const Hero=preload("res://hero.gd")
const Avatar=preload("res://net/avatar.gd")
const SIZE=Vector2i(216,156)

func _initialize():
	bake.call_deferred()

func bake():
	var viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.transparent_bg=true
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_4X
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_energy=0.68
	camera.environment.ambient_light_color=Color("ffefe5")
	viewport.add_child(camera)
	for i in 2:
		var light=DirectionalLight3D.new()
		viewport.add_child(light)
		light.rotation_degrees=Vector3(-34,[36,150][i],0)
		light.light_energy=[1.2,1.4][i]
		light.light_color=Color("fff1e4" if i==0 else "ffb579")
	var columns=Avatar.hair_column(Hero.MODELS.size())
	var sheet=Image.create(SIZE.x*columns,SIZE.y*Avatar.SKIN.size(),false,Image.FORMAT_RGBA8)
	var column=0
	for character in Hero.MODELS.size():
		var actor=Hero.new(character)
		viewport.add_child(actor)
		actor.rotation.y=PI-0.45
		actor.pose(preload("res://motion.gd").new(),0)
		actor.set_process(false)
		camera.size=[0.355,0.36,0.365][character]
		camera.position=Vector3(0,[1.695,1.531,1.53][character],4)
		await process_frame
		for style in Avatar.options(character,1).size():
			for tone in Avatar.SKIN.size():
				Avatar.apply(actor,Vector3i(0,style,tone))
				await RenderingServer.frame_post_draw
				var tile=viewport.get_texture().get_image()
				tile.convert(Image.FORMAT_RGBA8)
				tile.fix_alpha_edges()
				sheet.blit_rect(tile,Rect2i(Vector2i.ZERO,SIZE),Vector2i(column,tone)*SIZE)
			column+=1
		actor.free()
	var error=sheet.save_png("res://assets/Characters/appearance_previews.png")
	print("Appearance previews ",sheet.get_size()," ",error_string(error))
	quit(error)
