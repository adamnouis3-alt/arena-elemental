## Capturas de la plaza de inicio (no es un test). PNG en out=:
##   <godot> --path . --position -4000,-4000 --resolution 1600x900 --script res://tools/shot_plaza.gd -- out=C:/ruta
## Vistas: aparicion (la cámara del juego al empezar), borde (desde el bordillo hacia el monumento), monumento (de
## cerca, desde abajo), aerea (toda la plaza), camino (entrando por un camino) y noche (farolas y cristal).
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const Town := preload("res://scripts/world/town.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const VIEWS := ["aparicion", "borde", "monumento", "aerea", "camino", "calle", "tiendas", "aerea_casas", "noche", "calle_noche"]

var out := "user://plaza"
var main
var cam: Camera3D
var _f := 0
var _ready := false
var _i := 0
var _wait := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900
	root.add_child(cam)


func _process(_dt: float) -> bool:
	_f += 1
	if not _ready:
		if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
			_ready = true
			if main.ui.start.visible:
				main.ui.start_game()
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			Admin.run_cmd(w, "/clear mobs")
			Admin.run_cmd(w, "/weather clear")
			w.spawning = false
			_wait = 150
			print("PLAZA: listo en el fotograma ", _f)
		return false
	for c in main.ui.get_children():
		if c is CanvasItem:
			c.visible = false
	for c in root.find_children("*", "Window", true, false): # avisos (actualización…)
		c.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c.get_parent() == main.ui or c.name.begins_with("HUD"):
			c.visible = false
	if _i >= VIEWS.size():
		print("PLAZA: hecho")
		return true
	var v: String = VIEWS[_i]
	_view(v)
	_wait -= 1
	if _wait <= 0:
		var p := out.path_join("%s.png" % v)
		root.get_texture().get_image().save_png(p)
		print("PLAZA: ", p)
		_i += 1
		_wait = 50
	return false


func _view(v: String) -> void:
	var w = main.world
	var y := Terrain.PLAZA_Y
	w.day_t = 0.9 if v.contains("noche") else 0.36
	cam.make_current()
	match v:
		"aparicion":
			main.cam.make_current()
			w.P.pos = Vector3(0, y, 12)
			w.P.yaw = PI # mirando al monumento (‑Z)
			w.P.face = w.P.yaw
			w.P.vis_rot = w.P.yaw
			w.P.pitch = 0.05
			return
		"borde":
			var d := Town.dir(200.0)
			cam.global_position = Vector3(d.x * 31.0, y + 1.7, d.y * 31.0)
			cam.look_at(Vector3(0, y + 4.0, 0))
		"monumento":
			var d := Town.dir(110.0)
			cam.global_position = Vector3(d.x * 9.0, y + 1.5, d.y * 9.0)
			cam.look_at(Vector3(0, y + 4.6, 0))
		"aerea":
			var d := Town.dir(25.0)
			cam.global_position = Vector3(d.x * 46.0, y + 30.0, d.y * 46.0)
			cam.look_at(Vector3(0, y, 0))
		"camino":
			var d := Town.dir(Town.PATHS[1])
			cam.global_position = Vector3(d.x * 50.0, Terrain.height(d.x * 50.0, d.y * 50.0) + 1.8, d.y * 50.0)
			cam.look_at(Vector3(0, y + 3.0, 0))
		"calle", "calle_noche": # la calle en anillo entre las dos filas de casas
			var d := Town.dir(100.0)
			var p := d * Town.LANE_R
			cam.global_position = Vector3(p.x, Terrain.height(p.x, p.y) + 1.7, p.y)
			var q := Town.dir(118.0) * Town.LANE_R
			cam.look_at(Vector3(q.x, Terrain.height(q.x, q.y) + 2.5, q.y))
		"tiendas": # desde la plaza hacia las tiendas y los puestos de un camino
			var d := Town.dir(Town.PATHS[2] + 22.0)
			cam.global_position = Vector3(d.x * 29.0, y + 1.7, d.y * 29.0)
			var q := Town.dir(Town.PATHS[2]) * 42.0
			cam.look_at(Vector3(q.x, y + 2.0, q.y))
		"aerea_casas":
			var d := Town.dir(200.0)
			cam.global_position = Vector3(d.x * 80.0, y + 45.0, d.y * 80.0)
			cam.look_at(Vector3(0, y, 0))
		"noche":
			var d := Town.dir(0.0)
			cam.global_position = Vector3(d.x * 24.0, y + 3.0, d.y * 24.0)
			cam.look_at(Vector3(0, y + 3.0, 0))
	var fw := -cam.global_transform.basis.z
	var cp := Vector2(cam.global_position.x - fw.x * 2.5, cam.global_position.z - fw.z * 2.5) # detrás de la cámara, fuera de cuadro
	w.P.pos = Vector3(cp.x, w.ground_at(cp.x, cp.y, y + 2.0), cp.y) # la hierba y el detalle siguen al jugador
