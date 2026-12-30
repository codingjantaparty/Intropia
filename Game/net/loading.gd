extends Control
# A single, inexpensive canvas stays above the lobby and the first 3D frame.
const ART=preload("res://net/island_dusk.png")
const CREAM=Color("fff1d4")
const GOLD=Color("ffd28c")
var typeface=SystemFont.new()
var caption=""
var percent=0.
var displayed=0.
var phase=0.
var failed=false
var baseline=0.
var last_yield=0

func _ready():
	typeface.font_names=PackedStringArray(["Segoe UI","Arial"])
	typeface.font_weight=600
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	process_mode=Node.PROCESS_MODE_ALWAYS
	hide()

func begin(label):
	percent=0.
	displayed=0.
	baseline=0.
	caption=label
	modulate.a=1.
	show()
	queue_redraw()
	# A deferred button callback can run after the frame signal. Always
	# present the cover before doing any synchronous work.
	if DisplayServer.get_name()=="headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	last_yield=Time.get_ticks_usec()

func fetch(path,label,start,end):
	caption=label
	percent=start
	var err=ResourceLoader.load_threaded_request(path)
	if err==OK:
		var progress=[]
		while true:
			var status=ResourceLoader.load_threaded_get_status(path,progress)
			if status==ResourceLoader.THREAD_LOAD_LOADED:
				var asset=ResourceLoader.load_threaded_get(path)
				if not asset:break
				percent=end
				return asset
			if status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:break
			if progress:percent=maxf(percent,lerpf(start,end,clampf(progress[0],0.,1.)))
			await get_tree().process_frame
	failed=true
	caption="Loading failed. Press Enter to retry."
	push_error("Could not load "+path)
	return null

func stage(value,label=""):
	percent=lerpf(baseline,100.,value*.01)
	if not label.is_empty():caption=label
	# Break up expensive scene construction without holding faster PCs
	# for a fixed duration at every checkpoint.
	if Time.get_ticks_usec()-last_yield>=10000:
		await get_tree().process_frame
		last_yield=Time.get_ticks_usec()

func finish():
	# Keep the overlay opaque through initial shader compilation. Do not
	# announce completion until the actual scene has rendered underneath.
	percent=98.
	caption="Preparing the first frame"
	queue_redraw()
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	percent=100.
	displayed=100.
	caption="Ready"
	queue_redraw()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var fade=create_tween()
		fade.tween_property(self,"modulate:a",0.,.22).set_trans(Tween.TRANS_SINE)
		await fade.finished
	hide()

func _input(event):
	if not visible:return
	if failed and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		get_tree().reload_current_scene.call_deferred()
	get_viewport().set_input_as_handled()

func _process(delta):
	if visible:
		phase+=delta
		displayed=move_toward(displayed,percent,delta*145.)
		queue_redraw()

func _draw():
	var width=size.x
	var height=size.y
	# Crop the sides on narrow windows and keep the title above the sun.
	var aspect=clampf(width/maxf(height,1.),1.33,2.12)
	var art_size=Vector2(maxf(width,height*aspect),maxf(height,width/aspect))
	var offset=(size-art_size)*.5
	draw_texture_rect(ART,Rect2(offset,art_size),false)
	for i in 9:
		var t=phase*1.85+i*2.44
		var center=offset+art_size*Vector2(.5+.048*sin(i*1.52)+.004*sin(t),.655+.08*i/9.)
		var d=Vector2(art_size.x*(.004+.004*sin(t)),0)
		draw_line(center-d,center+d,Color(CREAM,.4+.37*cos(t)),1.5,true)
	var span=minf(width*.70,height*.91)
	var x=(width-span)*.5
	var y=height*.887
	var pt=clampi(roundi(height*.024),16,30)
	var label=caption
	if not failed and percent<100.:label+=".".repeat(1+int(phase*3.)%3)
	draw_string(typeface,Vector2(x,y-19.),label,HORIZONTAL_ALIGNMENT_LEFT,span,pt,CREAM)
	if failed:return
	draw_string(typeface,Vector2(x,y-19.),"%d%%"%floori(displayed),HORIZONTAL_ALIGNMENT_RIGHT,span,pt,GOLD)
	draw_line(Vector2(x,y),Vector2(x+span,y),Color("56485b"),4.,true)
	var end=x+span*displayed*.01
	draw_line(Vector2(x,y),Vector2(end,y),GOLD,4.,true)
	draw_circle(Vector2(end,y),10.+2.*sin(phase*5),Color(GOLD,.13),true,-1,true)
	draw_circle(Vector2(end,y),4.2,CREAM,true,-1,true)

