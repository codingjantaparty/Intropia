extends SceneTree
# Reuse the city's compact collision data, independent of streamed visual cells.
func _initialize():
	var f=FileAccess.open("res://stream/dublin.bin",FileAccess.READ)
	f.seek(f.get_64())
	var meta=f.get_var()
	var boxes=meta[3].filter(func(b):return b.has("nav"))
	var data=NavigationMeshSourceGeometryData3D.new()
	var floor_mesh=PlaneMesh.new()
	floor_mesh.size=Vector2(639.5,639.5)
	data.add_faces(floor_mesh.get_faces(),Transform3D.IDENTITY)
	for loop in meta[4]:data.add_projected_obstruction(loop,-1.,6.,false)
	var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/city_sandbox_config.json"))
	for prop in cfg.props:
		boxes.append({"center":Vector3(prop[1],.5,prop[2]),"half":Vector3(.8 if prop[0]=="barricade" else .25,.5,.25),"basis":Basis.IDENTITY})
	for box in boxes:
		if box.center.y+box.half.y<.25:continue
		# Leave extra width at corners for avoidance and waypoint rounding.
		var span=box.half+Vector3(.30,0,.30)
		var poly=PackedVector3Array()
		for corner in [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]:
			poly.append(box.center+box.basis*(span*corner))
		data.add_projected_obstruction(poly,-.5,4.0,false)
	var mesh=NavigationMesh.new()
	mesh.cell_size=.4
	mesh.cell_height=.1
	mesh.agent_radius=.8
	mesh.agent_height=1.8
	mesh.agent_max_climb=.3
	mesh.agent_max_slope=40
	mesh.edge_max_error=.5
	NavigationServer3D.bake_from_source_geometry_data(mesh,data)
	if mesh.get_polygon_count()==0:
		push_error("Empty city navigation mesh")
		quit(1)
		return
	print("Dublin walkways: ",mesh.get_polygon_count()," polygons")
	quit(ResourceSaver.save(mesh,"res://navigation/walkways.res"))

