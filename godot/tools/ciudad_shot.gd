## Capturas de las casas de las ciudades (plantas/ciudades.gd) en el juego, para revisarlas a ojo (no es un test):
## por fuera, por dentro y en el piso de arriba de la primera casa colocada, de día y de noche.
## Uso (desde godot/, con ventana: hace falta GPU):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://tools/ciudad_shot.gd -- out=C:/ruta [casa=N]
extends SceneTree

const Plantas := preload("res://scripts/world/plantas.gd")
const Ciudades := preload("res://scripts/world/plantas/ciudades.gd")
var out := "user://ciudad_shots"
var casa := 0
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("casa=") and a.substr(5).is_valid_int():
			casa = int(a.substr(5))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	Plantas.arriving = 2
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false # nunca la partida del jugador
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Punto de la casa (x, y, z locales: frente hacia +Z) en el mundo.
func _w(c: Dictionary, x: float, y: float, z: float) -> Vector3:
	var q := Ciudades.rot(int(c.rot), x, z)
	return Vector3(float(c.x) + q.x, float(c.y) + y, float(c.z) + q.y)


func _shot(nm: String, pos: Vector3, look: Vector3) -> void:
	main.cam.position = pos
	main.cam.look_at(look, Vector3.UP)
	await _frames(6)
	root.get_texture().get_image().save_png(out.path_join("casa_%s.png" % nm))


func _run() -> void:
	main.finish_terrain(true)
	main.finish_world(true)
	main.world.day_t = 0.32 # de día
	main.world.spawning = false
	var cs: Array = Ciudades.list(main.world)
	if cs.is_empty():
		print("no hay casas")
		quit()
		return
	if casa < 0: # vistas de las ciudades enteras: desde el aire y a pie de calle
		var P2 = load("res://scripts/world/plantas/planta2.gd")
		main.set_process(false)
		main.ui.visible = false
		main.cam.fov = 60
		for C in P2.CITIES:
			var o := Vector3(float(C.x), float(C.y), float(C.z))
			main.world.P.pos = o + Vector3(0, 0.5, 0)
			main.set_process(true)
			await _frames(30)
			main.set_process(false)
			await _shot("%s_aire" % C.clan, o + Vector3(-150, 105, 150), o)
			await _shot("%s_cenit" % C.clan, o + Vector3(0, 230, 0.1), o)
			await _shot("%s_calle" % C.clan, o + Vector3(0, 1.7, 0) + (Vector3(0, 0, 40) if int(C.eje) == 0 else Vector3(40, 0, 0)), o + Vector3(0, 2.5, 0))
		quit()
		return
	var c: Dictionary = cs[casa]
	var D: Dictionary = Ciudades.data()[c.v]
	var w := float(D.w)
	var d := float(D.d)
	main.world.P.pos = _w(c, 0, 0.5, d / 2 + 6) # el jugador delante, para que se dibuje el interior
	await _frames(40)
	main.set_process(false)
	main.ui.visible = false
	main.cam.fov = 70
	await _shot("fuera", _w(c, -w * 1.2, 5.5, d * 1.6), _w(c, 0, 3.2, 0))
	await _shot("frente", _w(c, 1.0, 1.7, d / 2 + 4.5), _w(c, 0, 1.8, 0))
	await _shot("dentro", _w(c, w / 2 - 0.7, 1.9, d / 2 - 0.9), _w(c, -w / 2 + 1.5, 1.2, -d / 2 + 1.0))
	await _shot("arriba", _w(c, w / 2 - 0.5, 5.3, d / 2 - 1.3), _w(c, -w / 2 + 1.0, 4.2, -d / 2 + 0.5))
	main.world.day_t = 0.9 # de noche
	main.set_process(true)
	await _frames(20)
	main.set_process(false)
	await _shot("noche", _w(c, 1.0, 1.7, d / 2 + 6.5), _w(c, 0, 2.2, 0))
	quit()
