extends RefCounted
# Drop-in island world adapter matching the API used across gameplay, HUD, and netcode.
const Layout=preload("res://island/layout.gd")
const LIMIT=Layout.LIMIT
const SIDE=1024
const SCALE=1.6
const STALL=Vector2(-68,146) # Coffee shop patio interaction spot
const SPIRE=Vector2(228,-158) # Ferris wheel landmark pin
const STATUE=Vector2(0,0)     # Central Spawn Plaza fountain pin
const CROSSINGS=[]
# Interactive points inside the island (used by the E prompt and HUD).
const RIDES={
	"carousel":Vector3(142,0,-96),
	"ferris":Vector3(210,0,-158),
	"coaster":Vector3(155,0,-178),
	"club":Vector3(147,0,36),
}
const RIDE_RANGE=11.0
# Flagged buildable plots (top-left residential block), mirrored by builder.gd.
const PLOTS=[Vector3(-268,0,-64),Vector3(-228,0,-64),Vector3(-188,0,-64)]
const PLOT_RANGE=13.0
static var facade:ShaderMaterial
static var radar:Texture2D
static var builder:Node3D

static func location(p:Vector3):
	return Layout.location(p)

static func normal(p:Vector3,r:float,use_height:bool=false):
	return Layout.collision_normal(p,r,use_height)

static func materials():
	if facade:return
	facade=ShaderMaterial.new()
	facade.shader=preload("res://island/fronts.gdshader")

static func surface(parent:Node3D):
	materials()
	# The terrain mesh uses the same samples as the vehicle collision shape.
	var tex:Texture2D=preload("res://island/ground.png")
	radar=preload("res://island/radar.png")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://island/ground.gdshader")
	mat.set_shader_parameter("atlas",tex)
	mat.set_shader_parameter("coverage",preload("res://island/terrain_weights.png"))
	mat.set_shader_parameter("detail_map",preload("res://island/ground_detail.png"))
	mat.set_shader_parameter("map_span",Layout.MAP_SPAN)
	var tile=MeshInstance3D.new()
	tile.name="IslandGround"
	tile.mesh=preload("res://island/land.res")
	tile.material_override=mat
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tile)

	# Elevated 50 cm pedestrian footpath & concrete curbs along the road contour.
	var sw_mat=ShaderMaterial.new()
	sw_mat.shader=preload("res://island/sidewalk.gdshader")
	sw_mat.set_shader_parameter("detail_map",preload("res://island/ground_detail.png"))
	var sidewalks=MeshInstance3D.new()
	sidewalks.name="RoadSidewalks"
	sidewalks.mesh=preload("res://island/sidewalks.res")
	sidewalks.material_override=sw_mat
	sidewalks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(sidewalks)

	# The pool retains its own surface; Nature Park stream, lake, and pond use coast-styled water.
	var lake_mat=ShaderMaterial.new()
	lake_mat.shader=preload("res://island/river_water.gdshader")
	var lake=MeshInstance3D.new()
	lake.name="LakeWater"
	lake.mesh=preload("res://island/river.res")
	lake.material_override=lake_mat
	lake.position.y=Layout.RIVER_WATER_Y
	lake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lake)

	var pool_plane=PlaneMesh.new()
	pool_plane.size=Vector2(120.0,100.0)
	pool_plane.subdivide_width=32
	pool_plane.subdivide_depth=32
	var pool_mat=ShaderMaterial.new()
	pool_mat.shader=preload("res://island/surface_water.gdshader")
	pool_plane.material=pool_mat
	var pool_w=MeshInstance3D.new()
	pool_w.name="PoolWater"
	pool_w.mesh=pool_plane
	pool_w.position=Vector3(-196.0,0.09,212.0)
	pool_w.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pool_w)

	# Huge surrounding ocean plane extending well past the horizon on all 4 sides!
	var ocean_mesh=PlaneMesh.new()
	ocean_mesh.size=Vector2(2600.0,2600.0)
	ocean_mesh.subdivide_width=64
	ocean_mesh.subdivide_depth=64
	var ocean_mat=ShaderMaterial.new()
	ocean_mat.shader=preload("res://island/water.gdshader")
	ocean_mesh.material=ocean_mat
	var ocean=MeshInstance3D.new()
	ocean.name="Ocean"
	ocean.mesh=ocean_mesh
	ocean.position.y=Layout.WATER_Y
	ocean.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ocean)

static func block(root,arrays):
	materials()
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=facade
	root.add_child(instance)
