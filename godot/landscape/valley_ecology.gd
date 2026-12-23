extends Node3D
## Grupos de vegetación diseñados para dar profundidad a las vistas, con celdas que se recortan individualmente.
const Land := preload("res://landscape/valley_data.gd")
const Assets := preload("res://landscape/ecology_assets.gd")
const Flora := preload("res://landscape/foliage_placement.gd")
const Pine := preload("res://landscape/foliage_pine.gd")
const Plant := preload("res://landscape/foliage_ground.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const ExtraGroves := preload("res://landscape/valley_extra_groves.gd")
const CoreFill := preload("res://landscape/valley_core_vegetation.gd")

# Punto, radio de copa de la arboleda, cantidad de árboles, proporción de encinas.
const GROVES := [
	[Vector2(53,344),25.,13,.46], [Vector2(-39,345),26.,15,.54], [Vector2(115,354),44.,20,.30],
	[Vector2(-73,239),32.,19,.39], [Vector2(-154,292),42.,21,.64], [Vector2(110,235),27.,13,.62],
	[Vector2(-140,212),38.,19,.32], [Vector2(-57,134),34.,19,.18], [Vector2(-122,114),27.,14,.32],
	[Vector2(-197,207),38.,22,.49], [Vector2(-242,161),34.,18,.20], [Vector2(-272,91),39.,17,.20],
	[Vector2(-331,128),35.,18,.31], [Vector2(-425,116),49.,24,.18], [Vector2(-477,-25),43.,19,.16],
	[Vector2(-405,-145),43.,19,.15], [Vector2(-478,-234),46.,17,.12], [Vector2(-295,-340),47.,21,.13],
	[Vector2(-203,-352),29.,16,.18], [Vector2(-111,-276),29.,15,.13], [Vector2(8,-296),28.,13,.21],
	[Vector2(-72,-447),35.,17,.08], [Vector2(-167,-475),37.,17,.08], [Vector2(114,-374),46.,19,.17],
	[Vector2(281,-60),43.,17,.35], [Vector2(228,54),56.,19,.49], [Vector2(341,306),52.,21,.50],
	[Vector2(206,473),44.,17,.30], [Vector2(66,486),49.,18,.38], [Vector2(452,352),55.,18,.48],
	# Fondo del vado y de la ribera: bosques escalonados, no árboles equidistantes.
	[Vector2(-20,110),41.,22,.29], [Vector2(83,142),48.,18,.43], [Vector2(43,54),52.,21,.25],
	[Vector2(-85,34),47.,23,.22], [Vector2(-143,-55),54.,22,.21], [Vector2(3,-54),51.,19,.23],
	[Vector2(114,-111),61.,22,.23], [Vector2(-40,-176),53.,24,.22], [Vector2(-190,-172),49.,18,.13],
	[Vector2(-128,-426),18.,9,.14], [Vector2(-167,-398),27.,13,.18],
]
const MEADOWS := [
	Vector3(-23,330,21),Vector3(45,322,22),Vector3(63,353,22),Vector3(-49,352,28),
	Vector3(-90,233,27),Vector3(75,230,24),Vector3(-122,177,22),Vector3(-105,145,22),
	Vector3(-138,201,23),Vector3(-187,151,27),Vector3(-218,176,26),Vector3(-258,118,27),
	Vector3(-334,111,26),Vector3(-380,121,26),Vector3(-428,40,26),Vector3(-487,-21,31),
	Vector3(-391,-139,38),Vector3(-455,-215,37),Vector3(-280,-340,33),Vector3(-194,-348,31),
	Vector3(-126,-305,21),Vector3(-76,-307,17),Vector3(-113,-396,24),Vector3(-151,-429,23),
	Vector3(248,11,36),Vector3(321,366,33),Vector3(209,475,29),Vector3(69,458,28),
]
const FOREST_LIMIT := 112.
const VETERANS := [
	[Vector2(45,348),false,1.75,1.82], [Vector2(-39,328),true,1.78,1.48],
	[Vector2(-144,199),false,1.63,1.87], [Vector2(-103,179),true,1.61,1.18],
	[Vector2(-208,181),true,1.89,1.45], [Vector2(-261,135),false,1.37,1.75],
	[Vector2(-338,136),true,1.53,1.53], [Vector2(-444,103),false,1.57,1.96],
	[Vector2(-187,-389),false,1.48,1.89], [Vector2(-73,-305),true,1.48,1.43],
	[Vector2(198,466),true,1.69,1.51], [Vector2(273,52),false,1.52,1.91],
]
const SECTOR := 36.
const OAKS := 3
const ForestPlan := preload("res://landscape/forest_plan.gd")
var core: Node3D
const LeafFall := preload("res://landscape/valley_leaf_fall.gd")

var tree_rows: Array[Dictionary] = []
var trees_by_type := PackedInt32Array([0,0,0,0,0])
var foliage_count := PackedInt32Array([0,0,0,0,0])
var core_fill: Dictionary = {}
var crafted_shrubs: Dictionary = {}
var collision_count := 0
var landmark_count := 0
var vegetation: Flora
var rng := RandomNumberGenerator.new()
var tree_map: Dictionary = {}
var ground_sectors: Dictionary = {}
var leaf_sites: Array[Dictionary] = []
var leaf_sources: Array[Dictionary] = []
var leaf_fall: LeafFall

func install(pines: Pine, valley: Node3D, flora: Flora) -> void:
	var crown_shadows := not OS.get_cmdline_user_args().has("--sombra-copas-base")
	name = "LaderasVivas"
	vegetation = flora
	rng.seed = 614735
	var oak_mat := StandardMaterial3D.new()
	oak_mat.vertex_color_use_as_albedo = true
	oak_mat.vertex_color_is_srgb = true
	oak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	oak_mat.roughness = .89
	oak_mat.set_meta("wx_sway", true) # se mece con el temporal (weather_materials.gd)
	var oak_models := [Assets.oak(771,1.22,.96),Assets.oak(880,.78,1.11),Assets.oak(909,1.03,.79)]
	var pine_points: Array = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/assets/pine-crown-anchored.json"))
	var far := pines.crown(pine_points,true,2)
	var far_pines := [pines.shaped_mesh(far,Transform3D.IDENTITY,Pine.Form.VIEJO),
		pines.shaped_mesh(far,Transform3D.IDENTITY,Pine.Form.JOVEN)]
	build_veterans(pines,valley,oak_mat)
	if ForestPlan.enabled():
		core=preload("res://landscape/forest_core.gd").new()
		add_child(core)
		core.install(pines,valley,self,oak_mat)
	rng.seed = 614735
	var groves: Array = GROVES.duplicate()
	if ExtraGroves.enabled(): groves.append_array(ExtraGroves.groves(GROVES))
	for grove_idx in range(groves.size()):
		var grove: Array = groves[grove_idx]
		var batches := {}
		var before := tree_rows.size()
		for j in range(int(grove[2])*9):
			if tree_rows.size()-before>=int(grove[2]): break
			var p := disk(grove[0],grove[1])
			if core!=null and ForestPlan.cover(p)>.66: continue
			if not tree_clear(p): continue
			var kind := rng.randi_range(0,2) if rng.randf()<float(grove[3]) else rng.randi_range(3,4)
			var sc := rng.randf_range(.73,1.39)
			# Variedad sin tocar `rng` (no mueve el resto del bosque): árboles ancianos, más altos, y una ligera inclinación.
			var vh := float(absi(hash(Vector2(p.x*3.1+11.,p.y*1.7-5.)))%1000)/1000.
			var vl := float(absi(hash(Vector2(p.y*2.3+3.,p.x*5.9+2.)))%1000)/1000.
			if vh>.93 and kind<OAKS: sc*=1.28
			var ysc := sc*rng.randf_range(.78,1.22)
			var xsc := sc*rng.randf_range(.86,1.25)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(xsc,ysc,xsc*rng.randf_range(.85,1.11)))
			basis=Basis(Vector3(cos(vl*TAU),0.,sin(vl*TAU)),(vh-.5)*.13)*basis # inclinación de hasta ~4°
			var pose := Transform3D(basis,Vector3(p.x,Land.raw(p.x,p.y)-.08,p.y))
			if not batches.has(kind):
				var rows: Array[Transform3D] = []
				batches[kind] = rows
			batches[kind].append(pose)
			tree_map[p] = 43.
			tree_rows.append({"pose":pose,"kind":kind})
			trees_by_type[kind] += 1
			if kind<OAKS: add_leaf_source(pose,oak_models[kind],tree_rows[-1])
			if kind<OAKS and (grove_idx<10 or grove_idx%4==0) and leaf_sites.size()<52:
				leaf_sites.append(tree_rows[-1])
		for kind: int in batches:
			var poses: Array[Transform3D] = batches[kind]
			if kind<OAKS:
				var spec: Dictionary = oak_models[kind]
				layer(valley,spec.canopy,poses,oak_mat,false,0.,FOREST_LIMIT)
				layer(valley,spec.far,poses,oak_mat,false,FOREST_LIMIT,580.)
				layer(valley,spec.wood,poses,pines.bark,true,0.,530.)
				if crown_shadows: shadow_layer(valley,spec.far,poses,oak_mat)
			else:
				var form: Pine.Form = Pine.Form.VIEJO if kind==3 else Pine.Form.JOVEN
				var spec := pines.form_meshes(form)
				layer(valley,spec.mid_crown,poses,pines.needles,false,0.,FOREST_LIMIT)
				layer(valley,far_pines[kind-3],poses,pines.needles,false,FOREST_LIMIT,640.)
				if crown_shadows: shadow_layer(valley,far_pines[kind-3],poses,pines.needles)
				for part in spec.mid_wood:
					var local: Transform3D = part.transform
					local.origin.y-=Pine.WOOD_SINK
					var pieces: Array[Transform3D] = []
					for pose in poses: pieces.append(pose*local)
					layer(valley,part.mesh,pieces,part.material,false,0.,640. if part.trunk else 150.,false)
	add_meadows(valley)
	crafted_shrubs=preload("res://landscape/valley_crafted_shrubs.gd").install(self,valley)
	build_leaves(oak_mat)
	print("VALLE_ECOLOGIA arboles=",trees_by_type," flora=",foliage_count," veteranos=",landmark_count," mantillo=",leaf_sites.size()," sectores=",get_child_count())

func build_veterans(pines: Pine, valley: Node3D, oak_mat: Material) -> void:
	var ancient := Assets.oak(13601,1.37,1.05,true)
	var seen_sites := 0
	for spec in VETERANS:
		var p: Vector2 = spec[0]
		var accepted := false
		for i in range(18):
			if tree_clear(p):
				accepted = true
				break
			p = disk(spec[0],13.)
		if not accepted: continue
		var is_oak: bool = spec[1]
		var x_scale: float = spec[2]
		var y_scale: float = spec[3]
		var xz_ratio := .82 if seen_sites%2==0 else 1.09
		var pose := Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(x_scale,y_scale,x_scale*xz_ratio)),
			Vector3(p.x,Land.raw(p.x,p.y)-.07,p.y))
		var landmark := Node3D.new()
		landmark.name = "EncinaBifurcada" if is_oak else "PinoDominante"
		add_child(landmark)
		landmark.transform = pose
		var kind := 0 if is_oak else 3+seen_sites%2
		if is_oak:
			pines.mesh_part(landmark,ancient.wood,pines.bark,true)
			var crown := pines.mesh_part(landmark,ancient.canopy,oak_mat)
			crown.visibility_range_end = 122.
			crown.visibility_range_end_margin = 8.
			var distant := pines.mesh_part(landmark,ancient.far,oak_mat)
			distant.visibility_range_begin = 122.
			distant.visibility_range_begin_margin = 8.
			distant.visibility_range_end = 630.
			var root := pines.mesh_part(self,Assets.oak_roots(pose,rng),pines.bark,true)
			root.position = pose.origin
			root.visibility_range_end = 63.
		else:
			var form: Pine.Form = Pine.Form.VIEJO if kind==3 else Pine.Form.JOVEN
			var meshes := pines.form_meshes(form)
			pines.add_wood(landmark,meshes.mid_wood,true,pose)
			var full := pines.mesh_part(landmark,meshes.near_crown,pines.needles)
			full.visibility_range_end = 52.
			full.visibility_range_end_margin = 6.
			var distance := pines.mesh_part(landmark,meshes.mid_crown,pines.needles)
			distance.visibility_range_begin = 52.
			distance.visibility_range_begin_margin = 6.
			distance.visibility_range_end = 620.
			pines.crown_shadow(landmark,meshes.mid_crown)
			pines.add_ground_contact(self,pose)
		tree_map[p] = 121.
		tree_rows.append({"pose":pose,"kind":kind,"radius":.53 if is_oak else .36,"veterano":true})
		trees_by_type[kind]+=1
		landmark_count+=1
		seen_sites+=1
		if is_oak:
			leaf_sites.append(tree_rows[-1])
			add_leaf_source(pose,ancient,tree_rows[-1])

func layer(valley: Node3D, mesh: Mesh, poses: Array[Transform3D], material: Material, shadows: bool,
		begin: float, end: float, soft: bool = true) -> MultiMeshInstance3D:
	var batch: MultiMeshInstance3D = valley.multimesh(mesh,poses,material,shadows,begin,end,self)
	if soft:
		batch.visibility_range_begin_margin = 11. if begin>0. else 0.
		batch.visibility_range_end_margin = 11.
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return batch

## Sombra de copa: la copa lejana (ligera y con LOD) proyecta solo sombra hasta 96 m, como en forest_core.gd.
## Antes las arboledas sueltas solo daban sombra del tronco. `--sombra-copas-base` lo desactiva.
func shadow_layer(valley: Node3D, mesh: Mesh, poses: Array[Transform3D], material: Material) -> void:
	var batch: MultiMeshInstance3D = valley.multimesh(mesh,poses,material,true,0.,96.,self)
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func tree_clear(p: Vector2,tight: bool = false) -> bool:
	if not vegetation.plantable(p,.69,.78,.26,2.1): return false
	for q: Vector2 in tree_map:
		if q.distance_squared_to(p)<maxf(24. if tight else 43.,float(tree_map[q])): return false
	for item: Array in Flora.CLOSE:
		if p.distance_squared_to(Vector2(item[0],item[1]))<63.: return false
	for stand in Flora.DISTANT:
		for item: Array in stand:
			if p.distance_squared_to(Vector2(item[0],item[1]))<45.: return false
	return true

func register_trunks(world) -> int:
	for row in tree_rows:
		var pose: Transform3D = row.pose
		var p := pose.origin
		var is_pine: bool = int(row.kind)>=OAKS
		var width := float(row.get("radius",.36 if is_pine else .43))
		world.cols.add_col_h(p.x,p.z,width*pose.basis.x.length(),3.4*pose.basis.y.length(),Land.ground(p.x,p.z),&"arbol_laderas")
		collision_count+=1
	return collision_count

func disk(center: Vector2, width: float) -> Vector2:
	return center+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*width

func add_meadows(valley: Node3D) -> void:
	var meshes: Array[Mesh] = [Assets.meadow(270,false),Assets.meadow(620,true),Assets.scrub(800,false),
		Assets.scrub(950,true),Plant.reeds()]
	var materials: Array[ShaderMaterial] = [vegetation.wind.material(.87),vegetation.wind.material(.76),
		vegetation.wind.material(.43),vegetation.wind.material(.35),vegetation.wind.material(.58)]
	for patch: Vector3 in MEADOWS:
		var center := Vector2(patch.x,patch.y)
		for j in range(27):
			var pocket := disk(center,patch.z)
			var width := rng.randf_range(3.,7.4)
			var dry := j%5==1 or Land.raw(pocket.x,pocket.y,3)>.32
			for i in range(31):
				var p := disk(pocket,width)
				sow(1 if dry else 0,p,rng.randf_range(.70,1.56))
			if j%3!=2:
				for k in range(3):
					sow(2 if k>0 else 3,disk(pocket,width*.57),rng.randf_range(.68,1.68))
	for i in range(80):
		var x := lerpf(-240.,222.,float(i)/79.)
		for side in [-1.,1.]:
			if i%6>3: continue
			var base := Vector2(x,valley.river_z(x)+side*rng.randf_range(9.,19.))
			for j in range(8):
				sow(4,disk(base,2.9),rng.randf_range(.80,1.51))
	if CoreFill.enabled():
		core_fill=CoreFill.add(self)
		print("VALLE_ORLAS ",core_fill.counts," parcelas=",core_fill.zones,
			" sectores=",core_fill.sectors," nuevos=",core_fill.new_sectors," techo=",CoreFill.CAP)
	for sector: Vector2i in ground_sectors:
		for kind: int in ground_sectors[sector]:
			var poses: Array[Transform3D] = ground_sectors[sector][kind]
			var batch := layer(valley,meshes[kind],poses,materials[kind],false,0.,[86.,86.,120.,145.,100.][kind],false)
			var bounds := batch.multimesh.get_aabb().grow(.7)
			batch.multimesh.custom_aabb = bounds
			batch.visibility_range_end_margin = 7.
			batch.set_meta("planta_ladera",kind)
			foliage_count[kind] += poses.size()
	ground_sectors.clear()

func sow(kind: int, p: Vector2, size_m: float, orient: RandomNumberGenerator = null) -> bool:
	var wet := kind==4
	if not vegetation.plantable(p,.72,.69,.90 if wet else .34,.66*size_m,wet): return false
	if wet and Land.raw(p.x,p.y)>Land.WATER_LEVEL+1.6: return false
	var y := Land.raw(p.x,p.y)-.050
	var local_rng := rng if orient == null else orient
	var basis := Basis(Vector3.UP,local_rng.randf()*TAU).scaled_local(Vector3(size_m,size_m*local_rng.randf_range(.81,1.29),size_m))
	var key := Vector2i(floori(p.x/SECTOR),floori(p.y/SECTOR))
	if not ground_sectors.has(key): ground_sectors[key] = {}
	if not ground_sectors[key].has(kind):
		var rows: Array[Transform3D] = []
		ground_sectors[key][kind] = rows
	ground_sectors[key][kind].append(Transform3D(basis,Vector3(p.x,y,p.y)))
	return true


func add_leaf_source(pose: Transform3D, model: Dictionary, tree: Dictionary) -> void:
	leaf_sources.append({"pose":pose,"points":model.fall_leaves,"axes":model.fall_axes,"tree":tree})

func build_leaves(material: Material) -> void:
	for row in leaf_sites:
		var pose: Transform3D = row.pose
		var mesh := Assets.leaf_carpet(pose,rng)
		if mesh==null: continue
		var patch := MeshInstance3D.new()
		patch.mesh = mesh
		patch.position = pose.origin
		patch.material_override = material
		patch.visibility_range_end = 31.
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(patch)
	if OS.get_cmdline_user_args().has("--hojas-caida-base"): return
	leaf_fall = LeafFall.new()
	add_child(leaf_fall)
	leaf_fall.install(leaf_sources,vegetation.wind,material)
