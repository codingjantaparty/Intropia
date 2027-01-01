extends SceneTree
# Run with --headless --path Game --script res://perf/hairstyle_check.gd
class OfflineLobby extends "res://net/lobby.gd":
	func probe_server():pass

func _initialize():
	run.call_deferred()

func run():
	var lobby=OfflineLobby.new()
	lobby.room=preload("res://net/room.gd").new()
	root.add_child(lobby.room)
	root.add_child(lobby)
	assert(lobby.player_buttons[0].text=="Male" and lobby.input_name.text=="Male")
	assert(lobby.player_buttons[1].text=="Female")
	for tone in 5:
		var pick=lobby.tone_buttons[tone].button
		pick.pressed.emit()
		assert(pick.button_pressed and lobby.choice.z==tone and pick.text==lobby.Avatar.OPTIONS[2][tone])
		for tile in lobby.hair_buttons:
			var region=tile.image.texture.region
			assert(region.size.y>0 and region.position.y==tone*region.size.y)
	lobby.tone_buttons[0].button.pressed.emit()
	var unique=[]
	for i in 5:
		var hair=lobby.actor.hair
		assert(hair.visible and hair.mesh and hair.mesh not in unique)
		assert(hair.material_override.shader==lobby.actor.Styles.BLACK)
		var button=lobby.hair_buttons[i].button
		assert(button.button_pressed and button.text==lobby.actor.Styles.NAMES[i])
		unique.append(hair.mesh)
		lobby.hair_buttons[i+1].button.pressed.emit()
	assert(lobby.hair_buttons[5].button.text=="Bald" and not lobby.actor.hair.visible)
	for part in lobby.actor.visual.find_children("*","MeshInstance3D",true,false):
		var mname=part.mesh.surface_get_material(0).resource_name
		if mname.begins_with("Wolf3D_Hair") or mname=="haircut":
			assert(not part.visible)
	lobby.select_player(1)
	assert(lobby.input_name.text=="Female")
	assert(lobby.hair_buttons[2].button.visible and not lobby.hair_buttons[3].button.visible)
	lobby.input_name.text="Custom"
	assert(not lobby.actor.hair and lobby.choice.y==0)
	lobby.cycle(1,-1)
	assert(lobby.hair_buttons[2].button.text=="Auburn" and lobby.hair_buttons[2].button.button_pressed)
	lobby.cycle_model()
	assert(lobby.model_picker.visible and lobby.model_name.text=="Zoya" and lobby.character==2)
	assert(lobby.actor.skel.get_bone_count()==52 and lobby.actor.curl_joints.size()==30)
	assert(lobby.choice.y==0 and lobby.hair_label.text=="HAIR COLOUR")
	var last=lobby.hair_buttons[2].image.texture
	assert(last.region.size==Vector2(216,156) and last.region.end.x==last.atlas.get_width())
	lobby.cycle(1,1)
	lobby.select_gender(0)
	assert(not lobby.model_picker.visible)
	lobby.select_gender(1)
	assert(lobby.character==2 and lobby.choice.y==1)
	lobby.cycle_model()
	assert(lobby.character==1 and lobby.choice.y==2 and lobby.model_name.text=="Classic")
	print("PASS Zoya rig, preview cells and independent female model choices")
	lobby.select_player(0)
	assert(lobby.input_name.text=="Custom")
	assert(lobby.choice.y==5 and not lobby.actor.hair.visible)
	lobby.cycle(1,1)
	assert(lobby.actor.hair.visible and lobby.actor.hair.mesh==unique[0])
	lobby.cycle(1,-2)
	lobby.cycle(0,1)
	lobby.cycle(2,1)
	assert(lobby.actor.hair.mesh==unique[4])
	print("PASS five distinct black styles, bald, independent selections and wraparound")

	var game=preload("res://main.tscn").instantiate()
	game.look=lobby.choice
	root.add_child(game)
	game.toggle_studio()
	for model in [game.player,game.seated_player]+game.studio.models:
		assert(model.hair.visible and model.hair.mesh==unique[4])
	var actor=game.player
	actor.head.rotation.y=0.6
	actor.sync_rig()
	# Freeze gameplay and let Godot deliver the skeleton update to the attachment.
	game.process_mode=Node.PROCESS_MODE_DISABLED
	await process_frame
	await process_frame
	var socket=actor.hair.get_parent()
	assert(socket.transform.is_equal_approx(actor.skel.get_bone_global_pose(actor.bone_ids.Head)))
	print("PASS head tracking, walking rig, driver and all three inspection views")
	game.toggle_studio()
	game.queue_free()
	await process_frame
	quit()
