extends RefCounted
var drops=[]
func drop(bus,actor):
	var k=preload("res://kit.gd").new(bus.g)
	k.put(0,.1,0,.24,.036,.12,"55be70")
	k.put(0,.06,0,.36,.014,.36,"f6d063","light")
	var node=k.finish()
	node.position=actor.position
	var weapon=actor.get_meta("weapon_id","")
	if weapon=="baseball_bat":
		var bat=bus.g.combat.Bat.baseball(node)
		bat.rotation.x=PI*.5
		bat.position.y=.16
	drops.append({"node":node,"life":bus.cfg.lootSeconds,"weapon":weapon})

func tick(bus,dt):
	for item in drops.duplicate():
		item.life-=dt
		var g=bus.g
		var distance=item.node.position.distance_to(g.pos)
		if item.life>0 and (distance>bus.cfg.pickupRadius or g.driving):continue
		if item.life>0:
			g.cash+=randi_range(bus.cfg.cashRange[0],bus.cfg.cashRange[1])
			if item.weapon=="baseball_bat" and not g.combat.carrying():
				g.combat.slots[0]="Baseball bat"
				g.combat.airborne=false
				g.combat.bat.hide()
		item.node.queue_free()
		drops.erase(item)
