## Pantalla «Personajes» (character_select.gd + character_preview.gd) y datos del creador (character_data.gd).
## Sin ventana: estado de nodos, datos, guardado y teclas. Cómo se ve: tools/shot_personajes.gd.
extends RefCounted

const CD := preload("res://scripts/data/character_data.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const World := preload("res://scripts/sim/world.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const CharSelect := preload("res://scripts/game/character_select.gd")
const SLOTS_TEST := "user://personajes-test.cfg"


func run(h) -> void:
	var orig := ElfSkin.choice()
	data_tests(h)
	slot_tests(h)
	menu_tests(h)
	ElfSkin.set_choice(orig, false)
	h.finished = true


func data_tests(h) -> void:
	var r := CD.roster()
	h.eq(r.size(), ElfSkin.SKINS.size(), "un personaje por aspecto de elf_skin.gd")
	for i in r.size():
		h.eq(String(r[i].skin), String(ElfSkin.SKINS[i]), "plantel en el orden de ElfSkin.SKINS (%d)" % i)
		h.ok(String(r[i].name) == String(ElfSkin.NAMES[r[i].skin]), "nombre de ElfSkin.NAMES")
		h.ok(String(r[i].race_name) != "Desconocida" and String(r[i].desc) != "", "raza y descripción")
	h.eq(String(r[0].rig), "hero", "el héroe usa hero_model.gd")
	ElfSkin.set_choice("", false)
	h.eq(CD.selected_index(), 0, "sin elección: el héroe")
	if ElfSkin.available():
		h.ok(CD.select(r[2], false), "elegir un elfo")
		h.eq(ElfSkin.choice(), String(r[2].skin), "la elección pasa a ElfSkin (aspecto.cfg)")
		h.eq(CD.selected_index(), 2, "índice del elegido")
	h.ok(not CD.select({"skin": "nadie"}, false), "aspecto desconocido: no cambia nada")
	h.ok(not CD.select({"skin": "oro", "locked": true}, false), "bloqueado: no se elige")
	ElfSkin.set_choice("", false)
	# creador: valores por defecto y validación
	var b := CD.blank("Aria")
	for k in CD.OPTIONS:
		h.eq(b[k], CD.OPTIONS[k][0][0], "por defecto: " + k)
	h.eq(b.race, "humano", "raza por defecto")
	var v := CD.validate({"name": "  Nombre larguísimo de más  ", "race": "orco", "hair": "trenza", "eyes": "#000000",
		"lvl": 999, "skin": 7, "extra": "x"})
	h.ok(String(v.name).length() <= 14 and String(v.name).begins_with("Nombre"), "nombre recortado a 14")
	h.eq(v.race, "orco", "raza conocida")
	h.eq(v.hair, "trenza", "peinado de la lista")
	h.eq(v.eyes, CD.OPTIONS.eyes[0][0], "color de ojos fuera de la lista → por defecto")
	h.eq(v.skin, CD.OPTIONS.skin[0][0], "piel de tipo erróneo → por defecto")
	h.eq(v.lvl, 200, "nivel limitado")
	h.ok(not v.has("extra"), "claves desconocidas fuera")
	h.eq(CD.validate(null).race, "humano", "basura → personaje en blanco")
	h.ok(CD.race_ready("elfo") and not CD.race_ready("enano"), "razas con cuerpo y razas aún sin modelo")


func slot_tests(h) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOTS_TEST))
	var s := CD.load_slots(SLOTS_TEST)
	h.eq(s.size(), CD.SLOTS, "ranuras vacías al empezar")
	h.eq(CD.free_slot(s), 0, "primera libre")
	var d := CD.blank("Kael")
	d.hair_col = "#5d4bb0"
	h.ok(CD.save_slot(1, d, SLOTS_TEST), "guarda la ranura 1")
	h.ok(not CD.save_slot(CD.SLOTS, d, SLOTS_TEST), "ranura fuera de rango")
	s = CD.load_slots(SLOTS_TEST)
	h.ok(s[0] == null and s[1] is Dictionary, "solo la ranura 1 ocupada")
	h.eq(s[1].name, "Kael", "nombre leído")
	h.eq(s[1].hair_col, "#5d4bb0", "color de pelo leído")
	CD.save_slot(1, null, SLOTS_TEST)
	h.ok(CD.load_slots(SLOTS_TEST)[1] == null, "borrar ranura")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOTS_TEST))


func menu_tests(h) -> void:
	var w = World.new()
	w.spawning = false
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	ui.start.visible = true
	var m = ui.menu
	h.ok(m.nav.has("personajes") and m.nav.personajes.text == "Personajes", "botón «Personajes» en el menú")
	h.ok(m.chars != null and m.chars.get_script() == CharSelect and not m.chars.visible, "pantalla cerrada al empezar")
	h.ok(m.chars.preview == null, "sin vista 3D mientras está cerrada (memoria)")
	m.nav.personajes.pressed.emit()
	var c = m.chars
	h.ok(c.visible and c.preview != null, "abre con vista 3D")
	h.ok(not m.center_col.visible and not m.news.visible, "tapa la portada")
	h.eq(c.cards.size(), ElfSkin.SKINS.size(), "una tarjeta por personaje")
	h.ok(c.new_card != null and c.new_card.disabled, "tarjeta «Crear personaje» vacía y deshabilitada")
	h.eq(c.cur, CD.selected_index(), "enfoca el elegido")
	h.eq(c.pick_btn.text, "Seleccionado", "el elegido no se vuelve a elegir")
	for i in 30:
		c.preview.tick(0.016)
	h.ok(c.preview.bodies.has(""), "cuerpo del héroe en la vista")
	if ElfSkin.available():
		h.ok(ui.handle_input(_key(KEY_DOWN)), "↓ la usa la pantalla")
		h.eq(c.cur, 1, "↓ enfoca el siguiente")
		h.eq(c.pick_btn.text, "Seleccionar", "otro personaje: se puede elegir")
		h.eq(c.preview.want_key, String(ElfSkin.SKINS[1]), "la vista pasa al nuevo")
		for i in 40:
			c.preview.tick(0.016)
		h.eq(c.preview.cur_key, String(ElfSkin.SKINS[1]), "transición terminada")
		h.eq(c.preview.phase, 0, "vista quieta")
		h.ok(c.preview.bodies[c.preview.cur_key].kind == "elf", "cuerpo de elfo")
		ElfSkin.set_choice("", false)
		c.lvl = 1
		c.focus(1)
		# Intro elige (sin escribir aspecto.cfg: headless)
		ui.handle_input(_key(KEY_ENTER))
		h.eq(ElfSkin.choice(), String(ElfSkin.SKINS[1]), "Intro elige el personaje")
		h.eq(m.char_pick.selected, 1, "el selector del perfil sigue la elección")
	var y0: float = c.preview.yaw
	ui.handle_input(_key(KEY_RIGHT))
	h.ok(c.preview.yaw > y0, "→ gira la vista")
	ui.handle_input(_key(KEY_ESCAPE))
	h.ok(not c.visible and c.preview == null, "Esc cierra y libera la vista")
	h.ok(m.center_col.visible and m.profile.visible, "vuelve la portada")
	h.eq(m.section, "inicio", "sigue en inicio")
	m.open_chars()
	m.set_paused(true, false)
	h.ok(not c.visible, "la pausa la cierra")
	ui.main = null
	ui.lan.stop_announcing()
	ui.get_parent().remove_child(ui)
	ui.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ajustes-headless.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://salas-headless.json"))


func _key(k: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	return e
