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
var phase=0.29
# Full sole dimensions measured from the shoe pivot in hero/*.glb.
const ANKLE=0.110
const HEEL=0.073
const TOE=0.210
var jump_time=-1.0
var queued=0.0
var height=0.0
var air=0.0
var tuck=0.0
var compress=0.0
var jump_blend=0.0
var lead=1
var launch_speed=0.0
var push=0.0
var step_event=false
var landed=false
var jumped=false
var step_strength=0.0
var sprint_requested=false
var grip_blend=0.0

func request_jump():
	queued=0.155

func airborne():
	return jump_time>=LOAD and jump_time<LOAD+FLIGHT

func advance_jump(dt):
	landed=false
	jumped=false
	if jump_time<0 and queued>0:
		jump_time=0
		queued=0
		launch_speed=velocity.length()
		# Drive the knee that will be swinging forward at lift-off.
		var takeoff_phase=phase+LOAD*pace/stride_length()
		lead=1 if cos(TAU*(takeoff_phase+0.09))>=0 else -1
	queued=maxf(0,queued-dt)
	if jump_time<0:
		# A low-speed vehicle exit also loads the knees, without a jump.
		compress=move_toward(compress,0.0,dt*2.5)
		return
	var was_air=airborne()
	jump_time+=dt
	var t=clampf((jump_time-LOAD)/FLIGHT,0,1)
	jumped=not was_air and airborne()
	landed=was_air and not airborne()
	air=t
	height=(0.69+0.09*launch_speed/RUN)*4*t*(1-t)
	# Leave the takeoff stride through a knee drive, then reach down to a
	# new contact. The phase changes only while the airborne pose owns both feet.
	jump_blend=smoothstep(0.0,0.24,t)*(1.0-smoothstep(0.66,1.0,t))
	tuck=smoothstep(0.04,0.44,t)*(1.0-smoothstep(0.52,0.95,t))
	if t>=0.45 and t<0.66:
		phase=0.0 if lead==1 else 0.5
	if jump_time<LOAD:
		var load=jump_time/LOAD
		compress=smoothstep(0.0,0.48,load)*(1.0-smoothstep(0.48,1.0,load))
	elif airborne():
		compress=0
	else:
		var u=clampf((jump_time-LOAD-FLIGHT)/RECOVER,0,1)
		compress=smoothstep(0.0,0.30,u)*(1.0-smoothstep(0.30,1.0,u))
	if jump_time>=DURATION:
		compress=0
		jump_time=-1
		air=0

func accelerate(dt,direction,sprint):
	advance_jump(dt)
	sprint_requested=sprint and not direction.is_zero_approx()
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
	# Start curling on the first moving sprint frame, even from a standstill.
	# Keep the grip while coasting and relax it as the walk takes over.
	var running_now=(sprint_requested and actual_speed>.05) or pace>WALK+.1
	grip_blend=move_toward(grip_blend,1.0 if running_now else 0.0,dt*(9.0 if running_now else 6.5))
	var running=run_blend()
	turn_lean=lerpf(turn_lean,clampf(turn_rate*pace*0.011,-0.23,0.23),1-exp(-dt*9))
	push=lerpf(push,clampf((pace-previous)/dt*0.01,-0.13,0.14),1-exp(-dt*10))
	if airborne() or landed:return
	var prior=phase
	phase=fposmod(phase+actual_speed*dt/stride_length(),1.0)
	step_event=actual_speed>0.5 and (phase<prior or (prior<0.5 and phase>=0.5))
	step_strength=lerpf(0.46,1,running)

func run_blend():
	return smoothstep(WALK,3.65,pace)

func stride_length():
	# Keep cadence increasing through the walk-to-run transition.
	return 1.54+0.435*maxf(0.0,pace-WALK)

# Foot targets use (forward, ankle height, pitch). Anchor the heel or toe
# in world space while rotating the sole instead of sliding the whole shoe.
func ground_foot(forward,pitch):
	var edge=HEEL if pitch>0 else -TOE
	var c=cos(pitch)
	var s=sin(pitch)
	return Vector3(forward-ANKLE*s-edge*(1-c),ANKLE*c+edge*s,pitch)

func stride_foot(p):
	var run=run_blend()
	var stride=stride_length()
	var contact=lerpf(0.87,0.78,run)/stride
	var front=lerpf(0.37,0.275,run)
	var heel=lerpf(0.19,0.035,run)
	var toe=lerpf(0.51,0.91,run)
	if p<contact:
		var stance=p/contact
		var pitch=heel*(1.0-smoothstep(0.0,0.24,stance))-toe*smoothstep(0.56,1.0,stance)
		return ground_foot(front-stride*p,pitch)

	# Match ground velocity at both ends of swing. The heel folds up behind
	# the body before the knee comes through and the lower leg opens out.
	var u=(p-contact)/(1.0-contact)
	var off=ground_foot(front-stride*contact,-toe)
	var land=ground_foot(front,heel)
	var speed=stride*(1.0-contact)
	var fold=Vector3(-0.46,0.282,-0.76).lerp(Vector3(-0.685,0.606,-1.15),run)
	var pass_by=Vector3(-0.016,0.17,-0.15).lerp(Vector3(0.015,0.426,-0.49),run)
	var tangent=Vector3(1.67,-0.30,1.30).lerp(Vector3(2.65,-0.82,2.34),run)
	if u<0.21:
		return off.bezier_interpolate(off-Vector3.RIGHT*speed*0.07,fold,fold,u/0.21)
	if u<0.56:
		return fold.bezier_interpolate(fold,pass_by-tangent*(0.35/3),pass_by,(u-0.21)/0.35)
	var extend=Vector3(0.385,0.151,0.20).lerp(Vector3(0.425,0.252,0.12),run)
	var lower=Vector3(0.0,-0.18,-0.04).lerp(Vector3(0.0,-1.26,-0.68),run)
	if u<0.86:
		return pass_by.bezier_interpolate(pass_by+tangent*0.1,extend-lower*0.1,extend,(u-0.56)/0.30)
	return extend.bezier_interpolate(extend+lower*(0.14/3),land+Vector3.RIGHT*speed*(0.14/3),land,(u-0.86)/0.14)

func foot(i):
	var p=fposmod(phase+i*0.5,1.0)
	var moving=smoothstep(0.0,1.32,pace)
	var shoe=Vector3(0,ANKLE,0).lerp(stride_foot(p),moving)
	if jump_time>=0.0:
		var speed=clampf(launch_speed/RUN,0,1)
		var side=lead*(1 if i==0 else -1)
		var split=0.099+0.25*speed
		var flight=Vector3(side*split-0.052,0.216+0.04*side,-0.43+0.18*side)
		flight.x+=tuck*0.044
		flight.y+=tuck*(0.123+speed*0.09)
		if side<0:flight.y+=0.15*speed*smoothstep(0.46,0.87,air)
		flight.z+=0.16*smoothstep(0.47,0.86,air)
		shoe=shoe.lerp(flight,jump_blend)
		# Roll up onto the toes before a standing takeoff.
		if jump_time<LOAD:
			var roll=smoothstep(0.64,1.0,jump_time/LOAD)
			shoe=shoe.lerp(ground_foot(0,-0.23),roll*(1.0-moving))
		elif airborne():
			shoe=shoe.lerp(ground_foot(0,-0.23),(1.0-moving)*(1.0-smoothstep(0.0,0.19,air)))
	shoe.y=maxf(shoe.y,ground_foot(0,shoe.z).y)
	return shoe
