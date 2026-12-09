## Capturas y vídeo del HUD nuevo (no es un test). Abre main.tscn con ventana (OpenGL), empieza la partida y guarda
## review/hud_*.png; con mode=video recorre el anillo (úsalo con --write-movie salida.avi --fixed-fps 30).
## Uso (desde godot/): godot --path . --script res://tools/shot_hud.gd -- out=/ruta [mode=shots|video] [estilo=clasico]
extends SceneTree

var out := "user://shots"
var mode := "shots"
var hstyle := "nuevo"
var main: Node = null
var _t := 0
var _step := 0
var _i := 0
var _wait := 0
var views := ["play", "radial", "radial_b", "quest", "map"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("mode="):
			mode = a.substr(5)
		elif a.begins_with("hud="):
			hstyle = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	if mode != "video": # el vídeo usa el tamaño de la ventana (si no, se recorta)
		root.size = Vector2i(1920, 1080)


func _process(_dt: float) -> bool:
	_t += 1
	if _t > 60 * 150:
		print("SHOT: tiempo agotado")
		return true
	var ui = main.ui
	if _step == 0:
		if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
			_step = 1
			_wait = 40
		return false
	if _step == 1:
		_wait -= 1
		if _wait <= 0:
			if ui.start.visible:
				ui.start_game()
			var w = main.world
			w.P.adm.god = true
			ui.set_setting("hud_style", hstyle)
			load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
			w.P.lvl = 12
			w.P.xp = 340
			w.P.hp = w.P.mhp() * 0.86
			w.P.inv.madera = 14
			w.P.inv.piedra = 6
			w.P.inv.pocion = 3
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_step = 2
			_wait = 70
		return false
	if mode == "video":
		return _video(ui)
	_wait -= 1
	if _wait > 0:
		return false
	if _step == 2: # preparar la vista
		var v: String = views[_i]
		match v:
			"radial":
				ui.open_radial()
				ui.radial.pin = 0
			"radial_b":
				ui.radial.pin = 2
			"quest":
				ui.radial.pin = -1
				ui.radial.close()
				load("res://scripts/sim/interact.gd").open_quest(main.world)
			"map":
				ui.close_panels()
				main.world.set_meta("ui", "map")
				main.world.ui_open = true
		_step = 3
		_wait = 30
		return false
	if _step == 3:
		var img := root.get_texture().get_image()
		var p := out.path_join("hud_%s.png" % views[_i])
		img.save_png(p)
		print("SHOT: ", p)
		_i += 1
		if _i >= views.size():
			return true
		_step = 2
		_wait = 4
	return false


## vídeo: 1 s quieto, abre el anillo, pasa por los 8 segmentos (14 fotogramas cada uno), lo cierra y 1 s más.
func _video(ui) -> bool:
	_wait -= 1
	var f := 70 - _wait
	if f == 30:
		ui.open_radial()
		ui.radial.pin = -1
	if f >= 40 and f < 40 + 8 * 14:
		ui.radial.pin = (f - 40) / 14
	if f == 40 + 8 * 14 + 10:
		ui.radial.pin = -1
		ui.radial.close()
	if _wait < -(40 + 8 * 14 + 10 + 45 - 70):
		return true
	return false
