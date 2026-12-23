extends SceneTree
## Coste de cada clima en el valle (ms de GPU y de CPU de render, y del script del clima) a 2560×1440 con el lanzador real:
## godot --rendering-method forward_plus --rendering-driver vulkan --path . --script res://tests/perf_clima.gd -- --valle [climas=a,b] [--sin-clima]
const Land := preload("res://landscape/valley_data.gd")
const Weather := preload("res://scripts/sim/weather.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var kinds := ["clear", "rain", "storm", "snow", "blizzard", "fog", "sand", "tornado", "aurora"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("climas="): kinds = Array(a.trim_prefix("climas=").split(","))
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.scaling_3d_scale = minf(2.0, sqrt(3686400.0 / float(root.size.x * root.size.y)))
	var w = game.world
	w.P.adm.god = true
	w.set_meta("wx_fixed", true)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for q in 200: await process_frame
	for k in kinds:
		Weather.reset(w)
		w.day_t = .5
		Weather.force(w, k)
		var wx: Dictionary = Weather.state(w)
		if k in ["rain", "snow"]: wx.w = 1.0
		if k in ["snow", "blizzard"]: wx.snow_acc = 1.0; wx.ice = 1.0
		if k in ["rain", "storm", "tornado"]: wx.wet_acc = 1.0
		if game.valley_weather != null: game.valley_weather.instant = true
		for q in 60: await process_frame
		var g: Array[float] = []; var c: Array[float] = []; var s: Array[float] = []
		for q in 120:
			await process_frame
			g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			c.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
			if game.valley_weather != null:
				var t := Time.get_ticks_usec()
				game.valley_weather.apply(0.0)
				s.append((Time.get_ticks_usec() - t) / 1000.0)
			else: s.append(0.0)
		g.sort(); c.sort(); s.sort()
		print("PERF_CLIMA %-9s gpu=%.2f p90=%.2f cpu=%.2f script=%.2f fps_gpu=%d" % [k, g[60], g[108], c[60], s[60], int(1000.0 / maxf(g[60], .01))])
	quit(0)
