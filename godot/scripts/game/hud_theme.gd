## Estilo del HUD nuevo: paleta «crónica» (cuero y umbra, pergamino, oro viejo y luz de luna para la magia; los nombres
## VIO* se conservan por historia), letra con serifa, ayudas de dibujo (rombos, estrellas, filetes con remate, anillos
## con brillo, marcos con filigrana) e iconos. Los usan radial_menu.gd y hud_skin.gd.
class_name HudTheme

const St := preload("res://scripts/game/hud_style.gd")

const VIO := Color("#9cc8e2") # luz de luna (acento mágico: lo elegido, el brillo)
const VIO_L := Color("#e6dcc4") # pergamino claro (iconos, texto suave)
const VIO_D := Color("#3e2e1d") # cuero hondo (fondos)
const BG := Color(0.086, 0.064, 0.042, 0.8) # panel translúcido oscuro
const GOLD := Color("#e8c477")
const GOLD_OLD := Color("#a8854c") # bronce (filetes de barras y aros)
const TXT := Color("#f0e6cf") # pergamino
const RED := Color("#d8414d")
const BLUE := Color("#3f86e0")
const INK := Color(0.055, 0.04, 0.025, 0.92) # cuero casi negro (fondos de casillas)


static func font() -> Font:
	return St.font(true)


## Texto con sombra suave (alineado: 0 izquierda, 1 centro, 2 derecha respecto a x).
static func text(c: CanvasItem, s: String, p: Vector2, size: int, col: Color = TXT, align: int = 0, w: float = -1.0) -> void:
	var f := font()
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := p.x - (tw * 0.5 if align == 1 else (tw if align == 2 else 0.0))
	c.draw_string(f, Vector2(x + 1, p.y + 1.5), s, HORIZONTAL_ALIGNMENT_LEFT, w, size, Color(0, 0, 0, 0.75))
	c.draw_string(f, Vector2(x, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, w, size, col)


static func text_w(s: String, size: int) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Rombo pequeño (adorno).
static func diamond(c: CanvasItem, p: Vector2, r: float, col: Color, fill: bool = true) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	if fill:
		c.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		c.draw_polyline(pts, col, 1.4, true)


## Arco con brillo: varias pasadas anchas y tenues debajo de la línea fina.
static func glow_arc(c: CanvasItem, p: Vector2, r: float, a0: float, a1: float, col: Color, w: float = 1.6, glow: float = 1.0) -> void:
	var n := maxi(8, int(absf(a1 - a0) * r / 5.0))
	for i in 3:
		c.draw_arc(p, r, a0, a1, n, Color(col, 0.07 * glow), w + (3 - i) * 3.0, true)
	c.draw_arc(p, r, a0, a1, n, col, w, true)


## Halo suave alrededor de un aro entero: bandas anchas cada vez más tenues (el brillo del menú radial).
static func halo(c: CanvasItem, p: Vector2, r: float, col: Color, spread: float = 30.0, glow: float = 1.0) -> void:
	var n := maxi(24, int(r * 0.6))
	for i in 6:
		var k := float(i) / 6.0
		c.draw_arc(p, r + spread * k * 0.45, 0, TAU, n, Color(col, 0.05 * glow * (1.0 - k)), spread * (1.0 - k * 0.8), true)


## Cuadro redondeado relleno con borde fino (para casillas y paneles pequeños).
static func card(c: CanvasItem, r: Rect2, bg: Color, border: Color, radius: float = 8.0, bw: float = 1.2, glow: Color = Color(0, 0, 0, 0)) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(int(ceil(bw)))
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	if glow.a > 0.0:
		sb.shadow_color = glow
		sb.shadow_size = 9
	c.draw_style_box(sb, r)


## Contorno de barra con las puntas en cuña poco marcada.
static func _wedge(r: Rect2, k: float = 0.36) -> PackedVector2Array:
	var e := minf(r.size.y * k, r.size.x * 0.5)
	var m := r.position.y + r.size.y * 0.5
	return PackedVector2Array([Vector2(r.position.x + e, r.position.y), Vector2(r.end.x - e, r.position.y), Vector2(r.end.x, m),
		Vector2(r.end.x - e, r.end.y), Vector2(r.position.x + e, r.end.y), Vector2(r.position.x, m)])


## Barra engastada (HP, maná, EXP, jefe, alarma): canal oscuro, relleno con volumen (claro arriba, hondo abajo),
## filete de bronce con sombra y un remache dorado en cada punta.
static func bar(c: CanvasItem, r: Rect2, f: float, col: Color) -> void:
	var o := _wedge(r)
	c.draw_colored_polygon(o, Color(0.03, 0.022, 0.014, 0.86))
	f = clampf(f, 0.0, 1.0)
	if f > 0.002:
		var ins := minf(2.0, r.size.y * 0.18)
		var ir := r.grow(-ins)
		var fr := Rect2(ir.position, Vector2(maxf(ir.size.y, ir.size.x * f), ir.size.y))
		var lt := col.lightened(0.28)
		var dk := col.darkened(0.38)
		c.draw_polygon(_wedge(fr), PackedColorArray([lt, lt, col, dk, dk, col]))
		if fr.size.y > 6.0: # brillo fino arriba
			c.draw_line(Vector2(fr.position.x + fr.size.y * 0.4, fr.position.y + 1.5), Vector2(fr.end.x - fr.size.y * 0.4, fr.position.y + 1.5), Color(1, 1, 1, 0.28), 1.0, true)
		if f < 0.995: # filo claro donde acaba el relleno
			c.draw_line(Vector2(fr.end.x - fr.size.y * 0.36, fr.position.y + 1), Vector2(fr.end.x - fr.size.y * 0.36, fr.end.y - 1), Color(col.lightened(0.6), 0.9), 1.2, true)
	o.append(o[0])
	c.draw_polyline(o, Color(0, 0, 0, 0.5), 3.0, true)
	c.draw_polyline(o, Color(GOLD_OLD, 0.95), 1.3, true)
	if r.size.y >= 7.0:
		var m := r.position.y + r.size.y * 0.5
		var sr := clampf(r.size.y * 0.3, 2.5, 5.0)
		for x in [r.position.x, r.end.x]:
			diamond(c, Vector2(x, m), sr + 1.2, Color(0.03, 0.022, 0.014, 0.9))
			diamond(c, Vector2(x, m), sr, GOLD)


## Gema redonda engastada (vida, maná): aro de bronce, piedra con luz arriba a la izquierda.
static func gem(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	c.draw_circle(p, r + 2.2, Color(0.03, 0.022, 0.014, 0.9))
	c.draw_circle(p, r, col.darkened(0.35))
	c.draw_circle(p + Vector2(0, r * 0.12), r * 0.78, col)
	c.draw_circle(p - Vector2(r, r) * 0.3, r * 0.3, Color(1, 1, 1, 0.55))
	c.draw_arc(p, r + 0.8, 0, TAU, 24, GOLD_OLD, 1.6, true)


## Medallón redondo con número (nivel, teclas): fondo de cuero, aro de oro y número con serifa.
static func roundel(c: CanvasItem, p: Vector2, r: float, txt: String, size: int, on: bool = true, a: float = 1.0) -> void:
	c.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55 * a))
	c.draw_circle(p, r, Color(0.13, 0.095, 0.06, 0.95 * a))
	c.draw_arc(p, r, 0, TAU, maxi(16, int(r * 2.0)), Color(GOLD if on else GOLD_OLD, a), 1.4, true)
	if r >= 12.0:
		c.draw_arc(p, r - 3.0, 0, TAU, maxi(16, int(r * 2.0)), Color(GOLD, 0.3 * a), 1.0, true)
	text(c, txt, p + Vector2(0, size * 0.36), size, Color(TXT if not on else Color("#fff0c8"), a), 1)


## Engaste para casillas (armas, runas de la barra de habilidades): hueco oscuro, filete de bronce (dorado y con luz
## de vela si está elegido) y cuatro remaches en las esquinas.
static func socket(c: CanvasItem, r: Rect2, on: bool, a: float = 1.0, tint: Color = Color(0, 0, 0, 0)) -> void:
	if on:
		card(c, r, Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 0.0, Color(GOLD, 0.35 * a))
	card(c, r, Color(0.045, 0.033, 0.021, 0.9 * a), Color(0, 0, 0, 0.6 * a), 5, 2.0)
	if tint.a > 0.0: # brillo del elemento dentro de la runa
		card(c, r.grow(-3), Color(tint, tint.a * a), Color(0, 0, 0, 0), 4, 0.0)
	card(c, r.grow(-1.5), Color(0, 0, 0, 0), Color(GOLD if on else GOLD_OLD, (1.0 if on else 0.8) * a), 4, 2.0 if on else 1.3)
	card(c, r.grow(-5), Color(0, 0, 0, 0), Color(GOLD, (0.35 if on else 0.15) * a), 3, 1.0)
	for q in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		diamond(c, q + (r.get_center() - q).normalized() * 2.5, 2.6, Color(GOLD if on else GOLD_OLD, a))


## Rótulo con la letra de títulos (mayúsculas romanas, algo espaciadas).
static func title(c: CanvasItem, s: String, p: Vector2, size: int, col: Color = GOLD, align: int = 0) -> void:
	var f := St.title_font()
	var u := s.to_upper()
	var tw := f.get_string_size(u, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := p.x - (tw * 0.5 if align == 1 else (tw if align == 2 else 0.0))
	c.draw_string_outline(f, Vector2(x, p.y + 1), u, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.05, 0.035, 0.02, 0.85 * col.a))
	c.draw_string(f, Vector2(x, p.y), u, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


static func title_w(s: String, size: int) -> float:
	return St.title_font().get_string_size(s.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# ---------------- iconos (coordenadas unitarias, r = radio en píxeles) ----------------
static func _pl(c: CanvasItem, pts: Array, p: Vector2, r: float, col: Color, w: float, close: bool = true, fill: float = 0.0) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(p + q * r)
	if fill > 0.0 and a.size() >= 3 and Geometry2D.triangulate_polygon(a).size() > 0:
		c.draw_colored_polygon(a, Color(col, fill))
	if close:
		a.append(a[0])
	c.draw_polyline(a, col, w, true)


## Iconos del anillo radial: bag, equipo, hab, mision, ajustes, mapa, fab, pj. Se dibujan con la familia SVG
## «m_*» de hud_style.gd (la misma de las pestañas del inventario); los trazos de abajo quedan de reserva.
static func icon(c: CanvasItem, id: String, p: Vector2, r: float, col: Color, w: float = 2.2) -> void:
	if St.ICO.has("m_" + id):
		var tx: Texture2D = St.ico("m_" + id, Color(col, 1.0), int(clampf(r * 5.0, 32.0, 192.0)))
		if tx != null:
			c.draw_texture_rect(tx, Rect2(p - Vector2(r, r) * 1.2, Vector2(r, r) * 2.4), false, Color(1, 1, 1, col.a))
			return
	match id:
		"bag":
			_pl(c, [Vector2(-0.62, -0.1), Vector2(-0.5, 0.8), Vector2(0.5, 0.8), Vector2(0.62, -0.1), Vector2(0.4, -0.55), Vector2(-0.4, -0.55)], p, r, col, w, true, 0.22)
			c.draw_arc(p + Vector2(0, -0.58) * r, 0.3 * r, PI, TAU, 12, col, w, true)
			_pl(c, [Vector2(-0.34, 0.2), Vector2(0.34, 0.2), Vector2(0.34, 0.6), Vector2(-0.34, 0.6)], p, r, col, w * 0.8)
			c.draw_line(p + Vector2(-0.5, -0.1) * r, p + Vector2(0.5, -0.1) * r, col, w * 0.8, true)
		"equipo":
			_pl(c, [Vector2(-0.3, -0.75), Vector2(-0.85, -0.5), Vector2(-0.7, -0.05), Vector2(-0.42, -0.15), Vector2(-0.42, 0.78), Vector2(0.42, 0.78), Vector2(0.42, -0.15), Vector2(0.7, -0.05), Vector2(0.85, -0.5), Vector2(0.3, -0.75), Vector2(0.14, -0.5), Vector2(0, -0.42), Vector2(-0.14, -0.5)], p, r, col, w, true, 0.2)
			c.draw_line(p + Vector2(0, -0.42) * r, p + Vector2(0, 0.78) * r, col, w * 0.7, true)
		"hab": # espadas cruzadas
			for s in [-1.0, 1.0]:
				c.draw_line(p + Vector2(-0.7 * s, -0.78) * r, p + Vector2(0.55 * s, 0.6) * r, col, w * 1.3, true)
				c.draw_line(p + Vector2(0.18 * s, 0.22) * r, p + Vector2(0.62 * s, -0.2) * r, col, w, true) # guarda
				c.draw_line(p + Vector2(0.55 * s, 0.6) * r, p + Vector2(0.78 * s, 0.82) * r, col, w * 1.6, true) # empuñadura
		"mision": # libro abierto
			_pl(c, [Vector2(0, -0.45), Vector2(-0.85, -0.62), Vector2(-0.85, 0.5), Vector2(0, 0.7)], p, r, col, w, true, 0.2)
			_pl(c, [Vector2(0, -0.45), Vector2(0.85, -0.62), Vector2(0.85, 0.5), Vector2(0, 0.7)], p, r, col, w, true, 0.2)
			for k in 2:
				c.draw_line(p + Vector2(-0.6, -0.25 + k * 0.28) * r, p + Vector2(-0.2, -0.17 + k * 0.28) * r, col, w * 0.7, true)
				c.draw_line(p + Vector2(0.2, -0.17 + k * 0.28) * r, p + Vector2(0.6, -0.25 + k * 0.28) * r, col, w * 0.7, true)
		"ajustes": # engranaje
			var pts: Array = []
			for i in 16:
				var a := i * TAU / 16.0
				var rr := 0.86 if (i / 2) % 2 == 0 else 0.64
				pts.append(Vector2(cos(a), sin(a)) * rr)
			_pl(c, pts, p, r, col, w, true, 0.2)
			c.draw_arc(p, 0.28 * r, 0, TAU, 16, col, w, true)
		"mapa": # chincheta
			c.draw_arc(p + Vector2(0, -0.2) * r, 0.5 * r, PI * 0.82, PI * 2.18, 18, col, w, true)
			c.draw_line(p + Vector2(-0.4, 0.05) * r, p + Vector2(0, 0.82) * r, col, w, true)
			c.draw_line(p + Vector2(0.4, 0.05) * r, p + Vector2(0, 0.82) * r, col, w, true)
			c.draw_arc(p + Vector2(0, -0.2) * r, 0.17 * r, 0, TAU, 10, col, w, true)
			c.draw_line(p + Vector2(-0.8, 0.5) * r, p + Vector2(-0.45, 0.35) * r, col, w * 0.8, true)
			c.draw_line(p + Vector2(0.8, 0.5) * r, p + Vector2(0.45, 0.35) * r, col, w * 0.8, true)
		"fab": # yunque
			_pl(c, [Vector2(-0.9, -0.5), Vector2(0.9, -0.5), Vector2(0.55, -0.15), Vector2(0.3, -0.05), Vector2(0.3, 0.3), Vector2(0.62, 0.78), Vector2(-0.62, 0.78), Vector2(-0.3, 0.3), Vector2(-0.3, -0.05), Vector2(-0.55, -0.15), Vector2(-0.9, -0.5)], p, r, col, w, true, 0.22)
		"pj": # dos personas
			c.draw_arc(p + Vector2(-0.3, -0.45) * r, 0.26 * r, 0, TAU, 12, col, w, true)
			c.draw_arc(p + Vector2(0.4, -0.35) * r, 0.22 * r, 0, TAU, 12, col, w, true)
			c.draw_arc(p + Vector2(-0.3, 0.75) * r, 0.62 * r, PI * 1.08, PI * 1.92, 14, col, w, true)
			c.draw_arc(p + Vector2(0.42, 0.7) * r, 0.5 * r, PI * 1.12, PI * 1.88, 12, col, w, true)


## Iconos de los 8 elementos (casillas de la barra de habilidades): fuego, rayo, hielo, veneno, oscuridad, viento, tierra, luz.
static func elem(c: CanvasItem, k: String, p: Vector2, r: float, col: Color) -> void:
	var lt := col.lightened(0.5)
	match k:
		"fuego":
			_pl(c, [Vector2(0, -0.9), Vector2(0.4, -0.35), Vector2(0.7, 0.1), Vector2(0.55, 0.7), Vector2(0, 0.9), Vector2(-0.55, 0.7), Vector2(-0.7, 0.05), Vector2(-0.3, -0.25), Vector2(-0.2, -0.6)], p, r, lt, 1.6, true, 0.85)
			_pl(c, [Vector2(0.05, 0.1), Vector2(0.3, 0.5), Vector2(0, 0.8), Vector2(-0.3, 0.5)], p, r, Color.WHITE, 1.0, true, 0.9)
		"rayo":
			_pl(c, [Vector2(0.25, -0.95), Vector2(-0.45, 0.1), Vector2(-0.02, 0.1), Vector2(-0.25, 0.95), Vector2(0.5, -0.15), Vector2(0.06, -0.15)], p, r, lt, 1.5, true, 0.9)
		"hielo":
			for i in 3:
				var a := i * PI / 3.0
				c.draw_line(p - Vector2(cos(a), sin(a)) * r * 0.9, p + Vector2(cos(a), sin(a)) * r * 0.9, lt, 2.0, true)
			_pl(c, [Vector2(0, -0.5), Vector2(0.43, 0), Vector2(0, 0.5), Vector2(-0.43, 0)], p, r, Color.WHITE, 1.4, true, 0.5)
		"veneno":
			_pl(c, [Vector2(0, -0.95), Vector2(0.55, -0.1), Vector2(0.6, 0.35), Vector2(0.3, 0.8), Vector2(-0.3, 0.8), Vector2(-0.6, 0.35), Vector2(-0.55, -0.1)], p, r, lt, 1.6, true, 0.85)
			c.draw_arc(p + Vector2(-0.18, 0.3) * r, 0.2 * r, PI * 0.9, PI * 1.6, 6, Color(1, 1, 1, 0.8), 1.6, true)
		"oscuridad":
			c.draw_arc(p, 0.72 * r, PI * 0.28, PI * 1.72, 22, lt, 0.5 * r, true)
			c.draw_circle(p + Vector2(0.55, -0.35) * r, 0.1 * r, Color(1, 1, 1, 0.9))
		"viento":
			for i in 3:
				c.draw_arc(p + Vector2(0.1, (i - 1) * 0.5) * r, (0.5 - absf(i - 1) * 0.12) * r, PI * 1.1, PI * 2.3, 10, lt, 2.0, true)
				c.draw_line(p + Vector2(-0.8, (i - 1) * 0.5) * r, p + Vector2(0.1, (i - 1) * 0.5 - 0.5 + absf(i - 1) * 0.12) * r, Color(lt, 0.7), 1.6, true)
		"tierra":
			_pl(c, [Vector2(-0.9, 0.7), Vector2(-0.25, -0.5), Vector2(0.05, -0.05), Vector2(0.4, -0.75), Vector2(0.95, 0.7)], p, r, lt, 1.6, true, 0.8)
		"luz":
			c.draw_circle(p, 0.38 * r, Color(1, 1, 1, 0.95))
			for i in 8:
				var a := i * TAU / 8.0
				c.draw_line(p + Vector2(cos(a), sin(a)) * r * 0.58, p + Vector2(cos(a), sin(a)) * r * (0.95 if i % 2 == 0 else 0.78), lt, 2.0, true)
		_:
			c.draw_circle(p, r * 0.5, lt)
