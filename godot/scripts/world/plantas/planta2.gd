## Planta 2: mapa básico con las ciudades japonesas de los tres clanes (norte, este y oeste).
## Mismo tamaño y mismo aspecto que la planta 1 (praderas, colores de suelo, árboles), sin mar, ríos, montes
## ni territorios de colores: solo un prado suave con las ciudades amuralladas (plantas/ciudades.gd) y
## árboles al estilo japonés (cerezos en flor, arces rojos y pinos; world_props.gd _trees).
## - height/temp: los llama terrain.gd cuando Terrain.planta == 2. tint: lo llama terrain_mesh.gd.
## - place(w): contenido extra de la planta, después de worldgen.gd. Usa su propio generador, nunca w.rnd.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

## Lado del mapa: el mismo que la planta 1 (terrain.gd S1)
const S_MAP := 640.0
const PLAZA := 26.0
const SEED := 20270202

## Ciudades de los clanes (plantas/ciudades.gd las llena): centro, semilado A del cuadrado amurallado, altura y
## del suelo (el terreno se aplana a esa altura), eje de las calles (0: a lo largo de X, 1: de Z) y semilla.
const CITIES := [
	{"clan": "norte", "ci": 0, "x": 0.0, "z": -170.0, "A": 68.5, "y": 5.0, "eje": 1, "sem": 101},
	{"clan": "este", "ci": 1, "x": 180.0, "z": 70.0, "A": 68.5, "y": 5.0, "eje": 0, "sem": 202},
	{"clan": "oeste", "ci": 3, "x": -180.0, "z": 70.0, "A": 68.5, "y": 5.0, "eje": 1, "sem": 303},
]
## de la muralla hacia fuera, el terreno vuelve a su altura en estos metros
const CITY_BLEND := 24.0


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


## Siempre templado: pradera, sin desierto ni tundra.
static func temp(x: float, z: float) -> float:
	return 0.05 + fbm(x / 160.0 + 1.3, z / 160.0 - 4.2, 3) * 0.1


## Prado suave de colinas bajas, llano en el centro (gólem del portal) y con el borde del mapa subido como en la
## planta 1 para que no se salga nadie; las ciudades, llanas dentro de la muralla.
static func height(x: float, z: float) -> float:
	var d := JS.hypot(x, z)
	var h := 4.0 + fbm(x / 150.0, z / 150.0) * 5.0 + fbm(x / 45.0 + 7.0, z / 45.0, 3) * 1.6
	h = JS.lerp_js(2.2, h, JS.smooth(28.0, 70.0, d))
	var e := maxf(absf(x), absf(z))
	h += JS.smooth(S_MAP / 2.0 - 70.0, S_MAP / 2.0 - 5.0, e) * 70.0
	for c in CITIES: # ciudades: llano dentro de la muralla y unos metros fuera
		var ce := city_out(c, x, z)
		if ce < CITY_BLEND + 6.0:
			h = JS.lerp_js(float(c.y), h, JS.smooth(6.0, 6.0 + CITY_BLEND, ce))
	return h


static func _lin(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()


## Color del suelo: el de la planta 1; solo las ciudades llevan tierra batida y grava clara en las plazas.
static func tint(c: Color, x: float, z: float, _h: float, _ny: float) -> Color:
	var cc := city_at(x, z, 3.0)
	if cc.is_empty():
		return c
	var v2 := fbm(x / 8.0, z / 8.0, 2)
	var road := _lin(0.8 + v2 * 0.05, 0.72 + v2 * 0.04, 0.58 + v2 * 0.03)
	var lu := (x - float(cc.x)) if int(cc.eje) == 0 else (z - float(cc.z))
	var lv := (z - float(cc.z)) if int(cc.eje) == 0 else (x - float(cc.x))
	if lu > -42.0 and lu < 24.0 and absf(lv) < 24.0: # plazas del castillo y del mercado (ciudades.gd)
		road = _lin(0.86 + v2 * 0.04, 0.83 + v2 * 0.04, 0.76 + v2 * 0.03)
	return c.lerp(road, 1.0 - JS.smooth(0.0, 3.0, city_out(cc, x, z)))


## Nombre de la ciudad en (x, z) para el HUD ("" fuera de las murallas).
static func region_name(x: float, z: float) -> String:
	var cc := city_at(x, z, 0.0)
	if cc.is_empty():
		return ""
	return "Ciudad del Clan del " + String(cc.clan).capitalize()


## Contenido propio de la planta 2, después de worldgen.gd. Vacío de momento: añadid aquí lo nuevo
## (capital, clanes, criaturas propias, jefes…) con `rr`, nunca con w.rnd.
## Planta 2 sin criaturas ni estructuras de la planta 1 (ruinas, guaridas, aldea, cofres, campamentos, túneles, gólems):
## solo quedan el paisaje, los árboles, las ciudades japonesas y el portal. Se llama justo después de generate().
## Los choques sin etiqueta son los de esas estructuras (árboles, rocas, arbustos y cactus llevan la suya).
static func strip(w) -> void:
	for arr in w.cols.grid.values():
		for q in arr:
			if q.get("t") == null:
				q.off = true
	w.ents.clear()
	w.ruins.clear()
	w.golem_spots.clear()
	w.lairs.clear()
	w.chests.clear()
	w.camps.clear()
	w.tunnels.clear()
	w.traps.clear()
	w.village = null
	w.spawning = false


static func place(w) -> void:
	var rr = JS.mulberry(SEED + 1)
	w.set_meta("planta2_rr", rr)
	# ciudades de los clanes (plantas/ciudades.gd): casas con interior, puentes; worldgen ya no puso nada dentro
	var C = load("res://scripts/world/plantas/ciudades.gd")
	for c in CITIES:
		C.place_city(w, c)
