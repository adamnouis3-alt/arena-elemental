extends SceneTree
## Rendimiento del valle: con el bucle del juego encendido (main._process) y sin vsync, mide en varios sitios el tiempo
## por fotograma (CPU de scripts, CPU de render y GPU), llamadas de dibujo, triángulos y objetos. Uso:
## godot --path . --script res://tests/perf_valle.gd -- --valle [etiqueta] [sin=<nodo>,<nodo>]
## «sin» oculta y para nodos hijos de main por nombre para ver cuánto cuesta cada uno.
const Land := preload("res://landscape/valley_data.gd")
const SITES := [
	["inicio", Vector2(7.5, 333), Vector3(40, 10, -400)],
	["casa", Vector2(14, 352), Vector3(22, 6, 348)],
	["prado", Vector2(102, 385), Vector3(-150, 20, -350)],
	["centro", Vector2(-120, 40), Vector3(250, 20, -400)],
	["bosque", Vector2(-200, -150), Vector3(0, 10, 0)],
	["alto", Vector2(220, 260), Vector3(-300, 60, -300)],
]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var tag := "ahora"
	var off: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("sin="): off = a.substr(4).split(",")
		elif not a.begins_with("--") and not "=" in a and not a in ["desglose", "elfa", "sin-elfa", "barrido", "base", "luces", "combo", "cpu", "motor", "cotas", "ab", "ab2", "hist", "censo"] and not a.begins_with("quien=") and not a.begins_with("solo=") and not a.begins_with("grupos="): tag = a
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED) # el juego pone la suya al aplicar Opciones
	Engine.max_fps = 0
	for n in off:
		var node := game.get_node_or_null(n)
		if node == null: print("PERF sin nodo ", n); continue
		if node is Node3D: node.visible = false
		node.process_mode = Node.PROCESS_MODE_DISABLED
	for a in OS.get_cmdline_user_args(): # pruebas: sombras=0|1|2, escala=<0..1> (resolución 3D), taa=0
		if not "=" in a: continue
		var kv := a.split("=")
		match kv[0]:
			"sombras": game.ui.settings.shadows = int(kv[1])
			"escala": root.scaling_3d_scale = float(kv[1])
			"px": root.scaling_3d_scale = minf(2.0, sqrt(float(kv[1]) / float(root.size.x * root.size.y))) # px=3686400 → 2560×1440
			"taa": root.use_taa = kv[1] != "0"
			"msaa": root.msaa_3d = int(kv[1])
			"dist_sombra": game.sun.directional_shadow_max_distance = float(kv[1])
			"cortes": game.sun.directional_shadow_mode = [0, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][clampi(int(kv[1]) / 2, 0, 2)]
	print("PERF tamano=", root.size, " ventana=", DisplayServer.window_get_size(), " taa=", root.use_taa, " msaa=", root.msaa_3d, " escala=", root.scaling_3d_scale, " sombra_modo=", game.sun.directional_shadow_mode, " dist=", game.sun.directional_shadow_max_distance)
	if OS.get_cmdline_user_args().has("elfa") and game.planta_elf != null: # de qué está hecho el cuerpo del jugador
		var h := {}
		for g in game.planta_elf.find_children("*", "GeometryInstance3D", true, false):
			var k := "%s<%s>%s" % [String(g.get_parent().name).left(24), g.get_class(), String(g.name).rstrip("0123456789_@").left(24)]
			h[k] = h.get(k, 0) + 1
		var ks := h.keys(); ks.sort_custom(func(a, b): return h[a] > h[b])
		for k in ks.slice(0, 12): print("ELFA ", h[k], " ", k)
	if OS.get_cmdline_user_args().has("sin-elfa") and game.planta_elf != null: game.planta_elf.visible = false; game.planta_elf.process_mode = Node.PROCESS_MODE_DISABLED
	var m0: Node = load("res://tests/perf_marca.gd").new(); m0.process_priority = -100000; root.add_child(m0)
	var m1: Node = load("res://tests/perf_marca.gd").new(); m1.first = false; m1.other = m0; m1.process_priority = 100000; root.add_child(m1)
	set_meta("marca", m1)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("grupos="):
			await _groups(game, vp, game.get_node(a.substr(7)))
			quit(0)
			return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quien="):
			for i in 30: await process_frame
			for nm in a.substr(6).split(","):
				var c := game.get_node_or_null(nm)
				if c == null: print("QUIEN ", nm, " no está"); continue
				var h := {}
				for k in c.find_children("*", "", true, false):
					var key: String = k.get_class() + ("[" + k.get_script().resource_path.get_file() + "]" if k.get_script() != null else "")
					h[key] = h.get(key, 0) + 1
				print("QUIEN ", nm, " script=", c.get_script().resource_path if c.get_script() != null else "-", " hijos=", c.get_children().slice(0, 6).map(func(k): return String(k.name)), " tipos=", h)
			quit(0)
			return
	if OS.get_cmdline_user_args().has("censo"):
		for i in 120: await process_frame
		for holder in [game, game.ui]:
			for c in holder.get_children():
				var all: Array[Node] = c.find_children("*", "", true, false)
				all.append(c)
				var proc := 0; var geo := 0; var lights := 0; var anim := 0
				for n in all:
					if n.is_processing() or n.is_physics_processing(): proc += 1
					if n is GeometryInstance3D and n.is_visible_in_tree(): geo += 1
					if n is Light3D and n.is_visible_in_tree(): lights += 1
					if n is AnimationMixer and n.active: anim += 1
				var vis: bool = c.is_visible_in_tree() if (c is Node3D or c is CanvasItem) else true
				print("CENSO %-40s %-22s vis=%d nodos=%5d proc=%3d geo=%5d luces=%2d anim=%2d" % [String(holder.name).left(6) + "/" + String(c.name).left(33), (c.get_script().resource_path.get_file() if c.get_script() != null else c.get_class()).left(22), int(vis), all.size(), proc, geo, lights, anim])
		quit(0)
		return
	if OS.get_cmdline_user_args().has("hist"):
		var site = SITES[4]
		var p: Vector2 = site[1]
		game.world.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		for i in 240: await process_frame
		var h := {}
		var vals: Array[float] = []
		for i in 400:
			var t0 := Time.get_ticks_usec()
			await process_frame
			var d := (Time.get_ticks_usec() - t0) / 1000.0
			vals.append(d)
			var b := int(d)
			h[b] = h.get(b, 0) + 1
		vals.sort()
		var ks := h.keys(); ks.sort()
		print("HIST vsync=", DisplayServer.window_get_vsync_mode(), " fps_motor=", Engine.get_frames_per_second(), " mediana=%.2f p10=%.2f p90=%.2f" % [vals[200], vals[40], vals[360]])
		print("HIST ", ks.map(func(k): return "%dms:%d" % [k, h[k]]))
		quit(0)
		return
	if OS.get_cmdline_user_args().has("ab2"):
		var site = SITES[4]
		var p: Vector2 = site[1]
		game.world.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		for i in 240: await process_frame
		await _measure(vp, 60)
		var hud_nodes: Array = []
		for c in game.ui.get_children(): if c is CanvasItem and c.visible: hud_nodes.append(c)
		var tests := [
			["main pausado", func(): game.set_process(false), func(): game.set_process(true)],
			["ui sin refresh (solo HUD oculto)", func(): game.ui.visible = false, func(): game.ui.visible = true],
			["mundo sin sim", func(): game.world.playing = false, func(): game.world.playing = true],
		]
		for c in hud_nodes:
			tests.append(["ui hijo " + String(c.name) + (" [" + c.get_script().resource_path.get_file() + "]" if c.get_script() != null else ""), func(): c.visible = false, func(): c.visible = true])
		for t in tests:
			var t_on := 0.0; var t_off := 0.0
			for r in 6:
				t_on += (await _measure(vp, 12))[0]
				t[1].call()
				t_off += (await _measure(vp, 12))[0]
				t[2].call()
			print("AB2 %6.2f ms %s" % [(t_on - t_off) / 6.0, t[0]])
		quit(0)
		return
	if OS.get_cmdline_user_args().has("ab"):
		await _ab(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("cotas"):
		var site = SITES[4]
		var p: Vector2 = site[1]
		game.world.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		for i in 240: await process_frame
		for t in [["base", func(): pass, func(): pass],
				["main pausado", func(): game.set_process(false), func(): game.set_process(true)],
				["sin paisaje", func(): game.valley_renderer.visible = false, func(): game.valley_renderer.visible = true],
				["nada 3d", func(): game.cam.cull_mask = 0, func(): game.cam.cull_mask = 0xFFFFF],
				["sin hud", func(): game.ui.visible = false, func(): game.ui.visible = true],
				["base otra vez", func(): pass, func(): pass]]:
			t[1].call()
			var m: Array = await _measure(vp, 60)
			t[2].call()
			print("COTA %-14s ms=%.2f gpu=%.2f render_cpu=%.2f draws=%d objetos=%d" % [t[0], m[0], m[1], RenderingServer.viewport_get_measured_render_time_cpu(vp), m[2], Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
		quit(0)
		return
	if OS.get_cmdline_user_args().has("motor"):
		await _engine(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("cpu"):
		await _cpu(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("combo"):
		await _combo(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("luces"):
		await _light_groups(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("base"):
		await _base(game, vp)
		quit(0)
		return
	if OS.get_cmdline_user_args().has("barrido"):
		await _sweep(game, vp)
		quit(0)
		return
	var tot := 0.0
	for s in SITES:
		var p: Vector2 = s[1]
		var w = game.world
		w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		w.P.yaw = atan2(s[2].x - p.x, s[2].z - p.y)
		w.P.face = w.P.yaw
		w.P.vis_rot = w.P.yaw
		for i in 90: await process_frame # que se asiente LOD, flora y streaming
		get_meta("marca").take()
		var ms := 0.0; var proc := 0.0; var cpu := 0.0; var gpu := 0.0; var worst := 0.0
		const N := 120
		for i in N:
			var t0 := Time.get_ticks_usec()
			await process_frame
			var d := (Time.get_ticks_usec() - t0) / 1000.0
			ms += d; worst = maxf(worst, d)
			proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		tot += ms / N
		if "_pm_acc" in game and not game._pm_acc.is_empty():
			var acc: Dictionary = game._pm_acc
			var ks := acc.keys(); ks.sort_custom(func(x, y): return acc[x] > acc[y])
			var line := "SECC %s" % s[0]
			for k in ks.slice(0, 10): line += " | %s %.2f" % [k.left(22), acc[k] / 1000.0 / (N + 90)]
			print(line)
			acc.clear()
		if OS.get_cmdline_user_args().has("desglose"): _breakdown(game, s[0])
		if "wm_acc" in game.world and not game.world.wm_acc.is_empty():
			var acc: Dictionary = game.world.wm_acc
			var ks := acc.keys(); ks.sort_custom(func(x, y): return acc[x] > acc[y])
			var line := "SIM %s" % s[0]
			for k in ks.slice(0, 14): line += " | %s %.3f" % [k, acc[k] / 1000.0 / (N + 90)]
			print(line)
			acc.clear()
		var scripts: float = get_meta("marca").take()
		print("REAL %s %-7s scripts=%.2f render_cpu=%.2f gpu=%.2f -> fps_estimado=%.0f" % [tag, s[0], scripts, cpu / N, gpu / N, 1000.0 / maxf(scripts + cpu / N + 1.0, gpu / N)])
		print("REALX %s %-7s cpu_logica=%.2f render_cpu=%.2f gpu=%.2f -> fps_estimado=%.0f" % [tag, s[0], proc / N, cpu / N, gpu / N, 1000.0 / maxf(proc / N + cpu / N, gpu / N)])
		print("PERF %s %-7s ms=%.2f peor=%.1f proceso=%.2f render_cpu=%.2f gpu=%.2f draws=%d tris=%dk objetos=%d nodos=%d" % [tag, s[0], ms / N, worst, proc / N, cpu / N, gpu / N,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	print("PERF %s MEDIA ms=%.2f (%.0f fps)" % [tag, tot / SITES.size(), 1000.0 * SITES.size() / tot])
	quit(0)

## Triángulos y objetos visibles por rama (hijo de main y nieto), sin recorte por cámara: qué pesa en la escena.
func _breakdown(game: Node, site: String) -> void:
	var acc := {}
	for g in game.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree(): continue
		var tris := 0; var inst := 1
		var mesh: Mesh = null
		if g is MeshInstance3D: mesh = g.mesh
		elif g is MultiMeshInstance3D and g.multimesh != null:
			mesh = g.multimesh.mesh
			inst = g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
		if mesh == null: continue
		for i in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(i) if mesh is ArrayMesh and mesh.get_surface_count() < 64 else []
			if arr.is_empty(): continue
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
		var path := String(game.get_path_to(g)).split("/")
		var key := path[0] + ("/" + path[1] if path.size() > 2 else "")
		var e = acc.get(key, [0, 0, 0, 0])
		e[0] += 1; e[1] += tris * inst; e[2] += mesh.get_surface_count() * (1 if g is MultiMeshInstance3D else 1); e[3] += int(g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		acc[key] = e
	var keys := acc.keys()
	keys.sort_custom(func(a, b): return acc[a][1] > acc[b][1])
	for k in keys.slice(0, 22):
		print("DESGLOSE %s %-55s nodos=%5d tris=%7dk superficies=%5d sombra=%d" % [site, k, acc[k][0], acc[k][1] / 1000, acc[k][2], acc[k][3]])

func _measure(vp: RID, n: int) -> Array:
	var gpu := 0.0; var ms := 0.0
	for i in 8: await process_frame
	for i in n:
		var t0 := Time.get_ticks_usec()
		await process_frame
		ms += (Time.get_ticks_usec() - t0) / 1000.0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return [ms / n, gpu / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]

## Oculta cada rama visible (hijos de main y del paisaje) de una en una y mide cuánto baja el fotograma.
func _sweep(game: Node, vp: RID) -> void:
	var cands: Array[Node3D] = []
	for holder in [game, game.valley_renderer]:
		for c in holder.get_children():
			if c is Node3D and c.visible and c != game.valley_renderer and c != game.cam and not c is Light3D and not c.find_children("*", "GeometryInstance3D", true, false).is_empty(): cands.append(c)
	for site in [SITES[0], SITES[1], SITES[4]]:
		var p: Vector2 = site[1]
		var w = game.world
		w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
		for i in 90: await process_frame
		var base: Array = await _measure(vp, 30)
		print("BARRIDO %s base ms=%.1f gpu=%.1f draws=%d tris=%dk" % [site[0], base[0], base[1], base[2], base[3]])
		var res := []
		for c in cands:
			c.visible = false
			var m: Array = await _measure(vp, 20)
			c.visible = true
			res.append([base[0] - m[0], c, m])
		var ss: bool = game.sun.shadow_enabled
		game.ui.settings.shadows = 0
		var ms: Array = await _measure(vp, 20)
		game.ui.settings.shadows = 2
		res.append([base[0] - ms[0], game.sun, ms])
		res.sort_custom(func(a, b): return a[0] > b[0])
		for r in res.slice(0, 14):
			print("BARRIDO %s -%5.1f ms  draws=%5d tris=%5dk  %s" % [site[0], r[0], base[2] - r[2][2], base[3] - r[2][3], String(game.get_path_to(r[1]))])

## Dentro de una rama: agrupa sus geometrías por tipo (nombre sin números, malla compartida o capa de sombra) y las
## oculta por grupos para ver cuál pesa.
func _groups(game: Node, vp: RID, branch: Node) -> void:
	var groups := {}
	for g in branch.find_children("*", "GeometryInstance3D", true, false):
		if not g.visible: continue
		var k := String(g.get_parent().name).rstrip("0123456789@_") + "/" + String(g.name).rstrip("0123456789@_")
		if g is MultiMeshInstance3D: k += " mm"
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: k += " SOLO_SOMBRA"
		k += " rango=%d-%d" % [g.visibility_range_begin, g.visibility_range_end]
		if not groups.has(k): groups[k] = []
		groups[k].append(g)
	print("GRUPOS ", groups.size(), " en ", branch.name)
	for site in [SITES[0], SITES[4]]:
		var p: Vector2 = site[1]
		var w = game.world
		w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
		for i in 90: await process_frame
		var base: Array = await _measure(vp, 30)
		print("GRUPOS %s base ms=%.1f draws=%d tris=%dk" % [site[0], base[0], base[2], base[3]])
		var res := []
		for k in groups:
			for g in groups[k]: g.visible = false
			var m: Array = await _measure(vp, 14)
			for g in groups[k]: g.visible = true
			res.append([base[0] - m[0], k, base[2] - m[2], base[3] - m[3], groups[k].size()])
		res.sort_custom(func(a, b): return a[0] > b[0])
		for r in res.slice(0, 14): print("GRUPOS %s -%5.1f ms draws=%5d tris=%5dk n=%4d %s" % [site[0], r[0], r[2], r[3], r[4], r[1]])

## Lo que no es una rama: entorno (brillo, niebla, cielo), terreno y paisaje entero.
func _base(game: Node, vp: RID) -> void:
	var env: Environment = game.env
	var site = SITES[0]
	var p: Vector2 = site[1]
	var w = game.world
	w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
	w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
	for i in 90: await process_frame
	var tests := [
		["base", func(): pass, func(): pass],
		["sin brillo", func(): env.glow_enabled = false, func(): env.glow_enabled = true],
		["sin niebla", func(): env.fog_enabled = false, func(): env.fog_enabled = true],
		["sin ajustes", func(): env.adjustment_enabled = false, func(): env.adjustment_enabled = true],
		["cielo plano", func(): env.background_mode = Environment.BG_COLOR, func(): env.background_mode = Environment.BG_SKY],
		["sin taa", func(): root.use_taa = false, func(): root.use_taa = true],
		["escala 0.5", func(): root.scaling_3d_scale = 0.5, func(): root.scaling_3d_scale = 1.0],
		["terreno plano", func(): _terrain_mat(game, true), func(): _terrain_mat(game, false)],
		["hierba fuera", func(): _hide(game, "PaisajePlantaUno/HierbaDelValle", true), func(): _hide(game, "PaisajePlantaUno/HierbaDelValle", false)],
		["escala 0.85", func(): root.scaling_3d_scale = 0.85, func(): root.scaling_3d_scale = 1.0],
		["escala 0.7", func(): root.scaling_3d_scale = 0.7, func(): root.scaling_3d_scale = 1.0],
		["-grassy_valley", func(): _tparam(game, "grassy_valley", false), func(): _tparam(game, "grassy_valley", true)],
		["-meadow_floor_detail", func(): _tparam(game, "meadow_floor_detail", false), func(): _tparam(game, "meadow_floor_detail", true)],
		["-floor_grain_v2", func(): _tparam(game, "floor_grain_v2", false), func(): _tparam(game, "floor_grain_v2", true)],
		["-forage_moss_layer", func(): _tparam(game, "forage_moss_layer", false), func(): _tparam(game, "forage_moss_layer", true)],
		["-far_mountains", func(): _tparam(game, "far_mountains", false), func(): _tparam(game, "far_mountains", true)],
		["-bear_den_blend", func(): _tparam(game, "bear_den_blend", false), func(): _tparam(game, "bear_den_blend", true)],
		["-plunge_wet", func(): _tparam(game, "plunge_wet", false), func(): _tparam(game, "plunge_wet", true)],
		["-ravine_polished", func(): _tparam(game, "ravine_polished", false), func(): _tparam(game, "ravine_polished", true)],
		["-levante_trail_enabled", func(): _tparam(game, "levante_trail_enabled", false), func(): _tparam(game, "levante_trail_enabled", true)],
		["-north_sculpted", func(): _tparam(game, "north_sculpted", false), func(): _tparam(game, "north_sculpted", true)],
		["-east_coast", func(): _tparam(game, "east_coast", false), func(): _tparam(game, "east_coast", true)],
		["sin luces extra", func(): _lights(game, false), func(): _lights(game, true)],
		["sin paisaje", func(): game.valley_renderer.visible = false, func(): game.valley_renderer.visible = true],
		["nada 3d", func(): game.cam.cull_mask = 0, func(): game.cam.cull_mask = 0xFFFFF],
	]
	for t in tests:
		t[1].call()
		var m: Array = await _measure(vp, 24)
		t[2].call()
		print("BASE %-16s ms=%.1f gpu=%.1f draws=%d tris=%dk" % [t[0], m[0], m[1], m[2], m[3]])

var _saved_mats := {}
func _terrain_mat(game: Node, plain: bool) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.4, .45, .3)
	for c in game.valley_renderer.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("@MeshInstance3D"):
			if plain: _saved_mats[c] = c.material_override; c.material_override = m
			else: c.material_override = _saved_mats.get(c)

func _hide(game: Node, path: String, h: bool) -> void:
	var n := game.get_node_or_null(path)
	if n != null: n.visible = not h

var _tsaved := {}
func _tparam(game: Node, u: String, on: bool) -> void:
	for c in game.valley_renderer.get_children():
		if c is MeshInstance3D and c.material_override is ShaderMaterial:
			var m: ShaderMaterial = c.material_override
			if not on: _tsaved[u] = m.get_shader_parameter(u); m.set_shader_parameter(u, false)
			else: m.set_shader_parameter(u, _tsaved.get(u, false))
			return

var _lsaved := []
func _lights(game: Node, on: bool) -> void:
	if not on:
		_lsaved.clear()
		var by := {}
		for l in game.find_children("*", "Light3D", true, false):
			if l is DirectionalLight3D or not l.is_visible_in_tree(): continue
			_lsaved.append(l); l.visible = false
			var k := String(game.get_path_to(l)).split("/")[0] + (" sombra" if l.shadow_enabled else "")
			by[k] = by.get(k, 0) + 1
		print("BASE luces visibles=", _lsaved.size(), " ", by)
	else:
		for l in _lsaved: l.visible = true

## Cada grupo de luces (no el sol) por separado, en el inicio y junto a la casa: qué cuesta cada una.
func _light_groups(game: Node, vp: RID) -> void:
	for site in [SITES[0], SITES[1]]:
		var p: Vector2 = site[1]
		var w = game.world
		w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
		for i in 90: await process_frame
		var groups := {}
		for l in game.find_children("*", "Light3D", true, false):
			if l is DirectionalLight3D or not l.is_visible_in_tree(): continue
			var k := String(game.get_path_to(l.get_parent())) + (" (sombra)" if l.shadow_enabled else "")
			if not groups.has(k): groups[k] = []
			groups[k].append(l)
		var base: Array = await _measure(vp, 30)
		print("LUCES %s base ms=%.1f" % [site[0], base[0]])
		for k in groups:
			for l in groups[k]: l.visible = false
			var m: Array = await _measure(vp, 20)
			for l in groups[k]: l.visible = true
			var l0: Light3D = groups[k][0]
			print("LUCES %s -%5.1f ms n=%d %s a %.0f m rango=%.1f" % [site[0], base[0] - m[0], groups[k].size(), k, l0.global_position.distance_to(game.cam.global_position), l0.get("omni_range") if l0 is OmniLight3D else l0.get("spot_range")])

## Palancas acumuladas (cada una se suma a las anteriores) en tres sitios.
func _combo(game: Node, vp: RID) -> void:
	var lv: Node = game.get_node("PaisajePlantaUno/LaderasVivas")
	var steps := [
		["actual", func(): pass],
		["sin hud", func(): game.hud.visible = false],
		["hud otra vez", func(): game.hud.visible = true],
		["sombra 2 cortes", func(): game.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS],
		["copas sin sombra >0", func():
			for g in lv.find_children("*", "GeometryInstance3D", true, false):
				if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: g.visible = false],
		["bosque hasta 380 m", func():
			for g in lv.find_children("*", "GeometryInstance3D", true, false):
				if g.visibility_range_end > 380.0: g.visibility_range_end = 380.0],
		["bosque hasta 280 m", func():
			for g in lv.find_children("*", "GeometryInstance3D", true, false):
				if g.visibility_range_end > 280.0: g.visibility_range_end = 280.0],
		["escala 0.8", func(): root.scaling_3d_scale = 0.8],
		["escala 0.7", func(): root.scaling_3d_scale = 0.7],
		["sin sombras", func(): game.sun.shadow_enabled = false; game.ui.settings.shadows = 0],
	]
	var sites := [SITES[0], SITES[2], SITES[4]]
	var res := {}
	for st in steps:
		st[1].call()
		var line := "COMBO %-20s" % st[0]
		for site in sites:
			var p: Vector2 = site[1]
			var w = game.world
			w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
			w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
			for i in 30: await process_frame
			var m: Array = await _measure(vp, 24)
			line += " %s=%.1f" % [site[0], m[0]]
		print(line)

## CPU: pausa (process_mode desactivado) cada nodo con script que tenga _process/_physics_process, de uno en uno.
func _cpu(game: Node, vp: RID) -> void:
	var cands: Array[Node] = []
	for n in game.find_children("*", "", true, false):
		var sc = n.get_script()
		if sc == null: continue
		if not (n.is_processing() or n.is_physics_processing()): continue
		cands.append(n)
	print("CPU nodos con _process: ", cands.size())
	for site in [SITES[0], SITES[4]]:
		var p: Vector2 = site[1]
		var w = game.world
		w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
		w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
		for i in 60: await process_frame
		var base: Array = await _measure(vp, 40)
		print("CPU %s base ms=%.2f gpu=%.2f" % [site[0], base[0], base[1]])
		var res := []
		for n in cands:
			if not is_instance_valid(n) or n == game: continue
			var was := n.process_mode
			n.process_mode = Node.PROCESS_MODE_DISABLED
			var m: Array = await _measure(vp, 16)
			n.process_mode = was
			res.append([base[0] - m[0], String(game.get_path_to(n)) + " (" + String(n.get_script().resource_path.get_file()) + ")"])
		res.sort_custom(func(a, b): return a[0] > b[0])
		for r in res.slice(0, 18): print("CPU %s -%5.2f ms %s" % [site[0], r[0], r[1]])

## Motor: animaciones, muelles, partículas, física. Cada prueba se deshace antes de la siguiente.
func _engine(game: Node, vp: RID) -> void:
	var site = SITES[4]
	var p: Vector2 = site[1]
	var w = game.world
	w.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
	w.P.yaw = atan2(site[2].x - p.x, site[2].z - p.y); w.P.face = w.P.yaw; w.P.vis_rot = w.P.yaw
	for i in 240: await process_frame
	var kinds := ["AnimationMixer", "SkeletonModifier3D", "GPUParticles3D", "CPUParticles3D", "Skeleton3D", "AudioStreamPlayer3D", "Area3D", "PhysicsBody3D", "VisibleOnScreenNotifier3D", "Label3D", "Decal", "ReflectionProbe"]
	var base: Array = await _measure(vp, 60)
	print("MOTOR base ms=%.2f gpu=%.2f fisica=%.2f nodos=%d" % [base[0], base[1], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	for k in kinds:
		var ns := game.get_tree().root.find_children("*", k, true, false)
		var saved := []
		for n in ns:
			saved.append(n.process_mode)
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is AnimationMixer: n.active = false
		var m: Array = await _measure(vp, 40)
		for i in ns.size():
			ns[i].process_mode = saved[i]
			if ns[i] is AnimationMixer: ns[i].active = true
		print("MOTOR %-26s n=%4d -%5.2f ms" % [k, ns.size(), base[0] - m[0]])
	var all := game.get_tree().root.find_children("*", "", true, false)
	var cnt := {}
	for n in all: cnt[n.get_class()] = cnt.get(n.get_class(), 0) + 1
	var ks := cnt.keys(); ks.sort_custom(func(a, b): return cnt[a] > cnt[b])
	var line := "MOTOR clases:"
	for k in ks.slice(0, 14): line += " %s=%d" % [k, cnt[k]]
	print(line)

## A/B intercalado (encendido, apagado, encendido…) para que la deriva no se cuele: pausa cada rama entera
## (process_mode en el subárbol: scripts, animaciones y esqueletos de debajo).
func _ab(game: Node, vp: RID) -> void:
	var site = SITES[4]
	var p: Vector2 = site[1]
	game.world.P.pos = Vector3(p.x, Land.ground(p.x, p.y) + 0.1, p.y)
	for i in 240: await process_frame
	var cands: Array[Node] = []
	for holder in [game, game.valley_renderer]:
		for c in holder.get_children():
			if c == game.valley_renderer or c == game.cam: continue
			if c.find_children("*", "", true, false).size() > 0 or c.get_script() != null: cands.append(c)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("solo="):
			cands.clear()
			for nm in a.substr(5).split(","): if game.get_node_or_null(nm) != null: cands.append(game.get_node(nm))
	await _measure(vp, 60) # ronda de calentamiento que no cuenta
	var res := []
	for c in cands:
		var was := c.process_mode
		var on := 0.0; var off := 0.0
		for r in 6:
			var a: Array = await _measure(vp, 12)
			on += a[0]
			c.process_mode = Node.PROCESS_MODE_DISABLED
			var b: Array = await _measure(vp, 12)
			off += b[0]
			c.process_mode = was
		var desc := String(game.get_path_to(c))
		if c.get_script() != null: desc += " [" + c.get_script().resource_path.get_file() + "]"
		var kids := c.get_children().slice(0, 4).map(func(k): return String(k.name) + ("[" + k.get_script().resource_path.get_file() + "]" if k.get_script() != null else ""))
		desc += " hijos=" + str(c.get_child_count()) + " " + ",".join(kids) + " subarbol=" + str(c.find_children("*", "", true, false).size())
		res.append([(on - off) / 6.0, desc])
	res.sort_custom(func(x, y): return x[0] > y[0])
	for r in res.slice(0, 20): print("AB %6.2f ms %s" % [r[0], r[1]])
