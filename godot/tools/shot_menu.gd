## Capturas del menú principal en el juego real: portada (cargando y cargado), secciones (noticia, correo, opciones,
## crear sala, guía) y la cinemática de Jugar en varios momentos hasta entrar al mundo.
## godot --path . --resolution 1600x900 --script res://tools/shot_menu.gd -- out=<carpeta> [solo=a,b]
extends SceneTree

var main: Node
var out := "user://capturas_menu"
var solo := []
var step := 0
var wait := 0
var shots := [] # [nombre, fotogramas de espera, acción]
var cur := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("solo="):
			solo = a.substr(5).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	shots = [
		["menu_cargando", 20, ""],
		["menu_portada", 0, "esperar_mundo"],
		["menu_noticia", 30, "noticia"],
		["menu_correo", 30, "correo"],
		["menu_opciones", 30, "opciones"],
		["menu_crear", 30, "crear"],
		["menu_guia", 30, "guia"],
		["menu_hover", 30, "hover"],
		["cine_1", 60, "jugar"],
		["cine_2", 90, ""],
		["cine_3", 90, ""],
		["cine_4", 70, ""],
		["cine_mundo", 180, ""],
	]


func _menu():
	return main.ui.menu if main.get("ui") != null and main.ui != null else null


func _process(_dt: float) -> bool:
	var m = _menu()
	if m == null:
		return false
	if cur >= shots.size():
		return true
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
	if solo.is_empty() or solo.has(String(s[0])):
		root.get_texture().get_image().save_png(out.path_join(String(s[0]) + ".png"))
		print("MENU: ", s[0], " progreso=", snappedf(main.load_progress(), 0.01), " seccion=", m.section, " panel=", m._margin.visible, " centro=", m.center_col.visible, " cine=", m.cine, " start=", main.ui.start.visible, " fps=", Engine.get_frames_per_second())
	step = 0
	cur += 1
	return false


func _act(m, a: String) -> void:
	match a:
		"esperar_mundo":
			wait = 40 # tras la carga
		"noticia":
			m.open_news(m.news.entries[0])
		"correo":
			m.open_mail(m.mail.in_cat("recompensas")[0])
		"opciones":
			m.show_section("opciones")
		"crear":
			m.show_section("crear")
		"guia":
			m.show_section("inicio_guia")
		"hover":
			m.show_section("inicio")
			m.nav.crear._set_hot(true)
		"jugar":
			m.nav.crear._set_hot(false)
			m.play_pressed()
