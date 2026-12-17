## Piezas del HUD nuevo, dibujadas con _draw sobre el HUD de siempre (hud.gd las enciende con set_style("nuevo")):
## minimapa redondo con brújula y puntos de interés, barras de vida/maná/EXP, casillas de armas 1-3, barra de habilidades,
## brújula superior, nombre del lugar, tarjeta de misión y el mapa grande (panel «Mapa» del menú radial).
## Todo se dibuja en un lienzo virtual de 1080 de alto y se escala con la resolución. Solo lee el mundo: no cambia nada.
extends Control

const T := preload("res://scripts/game/hud_theme.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

var cell := 4.0 # metros por casilla del mapa
var N := 160 # casillas por lado: 640 m / 4 m (en el valle, 1600 m / 4 m: ver _init)
const MM_R := 112.0 # radio del minimapa (px virtuales; 30 % más grande que antes)
const MM_VIEW := 230.0 # metros que abarca el diámetro del minimapa
const BAR_S := 1.4 # barras de vida/maná/EXP: 40 % más grandes, con números legibles
const CP := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
const SHADER := "shader_type canvas_item;
uniform vec2 ctr = vec2(0.5);
uniform float zoom = 0.36;
void fragment(){
	vec2 d = UV - vec2(0.5);
	float a = smoothstep(0.5, 0.488, length(d));
	vec2 u = ctr + d * zoom;
	vec4 c = texture(TEXTURE, u);
	float inside = step(0.0, u.x) * step(u.x, 1.0) * step(0.0, u.y) * step(u.y, 1.0);
	COLOR = vec4(c.rgb * (1.04 - 0.1 * length(d)), a * mix(0.0, 1.0, inside) * 0.96);
}"

var w = null
var k := 1.0
var vs := Vector2(1920, 1080) # tamaño virtual
var img: Image
var tex: ImageTexture
var known := PackedByteArray() # 1 = casilla ya calculada
var _ptr := 0
var _left := N * N # casillas aún sin calcular
var _near_ij := Vector2i(-1, -1) # última casilla del jugador cuyo entorno ya estaba completo
var _dirty := false
var mm: TextureRect # minimapa (con máscara circular)
var ov: Control # capa sobre el minimapa
var mm_mat: ShaderMaterial
var big := false # mapa grande abierto
var cdp := 0.0 # enfriamiento del poderoso (0-1)
var charge := -1.0 # carga del elemento elegido (0-1), -1 si no carga
var hot_alpha := 1.0
var _qt_cache := ["", null]
var _tcache := {}


func _init() -> void:
	name = "hud_skin"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Terrain.valley:
		N = 400 # 4 m por casilla también en el valle (con 160 eran 10 m y el minimapa se veía borroso)
		_left = N * N
	cell=Terrain.map_side()/float(N)
	img = Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.104, 0.184, 0.155, 0.0))
	known.resize(N * N)
	tex = ImageTexture.create_from_image(img)
	mm = TextureRect.new()
	mm.texture = tex
	mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm.stretch_mode = TextureRect.STRETCH_SCALE
	mm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var sh := Shader.new()
	sh.code = SHADER
	mm_mat = ShaderMaterial.new()
	mm_mat.shader = sh
	mm.material = mm_mat
	add_child(mm)
	ov = Control.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.draw.connect(func(): _mm_over(ov))
	add_child(ov)


# ---------------- mapa (casillas calculadas poco a poco) ----------------
## Color de una casilla del mundo: agua, bioma y altura, con un matiz suave.
static func cell_color(x: float, z: float) -> Color:
	if Terrain.valley and (absf(x)>Terrain.half_x() or absf(z)>Terrain.half_z()):
		return Color("#1c1729")
	var h := Terrain.height(x, z)
	var c: Color
	if h < (0.0 if Terrain.valley else 0.5):
		c = Color(0.16, 0.3, 0.58)
	else:
		match Terrain.biome(x, z):
			"desierto":
				c = Color(0.74, 0.62, 0.36)
			"tundra":
				c = Color(0.74, 0.82, 0.9)
			_:
				c = Color(0.2, 0.42, 0.25)
		var rock := Color("#86765e") if Terrain.valley else Color(0.5, 0.48, 0.56) # el valle no tiene nieve: riscos de arenisca
		var top := Color("#c8b07e") if Terrain.valley else Color(0.78, 0.8, 0.94)
		if h > 18.0:
			c = c.lerp(rock, clampf((h - 18.0) / 12.0, 0.0, 0.85))
		if h > 40.0:
			c = c.lerp(top, clampf((h - 40.0) / 20.0, 0.0, 1.0))
		c = Color(c.r, c.g, c.b) * (0.78 + clampf(h / 50.0, 0.0, 0.3))
		c.a = 1.0
	if Terrain.valley:
		var trail:=Terrain.Valley.raw(x,z,1)
		c=c.lerp(Color("#a79569"),trail*.56)
	return c.lerp(Color(0.2, 0.1, 0.42), 0.08)


func _fill(px: float, pz: float, budget: int) -> void:
	if _left <= 0:
		return # mapa completo: nada que barrer (antes se recorrían ~200 000 casillas por fotograma)
	var i0 := int((px + (Terrain.map_side()*.5)) / cell)
	var j0 := int((pz + (Terrain.map_side()*.5)) / cell)
	var near_done := _near_ij == Vector2i(i0, j0)
	for r in (0 if near_done else 36): # primero lo cercano al jugador, en anillos
		for j in range(maxi(0, j0 - r), mini(N, j0 + r + 1)):
			for i in range(maxi(0, i0 - r), mini(N, i0 + r + 1)):
				if maxi(absi(i - i0), absi(j - j0)) != r or known[j * N + i] == 1:
					continue
				known[j * N + i] = 1
				_left -= 1
				img.set_pixel(i, j, cell_color(i * cell - (Terrain.map_side()*.5) + cell * 0.5, j * cell - (Terrain.map_side()*.5) + cell * 0.5))
				_dirty = true
				budget -= 1
				if budget <= 0:
					return
	_near_ij = Vector2i(i0, j0) # el entorno está completo hasta que el jugador cambie de casilla
	var n := 0
	while budget > 0 and n < N * N: # luego el resto del mundo, por filas
		_ptr = (_ptr + 1) % (N * N)
		n += 1
		if known[_ptr] == 0:
			known[_ptr] = 1
			_left -= 1
			var i := _ptr % N
			var j := _ptr / N
			img.set_pixel(i, j, cell_color(i * cell - (Terrain.map_side()*.5) + cell * 0.5, j * cell - (Terrain.map_side()*.5) + cell * 0.5))
			_dirty = true
			budget -= 1


## Actualiza datos de cada fotograma (lo llama hud.gd refresh).
func update(w_, cdp_: float, charge_: float, hot_alpha_: float, big_: bool) -> void:
	w = w_
	cdp = cdp_
	charge = charge_
	hot_alpha = hot_alpha_
	big = big_
	k = clampf(size.y / 1080.0, 0.6, 2.2)
	vs = size / k
	if w.P != null:
		_fill(w.P.pos.x, w.P.pos.z, 4000 if big else 800) # ~0,4 µs por casilla: el mapa grande se llena en menos de 1 s
	if _dirty:
		_dirty = false
		tex.update(img)
	var P = w.P
	mm.position = Vector2(20 + 0, 20) * k
	mm.size = Vector2(MM_R * 2, MM_R * 2) * k
	mm.position = Vector2(24, 24) * k
	mm_mat.set_shader_parameter("ctr", Vector2((P.pos.x + (Terrain.map_side()*.5)) / Terrain.map_side(), (P.pos.z + (Terrain.map_side()*.5)) / Terrain.map_side()))
	mm_mat.set_shader_parameter("zoom", MM_VIEW / Terrain.map_side())
	mm.visible = visible and not big and not _panel(w)
	queue_redraw()
	ov.queue_redraw()


## Hay un panel abierto encima (no el anillo radial ni el mapa, que ya se tratan aparte).
static func _panel(w) -> bool:
	return w != null and w.ui_open and not String(w.get_meta("ui", "")) in ["radial", "map"]


static func heading(P) -> float:
	return atan2(sin(P.yaw), -cos(P.yaw))


func _draw() -> void:
	if w == null or w.P == null or not w.playing and not big:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	if big:
		_big_map()
		return
	if _panel(w):
		return # con un panel abierto (inventario, misiones…) el HUD no asoma por detrás
	_minimap()
	_bars()
	_weapons()
	_skillbar()
	_compass()
	_place()
	_quest()
	_boss_al()


# ---------------- minimapa ----------------
func _poi_list() -> Array: # [x, z, color, forma]
	var out: Array = []
	for L in w.lairs:
		out.append([L.x, L.z, T.RED, "d"])
	for c in w.camps:
		out.append([c.x, c.z, Color("#9be05a") if not c.get("civ") else Color("#ffb04a"), "d"])
	if w.village != null:
		out.append([w.village.x, w.village.z, T.GOLD, "s"])
	for m in w.get_meta("markets", []):
		if m is Dictionary and m.has("x"):
			out.append([m.x, m.z, Color("#6ee0ff"), "s"])
	return out


func _minimap() -> void: # fondo del minimapa (el mapa va encima, como TextureRect; las marcas, en _mm_over)
	var c := Vector2(24 + MM_R, 24 + MM_R)
	draw_circle(c, MM_R + 6, Color(0.037, 0.074, 0.06, 0.55))


## Aro, puntos de interés, flecha y N E S O: se dibujan en `ov`, encima del mapa.
func _mm_over(ci: CanvasItem) -> void:
	if w == null or w.P == null or not visible or big or not w.playing or _panel(w):
		return
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var P = w.P
	var c := Vector2(24 + MM_R, 24 + MM_R)
	T.glow_arc(ci, c, MM_R + 1, 0, TAU, T.GOLD_OLD, 2.0, 0.6) # aro de oro viejo; el halo jade va por fuera
	T.glow_arc(ci, c, MM_R + 7, 0, TAU, Color(T.VIO_L, 0.3), 1.0, 0.0)
	var hd := heading(P)
	var sc := MM_R * 2.0 / MM_VIEW # px por metro
	for p in _poi_list():
		var d := Vector2(p[0] - P.pos.x, p[1] - P.pos.z) * sc
		var dl := d.length()
		if dl > MM_R - 8: # fuera del mapa: marca pegada al borde
			d = d / dl * (MM_R - 8)
			T.diamond(ci, c + d, 3.6, Color(p[2], 0.7))
		elif p[3] == "s":
			ci.draw_rect(Rect2(c + d - Vector2(4.5, 4.5), Vector2(9, 9)), p[2])
			ci.draw_rect(Rect2(c + d - Vector2(4.5, 4.5), Vector2(9, 9)), Color(0, 0, 0, 0.6), false, 1.0)
		else:
			T.diamond(ci, c + d, 5.4, Color(0, 0, 0, 0.6))
			T.diamond(ci, c + d, 4.1, p[2])
	# flecha del jugador (apunta hacia donde miras)
	var f := Vector2(sin(hd), -cos(hd))
	var s := Vector2(-f.y, f.x)
	var ar := PackedVector2Array([c + f * 17, c - f * 12 + s * 11, c - f * 5.5, c - f * 12 - s * 11])
	var ao := PackedVector2Array([c + f * 21, c - f * 16 + s * 14, c - f * 5.5, c - f * 16 - s * 14])
	ci.draw_colored_polygon(ao, Color(0.057, 0.12, 0.097, 0.75)) # contorno oscuro: se lee sobre cualquier terreno
	ci.draw_colored_polygon(ar, Color(1, 1, 1, 0.98))
	ar.append(ar[0])
	ci.draw_polyline(ar, Color(T.VIO, 0.95), 1.6, true)
	# N E S O sobre el aro (el norte siempre arriba)
	for i in 4:
		var a := -PI / 2.0 + i * PI / 2.0
		var q := c + Vector2(cos(a), sin(a)) * (MM_R + 1)
		ci.draw_circle(q, 10, Color(0.057, 0.12, 0.097, 0.92))
		T.glow_arc(ci, q, 10, 0, TAU, Color(T.VIO, 0.8), 1.2, 0.0)
		T.text(ci, ["N", "E", "S", "O"][i], q + Vector2(0, 5), 13, T.TXT if i > 0 else T.GOLD, 1)
	for i in 12: # marcas finas cada 30°
		if i % 3 == 0:
			continue
		var a := i * TAU / 12.0
		var d2 := Vector2(cos(a), sin(a))
		ci.draw_line(c + d2 * (MM_R - 1), c + d2 * (MM_R + 4), Color(T.VIO_L, 0.6), 1.0, true)


# ---------------- barras ----------------
func _heart(p: Vector2, col: Color, s: float = 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var t := i * TAU / 20.0
		pts.append(p + Vector2(16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) * 0.42 * s)
	draw_colored_polygon(pts, col)


func _bars() -> void:
	var P = w.P
	var x := 26.0
	var y := 24 + MM_R * 2 + 14
	var bw := 232.0 * BAR_S
	var bh := 15.0 * BAR_S
	var fs := int(11.0 * BAR_S)
	var hp := float(P.hp)
	var mh: float = P.mhp()
	_heart(Vector2(x + 7 * BAR_S, y + 8 * BAR_S), T.RED, BAR_S)
	T.bar(self, Rect2(x + 22 * BAR_S, y, bw, bh), hp / mh, Color("#d93a4e"))
	T.text(self, "%d / %d" % [int(ceil(hp)), int(mh)], Vector2(x + 22 * BAR_S + bw * 0.5, y + bh * 0.8), fs, T.TXT, 1)
	y += 21.0 * BAR_S
	var ix := x + 7 * BAR_S
	draw_colored_polygon(PackedVector2Array([Vector2(ix, y), Vector2(ix + 6 * BAR_S, y + 9 * BAR_S), Vector2(ix, y + 15 * BAR_S), Vector2(ix - 6 * BAR_S, y + 9 * BAR_S)]), T.BLUE)
	T.bar(self, Rect2(x + 22 * BAR_S, y, bw, bh), float(P.mp) / P.mmp(), Color("#2f86ee"))
	T.text(self, "%d / %d" % [int(P.mp), int(P.mmp())], Vector2(x + 22 * BAR_S + bw * 0.5, y + bh * 0.8), fs, T.TXT, 1)
	y += 21.0 * BAR_S
	var xf: float = float(P.xp) / P.xp_need(P.lvl)
	T.text(self, "EXP", Vector2(x - 2, y + bh * 0.8), fs, T.VIO_L)
	T.bar(self, Rect2(x + 22 * BAR_S, y, bw, bh), xf, Color("#42c092"))
	T.text(self, "Lv. %d" % P.lvl, Vector2(x + 22 * BAR_S + bw * 0.5, y + bh * 0.8), fs, T.TXT, 1)
	T.text(self, "(%d%%)" % int(xf * 100.0), Vector2(x + 22 * BAR_S + bw + 8, y + bh * 0.8), fs, T.VIO_L)
	y += bh + 7.0
	# aguante, comida y agua: líneas finas
	var sc := Color("#ffd23a") if P.grd else (Color("#ff6a4a") if P.stun > 0 else Color("#6fd65a"))
	T.bar(self, Rect2(x + 22 * BAR_S, y, bw, 6.0 * BAR_S), P.st / P.mst(), sc)
	T.bar(self, Rect2(x + 22 * BAR_S, y + 10.0 * BAR_S, bw * 0.48, 5.0 * BAR_S), P.food / 100.0, Color("#ff9a3a"))
	T.bar(self, Rect2(x + 22 * BAR_S + bw * 0.52, y + 10.0 * BAR_S, bw * 0.48, 5.0 * BAR_S), P.water / 100.0, Color("#36c6e8"))


func bars_bottom() -> float: # y virtual donde acaba el bloque de barras (el hud.gd coloca debajo la lista de recursos)
	return 24 + MM_R * 2 + 14 + 21.0 * BAR_S * 2 + 15.0 * BAR_S + 7.0 + 10.0 * BAR_S + 5.0 * BAR_S


# ---------------- armas 1-3 ----------------
func _weapons() -> void:
	var P = w.P
	var x := 26.0
	var y := bars_bottom() + 14
	var items := [[String(P.eq.arma) if P.eq.arma != null else "", P.hand == "arma", "1"], [String(P.eq.baculo) if P.eq.baculo != null else "", P.hand == "baculo", "2"], ["pocion", false, "3"]]
	for i in 3:
		var r := Rect2(x, y + i * 70, 62, 62)
		var on: bool = items[i][1]
		var it: String = items[i][0]
		T.card(self, r, Color(0.079, 0.147, 0.122, 0.82) if not on else Color(0.173, 0.276, 0.238, 0.9), T.GOLD if on else Color(T.VIO_L, 0.45), 10, 2.0 if on else 1.2, Color(T.GOLD, 0.28) if on else Color(0, 0, 0, 0))
		if it != "":
			var tx: Texture2D = _ico(it)
			if tx != null:
				draw_texture_rect(tx, Rect2(r.position + Vector2(9, 9), Vector2(44, 44)), false, Color(1, 1, 1, 1.0 if on else 0.8))
		if i == 2:
			T.text(self, str(int(P.inv.get("pocion", 0))), r.position + Vector2(56, 58), 12, T.TXT, 2)
		T.card(self, Rect2(r.position + Vector2(-4, -4), Vector2(17, 15)), Color(0.059, 0.11, 0.092, 0.92), T.GOLD if on else Color(T.VIO_L, 0.6), 4, 1.0)
		T.text(self, items[i][2], r.position + Vector2(4.5, 8), 10, T.TXT, 1)


func _ico(id: String) -> Texture2D:
	if not _tcache.has(id):
		_tcache[id] = Kit.ico(id, 64)
	return _tcache[id]


# ---------------- barra de habilidades ----------------
func _skillbar() -> void:
	var P = w.P
	var Magic = load("res://scripts/data/magic_data.gd")
	var sw := 56.0
	var gap := 9.0
	var n: int = Magic.ELEMS.size()
	var tw := n * sw + (n - 1) * gap
	var x0 := vs.x * 0.5 - tw * 0.5
	var y0 := vs.y - 82.0
	var a := maxf(hot_alpha, 0.72) # sin báculo (0,4) se atenúa, pero casillas y teclas siguen legibles
	var dim := hot_alpha < 0.99
	var sel := int(P.el)
	for i in n:
		var ek: String = Magic.ELEMS[i]
		var col := Color(Magic.EL[ek].c)
		var on := i == sel
		var r := Rect2(x0 + i * (sw + gap), y0 - (7 if on else 0), sw, sw)
		T.card(self, r, Color(col.darkened(0.62), 0.92 * a), Color(T.GOLD, a) if on else Color(T.VIO_L, 0.5 * a), 10, 2.2 if on else 1.2, Color(col, 0.42 * a) if on else Color(0, 0, 0, 0))
		T.card(self, Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6)), Color(col, 0.16 * a), Color(0, 0, 0, 0), 8, 0.0)
		T.elem(self, ek, r.get_center(), sw * 0.3, Color(col, a * (0.7 if dim else 1.0)))
		var f := cdp
		if charge >= 0.0 and on:
			f = 1.0 - charge
		if f > 0.01:
			_sweep(r, f)
		# pestaña bajo el icono con la tecla del elemento (como en la referencia)
		var tb := Rect2(r.position.x + sw * 0.5 - 12, r.end.y - 1, 24, 19)
		var tc := Color(T.GOLD, a) if on else Color(T.VIO_L, 0.75 * a)
		T.card(self, tb, Color(0.059, 0.11, 0.092, 0.95 * a), tc, 6, 1.2)
		T.diamond(self, Vector2(tb.get_center().x, tb.position.y + 1), 4.0, tc) # muesca que la une a la casilla
		T.text(self, str(i + 1), Vector2(tb.get_center().x, tb.position.y + 14), 12, T.TXT, 1)
	# adornos a los lados: línea fina con rombos
	for s in [-1.0, 1.0]:
		var ex: float = vs.x * 0.5 + s * (tw * 0.5 + 18)
		var yy := y0 + sw * 0.5
		draw_line(Vector2(ex, yy), Vector2(ex + s * 120, yy), Color(T.VIO_L, 0.4 * a), 1.0, true)
		draw_line(Vector2(ex, yy), Vector2(ex + s * 12, yy - 9), Color(T.VIO_L, 0.7 * a), 1.2, true)
		draw_line(Vector2(ex, yy), Vector2(ex + s * 12, yy + 9), Color(T.VIO_L, 0.7 * a), 1.2, true)
		T.diamond(self, Vector2(ex + s * 126, yy), 3.5, Color(T.VIO, a))


## Barrido de enfriamiento: una cuña oscura que se vacía en el sentido del reloj, recortada al cuadrado de la casilla.
func _sweep(r: Rect2, f: float) -> void:
	var c := r.get_center()
	var hw := r.size.x * 0.5 - 2.0
	var pts := PackedVector2Array([c])
	var a0 := -PI / 2.0 + TAU * (1.0 - f)
	var steps := maxi(2, int(f * 40.0))
	for i in steps + 1:
		var a := a0 + TAU * f * i / steps
		var d := Vector2(cos(a), sin(a))
		pts.append(c + d * (hw / maxf(absf(d.x), absf(d.y))))
	draw_colored_polygon(pts, Color(0.021, 0.055, 0.043, 0.66))


# ---------------- brújula superior ----------------
func _compass() -> void:
	var P = w.P
	var cx := vs.x * 0.5
	var HudC = load("res://scripts/game/hud.gd")
	var pw := T.text_w(HudC.place_name(w), 22) + 28 + 24 # nombre del lugar, alineado a la derecha
	var half := clampf(minf(270.0, vs.x - pw - cx), 120.0, 270.0)
	var hd := heading(P)
	draw_line(Vector2(cx - half, 30), Vector2(cx + half, 30), Color(T.VIO_L, 0.5), 1.2, true)
	for i in 48: # marca cada 7,5°
		var r := JS.wrap_a(i * TAU / 48.0 - hd)
		if absf(r) > 1.2:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0)
		var x := cx + r / 1.2 * half
		draw_line(Vector2(x, 30), Vector2(x, 30 - (7 if i % 6 == 0 else 3.5)), Color(T.VIO_L, 0.5 * al), 1.0, true)
	for i in 8:
		var r := JS.wrap_a(i * PI / 4 - hd)
		if absf(r) > 1.2:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0)
		T.text(self, CP[i], Vector2(cx + r / 1.2 * half, 24), 15 if i % 2 == 0 else 12, Color(T.GOLD if i == 0 else T.TXT, al), 1)
	for p in _poi_list(): # puntos de interés cercanos
		var dx: float = p[0] - P.pos.x
		var dz: float = p[1] - P.pos.z
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if absf(r) > 1.2 or JS.hypot(dx, dz) < 22:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0) * 0.9
		T.diamond(self, Vector2(cx + r / 1.2 * half, 40), 4.0, Color(p[2], al))
	# marca central
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 5, 3), Vector2(cx + 5, 3), Vector2(cx, 11)]), Color(T.GOLD, 0.95))
	T.diamond(self, Vector2(cx - half - 10, 30), 3.0, T.VIO)
	T.diamond(self, Vector2(cx + half + 10, 30), 3.0, T.VIO)


# ---------------- jefe y alarma (sustituto de las cajas clásicas) ----------------
func _boss_al() -> void:
	var w = self.w
	if w == null or not w.playing:
		return
	var HudC = load("res://scripts/game/hud.gd")
	var x = vs.x * 0.5 - 170.0
	var y = 44.0
	var bo = HudC.boss_info(w)
	if bo != null:
		T.card(self, Rect2(x, y, 340.0, 32.0), Color(0.059, 0.11, 0.092, 0.85), Color(T.VIO_L, 0.6), 8, 1.2)
		T.text(self, bo.text, Vector2(x + 12, y + 15), 16, T.TXT, 1)
		T.bar(self, Rect2(x + 12, y + 26, 316.0, 5.0), bo.pct / 100.0, Color("#ff3b4e"))
	var al = HudC.alarm_info(w)
	if al != null:
		var x2 = x
		var y2 = y + 52.0
		T.card(self, Rect2(x2, y2, 340.0, 32.0), Color(0.059, 0.11, 0.092, 0.85), Color(T.VIO_L, 0.6), 8, 1.2)
		T.text(self, al.text, Vector2(x2 + 12, y2 + 15), 16, Color("#ff4a2a") if al.hot else Color("#ffb070"), 1)
		T.bar(self, Rect2(x2 + 12, y2 + 26, 316.0, 5.0), al.pct / 100.0, Color("#ff4a2a") if al.hot else Color("#ff7a1d"))


# ---------------- lugar y reloj ----------------
func _place() -> void:
	var HudC = load("res://scripts/game/hud.gd")
	var pn: String = HudC.place_name(w)
	var x := vs.x - 28
	T.text(self, pn, Vector2(x, 36), 22, T.TXT, 2)
	var tw := T.text_w(pn, 22)
	draw_line(Vector2(x - tw - 6, 46), Vector2(x, 46), Color(T.VIO_L, 0.45), 1.0, true)
	T.diamond(self, Vector2(x + 8, 46), 3.5, T.VIO)
	T.text(self, HudC.clock_text(w), Vector2(x, 66), 14, T.VIO_L, 2)


# ---------------- tarjeta de misión ----------------
func _quest() -> void:
	var HudC = load("res://scripts/game/hud.gd")
	var qt: String = HudC.qt_text(w)
	if qt == "" or w.ui_open:
		return
	var parts := qt.split("\n", true, 2)
	var P = w.P
	var Combat = load("res://scripts/sim/combat.gd")
	var Q = Combat.cur_quest(w)
	var cw := 318.0
	var x := vs.x - 28 - cw
	var y := 92.0
	var desc := String(parts[1]) if parts.size() > 1 else ""
	var done: bool = P.q.done
	var dh := T.font().get_multiline_string_size(desc if done else String(Q.d), HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 13).y
	var ch := 52 + 24 + dh + 14
	T.card(self, Rect2(x, y, cw, ch), Color(0.059, 0.11, 0.092, 0.72), Color(T.VIO, 0.75), 10, 1.2, Color(T.VIO, 0.16))
	# cabecera: insignia redonda + «Misiones»
	var bc := Vector2(x + 24, y + 26)
	draw_circle(bc, 14, Color(0.093, 0.184, 0.151, 0.95))
	T.glow_arc(self, bc, 14, 0, TAU, T.VIO_L, 1.2, 0.6)
	T.icon(self, "mision", bc, 7.5, T.VIO_L, 1.4)
	T.text(self, "Misiones", Vector2(x + 48, y + 32), 19, T.TXT)
	draw_line(Vector2(x + 12, y + 46), Vector2(x + cw - 12, y + 46), Color(T.VIO_L, 0.25), 1.0, true)
	var ty := y + 66
	T.diamond(self, Vector2(x + 18, ty - 5), 5.0, T.GOLD, false)
	T.diamond(self, Vector2(x + 18, ty - 5), 2.2, T.GOLD)
	T.text(self, String(parts[0]), Vector2(x + 34, ty), 15, T.GOLD, 0, cw - 48)
	var pr := "¡Hecho!" if done else "%d/%d" % [int(P.q.n), int(Q.n)]
	var body := "Vuelve con la Maestra Ilia ⌂" if done else String(Q.d)
	draw_multiline_string(T.font(), Vector2(x + 34, ty + 20), body, HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 13, -1, Color(T.TXT, 0.75))
	T.text(self, pr, Vector2(x + cw - 14, ty + 20 + dh + 4), 13, T.VIO_L if not done else T.GOLD, 2)


# ---------------- mapa grande ----------------
## Parajes con nombre del Valle de la Puerta: [x, z, nombre, (nombre debajo del punto)] (los mismos que da hud.gd place_name al pisarlos).
static func place_labels() -> Array:
	if not Terrain.valley:
		return []
	var TP = preload("res://landscape/trail_plan.gd")
	var out: Array = [[TP.OVERLOOK.x, TP.OVERLOOK.y, "Mirador del Pinar"], [TP.CASCADE.x, TP.CASCADE.y, "Barranco del Agua", true],
		[TP.BEAR.x, TP.BEAR.y, "Ladera del oso"], [TP.PACK.x, TP.PACK.y, "Claro de la manada"]]
	var lake = preload("res://landscape/valley_lake.gd")
	if lake.enabled():
		out.append([lake.BOUNDS.get_center().x, lake.BOUNDS.get_center().y, "Lago del Aliso"])
	var coast = preload("res://landscape/valley_coast.gd")
	if coast.enabled():
		out.append([coast.shoreline(500.0) - 30.0, 500.0, "Playa de Levante"])
	return out


func _big_map() -> void:
	var P = w.P
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.108, 0.239, 0.191, 0.55))
	# solo la parte jugable del mundo (el valle no es cuadrado: antes salían franjas negras arriba y abajo)
	var hw := Vector2(Terrain.half_x(), Terrain.half_z())
	var sc := minf((vs.x - 160.0) / (hw.x * 2.0), minf(vs.y - 150.0, 860.0) / (hw.y * 2.0))
	var r := Rect2(vs * 0.5 - hw * sc, hw * 2.0 * sc)
	T.card(self, r.grow(10), Color(0.046, 0.092, 0.075, 0.85), Color(T.VIO, 0.9), 12, 1.6, Color(T.VIO, 0.25))
	var ms := Terrain.map_side()
	draw_texture_rect_region(tex, r, Rect2((Vector2(ms, ms) * 0.5 - hw) / cell, hw * 2.0 / cell))
	var o := r.position + hw * sc
	for p in _poi_list():
		var q := o + Vector2(p[0], p[1]) * sc
		if p[3] == "s":
			draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), p[2])
		else:
			T.diamond(self, q, 5.0, Color(0, 0, 0, 0.6))
			T.diamond(self, q, 3.8, p[2])
	for L in place_labels(): # nombres de los parajes (solo en el valle)
		var q: Vector2 = o + Vector2(L[0], L[1]) * sc
		draw_circle(q, 3.2, Color(0.057, 0.12, 0.097, 0.85))
		draw_circle(q, 2.0, T.GOLD)
		var hx := T.text_w(L[2], 13) * 0.5 + 6 # el nombre no se sale del mapa
		T.text(self, L[2], Vector2(clampf(q.x, r.position.x + hx, r.end.x - hx), q.y + (18 if L.size() > 3 else -8)), 13, T.TXT, 1) # el Barranco, debajo: está pegado al Mirador
	var hd := heading(P)
	var c := o + Vector2(P.pos.x, P.pos.z) * sc
	var f := Vector2(sin(hd), -cos(hd))
	var s := Vector2(-f.y, f.x)
	var ar := PackedVector2Array([c + f * 12, c - f * 8 + s * 7.5, c - f * 3.5, c - f * 8 - s * 7.5])
	draw_colored_polygon(ar, Color(1, 1, 1, 0.97))
	ar.append(ar[0])
	draw_polyline(ar, T.VIO, 1.6, true)
	T.text(self, "Mapa", Vector2(vs.x * 0.5, r.position.y - 22), 24, T.TXT, 1)
	T.text(self, "N", Vector2(vs.x * 0.5, r.position.y - 2), 12, T.GOLD, 1)
	var hp := Vector2(vs.x - 40, vs.y - 36)
	var kw := T.text_w("Esc", 14) + 14
	T.text(self, "Cerrar", hp, 16, T.TXT, 2)
	var kr := Rect2(hp.x - T.text_w("Cerrar", 16) - kw - 10, hp.y - 18, kw, 24)
	T.card(self, kr, Color(0.059, 0.11, 0.092, 0.7), Color(T.VIO_L, 0.9), 5, 1.2)
	T.text(self, "Esc", Vector2(kr.get_center().x, hp.y - 1), 14, T.TXT, 1)
	# leyenda: solo lo que hay en esta planta (en el valle no hay campamentos ni guaridas)
	var leg: Array = []
	if not w.camps.is_empty():
		leg.append("◆ campamentos")
	if not w.lairs.is_empty():
		leg.append("◆ guaridas")
	if w.village != null or not w.get_meta("markets", []).is_empty():
		leg.append("■ aldeas y mercados")
	if not leg.is_empty():
		T.text(self, "   ".join(PackedStringArray(leg)), Vector2(vs.x * 0.5, r.end.y + 34), 13, Color(T.TXT, 0.7), 1)
