extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const Trail := preload("res://landscape/trail_plan.gd")
const Pine := preload("res://landscape/foliage_pine.gd")
const Ground := preload("res://landscape/foliage_ground.gd")
const Wind := preload("res://landscape/foliage_wind.gd")

# X, Z, giro, anchura, altura y forma de copa.
const CLOSE := [
	[-15.,339.,1.97,.90,.86,Pine.Form.VIEJO], [-38.,218.,4.12,.91,1.03,Pine.Form.JOVEN],
	[-105.,182.,5.42,.99,1.07,Pine.Form.VIEJO], [-132.,176.,2.51,.77,.78,Pine.Form.JOVEN], [-151.,133.,.29,.90,.94,Pine.Form.ORIGINAL],
	[-268.,118.,3.64,.80,.91,Pine.Form.VIEJO], [-205.,-368.,5.04,.72,.83,Pine.Form.JOVEN],
]
const DISTANT := [
	[[-62.,229.,2.37,1.02,.90],[-75.,221.,.65,.74,.75],[103.,222.,4.60,.87,.86],[119.,215.,1.50,.65,.71]],
	[[-215.,168.,3.61,.91,.97],[-241.,158.,5.17,.70,.69],[-312.,104.,2.39,.86,.78],[-439.,18.,3.14,.76,.82]],
	[[-239.,-363.,2.90,.84,.76],[-258.,-380.,1.28,.70,.62],[-284.,-399.,3.14,.76,.71],[-172.,-421.,.95,.66,.76]],
]

# Bolsas de suelo con matorral. Los manojos de hierba se abren en torno a cada bolsa.
const PATCHES := [
	[Vector3(-12,335,3.6),Vector3(3,316,3.3),Vector3(-28,320,3.9)],
	[Vector3(-39,220,4.8),Vector3(-47,211,3.6),Vector3(-23,199,3.3),Vector3(-14,173,2.8)],
	[Vector3(-84,175,4.3),Vector3(-105,177,4.1),Vector3(-116,171,3.1),Vector3(-127,174,3.6),Vector3(-139,170,2.9),Vector3(-151,133,3.8)],
	[Vector3(-204,166,4.),Vector3(-254,124,3.5),Vector3(-269,116,4.2),Vector3(-292,99,3.2)],
	[Vector3(-208,-368,4.7),Vector3(-222,-369,3.4),Vector3(-152,-425,3.9)],
]

enum Plant { HIERBA, SECA, HELECHO, MATORRAL, JUNCO }
const SECTOR := 24.
const MARGINS := [1.05,1.05,1.35,1.65,1.30]
const DRAW_DISTANCE := [60.,65.,55.,90.,73.]

var trunks: Array[Transform3D] = []
var stands: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var wind := Wind.new()
var batches: Array[MultiMeshInstance3D] = []
var sectors: Dictionary = {}
var plant_counts := PackedInt32Array([0,0,0,0,0])
var dressed_ravine := false

func install(pines: Pine, valley: Node3D) -> void:
	name="VegetacionDelSendero"
	dressed_ravine = Land.ravine_polished()
	wind.enabled = not OS.get_cmdline_user_args().has("--flora-sin-viento")
	for row in CLOSE:
		var p := Vector2(row[0],row[1])
		if not plantable(p,.51,.47,.12): continue
		var pose := pine_pose(row)
		var form: Pine.Form = row[5]
		var meshes := pines.form_meshes(form)
		trunks.append(pose)
		var tree := Node3D.new()
		tree.name = ["PinoMaduro","PinoViejo","PinoJoven"][form]
		add_child(tree)
		tree.transform=pose
		var close := Node3D.new()
		var mid := Node3D.new()
		tree.add_child(close)
		tree.add_child(mid)
		pines.add_wood(close,meshes.near_wood,true,pose)
		pines.add_wood(mid,meshes.mid_wood,false,pose)
		var near_crown := pines.mesh_part(close,meshes.near_crown,pines.needles)
		var mid_crown := pines.mesh_part(mid,meshes.mid_crown,pines.needles)
		pines.crown_shadow(close,meshes.mid_crown)
		var contact := pines.add_ground_contact(self,pose)
		stands.append({"close":close,"mid":mid,"contact":contact,"center":pose.origin+Vector3.UP*5.,
			"form":form,"near_crown":near_crown,"mid_crown":mid_crown})
	var distant_count := 0
	for stand in DISTANT:
		for form in [Pine.Form.VIEJO,Pine.Form.JOVEN]:
			var poses: Array[Transform3D] = []
			for i in range(stand.size()):
				var row: Array = stand[i]
				if i%2==form-1 and plantable(Vector2(row[0],row[1]),.56,.48,.17):
					poses.append(pine_pose(row))
			distant_count += poses.size()
			add_distant(pines,valley,form,poses)
	add_understory(valley)
	update_lod()
	print("FLOOR1_FLORA pinos_cercanos=",stands.size()," pinos_lejanos=",distant_count)


func add_distant(pines: Pine, valley: Node3D, form: Pine.Form, poses: Array[Transform3D]) -> void:
	var meshes := pines.form_meshes(form)
	valley.multimesh(meshes.mid_crown,poses,pines.needles,false,0.,430.,self)
	for part in meshes.mid_wood:
		var pieces: Array[Transform3D] = []
		var local: Transform3D = part.transform
		local.origin.y -= Pine.WOOD_SINK
		for pose in poses: pieces.append(pose*local)
		valley.multimesh(part.mesh,pieces,part.material,false,0.,430.,self)


func update_lod() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	var eye := to_local(camera.global_position)
	for stand in stands:
		var range_m := eye.distance_to(stand.center)
		var near: bool = range_m<(58. if stand.close.visible else 50.)
		stand.close.visible=near
		stand.mid.visible=not near


func pine_pose(row: Array) -> Transform3D:
	var p := Vector2(row[0],row[1])
	var basis := Basis(Vector3.UP,row[2]).scaled_local(Vector3(row[3],row[4],row[3]))
	return Transform3D(basis,point(p,-.06))


func register_trunks(world) -> void:
	for pose in trunks:
		var p := pose.origin
		world.cols.add_col_h(p.x,p.z,.37*pose.basis.x.length(),4.6*pose.basis.y.length(),Land.ground(p.x,p.z))


func add_understory(valley: Node3D) -> void:
	var plan := plan_understory(valley)
	var meshes: Array[Mesh] = [Ground.grass(),Ground.grass(true),Ground.fern(),Ground.shrub(),Ground.reeds()]
	var mats: Array[ShaderMaterial] = [wind.material(.98),wind.material(.81),wind.material(.63),wind.material(.36),wind.material(.76)]
	for cell: Vector2i in plan:
		for kind: int in plan[cell]:
			var poses: Array[Transform3D] = plan[cell][kind]
			var batch: MultiMeshInstance3D = valley.multimesh(meshes[kind],poses,mats[kind],false,0.,DRAW_DISTANCE[kind],self)
			batch.name = "%s_%d_%d" % [Plant.keys()[kind],cell.x,cell.y]
			# Se amplían los límites para que las puntas dobladas sigan dentro de su sector.
			var mesh_bounds := meshes[kind].get_aabb()
			var bounds := poses[0]*mesh_bounds
			for i in range(1,poses.size()):
				bounds = bounds.merge(poses[i]*mesh_bounds)
			bounds.position -= batch.position
			batch.multimesh.custom_aabb = bounds.grow(1.65)
			batch.visibility_range_end_margin = 8.
			batch.set_meta("planta",kind)
			batches.append(batch)
			plant_counts[kind] += poses.size()
	wind.advance(0.,Vector3.ZERO,false)
	print("FLOOR1_FLORA hierba_seca_helecho_matorral_junco=",plant_counts," sectores_por_tipo=",batches.size())


func plan_understory(valley: Node3D) -> Dictionary:
	rng.seed=693361
	for patch_group in PATCHES:
		for patch in patch_group:
			var center := Vector2(patch.x,patch.y)
			for j in range(6):
				var kind := Plant.MATORRAL if j<2 else Plant.HELECHO
				sow(kind,disk(center,patch.z),rng.randf_range(.75,1.30))
			for j in range(6):
				var clump := disk(center,patch.z)
				for k in range(12):
					sow(Plant.HIERBA,disk(clump,1.55),rng.randf_range(.62,1.37))
	sow_shoulders()
	sow_banks(valley)
	for i in range(1800):
		var pt := Vector2(rng.randf_range(89,188),rng.randf_range(446,565))
		if pt.distance_to(Vector2(142.,528.))<12.: continue
		var kind := Plant.SECA if sin(pt.x*.15+pt.y*.19)>.44 else Plant.HIERBA
		sow(kind,pt,rng.randf_range(.77,1.48))

	var plan := sectors
	sectors = {}
	return plan


func sow_shoulders() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	for lane in ["hub","west","west_link","upper","loop"]:
		var rows: Array = plan.lanes[lane]
		var spacing := 8. if lane=="hub" or lane=="west" else 13.
		var carry := spacing*.5
		for i in range(1,rows.size()):
			var start := Vector2(rows[i-1][0],rows[i-1][1])
			var end := Vector2(rows[i][0],rows[i][1])
			var length := start.distance_to(end)
			var normal := (end-start).orthogonal().normalized()
			while carry<length:
				sow_edge(start.lerp(end,carry/length),normal)
				carry += spacing
			carry -= length
	if dressed_ravine:
		for i in range(Ravine.ROUTE.size()-1):
			var start: Vector2 = Ravine.ROUTE[i]
			var end: Vector2 = Ravine.ROUTE[i+1]
			var n := ceili(start.distance_to(end)/12.)
			for j in range(n):
				sow_edge(start.lerp(end,float(j)/n),(end-start).orthogonal().normalized())


func sow_edge(p: Vector2, normal: Vector2) -> void:
	for sign_m: float in [-1.,1.]:
		var side := normal*sign_m
		var center := p+side*4.2
		for m in range(10):
			if Land.raw(center.x,center.y,1)<.012: break
			center += side
		center += side*rng.randf_range(.4,2.5)
		var stone := Land.raw(center.x,center.y,3)
		var dry := stone>.41 or sin(center.x*.066+cos(center.y*.12)*1.8)>.6
		for j in range(22):
			sow(Plant.SECA if dry else Plant.HIERBA,disk(center,3.4),rng.randf_range(.64,1.31))
		if not dry and rng.randf()<.56:
			var kind := Plant.HELECHO if rng.randf()<.65 else Plant.MATORRAL
			sow(kind,disk(center,1.6),rng.randf_range(.72,1.23))


func sow_banks(valley: Node3D) -> void:
	for x in range(-76,111,4):
		for side in [-1.,1.]:
			if sin(x*.16+side)<-.44: continue
			for j in range(28):
				var px := x+rng.randf_range(-2.3,2.3)
				var pt := Vector2(px,valley.river_z(px)+side*rng.randf_range(10.,27.))
				var wet := Land.raw(pt.x,pt.y)-Land.WATER_LEVEL
				if wet>.25 and wet<1.6:
					sow(Plant.JUNCO,pt,rng.randf_range(.64,1.10))


func sow(kind: Plant, p: Vector2, sc: float) -> void:
	var margin: float = MARGINS[kind]*sc
	var wet := kind==Plant.JUNCO
	var dry := kind==Plant.SECA
	if not plantable(p,.57 if wet else .59,.77 if dry else .52,.88 if wet else (.34 if dry else .16),margin,wet): return
	for pose in trunks:
		if Vector2(pose.origin.x,pose.origin.z).distance_squared_to(p)<.63: return
	var cell := Vector2i(floori(p.x/SECTOR),floori(p.y/SECTOR))
	if not sectors.has(cell): sectors[cell] = {}
	if not sectors[cell].has(kind):
		var poses: Array[Transform3D] = []
		sectors[cell][kind] = poses
	sectors[cell][kind].append(ground_pose(p,sc))


func disk(center: Vector2, radius: float) -> Vector2:
	return center+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*radius


func ground_pose(p: Vector2, scale_m: float) -> Transform3D:
	var shape := Vector3(scale_m,scale_m*rng.randf_range(.77,1.19),scale_m)
	return Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(shape),point(p,-.045))


func point(p: Vector2, lift: float) -> Vector3:
	return Vector3(p.x,Land.raw(p.x,p.y)+lift,p.y)


func plantable(p: Vector2, max_grade: float, rock: float, shingle: float, margin: float = 1.4, wet: bool = false) -> bool:
	if preload("res://landscape/loma_layout.gd").clear_site(p.x,p.y,margin): return false
	if Land.raw(p.x,p.y)<Land.WATER_LEVEL+(.25 if wet else .8) or Land.raw(p.x,p.y,2)>shingle: return false
	if absf(p.x-Land.START.x)<7.5+margin and p.y>251.-margin and p.y<343.+margin: return false
	if p.distance_to(Trail.PACK)<32.+margin or p.distance_to(Vector2(-34.,-324.))<17.+margin: return false
	if Land.raw(p.x,p.y,3)>rock or Land.raw(p.x,p.y,1)>.016: return false
	for outward in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var edge: Vector2 = p+outward*margin
		if Land.raw(edge.x,edge.y,1)>.04: return false
	if dressed_ravine and p.x>-170. and p.x<-38. and p.y>-417. and p.y<-280. and Ravine.distance_to_tread(p)<3.1+margin: return false
	for channel in Trail.CASCADE_LINE:
		if p.distance_to(channel)<7.+margin: return false
	var dx := Land.raw(p.x+1.,p.y)-Land.raw(p.x-1.,p.y)
	var dz := Land.raw(p.x,p.y+1.)-Land.raw(p.x,p.y-1.)
	return Vector2(dx,dz).length()*.5<=max_grade
