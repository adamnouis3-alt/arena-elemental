## Buzón del menú principal (derecha). Mensajes en res://data/menu/correo.json (ver su _ayuda); lo leído y lo reclamado
## se guarda en user://correo.cfg. Pestañas Recibidos / Recompensas / Avisos / Eventos con su número de mensajes sin
## leer, filas con icono, asunto, fecha relativa y punto rojo si no se ha leído. Al pulsar una fila (o «Abrir correo»)
## se emite `opened` y main_menu.gd muestra el mensaje entero con el botón Reclamar si trae recompensa.
## Los mensajes de prueba (prueba: true) se marcan como tales y reclamarlos no entrega nada.
extends PanelContainer

signal opened(entry: Dictionary)
signal changed # leído / reclamado: el menú actualiza la campana

const St := preload("res://scripts/game/menu_style.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const PATH := "res://data/menu/correo.json"
const STATE := "user://correo.cfg"
const CATS := [["recibidos", "Recibidos", "sobre"], ["recompensas", "Recompensas", "regalo"],
	["avisos", "Avisos", "megafono"], ["eventos", "Eventos", "calendario"]]
const MAX_ROWS := 4

var entries: Array = []
var state_path := STATE
var cfg := ConfigFile.new()
var cat := "recibidos"
var tabs := {} # cat -> Button
var rows: VBoxContainer
var empty_label: Label
var badge: Control


func _init() -> void:
	name = "correo"
	St.panel(self, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var hd := St.header("Correo", "sobre")
	v.add_child(hd)
	badge = Control.new() # punto rojo junto al sobre con mensajes sin leer
	badge.custom_minimum_size = Vector2(0, 0)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.draw.connect(func():
		if unread() > 0:
			badge.draw_circle(Vector2(30, -40), 5.5, St.RED))
	v.add_child(badge)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 6)
	v.add_child(tr)
	for c in CATS:
		var b := Button.new()
		b.name = "tab_" + c[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 32)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_font_override("font", St.serif())
		b.pressed.connect(show_cat.bind(c[0]))
		tabs[c[0]] = b
		tr.add_child(b)
	rows = VBoxContainer.new()
	rows.name = "lista"
	rows.add_theme_constant_override("separation", 8)
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(rows)
	empty_label = St.label("No hay mensajes.", 14, St.TXT2)
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(empty_label)
	var open := Button.new()
	open.name = "abrir_correo"
	open.text = "Abrir correo"
	open.focus_mode = Control.FOCUS_NONE
	open.custom_minimum_size = Vector2(0, 40)
	open.add_theme_font_override("font", St.serif())
	open.add_theme_font_size_override("font_size", 17)
	var ob := St.box(Color(St.NIGHT, 0.6), Color(St.GOLD, 0.55), 20, 1, 6)
	var oh := St.box(Color(St.VIO, 0.45), Color(St.GOLD, 0.9), 20, 1, 6)
	open.add_theme_stylebox_override("normal", ob)
	open.add_theme_stylebox_override("hover", oh)
	open.add_theme_stylebox_override("pressed", oh)
	open.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	open.add_theme_color_override("font_color", St.TXT)
	open.pressed.connect(func():
		var l := in_cat(cat)
		if not l.is_empty():
			opened.emit(l[0]))
	v.add_child(open)
	load_entries(PATH)


## Lee los mensajes (más recientes primero) y el estado guardado. Devuelve cuántos hay.
func load_entries(path: String, state: String = STATE) -> int:
	state_path = state
	cfg = ConfigFile.new()
	cfg.load(state_path)
	entries = St.read_list(path, "correo")
	entries.sort_custom(func(a, b): return String(a.get("fecha", "")) > String(b.get("fecha", "")))
	show_cat(cat)
	return entries.size()


func in_cat(c: String) -> Array:
	return entries.filter(func(e): return String(e.get("cat", "recibidos")) == c)


func is_read(id: String) -> bool:
	return bool(cfg.get_value("leido", id, false))


func is_claimed(id: String) -> bool:
	return bool(cfg.get_value("reclamado", id, false))


## Mensajes sin leer (de una categoría, o de todas con "").
func unread(c: String = "") -> int:
	var n := 0
	for e in entries:
		if (c == "" or String(e.get("cat", "")) == c) and not is_read(String(e.id)):
			n += 1
	return n


func mark_read(id: String) -> void:
	if is_read(id):
		return
	cfg.set_value("leido", id, true)
	cfg.save(state_path)
	_refresh_counts()
	changed.emit()


func has_reward(e: Dictionary) -> bool:
	var r = e.get("recompensa")
	return typeof(r) == TYPE_DICTIONARY and String(r.get("item", "")) != "" and int(r.get("n", 0)) > 0


func can_claim(e: Dictionary) -> bool:
	return has_reward(e) and not is_claimed(String(e.id))


## Reclama la recompensa de un mensaje. Los de prueba solo se marcan; los reales necesitan el mundo cargado (`w`)
## y van al inventario del jugador (inventory_ops.gd add). Devuelve el texto que muestra el menú.
func claim(e: Dictionary, w = null) -> String:
	if not can_claim(e):
		return "Ya reclamada." if has_reward(e) else ""
	var r: Dictionary = e.recompensa
	if not bool(e.get("prueba", false)):
		if w == null or not bool(w.get("generated")):
			return "Espera a que cargue el mundo."
		Inv.add(w.P, String(r.item), int(r.n))
	cfg.set_value("reclamado", String(e.id), true)
	cfg.save(state_path)
	changed.emit()
	if bool(e.get("prueba", false)):
		return "Reclamada (dato de prueba: no se entrega nada)."
	return "Recibido: %s ×%d" % [Ref.item_name(String(r.item)), int(r.n)]


func show_cat(c: String) -> void:
	cat = c
	for k in tabs:
		var on: bool = k == c
		var b: Button = tabs[k]
		var sb := St.box(Color(St.VIO, 0.55) if on else Color(St.NIGHT, 0.5), Color(St.GOLD, 0.8 if on else 0.3), 16, 1, 4)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", St.TXT if on else St.TXT2)
		b.add_theme_color_override("font_hover_color", St.TXT)
	_refresh_counts()
	for ch in rows.get_children():
		ch.free()
	var l := in_cat(c)
	for i in mini(l.size(), MAX_ROWS):
		rows.add_child(_row(l[i]))
	empty_label.visible = l.is_empty()


func _refresh_counts() -> void:
	for c in CATS:
		var n := unread(c[0])
		tabs[c[0]].text = c[1] + (" (%d)" % n if n > 0 else "")
	badge.queue_redraw()
	for r in rows.get_children():
		r.queue_redraw()


func _row(e: Dictionary) -> Button:
	var id := String(e.id)
	var b := St.row_button("correo_" + id, 62)
	var h := St.row_box(b)
	var ci: Array = CATS.filter(func(c): return c[0] == String(e.get("cat", "")))
	var ico: String = ci[0][2] if not ci.is_empty() else "sobre"
	h.add_child(St.icon("regalo" if has_reward(e) else ico, 28))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := St.label(String(e.get("asunto", "")), 15, St.GOLD, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.custom_minimum_size.x = 80
	top.add_child(t)
	top.add_child(St.label(St.rel_date(String(e.get("fecha", ""))), 12, St.TXT2))
	v.add_child(top)
	var sub := St.label(String(e.get("cuerpo", "")), 12, St.TXT2)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.custom_minimum_size.x = 80
	v.add_child(sub)
	b.draw.connect(func():
		if not is_read(id):
			b.draw_circle(Vector2(b.size.x - 7, 7), 4.5, St.RED))
	b.pressed.connect(func(): opened.emit(e))
	return b
