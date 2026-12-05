## Menú principal a pantalla completa (no está en mundo.html, que solo tenía la tarjeta #start).
## Lo crea ui_root.gd dentro de `start` (el ColorRect con el sombreado de viñeta), así que todo lo que
## muestra u oculta `start` sigue funcionando. Detrás se ve el mundo en 3D girando (main.gd _update_cam).
##
##  ┌ emblema animado ┐  ┌──────────── panel de contenido (cambia con fundido + deslizamiento) ────────────┐
##  │ Tu nombre       │  │ inicio:   «Imágenes del juego» (capturas reales del mundo) + cómo se juega   │
##  │ Jugar/Continuar │  │ crear:    explicación, «Daño entre amigos», Crear sala → código + Copiar     │
##  │ Crear sala      │  │ unirse:   «Partidas públicas»: en tu red, salas guardadas, IP:PUERTO         │
##  │ Unirse a una…   │  │ opciones: pestañas Gráficos / Controles / Sonido (settings.gd)               │
##  │ Opciones        │  │                                                                              │
##  │ Salir           │  │                                                                              │
##  │ versión / aviso │  └──────────────────────────────────────────────────────────────────────────────┘
##
## Galería: cada SHOT_EVERY s, con el menú visible y el mundo generado, una SubViewport con su propia
## Camera3D (mismo World3D que la vista principal, otro ángulo de la órbita) renderiza una vez y se guarda
## como PNG en user://capturas (máximo 8); al abrir el juego se cargan las últimas. Nada de esto en headless.
## La lógica de red (host_room, show_join, _render_join…) sigue en ui_root.gd; aquí solo hay vista.
extends Control

signal section_changed(old: String, new: String)

const Kit := preload("res://scripts/game/ui_kit.gd")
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
const TXT := Color("#f1ece4")
const MUTED := Color("#aaa59c")
const PANEL_BG := Color(0.07, 0.075, 0.1, 0.78)

const KEYS := [
	["W A S D / flechas", "Moverse"], ["Ratón", "Mirar"], ["Clic izquierdo", "Atacar"],
	["Clic derecho / F", "Golpe potente"], ["Espacio", "Saltar (tres veces: volar)"], ["Mayús", "Correr"],
	["C", "Esquivar"], ["E", "Usar, recoger, domar, hablar"], ["H", "Montar / bajar"], ["G", "Volar"],
	["Z", "Bajar en vuelo"], ["1 – 6", "Elegir elemento"], ["Q / rueda", "Siguiente elemento"],
	["X", "Arma / báculo"], ["R", "Comer"], ["T", "Poción"], ["V", "Primera / tercera persona"],
	["B", "Construir (1-6 pieza, R girar, clic colocar, X quitar)"], ["I / Tab", "Mochila"],
	["º / F2", "Consola de administrador"], ["Esc", "Pausa (guarda) / cerrar panel"],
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
## Visible attribution required by the Sant Ferran model's data (assets/sant_ferran/LICENSE.md).
const CREDITS := "Castell de Sant Ferran: contiene información de OpenStreetMap, © colaboradores de OpenStreetMap, disponible bajo la Open Database License (ODbL) 1.0; datos catastrales: Dirección General del Catastro; alturas del terreno: © Instituto Geográfico Nacional (scne.es), CC BY 4.0. Motor: Godot Engine (MIT)."
var update_row: PanelContainer
var update_label: Label
# crear
var ff_check: CheckButton
var host_btn: Button
var room_box: VBoxContainer
var room_code_label: Label
var copy_btn: Button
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


func _init() -> void:
	name = "main_menu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Builds every node. `how_to` = BBCode lines for «Cómo se juega» (ui_root START_LI).
func build(ui_root, how_to: Array) -> void:
	ui = ui_root
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	row.add_child(_build_left())
	var right := PanelContainer.new()
	right.name = "content"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pst := Kit.box(PANEL_BG, Color(GOLD, 0.28), 18, 1, 22)
	pst.shadow_color = Color(0, 0, 0, 0.35)
	pst.shadow_size = 18
	right.add_theme_stylebox_override("panel", pst)
	row.add_child(right)
	stack = Control.new()
	stack.clip_contents = true
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(stack)
	_build_home(how_to)
	_build_create()
	_build_join()
	_build_options()
	for s in SECTIONS:
		var on: bool = s == section
		panels[s].visible = on
		pages[s].visible = on
	_mark_active()


# ---------------- left column ----------------
func _build_left() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "left"
	v.custom_minimum_size.x = 440
	v.add_theme_constant_override("separation", 10)
	emblem = MenuEmblem.new() # animated logo: title + the six element orbs (menu_emblem.gd)
	emblem.set_compact(Vector2(440, 140), 44)
	v.add_child(emblem)
	name_input = LineEdit.new()
	name_input.name = "name"
	name_input.placeholder_text = "Tu nombre"
	name_input.max_length = 14
	name_input.custom_minimum_size = Vector2(300, 44)
	name_input.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_input.add_theme_font_size_override("font_size", 16)
	name_input.add_theme_stylebox_override("normal", Kit.box(Color(0.06, 0.065, 0.085, 0.8), Color(GOLD, 0.35), 10, 1, 10))
	name_input.add_theme_stylebox_override("focus", Kit.box(Color(0, 0, 0, 0), GOLD, 10, 2, 10))
	v.add_child(name_input)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	play_btn = _nav_button("Jugar", "play", true)
	v.add_child(play_btn)
	nav.jugar = play_btn
	coop_row = VBoxContainer.new()
	coop_row.add_theme_constant_override("separation", 10)
	nav.crear = _nav_button("Crear sala", "nav_crear")
	nav.crear.pressed.connect(show_section.bind("crear"))
	coop_row.add_child(nav.crear)
	nav.unirse = _nav_button("Unirse a una partida", "nav_unirse")
	nav.unirse.pressed.connect(func(): ui.show_join(true))
	coop_row.add_child(nav.unirse)
	v.add_child(coop_row)
	nav.opciones = _nav_button("Opciones", "nav_opciones")
	nav.opciones.pressed.connect(show_section.bind("opciones"))
	v.add_child(nav.opciones)
	nav.salir = _nav_button("Salir", "nav_salir")
	nav.salir.pressed.connect(func(): ui.quit_game())
	v.add_child(nav.salir)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)
	load_label = Kit.label("Cargando el mundo…", 14, MUTED)
	v.add_child(load_label)
	net_label = _wrap(Kit.label("", 13, Color("#ffb070")))
	net_label.custom_minimum_size.x = 420
	v.add_child(net_label)
	update_row = PanelContainer.new() # "Nueva versión disponible" + Descargar (update_check.gd)
	update_row.name = "update_banner"
	update_row.add_theme_stylebox_override("panel", Kit.box(Color("#0f2a1a", 0.9), Color("#9ae8a8", 0.7), 10, 1, 8))
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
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
	version_label = Kit.label("v" + UpdateCheck.current_version(), 12, Color("#8a857c"))
	v.add_child(version_label)
	return v


## Big left-column button: one StyleBoxFlat shared by every state, tweened on hover (slide + glow + scale).
func _nav_button(text: String, nm: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 50)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", 22)
	var fg := GOLD if primary else TXT
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color.WHITE if not primary else Color("#fff2c8"))
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.35))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	b.add_theme_constant_override("outline_size", 2)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(GOLD, 0.16) if primary else Color(0.05, 0.055, 0.08, 0.55)
	sb.border_color = Color(GOLD, 0.55 if primary else 0.22)
	sb.border_width_left = 3
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 16
	sb.shadow_color = Color(GOLD, 0.0)
	sb.shadow_size = 0
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	var ds := sb.duplicate() as StyleBoxFlat
	ds.bg_color = Color(sb.bg_color, sb.bg_color.a * 0.5)
	ds.border_color = Color(sb.border_color, 0.1)
	b.add_theme_stylebox_override("disabled", ds)
	b.set_meta("sb", sb)
	b.set_meta("bg", sb.bg_color)
	b.set_meta("border", sb.border_color)
	b.mouse_entered.connect(_hover.bind(b, true))
	b.mouse_exited.connect(_hover.bind(b, false))
	b.resized.connect(func(): b.pivot_offset = Vector2(0, b.size.y * 0.5))
	return b


func _hover(b: Button, on: bool) -> void:
	if on and b.disabled:
		return
	var sb: StyleBoxFlat = b.get_meta("sb")
	var bg: Color = b.get_meta("bg")
	var border: Color = b.get_meta("border")
	if b.has_meta("tw"):
		var old: Tween = b.get_meta("tw")
		if old != null and old.is_valid():
			old.kill()
	var tw := _tween()
	var to_margin := 38.0 if on else 22.0
	var to_bg := Color(bg.lightened(0.15), minf(1.0, bg.a + 0.25)) if on else bg
	var to_border := Color(GOLD, 1.0) if on else border
	var to_glow := Color(GOLD, 0.28) if on else Color(GOLD, 0.0)
	var to_scale := Vector2(1.04, 1.04) if on else Vector2.ONE
	if tw == null:
		sb.content_margin_left = to_margin
		sb.bg_color = to_bg
		sb.border_color = to_border
		sb.shadow_color = to_glow
		sb.shadow_size = 14 if on else 0
		b.scale = to_scale
		return
	b.set_meta("tw", tw)
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sb, "content_margin_left", to_margin, 0.18)
	tw.tween_property(sb, "bg_color", to_bg, 0.18)
	tw.tween_property(sb, "border_color", to_border, 0.18)
	tw.tween_property(sb, "shadow_color", to_glow, 0.25)
	tw.tween_property(sb, "shadow_size", 14 if on else 0, 0.25)
	tw.tween_property(b, "scale", to_scale, 0.18)


## Highlights the nav button of the current section (thicker gold edge).
func _mark_active() -> void:
	var cur := {"crear": "crear", "unirse": "unirse", "opciones": "opciones"}.get(section, "") as String
	for k in nav:
		var b: Button = nav[k]
		var sb: StyleBoxFlat = b.get_meta("sb")
		sb.border_width_left = 7 if k == cur else 3


# ---------------- sections ----------------
func _section(s: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = "sec_" + s
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	panels[s] = sc
	pages[s] = v
	return v


func _title(v: VBoxContainer, text: String) -> void:
	v.add_child(Kit.label(text, 26, GOLD, true))


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _para(text: String, size: int = 15, col: Color = TXT) -> Label:
	var l := _wrap(Kit.label(text, size, col))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Switches the right panel (fade + slide in). Emits section_changed(old, new) when it changes.
func show_section(s: String) -> void:
	if not panels.has(s):
		return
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
			p.position.x = 36.0
			tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(p, "modulate:a", 1.0, 0.25)
			tw.tween_property(p, "position:x", 0.0, 0.3)
		section_changed.emit(old, s)


## Esc: back to «inicio». Returns false when already there.
func back() -> bool:
	if section == "inicio":
		return false
	show_section("inicio")
	return true


## Pause menu: «Continuar»; co-op buttons only while hosting («Tu sala» shows the code).
func set_paused(on: bool, is_host: bool) -> void:
	paused = on
	play_btn.text = "Continuar" if on else "Jugar"
	coop_row.visible = (not on) or is_host
	nav.unirse.visible = not on
	nav.crear.text = "Tu sala" if (on and is_host) else "Crear sala"
	if section != "inicio":
		show_section("inicio")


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
	frame.add_theme_stylebox_override("panel", Kit.box(Color(0.02, 0.025, 0.04, 0.9), Color(GOLD, 0.25), 12, 1, 0))
	frame.custom_minimum_size = Vector2(560, 315)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	thumbs.add_theme_constant_override("separation", 8)
	v.add_child(thumbs)
	v.add_child(_para("Explora, sobrevive y lucha en un mundo abierto. Recoge recursos, construye tu campamento y vuela con el poder del viento. Juega solo o con hasta 3 amigos."))
	v.add_child(Kit.label("Cómo se juega", 18, GOLD, true))
	var ul := RichTextLabel.new()
	ul.name = "how_to"
	ul.bbcode_enabled = true
	ul.fit_content = true
	ul.scroll_active = false
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ul.add_theme_font_size_override("normal_font_size", 14)
	ul.add_theme_font_size_override("bold_font_size", 14)
	ul.text = "\n".join(PackedStringArray(how_to.map(func(s): return "•  " + String(s))))
	v.add_child(ul)
	v.add_child(Kit.label("Créditos", 18, GOLD, true))
	var cr := _para(CREDITS)
	cr.name = "credits"
	v.add_child(cr)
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


# ---------------- crear sala ----------------
func _build_create() -> void:
	var v := _section("crear")
	_title(v, "Crear sala")
	v.add_child(_para("Abre tu mundo para que hasta 3 amigos se unan a tu partida. Los jugadores de tu misma red la verán sola en «Unirse a una partida»; por Internet tendrán que escribir tu código (IP:puerto). Tu mundo y tu progreso se guardan en tu ordenador."))
	ff_check = CheckButton.new()
	ff_check.name = "friendly_fire"
	ff_check.text = "Daño entre amigos"
	ff_check.focus_mode = Control.FOCUS_NONE
	ff_check.add_theme_font_size_override("font_size", 16)
	ff_check.toggled.connect(func(on: bool): ui.friendly_fire = on)
	v.add_child(ff_check)
	v.add_child(_para("Si está activado, tus hechizos y golpes también hieren a los demás jugadores de la sala.", 13, MUTED))
	host_btn = Kit.button("Crear sala", GOLD, GOLD, Color("#1b1407"), 17, 48)
	host_btn.name = "host"
	host_btn.custom_minimum_size.x = 220
	host_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	host_btn.pressed.connect(func(): ui.host_room())
	v.add_child(host_btn)
	room_box = VBoxContainer.new()
	room_box.name = "room_box"
	room_box.add_theme_constant_override("separation", 8)
	room_box.visible = false
	v.add_child(room_box)
	room_box.add_child(Kit.label("Código de la sala", 14, MUTED))
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 12)
	room_box.add_child(cr)
	room_code_label = Kit.label("", 28, Color("#9ae8a8"), true)
	cr.add_child(room_code_label)
	copy_btn = Kit.button("Copiar", Color("#2a2e38"), Color("#9ae8a8"), Color("#9ae8a8"), 14, 40)
	copy_btn.name = "copy_code"
	copy_btn.custom_minimum_size.x = 110
	copy_btn.pressed.connect(copy_code)
	cr.add_child(copy_btn)
	room_box.add_child(_para("Pásaselo a tus amigos: lo escriben en «Unirse a una partida» → IP:PUERTO.", 13, MUTED))
	var enter := Kit.button("Entrar al mundo", GOLD, GOLD, Color("#1b1407"), 17, 48)
	enter.name = "enter_world"
	enter.custom_minimum_size.x = 220
	enter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	enter.pressed.connect(func(): ui.start_game())
	room_box.add_child(enter)


## After a room is created: code + Copiar; the options can no longer change.
func show_room_code(code: String) -> void:
	hosting = true
	room_code_label.text = code
	room_box.visible = true
	host_btn.visible = false
	ff_check.disabled = true


func copy_code() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(room_code_label.text)
	copy_btn.text = "¡Copiado!"


# ---------------- unirse (partidas públicas) ----------------
func _build_join() -> void:
	join_box = _section("unirse")
	join_box.name = "join_box"
	_title(join_box, "Partidas públicas")
	join_box.add_child(Kit.label("En tu red", 15, GOLD, true))
	lan_list = VBoxContainer.new()
	lan_list.name = "lan_list"
	join_box.add_child(lan_list)
	join_box.add_child(Kit.label("Salas guardadas", 15, GOLD, true))
	saved_list = VBoxContainer.new()
	saved_list.name = "saved_list"
	join_box.add_child(saved_list)
	join_box.add_child(Kit.label("Otra sala (por Internet: IP de Tailscale o IP pública del anfitrión)", 13, MUTED))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 8)
	code_input = LineEdit.new()
	code_input.name = "code"
	code_input.placeholder_text = "IP:PUERTO"
	code_input.custom_minimum_size = Vector2(190, 40)
	code_input.text_submitted.connect(func(_t): ui.join_room())
	jr.add_child(code_input)
	room_name_input = LineEdit.new()
	room_name_input.name = "room_name"
	room_name_input.placeholder_text = "Nombre (opcional)"
	room_name_input.max_length = 32
	room_name_input.custom_minimum_size = Vector2(160, 40)
	jr.add_child(room_name_input)
	var save_btn := Kit.button("Guardar", Color("#2a2e38"), Color("#363a46"), TXT, 14, 40)
	save_btn.name = "save_room"
	save_btn.pressed.connect(func(): ui.save_room())
	jr.add_child(save_btn)
	var join_btn := Kit.button("Unirse", GOLD, Color(0, 0, 0, 0), Color("#1b1407"), 14, 40)
	join_btn.name = "join"
	join_btn.custom_minimum_size.x = 90
	join_btn.pressed.connect(func(): ui.join_room())
	jr.add_child(join_btn)
	join_box.add_child(jr)
	join_box.add_child(_para("Las partidas de Internet aparecen aquí si las guardas; la lista pública por Internet necesitará un servidor.", 13, MUTED))


# ---------------- opciones ----------------
func _build_options() -> void:
	var v := _section("opciones")
	_title(v, "Opciones")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	for i in OPT_TABS.size():
		var k: String = OPT_TABS[i]
		var b := Kit.button(OPT_TAB_NAMES[i], Color("#2a2e38"), Color("#363a46"), TXT, 15, 38)
		b.name = "opt_tab_" + k
		b.custom_minimum_size.x = 130
		b.toggle_mode = true
		b.add_theme_stylebox_override("pressed", Kit.box(Color(GOLD, 0.22), GOLD, 10, 1, 6))
		b.pressed.connect(show_opt_tab.bind(k))
		tabs.add_child(b)
		opt_tab_btns[k] = b
	v.add_child(HSeparator.new())
	# Gráficos
	var g := _opt_page("graficos", v)
	var qn: Array = Settings.QUALITY_NAMES.duplicate()
	qn.append("Personalizada")
	_option(g, "quality", "Calidad", qn, func(i: int): ui.set_setting("quality", Settings.QUALITIES[i]))
	(opt_ctrls.quality as OptionButton).set_item_disabled(4, true)
	_option(g, "shadows", "Sombras", Settings.SHADOW_NAMES, func(i: int): ui.set_setting("shadows", i))
	_slider(g, "render_scale", "Escala de resolución", 50, 100, 5, 100.0, "%d %%")
	_option(g, "msaa", "Antialiasing (MSAA)", Settings.MSAA_NAMES, func(i: int): ui.set_setting("msaa", i))
	_check(g, "glow", "Resplandor")
	_slider(g, "view_dist", "Distancia de visión", 50, 150, 5, 100.0, "%d %%")
	g.add_child(HSeparator.new())
	_check(g, "fullscreen", "Pantalla completa")
	_check(g, "vsync", "Sincronización vertical (VSync)")
	var fps_names: Array = Settings.FPS_LIMITS.map(func(f: int): return "Sin límite" if f == 0 else str(f))
	_option(g, "max_fps", "Límite de FPS", fps_names, func(i: int): ui.set_setting("max_fps", Settings.FPS_LIMITS[i]))
	_slider(g, "fov", "Campo de visión", 50, 100, 1, 1.0, "%d°")
	_check(g, "show_fps", "Mostrar FPS")
	# Controles
	var c := _opt_page("controles", v)
	_slider(c, "mouse_sens", "Sensibilidad del ratón", 20, 300, 5, 100.0, "%d %%")
	_check(c, "invert_y", "Invertir eje Y")
	c.add_child(HSeparator.new())
	c.add_child(Kit.label("Teclas", 17, GOLD, true))
	var grid := GridContainer.new()
	grid.name = "keys"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4)
	for kv in KEYS:
		var kl := Kit.label(String(kv[0]), 14, Color("#ffe08a"), true)
		kl.custom_minimum_size.x = 170
		grid.add_child(kl)
		grid.add_child(Kit.label(String(kv[1]), 14))
	c.add_child(grid)
	# Sonido
	var s := _opt_page("sonido", v)
	_slider(s, "volume", "Volumen general", 0, 100, 1, 100.0, "%d %%")
	var reset := Kit.button("Restablecer valores", Color("#2a2e38"), Color("#363a46"), TXT, 14, 38)
	reset.name = "opt_reset"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func(): ui.reset_settings())
	v.add_child(HSeparator.new())
	v.add_child(reset)
	show_opt_tab("graficos")


func _opt_page(k: String, parent: VBoxContainer) -> VBoxContainer:
	var p := VBoxContainer.new()
	p.name = "opt_" + k
	p.add_theme_constant_override("separation", 8)
	parent.add_child(p)
	opt_pages[k] = p
	return p


func _opt_row(parent: VBoxContainer, label: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	var l := Kit.label(label, 15)
	l.custom_minimum_size.x = 240
	r.add_child(l)
	parent.add_child(r)
	return r


func _option(parent: VBoxContainer, key: String, label: String, items: Array, cb: Callable) -> void:
	var o := OptionButton.new()
	o.name = "opt_" + key
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(200, 34)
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
	var val := Kit.label("", 14, MUTED)
	val.custom_minimum_size.x = 64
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
