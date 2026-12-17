## Pantalla «Personajes» del menú principal (botón de main_menu.gd). Capa a pantalla completa sobre el fondo del menú:
##
##   Personajes                                                   ┌──────────────────────┐
##   ┌ tarjeta (retrato, nombre, Nv., raza) ✦ ┐      [ vista 3D ]  │ nombre · título      │
##   ┌ tarjeta …                              ┐      [  girable ]  │ raza · nivel         │
##   ┌ + Crear personaje — Próximamente       ┐       pedestal    │ descripción          │
##                                                                 │ [Seleccionar] [Volver]│
##                                                                 └──────────────────────┘
## Los datos salen de character_data.gd (plantel = aspectos de elf_skin.gd) y la elección se guarda con
## ElfSkin.set_choice en user://aspecto.cfg, así que F6, el selector del perfil y Opciones siguen a la par y la
## partida arranca con ella (hero_visual.gd → ElfSkin.sync). La vista 3D (character_preview.gd) solo existe mientras
## la pantalla está abierta. Teclado: ↑/↓ cambia de tarjeta, ←/→ gira, Intro elige, Esc vuelve (ui_root → menu_key).
extends Control

signal closed
signal chosen(skin: String)

const CD := preload("res://scripts/data/character_data.gd")
const St := preload("res://scripts/game/menu_style.gd")
const MenuBtn := preload("res://scripts/game/menu_button.gd")
const Preview := preload("res://scripts/game/character_preview.gd")

const GOLD := Color("#D4B77D")
const GOLD_L := Color("#fff2c8")
const VIO := Color("#7952CC")
const VIO_L := Color("#B084FF")
const TXT := Color("#F2EEE6")
const TXT2 := Color("#A4ACC4")
const PANEL := Color("#151B32")
const CARD_H := 92.0

var roster: Array = []
var cur := 0 # tarjeta enfocada (la que se ve en 3D)
var lvl := 1
var preview # character_preview.gd (solo con la pantalla abierta)
var cards: Array[Button] = []
var new_card: Button
var list: VBoxContainer
var left: VBoxContainer
var info: PanelContainer
var name_l: Label
var title_l: Label
var race_l: Label
var desc_l: Label
var state_l: Label
var pick_btn: Button
var back_btn: Button
var hint_l: Label
var _t := 0.0
var _portraits := {} # skin -> Texture2D (res://assets/ui/menu/avatar_<skin>.png)


func _init() -> void:
	name = "personajes"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	resized.connect(_relayout)


func _build() -> void:
	left = VBoxContainer.new()
	left.name = "lista"
	left.add_theme_constant_override("separation", 14)
	add_child(left)
	var hd := VBoxContainer.new()
	hd.add_theme_constant_override("separation", 2)
	left.add_child(hd)
	var tl := St.label("Personajes", 40, GOLD, true)
	tl.add_theme_color_override("font_shadow_color", Color(VIO, 0.6))
	tl.add_theme_constant_override("shadow_offset_y", 2)
	tl.add_theme_constant_override("shadow_outline_size", 6)
	hd.add_child(tl)
	hd.add_child(St.label("Elige con quién cruzarás el umbral", 15, TXT2))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	sc.add_child(list)
	info = PanelContainer.new()
	info.name = "ficha"
	St.panel(info, 26)
	add_child(info)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	info.add_child(iv)
	state_l = St.label("", 13, VIO_L)
	iv.add_child(state_l)
	name_l = St.label("", 32, TXT, true)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(name_l)
	title_l = St.label("", 16, GOLD, true)
	iv.add_child(title_l)
	race_l = St.label("", 14, TXT2)
	iv.add_child(race_l)
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, 14)
	rule.draw.connect(func():
		var y := rule.size.y * 0.5
		rule.draw_line(Vector2(0, y), Vector2(rule.size.x, y), Color(GOLD, 0.35), 1.0)
		var c := Vector2(rule.size.x * 0.5, y)
		rule.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)]), GOLD))
	iv.add_child(rule)
	desc_l = St.label("", 15, TXT)
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.custom_minimum_size = Vector2(240, 0)
	iv.add_child(desc_l)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.custom_minimum_size = Vector2(0, 12)
	iv.add_child(gap)
	pick_btn = MenuBtn.new("Seleccionar", "elegir", "play", true)
	pick_btn.custom_minimum_size = Vector2(0, 56)
	pick_btn.pressed.connect(confirm)
	iv.add_child(pick_btn)
	back_btn = MenuBtn.new("Volver", "volver_pj", "", false)
	back_btn.custom_minimum_size = Vector2(0, 44)
	back_btn.pressed.connect(close)
	iv.add_child(back_btn)
	for b in [pick_btn, back_btn]:
		b.add_theme_font_override("font", St.serif())
		b.focus_mode = Control.FOCUS_NONE
	hint_l = St.label("Arrastra para girar  ·  ↑ ↓ cambiar  ·  Intro elegir  ·  Esc volver", 13, Color(TXT2, 0.8))
	hint_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint_l)


## Abre la pantalla con el personaje elegido ahora enfocado. `level`: nivel de la partida (lo muestran las tarjetas:
## hoy todos comparten el mismo progreso; los personajes creados tendrán el suyo en character_data.gd).
func open(level: int = 1) -> void:
	lvl = maxi(1, level)
	roster = CD.roster()
	_fill()
	cur = CD.selected_index()
	visible = true
	modulate.a = 0.0
	if is_inside_tree():
		create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	else:
		modulate.a = 1.0
	if preview == null:
		preview = Preview.new()
		add_child(preview)
		move_child(preview, left.get_index() + 1)
	focus(cur)
	_relayout()


func close() -> void:
	if not visible:
		return
	visible = false
	if preview != null: # libera la escena 3D y los cuerpos (memoria y GPU)
		preview.queue_free()
		preview = null
	closed.emit()


func _fill() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	cards.clear()
	for i in roster.size():
		var b := Button.new()
		b.name = "pj_%d" % i
		b.custom_minimum_size = Vector2(0, CARD_H)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = String(roster[i].title)
		b.draw.connect(_draw_card.bind(b, i))
		b.pressed.connect(_card_pressed.bind(i))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		list.add_child(b)
		cards.append(b)
	new_card = Button.new() # el creador de personajes aún no existe: tarjeta vacía
	new_card.name = "pj_nuevo"
	new_card.custom_minimum_size = Vector2(0, CARD_H * 0.8)
	new_card.flat = true
	new_card.disabled = true
	new_card.focus_mode = Control.FOCUS_NONE
	new_card.tooltip_text = "Razas, rostro, peinado, ojos, piel, complexión y ropa inicial: muy pronto"
	new_card.draw.connect(_draw_new_card)
	list.add_child(new_card)


func _card_pressed(i: int) -> void:
	if i == cur: # segundo clic en la misma tarjeta = elegir
		confirm()
	else:
		focus(i)


## Enfoca la tarjeta `i`: la vista 3D cambia (con transición) y la ficha se rellena.
func focus(i: int) -> void:
	if roster.is_empty():
		return
	var old := cur
	cur = clampi(i, 0, roster.size() - 1)
	var e: Dictionary = roster[cur]
	if preview != null:
		preview.show_char(e)
	name_l.text = String(e.name)
	title_l.text = String(e.title)
	race_l.text = "%s  ·  Nv. %d" % [e.race_name, lvl]
	desc_l.text = String(e.desc)
	var in_use := cur == CD.selected_index()
	state_l.text = "✦ EN USO" if in_use else ("BLOQUEADO" if bool(e.locked) else "")
	pick_btn.text = "Seleccionado" if in_use else "Seleccionar"
	pick_btn.disabled = in_use or bool(e.locked)
	for c in cards:
		c.queue_redraw()
	if old != cur and is_inside_tree():
		load("res://scripts/audio/sfx.gd").ui("ui_hover")
		info.modulate.a = 0.4
		create_tween().tween_property(info, "modulate:a", 1.0, 0.22)


## Seleccionar: guarda la elección (user://aspecto.cfg) y la deja lista para la partida.
func confirm() -> void:
	if roster.is_empty() or not CD.select(roster[cur], DisplayServer.get_name() != "headless"):
		return
	if is_inside_tree():
		load("res://scripts/audio/sfx.gd").ui("ui_confirm")
	if preview != null:
		preview._burst()
	focus(cur)
	chosen.emit(String(roster[cur].skin))


## Teclas mientras está abierta (main_menu.gd menu_key). Devuelve true si la usó.
func key(k: int, echo: bool) -> bool:
	match k:
		KEY_UP, KEY_W:
			focus(cur - 1)
		KEY_DOWN, KEY_S:
			focus(cur + 1)
		KEY_LEFT, KEY_A:
			if preview != null:
				preview.nudge(-0.18)
		KEY_RIGHT, KEY_D:
			if preview != null:
				preview.nudge(0.18)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not echo:
				confirm()
		KEY_ESCAPE:
			if not echo:
				close()
		_:
			return false
	return true


# ------------------------------------------------------------------------------------------------ dibujo
func _draw() -> void:
	# velo sobre el fondo del menú: violeta noche, más oscuro a los lados, y un halo detrás del pedestal
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.025, 0.07, 0.72))
	if preview != null:
		var pc: Vector2 = preview.position + preview.size * Vector2(0.5, 0.62)
		for i in 6:
			var r: float = preview.size.x * (0.5 - i * 0.07)
			draw_circle(pc, r, Color(VIO, 0.035))
	# filigrana dorada arriba y abajo
	var m := s.x * 0.03
	for y in [s.y * 0.06, s.y * 0.94]:
		draw_line(Vector2(m, y), Vector2(s.x - m, y), Color(GOLD, 0.18), 1.0)
		var c := Vector2(s.x * 0.5, y)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]), Color(GOLD, 0.6))


func _portrait(skin: String) -> Texture2D:
	if not _portraits.has(skin):
		var p := "res://assets/ui/menu/avatar_%s.png" % skin
		_portraits[skin] = load(p) if ResourceLoader.exists(p) else null
	return _portraits[skin]


func _draw_card(b: Button, i: int) -> void:
	if i >= roster.size():
		return
	var e: Dictionary = roster[i]
	var s := b.size
	if s.x < 120.0: # aún sin colocar
		return
	var hov := b.is_hovered()
	var on := i == cur
	var used := i == CD.selected_index()
	var acc: Color = e.accent
	var x0 := 8.0 if on else (4.0 if hov else 0.0)
	var ch := 14.0 # esquinas en chaflán
	var pts := PackedVector2Array([Vector2(x0 + ch, 0), Vector2(s.x - ch, 0), Vector2(s.x, ch), Vector2(s.x, s.y - ch),
		Vector2(s.x - ch, s.y), Vector2(x0 + ch, s.y), Vector2(x0, s.y - ch), Vector2(x0, ch)])
	b.draw_colored_polygon(pts, Color(PANEL, 0.92 if on else 0.78))
	if on: # brillo violeta desde la izquierda
		var glow := PackedVector2Array([pts[7], pts[0], Vector2(s.x * 0.6, 0), Vector2(s.x * 0.6, s.y), pts[5], pts[6]])
		b.draw_colored_polygon(glow, Color(VIO, 0.16 + 0.05 * sin(_t * 2.4)))
	var ln := pts.duplicate()
	ln.append(pts[0])
	b.draw_polyline(ln, Color(GOLD, 0.9) if on else Color(GOLD, 0.45 if hov else 0.22), 1.6 if on else 1.0, true)
	if on: # marcador lateral
		b.draw_line(Vector2(x0 - 6, 16), Vector2(x0 - 6, s.y - 16), GOLD, 2.0)
	# retrato: círculo con aro dorado
	var pc := Vector2(x0 + 18 + 30, s.y * 0.5)
	var pr := 30.0
	b.draw_circle(pc, pr + 2.5, Color(GOLD, 0.9 if on else 0.6))
	b.draw_circle(pc, pr, Color(0.08, 0.07, 0.15))
	var tex := _portrait(String(e.skin))
	if tex != null:
		var poly := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 36:
			var a := TAU * k / 36.0
			var d := Vector2(cos(a), sin(a))
			poly.append(pc + d * pr)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		b.draw_colored_polygon(poly, Color.WHITE if not bool(e.locked) else Color(0.5, 0.5, 0.5), uvs, tex)
	else:
		_silhouette(b, pc, pr, acc, String(e.race) == "elfo")
	# textos
	var f := St.serif()
	var tx := pc.x + pr + 16.0
	b.draw_string(f, Vector2(tx, s.y * 0.5 - 8), String(e.name), HORIZONTAL_ALIGNMENT_LEFT, s.x - tx - 40, 19, TXT if not bool(e.locked) else TXT2)
	b.draw_string(get_theme_default_font(), Vector2(tx, s.y * 0.5 + 16), "Nv. %d  ·  %s" % [lvl, e.race_name], HORIZONTAL_ALIGNMENT_LEFT, s.x - tx - 40, 14, TXT2)
	b.draw_rect(Rect2(tx, s.y * 0.5 + 24, 34, 3), acc)
	if used: # personaje en uso: rombo dorado con brillo
		var c := Vector2(s.x - 26, s.y * 0.5)
		var r := 9.0 + 1.5 * sin(_t * 3.0)
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), GOLD)
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)]), GOLD_L)
		b.draw_arc(c, r + 5, 0, TAU, 24, Color(GOLD, 0.35), 1.0, true)


## Retrato dibujado si no hay PNG: busto con el color del personaje (orejas puntiagudas para los elfos).
func _silhouette(ci: CanvasItem, c: Vector2, r: float, acc: Color, elf: bool) -> void:
	var col := Color(acc, 0.9)
	ci.draw_circle(c + Vector2(0, -r * 0.22), r * 0.32, col)
	ci.draw_colored_polygon(MenuBtn._arc_poly(c + Vector2(0, r * 0.82), r * 0.62, r * 0.6), col)
	if elf:
		for sx in [-1.0, 1.0]:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(sx * r * 0.26, -r * 0.3), c + Vector2(sx * r * 0.58, -r * 0.5),
				c + Vector2(sx * r * 0.28, -r * 0.12)]), col)


func _draw_new_card() -> void:
	var b := new_card
	var s := b.size
	var dash := 8.0
	var rect := [Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y), Vector2(0, 0)]
	for k in 4:
		var a: Vector2 = rect[k]
		var z: Vector2 = rect[k + 1]
		var n := int(a.distance_to(z) / (dash * 2.0))
		for j in n:
			var u0 := float(j) / n
			var u1 := (float(j) + 0.5) / n
			b.draw_line(a.lerp(z, u0), a.lerp(z, u1), Color(GOLD, 0.3), 1.0)
	b.draw_rect(Rect2(Vector2(2, 2), s - Vector2(4, 4)), Color(PANEL, 0.35))
	var c := Vector2(48, s.y * 0.5)
	b.draw_arc(c, 20, 0, TAU, 32, Color(GOLD, 0.45), 1.4, true)
	b.draw_line(c + Vector2(-9, 0), c + Vector2(9, 0), Color(GOLD, 0.6), 2.0)
	b.draw_line(c + Vector2(0, -9), c + Vector2(0, 9), Color(GOLD, 0.6), 2.0)
	b.draw_string(St.serif(), Vector2(84, s.y * 0.5 - 4), "Crear personaje", HORIZONTAL_ALIGNMENT_LEFT, s.x - 100, 18, Color(TXT, 0.6))
	b.draw_string(get_theme_default_font(), Vector2(84, s.y * 0.5 + 17), "Próximamente", HORIZONTAL_ALIGNMENT_LEFT, s.x - 100, 13, Color(VIO_L, 0.75))


# ------------------------------------------------------------------------------------------------ colocación
func _relayout() -> void:
	var w := size.x if size.x > 0.0 else 1280.0
	var h := size.y if size.y > 0.0 else 720.0
	var k := clampf(minf(w / 1600.0, h / 900.0), 0.7, 1.35)
	var m := 40.0 * k
	var lw := clampf(w * 0.25, 300.0, 440.0)
	left.position = Vector2(m, h * 0.09)
	left.size = Vector2(lw, h * 0.82)
	var iw := clampf(w * 0.24, 290.0, 420.0)
	info.position = Vector2(w - m - iw, h * 0.2)
	info.size = Vector2(iw, 0)
	info.size = Vector2(iw, maxf(info.get_combined_minimum_size().y, h * 0.56))
	if preview != null:
		var px := m + lw + 20.0 * k
		var pw := w - px - (iw + m + 20.0 * k)
		preview.position = Vector2(px, h * 0.07)
		preview.size = Vector2(pw, h * 0.82)
	hint_l.position = Vector2(0, h * 0.94 + 8)
	hint_l.size = Vector2(w, 20)
	queue_redraw()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	if cards.size() > 0 and int(_t * 10.0) != int((_t - dt) * 10.0): # rombo «en uso» y brillo: 10 veces por segundo
		for c in cards:
			c.queue_redraw()
