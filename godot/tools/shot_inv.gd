## Capturas del inventario y el HUD (no es un test). Uso (desde godot/): godot --path . --script res://tools/shot_inv.gd -- out=/ruta [valle]
extends SceneTree

var out := "user://shots"
var main: Node = null
var _t := 0
var _step := 0
var _wait := 0
var _i := 0
var views := ["play", "bag", "eq", "hab", "craft", "atr", "pets", "mis", "quest", "map", "radial"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("vistas="): # p. ej. vistas=bag,radial
			views = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	root.size = Vector2i(1920, 1080)


func _process(_dt: float) -> bool:
	_t += 1
	if _t > 60 * 200:
		print("SHOT: tiempo agotado")
		return true
	var ui = main.ui
	if _step == 0:
		if main.world != null and main.world.generated and (main.terrain_node != null or main.get("valley_renderer") != null):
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
			load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
			load("res://scripts/sim/admin.gd").run_cmd(w, "/giveall")
			var EQ: Dictionary = load("res://scripts/data/ref_data.gd").t("EQUIP")
			for k in w.P.inv.keys(): # algunas piezas puestas, para ver las casillas llenas
				if EQ.has(k) and String(EQ[k].s) in ["yelmo", "armadura", "botas", "guantes"] and w.P.eq[EQ[k].s] == null:
					load("res://scripts/sim/inventory_ops.gd").use_item(w, k)
			w.P.lvl = 12
			w.P.xp = 340
			w.P.hp = w.P.mhp() * 0.86
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_step = 2
			_wait = 70
		return false
	_wait -= 1
	if _wait > 0:
		return false
	if _step == 2:
		var v: String = views[_i]
		var w = main.world
		match v:
			"bag", "eq", "hab", "craft", "atr", "pets", "mis", "build":
				w.set_meta("iv_tab", "quest" if v == "mis" else v) # «mis»: la pestaña Misiones del inventario
				ui.open_inv()
			"quest":
				ui.close_panels()
				load("res://scripts/sim/interact.gd").open_quest(w)
			"map":
				ui.close_panels()
				w.set_meta("ui", "map")
				w.ui_open = true
			"radial":
				ui.close_panels()
				w.ui_open = false
				w.set_meta("ui", "")
				ui.open_radial()
				ui.radial.pin = 2
		_step = 3
		_wait = 30
		return false
	if _step == 3:
		var p := out.path_join("%s.png" % views[_i])
		root.get_texture().get_image().save_png(p)
		print("SHOT: ", p)
		_i += 1
		if _i >= views.size():
			return true
		_step = 2
		_wait = 4
	return false
