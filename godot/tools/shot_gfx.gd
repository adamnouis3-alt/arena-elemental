## Capturas del repaso de luz y color (no es un test). Escena principal con ventana real, sin HUD.
## Uso: <godot> --path . --resolution 1280x720 --rendering-driver opengl3 --script res://tools/shot_gfx.gd -- out=../review pre=antes
##        [spots=santuario,aldea,bosque,orcos,nieve,lago] [times=dia,ocaso,noche,lluvia]
## Genera <out>/<pre>_<sitio>_<hora>.png. Posiciones y rumbos fijos (deterministas) para comparar antes y después.
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const TIMES := {"dia": 0.36, "ocaso": 0.735, "noche": 0.88, "lluvia": 0.36}

var out := "../review"
var pre := "shot"
var spots: Array = ["santuario", "aldea", "bosque", "orcos", "nieve", "lago"]
var times: Array = ["dia", "ocaso", "noche", "lluvia"]
var main
var w
var n := 0
var job: Array = []
var ji := -1
var wait := 0
var cur_t := "dia"
var pos := {} # sitio -> [x, z, yaw, pitch]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("pre="): pre = a.substr(4)
		elif a.begins_with("spots="): spots = Array(a.substr(6).split(","))
		elif a.begins_with("times="): times = Array(a.substr(6).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/game/elf_skin.gd").set_choice("negro", false) # aspecto fijo (no el de user://aspecto.cfg, que otros cambian)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	for s in spots:
		for t in times:
			job.append([s, t])


func _find_spots() -> void:
	pos["santuario"] = [0.0, 8.0, 0.6, 0.12]
	if w.village != null:
		pos["aldea"] = [w.village.x + 4, w.village.z + 5, 2.4, 0.1]
	# bosque: el árbol con más vecinos a 14 m (pradera, 90-300 m del centro); cámara a 12 m de su centro, en claro
	var best := -1
	var bp := Vector2.ZERO
	var ts: Array = w.trees
	for i in range(0, ts.size(), 3):
		var t = ts[i]
		var d := Vector2(t.x, t.z).length()
		if d < 90.0 or d > 300.0 or Terrain.biome(t.x, t.z) != "pradera" or Terrain.height(t.x, t.z) < 3.0:
			continue
		var c := 0
		for j in range(0, ts.size(), 2):
			if Vector2(ts[j].x - t.x, ts[j].z - t.z).length() < 14.0:
				c += 1
		if c > best:
			best = c
			bp = Vector2(t.x, t.z)
	for k in 16: # primer ángulo con suelo libre (sin árbol a < 3,5 m) para ponerse
		var ang := k * 0.39 + 2.2
		var q := bp + Vector2(sin(ang), cos(ang)) * 13.0
		var libre := true
		for t2 in ts:
			if Vector2(t2.x - q.x, t2.z - q.y).length() < 3.5:
				libre = false
				break
		if libre and Terrain.height(q.x, q.y) > 2.5:
			pos["bosque"] = [q.x, q.y, atan2(bp.x - q.x, bp.y - q.y), 0.1]
			break
	for c in w.camps:
		if String(c.get("civ", "")) == "orco":
			var px: float = c.x + sin(c.ga) * (c.R + 16)
			var pz: float = c.z + cos(c.ga) * (c.R + 16)
			pos["orcos"] = [px, pz, atan2(c.x - px, c.z - pz), 0.12]
			break
	# nieve: tundra con la nieve más densa y buena altura, mirando hacia lo alto
	var bs := -1e9
	for i in 900:
		var a := i * 0.7
		var r := 160.0 + i * 0.4
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > 520 or absf(z) > 520: continue
		if Terrain.sno_w(x, z) > 0.85:
			var s := Terrain.height(x, z)
			if s > bs and s < 60.0 and Terrain.slope_at(x, z) < 0.3:
				bs = s
				pos["nieve"] = [x, z, atan2(-x, -z), 0.14]
	# lago: primer punto de costa en espiral desde el centro (como shot.gd «agua»)
	for i in 4000:
		var a2 := i * 0.37
		var rr := 40.0 + i * 0.12
		var x2 := sin(a2) * rr
		var z2 := cos(a2) * rr
		if absf(Terrain.height(x2, z2) - 0.6) < 0.25 and (Terrain.height(x2 + 8, z2) > 1.5) != (Terrain.height(x2 - 8, z2) > 1.5):
			var land := 1.0 if Terrain.height(x2 + 8, z2) > 1.5 else -1.0
			pos["lago"] = [x2 + land * 6, z2, atan2(-land, 0.0), 0.1]
			break
	print("SHOTGFX posiciones: ", pos)


func _process(_dt: float) -> bool:
	n += 1
	if n == 5:
		main.finish_terrain(true)
		main.finish_world(true)
		w = main.world
	if n == 8:
		main.ui.start_game()
		_find_spots()
		for cl in root.find_children("*", "CanvasLayer", true, false):
			cl.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		w.P.adm.god = true
		_next()
	if n > 8 and ji < job.size():
		w.day_t = TIMES[cur_t] # el reloj no avanza durante la captura
		if cur_t == "lluvia":
			Weather.force(w, "rain")
		else:
			Weather.force(w, "clear")
		wait -= 1
		if wait <= 0:
			var p := "%s/%s_%s_%s.png" % [out, pre, job[ji][0], job[ji][1]]
			root.get_texture().get_image().save_png(p)
			print("SHOTGFX ", p)
			_next()
	return ji >= job.size()


func _next() -> void:
	ji += 1
	if ji >= job.size():
		return
	var s: String = job[ji][0]
	cur_t = job[ji][1]
	var q = pos.get(s)
	if q == null:
		print("SHOTGFX sin sitio ", s)
		wait = 1
		return
	w.P.pos = Vector3(q[0], Terrain.ground(q[0], q[1]), q[1])
	w.P.yaw = q[2]
	w.P.pitch = q[3]
	wait = 70 if (ji == 0 or job[ji - 1][0] != s) else 40
