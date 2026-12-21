@tool
extends BTAction
@export var destination_index=0

func _enter():
	agent.begin_leg(destination_index)

func _tick(_delta:float)->Status:
	return SUCCESS if agent.follow_path() else RUNNING

func _exit():
	agent.stop_walking()

