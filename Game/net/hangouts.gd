extends RefCounted
# Island furniture registers its own seats in deterministic build order.
const L=preload("res://island/layout.gd")
var seats=[]
var spots=L.DISTRICTS
var plot_base=0
var plot_slot=-1
const GARDEN_SEATS=6

func reserve_gardens(count):
	plot_base=seats.size()
	seats.resize(plot_base+count*GARDEN_SEATS)

func begin_garden(index):
	plot_slot=plot_base+index*GARDEN_SEATS

func add(label,frame,point,yaw=0.0,meta={}):
	# point.y is the seat surface. Keep deck height separate from the seat height.
	var p=frame*point
	var dir=frame.basis*Vector3.FORWARD.rotated(Vector3.UP,yaw)
	var facing=atan2(-dir.x,-dir.z)
	var seat={"label":label,"pos":Vector3(p.x,frame.origin.y,p.z),"height":point.y,"yaw":facing}
	if label=="Bench":seat.slot=point.x
	for k in meta:seat[k]=meta[k]
	if plot_slot>=0:
		seats[plot_slot]=seat
		plot_slot+=1
	else:seats.append(seat)

func get_seat(index):
	return seats[index] if index>=0 and index<seats.size() else null

func nearest(pos,net=null):
	var best=1.88*1.88
	var index=-1
	for i in seats.size():
		var seat=seats[i]
		if not seat:continue
		var d=pos.distance_squared_to(seat.pos)
		if d>=best or (net and net.taken("seat",i)):continue
		best=d
		index=i
	return index
