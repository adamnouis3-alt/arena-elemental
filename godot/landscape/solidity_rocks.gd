extends RefCounted

const SCREE_SHADER := preload("res://landscape/scree_stone.gdshader")
const SHORE_SHADER := preload("res://landscape/trail_stone.gdshader")
const Land := preload("res://landscape/valley_data.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const Trail := preload("res://landscape/trail_plan.gd")
const MAX_GRADE := .86
const PROBES := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
	Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1), Vector2(1,1)]

static func install(world, valley: Node3D) -> Dictionary:
	var counts := {"pedrera":0, "orilla":0}
	var scree := valley.get_node_or_null("PasoDelPinar/Pedreras")
	if scree != null:
		var footprints: PackedVector3Array = scree.rock_footprints
		for child in scree.get_children():
			var batch := child as MeshInstance3D
			if batch == null or batch.mesh == null: continue
			var mat := batch.material_override as ShaderMaterial
			# Los bloques y los afloramientos comparten material, con la grava en lotes de corto alcance.
			if mat == null or mat.shader != SCREE_SHADER or batch.visibility_range_end < 100.: continue
			var faces: PackedVector3Array = batch.mesh.get_faces()
			var piece := PackedVector3Array()
			var seen := {}
			# El lote emite las caras de cada roca seguidas, compartiendo vértices entre anillos.
			for i in range(0,faces.size(),3):
				var a := faces[i]
				var b := faces[i+1]
				var c := faces[i+2]
				if not piece.is_empty() and not (seen.has(a) or seen.has(b) or seen.has(c)):
					counts.pedrera += int(_install_piece(world, piece, footprints))
					piece.clear()
					seen.clear()
				for v in [a,b,c]:
					seen[v] = true
					piece.append(batch.to_global(v))
			counts.pedrera += int(_install_piece(world, piece, footprints))
	var pool := valley.get_node_or_null("PasoDelPinar/PozaDelBarranco")
	var shore := pool.get_node_or_null("OrillasDelBarranco") if pool != null else null
	if shore != null:
		for child in shore.get_children():
			var node := child as MeshInstance3D
			if node == null or node.mesh == null: continue
			# El material de las rocas se distingue del material de los juncos.
			var mat := node.material_override as ShaderMaterial
			if mat == null or mat.shader != SHORE_SHADER: continue
			var faces: PackedVector3Array = node.mesh.get_faces()
			for i in range(faces.size()): faces[i] = node.to_global(faces[i])
			counts.orilla += int(_install_piece(world, faces, PackedVector3Array(), float(pool.stats.level)-Land.WATER_LEVEL))
	return counts


static func _install_piece(world, faces: PackedVector3Array, footprints: PackedVector3Array, water := 0.) -> bool:
	if faces.is_empty(): return false
	var bounds := AABB(faces[0],Vector3.ZERO)
	for vertex in faces: bounds = bounds.expand(vertex)
	var center := Vector2(bounds.get_center().x,bounds.get_center().z)
	var half := minf(bounds.size.x,bounds.size.z)*.30
	for mark in footprints:
		var anchor := Vector2(mark.x,mark.y)
		if anchor.distance_to(center) > minf(.40,half): continue
		center = anchor
		# La huella incluye un margen de colocación. El tamaño final se mide dentro de la malla.
		half = minf(half,mark.z*.47)
		break
	if half < .33 or bounds.size.y < .48: return false
	# En las orillas inclinadas la parte emergida puede quedar a un lado del centro de la malla.
	var offsets := PROBES if water > 0. else [Vector2.ZERO]
	for offset: Vector2 in offsets:
		var point := center+offset*half*.66
		for size: float in [half,half*.70]:
			if size >= .28 and _fit(world,faces,bounds,point,size,water): return true
	return false


static func _fit(world, faces: PackedVector3Array, bounds: AABB, center: Vector2, half: float, water: float) -> bool:
	var ground := Land.ground(center.x,center.y)
	if ground < water + (-.55 if water > 0. else .15): return false
	var margin := half*sqrt(2.)+.72
	if Ravine.distance_to_tread(center) < margin+1.15: return false
	if _distance_to_line(center,Trail.CASCADE_LINE) < margin+2.0: return false
	if center.distance_to(Geometry2D.get_closest_point_to_segment(center,Vector2(-32.8,-318.1),Vector2(-23.84,-289.25))) < margin+1.45:
		return false
	if absf(center.x-26.) < margin+2. and center.y > 254.-margin and center.y < 337.+margin: return false
	var low := INF
	var high := -INF
	var top := INF
	var crest := -INF
	for probe: Vector2 in PROBES:
		var point := center+half*probe
		var height := Land.ground(point.x,point.y)
		low = minf(low,height)
		high = maxf(high,height)
		if Land.raw(point.x,point.y,1) > .025: return false
		var cap := _mesh_top(faces,point,bounds)
		if cap < height+.16: return false
		top = minf(top,cap)
		crest = maxf(crest,cap)
	if high-low > 2.*half*MAX_GRADE or top < maxf(ground+.24,water+.15): return false
	if crest-top <= .60 and top-high >= .28:
		# La caja queda dentro del volumen visible. Su cara superior permite el freerun.
		world.cols.boxes.append({"x0":center.x-half, "x1":center.x+half, "z0":center.y-half, "z1":center.y+half,
			"y0":low-.16, "y1":top-.04, "roca_valle":true})
	else:
		var body: Dictionary = world.cols.add_col(center.x,center.y,half,&"roca_valle")
		world.cols.set_span(body,low-.16,top-.04)
		body.h = top-.04-ground
	return true


static func _mesh_top(faces: PackedVector3Array, point: Vector2, bounds: AABB) -> float:
	var start := Vector3(point.x,bounds.end.y+1.,point.y)
	var end := Vector3(point.x,bounds.position.y-1.,point.y)
	var top := -INF
	for i in range(0,faces.size(),3):
		var hit = Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
		if hit != null: top = maxf(top,hit.y)
	return top


static func _distance_to_line(point: Vector2, line: Array) -> float:
	var nearest := INF
	for i in range(1,line.size()):
		var on_line := Geometry2D.get_closest_point_to_segment(point,line[i-1],line[i])
		nearest = minf(nearest,point.distance_to(on_line))
	return nearest
