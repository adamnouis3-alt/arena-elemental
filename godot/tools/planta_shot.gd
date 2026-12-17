## Capturas del gólem del portal y de una planta (plantas.gd), para revisarlas a ojo (no es un test).
## Arranca la escena principal en la planta pedida sin tocar la partida guardada y guarda varias vistas en PNG.
## Uso (desde godot/, con ventana: hace falta GPU):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://tools/planta_shot.gd -- out=C:/ruta planta=2
extends SceneTree

const Plantas := preload("res://scripts/world/plantas.gd")
var out := "user://planta_shots"
var planta := 2
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("planta=") and a.substr(7).is_valid_int():
			planta = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	Plantas.arriving = planta
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false # nunca la partida del jugador
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(nm: String, pos: Vector3, look: Vector3) -> void:
	main.cam.position = pos
	main.cam.look_at(look, Vector3.UP)
	await _frames(4)
	root.get_texture().get_image().save_png(out.path_join("planta%d_%s.png" % [planta, nm]))


func _run() -> void:
	main.finish_terrain(true)
	main.finish_world(true)
	main.world.day_t = 0.32 # de día
	main.world.spawning = false
	await _frames(40)
	main.set_process(false)
	main.ui.visible = false
	await _shot("golem", Vector3(4, 5.5, 13), Vector3(0, 3.2, 0))
	await _shot("golem_lado", Vector3(11, 4, 3), Vector3(0, 3, 0))
	await _shot("plaza", Vector3(0, 22, 48), Vector3(0, 2, 0))
	await _shot("vista", Vector3(0, 90, 170), Vector3(0, 10, -60))
	await _shot("vista2", Vector3(-160, 70, -40), Vector3(60, 10, 40))
	await _shot("sur", Vector3(0, 55, 50), Vector3(0, 15, 200))
	main.env.fog_enabled = false # vista de mapa: toda la planta desde arriba, norte arriba
	main.cam.far = 2000
	main.cam.fov = 70
	await _shot("mapa", Vector3(0, 520, 1), Vector3(0, 0, 0))
	quit()
