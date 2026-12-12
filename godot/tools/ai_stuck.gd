## Detector de fallos de IA (no es un test). Abre el juego real, se coloca en varias zonas pobladas y deja correr cada una unos
## segundos. Cada 3 s mira cada criatura: si su velocidad dice que camina (o.mv alto) pero casi no se ha movido, está atascada
## (choca contra un collider, esquina, muro de campamento...). También cuenta las que acaban dentro del agua o bajo tierra.
## Uso (desde godot/, con ventana):
##   <godot> --path . --resolution 1280x720 --script res://tools/ai_stuck.gd -- [seg=30] [spot=orcos,elfos,...]
## Imprime una línea «STUCK:» por criatura y zona, y un resumen por tipo de criatura al final.
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")

var main
var w
var n := 0
var seg := 30.0
var spots: Array = ["orcos", "goblin_city", "elfos", "aldea", "dwarf", "plains"]
var si := -1
var t_in := 0.0
var t_chk := 0.0
var snap := {} # id → {p: Vector3, mv: float, k: int}
var stuck_ct := {} # tipo → [veces atascada, sitios]
var water_ct := {}
var under_ct := {}
var seen := {}
var total_checks := 0
var trace_id := ""
var _last_T := -1.0
var streak := {} # id → comprobaciones seguidas atascada
var long_ct := {} # tipo → criaturas que llegaron a 3 seguidas (≥ 9 s)
var long_ids := {}
var trace_t := 0.0
var trace_n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seg="):
			seg = float(a.substr(4))
		elif a.begins_with("spot="):
			spots = a.substr(5).split(",")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)


func _process(d: float) -> bool:
	n += 1
	if n == 5:
		main.finish_terrain(true)
		main.finish_world(true)
		w = main.world
	if n == 8:
		main.ui.start_game()
		w.P.adm.god = true
		load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
		_next()
	if n > 8 and si < spots.size():
		# tiempo de SIMULACIÓN (w.T), no de reloj: con la máquina cargada el juego va lento y todo parecería quieto
		var sd: float = float(w.T) - _last_T if _last_T >= 0.0 else 0.0
		_last_T = float(w.T)
		t_in += sd
		t_chk += sd
		w.P.hp = w.P.mhp()
		if trace_id != "" and trace_n < 24:
			trace_t += d
			if trace_t >= 0.25:
				trace_t = 0.0
				trace_n += 1
				var e = w.find_ent(trace_id)
				if e != null:
					var lf = e.get("lf", {})
					print("TRACE ", snappedf(e.pos.x, 0.1), ",", snappedf(e.pos.z, 0.1), " v=", snappedf(e.vx, 0.1), ",", snappedf(e.vz, 0.1), " g=", lf.get("g"), " bt=", snappedf(float(lf.get("bt", 0.0)), 0.1), " tx=", snappedf(float(lf.get("tx", 0.0)), 1.0), ",", snappedf(float(lf.get("tz", 0.0)), 1.0), " aws=", e.get("aws", 0), " eng=", e.get("eng", false), " st=", e.get("st", ""), " flee=", e.get("flee", 0), " rwg=", e.get("rwg", ""), " rwp=", str(e.get("rwp", "")).substr(0, 30))
		if t_chk >= 3.0:
			t_chk = 0.0
			_check()
		if t_in >= seg:
			_next()
	return si >= spots.size()


func _next() -> void:
	si += 1
	if si >= spots.size():
		_report()
		return
	t_in = 0.0
	t_chk = 0.0
	snap.clear()
	var s: String = spots[si]
	if s == "plains":
		var p := Vector3(60.0, 0.0, 120.0)
		p.y = Terrain.ground(p.x, p.z) + 1.0
		w.P.pos = p
	elif s == "elfos":
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp elfos")
	else:
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp " + s)
	print("-- zona ", s, " en ", w.P.pos)


func _check() -> void:
	for o in w.ents:
		if o.gone or o.dead or o.kind == "golem" or o.get("ridden", false) or String(o.get("cap", "")) != "":
			continue
		var id = o.id
		var g: float = Terrain.ground(o.pos.x, o.pos.z)
		if g < -0.3 and not o.get("swim", false) and o.kind != "espectro":
			water_ct[o.kind] = water_ct.get(o.kind, 0) + 1
		if o.pos.y < g - 1.5:
			under_ct[o.kind] = under_ct.get(o.kind, 0) + 1
		if snap.has(id):
			var s = snap[id]
			var moved: float = Vector2(o.pos.x - s.p.x, o.pos.z - s.p.z).length()
			var mvavg: float = (float(s.mv) + float(o.mv)) * 0.5
			total_checks += 1
			if not (mvavg > 1.2 and moved < 0.05 * mvavg * 3.0):
				streak[id] = 0
			if mvavg > 1.2 and moved < 0.05 * mvavg * 3.0 and not o.get("ridden", false):
				streak[id] = int(streak.get(id, 0)) + 1
				if int(streak[id]) == 3 and not long_ids.has(id):
					long_ids[id] = true
					long_ct[String(o.kind)] = int(long_ct.get(String(o.kind), 0)) + 1
					print("LARGO: ", spots[si], " ", o.kind, " ", id, " en ", Vector2(snappedf(o.pos.x, 0.1), snappedf(o.pos.z, 0.1)), " st=", o.get("st", ""), " angry=", snappedf(float(o.angry), 0.1), " ret=", o.get("retaliate", ""))
					_probe(o)
				var key: String = String(o.kind)
				var rec: Array = stuck_ct.get(key, [0, []])
				rec[0] += 1
				if rec[1].size() < 4:
					rec[1].append("%d,%d st=%s" % [int(o.pos.x), int(o.pos.z), String(o.get("st", ""))])
				stuck_ct[key] = rec
				print("STUCK: ", si, " ", spots[si], " ", key, " ", o.id, " en ", Vector2(snappedf(o.pos.x, 0.1), snappedf(o.pos.z, 0.1)),
					" mv=", snappedf(mvavg, 0.01), " movió=", snappedf(moved, 0.01), " st=", o.get("st", ""), " tgt=", o.get("eng", false))
		snap[id] = {"p": o.pos, "mv": o.mv}


func _report() -> void:
	var tl := 0
	for k in long_ct:
		tl += int(long_ct[k])
	print("ATASCOS LARGOS (≥9 s): ", tl, " ", long_ct)
	print("== RESUMEN (revisiones: ", total_checks, ") ==")
	var ks := stuck_ct.keys()
	ks.sort_custom(func(a, b): return stuck_ct[a][0] > stuck_ct[b][0])
	for k in ks:
		print("ATASCADAS ", k, ": ", stuck_ct[k][0], " veces · ej: ", stuck_ct[k][1])
	for k in water_ct:
		print("EN EL AGUA ", k, ": ", water_ct[k])
	for k in under_ct:
		print("BAJO TIERRA ", k, ": ", under_ct[k])


## Qué hay alrededor de una criatura atascada: terreno y colisiones en 8 direcciones a 1,5 m, y sus campos de guerra.
func _probe(o) -> void:
	var out := []
	for i in 8:
		var a := i * TAU / 8.0
		var x: float = o.pos.x + sin(a) * 1.5
		var z: float = o.pos.z + cos(a) * 1.5
		var g: float = Terrain.ground(x, z)
		var p2: Vector2 = w.cols.push_out_xz(x, z, float(o.r) * 0.7, o.pos.y, 1.2)
		var pb: Vector2 = w.cols.push_boxes_xz(x, z, float(o.r) * 0.7, o.pos.y, 1.5)
		out.append("%d:g=%.1f col=%s box=%s led=%s" % [i, g, str(snappedf(p2.distance_to(Vector2(x, z)), 0.01)), str(snappedf(pb.distance_to(Vector2(x, z)), 0.01)), str(w.cols.ledge_blocked(x, z, o.pos.y))])
	var keys := []
	for k in ["rec", "rwp", "rwd", "rwg", "sg", "sgh", "sgf", "army", "lf", "ltie", "bond", "exile", "wh", "path", "nav", "rwt", "bm", "camp", "home"]:
		if o.has(k):
			keys.append("%s=%s" % [k, str(o[k]).substr(0, 60)])
	var dump := []
	for k in o.keys():
		if k in ["g", "pos", "near", "tq", "id", "kind"]:
			continue
		var v = o[k]
		if v is Dictionary or v is Array or v is Object:
			v = "…"
		dump.append("%s=%s" % [k, str(v).substr(0, 24)])
	print("DUMP ", o.kind, " ", o.id, ": ", " ".join(dump))
	print("PROBE ", o.kind, " ", o.id, " y=", snappedf(o.pos.y, 0.1), " v=", Vector2(snappedf(o.vx, 0.1), snappedf(o.vz, 0.1)), " rot=", snappedf(o.rot_y, 0.1))
	print("   alrededor: ", " | ".join(out))
	print("   campos: ", ", ".join(keys))
