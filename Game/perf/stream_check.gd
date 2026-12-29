extends "res://main.gd"
func _ready():
	super._ready()
	test=true
	call_deferred("run_route")

func run_route():
	var peak=0
	var minimum=district.index.size()
	var last_memory=0
	var baseline=0
	var worst=0
	var roads=[Vector3(-52,0,52),Vector3(-52,0,-52),Vector3(52,0,-52),Vector3(52,0,52)]
	for lap in 4:
		set_quality([0,1,2,2][lap])
		pos=roads[0]
		district.update_at(pos,true)
		for side in 4:
			var end=roads[(side+1)%4]
			for step in 260:
				pos=pos.move_toward(end,.4)
				district.update_at(pos)
				var count=district.live.size()
				peak=maxi(peak,count)
				minimum=mini(minimum,count)
				assert(count<district.index.size())
				var p=Vector2(pos.x,pos.z)
				for key in district.index:
					var d=district.distance_to_cell(key,p)
					if d<district.radius-2.1:
						assert(district.live.has(key) and district.live[key].visible)
					if district.live.has(key):assert(d<=district.radius+district.PREFETCH+district.RETAIN+2.1)
				if step%8==0:await get_tree().process_frame
				else:OS.delay_usec(200)
				worst=maxi(worst,cycle.fixtures.size())
		await get_tree().process_frame
		district.update_at(roads[0],true)
		await get_tree().process_frame
		last_memory=OS.get_static_memory_usage()
		if lap==2:baseline=last_memory
		print("lap ",lap," resident ",district.live.size()," RAM ",last_memory)
	assert(district.evictions>100 and district.loads-district.evictions==district.live.size())
	assert(worst<48 and last_memory-baseline<1024*1024)
	print("PASS streaming min=",minimum," peak=",peak," total=",district.index.size()," unloads=",district.evictions," lamps=",worst," repeat memory delta=",last_memory-baseline)
	get_tree().quit()

