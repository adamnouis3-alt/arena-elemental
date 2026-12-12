## Panel de noticias del menú principal (izquierda). Los datos vienen de res://data/menu/noticias.json: para añadir una
## noticia basta con añadir una entrada al JSON (ver su campo _ayuda); este código no cambia.
## Arriba, un carrusel con las destacadas (imagen o banda de color del tipo, etiqueta, título y resumen; cambia solo
## cada ROTATE s y con los puntos); debajo, las demás en filas. Al pulsar una se emite `opened` y main_menu.gd abre el
## texto completo en la sección «noticia».
extends PanelContainer

signal opened(entry: Dictionary)

const St := preload("res://scripts/game/menu_style.gd")
const PATH := "res://data/menu/noticias.json"
const ROTATE := 7.0
const MAX_ROWS := 3
## tipo → [icono, color]
const TYPES := {
	"actualizacion": ["estrella", Color("#B084FF")], "contenido": ["regalo", Color("#7fb2ff")],
	"evento": ["calendario", Color("#D4B77D")], "novedad": ["megafono", Color("#8ee0c0")], "parche": ["marcador", Color("#A4ACC4")]}

var entries: Array = []
var featured: Array = []
var feat_idx := 0
var _feat_t := 0.0
var feat_card: Button
var feat_img: TextureRect
var feat_band: Control
var feat_tag: HBoxContainer
var feat_title: Label
var feat_text: Label
var dots: HBoxContainer
var rows: VBoxContainer


func _init() -> void:
	name = "noticias"
	St.panel(self, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	v.add_child(St.header("Noticias", "megafono"))
	feat_card = St.row_button("noticia_destacada", 190)
	feat_card.clip_contents = true
	feat_card.pressed.connect(func():
		if not featured.is_empty():
			opened.emit(featured[feat_idx]))
	v.add_child(feat_card)
	feat_band = Control.new() # sin imagen: degradado del color del tipo
	feat_band.set_anchors_preset(Control.PRESET_FULL_RECT)
	feat_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feat_band.draw.connect(_draw_band)
	feat_card.add_child(feat_band)
	feat_img = TextureRect.new()
	feat_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	feat_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feat_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	feat_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feat_card.add_child(feat_img)
	var shade := Control.new() # el texto se lee sobre la imagen
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.draw.connect(func():
		var n := 16
		for i in n:
			var a := 0.92 * pow(1.0 - float(i) / n, 1.3)
			shade.draw_rect(Rect2(shade.size.x * i / n * 0.75, 0, shade.size.x * 0.75 / n + 1, shade.size.y), Color(St.PANEL, a)))
	feat_card.add_child(shade)
	var fm := MarginContainer.new()
	fm.set_anchors_preset(Control.PRESET_FULL_RECT)
	fm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right", "top", "bottom"]:
		fm.add_theme_constant_override("margin_" + s, 14)
	feat_card.add_child(fm)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fm.add_child(fv)
	feat_tag = HBoxContainer.new()
	feat_tag.add_theme_constant_override("separation", 6)
	fv.add_child(feat_tag)
	feat_title = St.label("", 26, St.TXT, true)
	feat_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feat_title.custom_minimum_size.x = 200
	feat_title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fv.add_child(feat_title)
	feat_text = St.label("", 14, St.TXT)
	feat_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feat_text.custom_minimum_size.x = 210
	feat_text.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fv.add_child(feat_text)
	dots = HBoxContainer.new()
	dots.alignment = BoxContainer.ALIGNMENT_CENTER
	dots.add_theme_constant_override("separation", 6)
	v.add_child(dots)
	rows = VBoxContainer.new()
	rows.name = "lista"
	rows.add_theme_constant_override("separation", 8)
	v.add_child(rows)
	load_entries(PATH)


## Lee las noticias (más recientes primero) y rehace el panel. Devuelve cuántas hay.
func load_entries(path: String) -> int:
	entries = St.read_list(path, "noticias")
	entries.sort_custom(func(a, b): return String(a.get("fecha", "")) > String(b.get("fecha", "")))
	featured = entries.filter(func(e): return bool(e.get("destacada", false)))
	if featured.is_empty() and not entries.is_empty():
		featured = [entries[0]]
	feat_idx = 0
	_render()
	return entries.size()


func _render() -> void:
	for c in dots.get_children():
		c.free()
	for i in featured.size():
		var d := Button.new()
		d.name = "punto_%d" % i
		d.focus_mode = Control.FOCUS_NONE
		d.custom_minimum_size = Vector2(16, 16)
		d.flat = true
		d.pressed.connect(show_featured.bind(i))
		d.draw.connect(func():
			var on := i == feat_idx
			d.draw_circle(d.size * 0.5, 4.0 if on else 3.0, St.TXT if on else Color(St.TXT2, 0.5)))
		dots.add_child(d)
	dots.visible = featured.size() > 1
	feat_card.visible = not featured.is_empty()
	show_featured(0)
	for c in rows.get_children():
		c.free()
	var n := 0
	for e in entries:
		if featured.has(e) or n >= MAX_ROWS:
			continue
		rows.add_child(_row(e))
		n += 1


func show_featured(i: int) -> void:
	if featured.is_empty():
		return
	feat_idx = posmod(i, featured.size())
	_feat_t = 0.0
	var e: Dictionary = featured[feat_idx]
	for c in feat_tag.get_children():
		c.free()
	var ty: Array = TYPES.get(String(e.get("tipo", "")), ["estrella", St.VIO_L])
	feat_tag.add_child(St.tag(String(e.get("etiqueta", "")), ty[1]))
	if bool(e.get("prueba", false)):
		feat_tag.add_child(St.tag("Prueba", St.RED))
	feat_title.text = String(e.get("titulo", ""))
	feat_text.text = String(e.get("resumen", ""))
	var ip := String(e.get("imagen", ""))
	feat_img.texture = load(ip) if ip != "" and ResourceLoader.exists(ip) else null
	feat_band.set_meta("col", ty[1])
	feat_band.queue_redraw()
	for d in dots.get_children():
		d.queue_redraw()
	if is_inside_tree():
		feat_card.modulate.a = 0.4
		create_tween().tween_property(feat_card, "modulate:a", 1.0, 0.35)


func _draw_band() -> void:
	var col: Color = feat_band.get_meta("col", St.VIO_L)
	var s := feat_band.size
	var n := 20
	for i in n:
		var k := float(i) / n
		feat_band.draw_rect(Rect2(s.x * k, 0, s.x / n + 1, s.y), Color(St.NIGHT.lerp(col, 0.35 * k), 0.9))
	for j in 5: # rombos decorativos a la derecha
		var c := Vector2(s.x * (0.72 + 0.05 * j), s.y * (0.3 + 0.1 * (j % 3)))
		var r := 10.0 + j * 4.0
		feat_band.draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]), Color(col, 0.35), 1.2, true)


func _row(e: Dictionary) -> Button:
	var b := St.row_button("noticia_" + String(e.id), 66)
	var h := St.row_box(b)
	var ty: Array = TYPES.get(String(e.get("tipo", "")), ["estrella", St.VIO_L])
	h.add_child(St.icon(ty[0], 30, ty[1]))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(St.label(String(e.get("etiqueta", "")), 12, ty[1]))
	if bool(e.get("prueba", false)):
		top.add_child(St.tag("Prueba", St.RED))
	v.add_child(top)
	v.add_child(St.label(String(e.get("titulo", "")), 16, St.TXT, true))
	var sub := St.label(String(e.get("resumen", "")), 12, St.TXT2)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.custom_minimum_size.x = 120
	v.add_child(sub)
	var arrow := Control.new()
	arrow.custom_minimum_size = Vector2(14, 0)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(func():
		var c := arrow.size * 0.5
		arrow.draw_polyline(PackedVector2Array([c + Vector2(-3, -7), c + Vector2(4, 0), c + Vector2(-3, 7)]), St.GOLD, 2.0, true))
	h.add_child(arrow)
	b.pressed.connect(func(): opened.emit(e))
	return b


func _process(dt: float) -> void:
	if featured.size() < 2 or not is_visible_in_tree():
		return
	_feat_t += dt
	if _feat_t >= ROTATE and not feat_card.is_hovered():
		show_featured(feat_idx + 1)
