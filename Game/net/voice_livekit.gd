extends Node
# Adapter for the NodotProject/godot-livekit GDExtension (LiveKitRoom).
# Never embeds API secrets in the game client; fetches short-lived tokens
# from config/voice_config.json's token_endpoint over HTTPS.
signal state_changed(status)
signal peer_speaking(identity,speaking)

var config={}
var livekit_room=null
var connected_room=""
var status="Off"
var request:HTTPRequest
var pending_room=""
var pending_identity=""
var pending_nick=""

func _ready():
	load_config()
	request=HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_on_token)

func load_config():
	var path="res://config/voice_config.json"
	if FileAccess.file_exists(path):
		var parsed=JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:config=parsed
	if config.is_empty():
		config={"provider":"livekit","livekit_url":"","token_endpoint":"","proximity_near_m":6.0,"proximity_far_m":28.0,"default_push_to_talk":true}

func is_installed():
	return ClassDB.class_exists("LiveKitRoom")

func is_configured():
	return not str(config.get("livekit_url","")).strip_edges().is_empty() and not str(config.get("token_endpoint","")).strip_edges().is_empty()

func readiness_label():
	if not is_installed():return "LiveKit plugin not installed (controls & party sync live)"
	if not is_configured():return "Add livekit_url & token_endpoint in voice_config.json"
	return status

func connect_channel(room_name:String,identity:String,nick:String):
	if room_name==connected_room and livekit_room:return
	disconnect_channel()
	if not is_installed():
		status="Plugin missing"
		state_changed.emit(status)
		return
	if not is_configured():
		status="Not configured"
		state_changed.emit(status)
		return
	pending_room=room_name
	pending_identity=identity
	pending_nick=nick
	status="Connecting..."
	state_changed.emit(status)
	var body=JSON.stringify({"room":room_name,"identity":identity,"name":nick})
	var err=request.request(str(config.token_endpoint),["Content-Type: application/json"],HTTPClient.METHOD_POST,body)
	if err!=OK:
		status="Token error"
		state_changed.emit(status)

func _on_token(result,code,_headers,body):
	if result!=HTTPRequest.RESULT_SUCCESS or code<200 or code>=300:
		status="Token HTTP %d"%code
		state_changed.emit(status)
		return
	var data=JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary) or not data.has("token"):
		status="Invalid token reply"
		state_changed.emit(status)
		return
	var url=str(data.get("url",config.livekit_url))
	livekit_room=ClassDB.instantiate("LiveKitRoom")
	if not livekit_room:
		status="LiveKit init failed"
		state_changed.emit(status)
		return
	if livekit_room.has_signal("connected"):
		livekit_room.connect("connected",func():
			status="Connected"
			connected_room=pending_room
			state_changed.emit(status))
	if livekit_room.has_signal("disconnected"):
		livekit_room.connect("disconnected",func(_r=""):
			status="Disconnected"
			connected_room=""
			state_changed.emit(status))
	if livekit_room.has_signal("active_speakers_changed"):
		livekit_room.connect("active_speakers_changed",func(list):
			for p in list:
				if p and "identity" in p:peer_speaking.emit(str(p.identity),true))
	if livekit_room.has_method("connect_to_room"):
		livekit_room.call("connect_to_room",url,str(data.token))

func disconnect_channel():
	if request and request.get_http_client_status()!=HTTPClient.STATUS_DISCONNECTED:
		request.cancel_request()
	if livekit_room:
		if livekit_room.has_method("disconnect_from_room"):
			livekit_room.call("disconnect_from_room")
		livekit_room=null
	connected_room=""
	status="Off"
	state_changed.emit(status)

func set_mic_published(active:bool):
	if livekit_room and livekit_room.has_method("set_microphone_enabled"):
		livekit_room.call("set_microphone_enabled",active)

func set_peer_volume(identity:String,gain:float):
	if livekit_room and livekit_room.has_method("set_participant_volume"):
		livekit_room.call("set_participant_volume",identity,clampf(gain,0.0,2.0))
