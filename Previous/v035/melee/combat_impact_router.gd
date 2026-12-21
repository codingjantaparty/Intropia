extends Node
class_name CombatImpactRouter
signal impact_event(event)
signal crime_committed_event(event)
const Effects=preload("res://melee/impact_effects.gd")
var fx=Effects.new()
var config=JSON.parse_string(FileAccess.get_file_as_string("res://melee/combat_config.json"))
var matrix=JSON.parse_string(FileAccess.get_file_as_string("res://melee/surface_impact_matrix.json"))
var world
var game
var brains={}
var last={}
var last_target
var shake=0.0
var damage_flash=0.0
var intensity=0.0
var crimes=0

func setup(host,geometry):
	game=host
	world=geometry
	add_child(fx)
	fx.setup(config)
	for key in world.SurfaceType.keys():
		for id in config.weapons:
			for clip in matrix[key][id].audioPool:assert(fx.manifest.has(clip))

func damage_player(amount):
	game.health=maxf(0,game.health-amount)
	game.recovery_delay=config.regenDelay
	damage_flash=config.damageFlashSeconds
	if game.health<=0:game.call_deferred("recover",0.0)

func route(event):
	var npc=brains.get(event.targetId)
	if npc and npc.health.hp==0:return
	var player_hit=event.targetId==game.player.get_instance_id()
	var player_attack=event.attackerId==game.player.get_instance_id()
	var spec=config.weapons[event.weaponId]
	var surface=matrix[event.surfaceType]
	var response=surface[event.weaponId]
	last=event
	impact_event.emit(event)
	var p=event.hitPoint
	var dir=event.swingDirection
	var v=event.velocity
	fx.sound(response.audioPool,p,v)
	var attacker=game.combat.melee if player_attack else brains[event.attackerId].melee
	attacker.freeze=spec.hitstopMs*.001
	shake=config.shakeSeconds
	intensity=spec.cameraShakeIntensity
	if event.surfaceType=="FLESH":
		if player_hit:
			damage_player(spec.damage)
			game.combat.melee.freeze=attacker.freeze
			fx.sound(["grunt1","grunt2"],p,v)
			return
		last_target=npc
		game.combat.hits+=1
		game.combat.flash=.19
		fx.sound(["crack1","crack2"],p,v)
		npc.struck(event,spec)
		if npc.health.meleeHitsTaken==1:
			crimes+=1
			crime_committed_event.emit(event.duplicate())
		if npc.health.meleeHitsTaken>spec.bloodAndShoutAfterHits:
			fx.burst(response.vfxType,p,dir)
			var mark=world.solid(p,p+dir*config.markRayMeters,0,true)
			if not mark:mark=world.solid(p,p+Vector3.DOWN*config.markRayMeters,0,true)
			fx.mark(response.decalType,mark)
			var duration=fx.sound(["shout1","shout2"],p,v)
			if npc.health.hp>0:npc.express(duration)
		if npc.health.hp==0:
			fx.sound(["ko1","ko2"],p,10)
			fx.sound(["groan1","groan2"],p,8)
	else:
		fx.burst(response.vfxType,p,event.hitNormal)
		fx.mark(response.decalType,event)
		if player_attack and surface.isHardSolid and spec.solidSurfaceSelfDamage>0:
			damage_player(spec.solidSurfaceSelfDamage)
			fx.sound(["grunt1","grunt2"],p,8)

func tick(dt):
	damage_flash=maxf(0,damage_flash-dt)
	shake=maxf(0,shake-dt)
	var offset=shake/config.shakeSeconds*intensity*.035
	game.cam.h_offset=offset*sin(172*shake)
	game.cam.v_offset=offset*cos(135*shake)

