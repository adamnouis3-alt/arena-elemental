extends SceneTree
## GPU run: --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080
##          --script res://tests/bench_valley_walk.gd -- --valle
## Headless smoke: --headless --fixed-fps 60 --script ... -- --valle
const Land := preload("res://landscape/valley_data.gd")
const DURATION := 6.0
const LEGS := [
	["vado", Vector2(7.5, 328.), Vector2(7.5, 289.)],
	["senda", Vector2(-118., 153.), Vector2(-149., 149.)],
	["barranco", Vector2(-117.2645, -405.4015), Vector2(-122., -390.)],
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

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not Land.requested():
		push_error("La prueba requiere -- --valle")
		quit(2)
		return
	var headless := DisplayServer.get_name() == "headless"
	# Solo para un compositor Wayland de prueba dedicado y sin otros clientes.
	# Sin teclado físico, el foco de Godot no indica si la superficie está visible.
	var isolated := DisplayServer.get_name() == "Wayland" and OS.get_environment("ARENA_BENCH_ISOLATED") == "1"
	var game = load("res://scenes/main.tscn").instantiate()
	game.set_script(Walker)
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.arrival_t = -1.
	game._apply_valley_light(0)
	if OS.get_cmdline_user_args().has("--bench-luz-base"):
		game.env.ambient_light_energy = .55
		game.env.ssao_radius = 1.6
		game.env.ssao_intensity = 1.1
		game.sun.shadow_normal_bias = 1.0
		game.sun.directional_shadow_blend_splits = false
	var measured := not headless and OS.get_cmdline_user_args().has("--bench-medidores")
	var rid := root.get_viewport_rid()
	if measured: RenderingServer.viewport_set_measure_render_time(rid,true)
	if not headless:
		root.content_scale_size = Vector2i(1920,1080)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		root.scaling_3d_scale = 1.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		OS.low_processor_usage_mode = false
	print("VALLE_BENCH display=", DisplayServer.get_name(), " viewport=", root.get_visible_rect().size,
		" aislado=", isolated, " taa=", root.use_taa, " render=", root.get_texture().get_size() if not headless else Vector2.ZERO)
	var all := PackedFloat64Array()
	var ok := true
	var whole_run_focused := true
	var legs:=LEGS
	if OS.get_cmdline_user_args().has("--bench-pradera"):
		legs=[["pradera",Vector2(103.,406.),Vector2(105.,369.)]]
	for leg in legs:
		if OS.get_cmdline_user_args().has("--bench-senda") and leg[0]!="senda": continue
		var start: Vector2 = leg[1]
		var goal: Vector2 = leg[2]
		var p = game.world.P
		game.walk = false
		game.goal = goal
		p.pos = Vector3(start.x, Land.ground(start.x, start.y) + .065, start.y)
		p.vel = Vector3.ZERO
		p.pitch = .08
		p.yaw = atan2(goal.x - start.x, goal.y - start.y)
		for frame in range(90 if not headless else 12):
			await process_frame
		game.walk = true
		var samples := PackedFloat64Array()
		var cpu_render := PackedFloat64Array()
		var gpu_render := PackedFloat64Array()
		var logic := PackedFloat64Array()
		var draw := PackedFloat64Array()
		var shadow := PackedFloat64Array()
		var elapsed := 0.
		var lost_focus := false
		var pipe := pipeline_counts() if not headless else Vector3i.ZERO
		var stamp := Time.get_ticks_usec()
		while elapsed < DURATION:
			await process_frame
			# ui_root vuelve a aplicar «VSync» de los ajustes tras empezar: sin esto la medida queda a 60 Hz.
			if not headless and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			var now := Time.get_ticks_usec()
			var frame_delta := root.get_process_delta_time()
			elapsed += minf(.05, frame_delta)
			var ms := float(now - stamp) / 1000.
			samples.append(ms)
			if measured and samples.size()%5==0:
				cpu_render.append(RenderingServer.viewport_get_measured_render_time_cpu(rid)+RenderingServer.get_frame_setup_time_cpu())
				gpu_render.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				logic.append(game.logic_ms)
				draw.append(float(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))
				shadow.append(float(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)))
			if not headless:
				lost_focus = lost_focus or (not isolated and not root.has_focus())
				var next := pipeline_counts()
				if ms > 45.:
					print("VALLE_BENCH_SPIKE ", leg[0], " ms=", snappedf(ms, .1),
						" pipelines=", next - pipe, " focused=", root.has_focus(), " pos=", p.pos)
				pipe = next
			stamp = now
		var moved := start.distance_to(Vector2(p.pos.x, p.pos.z))
		print("VALLE_BENCH_MOVE ", leg[0], " metres=", snappedf(moved, .01))
		ok = ok and moved >= 8. and samples.size() >= 60
		if not headless:
			if lost_focus:
				whole_run_focused = false
				print("VALLE_BENCH_INVALID ", leg[0], " ventana sin foco")
			else:
				all.append_array(samples)
				report(leg[0], samples)
				if measured and not gpu_render.is_empty():
					print("VALLE_BENCH_MEDIDORES %s gpu_ms=%.2f cpu_render_ms=%.2f juego_ms=%.2f draw=%d sombra_primitivas=%d" % [
						leg[0],median(gpu_render),median(cpu_render),median(logic),int(median(draw)),int(median(shadow))])
	if not headless and whole_run_focused:
		report("total", all)
	ok = ok and whole_run_focused
	quit(0 if ok else 1)

func pipeline_counts() -> Vector3i:
	return Vector3i(
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION))

func report(label: String, ms: PackedFloat64Array) -> void:
	ms.sort()
	var k := maxi(1, ceili(ms.size() * .01))
	var worst := 0.
	for i in range(ms.size() - k, ms.size()):
		worst += ms[i]
	print("VALLE_BENCH_STATS %s frames=%d p50_ms=%.2f p95_ms=%.2f one_percent_low_fps=%.1f" % [
		label, ms.size(), ms[floori((ms.size() - 1) * .50)], ms[floori((ms.size() - 1) * .95)], 1000. * k / maxf(.001, worst)])


func median(values: PackedFloat64Array) -> float:
	values.sort()
	return values[values.size()>>1]
