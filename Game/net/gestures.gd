extends RefCounted
# Analytic two-link reach in avatar space. No animation data crosses the wire.
static func reach(h,i,target,weight=1.):
	var arm=h.shoulders[i]
	var fore=h.elbows[i]
	var delta=h.torso.transform.affine_inverse()*target-arm.position
	var n=delta.normalized()
	var upper=fore.position.length()
	var lower=.343
	var d=clampf(delta.length(),.085,upper+lower-.001)
	var along=(upper*upper-lower*lower+d*d)/(2*d)
	var bend=Vector3(.64*(2*i-1),-1,.34).slide(n).normalized()
	var mid=n*along+bend*sqrt(maxf(0,upper*upper-along*along))
	var a=Quaternion(fore.position.normalized(),mid.normalized())
	var b=Quaternion(Vector3.DOWN,a.inverse()*(n*d-mid).normalized())
	arm.quaternion=arm.quaternion.slerp(a,weight)
	fore.quaternion=fore.quaternion.slerp(b,weight)

static func lower_body(h,drop):
	var adjust=Vector3.DOWN*drop
	h.pelvis.position+=adjust
	h.torso.position+=adjust
	for hip in h.hips:hip.position+=adjust

static func sit(h,ground=false,inside=false,t=0.0,mix=1.0):
	var breath=sin(t*2.1)
	var look_s=sin(t*0.68)
	var drop=(.765 if ground else (0. if inside else .327))*mix
	lower_body(h,drop)
	# Relaxed breathing torso & subtle head glance so sitting feels alive instead of frozen.
	var lean_x=(.08 if inside else (-.06 if ground else -.10))+.022*breath
	h.torso.rotation=Vector3(lean_x*mix,0.03*look_s*mix,0.018*sin(t*1.05)*mix)
	h.head.rotation=Vector3((-0.05-0.025*breath)*mix,0.14*look_s*mix,0.04*sin(t*0.85)*mix)
	for i in 2:
		var side=i*2-1
		var toe_tap=0.0 if inside else (0.045*maxf(0.0,sin(t*2.3+i*1.6)) if not ground else 0.02*sin(t*1.2+i*2.1))
		var thigh=(2.14 if ground else 1.55)*mix
		var shin=(-1.13 if ground else (-1.11 if inside else -1.59))*mix
		var spread=(-.11 if ground else -.16)*side*mix
		h.hips[i].rotation=Vector3(thigh,spread,0)
		h.knees[i].rotation.x=shin
		h.ankles[i].rotation.x=-(thigh+shin)+toe_tap*mix
		# Hands settle onto knees/thighs (bench/car) or rest casually forward (ground)
		if ground:
			reach(h,i,Vector3(side*(.17+.01*breath),1.02-drop+.125,-.28+.03*side*look_s),mix)
		else:
			reach(h,i,Vector3(side*(.16+.01*breath),1.02-drop+.015*breath,-.33),mix)

static func dance(h,t,mix):
	# Expressive 3-phase choreographed street dance (7.1s loop, synced across multiplayer).
	var p=fmod(t,7.1)
	var ph2=smoothstep(2.05,2.55,p)*(1.0-smoothstep(4.55,5.05,p))
	var ph3=smoothstep(4.55,5.05,p)
	var ph1=maxf(0.0,1.0-ph2-ph3)

	var beat=t*6.28318
	var bounce=(.5-.5*cos(beat*2.0))*mix
	var sway=sin(beat)*mix
	var sway2=sin(beat*0.5)*mix

	# Knee-bend hip bounce across all phases
	var drop=(0.088*ph1+0.072*ph2+0.105*ph3)*bounce
	lower_body(h,drop)

	# Torso groove: twist & lean smoothly between phases
	var tx=(-0.10*ph1-0.06*ph2-0.13*ph3)*bounce
	var ty=(0.34*sway*ph1+0.42*sway2*ph2+0.28*sin(beat*1.5)*mix*ph3)
	var tz=(0.18*sway*ph1+0.14*sway2*ph2-0.15*sway*ph3)
	h.torso.rotation=Vector3(tx,ty,tz)
	h.head.rotation=Vector3(-0.11*bounce+0.06*ph3*sin(beat*2.0)*mix, -0.22*ty, -0.24*sway*ph1+0.18*sway2*ph2)

	# Legs: rhythmic bounce + alternating heel/step lift in phases 2 & 3
	for i in 2:
		var s=i*2-1
		var step_lift=maxf(0.0,s*sin(beat))*mix*(0.28*ph2+0.38*ph3)
		var thigh=(0.48*bounce+0.34*step_lift)
		var knee=-(0.90*bounce+0.62*step_lift)
		h.hips[i].rotation=Vector3(thigh,s*0.08*bounce,0.07*sway)
		h.knees[i].rotation.x=knee
		h.ankles[i].rotation.x=-(thigh+knee)

		# Phase 1: Alternating wave pump arms
		var t1=Vector3(s*(.48+.14*cos(beat)),1.46+.38*s*sin(beat),-.28)
		# Phase 2: Disco / Raise-the-Roof diagonal overhead sweep
		var high=sin(beat+i*PI)*0.5+0.5
		var t2=Vector3(s*(.28+.24*high),1.32+.62*high,-.20-.14*high)
		# Phase 3: Energetic double-hand shoulder shimmy & beat pump
		var pump=0.5+0.5*sin(beat*2.0)
		var t3=Vector3(s*(.26+.20*cos(beat)),1.42+.24*pump,-.36-.12*pump)
		var target=t1*ph1+t2*ph2+t3*ph3
		reach(h,i,target,mix)

static func animate(h,a,clock):
	var t=maxf(0,(clock-a.start)*.001)
	var mix=smoothstep(0.,.28,t)
	if a.end:mix*=smoothstep(0.,.27,(a.end-clock)*.001)
	h.grip(false)
	if a.kind=="ride" or a.kind=="seat":
		sit(h,false,a.kind=="ride",t,1.0 if a.kind=="ride" else mix)
		return
	if a.kind=="pair":
		paired(h,a,t,mix)
		return
	match a.index:
		0:
			h.head.rotation.z=.09*mix
			reach(h,1,Vector3(.44+.155*sin(10*t),1.83+.04*cos(10*t),-.15),mix)
		1:
			var bow=mix*smoothstep(.4,.95,t)*(1-smoothstep(1.72,2.38,t))
			h.torso.rotation.x-=.19*bow
			h.head.rotation.x-=.21*bow
			for i in 2:reach(h,i,Vector3((2*i-1)*.026,1.41-.09*bow,-.28-.12*bow),mix)
		2:dance(h,t,mix)
		3:
			var spread=.026+.29*absf(sin(8.5*t))
			for i in 2:reach(h,i,Vector3((2*i-1)*spread,1.38,-.376),mix)
		4:
			var chuckle=sin(t*18)
			h.head.rotation.x+=(.24+.08*chuckle)*mix
			h.torso.rotation.x+=(.108+.05*chuckle)*mix
			reach(h,1,Vector3(-.028,1.16,-.20),mix)
			reach(h,0,Vector3(-.13,1.52+.025*chuckle,-.26),mix)
		5:sit(h,true,false,t,mix)


static func paired(h,a,t,mix):
	# Both rigs face the same midpoint from opposite sides. The shared
	# timeline drives a matching hand contact even after a late snapshot.
	match a.index:
		0:
			var pump=.072*sin(maxf(t-.42,0.)*11.)*smoothstep(0.,.42,t)
			reach(h,1,Vector3(.023,1.16+pump,-.466),mix)
			h.head.rotation.x-=.12*mix*sin(3*t)
		1:
			h.torso.rotation.z=.146*mix
			h.head.rotation.z=.12*mix
			for i in 2:
				var side=i*2-1
				var open=1.-smoothstep(.12,.64,t)+smoothstep(2.23,2.68,t)
				var high=(i==1)==a.lead
				reach(h,i,Vector3(side*(.19+.34*open),1.31+(.08 if high else -.11),-.59+.41*open),mix)
		2:
			var up=smoothstep(.12,.62,t)*(1.-smoothstep(.88,1.55,t))
			reach(h,1,Vector3(.31*(1-up),1.77+.055*up,-.12-.271*up),mix)
		3:
			h.fingers[1].hide()
			h.knuckles[1].show()
			var extend=smoothstep(.13,.56,t)*(1.-smoothstep(.79,1.28,t))
			reach(h,1,Vector3(.2*(1.-extend),1.28+.048*extend,-.23-.27*extend),mix)
