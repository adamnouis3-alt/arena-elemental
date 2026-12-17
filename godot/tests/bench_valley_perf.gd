extends SceneTree
## Perfil de rendimiento de Planta 1 (antes/después). Misma ruta fija que bench_valley_walk.gd
## más la Pradera de la Loma (vacas, ovejas, cabras) y una vista fija.
## GPU: --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080
##      --script res://tests/bench_valley_perf.gd -- --valle [--perf-sondeo]
## --perf-sondeo: en un punto fijo apaga por turnos el _process de cada script y mide cuánto baja.
const Land := preload("res://landscape/valley_data.gd")
const DURATION := 6.0
const LEGS := [
	["vado", Vector2(7.5, 328.), Vector2(7.5, 289.)],
	["senda", Vector2(-118., 153.), Vector2(-149., 149.)],
	["barranco", Vector2(-117.2645, -405.4015), Vector2(-122., -390.)],
	["pradera", Vector2(14., 352.), Vector2(46., 330.)],
]

class Walker extends "res://scripts/game/main.gd":
	var walk := false
	var goal := Vector2.ZERO
	var logic_ms := 0.

	func _process(delta: float) -> void:
		var tick := Time.get_ticks_usec()
		super._process(delta)
		logic_ms = float(Time.get_ticks_usec()-tick)*.001

	func _read_keys() -> void:
		var p = world.P
		var heading := goal - Vector2(p.pos.x, p.pos.z)
		if walk and heading.length_squared() > 1.:
			p.yaw = atan2(heading.x, heading.y)
		world.input = {
			"fw": 1.0 if walk and heading.length_squared() > 1. else 0.0,
			"st": 0.0, "run": false, "up": false, "down": false,
			"crouch": false, "guard": false, "use": false, "atk": false,
		}

var game

func _initialize() -> void:
	call_deferred("run")

var _vsync_warned := false
func experiments(args: PackedStringArray) -> void:
	# Experimentos de diagnóstico (no son ajustes del juego). Se reaplican cada fotograma.
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		if not _vsync_warned: print("PERF_AVISO vsync=", DisplayServer.window_get_vsync_mode(), " max_fps=", Engine.max_fps, " (se fuerza a 0)")
		_vsync_warned = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if args.has("--perf-sin-sombras"): game.sun.shadow_enabled = false
	if args.has("--perf-escala50"): root.scaling_3d_scale = .5
	if args.has("--perf-sin-post"):
		game.env.ssao_enabled = false
		root.use_taa = false
	if args.has("--perf-sin-paisaje"): game.valley_renderer.visible = false

func run() -> void:
	var args := OS.get_cmdline_user_args()
	game = load("res://scenes/main.tscn").instantiate()
	game.set_script(Walker)
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.arrival_t = -1.
	game._apply_valley_light(0)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	root.content_scale_size = Vector2i(1920,1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.scaling_3d_scale = 1.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	print("PERF display=", DisplayServer.get_name(), " physics_hz=", Engine.physics_ticks_per_second)
	var all := PackedFloat64Array()
	for leg in LEGS:
		var only := OS.get_environment("PERF_TRAMO") if OS.get_environment("PERF_TRAMO") != "" else "pradera"
		if args.has("--perf-solo-sondeo") and leg[0] != only: continue
		var start: Vector2 = leg[1]
		var goal: Vector2 = leg[2]
		var p = game.world.P
		game.walk = false
		game.goal = goal
		p.pos = Vector3(start.x, Land.ground(start.x, start.y) + .065, start.y)
		p.vel = Vector3.ZERO
		p.pitch = .08
		p.yaw = atan2(goal.x - start.x, goal.y - start.y)
		for frame in range(120):
			await process_frame
			experiments(args)
		game.walk = true
		var m := {"ms": PackedFloat64Array(), "gpu": PackedFloat64Array(), "cpu": PackedFloat64Array(),
			"proc": PackedFloat64Array(), "phys": PackedFloat64Array(), "logic": PackedFloat64Array(),
			"draw": PackedFloat64Array(), "prims": PackedFloat64Array(), "sdraw": PackedFloat64Array(),
			"sprims": PackedFloat64Array(), "objs": PackedFloat64Array(), "nodes": PackedFloat64Array()}
		var elapsed := 0.
		var stamp := Time.get_ticks_usec()
		var n := 0
		while elapsed < DURATION:
			await process_frame
			experiments(args)
			var now := Time.get_ticks_usec()
			elapsed += minf(.05, root.get_process_delta_time())
			m.ms.append(float(now - stamp) / 1000.)
			stamp = now
			n += 1
			if n % 3 == 0:
				m.gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				m.cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid)+RenderingServer.get_frame_setup_time_cpu())
				m.proc.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.)
				m.phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
				m.logic.append(game.logic_ms)
				m.draw.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
				m.prims.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
				m.sdraw.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
				m.sprims.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
				m.objs.append(Performance.get_monitor(Performance.OBJECT_COUNT))
				m.nodes.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		all.append_array(m.ms)
		report(leg[0], m.ms)
		print("PERF_DETALLE %s gpu_ms=%.2f cpu_render_ms=%.2f process_ms=%.2f physics_ms=%.2f main_ms=%.2f draw=%d prims=%d sombra_draw=%d sombra_prims=%d objetos=%d nodos=%d" % [
			leg[0], med(m.gpu), med(m.cpu), med(m.proc), med(m.phys), med(m.logic), int(med(m.draw)), int(med(m.prims)),
			int(med(m.sdraw)), int(med(m.sprims)), int(med(m.objs)), int(med(m.nodes))])
	report("total", all)
	print("PERF_VRAM texturas_mb=%.0f buffers_mb=%.0f" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)/1048576.])
	if args.has("--perf-sondeo"):
		await probe()
	if args.has("--perf-gpu"):
		await probe_gpu()
	if args.has("--perf-sombras"):
		await probe_shadows()
	quit(0)

## Agrupa los nodos que procesan (por script o por clase) y mide su coste apagándolos y
## encendiéndolos por turnos (A/B intercalado, mediana) para no confundir ruido con ahorro.
func probe() -> void:
	game.walk = false
	var groups := {}
	for node in root.find_children("*", "", true, false):
		if node == game: continue
		var key := ""
		if node is AnimationMixer:
			if node.active: key = "clase:" + node.get_class()
		elif node is SkeletonModifier3D:
			if node.active: key = "clase:SkeletonModifier3D:" + str(node.get_parent().get_parent().name if node.get_parent().get_parent() else "")
		elif node.is_processing() or node.is_physics_processing():
			var s: Script = node.get_script()
			key = s.resource_path if s != null and s.resource_path != "" else node.get_class()
		if key == "": continue
		if not groups.has(key): groups[key] = []
		groups[key].append(node)
	groups["@ui_oculta"] = [game.ui]
	groups["@paisaje_oculto"] = [game.valley_renderer]
	groups["@main_process"] = [game]
	print("PERF_SONDEO grupos=", groups.size())
	var results := []
	for key in groups:
		var on := PackedFloat64Array()
		var off := PackedFloat64Array()
		var fon := PackedFloat64Array()
		var foff := PackedFloat64Array()
		for rep in 4:
			on.append(await sample_proc(24)); fon.append(_frame_med)
			toggle(groups[key], false)
			off.append(await sample_proc(24)); foff.append(_frame_med)
			toggle(groups[key], true)
		results.append([med(on) - med(off), key, groups[key].size(), med(fon) - med(foff)])
	results.sort_custom(func(a, b): return a[0] > b[0])
	for r in results:
		print("PERF_SONDEO ahorro_ms=%.3f fotograma_ms=%.3f nodos=%d %s" % [r[0], r[3], r[2], r[1]])

## Coste de GPU de cada hijo del paisaje (y de los nietos con más primitivas), ocultándolo por turnos.
func probe_gpu() -> void:
	game.walk = false
	var rid := root.get_viewport_rid()
	var cands := []
	for c in game.valley_renderer.get_children():
		if c is Node3D and c.visible: cands.append(c)
	for c in game.get_children():
		if c is Node3D and c.visible and c != game.valley_renderer: cands.append(c)
	var res := []
	for c in cands:
		if not is_instance_valid(c): continue
		var on := PackedFloat64Array(); var off := PackedFloat64Array()
		var pon := 0.; var poff := 0.
		for rep in 2:
			on.append(await gpu_med(rid, 16)); pon = _prims
			if not is_instance_valid(c): break
			c.visible = false
			off.append(await gpu_med(rid, 16)); poff = _prims
			if not is_instance_valid(c): break
			c.visible = true
		if off.is_empty(): continue
		var info: String = c.get_class()
		if c is GeometryInstance3D:
			var mat: Material = c.material_override
			if mat == null and c is MeshInstance3D and c.mesh != null and c.mesh.get_surface_count() > 0: mat = c.mesh.surface_get_material(0)
			if mat is ShaderMaterial and mat.shader != null: info += " shader=" + mat.shader.resource_path.get_file()
			info += " aabb=" + str(c.get_aabb().size.round())
		elif c.get_child_count() > 0 and c.get_child_count() < 20:
			var kinds := {}
			for d in c.find_children("*", "", true, false):
				var k: String = d.get_class() + ("/" + d.get_script().resource_path.get_file() if d.get_script() else "")
				kinds[k] = kinds.get(k, 0) + 1
			info += " " + str(kinds).left(300)
		if c.get_script(): info += " script=" + c.get_script().resource_path.get_file()
		res.append([med(on) - med(off), pon - poff, c.name, info, c.get_child_count()])
	res.sort_custom(func(a, b): return a[0] > b[0])
	for r in res.slice(0, 40):
		print("PERF_GPU ahorro_gpu_ms=%.3f prims=%d %s (%s, hijos=%d)" % r)

## Qué grupos llenan el mapa de sombras: apaga cast_shadow por grupo (prefijo del nombre).
func probe_shadows() -> void:
	game.walk = false
	var rid := root.get_viewport_rid()
	var groups := {}
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not g.is_visible_in_tree(): continue
		var a: Node = g
		var chain := []
		while a != null and a != game.valley_renderer and a != game:
			chain.push_front(String(a.name).rstrip("0123456789_@").left(28))
			a = a.get_parent()
		var key := "/".join(chain.slice(0, 2))
		if not groups.has(key): groups[key] = []
		groups[key].append([g, g.cast_shadow])
	var res := []
	for key in groups:
		var on := await gpu_med(rid, 12); var son := RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		for e in groups[key]: if is_instance_valid(e[0]): e[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var off := await gpu_med(rid, 12); var soff := RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		for e in groups[key]: if is_instance_valid(e[0]): e[0].cast_shadow = e[1]
		res.append([son - soff, on - off, groups[key].size(), key])
	res.sort_custom(func(a, b): return a[0] > b[0])
	for r in res.slice(0, 25):
		print("PERF_SOMBRA prims=%d gpu_ms=%.3f nodos=%d %s" % r)

var _prims := 0.
func gpu_med(rid: RID, frames: int) -> float:
	var v := PackedFloat64Array()
	for i in 3: await process_frame
	for i in frames:
		await process_frame
		v.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	_prims = RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) + RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	return med(v)

func toggle(nodes: Array, on: bool) -> void:
	for node in nodes:
		if not is_instance_valid(node): continue
		if node == game.ui or node == game.valley_renderer:
			node.visible = on
		elif node is AnimationMixer or node is SkeletonModifier3D:
			node.active = on
		else:
			node.set_process(on); node.set_physics_process(on)

var _frame_med := 0.
func sample_proc(frames: int) -> float:
	var v := PackedFloat64Array()
	var f := PackedFloat64Array()
	for i in 4: await process_frame
	var stamp := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		f.append((now - stamp) * .001)
		stamp = now
		v.append((Performance.get_monitor(Performance.TIME_PROCESS)+Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))*1000.)
	_frame_med = med(f)
	return med(v)

func report(label: String, ms: PackedFloat64Array) -> void:
	ms = ms.duplicate()
	ms.sort()
	var k := maxi(1, ceili(ms.size() * .01))
	var worst := 0.
	var sum := 0.
	for x in ms: sum += x
	for i in range(ms.size() - k, ms.size()):
		worst += ms[i]
	print("PERF_STATS %s frames=%d avg_fps=%.1f p50_ms=%.2f p95_ms=%.2f one_percent_low_fps=%.1f" % [
		label, ms.size(), 1000.*ms.size()/maxf(.001,sum), ms[floori((ms.size() - 1) * .50)], ms[floori((ms.size() - 1) * .95)], 1000. * k / maxf(.001, worst)])

func med(values: PackedFloat64Array) -> float:
	if values.is_empty(): return 0.
	values = values.duplicate()
	values.sort()
	return values[values.size()>>1]
