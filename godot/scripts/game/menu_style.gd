## Paleta y piezas comunes del menú principal (main_menu.gd, menu_news.gd, menu_mail.gd): paneles con borde dorado
## fino y un rombo arriba, cabeceras con icono, etiquetas y fechas relativas. Sin texturas.
extends RefCounted

const BG := Color("#090D1C")
const PANEL := Color("#151B32")
const NIGHT := Color("#202D50")
const VIO := Color("#7952CC")
const VIO_L := Color("#B084FF")
const GOLD := Color("#D4B77D")
const TXT := Color("#F2EEE6")
const TXT2 := Color("#A4ACC4")
const RED := Color("#e0485a")
const MB := preload("res://scripts/game/menu_button.gd")

static var _serif: Font


static func serif() -> Font:
	if _serif == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia",
			"DejaVu Serif", "Liberation Serif", "Noto Serif", "serif"])
		f.font_weight = 600
		_serif = f
	return _serif


static func box(bg: Color, border: Color, radius: int = 10, bw: int = 1, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb


## Panel grande (noticias, correo, secciones): fondo translúcido, borde dorado, sombra violeta y un rombo arriba.
static func panel(c: PanelContainer, pad: int = 16) -> void:
	var sb := box(Color(PANEL, 0.86), Color(GOLD, 0.45), 12, 1, pad)
	sb.shadow_color = Color(VIO, 0.22)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 4)
	c.add_theme_stylebox_override("panel", sb)
	c.draw.connect(func():
		var x := c.size.x * 0.5
		var d := PackedVector2Array([Vector2(x, -6), Vector2(x + 6, 0), Vector2(x, 6), Vector2(x - 6, 0)])
		c.draw_colored_polygon(d, GOLD)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x, -2.5), Vector2(x + 2.5, 0), Vector2(x, 2.5), Vector2(x - 2.5, 0)]), PANEL)
		c.draw_line(Vector2(x - 60, 0), Vector2(x - 9, 0), Color(GOLD, 0.8), 1.2, true)
		c.draw_line(Vector2(x + 9, 0), Vector2(x + 60, 0), Color(GOLD, 0.8), 1.2, true))


static func label(text: String, fs: int = 15, col: Color = TXT, serif_font: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if serif_font:
		l.add_theme_font_override("font", serif())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Icono dibujado (menu_button.gd draw_icon) en un Control cuadrado.
static func icon(kind: String, px: int, col: Color = GOLD) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): MB.draw_icon(c, kind, c.size * 0.5, c.size.y * 0.5, col))
	return c


## Cabecera de panel: icono dorado + título serif y una línea dorada debajo que se desvanece.
static func header(title: String, ico: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(icon(ico, 30))
	var l := label(title, 26, TXT, true)
	h.add_child(l)
	v.add_child(h)
	var line := Control.new()
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func():
		var n := 24
		for i in n:
			var a := 0.7 * (1.0 - float(i) / n)
			line.draw_line(Vector2(line.size.x * i / n, 1), Vector2(line.size.x * (i + 1) / n, 1), Color(GOLD, a), 1.0))
	v.add_child(line)
	return v


## Etiqueta pequeña con fondo (tipo de noticia, «Prueba»).
static func tag(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(Color(col, 0.22), Color(col, 0.75), 6, 1, 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(label(text, 12, col.lerp(Color.WHITE, 0.45)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


## «Hoy», «Ayer», «Hace 3 d» o la fecha (dd/mm/aaaa) para una fecha AAAA-MM-DD; `today` en el mismo formato
## (vacío: la fecha del sistema).
static func rel_date(d: String, today: String = "") -> String:
	if today == "":
		today = Time.get_date_string_from_system()
	var a := Time.get_unix_time_from_datetime_string(d + "T00:00:00")
	var b := Time.get_unix_time_from_datetime_string(today + "T00:00:00")
	var days := int(round((b - a) / 86400.0))
	if d.length() < 10:
		return d
	if days == 0:
		return "Hoy"
	if days == 1:
		return "Ayer"
	if days > 1 and days < 7:
		return "Hace %d d" % days
	return "%s/%s/%s" % [d.substr(8, 2), d.substr(5, 2), d.substr(0, 4)]


## Lee una lista de un JSON del menú; [] si falta o está mal (el menú nunca se rompe por un dato).
static func read_list(path: String, key: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(j) != TYPE_DICTIONARY or typeof(j.get(key)) != TYPE_ARRAY:
		return []
	var out := []
	for e in j[key]:
		if typeof(e) == TYPE_DICTIONARY and String(e.get("id", "")) != "":
			out.append(e)
	return out


## Fila clicable (noticias y correo): un Button plano con su contenido dentro; se ilumina al pasar el ratón.
static func row_button(nm: String, min_h: int) -> Button:
	var b := Button.new()
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, min_h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := box(Color(NIGHT, 0.45), Color(GOLD, 0.22), 8, 1, 10)
	var hv := box(Color(NIGHT, 0.8), Color(VIO_L, 0.6), 8, 1, 10)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("hover_pressed", hv)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## Contenido de una fila: margen y fila horizontal que no capturan el ratón (el clic va al Button).
static func row_box(b: Button) -> HBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 10 if s in ["left", "right"] else 6)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	return h
