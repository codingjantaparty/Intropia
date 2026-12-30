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
	"ferris":Vector3(228,0,-158),
	"coaster":Vector3(124,0,-206),
	"club":Vector3(139,0,36),
}
const RIDE_RANGE=9.0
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
	# Load crisp baked island ground & radar textures
	var tex:Texture2D=load("res://island/ground.png")
	radar=load("res://island/radar.png")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://island/ground.gdshader")
	mat.set_shader_parameter("atlas",tex)
	mat.set_shader_parameter("map_span",Layout.MAP_SPAN)
	var plane=PlaneMesh.new()
	plane.size=Vector2(Layout.MAP_SPAN,Layout.MAP_SPAN)
	plane.material=mat
	var tile=MeshInstance3D.new()
	tile.name="IslandGround"
	tile.mesh=plane
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tile)

	# Dedicated shimmering 3D translucent water sheets for the Swimming Pool & Nature Park Lake!
	var pool_plane=PlaneMesh.new()
	pool_plane.size=Vector2(120.0,100.0)
	pool_plane.subdivide_width=32
	pool_plane.subdivide_depth=32
	var pool_mat=ShaderMaterial.new()
	pool_mat.shader=preload("res://island/surface_water.gdshader")
	pool_mat.set_shader_parameter("water_kind",0)
	pool_plane.material=pool_mat
	var pool_w=MeshInstance3D.new()
	pool_w.name="PoolWater"
	pool_w.mesh=pool_plane
	pool_w.position=Vector3(-196.0,0.09,212.0)
	pool_w.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pool_w)

	var lake_plane=PlaneMesh.new()
	lake_plane.size=Vector2(220.0,160.0)
	lake_plane.subdivide_width=40
	lake_plane.subdivide_depth=32
	var lake_mat=ShaderMaterial.new()
	lake_mat.shader=preload("res://island/surface_water.gdshader")
	lake_mat.set_shader_parameter("water_kind",1)
	lake_plane.material=lake_mat
	var lake_w=MeshInstance3D.new()
	lake_w.name="LakeWater"
	lake_w.mesh=lake_plane
	lake_w.position=Vector3(-164.0,0.06,-190.0)
	lake_w.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lake_w)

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

	# Natural sandy/rocky island embankment skirting all 4 sides down into the ocean
	var skirt_mat=StandardMaterial3D.new()
	skirt_mat.vertex_color_use_as_albedo=true
	skirt_mat.roughness=0.92
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs=128
	var top_pts=[]
	var bot_pts=[]
	var cols=[]
	for i in segs:
		var ang=float(i)/segs*TAU
		var dir=Vector2(cos(ang),sin(ang))
		# Binary search exact shoreline contour where island_sdf == 0
		var lo=180.0
		var hi=320.0
		for _j in 12:
			var mid=(lo+hi)*0.5
			if Layout.island_sdf(dir*mid)<0.0:lo=mid
			else:hi=mid
		var edge=dir*lo
		top_pts.append(Vector3(edge.x,0.02,edge.y))
		bot_pts.append(Vector3(edge.x*1.045,Layout.WATER_Y-0.8,edge.y*1.045))
		var sandy=edge.y>205.0 or (edge.x>120.0 and edge.y>115.0)
		cols.append(Color("e2c88e") if sandy else Color("7d7870"))
	for i in segs:
		var j=(i+1)%segs
		var c=cols[i]
		st.set_color(c)
		st.add_vertex(top_pts[i])
		st.add_vertex(top_pts[j])
		st.add_vertex(bot_pts[i])
		st.set_color(c.darkened(0.18))
		st.add_vertex(top_pts[j])
		st.add_vertex(bot_pts[j])
		st.add_vertex(bot_pts[i])
	st.generate_normals()
	var skirt=MeshInstance3D.new()
	skirt.name="IslandCoast"
	skirt.mesh=st.commit()
	skirt.material_override=skirt_mat
	skirt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(skirt)

static func block(root,arrays):
	materials()
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=facade
	root.add_child(instance)
