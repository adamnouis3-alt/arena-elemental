## Vídeo y medida de las carreras de guerrero del héroe (no es un test). Vista lateral fija al cuerpo:
## quieto → andar → correr (5,4 m/s) → esprintar (Espacio) → katana desenvainada corriendo y esprintando → espada
## corriendo y esprintando → envainada → salto. Además mide el resbalón de los pies: mientras un pie está apoyado
## (el más bajo y a menos de 4 cm de su altura mínima) su velocidad horizontal en el mundo debería ser ~0.
##   <godot> --path . --resolution 960x540 --fixed-fps 60 --write-movie <ruta.avi> --script res://tools/shot_carrera.gd
## Con `-- elfo`, lo mismo con el elfo del jugador (aspecto «oro»; sus carreras de shared_anim, elf_skin.gd SH_RUN_K).
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const DUR := 19.0
var main
var side: Camera3D
var _f := 0
var _ready_f := -1
var _spot := Vector2.ZERO
var _dir := Vector2.ZERO
var _prev := {} # pie -> posición del fotograma anterior
var _slip := {} # tramo -> [suma de m/s, n]
var _orig := ""
var _placed := false
var _t := 0.0 # s de guion (con --fixed-fps, delta fijo)
var _dtf := 1.0 / 30.0
var _spd := {} # tramo -> [suma hs, suma velocidad real, n]
var _lastpos = null
var _feet := {} # tramo -> {pie: [[altura, velocidad], ...]}
var _elf := false


func _initialize() -> void:
	_orig = ElfSkin.choice()
	_elf = OS.get_cmdline_user_args().has("elfo")
	ElfSkin.set_choice("oro" if _elf else "", false)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	side = Camera3D.new()
	side.fov = 42
	root.add_child(side)


func _key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tramo(t: float) -> String:
	if t < 1.0: return "quieto"
	if t < 2.5: return "andar"
	if t < 5.0: return "correr"
	if t < 7.0: return "esprint"
	if t < 8.5: return "katana"
	if t < 10.0: return "katana+"
	if t < 12.0: return "espada"
	if t < 14.0: return "espada+"
	if t < 16.0: return "correr2"
	return "salto"


func _process(_dt: float) -> bool:
	if _ready_f < 0:
		if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
			_ready_f = _f
			print("CARRERA: el guion empieza en el fotograma ", _f)
			if main.ui.start.visible:
				main.ui.start_game()
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			var A = load("res://scripts/sim/admin.gd")
			A.run_cmd(w, "/time day")
			A.run_cmd(w, "/clear mobs")
			A.run_cmd(w, "/give katana 1")
			A.run_cmd(w, "/give espada 1")
			_find_flat()
			_clear_route(w)
			w.spawning = false
		_f += 1
		return false
	_dtf = _dt if _dt > 0.0 else 1.0 / 30.0
	_t += _dtf
	var t := _t
	var w = main.world
	var P = w.P
	if t >= DUR:
		for k in [KEY_W, KEY_SPACE]:
			_key(k, false)
		for k in _spd:
			print("VELOCIDAD %-9s hs %.2f  real %.2f m/s" % [k, _spd[k][0] / _spd[k][2], _spd[k][1] / _spd[k][2]])
		for k in _feet:
			# cada apoyo = una racha de fotogramas con el tobillo a menos de 8 cm de su altura más baja del tramo (al esprintar
			# el talón se levanta pronto: con 4 cm el apoyo quedaba fuera); de cada
			# apoyo se toma la velocidad más baja (el pie llega y despega deprisa, pero plantado debería quedarse quieto)
			var vs := []
			for nm in _feet[k]:
				var lo := INF
				for e in _feet[k][nm]:
					lo = minf(lo, e[0])
				var cur := INF
				for e in _feet[k][nm]:
					if e[0] < lo + 0.08:
						cur = minf(cur, e[1])
					elif cur < INF:
						vs.append(cur)
						cur = INF
			vs.sort()
			print("RESBALON %-9s pie plantado: mediana %.2f m/s, peor %.2f m/s (%d apoyos)" % [k, vs[vs.size() / 2] if vs.size() > 0 else -1.0, vs.back() if vs.size() > 0 else -1.0, vs.size()])
		ElfSkin.set_choice(_orig, false)
		return true
	for c in main.ui.get_children(): # sin HUD en el vídeo
		if c is CanvasItem:
			c.visible = false
	for cl in root.find_children("*", "CanvasLayer", true, false):
		cl.visible = false
	if _f % int(round(0.5 / _dtf)) == 0:
		var cl = main.hero._clips
		var inc := -1.0
		var vr = main.hero.model.get("vrm")
		if vr != null:
			var sk2: Skeleton3D = vr.sk
			var hh: Vector3 = sk2.global_transform * sk2.get_bone_global_pose(sk2.find_bone("Head")).origin - sk2.global_transform * sk2.get_bone_global_pose(sk2.find_bone("Hips")).origin
			inc = rad_to_deg(hh.angle_to(Vector3.UP))
		if _elf and main.hero.get_node_or_null("ElfSkin") != null:
			print("T %.1f %-8s hs=%.1f elfo=%s vel=%.2f" % [t, _tramo(t), P.hs, main.hero.get_node("ElfSkin").cur, main.hero.get_node("ElfSkin").ap.speed_scale])
		else:
			print("T %.1f %-8s hs=%.1f clip=%s w=%.2f arriba=%s uw=%.2f mezcla=%.2f tronco=%.0f°" % [t, _tramo(t), P.hs, cl.cur, cl.w, cl.ucur, cl.uw, load("res://scripts/game/hero_clips.gd").run_mix(P.hs), inc])
	if not _placed:
		_placed = true
		P.pos = Vector3(_spot.x, Terrain.ground(_spot.x, _spot.y), _spot.y)
		P.vel = Vector3.ZERO
		P.yaw = atan2(_dir.x, _dir.y)
		load("res://scripts/sim/inventory_ops.gd").equip(w, "katana")
		P.hand = "arma"
		main._cam_body = Vector3.INF
	# katana en la mano de 7 a 10 s, espada de 10 a 14 s; antes y después, envainada (carrera libre)
	if absf(t - 10.0) < 0.009:
		load("res://scripts/sim/inventory_ops.gd").equip(w, "espada")
		P.hand = "arma"
	P.set_meta("sheathed", not (t >= 7.0 and t < 14.0))
	_key(KEY_W, t >= 1.0 and t < 17.6)
	_key(KEY_SPACE, (t >= 5.0 and t < 7.0) or (t >= 8.5 and t < 10.0) or (t >= 12.0 and t < 14.0))
	if absf(t - 16.2) < 0.009:
		w.jump_press()
	var c: Vector3 = P.pos
	var r := Vector3(cos(P.yaw), 0, -sin(P.yaw))
	side.global_position = c + r * 6.5 + Vector3(0, 1.9, 0)
	side.look_at(c + Vector3(0, 0.8, 0), Vector3.UP)
	side.make_current()
	_measure(t, P)
	_f += 1
	return false


## Velocidad horizontal del pie apoyado (VRM: LeftFoot / RightFoot).
func _measure(t: float, P) -> void:
	var sk: Skeleton3D = null
	var feet := ["LeftFoot", "RightFoot"]
	if _elf:
		var es = main.hero.get_node_or_null("ElfSkin")
		if es == null or es.skel == null:
			return
		sk = es.skel
		feet = ["Foot.L", "Foot.R"]
	else:
		var vrm = main.hero.model.get("vrm")
		if vrm == null or vrm.sk == null:
			return
		sk = vrm.sk
	var low := ""
	var ly := INF
	var pos := {}
	for nm in feet:
		var bi := sk.find_bone(nm)
		if bi < 0:
			return
		var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(bi).origin
		pos[nm] = p
		if p.y < ly:
			ly = p.y
			low = nm
	var k := _tramo(t)
	if _lastpos != null and P.on_ground:
		if not _spd.has(k):
			_spd[k] = [0.0, 0.0, 0]
		_spd[k][0] += float(P.hs)
		_spd[k][1] += Vector2(P.pos.x - _lastpos.x, P.pos.z - _lastpos.z).length() / _dtf
		_spd[k][2] += 1
	_lastpos = P.pos
	if P.on_ground and k != "quieto" and k != "salto":
		for nm in pos:
			if _prev.has(nm):
				var d: Vector3 = pos[nm] - _prev[nm]
				if not _feet.has(k):
					_feet[k] = {}
				if not _feet[k].has(nm):
					_feet[k][nm] = []
				# altura sobre el suelo bajo el propio pie (en cuesta, el de bajo el cuerpo engaña)
				_feet[k][nm].append([pos[nm].y - Terrain.ground(pos[nm].x, pos[nm].z), Vector2(d.x, d.z).length() / _dtf])
	_prev = pos


func _find_flat() -> void:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 30:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			_spot = Vector2(x, z)
			_dir = Vector2(sin(a), cos(a))
			return


func _clear_route(w) -> void:
	for tr in w.trees:
		var d := Vector2(float(tr.x) - _spot.x, float(tr.z) - _spot.y)
		if d.dot(_dir) > -25.0 and d.dot(_dir) < 200.0 and absf(d.dot(Vector2(-_dir.y, _dir.x))) < 40.0:
			tr.removed = true
			if tr.get("col") != null:
				tr.col.off = true
	for q in w.rocks:
		var d2 := Vector2(float(q.x) - _spot.x, float(q.z) - _spot.y)
		if d2.dot(_dir) > -25.0 and d2.dot(_dir) < 200.0 and absf(d2.dot(Vector2(-_dir.y, _dir.x))) < 40.0 and q.get("col") != null:
			q.col.off = true
	main.props.sync_removed(w)
