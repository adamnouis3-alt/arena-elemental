## Planta 2: isla de los cuatro clanes, sacada del mapa dibujado (norte arriba = -Z, este = +X).
## Aquí trabaja quien hace la planta 2; la planta 1 (terrain.gd, worldgen.gd) no se toca desde aquí.
## - Norte: Clan del Norte, montañas nevadas (tundra).
## - Oeste: Clan del Oeste, llanuras doradas.
## - Este: Clan del Este, tierras rosadas.
## - Sur: Tierra Maldita, montes oscuros con vetas rojas.
## - Centro: la capital, donde se juntan los ríos (de momento, la plaza con el gólem del portal).
## Alrededor, mar con islotes. Por ahora solo cambian los biomas: terreno, ríos y colores del suelo.
## - height/temp: los llama terrain.gd cuando Terrain.planta == 2. tint: lo llama terrain_mesh.gd.
##   temp decide los biomas de juego como en la planta 1 (< -.26 tundra); aquí nunca hay desierto.
## - place(w): contenido extra de la planta, después de worldgen.gd. Usa su propio generador, nunca w.rnd.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

## Lado del mapa: el doble que la planta 1 (terrain.gd S), para que sobre isla libre alrededor de las ciudades.
## SC: el dibujo y las formas del terreno (montes, costa) están pensados a la escala de antes; se estiran SC veces.
const S_MAP := 1280.0
const SC := 2.0
const PLAZA := 26.0
const SEED := 20270202
## Del dibujo (943 × 953 px) al mundo: la capital del dibujo (475, 410) cae en el centro del mapa
const MAP_O := Vector2(475, 410)
const MAP_K := 0.58 * SC
## Costa de la isla grande, en píxeles del dibujo y en el sentido de las agujas del reloj desde el norte
const COAST := [[420, 15], [520, 20], [600, 55], [680, 120], [760, 170], [850, 240], [900, 310], [935, 420],
	[925, 520], [905, 620], [870, 665], [790, 690], [740, 745], [690, 805], [620, 860], [555, 930], [490, 945],
	[420, 905], [345, 865], [280, 805], [225, 760], [170, 720], [105, 680], [45, 600], [20, 520], [15, 420],
	[40, 340], [110, 295], [165, 245], [215, 195], [245, 135], [300, 75], [355, 35]]
## Islotes: centro y radio en píxeles
const ISLETS := [[70, 668, 40], [850, 770, 55], [790, 890, 45], [870, 950, 35]]
## Ríos (px), de las montañas del norte hacia el mar; ninguno pasa a menos de 60 px de la capital
const RIVERS := [
	[[468, 115], [445, 210], [420, 280], [395, 335], [368, 395], [300, 440], [220, 470], [150, 500], [60, 522], [-20, 540]],
	[[445, 210], [480, 265], [540, 320], [620, 375], [740, 368], [860, 330], [970, 318]],
	[[620, 375], [572, 455], [612, 540], [690, 600], [790, 640], [900, 690], [990, 720]],
	[[300, 440], [252, 520], [210, 610], [160, 700], [110, 790]],
]
## Centro (rumbo desde el norte, en radianes) de cada clan: norte, este, sur, oeste
const DIRS := [0.0, 1.66, PI, 4.8]

## Ciudades de los clanes (plantas/ciudades.gd las llena): centro, semilado A del cuadrado amurallado, altura y
## del suelo (el terreno se aplana a esa altura), eje de las calles (0: a lo largo de X, 1: de Z) y semilla.
## Los ríos las cruzan como canales, con puentes. ci: índice del clan en clans().
const CITIES := [
	{"clan": "norte", "ci": 0, "x": -100.0, "z": -180.0, "A": 68.5, "y": 5.5, "eje": 1, "sem": 101},
	{"clan": "este", "ci": 1, "x": 300.0, "z": 48.0, "A": 68.5, "y": 9.0, "eje": 0, "sem": 202},
	{"clan": "oeste", "ci": 3, "x": -280.0, "z": -56.0, "A": 68.5, "y": 6.6, "eje": 1, "sem": 303},
]
## de la muralla hacia fuera, el terreno vuelve a su altura en estos metros
const CITY_BLEND := 24.0

static var _coast_w := PackedVector2Array()
static var _rivers_w: Array = []


static func _w(px: float, py: float) -> Vector2:
	return Vector2((px - MAP_O.x) * MAP_K, (py - MAP_O.y) * MAP_K)


static func _prep() -> void:
	if _coast_w.size() > 0:
		return
	var cw := PackedVector2Array()
	for p in COAST:
		cw.append(_w(p[0], p[1]))
	var rv: Array = []
	for r in RIVERS:
		var a := PackedVector2Array()
		for p in r:
			a.append(_w(p[0], p[1]))
		rv.append(a)
	_rivers_w = rv
	_coast_w = cw # la última: _prep puede correr a la vez en el hilo del terreno y en el del mundo


## Ruido de valor como el de terrain.gd, pero desplazado: otra forma de mapa con la misma textura.
## Los mismos números que con JS.imul/i32/ushr, pero con enteros de 64 bits en módulo 2^32 (mucho más rápido:
## no hace falta imitar a JavaScript, la planta 2 no existe en el navegador).
static func _hash(i: int, j: int) -> float:
	var h := ((i + 9001) * 374761393 + (j - 4243) * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h) / 4294967296.0


static func _vn(x: float, y: float) -> float:
	var fi := floorf(x)
	var fj := floorf(y)
	var i := int(fi)
	var j := int(fj)
	var fx := x - fi
	var fy := y - fj
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(i, j)
	var b := _hash(i + 1, j)
	var c := _hash(i, j + 1)
	var d := _hash(i + 1, j + 1)
	return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2.0 - 1.0


static func fbm(x: float, y: float, o: int = 5) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for k in o:
		s += a * _vn(x * f + k * 17.3, y * f - k * 9.1)
		f *= 2.03
		a *= 0.5
	return s


static func _ridge(x: float, y: float) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for k in 4:
		s += a * (1.0 - absf(_vn(x * f + 31.0, y * f + 7.0)))
		f *= 2.1
		a *= 0.5
	return s


static func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Rejilla de distancias (cada DG metros) a la costa y a los ríos: height() las pide cientos de miles de veces
## y recorrer las líneas de la costa y de los ríos cada vez es lo que más tarda. Se calcula una vez.
const DG := 8.0
static var _dg_n := 0
static var _dg_coast := PackedFloat32Array()
static var _dg_river := PackedFloat32Array()


static func _prep_grid() -> void:
	if _dg_n > 0:
		return
	var n := int(S_MAP / DG) + 3
	var c := PackedFloat32Array()
	var r := PackedFloat32Array()
	c.resize(n * n)
	r.resize(n * n)
	for j in n:
		var z := -S_MAP / 2.0 - DG + j * DG
		for i in n:
			var x := -S_MAP / 2.0 - DG + i * DG
			c[j * n + i] = _coast_exact(x, z)
			r[j * n + i] = _river_exact(x, z)
	_dg_coast = c
	_dg_river = r
	_dg_n = n # la última: puede correr a la vez en el hilo del terreno y en el del mundo


## Valor de la rejilla en (x, z) (bilineal), o NAN fuera de ella.
static func _grid(a: PackedFloat32Array, x: float, z: float) -> float:
	var fx := (x + S_MAP / 2.0 + DG) / DG
	var fz := (z + S_MAP / 2.0 + DG) / DG
	var i := int(floorf(fx))
	var j := int(floorf(fz))
	if i < 0 or j < 0 or i >= _dg_n - 1 or j >= _dg_n - 1:
		return NAN
	var tx := fx - i
	var tz := fz - j
	var k := j * _dg_n + i
	return lerpf(lerpf(a[k], a[k + 1], tx), lerpf(a[k + _dg_n], a[k + _dg_n + 1], tx), tz)


## Distancia con signo a la costa (m): positiva tierra adentro. Incluye los islotes.
static func coast_d(x: float, z: float) -> float:
	_prep_grid()
	var g := _grid(_dg_coast, x, z)
	return g if not is_nan(g) else _coast_exact(x, z)


## Distancia (m) al río más cercano (exacta cerca de los ríos, donde se excava el cauce).
static func river_d(x: float, z: float) -> float:
	_prep_grid()
	var g := _grid(_dg_river, x, z)
	return g if not is_nan(g) and g > 24.0 else _river_exact(x, z)


static func _coast_exact(x: float, z: float) -> float:
	_prep()
	var p := Vector2(x, z)
	var dmin := 1e9
	var inside := false
	var n := _coast_w.size()
	for i in n:
		var a: Vector2 = _coast_w[i]
		var b: Vector2 = _coast_w[(i + 1) % n]
		dmin = minf(dmin, _seg_d(p, a, b))
		if (a.y > z) != (b.y > z) and x < a.x + (z - a.y) * (b.x - a.x) / (b.y - a.y):
			inside = not inside
	var sd := dmin if inside else -dmin
	for s in ISLETS:
		var c := _w(s[0], s[1])
		sd = maxf(sd, float(s[2]) * MAP_K - p.distance_to(c))
	return sd


static func _river_exact(x: float, z: float) -> float:
	_prep()
	var p := Vector2(x, z)
	var dmin := 1e9
	for r in _rivers_w:
		for i in r.size() - 1:
			dmin = minf(dmin, _seg_d(p, r[i], r[i + 1]))
	return dmin


## Peso de cada clan (norte, este, sur, oeste) según el rumbo desde la capital; suman 1.
static func clans(x: float, z: float) -> PackedFloat32Array:
	var b := atan2(x, -z) + fbm(x / (90.0 * SC) + 3.0, z / (90.0 * SC), 2) * 0.5 # bordes ondulados, no rectos
	var w := PackedFloat32Array([0, 0, 0, 0])
	var s := 0.0
	for i in 4:
		var c := maxf(0.0, cos(JS.wrap_a(b - DIRS[i])))
		w[i] = c * c * c
		s += w[i]
	for i in 4:
		w[i] /= maxf(s, 1e-6)
	return w


## Distancia (m) por fuera del cuadrado de la ciudad c (negativa dentro).
static func city_out(c: Dictionary, x: float, z: float) -> float:
	var dx := absf(x - float(c.x)) - float(c.A)
	var dz := absf(z - float(c.z)) - float(c.A)
	if dx <= 0.0 and dz <= 0.0:
		return maxf(dx, dz)
	return Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length()


## La ciudad que hay en (x, z) con un margen de m metros por fuera, o {}.
static func city_at(x: float, z: float, m: float = 0.0) -> Dictionary:
	for c in CITIES:
		if city_out(c, x, z) < m:
			return c
	return {}


static func in_city(x: float, z: float, m: float = 0.0) -> bool:
	return not city_at(x, z, m).is_empty()


## Frío en el norte (tundra a partir de unos 100 m de la capital); templado en el resto, sin desierto.
static func temp(x: float, z: float) -> float:
	var w := clans(x, z)
	var q := JS.hypot(x, z) / SC
	var t := 0.05 + fbm(x / (160.0 * SC) + 1.3, z / (160.0 * SC) - 4.2, 3) * 0.2 - w[0] * 0.85 * JS.smooth(30.0, 100.0, q)
	return minf(0.2, t)


static func height(x: float, z: float) -> float:
	# forma del mapa a la escala del dibujo (qx, qz); detalle, ciudades y ríos en metros de verdad
	var qx := x / SC
	var qz := z / SC
	var d := JS.hypot(qx, qz)
	var w := clans(x, z)
	var h := 4.0 + fbm(qx / 150.0, qz / 150.0) * 7.0
	var rg := maxf(0.0, _ridge(qx / 120.0, qz / 120.0) - 0.4)
	h += pow(rg, 1.4) * (w[0] * 230.0 * JS.smooth(80.0, 200.0, d) + w[2] * 120.0 * JS.smooth(60.0, 170.0, d) + w[1] * 30.0 * JS.smooth(70.0, 150.0, d) + w[3] * 10.0)
	h += w[0] * 45.0 * JS.smooth(90.0, 230.0, d) + w[2] * 18.0 * JS.smooth(70.0, 190.0, d) # macizos del norte y del sur
	h += w[1] * absf(fbm(qx / 60.0, qz / 60.0, 3)) * 6.0 # colinas del este
	h += fbm(x / 45.0 + 7.0, z / 45.0, 3) * 2.2 # relieve menudo (el mapa grande no queda liso)
	h -= w[3] * maxf(0.0, h - 6.0) * 0.5 # llanuras del oeste
	for c in CITIES: # ciudades: llano dentro de la muralla y unos metros fuera; los ríos se excavan después (canales)
		var e := city_out(c, x, z)
		if e < CITY_BLEND + 6.0:
			h = JS.lerp_js(float(c.y), h, JS.smooth(6.0, 6.0 + CITY_BLEND, e))
	# costa: mar alrededor de la isla y de los islotes
	var sd := coast_d(x, z) / SC + fbm(qx / 30.0, qz / 30.0, 2) * 6.0
	h = JS.lerp_js(-9.0, h, JS.smooth(-12.0, 30.0, sd))
	# ríos: cauce bajo el nivel del agua y orillas suaves (más anchas entre montañas)
	var rd := river_d(x, z) + fbm(x / 14.0, z / 14.0, 2) * 2.0
	h = JS.lerp_js(minf(h, -1.4), h, JS.smooth(3.0, 7.5 + maxf(0.0, h) * 0.12, rd))
	return JS.lerp_js(2.2, h, JS.smooth(28.0, 90.0, JS.hypot(x, z)))


static func _lin(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()


## Color del suelo de cada clan encima del de la planta 1 (terrain_mesh.gd color_at, antes del empedrado).
## El norte ya sale nevado por temp; aquí: oeste dorado, este rosado, sur ceniza morada con vetas rojas.
static func tint(c: Color, x: float, z: float, h: float, ny: float) -> Color:
	var cc := city_at(x, z, 3.0)
	if not cc.is_empty(): # ciudades: tierra batida en las calles; la plaza, de grava clara
		var v2 := fbm(x / 8.0, z / 8.0, 2)
		var road := _lin(0.8 + v2 * 0.05, 0.72 + v2 * 0.04, 0.58 + v2 * 0.03)
		var lu := (x - float(cc.x)) if int(cc.eje) == 0 else (z - float(cc.z))
		var lv := (z - float(cc.z)) if int(cc.eje) == 0 else (x - float(cc.x))
		if lu > -42.0 and lu < 24.0 and absf(lv) < 24.0: # plazas del castillo y del mercado (ciudades.gd)
			road = _lin(0.86 + v2 * 0.04, 0.83 + v2 * 0.04, 0.76 + v2 * 0.03)
		return c.lerp(road, 1.0 - JS.smooth(0.0, 3.0, city_out(cc, x, z)))
	var d := JS.hypot(x, z)
	var k := JS.smooth(40.0, 100.0, d / SC) * JS.smooth(0.6, 1.8, h) * (1.0 - (1.0 - JS.smooth(0.7, 0.84, ny)) * 0.6)
	if k <= 0.0:
		return c
	var w := clans(x, z)
	var v := fbm(x / 30.0, z / 30.0, 2)
	var gold := _lin(0.8 + v * 0.05, 0.64 + v * 0.05, 0.3)
	var pink := _lin(0.86, 0.6 + v * 0.05, 0.66 + v * 0.03)
	var curse := _lin(0.52 + v * 0.05, 0.43 + v * 0.04, 0.57 + v * 0.05).lerp(_lin(0.72, 0.26, 0.28), JS.smooth(0.22, 0.4, fbm(x / 25.0 + 50.0, z / 25.0, 3)) * 0.8)
	c = c.lerp(gold, w[3] * k * 0.85)
	c = c.lerp(pink, w[1] * k * 0.75)
	c = c.lerp(curse, w[2] * k * 0.85)
	return c


## Nombre de la región para el HUD ("" cerca de la capital).
static func region_name(x: float, z: float) -> String:
	if JS.hypot(x, z) < 110.0:
		return ""
	var w := clans(x, z)
	var best := 0
	for i in 4:
		if w[i] > w[best]:
			best = i
	return ["Territorio del Clan del Norte", "Territorio del Clan del Este", "Tierra Maldita", "Territorio del Clan del Oeste"][best]


## Contenido propio de la planta 2, después de worldgen.gd. Vacío de momento: añadid aquí lo nuevo
## (capital, clanes, criaturas propias, jefes…) con `rr`, nunca con w.rnd.
static func place(w) -> void:
	var rr = JS.mulberry(SEED + 1)
	w.set_meta("planta2_rr", rr)
	# ciudades de los clanes (plantas/ciudades.gd): casas con interior, puentes; worldgen ya no puso nada dentro
	var C = load("res://scripts/world/plantas/ciudades.gd")
	for c in CITIES:
		C.place_city(w, c)
