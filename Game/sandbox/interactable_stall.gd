extends RefCounted
class_name InteractableStall
var point=Vector3(-8.49,0,4.9)
var stand

func spawn(g):
	if not stand:
		var k=preload("res://kit.gd").new(g)
		k.put(0,.52,0,1.65,1,.7,"884231")
		k.put(0,2,0,2,.14,1,"ee7831")
		k.sign_at(0,1.65,.4,"CHAI TAPRI",.21)
		stand=k.finish()
	point=g.pos-g.player.basis.z*1.6
	stand.position=point
	stand.rotation.y=g.player.rotation.y

func interact(bus):
	var g=bus.g
	if g.driving or g.pos.distance_to(point)>bus.cfg.chaiRange:return false
	if g.cash>=bus.cfg.chaiCost and bus.body.drinking<=0:
		g.cash-=bus.cfg.chaiCost
		g.health=minf(100,g.health+bus.cfg.chaiHealth)
		bus.body.stamina=bus.cfg.staminaMax
		bus.body.drinking=bus.cfg.reactionSeconds
	return true
