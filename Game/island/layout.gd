extends RefCounted
# Single source of truth for the 600 m x 600 m Ultimate Social Town island.
# Coordinates: X = West(-300) .. East(+300), Z = North(-300) .. South(+300).
# Ocean surrounds the entire island on all four sides beyond the natural shoreline.

const Cafe=preload("res://island/cafe/cafe.gd")
const Nova=preload("res://island/club_nova/blockout.gd")
const HALF=300.0
const LIMIT=286.0
const WATER_Y=-1.65
const RIVER_WATER_Y=-0.10
const SIDEWALK_OUT=3.4
const SIDEWALK_Y=0.50
const SHORE_WATERLINE=6.0 # Where the baked beach meets WATER_Y, also used for foam.
const ParkPlan=preload("res://island/park_plan.gd")
const Terrain=preload("res://island/terrain.gd")
static var _park_plan=null
const MAP_SPAN=640.0

# Landmarks & spawn center
const PLAZA_CENTER=Vector2(0,0)
const FOUNTAIN_R=7.2
const PLAZA_R=32.0
const RING_IN=34.0
const RING_OUT=49.0

const DOCK_RECT=Rect2(204,274,16,44) # walkable wooden pier extending south into the ocean
const DOCK_HEIGHT=.44
const BOAT_POS=Vector3(231,-1.15,302)

# District centers for radar pins & fast lookup
const DISTRICTS=[
	{"name":"Spawn Plaza","pos":Vector2(0,0),"color":Color("f2a7c8")},
	{"name":"Nature Park","pos":Vector2(-148,-168),"color":Color("6fcf68")},
	{"name":"Amusement Park","pos":Vector2(158,-168),"color":Color("f5b951")},
	{"name":"Housing Area","pos":Vector2(-194,42),"color":Color("e5915b")},
	{"name":"Nightclub","pos":Vector2(Nova.ORIGIN.x,Nova.ORIGIN.z),"color":Color("b47bff")},
	{"name":"Swimming Pool","pos":Vector2(-202,208),"color":Color("58d5e8")},
	{"name":"Shops & Cafes","pos":Vector2(0,196),"color":Color("f2c879")},
	{"name":"Relax Zone","pos":Vector2(210,224),"color":Color("7be6a6")},
]

# Road segments: [p0, p1, half_width]
const ROADS=[
	[Vector2(0,-278),Vector2(0,-46),8.5],     # North Ave
	[Vector2(0,46),Vector2(0,268),8.5],       # South Ave
	[Vector2(-44,-4),Vector2(-280,-38),8.0],  # West Ave (angled NW like reference)
	[Vector2(44,-4),Vector2(280,-38),8.0],    # East Ave (angled NE like reference)
	[Vector2(-32,32),Vector2(-118,116),8.0],  # SW Diagonal Ave
	[Vector2(-118,116),Vector2(-118,266),8.0],# SW Pool Ave
	[Vector2(32,32),Vector2(118,116),8.0],    # SE Diagonal Ave
	[Vector2(118,116),Vector2(118,266),8.0],  # SE Waterfront Ave
	[Vector2(-280,108),Vector2(-118,108),7.5],# Residential lower street
	[Vector2(118,108),Vector2(280,108),7.5],  # Nightclub lower street
]

# 20 shared Kamraz cars distributed along every road across the island: [x, z, yaw]
# Validated clear of buildings, props, 0.50 m elevated curbs, door swing arcs, and taxis.
const KAMRAZ_SPAWNS=[
	[-16.48, 40.80, 1.1868],   # 0: Spawn Plaza Ring (SW)
	[20.66, -38.85, -2.0595],  # 1: Spawn Plaza Ring (NE)
	[5.40, -134.16, 0.0000],   # 2: North Ave (East curb)
	[5.40, -226.96, 0.0000],   # 3: North Ave (North end)
	[5.40, 94.84, 0.0000],     # 4: South Ave (Shops north)
	[5.40, 152.56, 0.0000],    # 5: South Ave (Shops mid)
	[-5.40, 219.16, -3.1416],  # 6: South Ave (Shops south)
	[-123.53, -20.51, 1.4277], # 7: West Ave (Nature Park south)
	[-219.35, -24.21, -1.7139],# 8: West Ave (West end)
	[123.53, -20.51, 1.7139],  # 9: East Ave (Amusement Park south)
	[219.35, -24.21, -1.4277], # 10: East Ave (East end)
	[-78.49, 70.42, 2.3444],   # 11: SW Diagonal Ave
	[-123.00, 161.00, -3.1416],# 12: SW Pool Ave (north)
	[-113.00, 227.00, 0.0000], # 13: SW Pool Ave (south)
	[78.49, 70.42, 0.7972],    # 14: SE Diagonal Ave
	[123.00, 161.00, 0.0000],  # 15: SE Waterfront Ave (north)
	[113.00, 230.00, -3.1416], # 16: SE Waterfront Ave (south)
	[-169.84, 103.40, 1.5708], # 17: Residential lower street (east)
	[-239.50, 112.60, -1.5708],# 18: Residential lower street (west)
	[186.04, 112.60, -1.5708], # 19: Nightclub lower street (Club Nova)
]

# 6 extra parked taxis used in solo mode only: [x, z, yaw]
const TAXI_SPAWNS=[
	[-5.40, -210.00, 3.1416],
	[5.40, -160.00, 0.0000],
	[-5.40, -95.00, 3.1416],
	[5.40, -76.00, 0.0000],
	[-5.40, 82.00, 3.1416],
	[5.40, 125.00, 0.0000],
]

# Trails outside Nature Park. The park has its own curved network in park_plan.gd.
const TRAILS=[
	[Vector2(28,-22),Vector2(78,-84)],
	[Vector2(78,-84),Vector2(142,-96)],
	[Vector2(142,-96),Vector2(226,-156)],
	[Vector2(142,-96),Vector2(128,-192)],
	[Vector2(118,258),Vector2(180,258)],
	[Vector2(180,258),Vector2(268,242)],
]

# Swimming Pool lobes (SW Resort)
const POOL_LOBES=[
	[Vector2(-196,214),34.0,22.0],
	[Vector2(-218,194),20.0,16.0],
	[Vector2(-168,228),18.0,14.0],
]

# Solid AABBs for collision (world X, Z, half_w, half_d) — kept exact with built 3D geometry!
static var _solids=[]
static var _circles=[]
static var _built_collision=false

# Spatial hash grid for solid world props & furniture (tables, chairs, benches, trees, fences, etc.)
const PROP_CELL=8.0
static var _props=[]
static var _prop_grid={}
static var _prop_tags={}

static func _prop_tile(x:float,z:float)->Vector2i:
	return Vector2i(floori(x/PROP_CELL),floori(z/PROP_CELL))

static func reset_props():
	_props.clear()
	_prop_grid.clear()
	_prop_tags.clear()

static func clear_prop_tag(tag:String):
	if not _prop_tags.has(tag):return
	for idx in _prop_tags[tag]:
		var prop=_props[idx]
		if not prop.active:continue
		prop.active=false
		for key in prop.cells:
			var bucket=_prop_grid.get(key)
			if bucket!=null:
				bucket.erase(idx)
				if bucket.is_empty():_prop_grid.erase(key)
	_prop_tags.erase(tag)

static func _insert_prop(prop:Dictionary,min_x:float,min_z:float,max_x:float,max_z:float):
	var idx=_props.size()
	var lo=_prop_tile(min_x,min_z)
	var hi=_prop_tile(max_x,max_z)
	var cells=[]
	for gx in range(lo.x,hi.x+1):
		for gz in range(lo.y,hi.y+1):
			var key=Vector2i(gx,gz)
			if not _prop_grid.has(key):_prop_grid[key]=[]
			_prop_grid[key].append(idx)
			cells.append(key)
	prop["active"]=true
	prop["cells"]=cells
	_props.append(prop)
	var tag:String=prop.get("tag","")
	if not tag.is_empty():
		if not _prop_tags.has(tag):_prop_tags[tag]=[]
		_prop_tags[tag].append(idx)

static func add_prop_circle(center:Vector2,radius:float,top_y:float=1.0,tag:String=""):
	if radius<=0.0:return
	var prop={"t":0,"c":center,"r":radius,"h":top_y,"tag":tag}
	_insert_prop(prop,center.x-radius,center.y-radius,center.x+radius,center.y+radius)

static func add_prop_box(xf:Transform3D,local_center:Vector2,half:Vector2,top_y:float=1.0,tag:String="",base_y:float=0.0):
	if half.x<=0.0 or half.y<=0.0:return
	var wc=xf*Vector3(local_center.x,0.0,local_center.y)
	var u=Vector2(xf.basis.x.x,xf.basis.x.z)
	var v=Vector2(xf.basis.z.x,xf.basis.z.z)
	if u.length_squared()<0.000001 or v.length_squared()<0.000001:return
	u=u.normalized()
	v=v.normalized()
	var c=Vector2(wc.x,wc.z)
	var ext_x=absf(u.x)*half.x+absf(v.x)*half.y
	var ext_z=absf(u.y)*half.x+absf(v.y)*half.y
	var prop={"t":1,"c":c,"half":half,"u":u,"v":v,"h":top_y,"tag":tag}
	if base_y>0.:prop["base_y"]=base_y
	_insert_prop(prop,c.x-ext_x,c.y-ext_z,c.x+ext_x,c.y+ext_z)

static func add_prop_segment(p0:Vector2,p1:Vector2,half_thick:float,top_y:float=1.16,tag:String=""):
	var d=p1-p0
	var length=d.length()
	if length<0.001:return
	var dir=d/length
	var mid=(p0+p1)*0.5
	var xf=Transform3D(Basis(Vector3(dir.x,0,dir.y),Vector3.UP,Vector3(-dir.y,0,dir.x)),Vector3(mid.x,0,mid.y))
	add_prop_box(xf,Vector2.ZERO,Vector2(length*0.5,half_thick),top_y,tag)

static func prop_normal(p:Vector3,r:float,use_height:bool=false)->Vector3:
	if _prop_grid.is_empty():return Vector3.ZERO
	var lo=_prop_tile(p.x-r,p.z-r)
	var hi=_prop_tile(p.x+r,p.z+r)
	var single=lo==hi
	var at=Vector2(p.x,p.z)
	var checked=null
	if not single:checked={}
	for gx in range(lo.x,hi.x+1):
		for gz in range(lo.y,hi.y+1):
			var bucket=_prop_grid.get(Vector2i(gx,gz))
			if bucket==null:continue
			for idx in bucket:
				if checked!=null:
					if checked.has(idx):continue
					checked[idx]=true
				var prop=_props[idx]
				if not prop.active:continue
				if use_height and p.y>=prop.h:continue
				if prop.has("base_y") and p.y<prop.base_y:continue
				if prop.t==0:
					var delta=at-prop.c
					var md=prop.r+r
					if delta.length_squared()<md*md:
						if delta.is_zero_approx():return Vector3.RIGHT
						return Vector3(delta.x,0,delta.y).normalized()
				else:
					var rel=at-prop.c
					var u:Vector2=prop.u
					var v:Vector2=prop.v
					var h:Vector2=prop.half
					var lx=rel.dot(u)
					var lz=rel.dot(v)
					var cx=clampf(lx,-h.x,h.x)
					var cz=clampf(lz,-h.y,h.y)
					var ox=lx-cx
					var oz=lz-cz
					var d2=ox*ox+oz*oz
					if d2>=r*r:continue
					if d2>0.000001:
						var inv=1.0/sqrt(d2)
						var wn=u*(ox*inv)+v*(oz*inv)
						return Vector3(wn.x,0,wn.y)
					var pen_x=h.x-absf(lx)
					var pen_z=h.y-absf(lz)
					var wn2=(u*(1.0 if lx>=0.0 else -1.0)) if pen_x<pen_z else (v*(1.0 if lz>=0.0 else -1.0))
					return Vector3(wn2.x,0,wn2.y)
	return Vector3.ZERO

static func island_sdf(p:Vector2):
	# Returns negative inside the island land mass, positive in the ocean.
	# Slightly rounded square (600x600m) with organic shoreline wobble.
	var wob=sin(p.x*0.031+0.4)*3.2+cos(p.y*0.027-0.8)*3.0+sin((p.x+p.y)*0.019)*2.4
	var q=Vector2(absf(p.x),absf(p.y))-Vector2(272.0,262.0)
	var d=q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-20.0
	return d+wob

static func pool_sdf(p:Vector2)->float:
	var best=999.0
	for l in POOL_LOBES:
		var r=Vector2(l[1],l[2])
		var q=(p-l[0])/r
		var d=(q.length()-1.0)*minf(r.x,r.y)
		# Smooth union between lobes for an organic luxury resort pool shape
		if best>900.0:best=d
		else:
			var k=7.0
			var h=clampf(0.5+0.5*(d-best)/k,0.0,1.0)
			best=lerpf(d,best,h)-k*h*(1.0-h)
	return best

static func _smin(a:float,b:float,k:float)->float:
	var h=clampf(0.5+0.5*(b-a)/k,0.0,1.0)
	return lerpf(b,a,h)-k*h*(1.0-h)

static func road_union_sdf(p:Vector2)->float:
	var d_ring=absf(p.length()-41.5)-7.5
	var d_segs=INF
	for road in ROADS:
		d_segs=minf(d_segs,dist_to_segment(p,road[0],road[1])-float(road[2]))
	return _smin(d_ring,d_segs,1.5)

static func sidewalk_sdf(p:Vector2)->float:
	# Negative inside the elevated pedestrian footpath (0 <= d_union <= 3.4 m, shore >= 14 m).
	var du=road_union_sdf(p)
	var d_band=maxf(-du,du-SIDEWALK_OUT)
	var d_coast=island_sdf(p)+14.0
	return maxf(d_band,d_coast)

static func sidewalk_height(p:Vector2)->float:
	return SIDEWALK_Y if sidewalk_sdf(p)<=0.0 else 0.0

static func in_pool(p:Vector2):
	return pool_sdf(p)<0.0

# Returns walkable/swimmable water depth in metres (0 = dry land)
static func water_depth(p:Vector2)->float:
	var pd=pool_sdf(p)
	if pd<0.0:
		# Smooth ramp from shallow steps (0.45m) down to deep swimming basin (1.28m)
		return clampf(0.45+(-pd/12.0)*0.83,0.35,1.28)
	if p.x<-48.0 and p.x>-258.0 and p.y<-108.0 and p.y>-244.0:
		if _park_plan==null:_park_plan=ParkPlan.new()
		if _park_plan.in_bed(p) and ParkPlan.deck_y(p)<=0.0:
			var h=Terrain.height(p)
			if h<RIVER_WATER_Y:
				return clampf(RIVER_WATER_Y-h,0.0,0.95)
	var sd=island_sdf(p)
	if sd>SHORE_WATERLINE and not DOCK_RECT.has_point(p):
		return clampf((sd-SHORE_WATERLINE)*0.42,0.0,0.95)
	return 0.0

# Walkable elevated roller coaster station deck (Platform1) & staircases (Stairs_U / Stairs_D).
# Only engages surfaces within step tolerance of cur_y so players walk cleanly underneath the
# deck and cannot clip up through sides or drop off elevated railings.
const COASTER_DECK_Y=6.39
const COASTER_MAIN_DECK=Rect2(147.98,-198.15,23.46,13.75)
const COASTER_SOUTH_LANDING=Rect2(160.40,-184.60,11.04,2.72)
const COASTER_NORTH_LANDING=Rect2(153.10,-200.24,5.30,2.24)
const COASTER_STAIRS_U=Rect2(154.14,-183.91,6.54,2.04) # ascends East: 154.14 -> 160.68
const COASTER_STAIRS_D=Rect2(158.25,-200.18,6.54,2.04) # descends East: 158.25 -> 164.79
const COASTER_STEP_TOL=0.95

static func coaster_deck_y(p:Vector2,cur_y:float)->float:
	var best:=0.0
	var on_deck=COASTER_MAIN_DECK.has_point(p) or COASTER_SOUTH_LANDING.has_point(p) or COASTER_NORTH_LANDING.has_point(p)
	if on_deck and absf(COASTER_DECK_Y-cur_y)<=COASTER_STEP_TOL:
		best=maxf(best,COASTER_DECK_Y)
	if COASTER_STAIRS_U.has_point(p):
		var tu=clampf((p.x-COASTER_STAIRS_U.position.x)/COASTER_STAIRS_U.size.x,0.0,1.0)
		var yu=tu*COASTER_DECK_Y
		if absf(yu-cur_y)<=COASTER_STEP_TOL:
			best=maxf(best,yu)
	if COASTER_STAIRS_D.has_point(p):
		var td=clampf((COASTER_STAIRS_D.end.x-p.x)/COASTER_STAIRS_D.size.x,0.0,1.0)
		var yd=td*COASTER_DECK_Y
		if absf(yd-cur_y)<=COASTER_STEP_TOL:
			best=maxf(best,yd)
	return best

static func dist_to_segment(p:Vector2,a:Vector2,b:Vector2):
	var ab=b-a
	var l2=ab.length_squared()
	if l2<0.0001:return p.distance_to(a)
	var t=clampf((p-a).dot(ab)/l2,0.0,1.0)
	return p.distance_to(a+ab*t)

static func ensure_collision():
	if _built_collision:return
	_built_collision=true
	_solids.clear()
	_circles.clear()
	# Central fountain basin
	_circles.append([Vector2(0,0),FOUNTAIN_R+0.3])
	# Amusement park main solid cores
	_circles.append([Vector2(142,-96),4.0])    # Carousel center column
	_circles.append([Vector2(58,-132),3.5])    # Swing tower mast
	_solids.append(Rect2(72,-66,10,6))         # Ticket booth
	_solids.append(Rect2(174,-72,10,6))        # Snack stall 1
	_solids.append(Rect2(190,-72,10,6))        # Snack stall 2
	# Residential houses (W) — 8 varied homes across 2 clean suburban streets (+ 1 empty customizable plot!)
	_solids.append(Rect2(-264,-8,34,28))        # Home 1: Modern 2-storey villa
	_solids.append(Rect2(-216,-4,32,26))        # Home 2: Coastal pitched cottage
	_solids.append(Rect2(-170,0,32,26))         # Home 3: Contemporary flat-roof
	_solids.append(Rect2(-128,6,30,24))         # Home 4: Minimalist 2-storey townhouse
	_solids.append(Rect2(-264,48,34,28))        # Home 5: Suburban pitched classic
	_solids.append(Rect2(-216,50,32,26))        # Home 6: Sunny bungalow
	_solids.append(Rect2(-170,52,32,26))        # Home 7: Starter modern
	_solids.append(Rect2(-128,54,30,24))        # Home 8: Brick 2-storey family home
	# Swimming pool Resort Clubhouse (SW)
	_solids.append(Rect2(-272,140,34,48))      # Main clubhouse / changing rooms
	_solids.append(Rect2(-264,234,20,16))      # Drink cabana
	# Shopping & Cafes District (South-Central) — 10 colorful buildings!
	_solids.append(Rect2(-96,128,28,22))       # Coffee Shop
	# Garden Cafe registers individual walls, glazing and furniture in Cafe.build().
	_solids.append(Rect2(24,128,28,22))        # Ice Cream Shop
	_solids.append(Rect2(64,128,32,22))        # Fast-Food
	_solids.append(Rect2(-96,178,26,22))       # Bakery
	_solids.append(Rect2(-54,178,28,22))       # Fashion Boutique
	_solids.append(Rect2(24,178,30,22))        # Clothing Store
	_solids.append(Rect2(66,178,26,22))        # Accessories Shop
	_solids.append(Rect2(-86,232,36,24))       # Beauty Salon
	_solids.append(Rect2(36,232,42,24))        # General Store
	# Remove any zero-area placeholder
	_solids=_solids.filter(func(r):return r.size.x>0.1 and r.size.y>0.1)

static func box_normal(dx,dz,rx,rz):
	if absf(dx)>=rx or absf(dz)>=rz:return Vector3.ZERO
	if rx-absf(dx)<rz-absf(dz):return Vector3.RIGHT if dx>0 else Vector3.LEFT
	return Vector3.BACK if dz>0 else Vector3.FORWARD

static func collision_normal(p:Vector3,r:float,use_height:bool=false):
	ensure_collision()
	var at=Vector2(p.x,p.z)
	# Allow walking onto the southeastern wooden dock extending into the ocean.
	var on_dock=DOCK_RECT.grow(-r*0.25).has_point(at)
	if not on_dock:
		var sd=island_sdf(at)
		if sd>-r-1.0:
			var eps=1.5
			var gx=island_sdf(at+Vector2(eps,0))-island_sdf(at-Vector2(eps,0))
			var gz=island_sdf(at+Vector2(0,eps))-island_sdf(at-Vector2(0,eps))
			var g=Vector2(gx,gz)
			if g.length_squared()<0.0001:return Vector3(-at.x,0,-at.y).normalized()
			return Vector3(-g.x,0,-g.y).normalized()
	elif at.x<DOCK_RECT.position.x+r:
		return Vector3.RIGHT
	elif at.x>DOCK_RECT.end.x-r:
		return Vector3.LEFT
	elif at.y>DOCK_RECT.end.y-r:
		return Vector3.FORWARD
	# Solid building/prop rectangles
	for rect in _solids:
		var c=rect.get_center()
		var n=box_normal(p.x-c.x,p.z-c.y,rect.size.x*0.5+r,rect.size.y*0.5+r)
		if n!=Vector3.ZERO:return n
	# Solid circles
	for c_entry in _circles:
		var delta=at-c_entry[0]
		var md=c_entry[1]+r
		if delta.length_squared()<md*md:
			if delta.is_zero_approx():return Vector3.RIGHT
			return Vector3(delta.x,0,delta.y).normalized()
	# Solid world props & furniture (tables, chairs, benches, trees, fences, etc.)
	return prop_normal(p,r,use_height)

static func location(p:Vector3):
	var at=Vector2(p.x,p.z)
	if DOCK_RECT.grow(3.0).has_point(at):return "Wooden Dock"
	if island_sdf(at)>-6.0:return "Ocean Shore"
	if at.length()<=PLAZA_R+4.0:return "Spawn Plaza"
	if p.x<=-12 and p.z<=-34:return "Nature Park"
	if p.x>=12 and p.z<=-34:return "Amusement Park"
	if p.x<=-122 and p.z>-34 and p.z<=106:return "Housing Area"
	if p.x>=122 and p.z>-34 and p.z<=106:return "Nightclub"
	if p.x<=-122 and p.z>106:return "Swimming Pool"
	if p.x>=122 and p.z>106:return "Relax Zone"
	return "Shops & Cafes"
