extends SceneTree

const Shelter := preload("res://landscape/valley_trail_shelter.gd")
const Land := preload("res://landscape/valley_data.gd")
const Trail := preload("res://landscape/valley_coast_trail.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	game.finish_world(true)
	game.set_process(false)
	var valley: Node3D = game.valley_renderer
	_check(valley != null, "escena principal cargada con --valle")
	if valley == null:
		quit(1)
		return
	var linked := valley.has_node(NodePath(Shelter.ROOT_NAME))
	var shelter := Shelter.install(valley)
	var world = game.world
	var boxes: int = world.cols.boxes.size()
	var surfaces: int = world.cols.surfs.size()
	var before := _post_colliders(world)
	Shelter.register(shelter, world)
	Shelter.register(shelter, world)
	var colliders := _post_colliders(world)
	var positions: Dictionary = shelter.get_meta("positions")
	var budget: Dictionary = shelter.get_meta("shape_budget")
	var active := Trail.enabled() and not OS.get_cmdline_user_args().has("--mirador-umbria-base")
	_check(Shelter.enabled() == active and shelter.get_meta("active") == active, "control A/B del refugio y del sendero")
	_check(world.cols.boxes.size() == boxes and world.cols.surfs.size() == surfaces, "sin cajas ni suelos artificiales")
	_check(not game.saves_enabled and not FileAccess.file_exists(SaveGame.PATH), "ejecución sin partidas guardadas")
	if not active:
		_check(shelter.get_child_count() == 0 and colliders.is_empty() and budget.triangles == 0, "base sin mallas ni colisiones")
		_check(positions.is_empty() != Trail.enabled(), "referencias de cámara conservadas cuando el sendero está activo")
		print("UMBRIA_BASE enlace=", linked, " posiciones=", positions, " presupuesto=", budget)
		quit(1 if failures > 0 else 0)
		return
	if positions.is_empty() or shelter.get_node_or_null("MaderaYCaliza")==null:
		_check(false, "un solo refugio con malla combinada")
		quit(1)
		return

	var visual := shelter.get_child(0) as MeshInstance3D
	var mesh := visual.mesh as ArrayMesh
	var bounds: AABB = shelter.get_meta("bounds")
	var contact: Dictionary = shelter.get_meta("contact")
	var anchors: Array = shelter.get_meta("anchors")
	var points: PackedVector2Array = shelter.get_meta("points")
	var datum := Shelter.install(valley)
	_check(datum == shelter and shelter.name == Shelter.ROOT_NAME, "una sola instalación con nombre estable")
	_check(Rect2(650., 409., 50., 44.).has_point(positions.center) and bounds == mesh.get_aabb()
		and bounds.size.x > 3.25 and bounds.size.x < 3.5 and bounds.size.z > 2.26 and bounds.size.z < 2.43
		and bounds.size.y > 2.8 and bounds.size.y < 3.16, "emplazamiento y escala real del cobijo")
	_check(anchors.size() == 4 and points.size() == 4 and contact.grade_delta < .6 and contact.approach_grade < .28
		and contact.dry_min > 1.1 and contact.stone_sink_min > .04 and contact.stone_sink_max < .071
		and contact.walk_headroom > 1.84 and contact.bench_seat > .4 and contact.bench_seat < .48,
		"cuatro apoyos en banco seco, piedras enterradas y altura libre")
	_check(budget.surfaces == 2 and mesh.get_surface_count() == 2 and budget.triangles <= Shelter.MAX_TRIANGLES
		and budget.posts == 4 and mesh.surface_get_material(0) is ShaderMaterial
		and mesh.surface_get_material(1) is StandardMaterial3D, "presupuesto de triángulos y dos materiales")
	var arrays := _check_mesh(mesh, shelter)
	_check(arrays.valid and budget.triangles == arrays.triangles and arrays.path_gap >= 3.
		and contact.path_gap >= 3., "malla finita con UV, silueta y margen real desde el borde del sendero")
	_check(colliders.size() == 4 and (not linked or before.size() == 4),
		"cuatro colisiones de poste registradas una sola vez")
	_check(_check_colliders(world, shelter, anchors, colliders), "bases, cimas y radios nativos de los postes")
	_check(_obstacle_clearance(world, positions.center) >= 4.9, "separación de los troncos nativos y otros sólidos")

	var perch:Dictionary=shelter.get_meta("eagle",{})
	var eagle:=shelter.get_node_or_null("PerchaDeLaUmbria/AguilaRealPosada") as Node3D
	var top:=-INF
	var feet:=INF
	var eagle_meshes:=0
	var visibility_ok:=true
	if eagle!=null:
		for m:MeshInstance3D in eagle.find_children("*","MeshInstance3D",true,false):
			var bb:=m.global_transform*m.get_aabb()
			feet=minf(feet,bb.position.y)
			top=maxf(top,bb.end.y)
			eagle_meshes+=1
			visibility_ok=visibility_ok and m.visibility_range_end==Shelter.Eagle.RANGE
	var eagle_cols:=0
	for cell:Array in world.cols.grid.values():
		for col:Dictionary in cell:
			if col.t == Shelter.Eagle.TAG: eagle_cols+=1
	var toe_gap:=feet-float(perch.get("cap_y",0.))
	_check(eagle_meshes>0 and absf(toe_gap)<.005 and visibility_ok and float(perch.get("path_gap",0.))>3.25 and eagle_cols==1,
		"águila real posada firme, fuera del sendero, con un sólido y distancia acotada")
	print("UMBRIA_EAGLE ",perch," toe_gap_m=",toe_gap," top_y=",top," mesh=",eagle_meshes," solids=",eagle_cols)

	# Segunda construcción aislada con las mismas referencias de flora y el mismo datum.
	valley.remove_child(shelter)
	var repeated := Shelter.install(valley)
	var again := (repeated.get_child(0) as MeshInstance3D).mesh as ArrayMesh
	var repeat_arrays := _check_mesh(again, repeated)
	_check(repeated.get_meta("positions") == positions and repeated.get_meta("anchors") == anchors
		and repeated.get_meta("bounds") == bounds and repeat_arrays.fingerprint == arrays.fingerprint,
		"emplazamiento y geometría deterministas en una segunda instalación")
	shelter.free()
	print("UMBRIA_TEST enlace=", linked, " posiciones=", positions, " apoyos=", points,
		" límites_locales=", bounds, " contacto=", contact, " borde_malla=", arrays.path_gap,
		" sólidos_cercanos_m=", _obstacle_clearance(world, positions.center), " presupuesto=", budget,
		" huella=", arrays.fingerprint)
	quit(1 if failures > 0 else 0)

func _check_mesh(mesh: ArrayMesh, shelter: Node3D) -> Dictionary:
	var triangles := 0
	var path_gap := INF
	var valid := true
	var hashes := PackedInt64Array()
	var line := Trail.centerline()
	for surface in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		triangles += int(indices.size() / 3.)
		hashes.append(hash(data))
		valid = valid and normals.size() == vertices.size() and uv.size() == vertices.size()
		for i in vertices.size():
			var vertex := vertices[i]
			var point := shelter.transform * vertex
			var p := Vector2(point.x, point.z)
			var profile := Trail.profile(p)
			if is_inf(profile.x):
				var nearest := Shelter.Signs.nearest(p, line)
				profile = Trail.profile(nearest.at)
				profile.x = nearest.distance
			path_gap = minf(path_gap, profile.x - profile.z)
			valid = valid and vertex.is_finite() and uv[i].is_finite() and absf(normals[i].length() - 1.) < .003
	return {"valid": valid, "triangles": triangles, "path_gap": path_gap, "fingerprint": hashes}

func _post_colliders(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cell: Array in world.cols.grid.values():
		for col: Dictionary in cell:
			if col.t == Shelter.POST_TAG:
				result.append(col)
	return result

func _check_colliders(world, shelter: Node3D, anchors: Array, colliders: Array[Dictionary]) -> bool:
	for col in colliders:
		var anchor: Dictionary = anchors[col.i]
		var point: Vector2 = anchor.point
		var head: Vector3 = shelter.global_transform * anchor.head
		var base := Land.ground(point.x, point.y)
		if Vector2(col.x, col.z).distance_to(point) > .001 or absf(col.g - base) > .001:
			return false
		if absf(col.y1 - head.y) > .001 or col.r < .10 or col.r > .13:
			return false
		var blocked: Vector2 = world.cols.push_out_xz(point.x + .06, point.y, .18, base)
		if blocked.distance_to(point) < .26:
			return false
	for point: Vector2 in [Vector2.ZERO, Vector2(0., 1.03)]:
		var p := shelter.global_transform * Vector3(point.x, 0., point.y)
		var flat := Vector2(p.x, p.z)
		if world.cols.push_out_xz(p.x, p.z, .28, Land.ground(p.x, p.z)).distance_to(flat) > .001:
			return false
	return true

func _obstacle_clearance(world, center: Vector2) -> float:
	var distance := INF
	for col: Dictionary in world.cols.near_cols(center.x, center.y):
		if col.t != Shelter.POST_TAG and col.t != Shelter.Eagle.TAG and not col.off:
			distance = minf(distance, center.distance_to(Vector2(col.x, col.z)) - col.r)
	return distance

func _check(ok: bool, label: String) -> void:
	print("UMBRIA_QA ", "OK " if ok else "FALLO ", label)
	if not ok:
		failures += 1
