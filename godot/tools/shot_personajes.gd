## Capturas de la pantalla «Personajes» (character_select.gd) en el juego real y retratos de las tarjetas.
## godot --path . --resolution 1600x900 --position -4000,-4000 --script res://tools/shot_personajes.gd -- out=<carpeta> [retratos]
## · Capturas: portada con el botón, pantalla abierta, transición, cada personaje, girado, elegido y al cerrar.
## · `retratos`: además dibuja el busto de cada personaje en res://assets/ui/menu/avatar_<aspecto>.png (512 px, fondo
##   transparente). Los usan las tarjetas y el avatar del perfil del menú.
## Deja la elección de personaje como estaba (user://aspecto.cfg).
extends SceneTree

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Preview := preload("res://scripts/game/character_preview.gd")

var main: Node
var out := "user://capturas_personajes"
var portraits := false
var shots := []
var cur := 0
var step := 0
var wait := 0
var orig := ""
var pv # vista para los retratos
var pi := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a == "retratos":
			portraits = true
	DirAccess.make_dir_recursive_absolute(out)
	orig = ElfSkin.choice()
	ElfSkin.set_choice("", false)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	shots = [
		["pj_portada", 0, "esperar_mundo"],
		["pj_abierto", 70, "abrir"],
		["pj_transicion", 7, "foco1"],
		["pj_elfo_negro", 55, ""],
		["pj_elfo_oro", 70, "foco2"],
		["pj_girado", 40, "girar"],
		["pj_elegido", 40, "elegir"],
		["pj_elfo_plata", 70, "foco3"],
		["pj_cerrado", 40, "cerrar"],
	]


func _menu():
	return main.ui.menu if main.get("ui") != null and main.ui != null else null


func _act(m, a: String) -> void:
	match a:
		"abrir":
			m.nav.personajes.pressed.emit()
		"foco1":
			m.chars.focus(1)
		"foco2":
			m.chars.focus(2)
		"foco3":
			m.chars.focus(3)
		"girar":
			m.chars.preview.nudge(1.6)
		"elegir":
			m.chars.confirm()
		"cerrar":
			m.chars.close()


func _process(_dt: float) -> bool:
	var m = _menu()
	if m == null:
		return false
	if cur >= shots.size():
		return _portraits(m)
	var s: Array = shots[cur]
	if step == 0:
		wait = int(s[1])
		_act(m, String(s[2]))
		step = 1
		return false
	if String(s[2]) == "esperar_mundo" and not (main.world != null and main.world.generated and main.load_progress() >= 1.0):
		return false
	wait -= 1
	if wait > 0:
		return false
	root.get_texture().get_image().save_png(out.path_join(String(s[0]) + ".png"))
	print("PJ: ", s[0], " abierta=", m.chars.visible, " foco=", m.chars.cur, " elegido=", ElfSkin.choice(), " fps=", Engine.get_frames_per_second())
	step = 0
	cur += 1
	return false


## Retratos: una vista cuadrada aparte, cámara al busto, un personaje cada 40 fotogramas.
func _portraits(_m) -> bool:
	if not portraits:
		return _end()
	if pv == null:
		pv = Preview.new()
		pv.size = Vector2(512, 512)
		pv.position = Vector2(0, 0)
		root.add_child(pv)
		pv.motes.visible = false
		pi = 0
		wait = 0
	var skins: Array = ElfSkin.SKINS
	if pi >= skins.size():
		return _end()
	if wait == 0:
		pv.want_key = String(skins[pi])
		pv._swap_now() # sin transición
		pv.phase = 0
		pv.yaw = -0.3
		pv.idle_t = -999.0
		var head := 1.6 if String(skins[pi]) == "" else 1.66
		pv.cam.fov = 24.0
		pv.cam.look_at_from_position(Vector3(0.0, head + 0.06, 1.25), Vector3(0, head - 0.02, 0), Vector3.UP)
	wait += 1
	if wait < 40:
		return false
	var img: Image = pv.vp.get_texture().get_image()
	var p := ProjectSettings.globalize_path("res://assets/ui/menu/avatar_%s.png" % skins[pi])
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	img.save_png(p)
	img.save_png(out.path_join("avatar_%s.png" % skins[pi]))
	print("RETRATO: ", p)
	pi += 1
	wait = 0
	return false


func _end() -> bool:
	ElfSkin.set_choice(orig, true)
	return true
