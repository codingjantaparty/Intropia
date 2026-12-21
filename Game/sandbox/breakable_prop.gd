extends RefCounted
class_name BreakableProp
const Kit=preload("res://kit.gd")
var bus
var node
var body
var kind
var height=1.0
var time=0.0

func _init(city,entry):
	bus=city
	kind=entry[0]
	var k=Kit.new(city.g)
	match kind:
		"cone":
			k.put(0,.3,0,.36,.6,.36,"ff6323","cap")
			k.put(0,.35,0,.24,.11,.24,"ffffff","cap")
			k.put(0,.04,0,.48,.08,.48,"332f36")
		"chair":
			k.put(0,.45,0,.52,.06,.5,"e04534")
			k.put(0,.72,-.22,.52,.55,.06,"dd3827")
			for x in [-.2,.2]:
				for z in [-.2,.2]:k.put(x,.22,z,.06,.44,.06,"d43a27")
		"crate":
			for i in 4:k.put(0,.07+i*.14,0,.74,.12,.56,"b37b43")
			for i in 8:k.put((i%4-1.5)*.15,.6,(-.11 if i<4 else .11),.16,.16,.16,"ffae20","orb")
		"barricade":
			for x in [-.64,.64]:k.put(x,.45,0,.08,.9,.12,"503737")
			for i in 8:k.put((i-3.5)*.2,.76,0,.2,.28,.09,"ff542e" if i%2 else "ffffff")
		"pole":
			height=1.7
			k.put(0,.85,0,.12,height,.12,"606170","round")
	node=k.finish()
	node.position=Vector3(entry[1],0,entry[2])
	node.position.y=bus.g.combat.floor_y(node.position)
	bus.g.combat.world.box(Vector3.UP*height*.5,Vector3(1.6 if kind=="barricade" else .5,height,.5),"WOOD_SOLID" if kind=="crate" else ("METAL" if kind=="pole" else "GENERIC_SOLID"),node)

func strike(velocity,by_vehicle=false):
	if not node.visible or velocity.length()<bus.cfg.breakImpulse:return
	node.hide()
	var fx=bus.g.combat.router.fx
	if not by_vehicle:fx.sound(["wood1","wood2"] if kind=="crate" else ["solid1","clang1"],node.position,velocity.length())
	fx.burst("paint_chips",node.position+Vector3.UP*.5,velocity.normalized())
	body=RigidBody3D.new()
	bus.g.add_child(body)
	body.position=node.position+Vector3.UP*height*.5
	var shape=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(.5,height,.5)
	body.add_child(shape)
	var copy=node.duplicate()
	body.add_child(copy)
	copy.position=Vector3.DOWN*height*.5
	copy.show()
	body.apply_impulse(velocity.limit_length(10)+Vector3.UP*3,Vector3.UP*.3)
	time=bus.cfg.debrisSeconds

func tick(dt):
	if not body:return
	time-=dt
	if time<=0:
		body.queue_free()
		body=null
