extends RefCounted
# Heights are in grid units so Jolt can use a uniform collision scale.
const SHAPE=preload("res://island/relief.res")
const STEP=2.
static var samples:PackedFloat32Array=SHAPE.map_data

static func height(p:Vector2)->float:
	var n=SHAPE.map_width
	var grid=p/STEP+Vector2.ONE*((n-1)*.5)
	var x=floori(grid.x)
	var z=floori(grid.y)
	if x<0 or z<0 or x>=n-1 or z>=n-1:return 0.
	var i=z*n+x
	var u=grid.x-x
	var v=grid.y-z
	# Follow the rendered triangles. Bilinear filtering rounds off ridges.
	if u+v<=1.:
		return STEP*(samples[i]*(1.-u-v)+samples[i+1]*u+samples[i+n]*v)
	return STEP*(samples[i+n+1]*(u+v-1.)+samples[i+n]*(1.-u)+samples[i+1]*(1.-v))

static func normal(p:Vector2,r=.55)->Vector3:
	var dx=Vector2(r,0)
	var dz=Vector2(0,r)
	return Vector3(height(p-dx)-height(p+dx),2.*r,height(p-dz)-height(p+dz)).normalized()
