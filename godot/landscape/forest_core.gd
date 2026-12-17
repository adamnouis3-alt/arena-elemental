extends Node3D
const Plan := preload("res://landscape/forest_plan.gd")
const Land := preload("res://landscape/valley_data.gd")
const Assets := preload("res://landscape/ecology_assets.gd")
const Models := preload("res://landscape/forest_grove_assets.gd")
const Ground := preload("res://landscape/foliage_ground.gd")
const Pine := preload("res://landscape/foliage_pine.gd")
const CELL := 37.
const FLOOR_CELL := 26.
const FERN_LIMIT:=77.
const TREE_CUT:=78.
const BARK_CUT:=82.

var trees: Array[Dictionary] = []
var sector_trees: Dictionary = {}
var sector_floor: Dictionary = {}
var reports: Dictionary = {}
var rng := RandomNumberGenerator.new()
var plant_count := PackedInt32Array([0,0,0,0,0])

func install(pines: Pine, valley: Node3D, ecology: Node3D, leaf: Material) -> void:
	name = "BosquesCerrados"
	var profiles: Array[Dictionary] = []
	for i in range(3): profiles.append(Models.conifer(8821+i*113,i))
	var oak := Assets.oak(1345,1.34,1.19,false)
	profiles.append({"wood":oak.wood,"far_wood":oak.wood,"crown":oak.canopy,"far_crown":oak.far,"height":8.7,"width":5.,
		"fall_leaves":oak.fall_leaves,"fall_axes":oak.fall_axes})
	for zone: Dictionary in Plan.WOODS:
		build_zone(zone,ecology,profiles)
	for key: Vector2i in sector_trees:
		for kind: int in sector_trees[key]:
			var poses: Array[Transform3D] = sector_trees[key][kind]
			var model := profiles[kind]
			var lean := model.has("shadow")
			var cut := 64. if lean else TREE_CUT
			var wood_cut := 73. if lean else BARK_CUT
			batch(valley,model.wood,poses,pines.bark,0.,wood_cut,false)
			batch(valley,model.far_wood,poses,pines.bark,wood_cut,590.,false)
			batch(valley,model.crown,poses,leaf,0.,cut,false)
			batch(valley,model.far_crown,poses,leaf,cut,590.,false)
			# No hay un tercer lote por celda: la copa lejana y la sombra usan menos acículas.
			var shadow := batch(valley,model.get("shadow",model.far_crown),poses,leaf,0.,65. if lean else 96.,false)
			shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	sector_trees.clear()
	# Las raíces más cercanas a los recorridos siguen la superficie, no quedan al aire.
	for i in range(0,trees.size(),8):
		var row:=trees[i]
		var pose:Transform3D=row.pose
		var roots:=pines.mesh_part(self,Assets.oak_roots(pose,rng),pines.bark,true)
		roots.position=pose.origin
		roots.visibility_range_end=44.
	add_floor(valley,ecology)
	print("BOSQUES_PLANTA1 ",reports," arbustos_y_hierbas=",plant_count)

func build_zone(zone: Dictionary, ecology: Node3D, profiles: Array[Dictionary]) -> void:
	rng.seed = int(zone.seed)
	var before := trees.size()
	var adult_count := 0
	var max_height := 0.
	var center: Vector2 = zone.at
	var radii: Vector2 = zone.radius
	for attempt in range(int(zone.count)*18):
		if trees.size()-before>=int(zone.count): break
		var candidate := center+(unit_disk()*radii*1.08).rotated(float(zone.angle))
		var brush := Plan.zone_cover(candidate,zone)
		if brush<.13 or rng.randf()>brush: continue
		if not ecology.tree_clear(candidate,true): continue
		var kind := rng.randi_range(0,2)
		if rng.randf()<(.16 if zone.wet else .47): kind=3
		var adult := rng.randf()<.90
		var sy := rng.randf_range(1.05,1.44) if kind<3 else rng.randf_range(1.40,1.77)
		var sx := rng.randf_range(.92,1.39)
		if not adult:
			sy*=rng.randf_range(.60,.78)
			sx*=rng.randf_range(.67,.84)
		var shape := Vector3(sx,sy,sx*rng.randf_range(.84,1.14))
		var transform_m := Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(shape),
			Vector3(candidate.x,Land.raw(candidate.x,candidate.y)-.10,candidate.y))
		var stored := {"pose":transform_m,"kind":0 if kind==3 else 3,"radius":.49 if kind==3 else (.46 if kind==1 else .55),
			"altura":float(profiles[kind].height)*sy, "adulto":adult, "bosque":zone.name}
		trees.append(stored)
		ecology.tree_rows.append(stored)
		if kind==3: ecology.add_leaf_source(transform_m,profiles[kind],stored)
		ecology.tree_map[candidate] = 28. if adult else 21.
		if adult: adult_count+=1
		max_height=maxf(max_height,float(stored.altura))
		var cell:=Vector2i(floori(candidate.x/CELL),floori(candidate.y/CELL))
		put(sector_trees,cell,kind,transform_m)
	reports[zone.name]={"arboles":trees.size()-before,"adultos":adult_count,"altura_max":snappedf(max_height,.1)}

func add_floor(valley: Node3D, ecology: Node3D) -> void:
	var meshes: Array[Mesh] = [Assets.meadow(270,false),Assets.meadow(739,true),Ground.fern(),
		Assets.scrub(309,false),Assets.scrub(448,true)]
	var wind = ecology.vegetation.wind
	var mats: Array[ShaderMaterial] = [wind.material(.88),wind.material(.76),wind.material(.51),wind.material(.39),wind.material(.33)]
	for zone: Dictionary in Plan.WOODS:
		var center:Vector2 = zone.at
		var radii:Vector2 = zone.radius
		rng.seed=int(zone.seed)+952
		# Hierba y helechos en colonias; suelo de acículas y huecos entre ellas.
		for j in range(192):
			var patch := center+(unit_disk()*radii).rotated(float(zone.angle))
			if Plan.zone_cover(patch,zone)<.25: continue
			var edge := Plan.zone_cover(patch,zone)<.65
			var radius := rng.randf_range(3.,7.)
			var dry := not bool(zone.wet) or edge
			for i in range(51):
				var point := patch+unit_disk()*radius
				plant(ecology,1 if dry and i%7<3 else 0,point,rng.randf_range(.66,1.42))
			for k in range(7):
				var choice := 3 if k>2 else (4 if k==1 else 2)
				plant(ecology,choice,patch+unit_disk()*radius*.83,rng.randf_range(.67,1.53))
	for pocket: Vector3 in [Vector3(-158,198,13),Vector3(-178,199,12),Vector3(-255,150,15),
			Vector3(-285,168,18),Vector3(-408,115,13),Vector3(-216,-390,11)]:
		var center:=Vector2(pocket.x,pocket.y)
		for i in range(73):
			var point:=center+unit_disk()*pocket.z
			var choice:=2 if i%5<3 else 3
			plant(ecology,choice,point,rng.randf_range(.69,1.44))
	for cell: Vector2i in sector_floor:
		for kind: int in sector_floor[cell]:
			var poses: Array[Transform3D] = sector_floor[cell][kind]
			var node := batch(valley,meshes[kind],poses,mats[kind],0.,[70.,68.,FERN_LIMIT,115.,130.][kind],false)
			node.multimesh.custom_aabb=node.multimesh.get_aabb().grow(.7)
			node.visibility_range_end_margin=7.
			plant_count[kind]+=poses.size()
	sector_floor.clear()

func plant(ecology: Node3D, kind: int, p: Vector2, scale_m: float) -> void:
	if not ecology.vegetation.plantable(p,.69,.76,.35,.74*scale_m): return
	var y := Land.raw(p.x,p.y)-.048
	var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(scale_m,scale_m*rng.randf_range(.67,1.29),scale_m))
	var cell:=Vector2i(floori(p.x/FLOOR_CELL),floori(p.y/FLOOR_CELL))
	put(sector_floor,cell,kind,Transform3D(basis,Vector3(p.x,y,p.y)))

func unit_disk() -> Vector2:
	return Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())

func put(target: Dictionary, cell: Vector2i, kind: int, pose: Transform3D) -> void:
	if not target.has(cell): target[cell] = {}
	if not target[cell].has(kind):
		var entries: Array[Transform3D] = []
		target[cell][kind]=entries
	target[cell][kind].append(pose)

func batch(valley: Node3D, mesh: Mesh, poses: Array[Transform3D], material: Material,
		begin: float, end: float, shadow: bool) -> MultiMeshInstance3D:
	var result: MultiMeshInstance3D = valley.multimesh(mesh,poses,material,shadow,begin,end,self)
	if begin>0. or end>=TREE_CUT:
		result.visibility_range_begin_margin = 6. if begin>0. else 0.
		result.visibility_range_end_margin = 6.
		result.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return result
