## HUD nuevo (hud_skin.gd, radial_menu.gd, hud_theme.gd): el anillo abre y cierra, cada segmento abre su panel,
## la opción «Estilo de HUD» cambia el aspecto y se guarda. Sin ventana: solo estado de nodos.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const Settings := preload("res://scripts/game/settings.gd")
const Radial := preload("res://scripts/game/radial_menu.gd")
const HSkin := preload("res://scripts/game/hud_skin.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const DT := 0.016


func key(k: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	return e


func click(ui, i: int) -> void: # pasa el ratón por el segmento i y pulsa
	ui.radial.hover = i
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	ui.radial._gui_input(e)


func run(h) -> void:
	# ---- geometría del anillo
	h.eq(Radial.index_at(Vector2(0, -80), 50, 100), 0, "arriba = Inventario")
	h.eq(Radial.index_at(Vector2(60, -60), 50, 100), 1, "arriba a la derecha = Equipo")
	h.eq(Radial.index_at(Vector2(80, 0), 50, 100), 2, "derecha = Habilidades")
	h.eq(Radial.index_at(Vector2(0, 80), 50, 100), 4, "abajo = Ajustes")
	h.eq(Radial.index_at(Vector2(-80, 0), 50, 100), 6, "izquierda = Fabricación")
	h.eq(Radial.index_at(Vector2(-60, -60), 50, 100), 7, "arriba a la izquierda = Personaje")
	h.eq(Radial.index_at(Vector2(0, 5), 50, 100), -1, "el centro no elige nada")
	h.eq(Radial.index_at(Vector2(300, 0), 50, 100), -1, "lejos del anillo no elige nada")
	h.eq(Radial.SEGS.size(), 8, "ocho segmentos")
	h.ok(HSkin.cell_color(10.0, 10.0).a > 0.9, "color de casilla del mapa")

	# ---- ajuste «Estilo de HUD»
	h.ok(Settings.SCHEMA.has("hud_style") and Settings.SCHEMA.hud_style[1] == "nuevo", "el estilo de HUD viene en «nuevo»")
	h.eq(Settings.sanitize({"hud_style": "raro"}).hud_style, "nuevo", "un valor raro vuelve a «nuevo»")
	h.eq(Settings.sanitize({"hud_style": "clasico"}).hud_style, "clasico", "«clasico» se respeta")

	var w = World.new()
	w.spawning = false
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	w.playing = true
	ui.refresh(w, "", DT)
	var hud = ui.hud
	h.ok(hud.new_style and hud.skin.visible, "por defecto: HUD nuevo")
	h.ok(not hud.compass.visible and not hud.hot_box.visible, "el HUD nuevo apaga la brújula y la barra clásicas")
	h.ok(hud.skin.known.count(1) > 0, "el minimapa va calculando casillas")
	ui.set_setting("hud_style", "clasico")
	ui.refresh(w, "", DT)
	h.ok(not hud.new_style and not hud.skin.visible, "«Clásico» apaga el skin")
	h.ok(hud.compass.visible and hud.hot_box.visible and hud.bars.hp.visible, "«Clásico» devuelve las piezas de siempre")
	h.eq(Settings.load_from(ui.settings_path).hud_style, "clasico", "el estilo se guarda en el fichero de ajustes")
	h.eq(Settings.hud_style, "clasico", "Settings.hud_style sigue al ajuste")
	# en clásico Tab sigue abriendo el inventario
	ui.handle_input(key(KEY_TAB))
	h.eq(Interact.ui(w), "inv", "clásico: Tab abre el inventario")
	ui.handle_input(key(KEY_TAB))
	h.eq(Interact.ui(w), "", "Tab lo cierra")
	ui.set_setting("hud_style", "nuevo")
	ui.refresh(w, "", DT)
	h.ok(hud.new_style and hud.skin.visible and not hud.compass.visible, "«Nuevo» vuelve a encender el skin")

	# ---- abrir y cerrar el anillo
	h.ok(ui.handle_input(key(KEY_TAB)), "Tab se consume")
	h.eq(Interact.ui(w), "radial", "Tab abre el anillo")
	h.ok(ui.radial.is_open and w.ui_open, "anillo abierto y juego en pausa de entrada")
	ui.handle_input(key(KEY_TAB))
	h.ok(not ui.radial.is_open and Interact.ui(w) == "" and not w.ui_open, "Tab lo cierra")
	ui.handle_input(key(KEY_TAB))
	ui.handle_input(key(KEY_ESCAPE))
	h.ok(not ui.radial.is_open and Interact.ui(w) == "", "Esc lo cierra")
	ui.handle_input(key(KEY_TAB))
	var rb := InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	rb.pressed = true
	ui.radial._gui_input(rb)
	h.ok(not ui.radial.is_open and Interact.ui(w) == "", "clic derecho lo cierra")
	# animación: crece y se desvanece en ~0,15 s
	ui.handle_input(key(KEY_TAB))
	ui.radial.t = 0.0
	ui.radial._process(0.05)
	h.ok(ui.radial.t > 0.2 and ui.radial.t < 0.5 and ui.radial.visible, "abre con fundido (0,15 s)")
	ui.radial._process(0.2)
	h.near(ui.radial.t, 1.0, 1e-6, "totalmente abierto")
	ui.handle_input(key(KEY_ESCAPE))
	# I, K y L siguen abriendo sus pestañas
	ui.handle_input(key(KEY_K))
	h.eq(String(w.get_meta("iv_tab")), "hab", "K sigue abriendo Habilidades")
	ui.handle_input(key(KEY_ESCAPE))

	# ---- cada segmento abre su panel
	var want := {"inv": ["inv", "bag"], "equipo": ["inv", "bag"], "hab": ["inv", "hab"], "fab": ["inv", "craft"], "pj": ["inv", "atr"], "mision": ["quest", ""], "mapa": ["map", ""]}
	for i in Radial.SEGS.size():
		var id: String = Radial.SEGS[i][0]
		if id == "ajustes":
			continue
		w.playing = true
		ui.open_radial()
		click(ui, i)
		h.eq(Interact.ui(w), want[id][0], "segmento %s abre el panel %s" % [id, want[id][0]])
		if want[id][1] != "":
			h.eq(String(w.get_meta("iv_tab")), want[id][1], "segmento %s: pestaña %s" % [id, want[id][1]])
		h.ok(not ui.radial.is_open, "tras elegir %s el anillo se cierra" % id)
		if id == "equipo":
			h.eq(ui.inv.fil, "eq", "Equipo filtra la mochila por equipo")
		if id == "mapa":
			ui.refresh(w, "", DT)
			h.ok(hud.skin.big, "el mapa grande se dibuja")
			ui.handle_input(key(KEY_ESCAPE))
			h.eq(Interact.ui(w), "", "Esc cierra el mapa")
		else:
			ui.close_panels()
		ui.inv.fil = "all"
	w.playing = true
	ui.open_radial()
	click(ui, 4)
	h.ok(ui.start.visible and not w.playing, "Ajustes abre las opciones (pausa)")
	ui.set_setting("hud_style", "nuevo")
	h.finished = true
