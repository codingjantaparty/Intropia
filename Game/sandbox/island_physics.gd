extends Node3D
# Jolt Physics static world counterparts for the Social Island layout & props.
# Keeps ROAD (layer 2) and SOLID (layer 4) colliders independent of rendering.
const Vehicle=preload("res://sandbox/physics_vehicle.gd")
const L=preload("res://island/layout.gd")
var config=JSON.parse_string(FileAccess.get_file_as_string("res://config/physics_bodies.json"))
var bus
var incoming={}
var proxies={}
var _prop_body:StaticBody3D
var _tag_bodies={}

func box(body:CollisionObject3D,size:Vector3,center:Vector3=Vector3.ZERO,rot:Basis=Basis.IDENTITY):
	var shape=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	shape.transform=Transform3D(rot,center)
	body.add_child(shape)
	return shape

func cylinder(body:CollisionObject3D,radius:float,height:float,center:Vector3):
	var shape=CollisionShape3D.new()
	shape.shape=CylinderShape3D.new()
	shape.shape.radius=radius
	shape.shape.height=height
	shape.position=center
	body.add_child(shape)
	return shape

func fixed(label:String,pose:Transform3D,layer:int)->StaticBody3D:
	var b=StaticBody3D.new()
	b.name=label
	b.collision_layer=layer
	b.collision_mask=0
	b.transform=pose
	add_child(b)
	return b

func _add_segment_wall(body:StaticBody3D,a:Vector2,b:Vector2,thick:float,height:float):
	var d=b-a
	var length=d.length()
	if length<0.05:return
	var dir=d/length
	var mid=(a+b)*0.5
	var basis=Basis(Vector3(dir.x,0.0,dir.y),Vector3.UP,Vector3(-dir.y,0.0,dir.x))
	box(body,Vector3(length+thick*0.4,height,thick),Vector3(mid.x,height*0.5,mid.y),basis)

func setup(city):
	bus=city
	L.ensure_collision()
	var game=city.g
	# Broad flat island + dock road surface (layer 2).
	var ground=fixed("Asphalt",Transform3D.IDENTITY,Vehicle.ROAD)
	box(ground,Vector3(700.0,1.0,700.0),Vector3(0.0,-0.5,0.0))

	# Buildings, walls, fountain, waterfall cliff, amusement cores (layer 4).
	var world_solid=fixed("Scenery",Transform3D.IDENTITY,Vehicle.SOLID)
	for rect in L._solids:
		var c=rect.get_center()
		box(world_solid,Vector3(rect.size.x,10.0,rect.size.y),Vector3(c.x,5.0,c.y))
	for entry in L._circles:
		var cc:Vector2=entry[0]
		var cr:float=entry[1]
		cylinder(world_solid,cr,6.0,Vector3(cc.x,3.0,cc.y))

	# Ocean shoreline perimeter walls (leaving the wooden dock open, fencing its outer edges).
	var shore_body=fixed("Shoreline",Transform3D.IDENTITY,Vehicle.SOLID)
	var segs=128
	var pts=[]
	for i in segs:
		var ang=float(i)/segs*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var lo=180.0
		var hi=320.0
		for _j in 12:
			var mid=(lo+hi)*0.5
			if L.island_sdf(dir*mid)<-1.0:lo=mid
			else:hi=mid
		pts.append(dir*lo)
	var dock=L.DOCK_RECT
	for i in segs:
		var p0:Vector2=pts[i]
		var p1:Vector2=pts[(i+1)%segs]
		var mid=(p0+p1)*0.5
		if dock.grow(1.5).has_point(mid):continue
		_add_segment_wall(shore_body,p0,p1,1.4,4.0)
	_add_segment_wall(shore_body,Vector2(dock.position.x,dock.position.y),Vector2(dock.position.x,dock.end.y),0.8,3.0)
	_add_segment_wall(shore_body,Vector2(dock.end.x,dock.position.y),Vector2(dock.end.x,dock.end.y),0.8,3.0)
	_add_segment_wall(shore_body,Vector2(dock.position.x,dock.end.y),Vector2(dock.end.x,dock.end.y),0.8,3.0)

	# Nature Park lake perimeter walls (skipping the walkable wooden bridge).
	var lake_body=fixed("LakeRim",Transform3D.IDENTITY,Vehicle.SOLID)
	var l_center=Vector2(-118.0,-166.0)
	var l_segs=64
	var l_pts=[]
	for i in l_segs:
		var ang=float(i)/l_segs*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var lo=0.0
		var hi=80.0
		for _j in 10:
			var mid=(lo+hi)*0.5
			if L.lake_sdf(l_center+dir*mid)<0.0:lo=mid
			else:hi=mid
		l_pts.append(l_center+dir*lo)
	for i in l_segs:
		var lp0:Vector2=l_pts[i]
		var lp1:Vector2=l_pts[(i+1)%l_segs]
		if ((lp0+lp1)*0.5).distance_squared_to(L.BRIDGE_CENTER)<64.0:continue
		if lp0.distance_to(lp1)<18.0:_add_segment_wall(lake_body,lp0,lp1,1.0,3.0)
	# Also fence the smaller upper-west pond lobe around (-224, -222).
	var p_center=Vector2(-224.0,-222.0)
	var p_segs=40
	var p_pts=[]
	for i in p_segs:
		var ang=float(i)/p_segs*TAU
		var dir=Vector2(cos(ang),sin(ang))
		var lo=0.0
		var hi=40.0
		for _j in 10:
			var mid=(lo+hi)*0.5
			if L.lake_sdf(p_center+dir*mid)<0.0:lo=mid
			else:hi=mid
		p_pts.append(p_center+dir*lo)
	for i in p_segs:
		var pp0:Vector2=p_pts[i]
		var pp1:Vector2=p_pts[(i+1)%p_segs]
		if ((pp0+pp1)*0.5).distance_squared_to(L.BRIDGE_CENTER)<64.0:continue
		if pp0.distance_to(pp1)<14.0:_add_segment_wall(lake_body,pp0,pp1,1.0,3.0)

	# Street furniture & props (tables, chairs, benches, trees, lamps, fences, etc.)
	rebuild_props()

	# Configure every Jolt vehicle in the fleet (Kamraz + Taxi Sedan).
	for v in game.fleet:
		if v is Vehicle:
			v.bus=city
			var kind="taxi_sedan" if v.get_meta("taxi",false) else "kamraz"
			v.configure(config[kind])
		else:
			add_proxy(v)

func _add_prop_shape(body:StaticBody3D,prop:Dictionary):
	var h=maxf(1.4,float(prop.h))
	var c:Vector2=prop.c
	if prop.t==0:
		cylinder(body,float(prop.r),h,Vector3(c.x,h*0.5,c.y))
	else:
		var u:Vector2=prop.u
		var v:Vector2=prop.v
		var half:Vector2=prop.half
		var basis=Basis(Vector3(u.x,0.0,u.y),Vector3.UP,Vector3(v.x,0.0,v.y))
		box(body,Vector3(half.x*2.0,h,half.y*2.0),Vector3(c.x,h*0.5,c.y),basis)

func rebuild_props():
	if is_instance_valid(_prop_body):_prop_body.queue_free()
	for tb in _tag_bodies.values():
		if is_instance_valid(tb):tb.queue_free()
	_tag_bodies.clear()
	_prop_body=fixed("Props",Transform3D.IDENTITY,Vehicle.SOLID)
	for prop in L._props:
		if not prop.active:continue
		var tag:String=prop.get("tag","")
		if tag.is_empty():
			_add_prop_shape(_prop_body,prop)
		else:
			if not _tag_bodies.has(tag):
				_tag_bodies[tag]=fixed("PropTag_"+tag,Transform3D.IDENTITY,Vehicle.SOLID)
			_add_prop_shape(_tag_bodies[tag],prop)

func rebuild_prop_tag(tag:String):
	if _tag_bodies.has(tag):
		if is_instance_valid(_tag_bodies[tag]):_tag_bodies[tag].queue_free()
		_tag_bodies.erase(tag)
	if not L._prop_tags.has(tag):return
	var b=fixed("PropTag_"+tag,Transform3D.IDENTITY,Vehicle.SOLID)
	_tag_bodies[tag]=b
	for idx in L._prop_tags[tag]:
		var prop=L._props[idx]
		if prop.active:_add_prop_shape(b,prop)

func reset():
	incoming.clear()
	for v in proxies:reset_proxy(v)

func add_proxy(v):
	var b=RigidBody3D.new()
	b.name="TrafficContact"
	b.set_meta("traffic_owner",v)
	b.mass=1100.0
	b.gravity_scale=0.0
	b.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	b.linear_damp=0.0
	b.axis_lock_linear_y=true
	b.lock_rotation=true
	b.continuous_cd=true
	var half=bus.g.Actors.size_of(v)
	box(b,Vector3(half.x*2.0,1.33,half.y*2.0),Vector3.UP*0.83)
	add_child(b)
	proxies[v]={"body":b,"sent":Vector3.ZERO,"prior":v.position,"push":Vector3.ZERO}
	v.visibility_changed.connect(reset_proxy.bind(v))
	reset_proxy(v)

func reset_proxy(v):
	var p=proxies[v]
	p.body.freeze=true
	p.body.collision_layer=Vehicle.FLEET if v.visible else 0
	p.body.collision_mask=Vehicle.SUV if v.visible else 0
	p.body.transform=v.transform
	p.body.force_update_transform()
	p.body.linear_velocity=Vector3.ZERO
	p.push=Vector3.ZERO
	p.prior=v.position
	p.sent=Vector3.ZERO
	p.body.freeze=not v.visible

func previous_velocity(v):
	return incoming.get(v,Vector3.ZERO)

func _physics_process(dt):
	if not bus or bus.g.paused or bus.g.studio:return
	for v in bus.g.fleet:
		if not v.visible:continue
		if v is Vehicle:
			incoming[v]=v.linear_velocity
			continue
		if not proxies.has(v):continue
		var p=proxies[v]
		var b=p.body
		var delta=v.position-p.prior
		if delta.length()>2.0:
			reset_proxy(v)
			delta=Vector3.ZERO
		p.push=(p.push+b.linear_velocity-p.sent).move_toward(Vector3.ZERO,dt*5.0)
		v.position=b.position+delta
		if bus.g.driving and v==bus.g.car:bus.g.pos=v.position
		b.transform=Transform3D(v.basis,v.position-delta)
		b.linear_velocity=delta/dt+p.push
		incoming[v]=b.linear_velocity
		p.sent=b.linear_velocity
		p.prior=v.position
