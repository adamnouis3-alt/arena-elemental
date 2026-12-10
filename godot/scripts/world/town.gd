## Plaza de inicio (2026-12-10): la gran plaza circular de piedra donde aparecen los jugadores, primera pieza de la
## ciudad de inicio. Aquí está la disposición (radio, monumento, farolas, bancos, jardineras, árboles, caminos) y lo que
## cuenta para la simulación: un suelo caminable a la altura de la plaza (Terrain.PLAZA_Y) hasta R y los círculos de
## choque. Lo dibuja scripts/game/town_plaza.gd con estas mismas tablas.
## No toca Terrain.height ni Terrain.PLAZA (las usa la generación del mundo y la prueba de paridad) ni tira de w.rnd:
## place(w) se llama después de generar, como Landmarks. Las casas irán después en el anillo de R_HOUSES.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const R := 34.0 # radio de la plaza pavimentada (la del santuario era Terrain.PLAZA = 26)
const RIM := 1.2 # bordillo que baja hasta el terreno
const R_HOUSES := [40.0, 56.0] # anillo libre para las casas (siguiente fase); la aldea queda a 72 m
const MON_R := 4.6 # monumento central (estrado, fuente y cristal)
const PATHS := [50.0, 140.0, 230.0, 320.0] # rumbos (grados, desde +Z hacia +X) de los caminos que salen de la plaza
const PATH_W := 5.0 # ancho de los caminos
const PATH_LEN := 58.0 # hasta dónde llegan (antes de la aldea, a 72 m por el rumbo 50)
const GAP := 9.0 # grados libres a cada lado de un camino (sin farolas ni jardineras)
const LAMP_R := 30.6
const LAMPS := 16
const BENCH_R := 28.2
const PLANTER_R := 31.8
const TREE_R := 31.6
const TREES := [5.0, 95.0, 185.0, 275.0]


## Rumbo (rad) → dirección en el suelo, con el mismo convenio que los pilares (x = sin, z = cos).
static func dir(deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(sin(a), cos(a))


## ¿Queda este rumbo (grados) junto a un camino?
static func near_path(deg: float, gap: float = GAP) -> bool:
	for p in PATHS:
		var d := fposmod(deg - float(p) + 180.0, 360.0) - 180.0
		if absf(d) < gap:
			return true
	return false


## Farolas del anillo exterior (rumbos en grados), sin tapar la entrada de los caminos.
static func lamps() -> Array:
	var out := []
	for i in LAMPS:
		var deg := (i + 0.5) * 360.0 / LAMPS
		if not near_path(deg, 6.0):
			out.append(deg)
	return out


## Bancos: entre farolas, mirando al centro; ni en los caminos ni delante de un pilar (rumbos 30 + 60·k a 21 m).
static func benches() -> Array:
	var out := []
	for i in LAMPS:
		var deg := i * 360.0 / LAMPS
		if near_path(deg) or i % 2 == 1:
			continue
		out.append(deg)
	return out


## Jardineras: a medio camino entre bancos, por fuera.
static func planters() -> Array:
	var out := []
	for i in LAMPS:
		var deg := i * 360.0 / LAMPS
		if near_path(deg) or i % 2 == 0:
			continue
		var t := false
		for tr in TREES:
			if absf(fposmod(deg - float(tr) + 180.0, 360.0) - 180.0) < 12.0:
				t = true
		if not t:
			out.append(deg)
	return out


## Suelo de la plaza: Terrain.PLAZA_Y dentro de R (fuera, el terreno). Para el suelo caminable (collision.gd surfs).
static func floor_h(x: float, z: float) -> float:
	return Terrain.PLAZA_Y if JS.hypot(x, z) < R + 0.3 else -1e9


static func place(w) -> void:
	if w.get_meta("town_placed", false):
		return
	w.set_meta("town_placed", true)
	var cols = w.cols
	cols.surfs.append({"x0": -R - 0.5, "x1": R + 0.5, "z0": -R - 0.5, "z1": R + 0.5, "h": floor_h, "town": true})
	var y := Terrain.PLAZA_Y
	cols.add_col_h(0.0, 0.0, MON_R, 9.0, y) # estrado, fuente y marco del cristal
	for deg in lamps():
		var p := dir(deg) * LAMP_R
		cols.add_col_h(p.x, p.y, 0.25, 4.6, y)
	for deg in benches():
		var c := dir(deg) * BENCH_R
		var t := Vector2(c.y, -c.x).normalized()
		for s in [-0.55, 0.55]:
			cols.add_col_h(c.x + t.x * s, c.y + t.y * s, 0.42, 0.9, y)
	for deg in planters():
		var p := dir(deg) * PLANTER_R
		cols.add_col_h(p.x, p.y, 0.85, 0.7, y)
	for deg in TREES:
		var p := dir(deg) * TREE_R
		cols.add_col_h(p.x, p.y, 1.5, 0.8, y) # el arriate; el tronco va dentro
	for deg in PATHS:
		for s in [-1.0, 1.0]: # mástiles de los estandartes a los lados de cada camino
			var p := dir(deg + s * 5.2) * (R - 0.8)
			cols.add_col_h(p.x, p.y, 0.2, 6.0, y)

