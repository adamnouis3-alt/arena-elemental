extends RefCounted
## Orlas discontinuas del valle: pinar, transición de ladera y pastizal.
## Solo añade plantas a los lotes de viento y distancia que ya usa el paisaje.
const Land:=preload("res://landscape/valley_data.gd")
const Forest:=preload("res://landscape/forest_plan.gd")
const Lake:=preload("res://landscape/valley_lake.gd")
const Grass:=preload("res://landscape/valley_grassland.gd")
const CAP:=2680
const POINTS:= [
	# centro, radios, giro, número de islas, tipo: 0 orla, 1 ladera, 2 pastos.
	[Vector2(-339.,192.),Vector2(76.,27.),-.17,19,0],
	[Vector2(-452.,165.),Vector2(73.,29.),.10,16,0],
	[Vector2(-248.,287.),Vector2(55.,28.),.27,16,0],
	[Vector2(-260.,-327.),Vector2(58.,33.),-.33,18,0],
	[Vector2(-400.,-99.),Vector2(62.,42.),.37,19,1],
	[Vector2(-209.,-218.),Vector2(70.,43.),-.19,20,1],
	[Vector2(154.,441.),Vector2(58.,26.),.22,17,2],
	[Vector2(319.,436.),Vector2(54.,27.),-.18,17,2],
	[Vector2(345.,317.),Vector2(69.,23.),-.10,17,2],
]
static func enabled()->bool:
	var args:=OS.get_cmdline_user_args()
	return not args.has("--orlas-base") and not args.has("--relleno-valle-base")

static func permitted(p:Vector2,kind:int)->bool:
	# Los agentes lacustres y litorales tienen sus propios planes.
	if p.distance_to(Lake.CENTER)<121. or p.distance_to(Forest.GLADE)<42.: return false
	if p.distance_to(Grass.HORSES_VADO)<25. or p.distance_to(Grass.HORSES_ESTE)<26.: return false
	if p.x>444. or p.x<-524. or p.y<-375. or p.y>502.: return false
	if Land.raw(p.x,p.y)<Land.WATER_LEVEL+1.15 or Land.raw(p.x,p.y,1)>.012: return false
	if Land.raw(p.x,p.y,2)>.245 or Land.raw(p.x,p.y,3)>.50: return false
	if kind>=2 and Forest.cover(p)>.84: return false
	return true

static func _disk(rng:RandomNumberGenerator)->Vector2:
	return Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())

static func add(ecology)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=820611
	var counts:=PackedInt32Array([0,0,0,0])
	var zones:=PackedInt32Array()
	var roots:=PackedVector3Array()
	var area:Dictionary={}
	var old_sectors:Dictionary=ecology.ground_sectors.duplicate()
	for zone:Array in POINTS:
		var sc:=0
		var center:Vector2=zone[0]
		var band:int=zone[4]
		var radius:Vector2=zone[1]
		for pocket:int in zone[3]:
			# Un ruido continuo retira islas enteras para dejar leer la pendiente.
			var off:=(_disk(rng)*radius).rotated(zone[2])
			var anchor:=center+off
			var hollow:=.59*sin(anchor.x*.085+anchor.y*.059)+.41*cos(anchor.x*.076-anchor.y*.087)
			var dry:=hollow>.13 or band==1
			var spread:=rng.randf_range(3.2,6.6)
			var n:=22 if hollow>-.54 else 9
			for i in n:
				if roots.size()>=CAP: break
				var p:=anchor+_disk(rng)*spread
				var kind:=1 if dry and i%4!=3 else 0
				if i<4 and hollow>-.11:
					kind=3 if i==0 and band!=2 else 2
				if not permitted(p,kind): continue
				var size_m:=rng.randf_range(.60,1.08)
				if kind>=2:
					size_m*=1.24 if band==0 else .9
				if ecology.sow(kind,p,size_m,rng):
					roots.append(Vector3(p.x,float(kind),p.y))
					counts[kind]+=1
					sc+=1
					area[Vector2i(floori(p.x/36.),floori(p.y/36.))]=true
		zones.append(sc)
	var new_sectors:=0
	for tile in area:
		if not old_sectors.has(tile): new_sectors+=1
	return {"counts":counts,"zones":zones,"roots":roots,"sectors":area.size(),"new_sectors":new_sectors}
