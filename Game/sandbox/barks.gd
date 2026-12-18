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
		label.position.y=actor.get_meta("height",1.8)+.32
		label.pixel_size=.0085
		label.outline_modulate=Color(.04,.03,.08,1)
		label.font_size=34
		label.outline_size=14
		label.visibility_range_end=city.cfg.voiceRange
	label.visible=subtitles
	label.text=text
	var path="res://audio/barks/%s_%d.ogg"%[key,i]
	var duration=city.cfg.bubbleSeconds
	if ResourceLoader.exists(path):
		var voice=AudioStreamPlayer3D.new()
		actor.add_child(voice)
		voice.stream=load(path)
		voice.max_distance=city.cfg.voiceRange
		voice.pitch_scale=randf_range(.95,1.05)
		voice.finished.connect(voice.queue_free)
		duration=voice.stream.get_length()/voice.pitch_scale
		voice.play()
	active[actor]={"label":label,"time":duration}
	var brain=city.g.combat.brain(actor)
	if brain:brain.express(duration)

func tick(dt):
	for actor in active.keys():
		var item=active[actor]
		item.time-=dt
		if item.time<=0 or not actor.visible:
			item.label.queue_free()
			active.erase(actor)
