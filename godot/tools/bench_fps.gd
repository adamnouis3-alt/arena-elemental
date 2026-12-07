## Banco de pruebas de rendimiento (no es un test). Abre el juego con ventana real, empieza una partida nueva sin
## guardar, quita vsync y el límite de FPS y mide los tiempos de fotograma en un recorrido fijo: girar la cámara
## en el sitio y luego esprintar en línea recta mientras la vista barre a los lados.
## Uso (desde godot/):
##   Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1920x1080 --script res://tools/bench_fps.gd -- [calidad=alta] [seg=20]
## Imprime una línea «BENCH:» por tramo con FPS medio, 1 % bajo, peor fotograma, draw calls, primitivas, VRAM y RAM.
extends SceneTree

var main: Node = null
var calidad := "alta"
var seg := 20.0
var _step := 0
var _wait := 0
var _t := 0.0
var _dts: PackedFloat32Array = []
var _draws := 0.0
var _prims := 0.0
var _n := 0
var _tramo := ""
var _p0 := Vector3.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("calidad="):
			calidad = a.substr(8)
		elif a.begins_with("seg="):
			seg = float(a.substr(4))
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)


func _key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)


func _process(dt: float) -> bool:
	match _step:
		0:
			if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
				_step = 1
				_wait = 60
		1:
			_wait -= 1
			if _wait <= 0:
				var ui = main.ui
				load("res://scripts/game/settings.gd").with_quality(ui.settings, calidad) # sin guardar ajustes.cfg
				ui.apply_settings()
				if ui.start.visible:
					ui.start_game()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				var w = main.world
				w.P.adm.god = true
				load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
				Engine.max_fps = 0
				_step = 2
				_wait = 120 # calentamiento: shaders y streaming
		2:
			_wait -= 1
			if _wait <= 0:
				_begin("giro")
				_step = 3
		3: # girar la cámara en el sitio
			main.world.P.yaw += dt * TAU / seg * 2.0
			if _sample(dt):
				_end()
				_begin("carrera")
				_key(KEY_W, true)
				_key(KEY_SPACE, true)
				_step = 4
		4: # esprintar recto mientras la vista barre a los lados
			main.world.P.pitch = 0.1
			main.world.P.yaw += sin(_t * 0.8) * dt * 0.6
			if _sample(dt):
				_key(KEY_W, false)
				_key(KEY_SPACE, false)
				_end()
				_micro()
				return true
	return false


func _begin(n: String) -> void:
	_tramo = n
	_p0 = main.world.P.pos
	_t = 0.0
	_dts = []
	_draws = 0.0
	_prims = 0.0
	_n = 0
	if main.get("PROF") != null: # sondas de tiempo opcionales (main.gd / world.gd), si están puestas
		main.PROF.clear()
		main.world.PROF.clear()


func _sample(dt: float) -> bool:
	_t += dt
	_dts.append(dt)
	_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_n += 1
	return _t >= seg


func _end() -> void:
	var s := Array(_dts)
	s.sort()
	var tot := 0.0
	for d in s:
		tot += d
	var avg := tot / s.size()
	var k := maxi(1, s.size() / 100)
	var low := 0.0
	for i in k:
		low += s[s.size() - 1 - i]
	low /= k
	print("BENCH: %s recorrido=%.0fm" % [_tramo, Vector2(main.world.P.pos.x - _p0.x, main.world.P.pos.z - _p0.z).length()])
	print("BENCH: %s calidad=%s fps_medio=%.1f fps_1%%bajo=%.1f peor_ms=%.1f draws=%.0f prims=%.0fk vram=%.0fMB ram=%.0fMB objetos=%d fotogramas=%d" % [
		_tramo, calidad, 1.0 / avg, 1.0 / low, s[s.size() - 1] * 1000.0, _draws / _n, _prims / _n / 1000.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), s.size()])
	if main.get("PROF") == null:
		return
	var pr: Dictionary = main.PROF
	var ks := pr.keys()
	ks.sort_custom(func(a, b): return pr[a] > pr[b])
	var txt := "PROF %s:" % _tramo
	for kk in ks:
		txt += " %s=%.2fms" % [kk, pr[kk] / 1000.0 / _n]
	print(txt)
	var mp = load("res://scripts/sim/mobs.gd").get("PROF")
	if mp != null:
		var mk: Array = mp.keys()
		mk.sort_custom(func(a, b): return mp[a] > mp[b])
		var mt := "MOBPROF %s:" % _tramo
		for kk in mk.slice(0, 14):
			mt += " %s=%.2fms" % [kk, mp[kk] / 1000.0 / _n]
		print(mt)
		mp.clear()
	var bands := [0, 0, 0, 0]
	for o in main.world.ents:
		var dd: float = Vector2(o.pos.x - main.world.P.pos.x, o.pos.z - main.world.P.pos.z).length()
		bands[0 if dd < 40 else (1 if dd < 90 else (2 if dd < 160 else 3))] += 1
	print("ENTS %s: total=%d <40m=%d 40-90=%d 90-160=%d >160=%d" % [_tramo, main.world.ents.size(), bands[0], bands[1], bands[2], bands[3]])
	pr = main.world.PROF
	ks = pr.keys()
	ks.sort_custom(func(a, b): return pr[a] > pr[b])
	txt = "SIM %s:" % _tramo
	for kk in ks.slice(0, 14):
		txt += " %s=%.2fms" % [kk, pr[kk] / 1000.0 / _n]
	print(txt)


func _micro() -> void:
	var w = main.world
	var T = load("res://scripts/world/terrain.gd")
	var p: Vector3 = w.P.pos
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		T.ground(p.x + i * 0.37, p.z - i * 0.21)
	var t1 := Time.get_ticks_usec()
	for i in 2000:
		w.cols.push_out_xz(p.x + i * 0.37, p.z - i * 0.21, 0.5)
	var t2 := Time.get_ticks_usec()
	for i in 2000:
		w.ground_at(p.x + i * 0.37, p.z - i * 0.21, p.y)
	var t3 := Time.get_ticks_usec()
	for i in 2000:
		T.slope_at(p.x + i * 0.37, p.z - i * 0.21)
	var t4 := Time.get_ticks_usec()
	print("MICRO us/llamada: ground=%.1f push_out=%.1f ground_at=%.1f slope=%.1f" % [(t1 - t0) / 2000.0, (t2 - t1) / 2000.0, (t3 - t2) / 2000.0, (t4 - t3) / 2000.0])
	var t5 := Time.get_ticks_usec()
	for i in 2000:
		w.cols.push_boxes_xz(p.x + i * 0.37, p.z - i * 0.21, 0.5, p.y, 1.5)
	var t6 := Time.get_ticks_usec()
	for i in 2000:
		w.cols.ledge_blocked(p.x + i * 0.37, p.z - i * 0.21, p.y)
	var t7 := Time.get_ticks_usec()
	var Civs = load("res://scripts/sim/civs.gd")
	var probe := {"pos": p, "tame": false, "kind": "lobo", "r": 0.6}
	for i in 2000:
		probe.pos = Vector3(p.x + i * 0.37, p.y, p.z - i * 0.21)
		Civs.push_out(w, probe)
	var t8 := Time.get_ticks_usec()
	print("MICRO us/llamada: push_boxes=%.1f ledge_blocked=%.1f civs_push=%.1f cajas=%d superficies=%d" % [(t6 - t5) / 2000.0, (t7 - t6) / 2000.0, (t8 - t7) / 2000.0, w.cols.boxes.size(), w.cols.surfs.size()])
	var gol := 0
	for o in w.ents:
		if o.kind == "golem":
			gol += 1
	print("MICRO golems=", gol)
