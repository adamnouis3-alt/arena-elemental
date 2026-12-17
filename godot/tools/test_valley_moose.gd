extends SceneTree
## Prueba la llegada y el retorno al claro con la escena de arranque incluida.
const Ambient := preload("res://landscape/valley_ambient_fauna.gd")
const Land := preload("res://landscape/valley_data.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const ROUTE := [Vector2(-20., 338.), Vector2(-31., 358.), Vector2(-32., 376.), Vector2(-35., 380.), Vector2(-40., 380.)]
const VIEWS := [Vector2(-40., 380.), Vector2(-44.59, 387.71)]
const WATER := [Vector2(-75., 380.), Vector2(-71.22, 379.06)]
const FOV := 51.0

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if not Land.requested() or DisplayServer.get_name() != "headless":
		quit(2)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for frame in 90:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn":
			break
	var game := current_scene
	if not check(game != null and game.scene_file_path == "res://scenes/main.tscn", "arranque incluido"):
		quit(1)
		return
	game.finish_world(true)
	game.set_process(false)
	game.ui.start_game()
	var world = game.world
	var player = world.P
	var layer: Node3D = game.valley_ambient_fauna
	var habitat := Ambient.MOOSE_CLEARING
	var slot: Dictionary = habitat.slots[0]
	var spec: Dictionary = Ambient.SPECIES.alce
	var args := OS.get_cmdline_user_args()
	var baseline := args.has(Ambient.BASE_FLAG)
	var asset_present := ResourceLoader.exists(spec.path, "PackedScene")
	var expected: bool = not baseline and asset_present and (spec.approved or (
		spec.preview and args.has(Ambient.PREVIEW_FLAG) and args.has(Ambient.SECONDARY_FLAG)))
	if args.has("--qa-alce-ausente"):
		check(not asset_present, "recurso de alce ausente")
	if args.has("--qa-alce-importado"):
		check(asset_present, "recurso de alce importado")
	check(not baseline or layer == null, "base desactiva ambos hábitats")
	check(Ambient.xz(player.pos).distance_to(Land.START) < .15 and moose(layer).is_empty(), "sin aparición en el inicio")
	var entity_count: int = world.ents.size()
	var cover := Ambient.cover_bounds(game.valley_renderer, habitat.center, true)
	var anchors := Ambient.plan_habitat(world, habitat, cover)
	var ready := anchors.size() == 1 and Ambient.xz(anchors[0].pose.origin).is_equal_approx(slot.sites[0])
	check(ready, "solo un ancla primaria con apoyo real")
	if not ready:
		quit(1)
		return
	var origin: Vector3 = anchors[0].pose.origin
	var blocker: Dictionary = world.cols.add_col_h(origin.x, origin.z, .45, 3.0, origin.y, "qa_arbol")
	var alternate := Ambient.plan_habitat(world, habitat, cover)
	check(alternate.size() == 1 and Ambient.xz(alternate[0].pose.origin).is_equal_approx(slot.sites[1]), "la colisión de tronco descarta la primaria y elige la alternativa")
	blocker.off = true
	var spawns: Array = anchors + alternate
	for i in spawns.size():
		test_view(game, spawns[i], VIEWS[i], WATER[i], cover)
	var toward := Ambient.xz(origin) - Ambient.xz(player.pos)
	var initial_forward := Vector2(sin(player.yaw), cos(player.yaw))
	check(toward.length() > Ambient.UNLOAD_DISTANCE and toward.dot(initial_forward) < 0., "fuera del alcance y de la vista inicial")

	for point: Vector2 in ROUTE:
		check(await walk_to(game, point), "camino a pie por %s" % point)
	var eye: Vector3 = player.pos + Vector3.UP * 1.67
	check(sightline(world, cover, eye, origin + Vector3.UP * 1.55), "vista al frente al llegar por la orilla")
	check(Vector2(sin(player.yaw), cos(player.yaw)).dot((Ambient.xz(origin) - Ambient.xz(player.pos)).normalized()) > .9, "mirada natural en la dirección de marcha")
	if layer != null:
		for frame in 480 if expected else 15:
			layer.update_view(player.pos, eye, true)
			if not moose(layer).is_empty():
				break
			await process_frame
		check(layer.lookout_name(player.pos).is_empty(), "claro sin aviso HUD")
	check(moose(layer).size() == int(expected), "puerta de aprobación, opciones y recurso")
	if expected and moose(layer).size() == 1:
		var first: Node3D = moose(layer)[0]
		var pose := first.transform
		var signature := geometry_resources(first)
		check(not signature.is_empty() and pose == anchors[0].pose, "GLB real en la postura de suelo")
		check(first.find_children("*", "AnimationPlayer", true, false).all(func(p): return not p.is_playing()) if slot.clips.is_empty() else true, "reposo estático mientras no haya toma revisada")
		for point: Vector2 in [ROUTE[3], ROUTE[2], ROUTE[1], ROUTE[0], Vector2(-13., 337.)]:
			check(await walk_to(game, point), "regreso a pie por %s" % point)
		check(moose(layer).is_empty() and not is_instance_valid(first), "descarga al abandonar el claro")
		for point: Vector2 in ROUTE:
			check(await walk_to(game, point), "segunda llegada a pie por %s" % point)
		var restored := moose(layer)
		check(restored.size() == 1 and restored[0].transform == pose and geometry_resources(restored[0]) == signature, "vuelve un solo alce y reutiliza los recursos")
	check(world.ents.size() == entity_count, "encuentro ajeno a entidades y combate")
	print("ALCE_QA RESULTADO fallos=", failures)
	quit(1 if failures else 0)


func test_view(game: Node3D, anchor: Dictionary, view: Vector2, water: Vector2, cover: Array[AABB]) -> void:
	var world = game.world
	var origin: Vector3 = anchor.pose.origin
	var eye := Vector3(view.x, Land.ground(view.x, view.y) + 1.67, view.y)
	var aim := origin + Vector3.UP * 1.50
	var film := Land.Lake._film(water)
	var water_point := Vector3(water.x, film.x - Land.WATER_LEVEL + .055, water.y)
	var offset := rad_to_deg((aim - eye).angle_to(water_point - eye))
	var spec: Dictionary = Ambient.SPECIES.alce
	var feet: Rect2 = spec.feet
	var hoof_clearance := Vector2(INF, -INF)
	for foot: Vector2 in [feet.position, Vector2(feet.end.x, feet.position.y), Vector2(feet.position.x, feet.end.y), feet.end]:
		var p: Vector3 = anchor.pose * Vector3(foot.x, 0., foot.y)
		var offset_m := p.y - Land.ground(p.x, p.z)
		hoof_clearance.x = minf(hoof_clearance.x, offset_m)
		hoof_clearance.y = maxf(hoof_clearance.y, offset_m)
	print("ALCE_QA PLANO ancla=", origin, " ojo=", eye, " objetivo=", aim, " fov=", FOV, " agua=", water_point, " cascos=", hoof_clearance)
	check(hoof_clearance.x > -.002 and hoof_clearance.y <= float(spec.hoof_error), "apoyo de cascos en la altura del terreno")
	check(sightline(world, cover, eye, aim), "línea de visión anterior sin troncos ni matorral")
	check(game.valley_renderer.lake_mesh != null and film.y > 0.0 and Land.raw(water.x, water.y) < film.x - .12
		and offset < FOV * .5 and sightline(world, cover, eye, water_point), "agua real del Aliso visible al fondo")
	var nearest_predator := INF
	var nearest_herd := INF
	for animal: Dictionary in world.ents:
		var distance := Ambient.xz(animal.pos).distance_to(Ambient.xz(origin))
		if animal.kind in ["oso", "lobo"]:
			nearest_predator = minf(nearest_predator, distance)
		if animal.kind in ["ciervo", "caballo"]:
			nearest_herd = minf(nearest_herd, distance)
	print("ALCE_QA DISTANCIAS depredador=", nearest_predator, " rebaño=", nearest_herd)
	check(nearest_predator >= 75.0 and nearest_herd >= 24.0, "franja exclusiva lejos de depredadores y rebaños")


func walk_to(game: Node3D, point: Vector2) -> bool:
	var world = game.world
	var player = world.P
	for frame in 850:
		var heading := point - Ambient.xz(player.pos)
		if heading.length() < .32:
			return player.on_ground and not player.swim
		player.yaw = atan2(heading.x, heading.y)
		world.input = {"fw": 1., "st": 0., "run": false, "up": false, "down": false, "crouch": false, "guard": false, "use": false}
		var previous: Vector3 = player.pos
		PlayerSim.update_player(world, 1. / 60., world.T)
		if player.swim or previous.distance_to(player.pos) > .55:
			break
		if game.valley_ambient_fauna != null:
			game.valley_ambient_fauna.update_view(player.pos, player.pos + Vector3.UP * 1.67, true)
		await process_frame
	print("ALCE_QA CAMINO_INTERRUMPIDO ", player.pos, " destino=", point)
	return false


func sightline(world, cover: Array[AABB], eye: Vector3, aim: Vector3) -> bool:
	for bounds in cover:
		if bounds.intersects_segment(eye, aim) != null:
			return false
	for i in range(1, 65):
		var p := eye.lerp(aim, float(i) / 65.)
		if p.y < Land.ground(p.x, p.z) + .06 or world.cols.blocked(p.x, p.z, .12, p.y - .10, .20):
			return false
	return true


func moose(layer: Node3D) -> Array[Node]:
	if layer == null:
		return []
	return layer.find_children("Alce_*", "Node3D", false, false)


func geometry_resources(animal: Node3D) -> Array:
	var resources: Array = []
	for mesh: MeshInstance3D in animal.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		resources.append(mesh.mesh)
		for i in mesh.mesh.get_surface_count():
			resources.append(mesh.get_active_material(i))
	return resources


func check(ok: bool, label: String) -> bool:
	print("ALCE_QA ", "OK " if ok else "FALLO ", label)
	if not ok:
		failures += 1
	return ok
