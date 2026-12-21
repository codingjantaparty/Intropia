extends RefCounted
var hp:int
var meleeHitsTaken=0

func _init(maximum):
	hp=int(maximum)

func damage(amount):
	if hp<=0:return
	meleeHitsTaken+=1
	hp=maxi(0,hp-int(amount))

