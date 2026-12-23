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
const St := preload("res://scripts/game/hud_style.gd")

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
var _forest: Array = [] # símbolos de árbol del mapa grande: [x, z, tamaño, tono] en metros (se calcula una vez)
var _peaks: Array = [] # cumbres más altas: [x, z, altura]
var _forest_t := -1e9 # cuándo se contaron los árboles (el valle los registra poco a poco: se recuentan cada 4 s)


func _init() -> void:
	name = "hud_skin"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Terrain.valley:
		N = 640 # 2,5 m por casilla en el valle: se leen orillas, sendas y curvas de nivel
		_left = N * N
	cell=Terrain.map_side()/float(N)
	img = Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.175, 0.128, 0.075, 0.0))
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
	if Terrain.valley:
		return valley_color(x, z)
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
	return c.lerp(Color(0.46, 0.34, 0.18), 0.14) # un poco de sepia: mapa viejo


## Mapa del valle como un mapa de explorador: color por altura (prado, monte, roca, nieve), relieve sombreado con luz del
## noroeste, curvas de nivel cada 20 m (más marcadas cada 100), orilla de arena, agua más oscura cuanto más honda,
## sendas en tinta parda y grano de papel. Cinco lecturas de altura por casilla.
const V_RAMP := [[-1.0, Color("#86a05e")], [8.0, Color("#6f8f4e")], [28.0, Color("#5d7a45")], [55.0, Color("#8d8a5c")],
	[85.0, Color("#93836a")], [112.0, Color("#9d9384")], [130.0, Color("#d2cec2")]]
static func valley_color(x: float, z: float) -> Color:
	var h := Terrain.height(x, z)
	var e := 4.0
	var hx0 := Terrain.height(x - e, z)
	var hx1 := Terrain.height(x + e, z)
	var hz0 := Terrain.height(x, z - e)
	var hz1 := Terrain.height(x, z + e)
	var grain := 0.97 + 0.06 * fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0) # grano del papel
	var wc := (Color("#5d8fa8").lerp(Color("#2e5a78"), clampf(-h / 6.0, 0.0, 1.0)) * grain).lerp(Color(0.46, 0.34, 0.18), 0.08)
	var wk := clampf(0.5 - h / 1.4, 0.0, 1.0) # orilla suave: de agua a arena en ±0,7 m (antes, escalones de casilla)
	if wk >= 1.0:
		return wc
	var c: Color = V_RAMP[0][1]
	for i in range(1, V_RAMP.size()):
		var a: Array = V_RAMP[i - 1]
		var b: Array = V_RAMP[i]
		if h >= float(a[0]):
			c = Color(a[1]).lerp(Color(b[1]), clampf((h - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0))
	if h < 1.2:
		c = c.lerp(Color("#d8c690"), 0.6) # arena de la orilla
	var n := Vector3(-(hx1 - hx0) / (2.0 * e), 1.0, -(hz1 - hz0) / (2.0 * e)).normalized()
	var sh := clampf(n.dot(Vector3(-0.55, 0.72, -0.42).normalized()) / 0.72, 0.5, 1.28 if h < 90.0 else 1.1) # relieve: luz del noroeste
	c = Color(c.r * sh, c.g * sh, c.b * sh)
	var lv := floorf(h / 20.0)
	if floorf(hx1 / 20.0) != lv or floorf(hz1 / 20.0) != lv: # curva de nivel
		c = c.darkened(0.3 if fmod(floorf(maxf(maxf(hx1, hz1), h) / 20.0), 5.0) == 0.0 else 0.16)
	var trail := Terrain.Valley.raw(x, z, 1)
	c = c.lerp(Color("#6b4a26"), clampf(trail * 1.6, 0.0, 0.75)) # sendas en tinta
	c = (c * grain).lerp(Color("#cdb88a"), 0.18) # tinte de pergamino
	c = c.lerp(wc.lightened(0.15), wk)
	c.a = 1.0
	return c


func _fill(px: float, pz: float, ms: float) -> void: # ms: tiempo máximo de este fotograma
	if _left <= 0:
		return # mapa completo: nada que barrer (antes se recorrían ~200 000 casillas por fotograma)
	var end := Time.get_ticks_usec() + int(ms * 1000.0)
	var i0 := int((px + (Terrain.map_side()*.5)) / cell)
	var j0 := int((pz + (Terrain.map_side()*.5)) / cell)
	var near_done := _near_ij == Vector2i(i0, j0)
	for r in (0 if near_done else int(ceil(MM_VIEW * 0.75 / cell)) + 2): # primero lo cercano al jugador, en anillos (todo lo que cabe en el minimapa)
		for j in range(maxi(0, j0 - r), mini(N, j0 + r + 1)):
			for i in range(i0 - r, i0 + r + 1, 1 if absi(j - j0) == r or r == 0 else 2 * r): # solo el borde del anillo: recorrer el cuadrado entero daba un tirón cada 2,5 m al andar
				if i < 0 or i >= N or known[j * N + i] == 1:
					continue
				known[j * N + i] = 1
				_left -= 1
				img.set_pixel(i, j, cell_color(i * cell - (Terrain.map_side()*.5) + cell * 0.5, j * cell - (Terrain.map_side()*.5) + cell * 0.5))
				_dirty = true
				if Time.get_ticks_usec() > end:
					return
	_near_ij = Vector2i(i0, j0) # el entorno está completo hasta que el jugador cambie de casilla
	var n := 0
	while n < N * N and Time.get_ticks_usec() < end: # luego el resto del mundo, por filas
		_ptr = (_ptr + 1) % (N * N)
		n += 1
		if known[_ptr] == 0:
			known[_ptr] = 1
			_left -= 1
			var i := _ptr % N
			var j := _ptr / N
			img.set_pixel(i, j, cell_color(i * cell - (Terrain.map_side()*.5) + cell * 0.5, j * cell - (Terrain.map_side()*.5) + cell * 0.5))
			_dirty = true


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
		_fill(w.P.pos.x, w.P.pos.z, 14.0 if big else 2.0) # en el valle, ~17 µs por casilla (relieve): con un número fijo de casillas se iban 26 ms por fotograma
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
func _poi_list() -> Array: # [x, z, color, forma, icono pintado]
	var out: Array = []
	for L in w.lairs:
		out.append([L.x, L.z, T.RED, "d", "guarida"])
	for c in w.camps:
		out.append([c.x, c.z, Color("#9be05a") if not c.get("civ") else Color("#ffb04a"), "d", "fortaleza" if c.get("civ") else "campamento"])
	if w.village != null:
		out.append([w.village.x, w.village.z, T.GOLD, "s", "aldea"])
	for m in w.get_meta("markets", []):
		if m is Dictionary and m.has("x"):
			out.append([m.x, m.z, Color("#6ee0ff"), "s", "mercado"])
	return out


## Imagen pintada (IA) de assets/ui/magia o assets/ui/mapa; null si no existe (se dibuja la forma vectorial).
static var _pics := {}
static func pic(path: String) -> Texture2D:
	if not _pics.has(path):
		_pics[path] = load(path) if ResourceLoader.exists(path) else null
	return _pics[path]


func _minimap() -> void: # fondo del minimapa (el mapa va encima, como TextureRect; las marcas, en _mm_over)
	var c := Vector2(24 + MM_R, 24 + MM_R)
	draw_circle(c, MM_R + 13, Color(0.07, 0.051, 0.03, 0.82)) # banda de cuero del bisel
	draw_circle(c, MM_R + 2, Color(0.03, 0.022, 0.014, 0.9))


## Bisel de bronce con marcas, puntos de interés, flecha y N E S O: se dibujan en `ov`, encima del mapa.
func _mm_over(ci: CanvasItem) -> void:
	if w == null or w.P == null or not visible or big or not w.playing or _panel(w):
		return
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var P = w.P
	var c := Vector2(24 + MM_R, 24 + MM_R)
	ci.draw_arc(c, MM_R + 1, 0, TAU, 96, Color(0, 0, 0, 0.6), 3.0, true)
	ci.draw_arc(c, MM_R + 1.5, 0, TAU, 96, T.GOLD_OLD, 1.8, true) # filete interior de bronce
	ci.draw_arc(c, MM_R + 13, 0, TAU, 96, Color(0, 0, 0, 0.55), 3.0, true)
	ci.draw_arc(c, MM_R + 13, 0, TAU, 96, T.GOLD_OLD, 1.6, true) # filete exterior
	ci.draw_arc(c, MM_R + 7, 0, TAU, 96, Color(T.GOLD, 0.18), 1.0, true)
	for i in 72: # marcas cada 5° en la banda (más largas cada 15°)
		if i % 18 == 0:
			continue
		var a := i * TAU / 72.0
		var d2 := Vector2(cos(a), sin(a))
		var l := 5.5 if i % 3 == 0 else 2.5
		ci.draw_line(c + d2 * (MM_R + 4), c + d2 * (MM_R + 4 + l), Color(T.GOLD, 0.55 if i % 3 == 0 else 0.3), 1.0, true)
	var hd := heading(P)
	var sc := MM_R * 2.0 / MM_VIEW # px por metro
	for p in _poi_list():
		var d := Vector2(p[0] - P.pos.x, p[1] - P.pos.z) * sc
		var dl := d.length()
		if dl > MM_R - 8: # fuera del mapa: marca pegada al borde
			d = d / dl * (MM_R - 8)
			T.diamond(ci, c + d, 3.6, Color(p[2], 0.7))
		elif pic("res://assets/ui/mapa/%s.png" % p[4]) != null:
			ci.draw_texture_rect(pic("res://assets/ui/mapa/%s.png" % p[4]), Rect2(c + d - Vector2(12, 12), Vector2(24, 24)), false)
		elif p[3] == "s":
			ci.draw_rect(Rect2(c + d - Vector2(4.5, 4.5), Vector2(9, 9)), p[2])
			ci.draw_rect(Rect2(c + d - Vector2(4.5, 4.5), Vector2(9, 9)), Color(0, 0, 0, 0.6), false, 1.0)
		else:
			T.diamond(ci, c + d, 5.4, Color(0, 0, 0, 0.6))
			T.diamond(ci, c + d, 4.1, p[2])
	for L in place_labels(): # parajes del valle con su dibujo, si caen dentro
		var d := Vector2(L[0] - P.pos.x, L[1] - P.pos.z) * sc
		var lic := pic("res://assets/ui/mapa/%s.png" % L[3])
		if lic != null and d.length() < MM_R - 14:
			var z := 34.0 if L[3] == "oso" else 28.0
			ci.draw_circle(c + d, z * 0.5 + 1.5, Color("#2a1d10"))
			ci.draw_circle(c + d, z * 0.5 - 1.0, Color("#e2d1a4"))
			ci.draw_arc(c + d, z * 0.5, 0, TAU, 32, Color("#9c2a1c") if L[3] == "oso" else T.GOLD_OLD, 2.0, true)
			ci.draw_texture_rect(lic, Rect2(c + d - Vector2(z, z) * 0.78 * 0.5, Vector2(z, z) * 0.78), false, Color(1.0, 0.95, 0.86))
	# flecha del jugador (punta de lanza: apunta hacia donde miras)
	var f := Vector2(sin(hd), -cos(hd))
	var s := Vector2(-f.y, f.x)
	var ar := PackedVector2Array([c + f * 17, c - f * 10 + s * 10, c - f * 5, c - f * 10 - s * 10])
	var ao := PackedVector2Array([c + f * 21, c - f * 14 + s * 13.5, c - f * 5, c - f * 14 - s * 13.5])
	ci.draw_colored_polygon(ao, Color(0.05, 0.036, 0.02, 0.8)) # contorno oscuro: se lee sobre cualquier terreno
	ci.draw_polygon(ar, PackedColorArray([Color("#fff2cc"), T.GOLD, T.GOLD.darkened(0.3), T.GOLD]))
	ar.append(ar[0])
	ci.draw_polyline(ar, Color(0.05, 0.036, 0.02, 0.9), 1.2, true)
	# N E S O sobre la banda (el norte, con estrella élfica)
	for i in 4:
		var a := -PI / 2.0 + i * PI / 2.0
		var q := c + Vector2(cos(a), sin(a)) * (MM_R + 7)
		if i == 0:
			St.star(ci, q, 15.0, Color(0.05, 0.036, 0.02, 0.9))
			St.star(ci, q, 12.5, T.GOLD)
			ci.draw_circle(q, 7.5, Color(0.1, 0.073, 0.045, 1.0))
			T.text(ci, "N", q + Vector2(0, 4.6), 12, T.GOLD, 1)
		else:
			T.roundel(ci, q, 9.0, ["N", "E", "S", "O"][i], 11, false)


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
	var y := 24 + MM_R * 2 + 26
	var bw := 232.0 * BAR_S
	var bh := 17.0 * BAR_S
	var fs := int(11.5 * BAR_S)
	var bx := x + 24 * BAR_S
	var hp := float(P.hp)
	var mh: float = P.mhp()
	T.gem(self, Vector2(x + 7 * BAR_S, y + bh * 0.5), 7.0 * BAR_S, Color("#c42a36"))
	T.bar(self, Rect2(bx, y, bw, bh), hp / mh, Color("#a8202c"))
	T.text(self, "%d / %d" % [int(ceil(hp)), int(mh)], Vector2(bx + bw * 0.5, y + bh * 0.8), fs, T.TXT, 1)
	y += 21.0 * BAR_S
	T.gem(self, Vector2(x + 7 * BAR_S, y + bh * 0.5), 7.0 * BAR_S, Color("#2f6fd0"))
	T.bar(self, Rect2(bx, y, bw, bh), float(P.mp) / P.mmp(), Color("#2a5fc0"))
	T.text(self, "%d / %d" % [int(P.mp), int(P.mmp())], Vector2(bx + bw * 0.5, y + bh * 0.8), fs, T.TXT, 1)
	y += 21.0 * BAR_S
	var xf: float = float(P.xp) / P.xp_need(P.lvl)
	T.bar(self, Rect2(bx, y + bh * 0.2, bw, bh * 0.6), xf, Color("#c9962f"))
	T.roundel(self, Vector2(x + 7 * BAR_S, y + bh * 0.5), 8.5 * BAR_S, str(P.lvl), int(10 * BAR_S))
	T.text(self, "%d%%" % int(xf * 100.0), Vector2(bx + bw + 10, y + bh * 0.8), fs - 2, Color(T.GOLD, 0.9))
	y += bh + 7.0
	# aguante, comida y agua: tres barras cortas con su icono, en una fila
	var sc := Color("#ffd23a") if P.grd else (Color("#ff6a4a") if P.stun > 0 else Color("#7fb54a"))
	var mini := [["aguante", P.st / P.mst(), sc], ["comida", P.food / 100.0, Color("#d9822e")], ["agua", P.water / 100.0, Color("#3ea6c8")]]
	var cw := (bw + 24 * BAR_S) / 3.0
	for i in 3:
		var mx := x + i * cw
		var ic: Texture2D = St.ico(String(mini[i][0]), Color(mini[i][2]).lightened(0.2), 32)
		if ic != null:
			draw_texture_rect(ic, Rect2(mx, y - 1, 16, 16), false)
		T.bar(self, Rect2(mx + 20, y + 3, cw - 30, 8.0), mini[i][1], mini[i][2])


func bars_bottom() -> float: # y virtual donde acaba el bloque de barras (el hud.gd coloca debajo la lista de recursos)
	return 24 + MM_R * 2 + 26 + 21.0 * BAR_S * 2 + 17.0 * BAR_S + 7.0 + 16.0


# ---------------- armas 1-3 ----------------
func _weapons() -> void:
	var P = w.P
	var x := 26.0
	var y := bars_bottom() + 16
	var items := [[String(P.eq.arma) if P.eq.arma != null else "", P.hand == "arma", "1"], [String(P.eq.baculo) if P.eq.baculo != null else "", P.hand == "baculo", "2"], ["pocion", false, "3"]]
	for i in 3:
		var r := Rect2(x, y + i * 70, 62, 62)
		var on: bool = items[i][1]
		var it: String = items[i][0]
		T.socket(self, r, on)
		if it != "":
			var tx: Texture2D = _ico(it)
			if tx != null:
				draw_texture_rect(tx, Rect2(r.position + Vector2(10, 10), Vector2(42, 42)), false, Color(1, 1, 1, 1.0 if on else 0.8))
		if i == 2:
			T.text(self, str(int(P.inv.get("pocion", 0))), r.position + Vector2(56, 57), 12, T.TXT, 2)
		T.roundel(self, r.position + Vector2(2, 2), 8.5, items[i][2], 11, on)


func _ico(id: String) -> Texture2D:
	if not _tcache.has(id):
		_tcache[id] = Kit.ico(id, 64)
	return _tcache[id]


# ---------------- barra de habilidades ----------------
func _skillbar() -> void:
	var P = w.P
	var Magic = load("res://scripts/data/magic_data.gd")
	var sw := 56.0
	var gap := 10.0
	var n: int = Magic.ELEMS.size()
	var tw := n * sw + (n - 1) * gap
	var x0 := vs.x * 0.5 - tw * 0.5
	var y0 := vs.y - 84.0
	var a := maxf(hot_alpha, 0.72) # sin báculo (0,4) se atenúa, pero casillas y teclas siguen legibles
	var dim := hot_alpha < 0.99
	var sel := int(P.el)
	# repisa de cuero bajo las runas
	St.ornate_rect(self, Rect2(x0 - 16, y0 - 14, tw + 32, sw + 40), 0.0, 8.0, 0.75 * a, false, Color(0.1, 0.074, 0.048, 0.7), Color(0.05, 0.036, 0.022, 0.82))
	for i in n:
		var ek: String = Magic.ELEMS[i]
		var col := Color(Magic.EL[ek].c)
		var on := i == sel
		var r := Rect2(x0 + i * (sw + gap), y0 - (5 if on else 0), sw, sw)
		if on: # halo de luz de luna sobre la runa elegida
			draw_texture_rect(St.glow_tex(), r.grow(16), false, Color(col.lerp(T.VIO, 0.4), 0.45 * a))
		T.socket(self, r, on, a, Color(col, 0.2 if on else 0.1))
		var ep := pic("res://assets/ui/magia/%s.png" % ek)
		if ep != null: # emblema pintado del elemento
			draw_texture_rect(ep, r.grow(-4), false, Color(1, 1, 1, a * (0.6 if dim else 1.0)))
		else:
			T.elem(self, ek, r.get_center(), sw * 0.3, Color(col, a * (0.7 if dim else 1.0)))
		var f := cdp
		if charge >= 0.0 and on:
			f = 1.0 - charge
		if f > 0.01:
			_sweep(r, f)
		T.roundel(self, Vector2(r.get_center().x, r.end.y + 4), 8.5, str(i + 1), 11, on, a)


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
	draw_colored_polygon(pts, Color(0.052, 0.038, 0.021, 0.66))


# ---------------- brújula superior ----------------
func _compass() -> void:
	var P = w.P
	var cx := vs.x * 0.5
	var half := clampf(vs.x * 0.14, 150.0, 250.0) # el nombre del lugar va debajo: ya no compiten por el sitio
	var hd := heading(P)
	St.rule(self, Vector2(cx - half - 14, 30), Vector2(cx + half + 14, 30), Color(T.GOLD, 0.85), false, 1.3)
	for i in 48: # marca cada 7,5°
		var r := JS.wrap_a(i * TAU / 48.0 - hd)
		if absf(r) > 1.2:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0)
		var x := cx + r / 1.2 * half
		draw_line(Vector2(x, 30), Vector2(x, 30 - (7 if i % 6 == 0 else 3.5)), Color(T.GOLD, 0.55 * al), 1.0, true)
	for i in 8:
		var r := JS.wrap_a(i * PI / 4 - hd)
		if absf(r) > 1.2:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0)
		var px := cx + r / 1.2 * half
		if i == 0:
			St.star(self, Vector2(px, 17), 7.0, Color(T.GOLD, al))
		else:
			T.text(self, CP[i], Vector2(px, 24), 15 if i % 2 == 0 else 12, Color(T.TXT, al), 1)
	for p in _poi_list(): # puntos de interés cercanos
		var dx: float = p[0] - P.pos.x
		var dz: float = p[1] - P.pos.z
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if absf(r) > 1.2 or JS.hypot(dx, dz) < 22:
			continue
		var al := clampf(1.0 - absf(r) / 1.2, 0.0, 1.0) * 0.9
		T.diamond(self, Vector2(cx + r / 1.2 * half, 40), 4.0, Color(p[2], al))
	# marca central: punta de lanza dorada
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, 33), Vector2(cx, 44), Vector2(cx + 6, 33), Vector2(cx, 36)]), Color(T.GOLD, 0.95))


# ---------------- jefe y alarma (sustituto de las cajas clásicas) ----------------
func _boss_al() -> void:
	var w = self.w
	if w == null or not w.playing:
		return
	var HudC = load("res://scripts/game/hud.gd")
	var x = vs.x * 0.5 - 170.0
	var y = 100.0 # debajo de la brújula y del nombre del lugar
	var bo = HudC.boss_info(w)
	if bo != null:
		St.ornate_rect(self, Rect2(x, y, 340.0, 34.0), 0.0, 8.0, 0.92, false)
		T.text(self, bo.text, Vector2(x + 170, y + 17), 16, T.TXT, 1)
		T.bar(self, Rect2(x + 14, y + 23, 312.0, 6.0), bo.pct / 100.0, Color("#ff3b4e"))
	var al = HudC.alarm_info(w)
	if al != null:
		var x2 = x
		var y2 = y + 52.0
		St.ornate_rect(self, Rect2(x2, y2, 340.0, 34.0), 0.0, 8.0, 0.92, false)
		T.text(self, al.text, Vector2(x2 + 170, y2 + 17), 16, Color("#ff4a2a") if al.hot else Color("#ffb070"), 1)
		T.bar(self, Rect2(x2 + 14, y2 + 23, 312.0, 6.0), al.pct / 100.0, Color("#ff4a2a") if al.hot else Color("#ff7a1d"))


# ---------------- lugar y reloj ----------------
## Lugar y hora, centrados bajo la brújula.
func _place() -> void:
	var HudC = load("res://scripts/game/hud.gd")
	var pn: String = HudC.place_name(w)
	var cx := vs.x * 0.5
	T.title(self, pn, Vector2(cx, 68), 16, T.GOLD, 1)
	T.text(self, HudC.clock_text(w), Vector2(cx, 88), 13, Color(T.VIO_L, 0.85), 1)
	var wt: String = load("res://scripts/sim/weather.gd").hud_text(w.get_meta("wx_out") if w.has_meta("wx_out") else {}) # clima: "Lluvia · 12 °C"
	if wt != "": T.text(self, wt, Vector2(cx, 105), 13, Color(T.TXT, 0.8), 1)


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
	var y := 24.0
	var desc := String(parts[1]) if parts.size() > 1 else ""
	var done: bool = P.q.done
	var dh := T.font().get_multiline_string_size(desc if done else String(Q.d), HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 13).y
	var ch := 52 + 24 + dh + 30
	St.ornate_rect(self, Rect2(x, y, cw, ch), 46.0, 10.0, 0.9, false, Color(0.12, 0.09, 0.058, 0.82), Color(0.055, 0.04, 0.025, 0.88))
	# cabecera: sello redondo + «Misiones»
	var bc := Vector2(x + 28, y + 25)
	draw_circle(bc, 14, Color(0.1, 0.073, 0.045, 0.95))
	draw_arc(bc, 14, 0, TAU, 28, T.GOLD_OLD, 1.6, true)
	T.icon(self, "mision", bc, 8.0, T.GOLD, 1.4)
	T.title(self, "Misiones", Vector2(x + 52, y + 32), 17, T.GOLD)
	var ty := y + 70
	St.star(self, Vector2(x + 20, ty - 5), 5.5, T.GOLD)
	T.text(self, String(parts[0]), Vector2(x + 34, ty), 15, T.TXT, 0, cw - 48)
	var pr := "¡Hecho!" if done else "%d/%d" % [int(P.q.n), int(Q.n)]
	var body := "Vuelve con la Maestra Ilia ⌂" if done else String(Q.d)
	draw_multiline_string(T.font(), Vector2(x + 34, ty + 20), body, HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 13, -1, Color(T.TXT, 0.75))
	T.text(self, pr, Vector2(x + cw - 16, ty + 20 + dh + 4), 13, T.VIO if not done else T.GOLD, 2)


# ---------------- mapa grande ----------------
## Bosques: un pino dibujado por cada celda de 22 m con al menos 3 árboles (sacados de los choques de los troncos de `w.cols`, por su etiqueta),
## de atrás adelante para que se solapen como en un mapa a mano.
func _map_forest(o: Vector2, sc: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _forest_t > 4.0 and w.cols != null:
		_forest_t = now
		_forest = []
		var C := 22.0
		var bins := {}
		for arr in w.cols.grid.values():
			for c in arr:
				var tv = c.get("t")
				var tg := String(tv) if (tv is String or tv is StringName) else ""
				if not ("arbol" in tg or "pino" in tg): # troncos del valle: arbol_laderas, valle_pino_ladera, pino_lejano
					continue
				var key := Vector2i(floori(float(c.x) / C), floori(float(c.z) / C))
				bins[key] = int(bins.get(key, 0)) + 1
		for key in bins:
			var n: int = bins[key]
			if n < 3: # árboles sueltos no hacen bosque
				continue
			var hsh := fposmod(sin(key.x * 127.1 + key.y * 311.7) * 43758.5453, 1.0)
			var hs2 := fposmod(sin(key.x * 269.5 + key.y * 183.3) * 43758.5453, 1.0)
			_forest.append([(key.x + 0.2 + 0.6 * hsh) * C, (key.y + 0.2 + 0.6 * hs2) * C, clampf(0.7 + n * 0.04, 0.75, 1.15), hsh])
		_forest.sort_custom(func(a, b): return a[1] < b[1])
	var rr := Rect2(o - Vector2(Terrain.half_x(), Terrain.half_z()) * sc, Vector2(Terrain.half_x(), Terrain.half_z()) * 2.0 * sc).grow(-8)
	var keep: Array = []
	for L in place_labels():
		keep.append(o + Vector2(L[0], L[1]) * sc)
	for t in _forest:
		var q: Vector2 = o + Vector2(t[0], t[1]) * sc
		if not rr.has_point(q) or keep.any(func(k2): return q.distance_to(k2) < 42.0):
			continue # dentro del mapa y sin tapar los medallones
		var z: float = 4.6 * float(t[2])
		var dk := Color(0.13, 0.24, 0.12).lerp(Color(0.2, 0.3, 0.14), float(t[3]))
		draw_line(q, q + Vector2(0, 2.2), Color(0.23, 0.15, 0.07), 1.4)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-z * 0.62, 0.5), q + Vector2(z * 0.62, 0.5), q + Vector2(0, -z * 1.5)]), dk)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-z * 0.62, 0.5), q + Vector2(0, 0.5), q + Vector2(0, -z * 1.5)]), dk.lightened(0.22)) # cara que mira a la luz
		draw_polyline(PackedVector2Array([q + Vector2(-z * 0.62, 0.5), q + Vector2(0, -z * 1.5), q + Vector2(z * 0.62, 0.5)]), Color(0.06, 0.1, 0.05, 0.8), 0.8, true)


## Las cuatro cumbres más altas: triángulo de cumbre y su altura.
func _map_peaks(o: Vector2, sc: float) -> void:
	if _peaks.is_empty():
		var cand: Array = []
		var st := 24.0
		var hx := Terrain.half_x() - 30.0
		var hz := Terrain.half_z() - 30.0
		var x := -hx
		while x < hx:
			var z := -hz
			while z < hz:
				var h := Terrain.height(x, z)
				if h > 70.0:
					var top := true
					for d in [Vector2(st, 0), Vector2(-st, 0), Vector2(0, st), Vector2(0, -st), Vector2(st, st), Vector2(-st, -st), Vector2(st, -st), Vector2(-st, st)]:
						if Terrain.height(x + d.x, z + d.y) > h:
							top = false
							break
					if top:
						cand.append([x, z, h])
				z += st
			x += st
		cand.sort_custom(func(a, b): return a[2] > b[2])
		for c in cand:
			if _peaks.size() >= 4:
				break
			if _peaks.all(func(p): return Vector2(p[0], p[1]).distance_to(Vector2(c[0], c[1])) > 220.0):
				_peaks.append(c)
		if _peaks.is_empty():
			_peaks = [[0.0, 0.0, -1.0]]
	for p in _peaks:
		if float(p[2]) < 0.0:
			continue
		var q: Vector2 = o + Vector2(p[0], p[1]) * sc
		if place_labels().any(func(L): return q.distance_to(o + Vector2(L[0], L[1]) * sc) < 90.0):
			continue # junto a un paraje, su medallón y su nombre mandan
		draw_colored_polygon(PackedVector2Array([q + Vector2(-7, 4), q + Vector2(7, 4), q + Vector2(0, -8)]), Color(0.24, 0.16, 0.08, 0.9))
		draw_colored_polygon(PackedVector2Array([q + Vector2(-3, -2), q + Vector2(3, -2), q + Vector2(0, -8)]), Color("#f1ead8"))
		T.text(self, "%d m" % int(roundf(float(p[2]))), q + Vector2(0, 17), 11, Color("#f3e6c4"), 1)


## Medallón de un paraje: sombra, disco de pergamino, aro de bronce (carmesí con estrellas si es legendario) y el dibujo
## un poco entonado al papel, para que parezca parte del mapa y no una pegatina.
func _medallion(q: Vector2, rad: float, ic: Texture2D, legend: bool) -> void:
	draw_circle(q + Vector2(2, 3), rad + 3, Color(0.06, 0.04, 0.02, 0.45))
	draw_circle(q, rad + 2, Color("#2a1d10"))
	draw_circle(q, rad - 1, Color("#e6d6ac"))
	draw_circle(q, rad - 5, Color("#d6c08c"))
	var ring := Color("#9c2a1c") if legend else T.GOLD_OLD
	draw_arc(q, rad, 0, TAU, 48, ring, 3.0, true)
	draw_arc(q, rad - 4, 0, TAU, 48, Color(ring, 0.5), 1.0, true)
	var z := rad * 1.62
	draw_texture_rect(ic, Rect2(q - Vector2(z, z) * 0.5, Vector2(z, z)), false, Color(1.0, 0.95, 0.86))
	if legend: # corona de estrellas del legendario
		for i in 3:
			St.star(self, q + Vector2((i - 1) * 11.0, -rad - 2.0 + absf(i - 1) * 3.0), 5.0 if i == 1 else 3.8, Color("#ffd97a"), 5, 0.45)


## Bordes del mapa envejecidos: sombra que entra desde el marco, más oscura en las esquinas.
func _map_age(r: Rect2) -> void:
	var dk := Color(0.2, 0.13, 0.06, 0.55)
	var cl := Color(0.2, 0.13, 0.06, 0.0)
	var b := 46.0
	var i := r.grow(-b)
	for e in [[r.position, Vector2(r.end.x, r.position.y), Vector2(i.end.x, i.position.y), i.position],
			[Vector2(r.end.x, r.position.y), r.end, i.end, Vector2(i.end.x, i.position.y)],
			[r.end, Vector2(r.position.x, r.end.y), Vector2(i.position.x, i.end.y), i.end],
			[Vector2(r.position.x, r.end.y), r.position, i.position, Vector2(i.position.x, i.end.y)]]:
		draw_polygon(PackedVector2Array(e), PackedColorArray([dk, dk, cl, cl]))
	draw_rect(r.grow(-3), Color(0.3, 0.2, 0.09, 0.5), false, 1.0)


## Tamaño del dibujo de un paraje en el mapa grande (el oso legendario, mayor).
static func _lab_ic(L: Array) -> float:
	return 78.0 if L[3] == "oso" else 60.0


## Rosa de los vientos: estrella de ocho puntas, aro de bronce y la N.
func _map_rose(p: Vector2, rad: float) -> void:
	draw_circle(p, rad + 6, Color(0.09, 0.064, 0.036, 0.55))
	draw_arc(p, rad + 6, 0, TAU, 48, Color(T.GOLD_OLD, 0.9), 1.5, true)
	draw_arc(p, rad - 4, 0, TAU, 48, Color(T.GOLD_OLD, 0.5), 1.0, true)
	St.star(self, p, rad * 0.62, Color(T.GOLD_OLD, 0.75), 8, 0.3)
	St.star(self, p, rad * 0.95, Color("#f1d68f"), 4, 0.22)
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(0, -rad * 0.95), p + Vector2(rad * 0.2, -rad * 0.2)]), Color(0.36, 0.08, 0.05, 0.85)) # media punta norte en rojo
	T.text(self, "N", p + Vector2(rad * 0.42, -rad * 0.5), 13, Color("#f3e6c4"), 1)


## Escala gráfica: una regla de 200 m con tramos alternos.
func _map_scale(p: Vector2, sc: float) -> void:
	var L := 200.0 * sc
	draw_rect(Rect2(p - Vector2(8, 26), Vector2(L + 16, 38)), Color(0.09, 0.064, 0.036, 0.6))
	for i in 4:
		draw_rect(Rect2(p + Vector2(L * i / 4.0, -4), Vector2(L / 4.0, 6)), Color("#f1e2bc") if i % 2 == 0 else Color(0.12, 0.085, 0.05))
	draw_rect(Rect2(p + Vector2(0, -4), Vector2(L, 6)), Color(T.GOLD_OLD, 0.9), false, 1.0)
	T.text(self, "0", p + Vector2(0, -9), 11, Color(T.TXT, 0.85), 1)
	T.text(self, "200 m", p + Vector2(L, -9), 11, Color(T.TXT, 0.85), 1)


## Leyenda del valle: qué es cada color del mapa.
func _map_legend(p: Vector2) -> void:
	var it := [[Color("#7c9a58"), "Prado"], [Color("#8d8a5c"), "Monte"], [Color("#a89e90"), "Roca"], [Color("#d2cec2"), "Cumbre nevada"], [Color("#3f6f8e"), "Agua"], [Color("#6b4a26"), "Senda"], [Color(0.16, 0.27, 0.13), "Bosque"], [Color(0.24, 0.16, 0.08), "Cumbre"]]
	var tw := 0.0
	for e in it:
		tw += 22.0 + T.text_w(e[1], 13) + 20.0

	var x := p.x - tw * 0.5
	for e in it:
		if e[1] == "Senda":
			draw_line(Vector2(x, p.y - 4), Vector2(x + 16, p.y - 4), e[0], 3.0, true)
		elif e[1] == "Bosque" or e[1] == "Cumbre": # el mismo símbolo que en el mapa
			draw_colored_polygon(PackedVector2Array([Vector2(x + 2, p.y + 1), Vector2(x + 14, p.y + 1), Vector2(x + 8, p.y - 13)]), e[0])
			if e[1] == "Cumbre":
				draw_colored_polygon(PackedVector2Array([Vector2(x + 5.5, p.y - 6), Vector2(x + 10.5, p.y - 6), Vector2(x + 8, p.y - 13)]), Color("#f1ead8"))
		else:
			draw_rect(Rect2(x, p.y - 11, 16, 12), e[0])
			draw_rect(Rect2(x, p.y - 11, 16, 12), Color(0, 0, 0, 0.5), false, 1.0)
		T.text(self, e[1], Vector2(x + 22, p.y), 13, Color(T.TXT, 0.8))
		x += 22.0 + T.text_w(e[1], 13) + 20.0

## Parajes con nombre del Valle de la Puerta: [x, z, nombre, icono pintado en assets/ui/mapa/] (los mismos que da hud.gd place_name al pisarlos).
static func place_labels() -> Array:
	if not Terrain.valley:
		return []
	var TP = preload("res://landscape/trail_plan.gd")
	var out: Array = [[TP.OVERLOOK.x, TP.OVERLOOK.y, "Mirador del Pinar", "mirador"], [TP.CASCADE.x, TP.CASCADE.y, "Barranco del Agua", "barranco"],
		[TP.BEAR.x, TP.BEAR.y, "Ladera del oso", "oso"], [TP.PACK.x, TP.PACK.y, "Claro de la manada", "manada"]]
	var gate = preload("res://landscape/valley_portal.gd")
	if gate.enabled():
		out.append([gate.SITE.x, gate.SITE.y, "La Puerta", "puerta"])
	var lake = preload("res://landscape/valley_lake.gd")
	if lake.enabled():
		out.append([lake.BOUNDS.get_center().x, lake.BOUNDS.get_center().y, "Lago del Aliso", "lago"])
	var coast = preload("res://landscape/valley_coast.gd")
	if coast.enabled():
		out.append([coast.shoreline(500.0) - 30.0, 500.0, "Playa de Levante", "playa"])
	return out


func _big_map() -> void:
	var P = w.P
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.036, 0.022, 0.66))
	# solo la parte jugable del mundo (el valle no es cuadrado: antes salían franjas negras arriba y abajo)
	var hw := Vector2(Terrain.half_x(), Terrain.half_z())
	var sc := minf((vs.x - 160.0) / (hw.x * 2.0), minf(vs.y - 150.0, 860.0) / (hw.y * 2.0))
	var r := Rect2(vs * 0.5 - hw * sc, hw * 2.0 * sc)
	St.ornate_rect(self, r.grow(16), 0.0, 14.0, 1.0, true)
	var ms := Terrain.map_side()
	draw_texture_rect_region(tex, r, Rect2((Vector2(ms, ms) * 0.5 - hw) / cell, hw * 2.0 / cell))
	var o := r.position + hw * sc
	if Terrain.valley:
		_map_forest(o, sc)
		_map_peaks(o, sc)
	_map_age(r)
	for p in _poi_list():
		var q := o + Vector2(p[0], p[1]) * sc
		var mp := pic("res://assets/ui/mapa/%s.png" % p[4])
		if mp != null:
			draw_texture_rect(mp, Rect2(q - Vector2(17, 17), Vector2(34, 34)), false)
		elif p[3] == "s":
			draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), p[2])
		else:
			T.diamond(self, q, 5.0, Color(0, 0, 0, 0.6))
			T.diamond(self, q, 3.8, p[2])
	var c := o + Vector2(P.pos.x, P.pos.z) * sc
	var pj := pic("res://assets/ui/mapa/paraje.png")
	var taken: Array = [Rect2(c - Vector2(16, 16), Vector2(32, 32))] # el jugador también ocupa sitio
	var labs := place_labels()
	# dónde va el dibujo de cada paraje: si dos se pisan, se separan y un hilo los une a su sitio
	var at: Array = []
	for L in labs:
		at.append(o + Vector2(L[0], L[1]) * sc)
	for it in 8:
		for i in at.size():
			for j in range(i + 1, at.size()):
				var dd: Vector2 = at[j] - at[i]
				var need := (_lab_ic(labs[i]) + _lab_ic(labs[j])) * 0.5 + 10.0 # medallón con su aro y sombra
				if dd.length() < need:
					var dir := dd.normalized() if dd.length() > 0.5 else Vector2.DOWN
					at[i] -= dir * (need - dd.length()) * 0.5
					at[j] += dir * (need - dd.length()) * 0.5
	for li in labs.size():
		var L: Array = labs[li]
		var q0: Vector2 = o + Vector2(L[0], L[1]) * sc
		var q: Vector2 = at[li]
		labs[li] = [L[0], L[1], L[2], L[3], q] # los nombres se colocan junto al dibujo ya movido
		var ic := pic("res://assets/ui/mapa/%s.png" % L[3])
		var big_ic := _lab_ic(L)
		if q.distance_to(q0) > 3.0:
			draw_line(q0, q, Color(0.09, 0.064, 0.036, 0.85), 2.0, true)
			draw_circle(q0, 3.5, Color(T.GOLD, 0.95))
		if ic != null:
			_medallion(q, big_ic * 0.5, ic, L[3] == "oso")
		elif pj != null:
			draw_texture_rect(pj, Rect2(q - Vector2(14, 16), Vector2(28, 28)), false)
		else:
			draw_circle(q, 3.2, Color(0.114, 0.082, 0.046, 0.85))
			draw_circle(q, 2.0, T.GOLD)
		taken.append(Rect2(q - Vector2(big_ic, big_ic) * 0.42, Vector2(big_ic, big_ic) * 0.84))
	for L in labs: # nombres: arriba, debajo, a la derecha o a la izquierda, donde no pisen a otro
		var q: Vector2 = L[4]
		var tw := T.text_w(L[2], 14)
		var hs := _lab_ic(L) * 0.5
		var spots := [Vector2(-tw * 0.5, -hs - 24), Vector2(-tw * 0.5, hs + 2), Vector2(hs + 4, -10), Vector2(-tw - hs - 4, -10), Vector2(-tw * 0.5, -hs - 44), Vector2(-tw * 0.5, hs + 22)]
		var best := Rect2(q + spots[0], Vector2(tw, 20))
		for sp in spots:
			var rr := Rect2(q + sp, Vector2(tw, 20)).grow(2)
			rr.position.x = clampf(rr.position.x, r.position.x + 4, r.end.x - rr.size.x - 4)
			if not taken.any(func(t): return t.intersects(rr)):
				best = rr
				break
		taken.append(best)
		var pl := Rect2(best.position - Vector2(6, 0), best.size + Vector2(12, 0)) # cartela de pergamino oscuro bajo el nombre
		draw_rect(pl, Color(0.09, 0.064, 0.036, 0.62))
		draw_rect(pl, Color(T.GOLD_OLD, 0.55), false, 1.0)
		T.text(self, L[2], Vector2(best.get_center().x, best.position.y + 16), 14, Color("#f3e6c4"), 1)
	_map_rose(Vector2(r.end.x - 60, r.position.y + 74), 36.0)
	_map_scale(Vector2(r.position.x + 26, r.end.y - 26), sc)
	var hd := heading(P)
	var f := Vector2(sin(hd), -cos(hd))
	var s := Vector2(-f.y, f.x)
	var pul := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0) # halo que late: te encuentras de un vistazo
	draw_texture_rect(St.glow_tex(), Rect2(c - Vector2(34, 34), Vector2(68, 68)), false, Color(1.0, 0.86, 0.5, 0.35 + 0.3 * pul))
	draw_arc(c, 15.0 + 3.0 * pul, 0, TAU, 40, Color(T.GOLD, 0.8 - 0.4 * pul), 2.0, true)
	var ar := PackedVector2Array([c + f * 17, c - f * 11 + s * 11, c - f * 5, c - f * 11 - s * 11])
	draw_colored_polygon(ar, Color("#ffd97a"))
	ar.append(ar[0])
	draw_polyline(ar, Color(0.05, 0.036, 0.02, 0.95), 2.0, true)
	T.title(self, "Mapa", Vector2(vs.x * 0.5, r.position.y - 30), 26, T.GOLD, 1)
	var hp := Vector2(vs.x - 40, vs.y - 36)
	var kw := T.text_w("Esc", 14) + 14
	T.text(self, "Cerrar", hp, 16, T.TXT, 2)
	var kr := Rect2(hp.x - T.text_w("Cerrar", 16) - kw - 10, hp.y - 18, kw, 24)
	T.card(self, kr, Color(0.104, 0.075, 0.042, 0.7), T.GOLD_OLD, 5, 1.2)
	T.text(self, "Esc", Vector2(kr.get_center().x, hp.y - 1), 14, T.TXT, 1)
	# leyenda: solo lo que hay en esta planta (en el valle no hay campamentos ni guaridas)
	if Terrain.valley:
		_map_legend(Vector2(vs.x * 0.5, r.end.y + 34))
		return
	var leg: Array = []
	if not w.camps.is_empty():
		leg.append("◆ campamentos")
	if not w.lairs.is_empty():
		leg.append("◆ guaridas")
	if w.village != null or not w.get_meta("markets", []).is_empty():
		leg.append("■ aldeas y mercados")
	if not leg.is_empty():
		T.text(self, "   ".join(PackedStringArray(leg)), Vector2(vs.x * 0.5, r.end.y + 34), 13, Color(T.TXT, 0.7), 1)
