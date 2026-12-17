extends SceneTree
## Ecología de la orilla opuesta del afluente (valley_creek_ecology.gd), sin tocar el renderer.
## Godot --headless --path . --script res://tests/test_valley_creek_ecology.gd -- --valle
## Con ventana: añade --eco-shot=/ruta/base para guardar base_antes.png y base_despues.png.
## Con --require-eco-hook exige que el arranque normal ya la haya instalado (tras aplicar el gancho).

const Eco := preload("res://landscape/valley_creek_ecology.gd")
const Landmark := preload("res://landscape/valley_creek_landmark.gd")
const Land := preload("res://landscape/valley_data.gd")
const Creek := preload("res://landscape/valley_tributary.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not Land.requested() or change_scene_to_file("res://scenes/boot.tscn") != OK:
		quit(2)
		return
	await scene_changed
	await scene_changed
	var game := current_scene as Node3D
	game.saves_enabled = false
	game.finish_world(true)
	game.set_process(false)
	var valley: Node3D = game.valley_renderer
	var world = game.world
	var args := OS.get_cmdline_user_args()
	var hooked := valley.get_node_or_null(NodePath(Eco.ROOT_NAME)) != null
	if args.has(Eco.BASE_FLAG):
		_check(not Eco.enabled() and Eco.install(valley) == null and not hooked, "base switch leaves no node")
		quit(1 if failures else 0)
		return
	if args.has("--require-eco-hook"):
		_check(hooked, "normal boot installed the bank ecology")

	var water: MeshInstance3D = valley.tributary_mesh
	var water_faces := water.mesh.get_faces()
	var grid_before := _grid_signature(world)
	var draws_before := _visible_geometry(valley)
	Eco.remove(valley)
	var site := Eco.install(valley)
	if site == null:
		_check(false, "site builds on the current terrain")
		quit(1)
		return
	_check(Eco.install(valley) == site, "install is idempotent")
	var added := _visible_geometry(valley) - (draws_before - (2 if hooked else 0))
	var shadowless := true
	var single_surface := true
	for child in site.get_children():
		var g := child as GeometryInstance3D
		shadowless = shadowless and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and g.visibility_range_end == Eco.VIEW_DISTANCE \
			and g.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		var m: Mesh = (child as MeshInstance3D).mesh if child is MeshInstance3D else (child as MultiMeshInstance3D).multimesh.mesh
		single_surface = single_surface and m.get_surface_count() == 1
	_check(site.get_child_count() <= 2 and added <= 2 and shadowless and single_surface,
		"at most two extra draws, one surface each, no shadow casters, no transparent fade")

	var rock := site.get_node("PizarraHumeda") as MeshInstance3D
	var stats := _stone_stats(rock)
	_check(stats.triangles <= Eco.MAX_TRIANGLES and stats.valid, "stone mesh bounded and finite (%d tris)" % stats.triangles)
	var gaps: PackedFloat32Array = site.get_meta("stone_gaps")
	var max_gap := -INF
	for g in gaps: max_gap = maxf(max_gap, g)
	_check(gaps.size() >= 8 and max_gap < 0., "every stone footing is buried in the terrain (max %.3f)" % max_gap)
	_check(stats.east_side and stats.off_trail, "all stone lies on the far (east) bank, away from painted paths")
	_check(stats.wet_dark > stats.dry_dark, "wet edge: stone near the water is darker than stone above it")

	var clumps: Array = site.get_meta("clumps")
	var reeds_ok := clumps.size() >= 24 and clumps.size() <= Eco.MAX_CLUMPS
	var on_ground := true
	var opening := 0
	for t: Transform3D in clumps:
		var p := Vector2(t.origin.x, t.origin.z)
		on_ground = on_ground and absf(t.origin.y - (Land.raw(p.x, p.y) - .03)) < .002 \
			and Land.raw(p.x, p.y, 1) <= .021 and Eco.margin_at(p) > -.09 and p.x > 604.
		if p.y > 371.6 and p.y < 372.9 and Eco.margin_at(p) < .5: opening += 1
	_check(reeds_ok and on_ground, "%d reed/grass clumps follow the far-bank terrain" % clumps.size())
	_check(opening == 0, "the opening opposite the railing stays clear")

	# El pasamanos conserva la vista: la línea de ojos al agua no la cruza nada nuevo.
	var bank := Landmark.STANDING_POINT
	var sight := Landmark.CREEK_VIEW
	var bank_y := Land.raw(bank.x, bank.y)
	var sight_y := Creek.profile(sight).x + Land.WATER_LEVEL
	var clear := true
	for i in range(1, 24):
		var t := float(i) / 24.
		var p := bank.lerp(sight, t)
		clear = clear and lerpf(bank_y + 1.65, sight_y, t) > _mesh_height(rock, p)
	_check(clear, "railing sightline to the water stays clear")

	_check(water.mesh.get_faces() == water_faces, "native water mesh untouched")
	_check(_grid_signature(world) == grid_before, "collision registry untouched (no new walk surfaces or solids)")

	var faces := rock.mesh.get_faces()
	var poses: Array = site.get_meta("clumps")
	Eco.remove(valley)
	var again := Eco.install(valley)
	_check(again != null and (again.get_node("PizarraHumeda") as MeshInstance3D).mesh.get_faces() == faces
		and again.get_meta("clumps") == poses, "deterministic rebuild after remove()")
	site = again
	rock = again.get_node("PizarraHumeda") as MeshInstance3D

	for spot: Vector3 in site.get_meta("stone_spots"):
		print("ECO_QA stone ", snappedf(spot.x, .01), ",", snappedf(spot.y, .01), " r=", snappedf(spot.z, .01))
	print("ECO_QA tris=", stats.triangles, " stones=", gaps.size(), " clumps=", clumps.size(),
		" clump_tris=", Eco.clump_mesh().get_faces().size() / 3, " max_gap=", snappedf(max_gap, .001),
		" wet=", snappedf(stats.wet_dark, .01), " dry=", snappedf(stats.dry_dark, .01), " aabb=", rock.get_aabb())
	for arg: String in args:
		if arg.begins_with("--eco-shot=") and DisplayServer.get_name() != "headless":
			var base := arg.trim_prefix("--eco-shot=")
			Eco.remove(valley)
			await _capture(game, base + "_antes.png")
			Eco.install(valley)
			await _capture(game, base + "_despues.png")
			await _capture(game, base + "_cerca.png", Vector3(594.2, 4.2, 372.9), Vector3(608.5, 1.9, 371.4), 40.)
			await _capture(game, base + "_pizarra.png", Vector3(591.0, 4.9, 373.6), Vector3(594.6, 2.8, 372.0), 45.)
			# Vista previa del parche de pizarra: solo en este proceso, sin escribir el archivo compartido.
			for flag: String in args:
				if flag.begins_with("--eco-slate-candidate="):
					var shader := Shader.new()
					shader.code = FileAccess.get_file_as_string(flag.trim_prefix("--eco-slate-candidate="))
					var landmark := valley.get_node_or_null(NodePath(Landmark.ROOT_NAME))
					var slate_mesh := (landmark.get_child(0) as MeshInstance3D).mesh
					(slate_mesh.surface_get_material(1) as ShaderMaterial).shader = shader
					await _capture(game, base + "_pizarra_candidata.png", Vector3(591.0, 4.9, 373.6), Vector3(594.6, 2.8, 372.0), 45.)
					await _capture(game, base + "_despues_candidata.png")
	Eco.remove(valley)
	_check(valley.get_node_or_null(NodePath(Eco.ROOT_NAME)) == null, "remove() reverts in place")
	quit(1 if failures else 0)


func _stone_stats(instance: MeshInstance3D) -> Dictionary:
	var r := {"triangles": 0, "valid": true, "east_side": true, "off_trail": true, "wet_dark": 0., "dry_dark": 0.}
	var data := instance.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	r.triangles = points.size() / 3
	var wet := Vector2.ZERO
	var dry := Vector2.ZERO
	for i in points.size():
		var p: Vector3 = (instance.get_parent() as Node3D).position + points[i]
		r.valid = r.valid and p.is_finite()
		var xz := Vector2(p.x, p.z)
		r.east_side = r.east_side and xz.x > 604.
		r.off_trail = r.off_trail and Land.LevanteTrail.profile(xz).x - Land.LevanteTrail.profile(xz).z > 1.5
		var h: float = p.y - (Creek.profile(xz).x + Land.WATER_LEVEL)
		if h < .12: wet += Vector2(colors[i].r, 1.)
		elif h > .5: dry += Vector2(colors[i].r, 1.)
	# Más oscuro = menor multiplicador de color.
	r.wet_dark = 1. - wet.x / maxf(wet.y, 1.)
	r.dry_dark = 1. - dry.x / maxf(dry.y, 1.)
	return r


func _mesh_height(instance: MeshInstance3D, p: Vector2) -> float:
	var local: Vector3 = Vector3(p.x, 0., p.y) - (instance.get_parent() as Node3D).position
	var faces := instance.mesh.get_faces()
	var height := -INF
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(Vector3(local.x, 50., local.z), Vector3(local.x, -50., local.z),
			faces[i], faces[i + 1], faces[i + 2])
		if hit != null: height = maxf(height, hit.y + (instance.get_parent() as Node3D).position.y)
	return height


func _visible_geometry(node: Node) -> int:
	var n := 0
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		n += int((g as GeometryInstance3D).is_visible_in_tree())
	return n


func _grid_signature(world) -> String:
	var count := 0
	var tags := {}
	for cell: Array in world.cols.grid.values():
		for entry: Dictionary in cell:
			count += 1
			tags[str(entry.get("t", ""))] = int(tags.get(str(entry.get("t", "")), 0)) + 1
	return "%d|%d|%d|%s" % [count, world.cols.boxes.size(), world.cols.surfs.size(), str(tags)]


func _capture(game: Node3D, path: String, eye := Vector3(588.6, 5.5, 375.35), look := Vector3(596.9, 3.38, 371.65),
		fov := 52.) -> void:
	# Mismo encuadre que showcase/capture.gd (Creek-overlook-from-path): partida empezada, sin menú ni HUD.
	if not game.has_meta("eco_shot_ready"):
		game.set_meta("eco_shot_ready", true)
		if game.ui != null:
			game.ui.start_game()
			game.ui.hide()
		game.set_process(false)
		game.hero.hide()
		root.content_scale_size = Vector2i(1920, 1080)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	game.hud.hide()
	game._apply_valley_light(0)
	var cam: Camera3D = game.cam
	cam.make_current()
	cam.far = 1950.
	cam.fov = fov
	cam.look_at_from_position(eye, look)
	var valley = game.valley_renderer
	valley.update_tree_lod()
	if valley.flora != null: valley.flora.update_lod()
	if valley.meadow_grass != null: valley.meadow_grass.warm_view(cam)
	var timings := PackedFloat64Array()
	for i in 110:
		game._sync_creatures(.016)
		await process_frame
		if i >= 70: timings.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	timings.sort()
	await RenderingServer.frame_post_draw
	var info := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("ECO_QA frame ", path.get_file(), " gpu_ms_median=", snappedf(timings[timings.size() / 2], .001), " draws=", info)
	_check(root.get_texture().get_image().save_png(path) == OK, "saved native capture " + path.get_file())


func _check(ok: bool, label: String) -> void:
	print("ECO_QA ", "OK " if ok else "FAIL ", label)
	failures += int(not ok)
