## Menú principal a pantalla completa (no está en mundo.html, que solo tenía la tarjeta #start).
## Lo crea ui_root.gd dentro de `start` (el ColorRect con el sombreado de viñeta), así que todo lo que
## muestra u oculta `start` sigue funcionando. Detrás se ve el mundo en 3D girando (main.gd _update_cam).
##
##  ┌ emblema animado ┐  ┌──────────── panel de contenido (cambia con fundido + deslizamiento) ────────────┐
##  │ Tu nombre       │  │ inicio:   «Imágenes del juego» (capturas reales del mundo) + cómo se juega   │
##  │┌ navegación ───┐│  │ crear:    explicación, «Daño entre amigos», Crear sala → código + Copiar     │
##  ││ Jugar         ││  │ unirse:   «Partidas públicas»: tarjetas en tu red / guardadas, IP:PUERTO    │
##  ││ Crear sala    ││  │ opciones: pestañas Gráficos / Controles (tabla de teclas) / Sonido          │
##  ││ Unirse a una… ││  │                                                                              │
##  ││ Opciones      ││  │                                                                              │
##  ││ Salir         ││  │                                                                              │
##  │└───────────────┘│  │                                                                              │
##  │ versión / aviso │  └──────────────────────────────────────────────────────────────────────────────┘
##
## Aspecto: rejilla de 8 px (SP), un Theme propio para los controles del menú (campos, listas, deslizadores,
## casillas, barras de desplazamiento), paneles oscuros translúcidos con borde dorado fino y sombra, y un
## degradado a la izquierda sobre el mundo 3D para que el texto se lea. Los botones de navegación tienen
## estado normal / encima (animado) / foco (mando) / seleccionado (barra de acento dorada). Las animaciones
## son Tweens cortos; nada del estado que comprueban los tests depende de que terminen.
##
## Galería: cada SHOT_EVERY s, con el menú visible y el mundo generado, una SubViewport con su propia
## Camera3D (mismo World3D que la vista principal, otro ángulo de la órbita) renderiza una vez y se guarda
## como PNG en user://capturas (máximo 8); al abrir el juego se cargan las últimas. Nada de esto en headless.
## La lógica de red (host_room, show_join, _render_join…) sigue en ui_root.gd; aquí solo hay vista.
extends Control

signal section_changed(old: String, new: String)

const Kit := preload("res://scripts/game/ui_kit.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const MenuEmblem := preload("res://scripts/game/menu_emblem.gd")
const MenuCamera := preload("res://scripts/game/menu_camera.gd")
const Settings := preload("res://scripts/game/settings.gd")
const UpdateCheck := preload("res://scripts/game/update_check.gd")

const SECTIONS := ["inicio", "crear", "unirse", "opciones"]
const OPT_TABS := ["graficos", "controles", "sonido"]
const OPT_TAB_NAMES := ["Gráficos", "Controles", "Sonido"]
const SHOT_DIR := "user://capturas"
const SHOT_MAX_FILES := 8
const SHOT_SHOWN := 5
const SHOT_FIRST := 1.5
const SHOT_EVERY := 4.0
const SHOT_SIZE := Vector2i(960, 540)
const CYCLE_EVERY := 4.5
const FADE := 0.8

const GOLD := Color("#e9c46a")
const GOLD_LIGHT := Color("#fff2c8")
const INK := Color("#1b1407") # text on gold
const TXT := Color("#f1ece4")
const MUTED := Color("#aaa59c")
const PANEL_BG := Color(0.07, 0.06, 0.16, 0.86) # estilo anime: azul-violeta noche translúcido
const CARD_BG := Color(0.12, 0.09, 0.26, 0.42)
const NAV_BG := Color(0.05, 0.055, 0.08, 0.0)
const GLOW := Color(0.5, 0.35, 1.0, 0.3) # halo violeta de los paneles
const SP := 8 # spacing grid unit
const LEFT_W := Vector2(400, 480) # left column width range (follows the window width)
const CONTENT_MAX_W := 1080.0 # wider windows show more of the 3D world on the right
const SEC_TIME := 0.22 # section fade/slide
const HOVER_TIME := 0.16

const KEYS := [
	["W A S D / flechas", "Moverse"], ["Ratón", "Mirar"], ["Clic izquierdo", "Con espada: tajo (los tajos seguidos alternan lado; mantener = golpe potente; pulsar durante el golpe = combo). Con arco: mantener = tensar, soltar = disparar"],
	["F", "Con espada: golpe potente. Con báculo: escudo del elemento (2 s, 20 de maná)"],
	["Clic derecho (mantener)", "Con espada: guardia (parada justo antes del golpe y abre un contraataque; mantenida, bloqueo). Durante la carga del golpe: finta a la guardia. Con báculo: ataque poderoso (3 s, 33 de maná)"],
	["Alt / botón central", "Patada: rompe la guardia del enemigo"],
	["Rueda (con espada)", "Arriba: golpe descendente (más fuerte) · Abajo: estocada (más alcance). Durante la carga: cambia el golpe; durante el golpe: combo"], ["Q (con espada)", "Finta: cancela la carga del golpe (12 de estamina)"], ["Mayús", "Correr (mantener; sin ella andas) y carrera libre: salta vallas y muros bajos, trepa salientes y paredes, salta huecos, rueda al caer · A caballo: galopar"],
	["Espacio", "Saltar (tres veces: volar)"], ["Z", "Agacharse / sigilo (mantener; en Opciones: alternar)"],
	["C", "Esquivar"], ["E", "Usar, recoger, domar, hablar (mantener: forzar o abrir una celda)"], ["N", "Alternar agacharse"], ["H", "Montar / bajar"], ["G", "Volar"],
	["Z (volando)", "Bajar (Espacio: subir · Mayús avanzando: turbo)"], ["1 – 8", "Elegir elemento"], ["Q / rueda (con báculo)", "Siguiente elemento"],
	["J", "Lanzar arma (la de la mano; recógela con E)"], ["U", "Lanzar arrojadiza (jabalina, hacha o cuchillo)"],
	["X", "Arma / báculo"], ["R", "Con báculo: ulti (10 s, todo el maná, mínimo 100)"], ["Y", "Comer"], ["L", "Atributos y clase"], ["T", "Poción"], ["9", "Cuerno: llama a tus mascotas y hombres, y asusta a los enemigos débiles (20 s)"], ["V", "Primera / tercera persona"],
	["B", "Construir (1-6 pieza, R girar, clic colocar, X quitar)"],
	["P / N / K (construyendo)", "Plano gratis · casas hechas (Cabaña, Casa de piedra, Torre de vigía, Muralla) · contratar constructores con monedas"],
	["I / Tab", "Mochila"],
	["P", "Mascotas: órdenes a todas o a la que apuntas (1 seguir · 2 esperar · 3 atacar tu objetivo · 4 defenderte · 5 pasivo · 6 volver), montura y alforjas"],
	["O", "Mando: órdenes a tus hombres de la colina (1 seguir · 2 esperar · 3 atacar tu objetivo · 4 a casa · 5 llamar) y mapa de guerra"],
	["º / F2", "Consola de administrador"], ["Esc", "Pausa (guarda) / cerrar panel"], ["F5", "Guardar partida"], ["M", "Envainar / desenvainar el arma"],
]

var ui = null # ui_root.gd
var section := "inicio"
var panels := {} # section -> ScrollContainer
var pages := {} # section -> VBoxContainer (its content)
var nav := {} # "jugar" | "crear" | "unirse" | "opciones" | "salir" -> Button
var paused := false
var hosting := false

var emblem: Control
var name_input: LineEdit
var play_btn: Button
var coop_row: VBoxContainer # the "Crear sala" + "Unirse a una partida" nav buttons
var stack: Control
var load_label: Label
var net_label: Label
var version_label: Label
## Credits line of the menu.
const CREDITS := "Motor: Godot Engine (MIT)."
var update_row: PanelContainer
var update_label: Label
# crear
var ff_check: CheckButton
var host_btn: Button
var room_box: VBoxContainer
var room_code_label: Label
var copy_btn: Button
var net_code_label: Label # Internet code (upnp_port.gd), "" until the router answers
var net_copy_btn: Button
var net_status: Label
# unirse
var join_box: VBoxContainer
var lan_list: VBoxContainer
var saved_list: VBoxContainer
var code_input: LineEdit
var room_name_input: LineEdit
# opciones
var opt_tab := "graficos"
var opt_pages := {}
var opt_tab_btns := {}
var char_pick: OptionButton # selector de personaje de la pantalla de inicio
var _char_opt: OptionButton # el mismo, en Opciones → Controles
var opt_ctrls := {} # settings key -> OptionButton | HSlider | CheckButton
var opt_vals := {} # settings key -> Label (slider value)
var _syncing := false
# galería
var shots: Array = [] # Texture2D, oldest first (at most SHOT_SHOWN)
var shot_idx := 0
var shot_dir := SHOT_DIR
var capture_enabled := DisplayServer.get_name() != "headless"
var gal_a: TextureRect
var gal_b: TextureRect
var gal_empty: Label
var thumbs: HBoxContainer
var cap_vp: SubViewport
var cap_cam: Camera3D
var _cap_t := 0.0
var _cap_n := 0
var _capturing := false
var _cycle_t := 0.0
var _sec_tween: Tween
var _gal_tween: Tween
# layout / look
var _margin: MarginContainer
var _left: VBoxContainer
var _content: PanelContainer
var _serif: Font # section headers (a system serif when there is one; else the default font)
var _row_sb: StyleBoxFlat # card behind each room row (drawn by the lists)
var pad_mode := false # a controller was used: nav buttons take focus


func _init() -> void:
	name = "main_menu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_serif = _header_font()
	theme = _make_theme()
	_row_sb = Kit.box(Color(1, 1, 1, 0.045), Color(GOLD, 0.16), 8, 1, 0)


## Builds every node. `how_to` = BBCode lines for «Cómo se juega» (ui_root START_LI).
func build(ui_root, how_to: Array) -> void:
	ui = ui_root
	add_child(_backdrop_shade())
	_margin = MarginContainer.new()
	_margin.name = "layout"
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SP * 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(row)
	_left = _build_left()
	row.add_child(_left)
	var right := PanelContainer.new()
	right.name = "content"
	right.size_flags_horizontal = Control.SIZE_FILL # width set by _relayout
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pst := Kit.box(PANEL_BG, Color(GOLD, 0.55), 18, 1, 0)
	pst.content_margin_left = SP * 4
	pst.content_margin_right = SP * 2 # the scrollbar sits in the right gutter
	pst.content_margin_top = SP * 3
	pst.content_margin_bottom = SP * 3
	pst.shadow_color = GLOW
	pst.shadow_size = 22
	pst.shadow_offset = Vector2(0, 4)
	right.add_theme_stylebox_override("panel", pst)
	Kit.ornate(right, 18) # esquinas doradas, degradado y filigrana
	row.add_child(right)
	_content = right
	stack = Control.new()
	stack.clip_contents = true
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(stack)
	_build_home(how_to)
	_build_create()
	_build_join()
	_build_options()
	sync_char()
	for s in SECTIONS:
		var on: bool = s == section
		panels[s].visible = on
		pages[s].visible = on
	_mark_active()
	resized.connect(_relayout)
	_relayout()


## Margins and left-column width follow the window (1280×720 … 1920×1080 and up).
func _relayout() -> void:
	var w := size.x if size.x > 0.0 else 1280.0
	var h := size.y if size.y > 0.0 else 720.0
	var mx := int(clampf(w * 0.03, SP * 3, SP * 7))
	var my := int(clampf(h * 0.035, 20, SP * 6))
	_margin.add_theme_constant_override("margin_left", mx)
	_margin.add_theme_constant_override("margin_right", mx)
	_margin.add_theme_constant_override("margin_top", my)
	_margin.add_theme_constant_override("margin_bottom", my)
	var short := h < 800.0 # 720p: a slightly smaller emblem leaves room for the update banner
	emblem.set_compact(Vector2(LEFT_W.x, 112 if short else 128), 40 if short else 44)
	var lw := clampf(w * 0.27, LEFT_W.x, LEFT_W.y)
	_left.custom_minimum_size.x = lw
	_content.custom_minimum_size.x = clampf(w - 2.0 * mx - lw - SP * 4, 0.0, CONTENT_MAX_W)


## Darkens the left side and the bottom over the 3D world so the navigation reads well (on top of
## ui_root's vignette shader on `start`).
func _backdrop_shade() -> Control:
	var c := Control.new()
	c.name = "backdrop_shade"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := _gradient_rect([0.0, 0.32, 0.62], [Color(0.01, 0.012, 0.025, 0.72), Color(0.01, 0.012, 0.025, 0.4), Color(0.01, 0.012, 0.025, 0.0)], Vector2(1, 0))
	side.name = "shade_left"
	c.add_child(side)
	var bottom := _gradient_rect([0.0, 0.7, 1.0], [Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.01, 0.01, 0.02, 0.45)], Vector2(0, 1))
	bottom.name = "shade_bottom"
	c.add_child(bottom)
	return c


func _gradient_rect(offs: Array, cols: Array, dir: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256 if dir.x > 0.0 else 4
	gt.height = 256 if dir.y > 0.0 else 4
	gt.fill_from = Vector2.ZERO
	gt.fill_to = dir
	var t := TextureRect.new()
	t.texture = gt
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A serif for headers when the system has one (Godot falls back to its default font otherwise).
static func _header_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia",
		"DejaVu Serif", "Liberation Serif", "Noto Serif", "serif"])
	f.font_weight = 600
	return f


## Theme for every menu control that has no own overrides (fields, lists, sliders, toggles, scrollbars).
func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", TXT)
	var fc := {"font_color": TXT, "font_hover_color": Color.WHITE, "font_pressed_color": GOLD,
		"font_hover_pressed_color": GOLD_LIGHT, "font_focus_color": Color.WHITE, "font_disabled_color": Color(TXT, 0.4)}
	for ty in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		for k in fc:
			t.set_color(k, ty, fc[k])
	# OptionButton (dropdowns)
	var ob := Kit.box(Color(0.04, 0.045, 0.065, 0.85), Color(GOLD, 0.25), 8, 1, SP)
	ob.content_margin_left = 12
	t.set_stylebox("normal", "OptionButton", ob)
	var obh := Kit.box(Color(0.08, 0.085, 0.11, 0.95), Color(GOLD, 0.7), 8, 1, SP)
	obh.content_margin_left = 12
	t.set_stylebox("hover", "OptionButton", obh)
	t.set_stylebox("pressed", "OptionButton", obh)
	t.set_stylebox("hover_pressed", "OptionButton", obh)
	t.set_stylebox("disabled", "OptionButton", Kit.box(Color(0.04, 0.045, 0.065, 0.4), Color(GOLD, 0.1), 8, 1, SP))
	t.set_stylebox("focus", "OptionButton", _focus_box(8))
	# toggles: no box, gold text when on
	var none := StyleBoxEmpty.new()
	none.set_content_margin_all(4)
	for ty in ["CheckButton", "CheckBox"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, ty, none)
		t.set_stylebox("focus", ty, _focus_box(6))
	# dropdown lists
	t.set_stylebox("panel", "PopupMenu", Kit.box(Color(0.05, 0.055, 0.08, 0.97), Color(GOLD, 0.35), 8, 1, 6))
	t.set_stylebox("hover", "PopupMenu", Kit.box(Color(GOLD, 0.2), Color(0, 0, 0, 0), 6, 0, 4))
	t.set_color("font_color", "PopupMenu", TXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color(TXT, 0.35))
	t.set_constant("v_separation", "PopupMenu", SP)
	# sliders: dark track, gold fill
	var track := Kit.box(Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.1), 4, 1, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var fill := Kit.box(Color(GOLD, 0.8), Color(0, 0, 0, 0), 4, 0, 0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", fill)
	var fill_h := fill.duplicate() as StyleBoxFlat
	fill_h.bg_color = GOLD
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_h)
	# text fields
	var le := Kit.box(Color(0.035, 0.04, 0.06, 0.85), Color(GOLD, 0.28), 8, 1, SP)
	le.content_margin_left = 12
	le.content_margin_right = 12
	t.set_stylebox("normal", "LineEdit", le)
	var lef := Kit.box(Color(0, 0, 0, 0), GOLD, 8, 2, SP)
	lef.expand_margin_left = 1
	lef.expand_margin_right = 1
	lef.expand_margin_top = 1
	lef.expand_margin_bottom = 1
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_stylebox("read_only", "LineEdit", le)
	t.set_color("font_color", "LineEdit", TXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.75))
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.35))
	# thin scrollbars
	var sc := Kit.box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 4, 0, 0)
	sc.content_margin_left = 3
	sc.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", sc)
	t.set_stylebox("scroll_focus", "VScrollBar", sc)
	for st in [["grabber", 0.35], ["grabber_highlight", 0.55], ["grabber_pressed", 0.75]]:
		t.set_stylebox(st[0], "VScrollBar", Kit.box(Color(GOLD, st[1]), Color(0, 0, 0, 0), 4, 0, 0))
	# separators
	var line := StyleBoxLine.new()
	line.color = Color(GOLD, 0.16)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", SP * 2)
	t.set_stylebox("panel", "TooltipPanel", Kit.box(Color(0.05, 0.055, 0.08, 0.96), Color(GOLD, 0.35), 6, 1, 6))
	t.set_color("font_color", "TooltipLabel", TXT)
	return t


## Visible keyboard/controller focus ring (drawn over the normal style).
func _focus_box(radius: int) -> StyleBoxFlat:
	var f := Kit.box(Color(0, 0, 0, 0), Color(GOLD_LIGHT, 0.9), radius, 2, 0)
	f.draw_center = false
	f.expand_margin_left = 3
	f.expand_margin_right = 3
	f.expand_margin_top = 3
	f.expand_margin_bottom = 3
	return f


# ---------------- left column ----------------
func _build_left() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "left"
	v.custom_minimum_size.x = LEFT_W.x
	v.add_theme_constant_override("separation", 12)
	emblem = MenuEmblem.new() # animated logo: title + the six element orbs (menu_emblem.gd)
	emblem.set_compact(Vector2(LEFT_W.x, 128), 44)
	v.add_child(emblem)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 6)
	v.add_child(who)
	who.add_child(_caption("NOMBRE DEL JUGADOR"))
	name_input = LineEdit.new()
	name_input.name = "name"
	name_input.placeholder_text = "Tu nombre"
	name_input.max_length = 14
	name_input.custom_minimum_size = Vector2(0, 44)
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.add_theme_font_size_override("font_size", 16)
	who.add_child(name_input)
	who.add_child(_caption("PERSONAJE"))
	char_pick = OptionButton.new() # héroe o elfo (elf_skin.gd); se guarda en user://aspecto.cfg y sigue a F6
	char_pick.name = "char_pick"
	char_pick.focus_mode = Control.FOCUS_NONE
	char_pick.custom_minimum_size = Vector2(0, 40)
	char_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ElfSkin.SKINS:
		char_pick.add_item(String(ElfSkin.NAMES[k]))
	char_pick.item_selected.connect(_pick_char)
	who.add_child(char_pick)
	# navigation card
	var navp := PanelContainer.new()
	navp.name = "nav"
	var nst := Kit.box(Color(0.07, 0.055, 0.16, 0.72), Color(GOLD, 0.5), 16, 1, 10)
	nst.shadow_color = GLOW
	nst.shadow_size = 16
	nst.shadow_offset = Vector2(0, 4)
	navp.add_theme_stylebox_override("panel", nst)
	Kit.ornate(navp, 16)
	v.add_child(navp)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	navp.add_child(nv)
	play_btn = _nav_button("Jugar", "play", true)
	nv.add_child(play_btn)
	nav.jugar = play_btn
	nav.guardar = _nav_button("Guardar partida", "nav_guardar") # solo en pausa (también F5 jugando)
	nav.guardar.pressed.connect(_save_pressed)
	nav.guardar.visible = false
	nv.add_child(nav.guardar)
	nv.add_child(_spacer(4))
	coop_row = VBoxContainer.new()
	coop_row.add_theme_constant_override("separation", 6)
	nav.crear = _nav_button("Crear sala", "nav_crear")
	nav.crear.pressed.connect(show_section.bind("crear"))
	coop_row.add_child(nav.crear)
	nav.unirse = _nav_button("Unirse a una partida", "nav_unirse")
	nav.unirse.pressed.connect(func(): ui.show_join(true))
	coop_row.add_child(nav.unirse)
	nv.add_child(coop_row)
	nav.opciones = _nav_button("Opciones", "nav_opciones")
	nav.opciones.pressed.connect(show_section.bind("opciones"))
	nv.add_child(nav.opciones)
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", SP)
	nv.add_child(sep)
	nav.salir = _nav_button("Salir", "nav_salir")
	nav.salir.pressed.connect(func(): ui.quit_game())
	nv.add_child(nav.salir)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)
	load_label = Kit.label("Cargando el mundo…", 14, MUTED)
	v.add_child(load_label)
	net_label = _wrap(Kit.label("", 13, Color("#ffb070")))
	net_label.custom_minimum_size.x = LEFT_W.x - SP * 2
	v.add_child(net_label)
	update_row = PanelContainer.new() # "Nueva versión disponible" + Descargar (update_check.gd)
	update_row.name = "update_banner"
	update_row.add_theme_stylebox_override("panel", Kit.box(Color("#0f2a1a", 0.9), Color("#9ae8a8", 0.7), 10, 1, SP))
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", SP)
	update_row.add_child(uh)
	update_label = _wrap(Kit.label("", 13, Color("#9ae8a8")))
	update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(update_label)
	var dl_btn := Kit.button("Descargar", Color("#9ae8a8"), Color(0, 0, 0, 0), Color("#0f2a1a"), 13, 32)
	dl_btn.name = "update"
	dl_btn.pressed.connect(func(): OS.shell_open(ui.update_url))
	uh.add_child(dl_btn)
	update_row.visible = false
	v.add_child(update_row)
	version_label = Kit.label("v" + UpdateCheck.current_version(), 12, Color(MUTED, 0.7))
	v.add_child(version_label)
	return v


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Small tracked-out caption above a field.
func _caption(text: String) -> Label:
	var l := Kit.label(text, 11, Color(GOLD, 0.75))
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## Left-column navigation button. One StyleBoxFlat per button is tweened between the states
## normal / hot (mouse over or controller focus) / selected (current section: gold accent bar).
func _nav_button(text: String, nm: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # FOCUS_ALL once a controller is used (_input)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER if primary else HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 52 if primary else 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 24 if primary else 19)
	if _serif != null:
		b.add_theme_font_override("font", _serif)
	var fg := INK if primary else TXT
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", INK if primary else Color.WHITE)
	b.add_theme_color_override("font_focus_color", INK if primary else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", INK if primary else GOLD)
	b.add_theme_color_override("font_hover_pressed_color", INK if primary else GOLD)
	b.add_theme_color_override("font_disabled_color", Color(GOLD, 0.45) if primary else Color(fg, 0.35))
	if not primary:
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
		b.add_theme_constant_override("outline_size", 2)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 20
	sb.content_margin_right = SP * 2
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_size = 0
	if primary:
		sb.bg_color = Color(GOLD, 0.92)
		sb.border_color = GOLD_LIGHT
		sb.set_border_width_all(1)
	else:
		sb.bg_color = NAV_BG
		sb.border_color = Color(GOLD, 0.0)
		sb.border_width_left = 3
	sb.shadow_color = Color(GOLD, 0.0)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", _focus_box(10))
	var ds := sb.duplicate() as StyleBoxFlat
	ds.bg_color = Color(0.2, 0.17, 0.1, 0.5) if primary else NAV_BG
	ds.border_color = Color(GOLD, 0.25) if primary else Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("disabled", ds)
	b.set_meta("sb", sb)
	b.set_meta("primary", primary)
	b.set_meta("hot", false)
	b.set_meta("sel", false)
	b.mouse_entered.connect(_hover.bind(b, true))
	b.mouse_exited.connect(_hover.bind(b, false))
	b.focus_entered.connect(_hover.bind(b, true))
	b.focus_exited.connect(_hover.bind(b, false))
	return b


func _hover(b: Button, on: bool) -> void:
	if on and b.disabled:
		return
	if not on and (b.has_focus() or b.is_hovered()):
		on = true # still hot by the other input
	b.set_meta("hot", on)
	_nav_style(b, false)


## Target look of a nav button from its flags; animated unless `instant` (or outside the tree).
func _nav_style(b: Button, instant: bool) -> void:
	var sb: StyleBoxFlat = b.get_meta("sb")
	var hot: bool = b.get_meta("hot")
	var sel: bool = b.get_meta("sel")
	var to_bg: Color
	var to_border: Color
	var to_glow := Color(GOLD, 0.45 if hot else 0.2) # «Jugar» brilla siempre un poco
	var to_margin := 20.0
	var glow_size := 14 if hot else 8
	if bool(b.get_meta("primary")):
		to_bg = Color(GOLD.lightened(0.12), 1.0) if hot else Color(GOLD, 0.92)
		to_border = GOLD_LIGHT
	else:
		to_margin = 28 if hot else 20
		if sel:
			to_bg = Color(GOLD, 0.2 if hot else 0.14)
		else:
			to_bg = Color(1, 1, 1, 0.07) if hot else NAV_BG
		to_border = Color(GOLD, 1.0 if sel else (0.7 if hot else 0.0))
		sb.border_width_left = 4 if sel else 3
		to_glow = Color(GOLD, 0.12 if hot else 0.0)
		glow_size = 12 if hot else 0
	if b.has_meta("tw"):
		var old: Tween = b.get_meta("tw")
		if old != null and old.is_valid():
			old.kill()
	var tw: Tween = null if instant else _tween()
	if tw == null:
		sb.content_margin_left = to_margin
		sb.bg_color = to_bg
		sb.border_color = to_border
		sb.shadow_color = to_glow
		sb.shadow_size = glow_size
		return
	b.set_meta("tw", tw)
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sb, "content_margin_left", to_margin, HOVER_TIME)
	tw.tween_property(sb, "bg_color", to_bg, HOVER_TIME)
	tw.tween_property(sb, "border_color", to_border, HOVER_TIME)
	tw.tween_property(sb, "shadow_color", to_glow, HOVER_TIME * 1.5)
	tw.tween_property(sb, "shadow_size", glow_size, HOVER_TIME * 1.5)


## Highlights the nav button of the current section (gold accent bar + tinted background).
func _mark_active() -> void:
	var cur := {"crear": "crear", "unirse": "unirse", "opciones": "opciones"}.get(section, "") as String
	for k in nav:
		var b: Button = nav[k]
		b.set_meta("sel", k == cur)
		_nav_style(b, true)


## A controller was used: let the nav buttons take focus (visible ring) and focus the first one.
## Keyboard events are routed by ui_root.handle_input (it swallows them on the menu), so this is pad-only.
func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pad := e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.5)
	if not pad:
		return
	if not pad_mode:
		pad_mode = true
		for k in nav:
			(nav[k] as Button).focus_mode = Control.FOCUS_ALL
	if get_viewport().gui_get_focus_owner() == null:
		var first: Button = play_btn if not play_btn.disabled else nav.opciones
		first.grab_focus()


# ---------------- sections ----------------
func _section(s: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = "sec_" + s
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(sc)
	var mg := MarginContainer.new() # gutter between the content and the scrollbar
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mg.add_theme_constant_override("margin_right", SP * 2)
	mg.add_theme_constant_override("margin_bottom", SP)
	sc.add_child(mg)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", SP * 2)
	mg.add_child(v)
	panels[s] = sc
	pages[s] = v
	return v


## Section title: large serif gold with a soft shadow and a fading gold rule under it.
func _title(v: VBoxContainer, text: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var l := Kit.label(text, 32, Color("#ffe39a"))
	if _serif != null:
		l.add_theme_font_override("font", _serif)
	Kit.outline(l, 6) # título con contorno oscuro (cartel de RPG)
	l.add_theme_color_override("font_shadow_color", Color(0.35, 0.2, 0.8, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	box.add_child(l)
	box.add_child(_rule(0.55))
	v.add_child(box)


## Smaller section header (serif, gold).
func _sub(text: String, size: int = 18) -> Label:
	var l := Kit.label(text, size, GOLD)
	if _serif != null:
		l.add_theme_font_override("font", _serif)
	Kit.outline(l, 4)
	return l


func _rule(alpha: float) -> TextureRect:
	var r := _gradient_rect([0.0, 0.6, 1.0], [Color(GOLD, alpha), Color(GOLD, alpha * 0.25), Color(GOLD, 0.0)], Vector2(1, 0))
	r.set_anchors_preset(Control.PRESET_TOP_LEFT)
	r.custom_minimum_size.y = 1
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


## Translucent card (thin gold border, rounded) holding a VBox; returns the VBox.
func _card(parent: Container, nm: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	if nm != "":
		p.name = nm
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Kit.box(CARD_BG, Color(GOLD, 0.28), 14, 1, SP * 2))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	return v


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _para(text: String, size: int = 15, col: Color = TXT) -> Label:
	var l := _wrap(Kit.label(text, size, col))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Gold call-to-action button (Crear sala, Entrar al mundo, Unirse).
func _cta(text: String, nm: String, w: int = 220, h: int = 48, fs: int = 17) -> Button:
	var b := Kit.button(text, GOLD, GOLD_LIGHT, INK, fs, h)
	b.name = nm
	b.custom_minimum_size.x = w
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_stylebox_override("hover", Kit.box(GOLD.lightened(0.15), GOLD_LIGHT, 10, 1, 6))
	return b


## Secondary dark button with a gold hover edge.
func _ghost(text: String, nm: String, h: int = 40) -> Button:
	var b := Kit.button(text, Color(0.1, 0.105, 0.135, 0.9), Color(GOLD, 0.3), TXT, 14, h)
	b.name = nm
	b.add_theme_stylebox_override("hover", Kit.box(Color(0.14, 0.145, 0.18, 0.95), Color(GOLD, 0.8), 10, 1, 6))
	return b


## Switches the right panel (fade + slide in). Emits section_changed(old, new) when it changes.
## Visibility changes at once; only the cosmetic fade/slide is tweened.
## Aspecto elegido → los dos selectores (F6 lo pudo cambiar jugando).
func sync_char() -> void:
	var i := ElfSkin.SKINS.find(ElfSkin.choice())
	if not ElfSkin.available():
		i = 0
	for o in [char_pick, _char_opt]:
		if o != null:
			(o as OptionButton).select(maxi(i, 0))
			(o as OptionButton).disabled = not ElfSkin.available()


func _pick_char(i: int) -> void:
	ElfSkin.set_choice(ElfSkin.SKINS[clampi(i, 0, ElfSkin.SKINS.size() - 1)], DisplayServer.get_name() != "headless")
	sync_char()


func show_section(s: String) -> void:
	if not panels.has(s):
		return
	sync_char()
	var old := section
	section = s
	if _sec_tween != null and _sec_tween.is_valid():
		_sec_tween.kill()
	for k in SECTIONS:
		var on: bool = k == s
		panels[k].visible = on
		pages[k].visible = on
		panels[k].modulate.a = 1.0
		panels[k].position.x = 0.0
	_mark_active()
	if old != s:
		var p: Control = panels[s]
		var tw := _tween()
		if tw != null:
			_sec_tween = tw
			p.modulate.a = 0.0
			p.position.x = float(SP * 3)
			tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(p, "modulate:a", 1.0, SEC_TIME)
			tw.tween_property(p, "position:x", 0.0, SEC_TIME + 0.06)
		section_changed.emit(old, s)


## Esc: back to «inicio». Returns false when already there.
func back() -> bool:
	if section == "inicio":
		return false
	show_section("inicio")
	return true


## Pause menu: «Continuar»; co-op buttons only while hosting («Tu sala» shows the code).
func set_paused(on: bool, is_host: bool) -> void:
	sync_char()
	paused = on
	play_btn.text = "Continuar" if on else "Jugar"
	nav.guardar.visible = on
	nav.guardar.text = "Guardar partida"
	coop_row.visible = (not on) or is_host
	nav.unirse.visible = not on
	nav.crear.text = "Tu sala" if (on and is_host) else "Crear sala"
	if section != "inicio":
		show_section("inicio")


## «Guardar partida»: saves now (ui_root.gd save_now) and says so on the button for a moment.
func _save_pressed() -> void:
	var ok: bool = ui.save_now()
	nav.guardar.text = "Partida guardada" if ok else "No se pudo guardar"
	if is_inside_tree():
		get_tree().create_timer(1.6).timeout.connect(func():
			if is_instance_valid(nav.guardar):
				nav.guardar.text = "Guardar partida")


## Jugar / Crear sala need the generated world.
func set_ready(ready: bool) -> void:
	play_btn.disabled = not ready
	host_btn.disabled = not ready or hosting
	load_label.text = "" if ready else "Cargando el mundo…"
	load_label.visible = not ready


# ---------------- inicio: gallery + how to play ----------------
func _build_home(how_to: Array) -> void:
	var v := _section("inicio")
	_title(v, "Imágenes del juego")
	var frame := PanelContainer.new()
	frame.name = "gallery"
	var fst := Kit.box(Color(0.02, 0.025, 0.04, 0.9), Color(GOLD, 0.3), 12, 1, 0)
	fst.shadow_color = Color(0, 0, 0, 0.4)
	fst.shadow_size = 12
	fst.shadow_offset = Vector2(0, 4)
	frame.add_theme_stylebox_override("panel", fst)
	frame.custom_minimum_size = Vector2(480, 270)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.resized.connect(func(): # keep 16:9 at any panel width (capped so it never fills the screen)
		var want := clampf(frame.size.x * 9.0 / 16.0, 270.0, 520.0)
		if absf(frame.custom_minimum_size.y - want) > 1.0:
			frame.custom_minimum_size.y = want)
	v.add_child(frame)
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(clip)
	gal_a = _gal_rect()
	clip.add_child(gal_a)
	gal_b = _gal_rect()
	gal_b.modulate.a = 0.0
	clip.add_child(gal_b)
	gal_empty = _wrap(Kit.label("Las imágenes del mundo aparecerán aquí en cuanto termine de cargar.", 15, MUTED))
	gal_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gal_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gal_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.add_child(gal_empty)
	thumbs = HBoxContainer.new()
	thumbs.name = "thumbs"
	thumbs.add_theme_constant_override("separation", SP)
	v.add_child(thumbs)
	v.add_child(_para("Explora, sobrevive y lucha en un mundo abierto. Recoge recursos, construye tu campamento y vuela con el poder del viento. Juega solo o con hasta 3 amigos.", 16))
	var how := _card(v, "how_card")
	how.add_child(_sub("Cómo se juega"))
	var ul := RichTextLabel.new()
	ul.name = "how_to"
	ul.bbcode_enabled = true
	ul.fit_content = true
	ul.scroll_active = false
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ul.add_theme_font_size_override("normal_font_size", 14)
	ul.add_theme_font_size_override("bold_font_size", 14)
	ul.add_theme_color_override("default_color", TXT)
	ul.add_theme_constant_override("line_separation", 4)
	ul.text = "\n".join(PackedStringArray(how_to.map(func(s): return "[color=#e9c46a]•[/color]  " + String(s))))
	how.add_child(ul)
	var crc := _card(v, "credits_card")
	crc.add_child(_sub("Créditos", 16))
	var cr := _para(CREDITS, 12, MUTED)
	cr.name = "credits"
	crc.add_child(cr)
	load_gallery()


func _gal_rect() -> TextureRect:
	var t := TextureRect.new()
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.resized.connect(func(): t.pivot_offset = t.size * 0.5)
	return t


## Loads the newest SHOT_SHOWN PNGs of `dir` (file names sort by time). Returns how many.
func load_gallery(dir: String = "") -> int:
	if dir != "":
		shot_dir = dir
	shots.clear()
	for f in list_shots(shot_dir).slice(-SHOT_SHOWN):
		var img := Image.new()
		if img.load(shot_dir.path_join(f)) == OK and not img.is_empty():
			shots.append(ImageTexture.create_from_image(img))
	shot_idx = 0
	_render_gallery()
	return shots.size()


## PNG file names in `dir`, oldest first.
static func list_shots(dir: String) -> Array:
	if not DirAccess.dir_exists_absolute(dir):
		return []
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.to_lower().ends_with(".png"):
			out.append(f)
	out.sort()
	return out


## Deletes the oldest PNGs so at most `keep` remain. Returns how many were removed.
static func prune_shots(dir: String, keep: int) -> int:
	var files := list_shots(dir)
	var n := 0
	while files.size() - n > keep:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(files[n])))
		n += 1
	return n


## Saves a capture (PNG in shot_dir, pruned to SHOT_MAX_FILES) and shows it.
func add_shot(img: Image) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shot_dir))
	_cap_n += 1
	var fname := "captura_%014d_%03d.png" % [int(Time.get_unix_time_from_system() * 1000.0), _cap_n % 1000]
	img.save_png(shot_dir.path_join(fname))
	prune_shots(shot_dir, SHOT_MAX_FILES)
	shots.append(ImageTexture.create_from_image(img))
	while shots.size() > SHOT_SHOWN:
		shots.pop_front()
	_render_gallery()
	show_shot(shots.size() - 1)


func _render_gallery() -> void:
	if thumbs == null:
		return
	gal_empty.visible = shots.is_empty()
	for c in thumbs.get_children():
		thumbs.remove_child(c)
		c.queue_free()
	for i in shots.size():
		var b := Button.new()
		b.name = "thumb_%d" % i
		b.focus_mode = Control.FOCUS_NONE
		b.icon = shots[i]
		b.expand_icon = true
		b.custom_minimum_size = Vector2(104, 58)
		b.add_theme_stylebox_override("normal", Kit.box(Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.12), 8, 1, 2))
		b.add_theme_stylebox_override("hover", Kit.box(Color(0, 0, 0, 0.4), GOLD, 8, 2, 2))
		b.add_theme_stylebox_override("pressed", Kit.box(Color(0, 0, 0, 0.4), GOLD, 8, 2, 2))
		b.pressed.connect(show_shot.bind(i))
		thumbs.add_child(b)
	if shots.is_empty():
		gal_a.texture = null
		gal_b.texture = null
	elif gal_a.texture == null or not shots.has(gal_a.texture):
		shot_idx = clampi(shot_idx, 0, shots.size() - 1)
		gal_a.texture = shots[shot_idx]
	_mark_thumb()


func _mark_thumb() -> void:
	for i in thumbs.get_child_count():
		var b := thumbs.get_child(i) as Button
		b.modulate = Color(1, 1, 1, 1.0 if i == shot_idx else 0.55)


func current_shot() -> Texture2D:
	return shots[shot_idx] if shot_idx < shots.size() else null


## Crossfade to shot i (with a slow push-in on the incoming image).
func show_shot(i: int) -> void:
	if shots.is_empty():
		return
	shot_idx = posmod(i, shots.size())
	_cycle_t = 0.0
	_mark_thumb()
	var tex: Texture2D = shots[shot_idx]
	if _gal_tween != null and _gal_tween.is_valid():
		_gal_tween.kill()
	var tw := _tween()
	if tw == null or gal_a.texture == null:
		gal_a.texture = tex
		gal_b.modulate.a = 0.0
		return
	_gal_tween = tw
	gal_b.texture = tex
	gal_b.modulate.a = 0.0
	gal_b.scale = Vector2.ONE
	tw.set_parallel(true)
	tw.tween_property(gal_b, "modulate:a", 1.0, FADE)
	tw.tween_property(gal_b, "scale", Vector2(1.05, 1.05), CYCLE_EVERY + FADE)
	tw.chain().tween_callback(func():
		gal_a.texture = tex
		gal_a.scale = gal_b.scale
		gal_b.modulate.a = 0.0)



# ---------------- cómo jugar online ----------------
## Help card "Cómo jugar online" (online play): shown in «Partidas públicas» and in «Crear sala».
const ONLINE_HELP := [
	"1. Crear: uno pulsa «Crear sala». Espera unos segundos a que aparezca el código de «PARA AMIGOS LEJOS (INTERNET)».",
	"2. Compartir: copia ese código (o la línea entera «Sala creada: …») y pásalo por Discord o WhatsApp. El código de arriba solo sirve en la misma wifi.",
	"3. Unirse: tu amigo lo pega en «Partidas públicas → Otra sala» y pulsa «Unirse». Los dos necesitáis la misma versión del juego.",
	"Si no conecta: el mensaje dice el motivo. Activa UPnP en el router del anfitrión, o abre a mano el puerto UDP 24680, o instalad los dos Tailscale y usad el código 100.x. Si el anfitrión tiene IPv6, prueba el código entre corchetes.",
	"En partida verás tu ping junto al nombre de la sala; «conexión inestable…» significa que no llegan datos del anfitrión.",
]


func _online_help(parent: Container) -> void:
	var c := _card(parent, "online_help")
	c.add_child(_sub("Cómo jugar online", 17))
	for line in ONLINE_HELP:
		c.add_child(_para(line, 13, MUTED))


# ---------------- crear sala ----------------
func _build_create() -> void:
	var v := _section("crear")
	_title(v, "Crear sala")
	v.add_child(_para("Abre tu mundo para que hasta 3 amigos se unan a tu partida. Los jugadores de tu misma red la verán sola en «Unirse a una partida»; por Internet tendrán que escribir tu código (IP:puerto). Tu mundo y tu progreso se guardan en tu ordenador."))
	var rules := _card(v, "rules_card")
	rules.add_child(_sub("Reglas de la sala", 16))
	ff_check = CheckButton.new()
	ff_check.name = "friendly_fire"
	ff_check.text = "Daño entre amigos"
	ff_check.focus_mode = Control.FOCUS_NONE
	ff_check.add_theme_font_size_override("font_size", 16)
	ff_check.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ff_check.toggled.connect(func(on: bool): ui.friendly_fire = on)
	rules.add_child(ff_check)
	rules.add_child(_para("Si está activado, tus hechizos y golpes también hieren a los demás jugadores de la sala.", 13, MUTED))
	host_btn = _cta("Crear sala", "host")
	host_btn.pressed.connect(func(): ui.host_room())
	v.add_child(host_btn)
	# the room card is shown together with room_box (tests and ui_root toggle room_box itself)
	var room_card := PanelContainer.new()
	room_card.name = "room_card"
	room_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_card.add_theme_stylebox_override("panel", Kit.box(Color("#0c1f15", 0.7), Color("#9ae8a8", 0.45), 12, 1, SP * 2))
	room_card.visible = false
	v.add_child(room_card)
	room_box = VBoxContainer.new()
	room_box.name = "room_box"
	room_box.add_theme_constant_override("separation", SP)
	room_box.visible = false
	room_box.visibility_changed.connect(func(): room_card.visible = room_box.visible)
	room_card.add_child(room_box)
	room_box.add_child(_caption("CÓDIGO DE LA SALA"))
	room_box.get_child(0).name = "code_caption"
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 12)
	room_box.add_child(cr)
	room_code_label = Kit.label("", 28, Color("#9ae8a8"), true)
	cr.add_child(room_code_label)
	copy_btn = Kit.button("Copiar", Color(0.08, 0.14, 0.11, 0.9), Color("#9ae8a8"), Color("#9ae8a8"), 14, 40)
	copy_btn.name = "copy_code"
	copy_btn.custom_minimum_size.x = 110
	copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy_btn.pressed.connect(copy_code)
	cr.add_child(copy_btn)
	room_box.add_child(_para("En tu misma red (wifi de casa): este código o «Partidas públicas → En tu red».", 13, MUTED))
	room_box.add_child(_caption("PARA AMIGOS LEJOS (INTERNET)"))
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 12)
	room_box.add_child(nr)
	net_code_label = Kit.label("", 24, Color("#ffe08a"), true)
	net_code_label.name = "net_code"
	nr.add_child(net_code_label)
	net_copy_btn = Kit.button("Copiar", Color(0.16, 0.13, 0.06, 0.9), Color("#ffe08a"), Color("#ffe08a"), 14, 40)
	net_copy_btn.name = "copy_net_code"
	net_copy_btn.custom_minimum_size.x = 110
	net_copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	net_copy_btn.visible = false
	net_copy_btn.pressed.connect(copy_net_code)
	nr.add_child(net_copy_btn)
	net_status = _para("", 13, MUTED)
	net_status.name = "net_status"
	room_box.add_child(net_status)
	room_box.add_child(_para("Tus amigos lo pegan en «Partidas públicas → Otra sala» (IP:PUERTO).", 13, MUTED))
	var enter := _cta("Entrar al mundo", "enter_world")
	enter.pressed.connect(func(): ui.start_game())
	room_box.add_child(enter)
	_online_help(v)


## After a room is created: code + Copiar; the options can no longer change.
func show_room_code(code: String) -> void:
	hosting = true
	room_code_label.text = code
	room_box.visible = true
	host_btn.visible = false
	ff_check.disabled = true


## Internet code from upnp_port.gd ("" while waiting or when the router refused) + a status line.
func show_internet(code: String, status: String) -> void:
	net_code_label.text = code if code != "" else "—"
	net_copy_btn.visible = code != ""
	net_copy_btn.text = "Copiar"
	net_status.text = status


func copy_net_code() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(net_code_label.text)
	net_copy_btn.text = "¡Copiado!"


func copy_code() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(room_code_label.text)
	copy_btn.text = "¡Copiado!"


# ---------------- unirse (partidas públicas) ----------------
func _build_join() -> void:
	join_box = _section("unirse")
	join_box.name = "join_box"
	_title(join_box, "Partidas públicas")
	var lan := _card(join_box, "lan_card")
	lan.add_child(_sub("En tu red", 17))
	lan_list = _room_list("lan_list")
	lan.add_child(lan_list)
	var sv := _card(join_box, "saved_card")
	sv.add_child(_sub("Salas guardadas", 17))
	saved_list = _room_list("saved_list")
	sv.add_child(saved_list)
	var other := _card(join_box, "other_card")
	other.add_child(_sub("Otra sala", 17))
	other.add_child(_para("Otra sala (por Internet: IP de Tailscale o IP pública del anfitrión)", 13, MUTED))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", SP)
	code_input = LineEdit.new()
	code_input.name = "code"
	code_input.placeholder_text = "IP:PUERTO"
	code_input.custom_minimum_size = Vector2(170, 40)
	code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_input.size_flags_stretch_ratio = 1.2
	code_input.text_submitted.connect(func(_t): ui.join_room())
	jr.add_child(code_input)
	room_name_input = LineEdit.new()
	room_name_input.name = "room_name"
	room_name_input.placeholder_text = "Nombre (opcional)"
	room_name_input.max_length = 32
	room_name_input.custom_minimum_size = Vector2(150, 40)
	room_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jr.add_child(room_name_input)
	var save_btn := _ghost("Guardar", "save_room")
	save_btn.custom_minimum_size.x = 96
	save_btn.pressed.connect(func(): ui.save_room())
	jr.add_child(save_btn)
	var join_btn := _cta("Unirse", "join", 96, 40, 15)
	join_btn.pressed.connect(func(): ui.join_room())
	jr.add_child(join_btn)
	other.add_child(jr)
	join_box.add_child(_para("Las partidas de Internet aparecen aquí si las guardas; la lista pública por Internet necesitará un servidor.", 13, MUTED))
	_online_help(join_box)


## Room list (rows are built by ui_root._row): every row gets a rounded card drawn behind it and its
## name stretches so the buttons line up on the right.
func _room_list(nm: String) -> VBoxContainer:
	var l := VBoxContainer.new()
	l.name = nm
	l.add_theme_constant_override("separation", SP * 2)
	l.child_entered_tree.connect(_style_room_row)
	l.sort_children.connect(l.queue_redraw)
	l.draw.connect(_draw_room_rows.bind(l))
	return l


func _style_room_row(n: Node) -> void:
	if not (n is HBoxContainer):
		return
	var r := n as HBoxContainer
	r.add_theme_constant_override("separation", SP)
	r.custom_minimum_size.y = 36
	var first := true
	for c in r.get_children():
		if c is Label and first:
			var lb := c as Label
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.custom_minimum_size.x = 160
			lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lb.add_theme_font_size_override("font_size", 14)
			first = false
		elif c is Button:
			(c as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if (c as Button).text == "Unirse":
				(c as Control).custom_minimum_size.x = 88
				(c as Button).add_theme_color_override("font_color", INK)
				(c as Button).add_theme_color_override("font_hover_color", INK)


func _draw_room_rows(l: VBoxContainer) -> void:
	for c in l.get_children():
		if c is HBoxContainer and (c as Control).visible and not (c as Node).is_queued_for_deletion():
			var cc := c as Control
			l.draw_style_box(_row_sb, Rect2(cc.position, cc.size).grow_individual(12, 6, SP, 6))


# ---------------- opciones ----------------
func _build_options() -> void:
	var v := _section("opciones")
	_title(v, "Opciones")
	var tabs_bg := PanelContainer.new()
	tabs_bg.name = "opt_tabs"
	tabs_bg.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tabs_bg.add_theme_stylebox_override("panel", Kit.box(Color(0, 0, 0, 0.35), Color(GOLD, 0.18), 12, 1, 4))
	v.add_child(tabs_bg)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs_bg.add_child(tabs)
	for i in OPT_TABS.size():
		var k: String = OPT_TABS[i]
		var b := Kit.button(OPT_TAB_NAMES[i], Color(0, 0, 0, 0), Color(0, 0, 0, 0), TXT, 15, 36)
		b.name = "opt_tab_" + k
		b.custom_minimum_size.x = 128
		b.toggle_mode = true
		b.add_theme_stylebox_override("hover", Kit.box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 9, 0, 6))
		b.add_theme_stylebox_override("pressed", Kit.box(Color(GOLD, 0.9), Color(0, 0, 0, 0), 9, 0, 6))
		b.add_theme_stylebox_override("hover_pressed", Kit.box(GOLD.lightened(0.1), Color(0, 0, 0, 0), 9, 0, 6))
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_pressed_color", INK)
		b.pressed.connect(show_opt_tab.bind(k))
		tabs.add_child(b)
		opt_tab_btns[k] = b
	# Gráficos
	var g := _opt_page("graficos", v)
	# estilo gráfico (anime / clásico): el Converter de toon_kit.gd se crea al arrancar la partida (main.gd)
	_option(g, "hud_style", "Estilo de HUD", Settings.HUD_STYLE_NAMES, func(i: int): ui.set_setting("hud_style", Settings.HUD_STYLES[i]))
	_option(g, "estilo", "Estilo gráfico", Settings.STYLE_NAMES, func(i: int): ui.set_setting("estilo", Settings.STYLES[i]))
	var eh := Kit.label("Se aplica al volver a empezar la partida", 13, MUTED)
	eh.name = "estilo_ayuda"
	g.add_child(eh)
	g = _opt_group("graficos")
	var qn: Array = Settings.QUALITY_NAMES.duplicate()
	qn.append("Personalizada")
	_option(g, "quality", "Calidad", qn, func(i: int): ui.set_setting("quality", Settings.QUALITIES[i]))
	(opt_ctrls.quality as OptionButton).set_item_disabled(4, true)
	_option(g, "shadows", "Sombras", Settings.SHADOW_NAMES, func(i: int): ui.set_setting("shadows", i))
	_slider(g, "render_scale", "Escala de resolución", 50, 100, 5, 100.0, "%d %%")
	_option(g, "msaa", "Antialiasing (MSAA)", Settings.MSAA_NAMES, func(i: int): ui.set_setting("msaa", i))
	_check(g, "glow", "Resplandor")
	_slider(g, "view_dist", "Distancia de visión", 50, 150, 5, 100.0, "%d %%")
	g = _opt_group("graficos")
	_check(g, "fullscreen", "Pantalla completa")
	_check(g, "vsync", "Sincronización vertical (VSync)")
	var fps_names: Array = Settings.FPS_LIMITS.map(func(f: int): return "Sin límite" if f == 0 else str(f))
	_option(g, "max_fps", "Límite de FPS", fps_names, func(i: int): ui.set_setting("max_fps", Settings.FPS_LIMITS[i]))
	_slider(g, "fov", "Campo de visión", 50, 100, 1, 1.0, "%d°")
	_check(g, "show_fps", "Mostrar FPS")
	_check(g, "gore", "Desmembramiento")
	_check(g, "show_texts", "Mostrar nombres, diálogos y textos de combate")
	# Controles
	var c := _opt_page("controles", v)
	_slider(c, "mouse_sens", "Sensibilidad del ratón", 20, 300, 5, 100.0, "%d %%")
	_check(c, "invert_y", "Invertir eje Y")
	_check(c, "crouch_toggle", "Z alterna agacharse (en vez de mantener)")
	_check(c, "unseen", "Los enemigos no me ven")
	_char_opt = OptionButton.new()
	_char_opt.name = "opt_personaje"
	_char_opt.focus_mode = Control.FOCUS_NONE
	_char_opt.custom_minimum_size = Vector2(220, 34)
	for k in ElfSkin.SKINS:
		_char_opt.add_item(String(ElfSkin.NAMES[k]))
	_char_opt.item_selected.connect(_pick_char)
	_opt_row(c, "Personaje").add_child(_char_opt)
	var kc := _opt_group("controles")
	kc.add_child(_sub("Teclas", 17))
	kc.add_child(_keys_table())
	# Sonido
	var s := _opt_page("sonido", v)
	_slider(s, "volume", "Volumen general", 0, 100, 1, 100.0, "%d %%")
	_slider(s, "vol_music", "Música", 0, 100, 1, 100.0, "%d %%")
	_slider(s, "vol_sfx", "Efectos", 0, 100, 1, 100.0, "%d %%")
	_slider(s, "vol_ambient", "Ambiente", 0, 100, 1, 100.0, "%d %%")
	_slider(s, "vol_ui", "Interfaz", 0, 100, 1, 100.0, "%d %%")
	var reset := _ghost("Restablecer valores", "opt_reset", 38)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.custom_minimum_size.x = 200
	reset.pressed.connect(func(): ui.reset_settings())
	v.add_child(reset)
	show_opt_tab("graficos")


## Read-only controls table: key «keycaps» on the left, action on the right, striped rows.
func _keys_table() -> VBoxContainer:
	var table := VBoxContainer.new()
	table.name = "keys"
	table.add_theme_constant_override("separation", 2)
	for i in KEYS.size():
		var kv: Array = KEYS[i]
		var rowp := PanelContainer.new()
		rowp.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.04 if i % 2 == 0 else 0.0), Color(0, 0, 0, 0), 6, 0, 6))
		table.add_child(rowp)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", SP * 2)
		rowp.add_child(r)
		var col := HBoxContainer.new() # fixed-width key column; the keycap hugs its text
		col.custom_minimum_size.x = 210
		r.add_child(col)
		var cap := PanelContainer.new()
		var cst := Kit.box(Color(0.16, 0.13, 0.07, 0.85), Color(GOLD, 0.45), 6, 1, 0)
		cst.content_margin_left = SP
		cst.content_margin_right = SP
		cst.content_margin_top = 2
		cst.content_margin_bottom = 2
		cst.border_width_bottom = 2
		cap.add_theme_stylebox_override("panel", cst)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col.add_child(cap)
		cap.add_child(Kit.label(String(kv[0]), 13, Color("#ffe08a"), true))
		var act := _para(String(kv[1]), 14)
		act.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		r.add_child(act)
	return table


func _opt_page(k: String, parent: VBoxContainer) -> VBoxContainer:
	var p := VBoxContainer.new()
	p.name = "opt_" + k
	p.add_theme_constant_override("separation", SP * 2)
	parent.add_child(p)
	opt_pages[k] = p
	return _opt_group(k)


## A card inside an options page (rows of settings).
func _opt_group(k: String) -> VBoxContainer:
	var v := _card(opt_pages[k])
	v.add_theme_constant_override("separation", SP)
	return v


func _opt_row(parent: VBoxContainer, label: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", SP * 2)
	r.custom_minimum_size.y = 36
	var l := Kit.label(label, 15)
	l.custom_minimum_size.x = 250
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	parent.add_child(r)
	return r


func _option(parent: VBoxContainer, key: String, label: String, items: Array, cb: Callable) -> void:
	var o := OptionButton.new()
	o.name = "opt_" + key
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(220, 34)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for it in items:
		o.add_item(String(it))
	o.item_selected.connect(func(i: int):
		if not _syncing:
			cb.call(i))
	_opt_row(parent, label).add_child(o)
	opt_ctrls[key] = o


## Slider in display units (value / scale = setting).
func _slider(parent: VBoxContainer, key: String, label: String, lo: float, hi: float, step: float, scale_k: float, fmt: String) -> void:
	var r := _opt_row(parent, label)
	var sl := HSlider.new()
	sl.name = "opt_" + key
	sl.focus_mode = Control.FOCUS_NONE
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(220, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.set_meta("k", scale_k)
	sl.set_meta("fmt", fmt)
	r.add_child(sl)
	var val := Kit.label("", 14, GOLD)
	val.custom_minimum_size.x = 64
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(val)
	opt_vals[key] = val
	sl.value_changed.connect(func(x: float):
		val.text = fmt % int(round(x))
		if not _syncing:
			ui.set_setting(key, x / scale_k))
	opt_ctrls[key] = sl


func _check(parent: VBoxContainer, key: String, label: String) -> void:
	var cb := CheckButton.new()
	cb.name = "opt_" + key
	cb.focus_mode = Control.FOCUS_NONE
	cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb.toggled.connect(func(on: bool):
		if not _syncing:
			ui.set_setting(key, on))
	_opt_row(parent, label).add_child(cb)
	opt_ctrls[key] = cb


func show_opt_tab(k: String) -> void:
	if not opt_pages.has(k):
		return
	opt_tab = k
	for t in OPT_TABS:
		opt_pages[t].visible = t == k
		(opt_tab_btns[t] as Button).set_pressed_no_signal(t == k)


## Puts the controls in line with the settings Dictionary (no callbacks fire).
func sync_options(s: Dictionary) -> void:
	_syncing = true
	for key in opt_ctrls:
		var c: Control = opt_ctrls[key]
		var v = s.get(key)
		if v == null:
			continue
		if c is OptionButton:
			var idx := 0
			match key:
				"quality":
					idx = Settings.QUALITIES.find(String(v))
					if idx < 0:
						idx = 4
				"max_fps":
					idx = maxi(0, Settings.FPS_LIMITS.find(int(v)))
				"estilo":
					idx = maxi(0, Settings.STYLES.find(String(v)))
				"hud_style":
					idx = maxi(0, Settings.HUD_STYLES.find(String(v)))
				_:
					idx = int(v)
			(c as OptionButton).select(idx)
		elif c is HSlider:
			var sl := c as HSlider
			var k: float = sl.get_meta("k")
			sl.set_value_no_signal(float(v) * k)
			(opt_vals[key] as Label).text = String(sl.get_meta("fmt")) % int(round(sl.value))
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(v))
	_syncing = false


# ---------------- per frame: gallery cycle + captures ----------------
func _tween() -> Tween:
	return create_tween() if is_inside_tree() else null


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if section == "inicio" and shots.size() > 1:
		_cycle_t += dt
		if _cycle_t >= CYCLE_EVERY:
			show_shot(shot_idx + 1)
	if capture_enabled and _world_ready():
		_cap_t += dt
		if _cap_t >= (SHOT_FIRST if _cap_n == 0 else SHOT_EVERY):
			_cap_t = 0.0
			capture_now()


func _world_ready() -> bool:
	var m = ui.main if ui != null else null
	return m != null and m.get("world") != null and bool(m.world.generated) and m.get("terrain_node") != null


func _ensure_rig() -> bool:
	if cap_vp != null:
		return true
	var world3d := get_viewport().find_world_3d() if is_inside_tree() else null
	if world3d == null:
		return false
	cap_vp = SubViewport.new()
	cap_vp.name = "capture"
	cap_vp.size = SHOT_SIZE
	cap_vp.world_3d = world3d # same scene, sky and fog as the main view
	cap_vp.msaa_3d = Viewport.MSAA_2X
	cap_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	cap_cam = Camera3D.new()
	cap_cam.far = 900
	cap_vp.add_child(cap_cam)
	add_child(cap_vp)
	cap_cam.current = true
	return true


## One screenshot from another point of the menu orbit (wider every third shot).
func capture_now() -> void:
	if _capturing or not _ensure_rig():
		return
	_capturing = true
	var m = ui.main
	var center: Vector3 = m.world.P.pos
	var t := float(m.get("menu_t") if m.get("menu_t") != null else 0.0) + 30.0 + float(_cap_n) * 21.0
	var pose := MenuCamera.orbit_pose(center, t)
	var pos: Vector3 = pose.pos
	var wide := 1.0 + 0.7 * float(_cap_n % 3)
	pos = center + (pos - center) * Vector3(wide, 1.0 + 0.5 * float(_cap_n % 3), wide)
	pos = MenuCamera.safe_pos(pos, load("res://scripts/world/terrain.gd").ground)
	cap_cam.fov = float(pose.fov)
	cap_cam.position = pos
	var look: Vector3 = pose.look
	if pos.distance_to(look) > 0.01:
		cap_cam.look_at(look, Vector3.UP)
	cap_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(cap_vp):
		var img := cap_vp.get_texture().get_image()
		if img != null and not img.is_empty():
			add_shot(img)
	_capturing = false
