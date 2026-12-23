extends SceneTree
## Tirones al jugar: anda por el valle y cambia de clima; apunta los fotogramas largos y qué los gastó (el lanzador real y -- --valle).
const Weather := preload("res://scripts/sim/weather.gd")
const KINDS := ["clear", "hail", "snow", "blizzard", "sand", "heat", "aurora", "storm", "tornado", "clear"]
class Marca extends Node: # la primera y la última de los _process: lo que gastan todos los scripts
	var t := 0
	func _process(_d: float) -> void: t = Time.get_ticks_usec()

var secs := 3.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var quieto := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("segs="): secs = float(a.trim_prefix("segs="))
		if a == "quieto": quieto = true
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var w = game.world
	w.P.adm.god = true
	w.set_meta("wx_fixed", true) # sin el cambio de cada hora
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var m0 := Marca.new(); m0.process_priority = -100000; root.add_child(m0)
	var m1 := Marca.new(); m1.process_priority = 100000; root.add_child(m1)
	var fase := "inicio"
	var orden: Array = [["inicio", "", 12.0]]
	for k in KINDS: orden.append([k, k, secs])
	for paso in orden:
		if paso[1] != "": w.day_t = .5; Weather.force(w, paso[1])
		fase = paso[0]
		var fr: Array[float] = []
		var largos := []
		var t0 := Time.get_ticks_usec()
		var last := t0
		while Time.get_ticks_usec() - t0 < float(paso[2]) * 1e6:
			if not quieto: w.P.pos += Vector3(sin(w.day_t * 4000.0), 0, cos(w.day_t * 4000.0)) * .05
			await process_frame
			var n := Time.get_ticks_usec()
			var ms := (n - last) / 1000.0
			last = n
			fr.append(ms)
			if ms > 90.0: largos.append("%.1fs:%dms(scripts %d, cpu %d, gpu %d, foco %s)" % [(n - t0) / 1e6, int(ms), (m1.t - m0.t) / 1000, int(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()), int(RenderingServer.viewport_get_measured_render_time_gpu(vp)), DisplayServer.window_is_focused()])
		fr.sort()
		print("TIRON %-9s n=%d med=%.1f p99=%.1f max=%.1f largos=%d %s" % [fase, fr.size(), fr[fr.size() / 2], fr[int(fr.size() * .99)], fr[-1], largos.size(), " ".join(largos.slice(0, 7))])
	quit(0)
