extends "res://main.gd"
var timings=[]
var last=0
var triangles=0.0
var draws=0.0
var physics=0.0
func _ready():
	super._ready()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	set_physics_process(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("Startup ms ",Time.get_ticks_msec()," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," RAM MiB ",OS.get_static_memory_usage()/1048576.0)
func _process(dt):
	super._process(dt)
	var now=Time.get_ticks_usec()
	if frames>60:
		timings.append((now-last)*.001)
		triangles+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	last=now
	pos=Vector3(-2,0,50-maxi(0,frames-60)*.25)
	player.position=pos
	_physics_process(1.0/60)
	if frames>60:physics+=Time.get_ticks_usec()-now
	if frames==460:
		timings.sort()
		print("ROUTE ms avg=",timings.reduce(func(a,b):return a+b)/400," median=",timings[200]," p95=",timings[380]," p99=",timings[396]," physics=",physics/400000," primitives=",triangles/400," draws=",draws/400)
		print("Cells loaded ",district.live.size()," of ",district.index.size()," evictions ",district.evictions)
		print("RAM MiB ",OS.get_static_memory_usage()/1048576.0," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		get_tree().quit()

