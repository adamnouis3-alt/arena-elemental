extends SceneTree
## ./godot-check --fixed-fps 60 --script res://tools/test_valley_ambient_fauna.gd -- --valle --fauna-pradera-nueva
const Ambient := preload("res://landscape/valley_ambient_fauna.gd")
const Land := preload("res://landscape/valley_data.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const ROUTE := [Vector2(9., 335.), Vector2(13., 335.), Ambient.PASTURE.lookout]

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if not Land.requested() or DisplayServer.get_name() != "headless":
		push_error("Usa godot-check con -- --valle")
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
	var baseline := OS.get_cmdline_user_args().has(Ambient.BASE_FLAG)
	var preview := OS.get_cmdline_user_args().has(Ambient.PREVIEW_FLAG)
	var expected: Dictionary = {}
	if not baseline:
		for id: String in Ambient.SPECIES:
			var spec: Dictionary = Ambient.SPECIES[id]
			if (spec.approved or (spec.preview and preview)) and ResourceLoader.exists(spec.path, "PackedScene"):
				expected[id] = 0
	check((layer != null) == (not expected.is_empty()), "solo se instala con activos elegibles")
	var require_empty := OS.get_cmdline_user_args().has("--qa-pradera-sin-activos")
	if require_empty:
		check(layer == null, "sin activos no hay fauna ni sustitutos")
	check(Ambient.xz(player.pos).distance_to(Land.START) < .15, "inicio normal sin teletransporte")
	var entity_count: int = world.ents.size()
	var cover := Ambient.cover_bounds(game.valley_renderer, Ambient.PASTURE.center)
	var anchors := Ambient.plan_habitat(world, Ambient.PASTURE, cover)
	check(anchors.size() == Ambient.PASTURE.slots.size() and anchors == Ambient.plan_habitat(world, Ambient.PASTURE, cover), "cinco anclas válidas y deterministas")
	for anchor: Dictionary in anchors:
		print("PRADERA_QA ANCLA ", anchor.species, " ", anchor.pose.origin, " normal=", anchor.pose.basis.y)
		if expected.has(anchor.species):
			expected[anchor.species] += 1
	if not anchors.is_empty():
		test_ground_checks(world, anchors[0])
	if layer != null:
		layer.update_view(player.pos, player.pos + Vector3.UP * 1.65, true)
		check(layer.get_child_count() == 0, "sin instancias al pie del camino")

	var start: Vector3 = player.pos
	var at_most_one := true
	for point: Vector2 in ROUTE:
		for frame in 150:
			var heading := point - Ambient.xz(player.pos)
			if heading.length() < .32:
				break
			player.yaw = atan2(heading.x, heading.y)
			world.input = {"fw": 1., "st": 0., "run": false, "up": false, "down": false, "crouch": false, "guard": false, "use": false}
			PlayerSim.update_player(world, 1. / 60., world.T)
			if layer != null:
				var before := layer.get_child_count()
				layer.update_view(player.pos, player.pos + Vector3.UP * 1.65, true)
				at_most_one = at_most_one and layer.get_child_count() - before <= 1
			await process_frame
		check(Ambient.xz(player.pos).distance_to(point) < .4 and player.on_ground, "ruta a pie por %s" % point)
	var eye: Vector3 = player.pos + Vector3.UP * 1.65
	var visible := {}
	for anchor: Dictionary in anchors:
		var aim: Vector3 = anchor.pose.origin + Vector3.UP * float(Ambient.SPECIES[anchor.species].height) * .66
		if sightline(world, cover, eye, aim):
			visible[anchor.species] = int(visible.get(anchor.species, 0)) + 1
	print("PRADERA_QA MIRADOR ", player.pos, " metros=", start.distance_to(player.pos), " visibles=", visible)
	check(visible.get("bruna", 0) > 0 and visible.get("oveja", 0) > 0, "mirador con línea de visión a ambas especies")
	if layer != null:
		var total := 0
		for count: int in expected.values():
			total += count
		for frame in 360:
			if layer.get_child_count() == total:
				break
			var before := layer.get_child_count()
			layer.update_view(player.pos, eye, true)
			at_most_one = at_most_one and layer.get_child_count() - before <= 1
			await process_frame
		check(at_most_one, "como máximo una instancia por fotograma")
		check(layer.get_child_count() == total, "ejemplares importados en sus anclas")
		check(layer.lookout_name(player.pos) == Ambient.PASTURE.label, "nombre de la pradera en el mirador")
		var poses := {}
		var resources := {}
		var shared := true
		for animal: Node3D in layer.get_children():
			poses[animal.name] = animal.transform
			var species := String(animal.name).get_slice("_", 0)
			var signature: Array = []
			for mesh: MeshInstance3D in animal.find_children("*", "MeshInstance3D", true, false):
				if mesh.mesh == null:
					continue
				signature.append(mesh.mesh)
				for surface in mesh.mesh.get_surface_count():
					signature.append(mesh.get_active_material(surface))
			shared = shared and (not resources.has(species) or resources[species] == signature)
			resources[species] = signature
		check(shared, "mallas y materiales compartidos por especie")
		if OS.get_cmdline_user_args().has("--qa-vaca-pastorea"):
			var breath_cow := layer.get_node_or_null("Bruna_01")
			var graze_cow := layer.get_node_or_null("Bruna_02")
			var original: Array[Node] = breath_cow.find_children("*", "AnimationPlayer", true, false) if breath_cow else []
			var changed: Array[Node] = graze_cow.find_children("*", "AnimationPlayer", true, false) if graze_cow else []
			var clip := "breathing" if OS.get_cmdline_user_args().has("--pastoreo-base") else "graze_idle"
			check(original.any(func(ap): return ap.current_animation == "breathing"), "Bruna 01 conserva respiración original")
			check(changed.any(func(ap): return ap.current_animation == clip and int(ap.get_animation(clip).loop_mode) == Animation.LOOP_LINEAR), "Bruna 02 reproduce bucle nativo %s" % clip)
			if OS.get_cmdline_user_args().has("--qa-oveja-pastorea"):
				var graze_ewe := layer.get_node_or_null("Oveja_03")
				var breath_ewe := layer.get_node_or_null("Oveja_04")
				var ewe_active: Array[Node] = graze_ewe.find_children("*","AnimationPlayer",true,false) if graze_ewe else []
				var ewe_original: Array[Node] = breath_ewe.find_children("*","AnimationPlayer",true,false) if breath_ewe else []
				check(ewe_active.any(func(ap): return ap.current_animation == clip and int(ap.get_animation(clip).loop_mode) == Animation.LOOP_LINEAR), "Oveja 03 reproduce bucle nativo %s" % clip)
				check(ewe_original.any(func(ap): return ap.current_animation == "breathing"), "Oveja 04 conserva respiración original")
		var nearby := layer.find_children("*", "MeshInstance3D", true, false)
		if not poses.is_empty():
			layer.update_view(player.pos, (poses.values()[0] as Transform3D).origin + Vector3.UP * 5., true)
		check(nearby.any(func(mesh): return mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "activa sombras cercanas")
		layer.update_view(player.pos, eye + Vector3.UP * 50., true)
		var distant := layer.find_children("*", "MeshInstance3D", true, false)
		check(distant.all(func(mesh): return mesh.has_meta("no_toon") and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "acabado original y sombras solo cerca")
		layer.update_view(player.pos + Vector3(0., 0., 70.), eye, true)
		await process_frame
		check(layer.get_child_count() == 0 and layer.lookout_name(player.pos).is_empty(), "descarga fuera del hábitat")
		for frame in total:
			layer.update_view(player.pos, eye, true)
			await process_frame
		var restored := {}
		for animal: Node3D in layer.get_children():
			restored[animal.name] = animal.transform
		check(not poses.is_empty() and poses == restored, "retorno con recursos listos y mismas posturas")
	check(world.ents.size() == entity_count, "la fauna ambiental no entra en la simulación")
	test_animation_selection()
	print("PRADERA_QA RESULTADO fallos=", failures)
	quit(1 if failures else 0)


func sightline(world, cover: Array[AABB], eye: Vector3, aim: Vector3) -> bool:
	for bounds in cover:
		if bounds.intersects_segment(eye, aim) != null:
			return false
	for i in range(1, 33):
		var p := eye.lerp(aim, float(i) / 33.)
		if p.y < Land.ground(p.x, p.z) + .12 or world.cols.blocked(p.x, p.z, .12, p.y - .10, .20):
			return false
		if not world.cols.push_boxes_xz(p.x, p.z, .12, p.y - .10, .20).is_equal_approx(Ambient.xz(p)):
			return false
	return true


func test_ground_checks(world, anchor: Dictionary) -> void:
	var origin: Vector3 = anchor.pose.origin
	var point := Ambient.xz(origin)
	var spec: Dictionary = Ambient.SPECIES[anchor.species]
	var bush: Array[AABB] = [AABB(origin - Vector3(.5, .1, .5), Vector3(1., 1., 1.))]
	check(not Ambient.clear_ground(world, point, spec, bush), "excluye la huella de matorral")
	var rock: Dictionary = world.cols.add_col_h(point.x, point.y, .6, .7, origin.y)
	check(not Ambient.clear_ground(world, point, spec, []), "excluye un sólido de la rejilla de colisión")
	rock.off = true
	check(not Ambient.clear_ground(world, Land.START, spec, []), "excluye el firme del camino")
	check(not Ambient.clear_ground(world, Vector2(7.5, 288.), spec, []), "excluye el cauce del vado")


func test_animation_selection() -> void:
	var player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	for label in ["Walk", "Idle", "Graze_Idle"]:
		var animation := Animation.new()
		animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.loop_mode = Animation.LOOP_LINEAR if label != "Graze_Idle" else Animation.LOOP_NONE
		library.add_animation(label, animation)
	player.add_animation_library("importada", library)
	check(Ambient.stationary_clip([player], ["graze_idle", "idle"]).get("clip") == &"importada/Idle", "detecta AnimationPlayer y biblioteca con idle cíclico")
	check(Ambient.stationary_clip([player], ["graze_idle"]).is_empty(), "ignora tomas sin ciclo y locomoción")
	player.free()


func check(ok: bool, label: String) -> bool:
	print("PRADERA_QA ", "OK " if ok else "FALLO ", label)
	if not ok:
		failures += 1
	return ok
