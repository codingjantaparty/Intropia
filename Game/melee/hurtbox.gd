extends RefCounted
# Combat-only sphere, kept separate from locomotion bounds.
var entityId:int
var zone:String
var surfaceType="FLESH"
var anchor:Node3D
var bone:int
var local:Vector3
var radius:float

func _init(entity,node,index,offset,size,label):
	entityId=entity.get_instance_id()
	anchor=node
	bone=index
	local=offset
	radius=size
	zone=label

func center():
	return anchor.to_global(local if bone<0 else anchor.get_bone_global_pose(bone)*local)

# Solve the segment vs expanded sphere quadratic, including initial overlap.
func sweep(a,b,r):
	var c=center()
	var d=b-a
	var v=a-c
	var outside=v.length_squared()-(radius+r)*(radius+r)
	var t=0.0
	if outside>0:
		var projection=v.dot(d)
		var disc=projection*projection-d.length_squared()*outside
		if projection>=0 or disc<0:return {}
		t=(-projection-sqrt(disc))/d.length_squared()
		if t>1:return {}
	var normal=(a+d*t-c).normalized()
	return {"fraction":t,"hitPoint":c+normal*radius,"hitNormal":normal,"hitZone":zone,"surfaceType":surfaceType,"targetId":entityId}

