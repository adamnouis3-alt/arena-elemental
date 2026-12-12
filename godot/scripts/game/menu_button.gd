## Botón del menú principal (main_menu.gd): placa alargada con las puntas en rombo, icono a la izquierda del texto y
## marco dorado fino. Al pasar el ratón la placa se ilumina y se ensancha un poco; al pulsar se hunde (escala 0.97).
## `primary` (Jugar) es más alto, violeta y con alas doradas a los lados. Todo se dibuja en _draw; el texto es el del
## propio Button (fuente serif del menú), así que el foco con mando y los tests siguen funcionando igual.
## También guarda los iconos del menú (draw_icon), dibujados con líneas: sin texturas.
extends Button

const C_PANEL := Color("#151B32")
const C_NIGHT := Color("#202D50")
const C_VIO := Color("#7952CC")
const C_VIO_L := Color("#B084FF")
const C_GOLD := Color("#D4B77D")
const C_TXT := Color("#F2EEE6")
const C_TXT2 := Color("#A4ACC4")

var icon_kind := ""
var primary := false
var hot := 0.0 # 0..1, animado (encima / foco)
var press := 0.0
var selected := false # sección abierta
var _tw: Tween


func _init(text_: String = "", nm: String = "", ico: String = "", primary_: bool = false) -> void:
	text = text_
	name = nm
	icon_kind = ico
	primary = primary_
	focus_mode = Control.FOCUS_NONE
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	custom_minimum_size = Vector2(0, 64 if primary else 50)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_font_size_override("font_size", 30 if primary else 22)
	var none := StyleBoxEmpty.new()
	none.content_margin_left = 64
	none.content_margin_right = 30
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, none)
	# el texto del Button se dibuja debajo de _draw: transparente, y _draw lo pinta encima de la placa
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	add_theme_constant_override("outline_size", 0)
	mouse_entered.connect(_set_hot.bind(true))
	mouse_exited.connect(_set_hot.bind(false))
	focus_entered.connect(_set_hot.bind(true))
	focus_exited.connect(_set_hot.bind(false))
	button_down.connect(_set_press.bind(true))
	button_up.connect(_set_press.bind(false))
	resized.connect(func(): pivot_offset = size * 0.5)


func _set_hot(on: bool) -> void:
	if disabled and on:
		return
	_anim("hot", 1.0 if on else 0.0, 0.16)


func _set_press(on: bool) -> void:
	_anim("press", 1.0 if on else 0.0, 0.08)


func _anim(prop: String, to: float, dur: float) -> void:
	if not is_inside_tree():
		set(prop, to)
		queue_redraw()
		return
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		set(prop, v)
		scale = Vector2.ONE * (1.0 - 0.03 * press + 0.012 * hot)
		queue_redraw(), float(get(prop)), to, dur)


func set_selected(on: bool) -> void:
	selected = on
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var mid := r.size.y * 0.5
	var tip := mid * 0.9 # puntas en rombo
	var k := hot
	var dim := 0.45 if disabled else 1.0
	var pts := PackedVector2Array([Vector2(tip, 0), Vector2(r.size.x - tip, 0), Vector2(r.size.x, mid),
		Vector2(r.size.x - tip, r.size.y), Vector2(tip, r.size.y), Vector2(0, mid)])
	var top: Color
	var bot: Color
	if primary:
		top = C_VIO.lerp(C_VIO_L, 0.25 + 0.25 * k)
		bot = Color("#3b2a78").lerp(C_VIO, 0.3 * k)
	else:
		top = C_NIGHT.lerp(Color("#33407a"), 0.5 * k + (0.35 if selected else 0.0))
		bot = C_PANEL.lerp(C_NIGHT, 0.4 * k)
	top.a = 0.92 * dim
	bot.a = 0.92 * dim
	draw_polygon(pts, PackedColorArray([top, top, bot, bot, bot, bot]))
	# brillo interior arriba
	var gl := PackedVector2Array([Vector2(tip, 1), Vector2(r.size.x - tip, 1), Vector2(r.size.x - tip * 1.4, mid * 0.75), Vector2(tip * 1.4, mid * 0.75)])
	draw_colored_polygon(gl, Color(1, 1, 1, (0.08 + 0.06 * k) * dim))
	# halo exterior al pasar el ratón
	if k > 0.01 and not disabled:
		for i in 3:
			var g := 2.0 + i * 2.5
			var gp := PackedVector2Array([Vector2(tip - g * 0.6, -g), Vector2(r.size.x - tip + g * 0.6, -g), Vector2(r.size.x + g, mid),
				Vector2(r.size.x - tip + g * 0.6, r.size.y + g), Vector2(tip - g * 0.6, r.size.y + g), Vector2(-g, mid), Vector2(tip - g * 0.6, -g)])
			draw_polyline(gp, Color(C_VIO_L, 0.16 * k / (i + 1)), 2.0, true)
	# marco dorado
	var gold := Color(C_GOLD, (0.55 + 0.4 * k + (0.3 if primary else 0.0)) * dim)
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, gold, 1.4 if primary else 1.1, true)
	# rombos en las puntas
	for x in [0.0, r.size.x]:
		_diamond(Vector2(x, mid), 4.5, gold)
		_diamond(Vector2(x, mid), 1.8, Color(C_PANEL, dim))
	if primary: # alas doradas a los lados
		for sx in [-1.0, 1.0]:
			var o := Vector2(0.0 if sx < 0 else r.size.x, mid)
			for j in 3:
				var a := o + Vector2(sx * (12 + j * 9), 0)
				draw_line(a + Vector2(0, -8 + j * 2), a + Vector2(sx * 10, 0), Color(C_GOLD, (0.7 - j * 0.2) * dim), 1.4, true)
				draw_line(a + Vector2(0, 8 - j * 2), a + Vector2(sx * 10, 0), Color(C_GOLD, (0.7 - j * 0.2) * dim), 1.4, true)
	if selected: # barra de acento de la sección abierta
		draw_line(Vector2(tip + 6, r.size.y - 3), Vector2(r.size.x - tip - 6, r.size.y - 3), Color(C_VIO_L, 0.9), 2.0, true)
	# texto (centrado, con sombra)
	var f := get_theme_font("font")
	var fs := get_theme_font_size("font_size")
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := Vector2((r.size.x - tw) * 0.5 + 10.0, mid + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
	var tc := Color(C_TXT, dim) if not primary else Color(1, 0.98, 0.94, dim)
	f.draw_string_outline(get_canvas_item(), base + Vector2(0, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.03, 0.02, 0.08, 0.55 * dim))
	f.draw_string(get_canvas_item(), base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc.lerp(Color.WHITE, 0.3 * k))
	# icono
	if icon_kind != "":
		var c := Vector2(tip + 26, mid)
		draw_icon(self, icon_kind, c, mid * (0.62 if primary else 0.56), Color(C_GOLD if not primary else C_TXT, dim))


func _diamond(c: Vector2, rr: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rr), c + Vector2(rr, 0), c + Vector2(0, rr), c + Vector2(-rr, 0)]), col)


## Iconos del menú con líneas y polígonos: play, marcador, persona+, grupo, engranaje, encendido, sobre, campana,
## megáfono, regalo, estrella, calendario, lápiz.
static func draw_icon(ci: CanvasItem, k: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.4, s * 0.13)
	match k:
		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.45, -s * 0.6), c + Vector2(s * 0.65, 0), c + Vector2(-s * 0.45, s * 0.6)]), col)
		"marcador":
			var p := PackedVector2Array([c + Vector2(-s * 0.5, -s * 0.7), c + Vector2(s * 0.5, -s * 0.7), c + Vector2(s * 0.5, s * 0.7),
				c + Vector2(0, s * 0.35), c + Vector2(-s * 0.5, s * 0.7)])
			ci.draw_colored_polygon(p, col)
			_star(ci, c + Vector2(0, -s * 0.18), s * 0.26, Color(0.08, 0.08, 0.16, 0.9))
		"persona_mas", "grupo":
			var off := -s * 0.18 if k == "persona_mas" else 0.0
			ci.draw_circle(c + Vector2(off, -s * 0.32), s * 0.24, col)
			ci.draw_colored_polygon(_arc_poly(c + Vector2(off, s * 0.55), s * 0.48, s * 0.55), col)
			if k == "persona_mas":
				ci.draw_line(c + Vector2(s * 0.45, -s * 0.05), c + Vector2(s * 0.85, -s * 0.05), col, w)
				ci.draw_line(c + Vector2(s * 0.65, -s * 0.25), c + Vector2(s * 0.65, s * 0.15), col, w)
			else:
				for sx in [-1.0, 1.0]:
					ci.draw_circle(c + Vector2(sx * s * 0.55, -s * 0.2), s * 0.17, Color(col, 0.8))
					ci.draw_colored_polygon(_arc_poly(c + Vector2(sx * s * 0.6, s * 0.55), s * 0.34, s * 0.4), Color(col, 0.8))
		"personaje": # busto con un rombo encima (pantalla «Personajes»)
			ci.draw_circle(c + Vector2(0, -s * 0.18), s * 0.26, col)
			ci.draw_colored_polygon(_arc_poly(c + Vector2(0, s * 0.72), s * 0.55, s * 0.58), col)
			var d := c + Vector2(0, -s * 0.72)
			ci.draw_colored_polygon(PackedVector2Array([d + Vector2(0, -s * 0.16), d + Vector2(s * 0.16, 0), d + Vector2(0, s * 0.16), d + Vector2(-s * 0.16, 0)]), col)
		"engranaje":
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c + d * s * 0.45, c + d * s * 0.72, col, s * 0.24)
			ci.draw_circle(c, s * 0.5, col)
			ci.draw_circle(c, s * 0.2, Color(0.08, 0.08, 0.16, 0.95))
		"encendido":
			ci.draw_arc(c, s * 0.55, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 24, col, w, true)
			ci.draw_line(c + Vector2(0, -s * 0.75), c + Vector2(0, -s * 0.1), col, w)
		"sobre":
			var r := Rect2(c - Vector2(s * 0.75, s * 0.5), Vector2(s * 1.5, s))
			ci.draw_rect(r, col, false, w)
			ci.draw_polyline(PackedVector2Array([r.position, c + Vector2(0, s * 0.1), r.position + Vector2(r.size.x, 0)]), col, w, true)
		"campana":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.55, s * 0.4), c + Vector2(-s * 0.4, -s * 0.2), c + Vector2(-s * 0.2, -s * 0.55),
				c + Vector2(s * 0.2, -s * 0.55), c + Vector2(s * 0.4, -s * 0.2), c + Vector2(s * 0.55, s * 0.4)]), col)
			ci.draw_circle(c + Vector2(0, s * 0.58), s * 0.15, col)
		"megafono":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.7, -s * 0.2), c + Vector2(s * 0.5, -s * 0.65), c + Vector2(s * 0.5, s * 0.65),
				c + Vector2(-s * 0.7, s * 0.2)]), col)
			ci.draw_line(c + Vector2(-s * 0.45, s * 0.2), c + Vector2(-s * 0.3, s * 0.65), col, w)
		"regalo":
			var r := Rect2(c - Vector2(s * 0.6, s * 0.25), Vector2(s * 1.2, s * 0.85))
			ci.draw_rect(r, col)
			ci.draw_rect(Rect2(c - Vector2(s * 0.7, s * 0.45), Vector2(s * 1.4, s * 0.25)), col)
			ci.draw_line(c + Vector2(0, -s * 0.45), c + Vector2(0, s * 0.6), Color(0.08, 0.08, 0.16, 0.9), w)
			ci.draw_arc(c + Vector2(-s * 0.2, -s * 0.6), s * 0.18, 0, TAU, 12, col, w)
			ci.draw_arc(c + Vector2(s * 0.2, -s * 0.6), s * 0.18, 0, TAU, 12, col, w)
		"estrella":
			_star(ci, c, s * 0.75, col)
		"calendario":
			var r := Rect2(c - Vector2(s * 0.65, s * 0.5), Vector2(s * 1.3, s * 1.1))
			ci.draw_rect(r, col, false, w)
			ci.draw_line(r.position + Vector2(0, s * 0.3), r.position + Vector2(r.size.x, s * 0.3), col, w)
			for i in 6:
				ci.draw_rect(Rect2(r.position + Vector2(s * 0.2 + (i % 3) * s * 0.35, s * 0.48 + (i / 3) * s * 0.3), Vector2(s * 0.18, s * 0.14)), col)
		"ayuda":
			ci.draw_arc(c + Vector2(0, -s * 0.25), s * 0.32, PI * 1.05, PI * 2.4, 16, col, w, true)
			ci.draw_line(c + Vector2(s * 0.08, s * 0.02), c + Vector2(0, s * 0.3), col, w, true)
			ci.draw_circle(c + Vector2(0, s * 0.6), w * 0.75, col)
		"lapiz":
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.5), c + Vector2(s * 0.45, -s * 0.45), col, w * 1.6)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.62, s * 0.62), c + Vector2(-s * 0.58, s * 0.32), c + Vector2(-s * 0.32, s * 0.58)]), col)


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + TAU * i / 8.0
		p.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.32))
	ci.draw_colored_polygon(p, col)


static func _arc_poly(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		p.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return p
