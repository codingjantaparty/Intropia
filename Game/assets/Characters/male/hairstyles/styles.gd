extends RefCounted

const SOURCE=preload("res://assets/Characters/male/hairstyles/delinquents_hairs.glb")
const BLACK=preload("res://assets/Characters/male/hairstyles/black.gdshader")
const NAMES=["Dairoku","Gaku","Hayanari","Hokuto","Umeji","Bald"]
const BALD=5
static var meshes={}
static var materials={}

static func prepare():
	# The GLB lays out five heads side by side. Share just the individual
	# meshes and their black materials, without the display translations.
	var collection=SOURCE.instantiate()
	for part in collection.find_children("*","MeshInstance3D",true,false):
		var style=String(part.get_parent().name).trim_suffix("Mesh")
		var black=ShaderMaterial.new()
		black.shader=BLACK
		black.set_shader_parameter("strands",part.mesh.surface_get_material(0).albedo_texture)
		meshes[style]=part.mesh
		materials[style]=black
	collection.free()

static func attach(skeleton:Skeleton3D,head_id:int) -> MeshInstance3D:
	if meshes.is_empty():prepare()
	var socket=BoneAttachment3D.new()
	socket.name="HairSocket"
	skeleton.add_child(socket)
	socket.bone_name=skeleton.get_bone_name(head_id)
	var hair=MeshInstance3D.new()
	hair.name="Hairstyle"
	socket.add_child(hair)
	# Convert the collection's Z-up scalp center into the male model's bind pose.
	var fit=Basis(Vector3.RIGHT,-PI/2).scaled(Vector3(0.94,0.93,0.96))
	var rest=Transform3D(fit,Vector3(0,1.698,0.032)-fit*Vector3(0,0,1.62))
	hair.transform=skeleton.get_bone_global_rest(head_id).affine_inverse()*rest
	return hair

static func select(hair:MeshInstance3D,index:int):
	if index<0 or index>=BALD:
		hair.hide()
		return
	var style=NAMES[index]
	hair.material_override=materials[style]
	hair.mesh=meshes[style]
	hair.show()
