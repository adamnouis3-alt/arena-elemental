## Capturas de paisaje y vídeo del dash para comparar antes/después (no es un test).
## Fotos (ventana real, PNG en out=):
##   <godot> --path . --position -4000,-4000 --resolution 1600x900 --script res://tools/shot_paisaje.gd -- modo=fotos out=C:/ruta
## Vídeo del dash (fotogramas fijos):
##   <godot> --path . --position -4000,-4000 --resolution 960x540 --fixed-fps 30 --write-movie C:/ruta/dash.avi --script res://tools/shot_paisaje.gd -- modo=dash
## Los sitios salen de los árboles del mundo (misma semilla): el claro de prado más cercano a un bosque y el bosque más denso.
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const VIEWS := ["prado", "prado_bajo", "borde", "bosque", "bosque_alto", "heroe"]

var out := "user://paisaje"
var modo := "fotos"
var main
var cam: Camera3D
var _f := 0
var _ready_f := -1
var _i := 0
var _wait := 0
var _forest := Vector2.ZERO
var _meadow := Vector2.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("modo="):
			modo = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900
	root.add_child(cam)


func _key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _green(x: float, z: float) -> bool:
	var h := Terrain.height(x, z)
	var c := TerrainMesh.color_at(x, z, h, 0.95)
	return h > 1.5 and c.g > c.r * 1.05 and c.g > c.b * 1.1 and Vector2(x, z).length() > Terrain.PLAZA + 12


func _trees_near(w, x: float, z: float, r: float) -> int:
	var n := 0
	for t in w.trees:
		if not t.removed and Vector2(float(t.x) - x, float(t.z) - z).length() < r:
			n += 1
	return n


## Bosque: la celda de 30 m con más árboles. Prado: punto verde con pocos árboles a 14 m y el bosque a 25-70 m.
func _find_spots(w) -> void:
	var best := -1
	for i in range(-9, 10):
		for j in range(-9, 10):
			var x := i * 30.0
			var z := j * 30.0
			if Terrain.height(x, z) < 2.0:
				continue
			var n := _trees_near(w, x, z, 22.0)
			if n > best:
				best = n
				_forest = Vector2(x, z)
	var bd := INF
	for k in 3000:
		var a := k * 0.61
		var rr := 20.0 + k * 0.09
		var p := _forest + Vector2(sin(a), cos(a)) * minf(rr, 80.0)
		if rr > 80.0:
			p = Vector2(sin(a), cos(a)) * (rr - 60.0)
		if not _green(p.x, p.y) or _trees_near(w, p.x, p.y, 12.0) > 0:
			continue
		var d := p.distance_to(_forest)
		if d > 25.0 and d < bd:
			bd = d
			_meadow = p
	print("PAISAJE: bosque ", _forest, " (", best, " árboles)  prado ", _meadow)


func _gy(p: Vector2) -> float:
	return Terrain.ground(p.x, p.y)


func _process(_dt: float) -> bool:
	if _ready_f < 0:
		if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
			_ready_f = _f
			if main.ui.start.visible:
				main.ui.start_game()
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			Admin.run_cmd(w, "/time day")
			Admin.run_cmd(w, "/clear mobs")
			Admin.run_cmd(w, "/weather clear")
			w.spawning = false
			_find_spots(w)
			print("PAISAJE: listo en el fotograma ", _f, " (el guion del dash empieza 120 fotogramas después)")
			w.P.pos = Vector3(_meadow.x, _gy(_meadow), _meadow.y)
			_wait = 120
		_f += 1
		return false
	_f += 1
	for c in main.ui.get_children(): # sin HUD
		if c is CanvasItem:
			c.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c.get_parent() == main.ui or c.name.begins_with("HUD"):
			c.visible = false
	main.world.day_t = 0.38
	return _fotos() if modo == "fotos" else _dash()


func _view(v: String) -> void:
	var w = main.world
	var to_f := (_forest - _meadow).normalized()
	var side := Vector2(to_f.y, -to_f.x)
	cam.make_current()
	match v:
		"prado": # a la altura de los ojos, mirando al bosque con el sol de lado
			var p := _meadow - to_f * 6.0
			cam.global_position = Vector3(p.x, _gy(p) + 1.6, p.y)
			cam.look_at(Vector3(_forest.x, _gy(_forest) + 3.0, _forest.y))
		"prado_bajo": # hierba de cerca
			var p := _meadow + side * 3.0
			cam.global_position = Vector3(p.x, _gy(p) + 0.55, p.y)
			var q := p + to_f * 8.0 + side * 2.0
			cam.look_at(Vector3(q.x, _gy(q) + 0.2, q.y))
		"borde": # desde algo más alto: prado, borde del bosque y cielo
			var p := _meadow - to_f * 14.0 + side * 10.0
			cam.global_position = Vector3(p.x, _gy(p) + 7.0, p.y)
			cam.look_at(Vector3(_forest.x, _gy(_forest) + 1.0, _forest.y))
		"bosque": # dentro del bosque, ojos
			var p := _forest - to_f * 4.0
			cam.global_position = Vector3(p.x, _gy(p) + 1.7, p.y)
			var q := _forest + side * 20.0
			cam.look_at(Vector3(q.x, _gy(q) + 2.2, q.y))
		"bosque_alto":
			var p := _forest - to_f * 34.0
			cam.global_position = Vector3(p.x, _gy(p) + 14.0, p.y)
			cam.look_at(Vector3(_forest.x, _gy(_forest) + 2.0, _forest.y))
		"heroe":
			main.cam.make_current()
			w.P.pos = Vector3(_meadow.x, _gy(_meadow), _meadow.y)
			w.P.yaw = atan2(to_f.x, to_f.y) + 0.5
			w.P.face = w.P.yaw
			w.P.vis_rot = w.P.yaw
			w.P.pitch = 0.08
	if v != "heroe": # la hierba sigue al jugador: que esté junto a la cámara (detrás, fuera de cuadro)
		var cp := Vector2(cam.global_position.x, cam.global_position.z)
		var back := Vector2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z).normalized() * -1.5
		w.P.pos = Vector3(cp.x + back.x, _gy(cp + back), cp.y + back.y)


func _fotos() -> bool:
	if _i >= VIEWS.size():
		print("PAISAJE: hecho")
		return true
	var v: String = VIEWS[_i]
	_view(v)
	_wait -= 1
	if _wait <= 0:
		var img := root.get_texture().get_image()
		var p := out.path_join("%s.png" % v)
		img.save_png(p)
		print("PAISAJE: ", p)
		_i += 1
		_wait = 40
	return false


## Guion del dash (s): 0-1 quieto · 1-6 corre y hace dash cada 1,2 s (cámara del juego) · 6-12 de lado a cámara lenta.
func _dash() -> bool:
	var w = main.world
	var P = w.P
	var t := float(_f - _ready_f - 120) / 30.0
	if t < 0.0:
		main.cam.make_current()
		return false
	if t > 12.0:
		Engine.time_scale = 1.0
		_key(KEY_W, false)
		print("PAISAJE: hecho")
		return true
	var to_f := (_forest - _meadow).normalized()
	if t < 0.05:
		P.pos = Vector3(_meadow.x, _gy(_meadow), _meadow.y) - Vector3(to_f.x, 0, to_f.y) * 10.0
		P.yaw = atan2(-to_f.y, to_f.x) # corre de lado respecto al bosque
		P.face = P.yaw
		P.vis_rot = P.yaw
		P.pitch = 0.12
	_key(KEY_W, t >= 1.0 and t < 11.5)
	var slow := t >= 6.0
	Engine.time_scale = 0.3 if slow else 1.0
	var beats := [1.6, 2.8, 4.0, 5.2, 6.4, 8.2, 10.0]
	for b in beats:
		var bt: float = b
		if t >= bt and t < bt + 1.0 / 30.0 + 0.001:
			P.dash_cd = 0.0
			P.st = 100.0
			w.dash()
	if t > 4.4 and t < 5.0:
		P.yaw += 1.2 / 30.0
	if slow:
		if t < 6.04:
			P.pos = Vector3(_meadow.x, _gy(_meadow), _meadow.y)
			P.yaw = atan2(to_f.x, to_f.y)
			P.face = P.yaw
			P.vis_rot = P.yaw
		var fw := Vector3(sin(P.vis_rot), 0, cos(P.vis_rot))
		var sd := Vector3(fw.z, 0, -fw.x)
		var c: Vector3 = P.pos + sd * 6.5 + Vector3(0, 1.3, 0) - fw * 1.0
		cam.global_position = cam.global_position.lerp(c, 0.25) if t > 6.1 else c
		cam.look_at(P.pos + Vector3(0, 0.9, 0) + fw * 1.2)
		cam.make_current()
	else:
		main.cam.make_current()
	return false
