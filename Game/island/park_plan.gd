extends RefCounted
# North is -Z. Both the terrain bake and the 3D builder use these metres.
const BANYAN=Vector2(-224,-123)
const GAZEBO=Vector2(-42,-183)
const PICNIC=Vector2(-135,-102)
const TERRACE=Vector2(-55,-81)
const NORTH=Vector2(-140,-242)
const FALLS=Vector2(-242,-248)
const LOOKOUT=Vector2(-213,-230)
const BRIDGES=[
	[Vector2(-196,-200),.42,11.,2.45],
	[Vector2(-79,-116),-1.16,9.,2.05]
]
const ISLETS=[[Vector2(-112,-167),5.8],[Vector2(-82,-181),3.9],[Vector2(-137,-176),3.3]]
const CLEARINGS=[[BANYAN,14.],[GAZEBO,9.],[PICNIC,12.],[TERRACE,13.],[NORTH,9.],[LOOKOUT,5.]]
const DECK=Rect2(-56,-185,11,4)
const BANK_SEATS=[Vector2(-159,-201),Vector2(-67,-143),Vector2(-103,-146),Vector2(-242,-177)]
const SECLUDED=[Vector2(-264,-156),Vector2(-186,-86),Vector2(-82,-245),Vector2(-35,-135)]
var beds=[]
var trails=[]
var edges=[]
var trail_grid={}
const CELL=10.

func _init():
	# Continuous future waterfall basin, channel and lake. The small pond
	# has its own bed. Islands are positive ground inside the first contour.
	beds.append(curve([-247,-240,-234,-241,-226,-236,-224,-225,-212,-219,-199,-213,-190,-201,-178,-193,-158,-194,-142,-190,-124,-185,-111,-184,-115,-198,-111,-207,-97,-216,-79,-215,-65,-210,-59,-201,-64,-194,-71,-190,-64,-187,-55,-185,-54,-180,-58,-175,-55,-170,-50,-159,-57,-151,-73,-146,-93,-148,-108,-151,-124,-155,-137,-162,-148,-173,-171,-177,-187,-183,-199,-194,-211,-207,-226,-213,-239,-214,-250,-218,-255,-228],true))
	beds.append(curve([-114,-119,-110,-125,-99,-126,-90,-122,-81,-120,-70,-121,-61,-125,-54,-121,-57,-115,-68,-110,-79,-112,-91,-111,-100,-114,-110,-113],true))
	for bed in beds:
		for i in bed.size():edges.append([bed[i-1],bed[i]])
	# Around the lake, from the fork at the western bridge, clockwise.
	path(2.7,[-219,-173,-213,-183,-210,-193,-196,-200,-181,-207,-159,-206,-146,-213,-133,-224,-114,-231,-92,-230,-73,-228,-55,-221,-40,-210,-33,-199,-33,-183,-37,-161,-46,-148,-64,-139,-86,-139,-108,-141,-132,-136,-152,-134,-173,-139,-189,-157,-203,-169,-219,-173],true)
	# The banyan loop and a quieter outer woodland trail.
	path(2.35,[-219,-173,-242,-165,-257,-151,-263,-132,-258,-113,-241,-100,-220,-97,-197,-101,-182,-114,-173,-139])
	path(1.65,[-263,-132,-268,-106,-253,-85,-231,-79,-205,-83,-197,-101])
	path(1.65,[-241,-100,-232,-111,-224,-123,-213,-130,-197,-142,-189,-157])
	path(1.48,[-210,-193,-224,-193,-241,-186,-256,-173,-257,-151])
	path(1.7,[-181,-207,-192,-218,-204,-222,-213,-230])
	path(1.68,[-133,-224,-140,-242,-153,-250,-178,-248,-196,-237,-213,-230])
	path(1.5,[-140,-242,-121,-249,-101,-244,-82,-245,-73,-228])
	path(1.65,[-55,-221,-40,-229,-31,-241,-24,-257])
	path(2.05,[-33,-199,-23,-189,-20,-170,-10,-162])
	path(2.5,[-33,-183,-42,-183,-54,-183])
	# Southern stream crossing and the two entrances from the plaza.
	path(2.45,[-86,-139,-83,-126,-79,-116,-74,-105,-78,-89,-70,-72,-56,-63,-40,-67,-25,-83,-25,-108,-31,-126,-46,-148])
	path(1.65,[-31,-126,-35,-135,-37,-161])
	path(1.78,[-74,-105,-61,-100,-48,-98,-36,-91,-25,-83])
	path(1.68,[-78,-89,-64,-84,-55,-81,-44,-80,-36,-91])
	path(2.55,[-56,-63,-58,-55,-55,-45,-47,-35,-43,-26])
	path(1.9,[-25,-108,-18,-114,-10,-114])
	path(2.2,[-173,-139,-164,-120,-153,-108,-135,-102,-115,-102,-96,-94,-78,-89])
	path(1.75,[-132,-136,-135,-122,-135,-102])
	path(1.6,[-186,-86,-172,-88,-153,-108])
	path(1.85,[-135,-102,-147,-86,-143,-68,-128,-56,-124,-34])
	path(1.65,[-143,-68,-116,-67,-98,-71,-78,-89])

static func curve(coords,loop=false):
	var p=PackedVector2Array()
	for i in range(0,coords.size(),2):p.append(Vector2(coords[i],coords[i+1]))
	var result=PackedVector2Array()
	var n=p.size()
	for i in (n if loop else n-1):
		var a=p[i-1] if loop or i>0 else p[i]
		var b=p[i]
		var c=p[(i+1)%n]
		var d=p[(i+2)%n] if loop or i+2<n else c
		var steps=maxi(2,ceili(b.distance_to(c)/2.25))
		for j in steps:result.append(b.cubic_interpolate(c,a,d,float(j)/steps))
	if not loop:result.append(p[-1])
	return result

func path(radius,coords,loop=false):
	var line=curve(coords,loop)
	if loop:line.append(line[0])
	trails.append([line,radius])
	for i in range(1,line.size()):
		var seg=[line[i-1],line[i],radius]
		var tile=Vector2i((line[i]/CELL).floor())
		for x in range(tile.x-1,tile.x+2):
			for z in range(tile.y-1,tile.y+2):
				var k=Vector2i(x,z)
				if not trail_grid.has(k):trail_grid[k]=[]
				trail_grid[k].append(seg)

func trail_distance(p):
	var d=1000.
	for s in trail_grid.get(Vector2i((p/CELL).floor()),[]):
		d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))-s[2])
	return d

func in_bed(p):
	for poly in beds:
		if Geometry2D.is_point_in_polygon(p,poly):
			for island in ISLETS:
				if p.distance_to(island[0])<island[1]:return false
			return true
	return false

func shore_distance(p):
	var d=INF
	for seg in edges:
		d=minf(d,p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1])))
	return sqrt(d)

static func deck_y(p):
	if p.x> -30. or p.x< -210. or p.y> -104. or p.y< -214.:return 0.
	for bridge in BRIDGES:
		var q=(p-bridge[0]).rotated(bridge[1])
		if absf(q.x)<=bridge[2] and absf(q.y)<=bridge[3]+.12:
			return .048+.49*(1.-pow(q.x/bridge[2],2))
	var radius=p.distance_to(GAZEBO)
	if radius<6.3 or DECK.has_point(p):return .18
	if radius<7.3:return .18*(7.3-radius)
	return 0.
