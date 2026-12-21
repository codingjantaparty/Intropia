extends "res://navigation/walker.gd"

var pedestrian
var destination=Vector3.INF
var mode=""
var refresh=0.0
var blocked=0.0
var direction=0
var retry=0.0
var decision_in=0.0

func suspend():
	if walking:
		walking=false
		nav.velocity=Vector3.ZERO
		nav.avoidance_enabled=false
	mode=""
	destination=Vector3.INF
	blocked=0
	retry=0
	refresh=0
	decision_in=0

func decide(dt,p=null):
	pedestrian=p
	if brain.busy() or not actor.visible or game.paused:
		suspend()
		return
	if NavigationServer3D.map_get_iteration_id(nav.get_navigation_map())==0:return
	refresh-=dt
	retry-=dt
	# Reconsider stable routes at 10 Hz. Movement and avoidance stay at physics rate.
	# State changes call suspend(), so new threats bypass the timer.
	decision_in-=dt
	if decision_in<=0 or not walking or mode not in ["Patrol","Pursuit"]:
		tree.update(dt)
		decision_in=.1
	if walking:steer()

func perform(intent,dt):
	match intent:
		"Pursuit":
			if pedestrian:return false
			var target=game.city.heat.last_seen
			if flat_distance(target)<.85:
				suspend()
				actor.rotate_y(dt*1.2)
				game.Actors.walk(actor,0,0)
			else:travel(intent,target,game.city.cfg.pursuitSpeed)
		"Flee":
			if pedestrian.state!="FLEE":return false
			if mode!=intent or flat_distance(destination)<.7 or blocked>.7:
				var away=pedestrian.escape
				if away.is_zero_approx():away=-actor.basis.z
				if blocked>.7:away=away.rotated(Vector3.UP,PI*.5)
				# Clip the destination to the first obstruction, then prefer an open side.
				var best=-INF
				for angle in [0.0,1.05,-1.05,1.57,-1.57]:
					var ray=away.rotated(Vector3.UP,angle)
					var point=actor.position
					for i in 9:
						if not game.clear_at(point+ray,.35):break
						point+=ray
					var score=flat_distance(point)-absf(angle)*2
					if score>best:
						best=score
						destination=point
					if best>=8:break
				mode=""
			travel(intent,destination,pedestrian.cfg.flightSpeed)
		"Spectate":
			if pedestrian.state!="SPECTATE_TAMASHA" or flat_distance(pedestrian.goal)<.5 or blocked>1:return false
			travel(intent,pedestrian.goal,pedestrian.cfg.flightSpeed)
		"Patrol":
			if pedestrian.state!="WALK":return false
			if mode!=intent or flat_distance(destination)<.65 or blocked>1:
				destination=sidewalk_endpoint()
				mode=""
			travel(intent,destination,.99 if actor.get_meta("kind")==game.Actors.OLD_WOMAN else 1.3)
		"Observe":
			suspend()
			pedestrian.observe(dt)
	return true

func flat_distance(point):
	return (point-actor.position).slide(Vector3.UP).length()

# Gulabpur's roads are on a 52 m grid. Walk between the two corners
# of the closest pavement, keeping the initial direction on first use.
func sidewalk_endpoint():
	var p=actor.position
	var x=snappedf(p.x,52)
	var z=snappedf(p.z,52)
	var along_z=absf(absf(p.x-x)-8.3)<=absf(absf(p.z-z)-8.3)
	var axis=2 if along_z else 0
	var cross=2-axis
	var road=x if along_z else z
	var midpoint=26 if p[axis]>=0 else -26
	if direction==0:direction=1 if -actor.basis.z[axis]>0 else -1
	else:direction=-direction
	if absf(p[axis]-midpoint)>14:direction=1 if p[axis]<midpoint else -1
	p[axis]=midpoint+direction*15
	p[cross]=clampf(road+(8.3 if p[cross]>road else -8.3),-44,44)
	return p

func travel(intent,target,speed):
	var changed=mode!=intent
	if changed or (refresh<=0 and destination.distance_squared_to(target)>.36):
		mode=intent
		destination=target
		nav.target_position=Vector3(target.x,.2,target.z)
		refresh=.3
		if changed:blocked=0
	if retry>0:return
	if not walking:
		walking=true
		nav.avoidance_enabled=true
		nav.set_velocity_forced(Vector3.ZERO)
	nav.max_speed=speed

func steer():
	var waypoint=nav.get_next_path_position()
	var velocity=(waypoint-actor.position).slide(Vector3.UP).normalized()*nav.max_speed
	if nav.is_navigation_finished() or blocked>1.2:
		# Retry temporary obstructions at a bounded rate.
		suspend()
		retry=.4
		game.Actors.walk(actor,0,0)
		return
	nav.velocity=velocity

func move_safe(velocity):
	if not walking:return
	if not actor.visible or brain.busy() or game.paused or game.studio or game.city.respawn.mode!="":
		suspend()
		return
	var before=actor.position
	super.move_safe(velocity)
	if actor.position.distance_squared_to(before)<.000004:blocked+=get_physics_process_delta_time()
	else:blocked=0

# Combat owns the pose and hit timing. Only supply a steering vector.
func combat_heading(delta,dt):
	var direct=delta.normalized()
	if delta.length_squared()<1.44 or NavigationServer3D.map_get_iteration_id(nav.get_navigation_map())==0:
		return direct
	refresh-=dt
	var target=actor.position+delta
	if mode!="Combat" or (refresh<=0 and destination.distance_squared_to(target)>.36):
		mode="Combat"
		refresh=.28
		destination=target
		nav.target_position=Vector3(target.x,.2,target.z)
	var next=(nav.get_next_path_position()-actor.position).slide(Vector3.UP)
	if nav.is_navigation_finished() or next.is_zero_approx():return direct
	return next.normalized()
