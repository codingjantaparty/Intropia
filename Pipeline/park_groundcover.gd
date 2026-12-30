extends SceneTree
# godot --headless --path Game --script ../Pipeline/park_groundcover.gd
# Read the source GLBs directly. Only the processed library and textures ship.
const OUT="res://island/undergrowth/"
const SOURCES=[
	"Bushes&Grasses/free_pack_-_stylized_grass.glb",
	"Forest_rocks/a_moss-covered_rock_or_mossy_boulder_3d_model.glb",
	"Forest_rocks/rock.glb",
	"Forest_rocks/stone.glb",
]
const MAPS=["grass","moss","rock","stone"]
var library=MeshLibrary.new()

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var credits="Nature Park ground cover and rocks\n\nAdapted for Intropia with centered pivots, reduced rock geometry, distance meshes, texture optimization and in-game shading.\n"
	for source in SOURCES.size():
		var state=GLTFState.new()
		state.handle_binary_image=GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
		var doc=GLTFDocument.new()
		var path="res://assets/"+SOURCES[source]
		var err=doc.append_from_file(path,state)
		if err!=OK:
			push_error("Could not read "+path)
			quit(1)
			return
		var root_node=doc.generate_scene(state)
		var meshes=root_node.find_children("*","MeshInstance3D",true,false)
		assert(meshes.size()==(9 if source==0 else 1))
		save_maps(meshes[0].mesh.surface_get_material(0),source)
		for node in meshes:
			var id=int(node.name.get_slice("_",2)) if not source else 9+source
			assert(id>=1 and id<=12 and id not in library.get_item_list())
			var xf=node.transform
			var parent=node.get_parent()
			while parent:
				xf=parent.transform*xf
				parent=parent.get_parent()
			var mesh=prepare(node.mesh,xf,source)
			mesh.resource_name="park_grass_%02d"%id if not source else "forest_"+MAPS[source]
			library.create_item(id)
			library.set_item_name(id,mesh.resource_name)
			library.set_item_mesh(id,mesh)
			print(mesh.resource_name," ",mesh.surface_get_array_index_len(0)/3," triangles")
		root_node.free()
		var info=state.json.asset.extras
		credits+="\n%s by %s\n%s\n%s\n"%[info.title,info.author,info.source,info.license]
	var result=ResourceSaver.save(library,OUT+"models.res",ResourceSaver.FLAG_COMPRESS)
	if result!=OK:push_error(error_string(result))
	var note=FileAccess.open("res://../Play/Groundcover-credits.txt",FileAccess.WRITE)
	note.store_string(credits)
	note.close()
	quit(result)

func save_maps(material,source):
	var albedo=material.albedo_texture.get_image()
	if source==0:
		albedo.fix_alpha_edges()
		albedo.save_png(OUT+"grass.png")
	else:
		albedo.resize(1024,1024,Image.INTERPOLATE_LANCZOS)
		albedo.save_jpg(OUT+MAPS[source]+".jpg",.93)
		if material.normal_texture:
			var normal=material.normal_texture.get_image()
			normal.resize(512,512,Image.INTERPOLATE_LANCZOS)
			normal.save_png(OUT+MAPS[source]+"_normal.png")

func prepare(mesh,xf,source):
	var data=mesh.surface_get_arrays(0)
	var positions=xf*data[Mesh.ARRAY_VERTEX]
	var bounds=AABB(positions[0],Vector3.ZERO)
	for v in positions:bounds=bounds.expand(v)
	var pivot=bounds.get_center()
	pivot.y=bounds.position.y
	# The grass pack is laid out on a sample grid. Keep its relative sizes
	# in metres but move each clump to the origin. Rocks use a unit footprint.
	var scale_factor=1. if source==0 else 1./maxf(bounds.size.x,bounds.size.z)
	var normals=data[Mesh.ARRAY_NORMAL]
	var transform_normals=xf.basis.inverse().transposed()
	for i in positions.size():
		positions[i]=(positions[i]-pivot)*scale_factor
		normals[i]=(transform_normals*normals[i]).normalized()
	data[Mesh.ARRAY_VERTEX]=positions
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TEX_UV2]=null
	var tangents=data[Mesh.ARRAY_TANGENT]
	if tangents!=null:
		for i in range(0,tangents.size(),4):
			var tangent=(xf.basis*Vector3(tangents[i],tangents[i+1],tangents[i+2])).normalized()
			tangents[i]=tangent.x
			tangents[i+1]=tangent.y
			tangents[i+2]=tangent.z
		data[Mesh.ARRAY_TANGENT]=tangents
	var levels={}
	if source==0:
		fan_grass(data)
	else:
		var reducer=ImporterMesh.new()
		reducer.add_surface(Mesh.PRIMITIVE_TRIANGLES,data)
		reducer.generate_lods(60.,30.,[])
		data=reducer.get_surface_arrays(0)
		var chosen=false
		for i in reducer.get_surface_lod_count(0):
			var indices=reducer.get_surface_lod_indices(0,i)
			if indices.size()>2048*3:continue
			if not chosen:
				data[Mesh.ARRAY_INDEX]=indices
				chosen=true
			else:
				levels[reducer.get_surface_lod_size(0,i)]=indices
		assert(chosen and not levels.is_empty())
		compact(data,levels)
	var result=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],levels)
	return result

func fan_grass(data):
	# The source pack faces a display camera. Fan the same textured quads
	# around their own roots so the clumps keep their volume from the side.
	var verts=data[Mesh.ARRAY_VERTEX]
	var normals=data[Mesh.ARRAY_NORMAL]
	var tangents=data[Mesh.ARRAY_TANGENT]
	var cards=[]
	for i in range(0,verts.size(),4):
		assert(data[Mesh.ARRAY_INDEX].slice(i/4*6,i/4*6+6)==PackedInt32Array([i,i+2,i+1,i,i+3,i+2]))
		cards.append(i)
	cards.sort_custom(func(a,b):return verts[a].distance_to(verts[a+1])>verts[b].distance_to(verts[b+1]))
	for rank in cards.size():
		var i=cards[rank]
		var pivot=(verts[i]+verts[i+2])*.5
		var edge=verts[i+1]-verts[i]
		var angle=atan2(edge.z,edge.x)
		# Cross the two widest sprays, then fill in the diagonals.
		var turn=Basis(Vector3.UP,angle+rank*PI*.45)
		for j in range(i,i+4):
			verts[j]=pivot+turn*(verts[j]-pivot)
			normals[j]=turn*normals[j]
			if tangents!=null:
				var t=turn*Vector3(tangents[j*4],tangents[j*4+1],tangents[j*4+2])
				tangents[j*4]=t.x
				tangents[j*4+1]=t.y
				tangents[j*4+2]=t.z
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TANGENT]=tangents

func compact(data,levels):
	# Remove vertices unused at every retained level, preserving UV seams.
	var used={}
	for indices in [data[Mesh.ARRAY_INDEX]]+levels.values():
		for id in indices:used.get_or_add(id,used.size())
	for field in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TANGENT]:
		if data[field]==null:continue
		var stride=4 if field==Mesh.ARRAY_TANGENT else 1
		var packed=data[field].slice(0,used.size()*stride)
		for id in used:
			for j in stride:packed[used[id]*stride+j]=data[field][id*stride+j]
		data[field]=packed
	data[Mesh.ARRAY_INDEX]=remap_indices(data[Mesh.ARRAY_INDEX],used)
	for key in levels:levels[key]=remap_indices(levels[key],used)

func remap_indices(indices,used):
	for i in indices.size():indices[i]=used[indices[i]]
	return indices
