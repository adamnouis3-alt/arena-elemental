## Menú principal a pantalla completa. Lo crea ui_root.gd dentro de `start`, así que todo lo que muestra u oculta
## `start` sigue funcionando (pausa incluida).
##
##  ┌ perfil (avatar, nombre, nivel, EXP) ┐                  [?] [amigos] [campana] [ajustes]
##  ┌ Noticias ───────┐          logotipo animado            ┌ Correo ─────────────────┐
##  │ carrusel        │          ◆ Jugar ◆                   │ Recibidos · Recompensas │
##  │ filas           │            Continuar partida         │ Avisos · Eventos        │
##  └─────────────────┘            Crear sala · Unirse …     └─────────────────────────┘
##                                 Opciones · Salir
##                               (círculo mágico)
##  servidor · versión            consejo                    estado de la carga
##
## Detrás, menu_backdrop.gd: escena de fantasía oscura animada con el dragón entre las nubes. Crear sala, Unirse,
## Opciones, la guía, una noticia o el correo se abren en un panel central (las secciones de siempre, con fundido) y
## Esc vuelve. Noticias y correo salen de JSON (menu_news.gd, menu_mail.gd). Jugar lanza la cinemática
## (menu_cinematic.gd), que entra al mundo cuando la carga real ha terminado.
## Aspecto: paleta de menu_style.gd, botones de menu_button.gd, Theme propio para campos, listas y deslizadores de
## las secciones. La lógica de red (host_room, show_join, _render_join…) sigue en ui_root.gd; aquí solo hay vista.
extends Control

signal section_changed(old: String, new: String)

const Kit := preload("res://scripts/game/ui_kit.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const MenuEmblem := preload("res://scripts/game/menu_emblem.gd")
const MenuCamera := preload("res://scripts/game/menu_camera.gd")
const Settings := preload("res://scripts/game/settings.gd")
const UpdateCheck := preload("res://scripts/game/update_check.gd")

const SECTIONS := ["inicio", "inicio_guia", "crear", "unirse", "opciones", "noticia", "correo"]
const OPT_TABS := ["graficos", "controles", "sonido"]
const OPT_TAB_NAMES := ["Gráficos", "Controles", "Sonido"]

const GOLD := Color("#D4B77D")
const GOLD_LIGHT := Color("#fff2c8")
const INK := Color("#1b1407") # text on gold
const TXT := Color("#F2EEE6")
const MUTED := Color("#A4ACC4")
const PANEL_BG := Color(0.082, 0.106, 0.196, 0.9) # estilo anime: azul-violeta noche translúcido
const CARD_BG := Color(0.12, 0.09, 0.26, 0.42)
const NAV_BG := Color(0.05, 0.055, 0.08, 0.0)
const GLOW := Color(0.475, 0.322, 0.8, 0.3) # halo violeta de los paneles
const SP := 8 # spacing grid unit
const SEC_TIME := 0.22 # section fade/slide
const HOVER_TIME := 0.16

const KEYS := [
	["W A S D / flechas", "Moverse"], ["Ratón", "Mirar"], ["Clic izquierdo", "Con espada: tajo (los tajos seguidos alternan lado; mantener = golpe potente; pulsar durante el golpe = combo). Con arco: mantener = tensar, soltar = disparar"],
	["F", "Con espada: golpe potente. Con báculo: escudo del elemento (2 s, 20 de maná)"],
	["Clic derecho (mantener)", "Con espada: guardia (parada justo antes del golpe y abre un contraataque; mantenida, bloqueo). Durante la carga del golpe: finta a la guardia. Con báculo: ataque poderoso (3 s, 33 de maná)"],
	["Alt / botón central", "Patada: rompe la guardia del enemigo"],
	["Rueda (con espada)", "Arriba: golpe descendente (más fuerte) · Abajo: estocada (más alcance). Durante la carga: cambia el golpe; durante el golpe: combo"], ["Q (con espada)", "Finta: cancela la carga del golpe (12 de estamina)"], ["Espacio", "Tocar: saltar (tres veces: volar, con Botas de levitación o el Hechizo de vuelo) · Mantener: esprintar y carrera libre (salta vallas y muros bajos, trepa salientes y paredes, salta huecos, rueda al caer) · A caballo: galopar"],
	["Mayús", "Agacharse / sigilo (mantener; en Opciones: alternar)"],
	["C", "Esquivar"], ["E", "Usar, recoger, domar, hablar (mantener: forzar o abrir una celda)"], ["N", "Alternar agacharse"], ["H", "Montar / bajar"], ["G", "Volar (con Botas de levitación o el Hechizo de vuelo)"],
	["Z", "Envainar / desenvainar el arma o el báculo · volando: bajar (Mayús también; Espacio sube, avanzando: turbo)"], ["1 – 8", "Elegir elemento"], ["Q / rueda (con báculo)", "Siguiente elemento"],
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
# ---- menú nuevo
const St := preload("res://scripts/game/menu_style.gd")
const MenuBtn := preload("res://scripts/game/menu_button.gd")
const MenuBackdrop := preload("res://scripts/game/menu_backdrop.gd")
const MenuNews := preload("res://scripts/game/menu_news.gd")
const MenuMail := preload("res://scripts/game/menu_mail.gd")
const MenuCinematic := preload("res://scripts/game/menu_cinematic.gd")
const CharSelect := preload("res://scripts/game/character_select.gd") # pantalla «Personajes»
var chars # character_select.gd
const SaveGame := preload("res://scripts/sim/save_game.gd")
const TIPS := ["Explora el mundo para descubrir recursos, secretos y guaridas.",
	"Mantén Espacio para esprintar; tócalo tres veces para volar.",
	"Con la katana desenvainada el héroe corre como un espadachín.",
	"Pulsa C para el dash: eres invulnerable mientras dura.",
	"Guarda la partida con F5 o desde la pausa.",
	"Juega con hasta 3 amigos: Crear sala y comparte el código."]
const TIP_EVERY := 9.0
var backdrop # menu_backdrop.gd
var news # menu_news.gd
var mail # menu_mail.gd
var cine # menu_cinematic.gd mientras dura la cinemática
var cinematic_enabled := DisplayServer.get_name() != "headless"
var center_col: VBoxContainer
var profile: Control
var name_lbl: Label
var lvl_lbl: Label
var xp_bar: Control
var _xp := 0.0
var quick: HBoxContainer
var quick_btns := {}
var bottom: Control
var server_lbl: Label
var tip_lbl: Label
var spinner: Control
var _tip_i := 0
var _tip_t := 0.0
var _spin := 0.0
var back_btn: Button
var news_page: VBoxContainer
var mail_page: VBoxContainer
var mail_list: VBoxContainer
var mail_detail: VBoxContainer
var mail_cur := {}
var mail_result: Label
var _sec_tween: Tween
var _margin: MarginContainer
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
	backdrop = MenuBackdrop.new()
	add_child(backdrop)
	# columna central: logotipo y botones
	center_col = VBoxContainer.new()
	center_col.name = "centro"
	center_col.add_theme_constant_override("separation", 10)
	add_child(center_col)
	emblem = MenuEmblem.new() # logotipo animado: título y los seis orbes de los elementos (menu_emblem.gd)
	center_col.add_child(emblem)
	_build_nav(center_col)
	news = MenuNews.new()
	news.opened.connect(open_news)
	add_child(news)
	mail = MenuMail.new()
	mail.opened.connect(open_mail)
	mail.changed.connect(func(): quick_btns.campana.queue_redraw())
	add_child(mail)
	_build_profile()
	_build_quick()
	_build_bottom()
	# panel central de las secciones (Crear sala, Unirse, Opciones, guía, noticia, correo)
	_margin = MarginContainer.new()
	_margin.name = "layout"
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var right := PanelContainer.new()
	right.name = "content"
	var pst := St.box(Color(St.PANEL, 0.94), Color(St.GOLD, 0.5), 14, 1, 0)
	pst.content_margin_left = SP * 4
	pst.content_margin_right = SP * 2 # the scrollbar sits in the right gutter
	pst.content_margin_top = SP * 3
	pst.content_margin_bottom = SP * 3
	pst.shadow_color = Color(St.VIO, 0.3)
	pst.shadow_size = 22
	pst.shadow_offset = Vector2(0, 4)
	right.add_theme_stylebox_override("panel", pst)
	_margin.add_child(right)
	_content = right
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", SP)
	right.add_child(cv)
	back_btn = Button.new()
	back_btn.name = "volver"
	back_btn.text = "‹  Volver"
	back_btn.flat = true
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_btn.add_theme_font_override("font", St.serif())
	back_btn.add_theme_font_size_override("font_size", 16)
	back_btn.add_theme_color_override("font_color", St.GOLD)
	back_btn.pressed.connect(back)
	cv.add_child(back_btn)
	stack = Control.new()
	stack.clip_contents = true
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(stack)
	_build_home(how_to)
	_build_create()
	_build_join()
	_build_options()
	_build_news_page()
	_build_mail_page()
	chars = CharSelect.new()
	chars.closed.connect(_chars_closed)
	chars.chosen.connect(func(_s): sync_char(); profile.get_node("avatar").queue_redraw())
	add_child(chars)
	sync_char()
	for s in SECTIONS:
		var on: bool = s == section
		panels[s].visible = on
		pages[s].visible = on
	_show_home(section == "inicio", false)
	_mark_active()
	resized.connect(_relayout)
	_relayout()


## Botones del centro: Jugar destaca (más alto, violeta, alas doradas); el resto en placas con icono.
func _build_nav(parent: VBoxContainer) -> void:
	var nv := VBoxContainer.new()
	nv.name = "nav"
	nv.add_theme_constant_override("separation", 10)
	parent.add_child(nv)
	play_btn = _nav_button("Jugar", "play", "play", true)
	nv.add_child(play_btn)
	nav.jugar = play_btn
	nav.continuar = _nav_button("Continuar partida", "nav_continuar", "marcador")
	nav.continuar.pressed.connect(play_pressed)
	nv.add_child(nav.continuar)
	nav.guardar = _nav_button("Guardar partida", "nav_guardar", "marcador") # solo en pausa (también F5 jugando)
	nav.guardar.pressed.connect(_save_pressed)
	nav.guardar.visible = false
	nv.add_child(nav.guardar)
	nav.personajes = _nav_button("Personajes", "nav_personajes", "personaje") # character_select.gd
	nav.personajes.pressed.connect(open_chars)
	nv.add_child(nav.personajes)
	coop_row = VBoxContainer.new()
	coop_row.add_theme_constant_override("separation", 10)
	nav.crear = _nav_button("Crear sala", "nav_crear", "persona_mas")
	nav.crear.pressed.connect(show_section.bind("crear"))
	coop_row.add_child(nav.crear)
	nav.unirse = _nav_button("Unirse a una partida", "nav_unirse", "grupo")
	nav.unirse.pressed.connect(func(): ui.show_join(true))
	coop_row.add_child(nav.unirse)
	nv.add_child(coop_row)
	nav.opciones = _nav_button("Opciones", "nav_opciones", "engranaje")
	nav.opciones.pressed.connect(show_section.bind("opciones"))
	nv.add_child(nav.opciones)
	nav.salir = _nav_button("Salir", "nav_salir", "encendido")
	nav.salir.pressed.connect(func(): ui.quit_game())
	nv.add_child(nav.salir)
	for b in [play_btn, nav.continuar, nav.guardar, nav.personajes, nav.crear, nav.unirse, nav.opciones, nav.salir]:
		b.add_theme_font_override("font", _serif if _serif != null else St.serif())


## Perfil arriba a la izquierda: avatar redondo con aro dorado, nombre (se edita ahí mismo), nivel y barra de EXP;
## debajo, el selector de personaje.
func _build_profile() -> void:
	profile = Control.new()
	profile.name = "perfil"
	profile.custom_minimum_size = Vector2(390, 104)
	profile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile.draw.connect(_draw_profile)
	add_child(profile)
	var av := Control.new() # avatar
	av.name = "avatar"
	av.position = Vector2(4, 4)
	av.size = Vector2(96, 96)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.draw.connect(_draw_avatar.bind(av))
	profile.add_child(av)
	name_input = LineEdit.new()
	name_input.name = "name"
	name_input.placeholder_text = "Tu nombre"
	name_input.max_length = 14
	name_input.position = Vector2(112, 10)
	name_input.size = Vector2(220, 40)
	name_input.add_theme_font_override("font", St.serif())
	name_input.add_theme_font_size_override("font_size", 24)
	name_input.add_theme_color_override("font_color", St.TXT)
	name_input.add_theme_color_override("font_placeholder_color", Color(St.TXT, 0.75))
	var flat := St.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0, 4)
	name_input.add_theme_stylebox_override("normal", flat)
	name_input.add_theme_stylebox_override("focus", St.box(Color(St.NIGHT, 0.6), Color(St.GOLD, 0.6), 6, 1, 4))
	name_input.tooltip_text = "Pulsa para cambiar tu nombre"
	profile.add_child(name_input)
	name_lbl = St.label("", 24, St.TXT, true) # cuando ui_root oculta el campo (jugando / pausa)
	name_lbl.position = Vector2(116, 12)
	profile.add_child(name_lbl)
	lvl_lbl = St.label("Nv. —", 15, St.TXT)
	lvl_lbl.position = Vector2(116, 52)
	profile.add_child(lvl_lbl)
	xp_bar = Control.new()
	xp_bar.position = Vector2(176, 61)
	xp_bar.size = Vector2(150, 6)
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_bar.draw.connect(func():
		xp_bar.draw_rect(Rect2(Vector2.ZERO, xp_bar.size), Color(St.BG, 0.8))
		xp_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(xp_bar.size.x * _xp, xp_bar.size.y)), St.GOLD)
		xp_bar.draw_rect(Rect2(Vector2.ZERO, xp_bar.size), Color(St.GOLD, 0.4), false, 1.0))
	profile.add_child(xp_bar)
	char_pick = OptionButton.new() # héroe o elfo (elf_skin.gd); se guarda en user://aspecto.cfg y sigue a F6
	char_pick.name = "char_pick"
	char_pick.focus_mode = Control.FOCUS_NONE
	char_pick.position = Vector2(112, 74)
	char_pick.size = Vector2(150, 28)
	char_pick.add_theme_font_size_override("font_size", 13)
	char_pick.tooltip_text = "Personaje"
	for k in ElfSkin.SKINS:
		char_pick.add_item(String(ElfSkin.NAMES[k]))
	char_pick.item_selected.connect(_pick_char)
	profile.add_child(char_pick)


func _draw_profile() -> void:
	var s := profile.size
	var y0 := 14.0
	var y1 := 92.0
	var x1 := s.x - 24.0
	var plate := PackedVector2Array([Vector2(52, y0), Vector2(x1, y0), Vector2(s.x, (y0 + y1) * 0.5), Vector2(x1, y1), Vector2(52, y1)])
	profile.draw_colored_polygon(plate, Color(St.PANEL, 0.82))
	var ln := plate.duplicate()
	ln.append(plate[0])
	profile.draw_polyline(ln, Color(St.GOLD, 0.55), 1.2, true)
	var c := Vector2(x1 - 4, (y0 + y1) * 0.5)
	for r in [7.0, 3.0]:
		profile.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), St.GOLD if r > 5 else St.PANEL)


## Avatar: retrato de res://assets/ui/menu/avatar_<personaje>.png si existe; si no, silueta dibujada.
func _draw_avatar(av: Control) -> void:
	var c := av.size * 0.5
	var r := av.size.x * 0.5 - 3.0
	av.draw_circle(c, r + 3.0, Color(St.GOLD, 0.9))
	av.draw_circle(c, r, St.NIGHT)
	var k := String(ElfSkin.SKINS[clampi(char_pick.selected if char_pick != null else 0, 0, ElfSkin.SKINS.size() - 1)])
	var p := "res://assets/ui/menu/avatar_%s.png" % k
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p)
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 40:
			var a := TAU * i / 40.0
			var d := Vector2(cos(a), sin(a))
			pts.append(c + d * r)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		av.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
	else:
		av.draw_circle(c + Vector2(0, -r * 0.22), r * 0.34, Color(St.VIO_L, 0.8))
		av.draw_colored_polygon(MenuBtn._arc_poly(c + Vector2(0, r * 0.75), r * 0.62, r * 0.62), Color(St.VIO_L, 0.8))
	av.draw_arc(c, r + 1.5, 0, TAU, 48, St.GOLD, 2.0, true)


## Accesos rápidos arriba a la derecha (rombos): guía, amigos (partidas guardadas y en tu red), notificaciones
## (correo, con el número sin leer) y ajustes.
func _build_quick() -> void:
	quick = HBoxContainer.new()
	quick.name = "accesos"
	quick.add_theme_constant_override("separation", 14)
	add_child(quick)
	for spec in [["guia", "ayuda", "Cómo se juega"], ["amigos", "grupo", "Amigos y partidas"], ["campana", "campana", "Notificaciones"], ["ajustes", "engranaje", "Ajustes"]]:
		var b := Button.new()
		b.name = "rapido_" + spec[0]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(58, 58)
		b.tooltip_text = spec[2]
		var kind: String = spec[1]
		var key: String = spec[0]
		b.draw.connect(func():
			var c := b.size * 0.5
			var r := b.size.x * 0.48 * (1.06 if b.is_hovered() else 1.0)
			var d := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
			b.draw_colored_polygon(d, Color(St.NIGHT if b.is_hovered() else St.PANEL, 0.9))
			d.append(d[0])
			b.draw_polyline(d, Color(St.GOLD, 0.95 if b.is_hovered() else 0.65), 1.4, true)
			MenuBtn.draw_icon(b, kind, c, r * 0.36, St.TXT)
			if key == "campana" and mail != null and mail.unread() > 0:
				b.draw_circle(c + Vector2(r * 0.42, -r * 0.5), 7.0, St.RED)
				var f := ThemeDB.fallback_font
				var n := str(mail.unread())
				b.draw_string(f, c + Vector2(r * 0.42 - 3.5 * n.length(), -r * 0.5 + 4.5), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		quick_btns[key] = b
		quick.add_child(b)
	quick_btns.guia.pressed.connect(show_section.bind("inicio_guia"))
	quick_btns.amigos.pressed.connect(func(): ui.show_join(true))
	quick_btns.campana.pressed.connect(func():
		mail.show_cat("avisos" if mail.unread("avisos") > 0 else "recibidos")
		var l: Array = mail.in_cat(mail.cat)
		open_mail(l[0] if not l.is_empty() else {}))
	quick_btns.ajustes.pressed.connect(show_section.bind("opciones"))


## Barra inferior: modo de juego y versión, un consejo que cambia y el estado real de la carga (con su ruedita).
func _build_bottom() -> void:
	bottom = Control.new()
	bottom.name = "barra_inferior"
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.draw.connect(func():
		var n := 30
		for i in n:
			var a := 0.55 * (1.0 - absf(float(i) / n - 0.5) * 2.0)
			bottom.draw_line(Vector2(bottom.size.x * i / n, 0), Vector2(bottom.size.x * (i + 1) / n, 0), Color(St.GOLD, a * 0.6), 1.0))
	add_child(bottom)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(h)
	server_lbl = St.label("Un jugador", 14, St.TXT2)
	h.add_child(server_lbl)
	version_label = St.label("v" + UpdateCheck.current_version(), 14, St.TXT2)
	h.add_child(version_label)
	var mid := HBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(mid)
	mid.add_child(St.icon("estrella", 16))
	tip_lbl = St.label("", 14, St.TXT2)
	mid.add_child(tip_lbl)
	_show_tip(0)
	net_label = _wrap(St.label("", 13, Color("#ffb070")))
	net_label.custom_minimum_size.x = 220
	h.add_child(net_label)
	update_row = PanelContainer.new() # "Nueva versión disponible" + Descargar (update_check.gd)
	update_row.name = "update_banner"
	update_row.add_theme_stylebox_override("panel", Kit.box(Color("#0f2a1a", 0.9), Color("#9ae8a8", 0.7), 10, 1, 4))
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", SP)
	update_row.add_child(uh)
	update_label = St.label("", 13, Color("#9ae8a8"))
	uh.add_child(update_label)
	var dl_btn := Kit.button("Descargar", Color("#9ae8a8"), Color(0, 0, 0, 0), Color("#0f2a1a"), 13, 28)
	dl_btn.name = "update"
	dl_btn.pressed.connect(func(): OS.shell_open(ui.update_url))
	uh.add_child(dl_btn)
	update_row.visible = false
	h.add_child(update_row)
	spinner = Control.new()
	spinner.custom_minimum_size = Vector2(22, 22)
	spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spinner.draw.connect(func():
		var c := spinner.size * 0.5
		spinner.draw_arc(c, 9.0, 0, TAU, 32, Color(St.TXT2, 0.25), 2.0, true)
		spinner.draw_arc(c, 9.0, _spin, _spin + 2.0, 16, St.VIO_L, 2.0, true))
	h.add_child(spinner)
	load_label = St.label("Cargando el mundo…", 14, St.TXT2)
	h.add_child(load_label)


func _show_tip(i: int) -> void:
	_tip_i = posmod(i, TIPS.size())
	_tip_t = 0.0
	tip_lbl.text = "Consejo: " + String(TIPS[_tip_i])
	if is_inside_tree():
		tip_lbl.modulate.a = 0.0
		create_tween().tween_property(tip_lbl, "modulate:a", 1.0, 0.6)


## Inicio: centro, noticias y correo a la vista; cualquier otra sección: el panel central (los laterales se esconden
## con un fundido para que no compitan).
func _show_home(on: bool, anim: bool = true) -> void:
	var narrow := size.x > 0.0 and size.x < 1180.0
	_margin.visible = not on
	for n in [center_col, news, mail]:
		var want: bool = on and not (narrow and n != center_col)
		if anim and want and not n.visible and is_inside_tree():
			n.modulate.a = 0.0
			create_tween().tween_property(n, "modulate:a", 1.0, 0.25)
		n.visible = want
	if not on and anim and is_inside_tree():
		_content.modulate.a = 0.0
		create_tween().tween_property(_content, "modulate:a", 1.0, 0.2)


## Colocación según la ventana (1280×720 … 1920×1080 y más): todo escala con k desde una base de 1600×900.
func _relayout() -> void:
	var w := size.x if size.x > 0.0 else 1280.0
	var h := size.y if size.y > 0.0 else 720.0
	var k := clampf(minf(w / 1600.0, h / 900.0), 0.72, 1.35)
	var m := 24.0 * k
	var short := h < 800.0
	# perfil y accesos
	profile.scale = Vector2.ONE * k
	profile.position = Vector2(m, m * 0.7)
	var qn := quick.get_child_count()
	var qw := qn * 58.0 + (qn - 1) * 14.0
	quick.scale = Vector2.ONE * k
	quick.size = Vector2(qw, 58)
	quick.position = Vector2(w - m - qw * k - 6.0 * k, m * 0.7 + 8.0 * k)
	# barra inferior
	bottom.position = Vector2(m, h - 40.0 * k)
	bottom.size = Vector2(w - 2.0 * m, 36.0 * k)
	# columna central
	var cw := clampf(w * 0.26, 360.0, 470.0)
	emblem.set_compact(Vector2(minf(cw * 1.45, w * 0.42), (150.0 if short else 190.0) * k), int((44 if short else 54) * k))
	for b in [play_btn, nav.continuar, nav.guardar, nav.personajes, nav.crear, nav.unirse, nav.opciones, nav.salir]:
		b.custom_minimum_size.y = (60.0 if b == play_btn else 46.0) * (0.86 if short else 1.0) * clampf(k, 0.9, 1.2)
		b.add_theme_font_size_override("font_size", int((28 if b == play_btn else 20) * clampf(k, 0.85, 1.2)))
	(center_col.get_node("nav") as VBoxContainer).add_theme_constant_override("separation", int((8 if short else 11) * k))
	center_col.size = Vector2(maxf(cw, emblem.custom_minimum_size.x), 0)
	center_col.size = center_col.get_combined_minimum_size()
	center_col.position = Vector2((w - center_col.size.x) * 0.5, (54.0 if short else 86.0) * k) # los ojos del dragón quedan por encima
	(center_col.get_node("nav") as Control).custom_minimum_size.x = cw
	(center_col.get_node("nav") as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var nav_bottom := center_col.position.y + center_col.get_combined_minimum_size().y
	backdrop.circle_at = Vector2(0.5, clampf((nav_bottom + 70.0 * k) / h, 0.8, 0.94))
	# paneles laterales
	var sw := clampf(w * 0.255, 300.0, 520.0)
	var top := m * 0.7 + 118.0 * k
	var side_h := minf(h - top - 56.0 * k, 560.0 * k)
	for pnl in [news, mail]:
		pnl.size = Vector2(sw, 0)
		pnl.custom_minimum_size = Vector2(sw, 0)
	news.position = Vector2(m, top)
	news.size.y = minf(news.get_combined_minimum_size().y, side_h)
	mail.position = Vector2(w - m - sw, top)
	mail.size.y = minf(mail.get_combined_minimum_size().y, side_h)
	var narrow := w < 1180.0 # ventanas estrechas: los paneles laterales taparían los botones
	if section == "inicio":
		news.visible = not narrow
		mail.visible = not narrow
	# panel de secciones
	var pw := minf(1040.0, w - 2.0 * m)
	_margin.position = Vector2((w - pw) * 0.5, top - 10.0 * k)
	_margin.size = Vector2(pw, h - (top - 10.0 * k) - 52.0 * k)
	_content.custom_minimum_size = _margin.size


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


func _nav_button(text: String, nm: String, ico: String = "", primary: bool = false) -> Button:
	var b := MenuBtn.new(text, nm, ico, primary)
	return b


## Marca el botón de la sección abierta (línea violeta bajo el texto).
func _mark_active() -> void:
	var cur := {"crear": "crear", "unirse": "unirse", "opciones": "opciones"}.get(section, "") as String
	for k in nav:
		(nav[k] as MenuBtn).set_selected(k == cur)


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
	if s == "correo" and old != s:
		load("res://scripts/audio/sfx.gd").ui("mail")
	if _sec_tween != null and _sec_tween.is_valid():
		_sec_tween.kill()
	for k in SECTIONS:
		var on: bool = k == s
		panels[k].visible = on
		pages[k].visible = on
		panels[k].modulate.a = 1.0
		panels[k].position.x = 0.0
	_mark_active()
	_show_home(s == "inicio", old != s)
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
	if chars != null and chars.visible:
		chars.close()
		return true
	if section == "inicio":
		return false
	show_section("inicio")
	return true


## Pantalla «Personajes» (character_select.gd): tapa la portada mientras está abierta.
func open_chars() -> void:
	if section != "inicio":
		show_section("inicio")
	for n in [center_col, news, mail, profile, quick, bottom]:
		n.visible = false
	chars.open(_level())
	load("res://scripts/audio/sfx.gd").ui("ui_confirm")


func _chars_closed() -> void:
	sync_char()
	for n in [profile, quick, bottom]:
		n.visible = true
	profile.get_node("avatar").queue_redraw()
	_show_home(section == "inicio")
	_relayout()


## Teclas del menú que no son Esc (ui_root.handle_input): hoy solo las usa la pantalla «Personajes».
func menu_key(k: int, echo: bool) -> bool:
	return chars != null and chars.visible and chars.key(k, echo)


## Nivel que muestran las tarjetas: el de la partida cargada; antes de cargarla, el de la partida guardada.
func _level() -> int:
	var w = ui.w if ui != null else null
	if w != null and bool(w.generated) and int(w.P.lvl) > 1:
		return int(w.P.lvl)
	if FileAccess.file_exists(SaveGame.PATH):
		var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
		if f != null and f.get_length() < 16 * 1024 * 1024:
			var j = JSON.parse_string(f.get_as_text())
			if j is Dictionary and (j.get("lvl") is float or j.get("lvl") is int):
				return clampi(int(j.lvl), 1, 200)
	return 1


## Pause menu: «Continuar»; co-op buttons only while hosting («Tu sala» shows the code).
func set_paused(on: bool, is_host: bool) -> void:
	if chars != null and chars.visible:
		chars.close()
	sync_char()
	paused = on
	play_btn.text = "Continuar" if on else "Jugar"
	nav.guardar.visible = on
	nav.guardar.text = "Guardar partida"
	nav.continuar.visible = not on
	coop_row.visible = (not on) or is_host
	nav.unirse.visible = not on
	nav.crear.text = "Tu sala" if (on and is_host) else "Crear sala"
	if section != "inicio":
		show_section("inicio")
	_relayout()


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
	host_btn.disabled = not ready or hosting
	load_label.text = "" if ready else "Cargando el mundo…"
	load_label.visible = not ready
	spinner.visible = not ready


# ---------------- inicio: gallery + how to play ----------------
## «Cómo se juega» y créditos: sección «inicio_guia» (botón de la estrella arriba a la derecha). La sección «inicio»
## no tiene panel: es la portada (logotipo, botones, noticias y correo).
func _build_home(how_to: Array) -> void:
	_section("inicio")
	var v := _section("inicio_guia")
	_title(v, "Cómo se juega")
	v.add_child(_para("Explora, sobrevive y lucha en un mundo abierto. Recoge recursos, construye tu campamento y vuela con el poder del viento. Juega solo o con hasta 3 amigos.", 16))
	var how := _card(v, "how_card")
	var ul := RichTextLabel.new()
	ul.name = "how_to"
	ul.bbcode_enabled = true
	ul.fit_content = true
	ul.scroll_active = false
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ul.add_theme_font_size_override("normal_font_size", 15)
	ul.add_theme_font_size_override("bold_font_size", 15)
	ul.add_theme_color_override("default_color", TXT)
	ul.add_theme_constant_override("line_separation", 5)
	ul.text = "\n".join(PackedStringArray(how_to.map(func(s): return "[color=#D4B77D]◆[/color]  " + String(s))))
	how.add_child(ul)
	var crc := _card(v, "credits_card")
	crc.add_child(_sub("Créditos", 16))
	var cr := _para(CREDITS, 12, MUTED)
	cr.name = "credits"
	crc.add_child(cr)


## Sección «noticia»: el texto completo de una noticia (menu_news.gd emite `opened`).
func _build_news_page() -> void:
	news_page = _section("noticia")


func open_news(e: Dictionary) -> void:
	for c in news_page.get_children():
		c.free()
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	var ty: Array = MenuNews.TYPES.get(String(e.get("tipo", "")), ["estrella", St.VIO_L])
	tags.add_child(St.tag(String(e.get("etiqueta", "")), ty[1]))
	if bool(e.get("prueba", false)):
		tags.add_child(St.tag("Dato de prueba", St.RED))
	tags.add_child(St.label(St.rel_date(String(e.get("fecha", ""))), 13, St.TXT2))
	news_page.add_child(tags)
	_title(news_page, String(e.get("titulo", "")))
	var ip := String(e.get("imagen", ""))
	if ip != "" and ResourceLoader.exists(ip):
		var tr := TextureRect.new()
		tr.texture = load(ip)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(0, 300)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		news_page.add_child(tr)
	news_page.add_child(_para(String(e.get("cuerpo", e.get("resumen", ""))), 16))
	show_section("noticia")


## Sección «correo»: a la izquierda todos los mensajes, a la derecha el abierto con Reclamar si trae recompensa.
func _build_mail_page() -> void:
	mail_page = _section("correo")
	_title(mail_page, "Correo")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SP * 3)
	mail_page.add_child(row)
	mail_list = VBoxContainer.new()
	mail_list.name = "correo_lista"
	mail_list.custom_minimum_size.x = 320
	mail_list.add_theme_constant_override("separation", 8)
	row.add_child(mail_list)
	mail_detail = VBoxContainer.new()
	mail_detail.name = "correo_mensaje"
	mail_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mail_detail.add_theme_constant_override("separation", 10)
	row.add_child(mail_detail)


func open_mail(e: Dictionary) -> void:
	mail_cur = e
	for c in mail_list.get_children():
		c.free()
	for m in mail.entries:
		var b := St.row_button("m_" + String(m.id), 48)
		var h := St.row_box(b)
		var t := St.label(String(m.get("asunto", "")), 14, St.GOLD if m == e else St.TXT, true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.custom_minimum_size.x = 60
		h.add_child(t)
		h.add_child(St.label(St.rel_date(String(m.get("fecha", ""))), 12, St.TXT2))
		var mid := String(m.id)
		b.draw.connect(func():
			if not mail.is_read(mid):
				b.draw_circle(Vector2(b.size.x - 6, 6), 4.0, St.RED))
		b.pressed.connect(open_mail.bind(m))
		mail_list.add_child(b)
	for c in mail_detail.get_children():
		c.free()
	if e.is_empty():
		mail_detail.add_child(_para("No hay mensajes.", 15, MUTED))
		show_section("correo")
		return
	mail.mark_read(String(e.id))
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	var cn: Array = MenuMail.CATS.filter(func(c): return c[0] == String(e.get("cat", "")))
	tags.add_child(St.tag(cn[0][1] if not cn.is_empty() else "Correo", St.VIO_L))
	if bool(e.get("prueba", false)):
		tags.add_child(St.tag("Dato de prueba", St.RED))
	mail_detail.add_child(tags)
	mail_detail.add_child(St.label(String(e.get("asunto", "")), 26, St.TXT, true))
	mail_detail.add_child(St.label("De: %s · %s" % [String(e.get("de", "")), St.rel_date(String(e.get("fecha", "")))], 13, St.TXT2))
	mail_detail.add_child(_para(String(e.get("cuerpo", "")), 16))
	if mail.has_reward(e):
		var rc := _card(mail_detail, "recompensa")
		var r: Dictionary = e.recompensa
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 12)
		rh.add_child(St.icon("regalo", 30))
		var rl := St.label("Recompensa: %s ×%d" % [load("res://scripts/data/ref_data.gd").item_name(String(r.get("item", ""))), int(r.get("n", 0))], 16, St.GOLD)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		var cb := _cta("Reclamar" if mail.can_claim(e) else "Reclamada", "reclamar", 160, 40, 15)
		cb.disabled = not mail.can_claim(e)
		cb.pressed.connect(func():
			mail_result.text = mail.claim(e, ui.w if ui != null else null)
			cb.disabled = not mail.can_claim(e)
			cb.text = "Reclamar" if mail.can_claim(e) else "Reclamada")
		rh.add_child(cb)
		rc.add_child(rh)
	mail_result = St.label("", 14, Color("#9ae8a8"))
	mail_detail.add_child(mail_result)
	mail.show_cat(mail.cat)
	quick_btns.campana.queue_redraw()
	show_section("correo")


## Jugar / Continuar partida: con la cinemática (fuera de pruebas) o directo. En pausa vuelve al juego sin más.
func play_pressed() -> void:
	if cine != null:
		return
	if paused or not cinematic_enabled:
		if paused or (ui != null and ui.w != null and bool(ui.w.generated)):
			ui.start_game()
		return
	if section != "inicio":
		show_section("inicio")
	load("res://scripts/audio/sfx.gd").ui("ui_confirm")
	cine = MenuCinematic.new()
	cine.finished.connect(func(): cine = null)
	cine.run(self)


## Deja el menú como al principio tras la cinemática (para la pausa).
func reset_after_cinematic() -> void:
	for n in [center_col, news, mail, profile, quick, bottom, emblem]:
		n.modulate.a = 1.0
	for k in ["zoom", "energy", "dive"]:
		backdrop.set_param(k, 1.0 if k == "zoom" else 0.0)
	backdrop.set_param("eye_k", 1.0)
	backdrop.set_param("circle_k", 1.0)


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
	_option(g, "hud_style", "Estilo de HUD", Settings.HUD_STYLE_NAMES, func(i: int): ui.set_setting("hud_style", Settings.HUD_STYLES[i]))
	_option(g, "modelo", "Modelo del héroe", Settings.CHARACTER_NAMES, func(i: int): ui.set_setting("modelo", Settings.CHARACTERS[i])) # hero_vrm.gd CHARS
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
	_check(c, "crouch_toggle", "Mayús alterna agacharse (en vez de mantener)")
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
				"hud_style":
					idx = maxi(0, Settings.HUD_STYLES.find(String(v)))
				"modelo":
					idx = maxi(0, Settings.CHARACTERS.find(String(v)))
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


# ---------------- cada fotograma: perfil, consejos, estado de la carga ----------------
func _tween() -> Tween:
	return create_tween() if is_inside_tree() else null


## Mientras el fondo del menú tapa la pantalla el mundo 3D se dibuja a MENU_3D_SCALE de resolución (no se apaga:
## así sus shaders se compilan ya y no dan tirones al entrar). Al ocultarse o en el fundido final vuelve la escala
## de Opciones (render_scale).
const MENU_3D_SCALE := 0.25
var _low3d := false


func _set_low3d(on: bool) -> void:
	if on == _low3d or not is_inside_tree():
		return
	_low3d = on
	var vp := get_viewport()
	if on:
		vp.scaling_3d_scale = MENU_3D_SCALE
	else:
		var rs = ui.settings.get("render_scale", 1.0) if ui != null and ui.get("settings") is Dictionary else 1.0
		vp.scaling_3d_scale = float(rs)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_set_low3d(false)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_set_low3d(false)
		return
	_set_low3d(DisplayServer.get_name() != "headless") # también en la cinemática: menu_cinematic.gd la quita al entrar
	_tip_t += dt
	if _tip_t >= TIP_EVERY:
		_show_tip(_tip_i + 1)
	if spinner.visible:
		_spin = fmod(_spin + dt * 5.0, TAU)
		spinner.queue_redraw()
	name_lbl.visible = not name_input.visible
	name_lbl.text = name_input.text if name_input.text.strip_edges() != "" else "Explorador"
	var w = ui.w if ui != null else null
	if w != null and bool(w.generated):
		var P = w.P
		lvl_lbl.text = "Nv. %d" % int(P.lvl)
		var xp := clampf(float(P.xp) / maxf(1.0, float(P.xp_need(P.lvl))), 0.0, 1.0)
		if absf(xp - _xp) > 0.001:
			_xp = xp
			xp_bar.queue_redraw()
	var c = ui._coop() if ui != null and ui.main != null else null
	var srv := "Un jugador"
	if c != null and c.role() == "host":
		srv = "Sala propia"
	elif c != null and c.role() == "client":
		srv = "En la sala de un amigo"
	server_lbl.text = srv
	nav.continuar.disabled = not FileAccess.file_exists(SaveGame.PATH)
	nav.continuar.tooltip_text = "" if not nav.continuar.disabled else "No hay ninguna partida guardada"


