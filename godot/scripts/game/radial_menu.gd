## Menú radial del HUD nuevo (Tab): rueda tallada con 8 segmentos de cuero; el activo se enciende en oro. Abre los paneles que ya existen
## (ui_inv.gd, misión, mapa, ajustes) y no los sustituye: las teclas I, K, L y P siguen abriendo las suyas.
## Ratón: pasar y clic eligen; Esc o Tab cierran. Aparece con escala y fundido de 0,15 s; el brillo del segmento sube suave.
extends Control

const T := preload("res://scripts/game/hud_theme.gd")
const St := preload("res://scripts/game/hud_style.gd")

signal chosen(id: String)
signal closed

## En el sentido del reloj desde arriba: [id, texto, icono]
const SEGS := [["inv", "Inventario", "bag"], ["equipo", "Equipo", "equipo"], ["hab", "Habilidades", "hab"], ["mision", "Misiones", "mision"],
	["ajustes", "Ajustes", "ajustes"], ["mapa", "Mapa", "mapa"], ["fab", "Fabricación", "fab"], ["pj", "Personaje", "pj"]]
const DUR := 0.15

var is_open := false
var hover := -1
var t := 0.0 # 0 cerrado … 1 abierto
var hf := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0] # brillo suavizado de cada segmento
var player_name := ""
var focus := Vector3.INF # posición del héroe: el anillo se centra en él (ui_root la pasa cada fotograma)
var pin := -2 # solo capturas y pruebas: fuerza el segmento activo (-2 = usar el ratón)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	name = "radial"


func open() -> void:
	is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	hover = -1


func close() -> void:
	if not is_open:
		return
	is_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


## Segmento bajo un punto relativo al centro (-1 si cae fuera del anillo). Puro: lo usan las pruebas.
static func index_at(rel: Vector2, r_in: float, r_out: float) -> int:
	var d := rel.length()
	if d < r_in * 0.7 or d > r_out * 1.12:
		return -1
	var a := fposmod(atan2(rel.y, rel.x) + PI / 2.0 + PI / 8.0, TAU)
	return int(a / (PI / 4.0)) % 8


func _g() -> Dictionary: # geometría según el tamaño de la pantalla (escala con la resolución)
	var rr := clampf(size.y * 0.28, 130.0, 440.0)
	var c := size * 0.5 + Vector2(0, size.y * 0.01)
	if size.y > 0.0 and focus != Vector3.INF and is_inside_tree(): # el héroe queda en el centro del anillo
		var vp := get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			var wp := focus + Vector3(0, 1.05, 0) # el pecho, no los pies
			if not cam.is_position_behind(wp):
				c = cam.unproject_position(wp) # el héroe (algo a la derecha por la cámara) queda en el centro
	# aunque el héroe quede abajo, el anillo entero cabe en pantalla
	c.x = clampf(c.x, rr + 20.0, maxf(rr + 20.0, size.x - rr - 20.0))
	c.y = clampf(c.y, rr + 34.0, maxf(rr + 34.0, size.y - rr - 26.0))
	return {"c": c, "ro": rr, "ri": rr * 0.55}


func _process(dt: float) -> void:
	var goal := 1.0 if is_open else 0.0
	t = move_toward(t, goal, dt / DUR)
	if t <= 0.0 and not is_open:
		visible = false
		return
	var g := _g()
	hover = (index_at(get_local_mouse_position() - g.c, g.ri, g.ro) if pin == -2 else pin) if is_open else -1
	for i in 8:
		hf[i] = lerpf(hf[i], 1.0 if i == hover else 0.0, minf(1.0, dt * 14.0))
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT and hover >= 0:
			var id := String(SEGS[hover][0])
			close()
			chosen.emit(id)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			close()
		accept_event()


## Polígono de un sector anular (de a0 a a1, radios ri…ro).
static func sector(c: Vector2, ri: float, ro: float, a0: float, a1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 14
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		pts.append(c + Vector2(cos(a), sin(a)) * ro)
	for i in n + 1:
		var a := lerpf(a1, a0, float(i) / n)
		pts.append(c + Vector2(cos(a), sin(a)) * ri)
	return pts


func _draw() -> void:
	if t <= 0.0:
		return
	var e := ease(t, -2.0) # entrada rápida y suave
	var g := _g()
	var c: Vector2 = g.c
	var ro: float = g.ro * lerpf(0.88, 1.0, e)
	var ri: float = g.ri * lerpf(0.88, 1.0, e)
	var k: float = ro / 400.0 # tamaño de fuente e iconos según el anillo
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.032, 0.018, 0.55 * e)) # el mundo, atenuado hacia el cuero
	for i in 5: # viñeta: más oscuro hacia los bordes
		draw_circle(c, ro * (2.4 - i * 0.28), Color(0.1, 0.072, 0.04, 0.05 * e))
	# rueda tallada: banda exterior de cuero con marcas, filetes de bronce y oro, estrellas en los cardinales
	var rb := ro + 22 * k
	T.halo(self, c, rb, T.VIO, 40 * k, 0.6 * e) # luz de luna, apenas: lo mágico
	draw_arc(c, ro + 11 * k, 0, TAU, 128, Color(0.09, 0.066, 0.04, 0.88 * e), 22 * k, true)
	for r2 in [ro + 1.0, rb]:
		draw_arc(c, r2, 0, TAU, 128, Color(0, 0, 0, 0.55 * e), 3.2, true)
		draw_arc(c, r2, 0, TAU, 128, Color(T.GOLD_OLD, e), 1.8, true)
	draw_arc(c, ro + 11 * k, 0, TAU, 128, Color(T.GOLD, 0.16 * e), 1.0, true)
	for i in 64:
		if i % 8 == 4:
			continue
		var a := i * TAU / 64.0 - PI / 2.0
		var d := Vector2(cos(a), sin(a))
		var l := (9.0 if i % 2 == 0 else 4.5) * k
		draw_line(c + d * (ro + 11 * k - l * 0.5), c + d * (ro + 11 * k + l * 0.5), Color(T.GOLD, (0.55 if i % 2 == 0 else 0.3) * e), 1.0, true)
	for i in 8: # estrella en el borde entre segmentos
		var a := -PI / 2.0 + PI / 8.0 + i * PI / 4.0
		var q := c + Vector2(cos(a), sin(a)) * (ro + 11 * k)
		St.star(self, q, 9.0 * k + 2.0, Color(0.05, 0.035, 0.02, 0.9 * e))
		St.star(self, q, 7.5 * k + 1.5, Color(T.GOLD, e))
	# disco interior: casi transparente, deja ver al personaje del centro
	draw_circle(c, ri, Color(0.06, 0.044, 0.026, 0.18 * e))
	T.halo(self, c, ri, T.VIO, 18 * k, 0.5 * e)
	draw_arc(c, ri, 0, TAU, 96, Color(0, 0, 0, 0.5 * e), 3.2, true)
	draw_arc(c, ri, 0, TAU, 96, Color(T.GOLD, 0.95 * e), 1.8, true)
	draw_arc(c, ri - 5 * k, 0, TAU, 96, Color(T.GOLD_OLD, 0.5 * e), 1.0, true)
	# segmentos
	var gap := 0.012
	for i in 8:
		var am := -PI / 2.0 + i * PI / 4.0
		var a0 := am - PI / 8.0 + gap
		var a1 := am + PI / 8.0 - gap
		var h: float = hf[i]
		var poly := sector(c, ri + 3, ro, a0, a1)
		if h > 0.02: # luz de vela que se escapa del segmento activo
			for j in 4:
				draw_colored_polygon(sector(c, ri + 3 - (4 - j) * 2, ro + (4 - j) * 6, a0, a1), Color(T.GOLD, 0.05 * h * e))
		var base := Color(0.12, 0.088, 0.056, 0.8 * e)
		var hot := Color(0.33, 0.236, 0.118, 0.96 * e) # cuero encendido: el icono y el filete dorado destacan encima
		draw_colored_polygon(poly, base.lerp(hot, h))
		if h > 0.02: # más claro hacia fuera
			draw_colored_polygon(sector(c, lerpf(ri, ro, 0.55), ro, a0, a1), Color(T.GOLD, 0.12 * h * e))
		var edge := poly.duplicate()
		edge.append(poly[0])
		draw_polyline(edge, Color(0, 0, 0, 0.5 * e), 2.6, true)
		draw_polyline(edge, Color(T.GOLD_OLD, (0.75 + 0.25 * h) * e), 1.2, true)
		if h > 0.02:
			draw_polyline(edge, Color(T.GOLD, 0.95 * h * e), 2.2, true) # filete dorado del elegido
		# icono y texto
		var rm := (ri + ro) * 0.5
		var dir := Vector2(cos(am), sin(am))
		var ic := c + dir * rm - Vector2(0, 12 * k)
		var col := Color(T.VIO_L, 0.9 * e).lerp(Color(T.GOLD, e), h)
		T.icon(self, SEGS[i][2], ic, 26 * k * (1.0 + 0.08 * h), col, 2.4 * maxf(0.8, k))
		T.title(self, String(SEGS[i][1]), c + dir * rm + Vector2(0, 38 * k), int(15 * maxf(0.8, k)), Color(T.TXT, e).lerp(Color(T.GOLD, e), h), 1)
		if h > 0.4: # estrella en el borde interior del segmento activo
			St.star(self, c + dir * (ri + 3), 7 * k * h, Color(T.GOLD, h * e))
	# ayuda abajo a la derecha
	var hp := Vector2(size.x - 40, size.y - 36)
	_key_hint(hp, "Esc", "Cerrar", e)
	_key_hint(hp - Vector2(130, 0), "", "Seleccionar", e, true)


func _key_hint(p: Vector2, key: String, label: String, e: float, mouse: bool = false) -> void:
	var tw := T.text_w(label, 16)
	var x := p.x - tw
	T.text(self, label, Vector2(x, p.y), 16, Color(T.TXT, e))
	if mouse: # icono de ratón
		var r := Rect2(x - 28, p.y - 18, 17, 24)
		T.card(self, r, Color(0.104, 0.075, 0.042, 0.7 * e), Color(T.GOLD_OLD, e), 8, 1.2)
		draw_line(r.position + Vector2(8.5, 0), r.position + Vector2(8.5, 9), Color(T.VIO_L, e), 1.0)
		draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(7, 8)), Color(T.GOLD, 0.9 * e))
	else:
		var kw := T.text_w(key, 14) + 14
		var r := Rect2(x - kw - 10, p.y - 18, kw, 24)
		T.card(self, r, Color(0.104, 0.075, 0.042, 0.7 * e), Color(T.GOLD_OLD, e), 5, 1.2)
		T.text(self, key, Vector2(r.position.x + kw * 0.5, p.y - 1), 14, Color(T.TXT, e), 1)
