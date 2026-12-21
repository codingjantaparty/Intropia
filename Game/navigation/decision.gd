@tool
extends BTAction

@export var intent:String

func _tick(delta:float)->Status:
	# Resolve priority again next tick so a threat can interrupt any route.
	return SUCCESS if agent.perform(intent,delta) else FAILURE
