## Exact port of the reference terrain ("terreno (ruido)", mundo.html ~303-325).
## Pure static functions: usable headless and from any scene.
## Parity: tests/test_terrain.gd compares against data/parity_fixtures.json (values computed by
## node from the verbatim JS source via tools/extract_reference.mjs).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const S1 := 640.0 # lado del mapa de la planta 1 (el de la referencia)
const PLAZA := 26.0
const PLAZA_Y := 2.35
const Planta2 := preload("res://scripts/world/plantas/planta2.gd")

## Lado del mapa (m) y su mitad: cambian con la planta (la 2 es más grande, plantas/planta2.gd S_MAP).
static var S := S1
static var HALF := S1 / 2.0

## Planta (piso) del mundo que se está jugando (plantas.gd). La 1 es la del navegador y no cambia;
## las demás tienen su propio terreno en scripts/world/plantas/. Se fija antes de generar el mundo.
static var planta := 1:
	set(v):
		planta = v
		S = Planta2.S_MAP if v == 2 else S1
		HALF = S / 2.0


## Cuánto más ancho es el mapa que el de la planta 1 (1 en la planta 1): worldgen.gd reparte con esto.
static func map_k() -> float:
	return S / S1

const Valley:=preload("res://landscape/valley_data.gd")
static var valley:=false

static func half_x() -> float:
	return Valley.HALF_X if valley else HALF

static func half_z() -> float:
	return Valley.HALF_Z if valley else HALF

static func map_side() -> float:
	return Valley.SIZE.x if valley else S


## function hash(i,j){let h=(imul(i,374761393)+imul(j,668265263))|0;h=imul(h^(h>>>13),1274126177);h^=h>>>16;return(h>>>0)/4294967296}
## Same bits as the JS (only the low 32 bits matter): unsigned 32-bit values times constants below 2^31 fit in a
## 64-bit int, so imul / |0 / >>> become plain masks (performance: no helper calls; tests/test_terrain.gd parity).
const U32 := 0xFFFFFFFF


static func hash_ij(i: int, j: int) -> float:
	var h := ((i & U32) * 374761393 + (j & U32) * 668265263) & U32
	h = ((h ^ (h >> 13)) * 1274126177) & U32
	return float(h ^ (h >> 16)) / 4294967296.0


static func vnoise(x: float, y: float) -> float:
	var fi := floorf(x)
	var fj := floorf(y)
	var i := int(fi)
	var j := int(fj)
	var fx := x - fi
	var fy := y - fj
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fy * fy * (3.0 - 2.0 * fy)
	# the four corner hashes, inlined (hash_ij above)
	var iu := i & U32
	var i1 := (i + 1) & U32
	var hj := ((j & U32) * 668265263) & U32
	var hj1 := (((j + 1) & U32) * 668265263) & U32
	var hi := (iu * 374761393) & U32
	var hi1 := (i1 * 374761393) & U32
	var h := (hi + hj) & U32
	h = ((h ^ (h >> 13)) * 1274126177) & U32
	var a := float(h ^ (h >> 16)) / 4294967296.0
	h = (hi1 + hj) & U32
	h = ((h ^ (h >> 13)) * 1274126177) & U32
	var b := float(h ^ (h >> 16)) / 4294967296.0
	h = (hi + hj1) & U32
	h = ((h ^ (h >> 13)) * 1274126177) & U32
	var c := float(h ^ (h >> 16)) / 4294967296.0
	h = (hi1 + hj1) & U32
	h = ((h ^ (h >> 13)) * 1274126177) & U32
	var d := float(h ^ (h >> 16)) / 4294967296.0
	return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2.0 - 1.0


static func fbm(x: float, y: float, o: int = 5) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for k in o:
		s += a * vnoise(x * f + k * 17.3, y * f - k * 9.1)
		f *= 2.03
		a *= 0.5
	return s


static func ridge(x: float, y: float) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for k in 4:
		s += a * (1.0 - absf(vnoise(x * f + 31.0, y * f + 7.0)))
		f *= 2.1
		a *= 0.5
	return s


static func temp(x: float, z: float) -> float:
	if planta == 2:
		return Planta2.temp(x, z)
	return fbm(x / 280.0 + 3.1, z / 280.0 + 9.7, 3) * 1.7 + z / 1400.0


static func des_w(x: float, z: float) -> float:
	if valley: return 0.0
	return JS.smooth(0.16, 0.36, temp(x, z)) * JS.smooth(85.0, 140.0, JS.hypot(x, z))


static func sno_w(x: float, z: float) -> float:
	if valley: return 0.0
	return JS.smooth(-0.16, -0.36, temp(x, z)) * JS.smooth(85.0, 140.0, JS.hypot(x, z))


## 'pradera' | 'desierto' | 'tundra'
static func biome(x: float, z: float) -> String:
	if valley: return "pradera"
	var t := temp(x, z)
	var d := JS.hypot(x, z)
	if d < 100.0:
		return "pradera"
	if t > 0.26:
		return "desierto"
	if t < -0.26:
		return "tundra"
	return "pradera"


## Terrain height H(x,z).
static func height(x: float, z: float) -> float:
	if valley: return Valley.ground(x,z)
	if planta == 2:
		return Planta2.height(x, z)
	var d := JS.hypot(x, z)
	var dw := des_w(x, z)
	var h := fbm(x / 160.0, z / 160.0) * 16.0 + 6.0
	h += pow(maxf(0.0, ridge(x / 230.0, z / 230.0) - 0.42), 1.6) * 170.0 * JS.smooth(70.0, 200.0, d) * (1.0 - dw * 0.75)
	h -= JS.smooth(0.12, 0.32, fbm(x / 120.0 + 77.0, z / 120.0 - 31.0, 3)) * 16.0 * JS.smooth(55.0, 95.0, d) * (1.0 - dw)
	if dw > 0.0:
		h = JS.lerp_js(h, 6.0 + fbm(x / 60.0, z / 60.0, 3) * 5.0 + absf(sin(x / 19.0 + fbm(x / 90.0, z / 90.0, 2) * 4.0)) * 3.2, dw * 0.85)
	h = JS.lerp_js(2.2, h, JS.smooth(28.0, 70.0, d))
	var e := maxf(absf(x), absf(z))
	h += JS.smooth(HALF - 70.0, HALF - 5.0, e) * 70.0
	return h


## Terreno reservado (ciudades de la planta 2, plantas/planta2.gd): worldgen.gd no pone nada a menos de m metros.
## En la planta 1 siempre es false, así que su generación no cambia.
static func reserved(x: float, z: float, m: float) -> bool:
	return planta == 2 and Planta2.in_city(x, z, m)


## const ground=(x,z)=>Math.hypot(x,z)<PLAZA?PLAZA_Y:H(x,z)
static func ground(x: float, z: float) -> float:
	if valley: return Valley.ground(x,z)
	return PLAZA_Y if JS.hypot(x, z) < PLAZA else height(x, z)


static func slope_at(x: float, z: float) -> float:
	return JS.hypot(height(x + 0.6, z) - height(x - 0.6, z), height(x, z + 0.6) - height(x, z - 0.6)) / 1.2
