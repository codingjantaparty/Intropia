extends RefCounted
# Distances in metres, phase in complete left-to-left stride cycles.
const WALK=1.72
const RUN=6.5
const LOAD=0.116
const FLIGHT=0.664
const RECOVER=0.245
const DURATION=LOAD+FLIGHT+RECOVER
var velocity=Vector3.ZERO
var pace=0.0
var turn_lean=0.0
var phase=0.22
var jump_time=-1.0
var queued=0.0
var height=0.0
var air=0.0
var tuck=0.0
var compress=0.0
var lead=1
var launch_speed=0.0
var push=0.0
var step_event=false
var landed=false
var step_strength=0.0

func request_jump():
	queued=0.155

func airborne():
	return jump_time>=LOAD and jump_time<LOAD+FLIGHT

func advance_jump(dt):
	landed=false
	if jump_time<0 and queued>0:
		jump_time=0
		queued=0
		launch_speed=velocity.length()
		lead=1 if phase<0.5 else -1
	queued=maxf(0,queued-dt)
	if jump_time<0:return
	var was_air=airborne()
	jump_time+=dt
	var t=clampf((jump_time-LOAD)/FLIGHT,0,1)
	landed=was_air and not airborne()
	air=t
	height=(0.69+0.09*launch_speed/RUN)*4*t*(1-t)
	tuck=smoothstep(0.0,0.35,t)*(1-smoothstep(0.59,1.0,t))
	if jump_time<LOAD:
		compress=sin(PI*jump_time/LOAD)
	elif airborne():
		compress=0
	else:
		var u=clampf((jump_time-LOAD-FLIGHT)/RECOVER,0,1)
		compress=1.0-smoothstep(0.0,1.0,u) if u>0.3 else smoothstep(0.0,0.3,u)*0.784
	if jump_time>=DURATION:
		compress=0
		jump_time=-1
		air=0

func accelerate(dt,direction,sprint):
	advance_jump(dt)
	var target=direction*(RUN if sprint else WALK)
	var accel=13.0 if sprint else 10.0
	if target.length()<velocity.length():accel=17.0
	if velocity.dot(direction)<0:accel=23.0
	if airborne():
		# Preserve takeoff momentum when the keys are released.
		accel=3.4 if direction.length_squared()>0 else 0.36
	elif jump_time>LOAD+FLIGHT:accel*=0.76
	velocity=velocity.move_toward(target,accel*dt)
	return velocity*dt

func travel(dt,actual_speed,turn_rate=0.0):
	step_event=false
	if dt<=0:return
	var previous=pace
	pace=move_toward(pace,actual_speed,dt*24.0)
	var running=run_blend()
	turn_lean=lerpf(turn_lean,clampf(turn_rate*pace*0.011,-0.23,0.23),1-exp(-dt*9))
	push=lerpf(push,clampf((pace-previous)/dt*0.01,-0.13,0.14),1-exp(-dt*10))
	if airborne():return
	var prior=phase
	phase=fposmod(phase+actual_speed*dt/stride_length(),1.0)
	step_event=actual_speed>0.5 and (phase<prior or (prior<0.5 and phase>=0.5))
	step_strength=lerpf(0.46,1,running)

func run_blend():
	return smoothstep(WALK,4.6,pace)

func stride_length():
	# At steady speed the planted shoe travels backwards at world speed.
	return lerpf(1.49,2.86,run_blend())+maxf(0,pace-4.6)*0.41

func foot(i):
	var p=fposmod(phase+i*0.5,1.0)
	var run=run_blend()
	var moving=smoothstep(0.0,1.32,pace)
	var stride=stride_length()
	var contact=lerpf(0.81,0.755,run)/stride
	var reach=contact*stride*0.5
	var forward=reach-stride*p
	var pitch=0.0
	var lift=0.0
	var heel=lerpf(0.23,0.065,run)
	var toe=lerpf(0.56,0.94,run)
	if p<contact:
		var stance=p/contact
		pitch=heel*(1-smoothstep(0.0,0.24,stance))-toe*smoothstep(0.58,1.0,stance)
	else:
		var u=(p-contact)/(1-contact)
		# The heel folds back, passes under the hips, then reaches for contact.
		var arc=sin(PI*u)
		forward=lerpf(-reach,reach,smoothstep(0.07,0.93,u))-sin(TAU*u)*lerpf(0.054,0.182,run)
		lift=arc*arc*lerpf(0.077,0.315,run)*(1.0+0.45*cos(PI*u))
		pitch=lerpf(-toe,heel,smoothstep(0.2,0.89,u))-0.21*arc
	forward*=moving
	pitch*=moving
	lift*=moving
	var s=lead*(1 if i==0 else -1)
	var jump_mix=smoothstep(0.0,0.22,air)*(1-smoothstep(0.74,1.0,air))
	var split=lerpf(0.075,0.34,launch_speed/RUN)
	forward=lerpf(forward,s*split-0.06,jump_mix)
	pitch=lerpf(pitch,-0.44+s*0.23,jump_mix)
	lift=lerpf(lift,0.16+0.06*s,tuck)
	# Rotate around the heel at touchdown and the toes at push-off.
	var edge=0.08 if pitch>0 else -0.185
	var y=0.092*cos(pitch)+edge*sin(pitch)+lift
	forward-=0.092*sin(pitch)+edge*(1-cos(pitch))
	return Vector3(forward,y,pitch)

