extends Node
# Host-authoritative Safety, Privacy, Block & Report service under Room.
# No dating features ship in this build; flipping DATING_ENABLED enforces an 18+ gate.
signal changed
signal report_received(entry)
signal hint(line)

const DATING_ENABLED=false
const REPORT_REASONS=[
	"Harassment / Abuse",
	"Spam / Scams",
	"Inappropriate Voice / Chat",
	"Privacy / Personal Info",
]
const REPORT_COOLDOWN_MS=3000
const RULES_TEXT="• Be respectful — no harassment, hate speech, threats, or bullying.\n• Never share real names, phone numbers, emails, addresses, or live locations.\n• No spam, scams, impersonation, or disruptive audio.\n• Respect party hosts' mute/kick decisions.\n• Use Mute, Block, and Report anytime in the Voice & Safety menu (O).\n• No dating features are included in this build.\n• Keep host IP addresses private — only share with people you trust."

var room
var rules_accepted=false
var age_confirmed=false
var blocked={}        # local peer_id -> true
var reports=[]        # host-only sanitized moderation log
var last_report={}    # host-only sender_id -> msec
var rx_email=RegEx.new()
var rx_ipv4=RegEx.new()
var rx_phone=RegEx.new()

func _ready():
	room=get_parent()
	rx_email.compile("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
	rx_ipv4.compile("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b")
	rx_phone.compile("(?<!\\d)\\+?\\d[\\d\\s\\-()]{6,}\\d(?!\\d)")

func reset():
	blocked.clear()
	reports.clear()
	last_report.clear()
	changed.emit()

func requires_age_gate():
	return DATING_ENABLED and not age_confirmed

func can_enter_multiplayer():
	return rules_accepted and not requires_age_gate()

func sanitize_privacy(text:String):
	var out=rx_email.sub(text,"[hidden]",true)
	out=rx_ipv4.sub(out,"[hidden]",true)
	out=rx_phone.sub(out,"[hidden]",true)
	return out

func contains_private_info(text:String):
	return rx_email.search(text)!=null or rx_ipv4.search(text)!=null or rx_phone.search(text)!=null

func is_blocked(id:int):
	return bool(blocked.get(id,false))

func set_blocked(id:int,flag:bool):
	if id==room.me:return
	if flag:blocked[id]=true
	else:blocked.erase(id)
	if room.voice:room.voice.set_peer_muted(id,flag)
	if flag and room.voice and room.voice.pending_invite:
		var sender=room.members.get(id,{}).get("nick","")
		if sender!="" and room.voice.pending_invite.get("from","")==sender:
			room.voice.pending_invite.clear()
	changed.emit()

func submit_report(target_id:int,reason_idx:int,note:String=""):
	if not room.running or target_id==room.me:return
	if reason_idx<0 or reason_idx>=REPORT_REASONS.size():return
	if room.online:
		room.ws_send_json({"type":"report","target":target_id,"reason":reason_idx,"note":note.left(120)})
		return
	if room.hosting:record_report(1,target_id,reason_idx,note)
	else:send_report.rpc_id(1,target_id,reason_idx,note.left(120))

@rpc("any_peer","call_remote","reliable")
func send_report(target_id:int,reason_idx:int,note:String):
	if room.hosting:record_report(multiplayer.get_remote_sender_id(),target_id,reason_idx,note)

func record_report(reporter_id:int,target_id:int,reason_idx:int,note:String):
	if not room.running or not room.members.has(reporter_id) or not room.members.has(target_id):return
	if reporter_id==target_id or reason_idx<0 or reason_idx>=REPORT_REASONS.size():return
	var now=Time.get_ticks_msec()
	if now-last_report.get(reporter_id,-REPORT_COOLDOWN_MS)<REPORT_COOLDOWN_MS:
		return notify(reporter_id,"Please wait a moment before sending another report")
	last_report[reporter_id]=now
	var clean_note=sanitize_privacy(room.clean(note,96))
	# Never store IP addresses, emails, or phone numbers in moderation records.
	var entry={
		"time_ms":now,
		"reporter":room.members[reporter_id].nick,
		"target":room.members[target_id].nick,
		"target_id":target_id,
		"reason":REPORT_REASONS[reason_idx],
		"note":clean_note,
	}
	reports.append(entry)
	if reports.size()>100:reports.pop_front()
	report_received.emit(entry)
	notify(reporter_id,"Report submitted to room host")
	if reporter_id!=1:
		hint.emit("Report: %s — %s"%[entry.target,entry.reason])

func notify(id:int,line:String):
	if id==1:hint.emit(line)
	elif room.members.has(id):safety_hint.rpc_id(id,line)

@rpc("authority","call_remote","reliable")
func safety_hint(line:String):
	hint.emit(line)

func remove(id:int):
	blocked.erase(id)
	last_report.erase(id)
	changed.emit()
