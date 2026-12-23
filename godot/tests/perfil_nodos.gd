extends SceneTree
## Qué nodo gasta el tiempo: llama a mano a cada _process y lo cronometra (medias y culpables de cada tirón). Lanzador real y -- --valle [climas=a,b].
const Weather := preload("res://scripts/sim/weather.gd")
var game: Node3D

func _initialize() -> void:
	call_deferred("run")

func _collect(n: Node, out: Array) -> void:
	var s: Script = n.get_script()
	if s != null and n.is_processing() and n.has_method("_process"):
		out.append(n)
		n.set_process(false)
	for c in n.get_children(): _collect(c, out)

func run() -> void:
	var kinds := ["clear", "storm", "snow", "tornado", "sand", "hail"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("climas="): kinds = Array(a.trim_prefix("climas=").split(","))
	game = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	var w = game.world
	w.P.adm.god = true
	w.set_meta("wx_fixed", true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var t9 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t9 < 8000: await process_frame
	var nodes := []
	_collect(root, nodes)
	for k in kinds:
		w.day_t = .5
		Weather.force(w, k)
		if k == "snow": Weather.state(w).w = 1.0
		var sum := {}
		var fr: Array[float] = []
		var t0 := Time.get_ticks_usec()
		var last := t0
		var spikes := []
		while Time.get_ticks_usec() - t0 < 3000000:
			w.P.pos += Vector3(sin(w.day_t * 4000.0), 0, cos(w.day_t * 4000.0)) * .05
			var f := Time.get_ticks_usec()
			var dt := minf(.1, (f - last) / 1e6)
			var one := []
			for n in nodes:
				if not is_instance_valid(n): continue
				var a := Time.get_ticks_usec()
				n._process(dt)
				var ms := (Time.get_ticks_usec() - a) / 1000.0
				var id: String = n.get_script().resource_path.get_file()
				sum[id] = float(sum.get(id, 0.0)) + ms
				if ms > 8.0: one.append("%s=%d" % [id, int(ms)])
			var fin := Time.get_ticks_usec()
			await process_frame
			var tot := (Time.get_ticks_usec() - last) / 1000.0
			last = f if false else Time.get_ticks_usec()
			fr.append(tot)
			if tot > 90.0: spikes.append("%.1fs:%d fuera=%d fis=%d nodos=%d [%s] ev=%s" % [(last - t0) / 1e6, int(tot), int((last - fin) / 1000.0), int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000), get_node_count(), " ".join(one), str(int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))])
		fr.sort()
		var ids: Array = sum.keys()
		ids.sort_custom(func(a, b): return sum[a] > sum[b])
		var top := []
		for id in ids.slice(0, 7): top.append("%s=%.1f" % [id, sum[id] / fr.size()])
		print("PERFIL %-8s n=%d med=%.1f p99=%.1f | %s | %s" % [k, fr.size(), fr[fr.size() / 2], fr[int(fr.size() * .99)], " ".join(top), " ".join(spikes.slice(0, 6))])
	quit(0)
