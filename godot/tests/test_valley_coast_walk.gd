extends SceneTree
## Recorrido continuo usando el movimiento, las colisiones y el terreno nativos.
## GODOT=/ruta/al/binario ./godot-check --script res://tests/test_valley_coast_walk.gd -- --valle
const Land := preload("res://landscape/valley_data.gd")
const Hero := preload("res://scripts/sim/player_state.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const TRAIL_FILE := "res://landscape/valley_coast_trail.gd"
const DT := 1. / 60.
const ARRIVE := .48
const BODY_R := .38
const BODY_H := 1.8
const MAX_STALLED_FRAMES := 110
var bad := 0

func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	if not Land.requested() or not ResourceLoader.exists(TRAIL_FILE):
		_check(false,"activa --valle y el sendero costero")
		quit(2)
		return
	var started := Time.get_ticks_msec()
	var trail = load(TRAIL_FILE)
	var route: PackedVector2Array = trail.centerline()
	if route.size() < 5:
		_check(false,"el sendero publica un eje con curvas")
		quit(1)
		return
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var material: ShaderMaterial = game.valley_renderer.ground_material
	var painted := bool(material.get_shader_parameter("levante_trail_enabled"))
	if not trail.enabled():
		_check(not painted, "el modo de referencia deja de pintar la senda")
		game.queue_free()
		await process_frame
		quit(1 if bad else 0)
		return
	_check(painted and material.get_shader_parameter("levante_trail_map") != null,
		"la escena activa la máscara del sendero en el suelo real")
	var w = game.world
	var coast: Node3D = game.valley_renderer.east_coast
	if coast == null or not w.has_meta("valley_water"):
		_check(false,"la escena instala la costa y la consulta de agua")
		game.queue_free()
		await process_frame
		quit(1)
		return
	var water = w.get_meta("valley_water")
	var sea: MeshInstance3D = coast.get_node("MarDeLevante")
	var signs: Node3D = game.valley_renderer.coast_signs
	var markers: Array = [] if signs == null else signs.get_meta("placements", [])
	var safe_markers := 0
	for marker: Dictionary in markers:
		var where: Vector2 = marker.xz
		if trail.profile(where).x >= 2.7 and Land.ground(where.x, where.y) > 0.:
			safe_markers += 1
	_check(markers.size() >= 6 and safe_markers == markers.size(),
		"la escena instala sus señales e hitos secos fuera de la senda")
	if not OS.get_cmdline_user_args().has("--orilla-salina-base"):
		_check(game.valley_renderer.estuary_dressing != null and w.has_meta("piedra_costera_registrada"),
			"el recorrido incluye el estuario y sus colisiones reales, no una escena aislada")
	var path := _densify(route, 3.2)
	var route_m := 0.
	for i in range(1, path.size()):
		route_m += path[i - 1].distance_to(path[i])
	_check(path[0].distance_to(Vector2(375.83, 359.89)) < 5. and path[-1].distance_to(Vector2(758., 501.)) < 8.
		and route_m > 350., "conecta el camino del este con acceso a la playa")
	var center_blocks := 0
	var first_block := Vector2(INF, INF)
	var max_grade := 0.
	for i in range(1, path.size()):
		var len := path[i - 1].distance_to(path[i])
		var prev := path[i - 1]
		var prev_floor := Land.ground(prev.x, prev.y)
		var count := maxi(1, ceili(len / .48))
		for j in range(1, count + 1):
			var p := path[i - 1].lerp(path[i], float(j) / count)
			var floor_y := Land.ground(p.x, p.y)
			max_grade = maxf(max_grade, absf(floor_y - prev_floor) / maxf(.001, prev.distance_to(p)))
			prev = p
			prev_floor = floor_y
			if _blocked(w, p, floor_y):
				center_blocks += 1
				if not is_finite(first_block.x): first_block = p
	_check(center_blocks == 0, "el eje tiene paso libre para el radio físico del jugador")
	_check(max_grade < .36, "las rampas permiten caminar sin trepar")
	w.P = Hero.new()
	w.P.pos = Vector3(path[0].x, Land.ground(path[0].x, path[0].y) + .065, path[0].y)
	w.input = {"fw": 1., "st": 0., "run": false, "up": false, "down": false,
		"crouch": false, "guard": false, "use": false, "atk": false}
	var start_height: float = w.P.pos.y
	var road_mask := Land.raw(path[0].x, path[0].y, 1)
	_check(start_height > .07 and road_mask > .025, "el arranque coincide con el camino oriental y queda en tierra seca")
	print("COSTA_PASEO_ENLACE cota=", start_height, " camino=", road_mask)
	var route_stats := _walk(game, path, trail, water, true)
	var at_beach := _XZ(w.P.pos)
	var beach_height: float = w.P.pos.y
	var at_end: bool = route_stats.reached == path.size() and at_beach.distance_to(path[-1]) < .65
	_check(at_end and w.P.on_ground and beach_height > .055, "llega a pie a la playa seca sin recolocaciones")
	_check(route_stats.wet == 0 and route_stats.swim == 0 and route_stats.special == 0,
		"todos los tramos son caminables con los pies secos, sin saltar, volar o nadar")
	_check(route_stats.collision == 0 and route_stats.outside == 0 and route_stats.speed < 9.0,
		"las colisiones no invaden el paseo y el cuerpo permanece en el sendero")
	print("COSTA_PASEO_TRAZA ruta_m=%.2f anduvo_m=%.2f segundos_sim=%.2f nodos=%d/%d pendiente_max=%.3f altura_min=%.3f margen_agua_min=%.3f desvio_max=%.3f colisiones_eje=%d primera=%s ticks_colision=%d fuera=%d velocidad_max=%.2f destino=%s" % [
		route_m, route_stats.dist, float(route_stats.frames) * DT, route_stats.reached, path.size(), max_grade,
		route_stats.min_y, route_stats.min_margin, route_stats.max_offset, center_blocks, str(first_block),
		route_stats.collision, route_stats.outside, route_stats.speed, str(at_beach)])
	if at_end:
		var sea_pos := Vector2(789.72, path[-1].y)
		var wade := _walk(game, PackedVector2Array([at_beach, sea_pos]), trail, water, false)
		var end := _XZ(w.P.pos)
		var depth := _sea_depth(sea, end, w.P.pos.y)
		_check(wade.reached == 2 and wade.wet > 45 and depth > .10 and depth < .60 and w.P.on_ground
			and wade.swim == 0 and wade.special == 0 and wade.collision == 0,
			"continúa al bajío real: pies sumergidos, apoyados en el fondo, sin nadar")
		print("COSTA_PASEO_BAJIO anduvo_m=%.2f segundos_sim=%.2f ticks_mojados=%d ticks_nado=%d profundidad=%.3f destino=%s" % [
			wade.dist, float(wade.frames) * DT, wade.wet, wade.swim, depth, str(w.P.pos)])
	game.queue_free()
	await process_frame
	print("COSTA_PASEO_RESULTADO fallos=", bad, " reloj_ms=", Time.get_ticks_msec() - started)
	quit(1 if bad else 0)


func _walk(game, path: PackedVector2Array, trail, water, dry: bool) -> Dictionary:
	var w = game.world
	var p = w.P
	var result := {"dist":0., "frames":0, "reached":1, "wet":0, "swim":0, "special":0, "collision":0,
		"outside":0, "max_offset":0., "speed":0., "min_y":INF, "min_margin":INF}
	var target := 1
	var stalled := 0
	var best_dist := INF
	var limit := 15000 if dry else 1900
	for tick in limit:
		var from := _XZ(p.pos)
		while target < path.size() and from.distance_to(path[target]) <= ARRIVE:
			target += 1
			stalled = 0
			best_dist = INF
		if target == path.size(): break
		var d := path[target] - from
		if d.length() < best_dist - .04:
			best_dist = d.length()
			stalled = 0
		else:
			stalled += 1
		if stalled >= MAX_STALLED_FRAMES:
			print("COSTA_PASEO_ATASCO objetivo=", path[target], " jugador=", p.pos, " distancia=", snappedf(d.length(), .01))
			break
		p.yaw = atan2(d.x, d.y)
		var prev:Vector3 = p.pos
		Runner.update_player(w, DT, w.T)
		if game.valley_solidity != null: game.valley_solidity.tick(w, DT, prev)
		w.events.clear()
		var now := _XZ(p.pos)
		var step := from.distance_to(now)
		result.dist += step
		result.speed = maxf(result.speed, step / DT)
		result.frames += 1
		result.min_y = minf(result.min_y, p.pos.y)
		var surface: float = water.surface_at(now, Land.ground(now.x, now.y))
		if is_finite(surface): result.min_margin = minf(result.min_margin, p.pos.y - surface)
		if now.x > 735. and now.y > 348. and now.y < 652.:
			result.min_margin = minf(result.min_margin, p.pos.y)
		if (is_finite(surface) and p.pos.y < surface - .018) or (now.x > 735. and now.y > 348. and now.y < 652. and p.pos.y < -.025):
			result.wet += 1
		if p.swim: result.swim += 1
		if p.fly or p.climb or p.mantle != null or p.mount != null: result.special += 1
		if tick % 5 == 0 and _blocked(w, now, p.pos.y, BODY_R - .025): result.collision += 1
		if dry and tick % 5 == 0:
			var profile: Vector4 = trail.profile(now)
			result.max_offset = maxf(result.max_offset, profile.x)
			if not is_finite(profile.x) or profile.x > profile.z + .40: result.outside += 1
	result.reached = target
	return result


func _densify(original: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var pts := PackedVector2Array([original[0]])
	for i in range(1, original.size()):
		var a := original[i - 1]
		var b := original[i]
		var parts := maxi(1, ceili(a.distance_to(b) / spacing))
		for j in range(1, parts + 1):
			pts.append(a.lerp(b, float(j) / parts))
	return pts


func _blocked(w, xz: Vector2, height: float, radius := BODY_R) -> bool:
	return w.cols.blocked(xz.x, xz.y, radius, height, BODY_H) or 		(xz.distance_to(w.cols.push_boxes_xz(xz.x, xz.y, radius, height, BODY_H)) > .01)


func _sea_depth(sea: MeshInstance3D, p: Vector2, y: float) -> float:
	var faces := sea.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := sea.to_global(faces[i])
		var b := sea.to_global(faces[i + 1])
		var c := sea.to_global(faces[i + 2])
		if p.x < minf(a.x, minf(b.x, c.x)) or p.x > maxf(a.x, maxf(b.x, c.x)): continue
		if p.y < minf(a.z, minf(b.z, c.z)) or p.y > maxf(a.z, maxf(b.z, c.z)): continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array([_XZ(a), _XZ(b), _XZ(c)])):
			return (a.y + b.y + c.y) / 3. - y
	return -INF


func _XZ(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _check(value: bool, label: String) -> void:
	print("COSTA_PASEO_QA ", "OK " if value else "FALLO ", label)
	if not value: bad += 1
