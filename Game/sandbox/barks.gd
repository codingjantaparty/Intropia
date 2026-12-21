extends Node
var lines=JSON.parse_string(FileAccess.get_file_as_string("res://config/hindi_barks.json"))
var active={}
var subtitles=true
var city

func say(actor,key):
	if not is_instance_valid(actor) or not actor.visible:return
	var i=randi()%lines[key].size()
	var text=lines[key][i]
	actor.set_meta("bark",key)
	var label=active.get(actor,{}).get("label")
	if not label:
		label=Label3D.new()
		actor.add_child(label)
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.top_level=true
		label.pixel_size=.0085
		label.outline_modulate=Color(.04,.03,.08,1)
		label.font_size=34
		label.outline_size=14
		label.visibility_range_end=city.cfg.voiceRange
	label.global_position=actor.global_position+Vector3.UP*(actor.get_meta("height",1.8)+.32)
	label.visible=subtitles
	label.text=text
	var path=""
	for ext in ["ogg","wav","mp3"]:
		var candidate="res://audio/barks/%s_%d.%s"%[key,i,ext]
		if ResourceLoader.exists(candidate):
			path=candidate
			break
	var duration=city.cfg.bubbleSeconds
	if not path.is_empty():
		var voice=AudioStreamPlayer3D.new()
		actor.add_child(voice)
		var take=load(path)
		var pool=AudioStreamRandomizer.new()
		pool.add_stream(-1,take)
		pool.random_pitch=1.05
		voice.stream=pool
		voice.max_distance=city.cfg.voiceRange
		voice.finished.connect(voice.queue_free)
		duration=take.get_length()
		voice.play()
	active[actor]={"label":label,"time":duration}
	var brain=city.g.combat.brain(actor)
	if brain:brain.express(duration)

func tick(dt):
	for actor in active.keys():
		var item=active[actor]
		item.time-=dt
		item.label.global_position=actor.global_position+Vector3.UP*(actor.get_meta("height",1.8)+.32)
		if item.time<=0 or not actor.visible:
			item.label.queue_free()
			active.erase(actor)
