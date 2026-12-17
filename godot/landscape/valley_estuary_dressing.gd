extends Node3D
## Dos promontorios erosionados dejan abierta la ensenada central, la rompiente y el sendero.
const Land:=preload("res://landscape/valley_data.gd")
const Coast:=preload("res://landscape/valley_coast.gd")
const River:=preload("res://landscape/valley_tributary.gd")
const Rocks:=preload("res://landscape/scree_mesh.gd")
const SolidRock:=preload("res://landscape/solidity_rocks.gd")
const Leaves:=preload("res://landscape/foliage_ground.gd")
const ROUTE:=[Vector2(700,452),Vector2(714,461),Vector2(736,481),Vector2(750,489),Vector2(758,501)]
const SHORE_CLUSTERS:=[
	[399.,14.,.59],[412.,16.,1.0],[423.,9.,.92],[437.,15.,.84],[450.,11.,.69],
	[462.,17.,.33],[480.,23.,.14],[526.,23.,.14],[544.,19.,.35],[555.,12.,.76],
	[570.,15.,1.0],[584.,9.,.93],[597.,15.,.82],[609.,19.,.53],
]
const PROBES:=[Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN,
	Vector2(-.707,-.707),Vector2(.707,-.707),Vector2(-.707,.707),Vector2(.707,.707)]
var solid_footprints:Array[Dictionary]=[]
var stamps:Array[Dictionary]=[]
var stats:Dictionary={"estratos":0,"escaneadas":0,"cantos":0,"grava":0,"barrones":0,"verdolagas":0,"matas":0}
var max_gap:=-INF
var _terrain:Callable
var _stone:ShaderMaterial
var _scan:Mesh
var _scan_material:Material
var _valley:Node3D
var _rock_tiles:Dictionary={}
var _plant_tiles:Dictionary={}
var _big: Array[Vector3]=[]
var _rng:=RandomNumberGenerator.new()
var _sector:=0

static func enabled() -> bool:
	return Coast.enabled() and not OS.get_cmdline_user_args().has("--orilla-salina-base")

static func path_clearance(p:Vector2) -> float:
	var nearest:=INF
	for i in range(ROUTE.size()-1):
		nearest=minf(nearest,p.distance_to(Geometry2D.get_closest_point_to_segment(p,ROUTE[i],ROUTE[i+1])))
	return nearest

static func clear_to_dress(p:Vector2, radius:float, dry_min:float=.02, for_plant:bool=false) -> bool:
	if p.x-radius<723. or p.x+radius>799.1 or p.y-radius<385. or p.y+radius>624.: return false
	if p.x>711. and p.y>442. and p.y<522. and path_clearance(p)<5.2+radius: return false
	# A clear line from the last path bend right through the foreshore.
	if p.x+radius>752. and absf(p.y-501.)<11.5+radius: return false
	if p.distance_to(Vector2(741.,482.))<4.2+radius: return false
	if River.enabled() and River.REACH.grow(6.0+radius).has_point(p):
		var water:=River.profile(p)
		if water.z<water.y+4.4+radius: return false
	var dx:=Land.raw(p.x+1.1,p.y)-Land.raw(p.x-1.1,p.y)
	var dz:=Land.raw(p.x,p.y+1.1)-Land.raw(p.x,p.y-1.1)
	if Vector2(dx,dz).length()/2.2>(.72 if for_plant else .81): return false
	for offset:Vector2 in PROBES:
		var q:=p+offset*radius
		if Land.raw(q.x,q.y,1)>.021 or Land.ground(q.x,q.y)<dry_min: return false
	return true

func install(valley:Node3D,wind) -> void:
	name="OrillaSalina"
	if not enabled(): return
	_valley=valley
	_terrain=Callable(valley,"height")
	_rng.seed=1249106
	_stone=ShaderMaterial.new()
	_stone.shader=preload("res://landscape/valley_estuary_stone.gdshader")
	_stone.set_shader_parameter("caliza",preload("res://landscape/assets/cliff.jpg"))
	_stone.set_shader_parameter("granalla",preload("res://landscape/assets/ground/bank-color.jpg"))
	prepare_scan()
	for row:Array in SHORE_CLUSTERS:
		deposit(float(row[0]),float(row[1]),float(row[2]))
		_sector+=1
	for key:Vector2i in _rock_tiles:
		var item:Dictionary=_rock_tiles[key]
		var st:SurfaceTool=item.st
		st.index()
		var node:=visual(st.commit(),item.origin,_stone,false,83. if key.y==2 else 123.)
		node.name="GuijarrosDePlaya" if key.y==1 else "GravaDeSal"
	if wind!=null:
		var plants:Array[Mesh]=[marram(false),purslane(),saltbrush()]
		var names:Array[String]=["BarronCostero","VerdolagaDeMar","MataSalina"]
		var mats:Array[ShaderMaterial]=[wind.material(1.19),wind.material(.90),wind.material(.61)]
		for key:Vector2i in _plant_tiles:
			var poses:Array[Transform3D]=[]
			poses.assign(_plant_tiles[key])
			var end:float=[99.,72.,113.][key.y]
			var batch:MultiMeshInstance3D=valley.multimesh(plants[key.y],poses,mats[key.y],false,0.,end,self)
			batch.name=names[key.y]
			batch.visibility_range_end_margin=7.
			batch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			batch.multimesh.custom_aabb=batch.multimesh.get_aabb().grow(.50)
			batch.set_meta("no_toon",true)
	print("VALLE_ORILLA_SALINA ",stats," sólidos=",solid_footprints.size()," apoyo=",snappedf(max_gap,.001))

func prepare_scan() -> void:
	var pack:=preload("res://landscape/assets/hero-rock-baked.glb").instantiate()
	var pieces:=pack.find_children("*","MeshInstance3D",true,false)
	if not pieces.is_empty():
		var piece:=pieces[0] as MeshInstance3D
		_scan=piece.mesh
		var shared:=_scan.surface_get_material(0) if _scan!=null else null
		if shared is StandardMaterial3D:
			_scan_material=shared.duplicate() as StandardMaterial3D
			_scan_material.albedo_color=Color(.87,.86,.81)
			_scan_material.metallic=0.
			_scan_material.metallic_specular=.29
			_scan_material.roughness=.88
			_scan_material.remove_meta("toon")
		else: _scan_material=shared
	pack.free()

func deposit(z:float,back:float,strength:float) -> void:
	var inland:=Vector2(Coast.shoreline(z)-back,z)
	var shore:=Vector2(Coast.shoreline(z)-5.8,z)
	# Outcrops mark the promontories; the central cove stays predominantly open sand.
	if strength>.55:
		for j in (3 if strength>.83 else 2):
			for retry in 12:
				var p:=inland+Vector2(_rng.randf_range(-6.,3.7),_rng.randf_range(-5.4,6.1))
				var edge:=_rng.randf_range(3.2,5.9)*(1. if j==0 else .76)
				var size:=Vector3(edge,edge*_rng.randf_range(.33,.56),edge*_rng.randf_range(.60,.91))
				# Alternate layered shelves with broken, squat side blocks rather than repeat one ringed silhouette.
				var morphology:=0 if (_sector+j*3)%5 in [0,2] else 1
				if rock(p,size,.21+_rng.randf_range(-.74,.65),morphology,false): break
		if _sector%2==1 or strength>.95:
			for retry in 9:
				var p:=inland+Vector2(_rng.randf_range(-5.2,3.8),_rng.randf_range(-6.5,6.5))
				var s:=_rng.randf_range(1.55,3.35)
				if scan(p,Vector3(s,s*_rng.randf_range(.56,.82),s*_rng.randf_range(.71,1.02)),_rng.randf()*TAU): break
	for k in range(int(8.+strength*25.)):
		var p:=shore+Vector2(_rng.randf_range(-8.1,2.4),_rng.randf_range(-8.4,8.4))
		var tall:=_rng.randf_range(.14,.66)*(1.45 if k%10==0 else 1.)
		rock(p,Vector3(tall,tall*_rng.randf_range(.42,.71),tall*_rng.randf_range(.65,1.08)),_rng.randf()*TAU,1,true)
	for k in range(int(17.+strength*41.)):
		var p:=shore+Vector2(_rng.randf_range(-5.6,2.85),_rng.randf_range(-9.7,9.7))
		var tiny:=_rng.randf_range(.065,.19)
		rock(p,Vector3(tiny,tiny*_rng.randf_range(.46,.69),tiny*_rng.randf_range(.71,1.11)),_rng.randf()*TAU,2,true)
	for j in (4 if strength>.50 else 3):
		var patch:=inland+Vector2(_rng.randf_range(-8.0,7.3),_rng.randf_range(-7.3,7.3))
		plant_patch(patch,0,int(13.+strength*13.),2.4,.72)
	for j in 3:
		var patch:=inland+Vector2(_rng.randf_range(-1.,5.6),_rng.randf_range(-8.2,8.2))
		plant_patch(patch,1,7,1.65,.69)
	if strength>.42:
		for j in 2:
			var patch:=inland+Vector2(_rng.randf_range(-9.5,-4.),_rng.randf_range(-7.9,7.9))
			plant_patch(patch,2,5,1.86,.74)

func stamp(p:Vector2,radius:float,kind:String) -> void:
	stamps.append({"point":p,"r":radius,"y":Land.ground(p.x,p.y),"kind":kind})
	stats[kind]+=1

func free_of_big(p:Vector2,r:float,gap:float) -> bool:
	for hit in _big:
		if p.distance_to(Vector2(hit.x,hit.y))<(r+hit.z)*gap: return false
	return true

func rock(p:Vector2,size:Vector3,angle:float,kind:int,rounded:bool) -> bool:
	var rim:=Rocks.outline(_rng,p,size,angle,kind,rounded)
	var radius:=0.
	for point:Vector2 in rim: radius=maxf(radius,p.distance_to(point))
	if not clear_to_dress(p,radius,.14 if not rounded else .03): return false
	if not free_of_big(p,radius,.88 if not rounded else .76): return false
	var origin:=Vector3(p.x,Land.raw(p.x,p.y),p.y)
	if not rounded:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		max_gap=maxf(max_gap,Rocks.write(st,origin,p,rim,size.y,kind,false,_terrain,_rng))
		st.index()
		var geometry:=st.commit()
		var n:=visual(geometry,origin,_stone,true,232.)
		n.name="EstratoDelMar"
		n.set_instance_shader_parameter("relief_height",size.y)
		_add_solid(geometry,Transform3D(Basis.IDENTITY,origin-Vector3.UP*Land.WATER_LEVEL),p,minf(size.x,size.z))
		_big.append(Vector3(p.x,p.y,radius))
		stamp(p,radius,"estratos")
	else:
		var key:=Vector2i(_sector,kind)
		if not _rock_tiles.has(key):
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_rock_tiles[key]={"st":st,"origin":origin}
		var item:Dictionary=_rock_tiles[key]
		max_gap=maxf(max_gap,Rocks.write(item.st,item.origin,p,rim,size.y,kind,true,_terrain,_rng))
		stamp(p,radius,"grava" if kind==2 else "cantos")
	return true

func scan(p:Vector2,size:Vector3,angle:float) -> bool:
	if _scan==null or _scan_material==null: return false
	var radius:=Vector2(size.x,size.z).length()*.53
	if not clear_to_dress(p,radius,.27) or not free_of_big(p,radius,.87): return false
	var ground:=INF
	for q:Vector2 in PROBES:
		ground=minf(ground,Land.raw(p.x+q.x*radius*.78,p.y+q.y*radius*.78))
	var bounds:=_scan.get_aabb()
	var basis:=Basis(Vector3.UP,angle).scaled_local(size/bounds.size)
	var base:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var origin:=Vector3(p.x,ground-size.y*.17,p.y)-basis*base
	var n:=visual(_scan,origin,_scan_material,true,194.)
	n.name="CantoEscaneado"
	n.basis=basis
	_add_solid(_scan,Transform3D(basis,origin-Vector3.UP*Land.WATER_LEVEL),p,minf(size.x,size.z))
	_big.append(Vector3(p.x,p.y,radius))
	stamp(p,radius,"escaneadas")
	return true

func _add_solid(mesh:Mesh,to_world:Transform3D,p:Vector2,width:float) -> void:
	var faces:=mesh.get_faces()
	if faces.is_empty(): return
	var bounds:=AABB(to_world*faces[0],Vector3.ZERO)
	for i in faces.size():
		faces[i]=to_world*faces[i]
		bounds=bounds.expand(faces[i])
	var ground:=Land.ground(p.x,p.y)
	for multiplier:float in [.30,.23,.17]:
		var radius:=width*multiplier
		if radius<.285: continue
		var cap:=INF
		var low:=INF
		var clean:=true
		for probe:Vector2 in PROBES:
			var q:=p+probe*radius
			var h:=Land.ground(q.x,q.y)
			var top:=SolidRock._mesh_top(faces,q,bounds)
			clean=clean and top>=h+.20
			cap=minf(cap,top)
			low=minf(low,h)
		if clean and cap>ground+.30:
			solid_footprints.append({"point":p,"r":radius,"base":low-.10,"top":cap-.065})
			return

func register_solids(world) -> int:
	if world.has_meta("piedra_costera_registrada"): return 0
	world.set_meta("piedra_costera_registrada",true)
	for shape in solid_footprints:
		var p:Vector2=shape.point
		var col:Dictionary=world.cols.add_col(p.x,p.y,float(shape.r),"canto_costero")
		world.cols.set_span(col,float(shape.base),float(shape.top))
		col.h=float(shape.top)-Land.ground(p.x,p.y)
	return solid_footprints.size()

func visual(mesh:Mesh,at:Vector3,material:Material,shadows:bool,dist:float) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.position=at
	node.material_override=material
	node.visibility_range_end=dist
	node.visibility_range_end_margin=11.
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.set_meta("no_toon",true)
	if not shadows: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func plant_patch(center:Vector2,kind:int,count:int,spread:float,size:float) -> void:
	for j in count:
		var p:=center+Vector2.from_angle(_rng.randf()*TAU)*sqrt(_rng.randf())*spread
		var scale_m:=_rng.randf_range(size*.62,size*1.35)
		var radius:float=scale_m*[.30,.32,.54][kind]
		var minimum:float=[.63,.37,1.35][kind]
		if not clear_to_dress(p,radius,minimum,true) or Land.ground(p.x,p.y)>5.85 or not free_of_big(p,radius,.75): continue
		var h:=Vector3(scale_m,scale_m*_rng.randf_range(.68,1.24),scale_m)
		var pose:=Transform3D(Basis(Vector3.UP,_rng.randf()*TAU).scaled_local(h),Vector3(p.x,Land.raw(p.x,p.y)-.022,p.y))
		var key:=Vector2i(_sector,kind)
		if not _plant_tiles.has(key): _plant_tiles[key]=[]
		_plant_tiles[key].append(pose)
		stamp(p,radius,["barrones","verdolagas","matas"][kind])

static func marram(_short:bool) -> Mesh:
	var r:=RandomNumberGenerator.new()
	r.seed=11251
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 18:
		var d:=Vector3(cos(i*2.399),0.,sin(i*2.399))
		var base:=d*r.randf_range(.02,.14)
		var horizontal:=r.randf_range(.09,.47)
		var h:=r.randf_range(.27,.79)
		var mid:=base+d*horizontal*.32+Vector3.UP*h*.73
		var tip:=base+d*horizontal+Vector3.UP*h*.57
		var light:=Color("#758060").lerp(Color("#b4ad75"),r.randf())
		Leaves.folded(st,base,mid,tip,d.cross(Vector3.UP),r.randf_range(.009,.026),Color("#494936"),light,.003)
	for j in 3:
		var d:=Vector3(cos(j*2.39),0.,sin(j*2.39))
		var h:=r.randf_range(.79,.99)
		var a:=d*.031
		var mast:=a+d*.089+Vector3.UP*h
		var side:=d.cross(Vector3.UP)
		Leaves.folded(st,a,a.lerp(mast,.52),mast,side,.007,Color("#5c6040"),Color("#a3a26b"),.002)
		for k in 5:
			var b:=mast-Vector3.UP*(.13-float(k)*.025)
			var c:=b+d*.026+Vector3.UP*.092
			Leaves.folded(st,b,b.lerp(c,.61),c,side,.013-float(k)*.001,Color("#827047"),Color("#c1ab72"),.005)
	st.generate_normals()
	st.index()
	return st.commit()

static func purslane() -> Mesh:
	var r:=RandomNumberGenerator.new()
	r.seed=71959
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a:=i*2.399+.23
		var d:=Vector3(cos(a),0.,sin(a))
		var side:=d.cross(Vector3.UP)
		var far:=r.randf_range(.22,.42)
		var stalk:=d*far+Vector3.UP*r.randf_range(.095,.21)
		Leaves.folded(st,Vector3.ZERO,stalk*.61+Vector3.UP*.012,stalk,side,.010,Color("#593c2e"),Color("#806750"),.005)
		for j in 5:
			var from:=stalk*(.23+float(j)*.16)
			for s:float in [-1.,1.]:
				var direction:=d.rotated(Vector3.UP,s*r.randf_range(.61,1.24))
				var tip:=from+direction*r.randf_range(.075,.131)+Vector3.UP*r.randf_range(.020,.050)
				var greener:=Color("#647c6b").lerp(Color("#94a58a"),r.randf_range(.04,.82))
				Leaves.folded(st,from,from.lerp(tip,.51)+Vector3.UP*.024,tip,direction.cross(Vector3.UP),.019,Color("#40554a"),greener,.011)
		if i<4:
			var bloom:=stalk+Vector3.UP*r.randf_range(.07,.17)
			Leaves.folded(st,stalk,stalk.lerp(bloom,.63),bloom,side,.006,Color("#6b4850"),Color("#967b75"),.002)
			for k in 5:
				var petals:=Vector3(cos(k*TAU/5.),0.,sin(k*TAU/5.))
				var tip:=bloom+petals*.026+Vector3.UP*.008
				Leaves.folded(st,bloom,bloom.lerp(tip,.47),tip,petals.cross(Vector3.UP),.010,Color("#6c514b"),Color("#b28d87"),.004)
	st.generate_normals()
	st.index()
	return st.commit()

static func saltbrush() -> Mesh:
	var r:=RandomNumberGenerator.new()
	r.seed=194343
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 15:
		var d:=Vector3(cos(i*2.399),0.,sin(i*2.399))
		var side:=d.cross(Vector3.UP)
		var sprout:=d*r.randf_range(.36,.66)+Vector3.UP*r.randf_range(.21,.57)
		var mid:=sprout*.49+Vector3.UP*.075
		Leaves.folded(st,Vector3.ZERO,mid,sprout,side,.013,Color("#493f35"),Color("#746d59"),.010)
		for j in 5:
			var from:=mid.lerp(sprout,.11+float(j)*.21)
			for s:float in [-1.,1.]:
				var leaf_axis:Vector3=d.rotated(Vector3.UP,s*r.randf_range(.75,1.49))
				var reach:=r.randf_range(.067,.16)
				var tip:=from+leaf_axis*reach+Vector3.UP*.072
				var tint:=Color("#697863").lerp(Color("#a7aa89"),r.randf())
				Leaves.folded(st,from,from.lerp(tip,.55)+Vector3.UP*.012,tip,leaf_axis.cross(Vector3.UP),reach*.21,Color("#4e5e4d"),tint,.008)
	st.generate_normals()
	st.index()
	return st.commit()
