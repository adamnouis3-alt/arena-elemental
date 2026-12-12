## Plaza de inicio (2026-12-10): la gran plaza circular de piedra donde aparecen los jugadores, primera pieza de la
## ciudad de inicio. Aquí está la disposición (radio, monumento, farolas, bancos, jardineras, árboles, caminos) y lo que
## cuenta para la simulación: un suelo caminable a la altura de la plaza (Terrain.PLAZA_Y) hasta R y los círculos de
## choque. Lo dibuja scripts/game/town_plaza.gd con estas mismas tablas.
## No toca Terrain.height ni Terrain.PLAZA (las usa la generación del mundo y la prueba de paridad) ni tira de w.rnd:
## place(w) se llama después de generar, como Landmarks.
## Fase 2: anillo de casas entre R_HOUSES (dos filas mirando a la plaza con una calle en anillo entre ellas, LANE_R),
## tiendas con toldo y puestos de mercado a la entrada de los caminos. Sin casas en el agua, en laderas fuertes, junto a
## los cofres ni dentro de la aldea (VILLAGE). Las variantes salen de un RandomNumberGenerator propio (HOUSE_SEED).
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const R := 34.0 # radio de la plaza pavimentada (la del santuario era Terrain.PLAZA = 26)
const RIM := 1.2 # bordillo que baja hasta el terreno
const R_HOUSES := [40.0, 58.0] # anillo de las casas; la aldea queda a 72 m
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
const ROWS := [43.0, 54.6] # radio del centro de cada fila de casas
const LANE_R := 48.9 # calle en anillo entre las dos filas
const LANE_W := 3.8
const HOUSE_SEED := 515151
const VILLAGE := Vector2(55.3, 45.9) # aldea de las casitas (worldgen): no se toca
const VILLAGE_R := 27.0
const STALL_R := 37.6 # puestos de mercado a la entrada de cada camino
const STALL_SIDE := 5.6


## Casas: {x, z, yaw, w (frente), d (fondo), fl (pisos), y (suelo), lo (terreno más bajo), deg, row, v (semilla),
## shop}. El frente (+Z local) mira a la plaza. Igual en anfitrión e invitados (solo depende del terreno y los cofres).
static func houses(w = null) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = HOUSE_SEED
	var avoid := []
	if w != null:
		for c in w.chests:
			avoid.append(Vector2(float(c.x), float(c.z)))
	var out := []
	for row in ROWS.size():
		var rr: float = ROWS[row]
		for k in PATHS.size():
			var a0 := deg_to_rad(float(PATHS[k]))
			var a1 := deg_to_rad(float(PATHS[(k + 1) % PATHS.size()]))
			if a1 <= a0:
				a1 += TAU
			var clear := PATH_W * 0.5 + 1.7
			var s := a0 * rr + clear
			var s_end := a1 * rr - clear
			var first := true
			while true:
				var hw := rng.randf_range(5.2, 7.8)
				var hd := rng.randf_range(5.0, 6.0)
				var gap := rng.randf_range(1.1, 2.6)
				var v := rng.randi()
				var fl := 3 if rng.randf() < 0.35 else 2
				var shop := rng.randf() < 0.3
				if s + hw > s_end:
					break
				var deg := rad_to_deg((s + hw * 0.5) / rr)
				var last := s + hw + gap + 5.2 > s_end
				s += hw + gap
				var c := dir(deg) * rr
				var f := -dir(deg)
				var sd := Vector2(f.y, -f.x)
				var lo := INF
				var hi := -INF
				for u in [-0.5, 0.0, 0.5]:
					for t in [-0.5, 0.0, 0.5]:
						var q: Vector2 = c + sd * (float(u) * (hw + 0.6)) + f * (float(t) * (hd + 0.6))
						var g := Terrain.height(q.x, q.y)
						lo = minf(lo, g)
						hi = maxf(hi, g)
				if lo < 0.9 or hi - lo > 2.4 or c.distance_to(VILLAGE) < VILLAGE_R:
					continue
				var near := false
				for a in avoid:
					if c.distance_to(a) < 5.5 + hw * 0.5:
						near = true
				if near:
					continue
				out.append({"x": c.x, "z": c.y, "yaw": atan2(f.x, f.y), "w": hw, "d": hd, "fl": fl, "y": hi + 0.3, "lo": lo,
					"deg": deg, "row": row, "v": v, "shop": row == 0 and (shop or first or last)})
				first = false
	return out


## Puestos de mercado: a los dos lados de cada camino, justo fuera del bordillo. {x, z, yaw (mostrador hacia el camino), y}
static func stalls() -> Array:
	var out := []
	for deg in PATHS:
		var d := dir(deg)
		var sd := Vector2(d.y, -d.x)
		for s in [-1.0, 1.0]:
			var p: Vector2 = d * STALL_R + sd * (STALL_SIDE * float(s))
			var f: Vector2 = -sd * float(s) # el mostrador mira al camino
			var g := Terrain.height(p.x, p.y)
			if g < 0.9:
				continue
			out.append({"x": p.x, "z": p.y, "yaw": atan2(f.x, f.y), "y": maxf(g, Terrain.height(p.x + f.x, p.y + f.y))})
	return out


## Tramos de la calle en anillo (rumbos en grados, de a0 a a1) entre caminos, sin pisar los caminos radiales.
static func lane_arcs() -> Array:
	var out := []
	var half := rad_to_deg((PATH_W * 0.5 + 0.2) / LANE_R)
	for k in PATHS.size():
		var a0 := float(PATHS[k]) + half
		var a1 := float(PATHS[(k + 1) % PATHS.size()]) - half
		if a1 <= a0:
			a1 += 360.0
		out.append([a0, a1])
	return out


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
	var hs := houses(w)
	w.set_meta("town_houses", hs)
	for h in hs:
		var f := Vector2(sin(h.yaw), cos(h.yaw))
		var sd := Vector2(f.y, -f.x)
		var top: float = h.y + h.fl * 2.9 + 3.0
		var n := maxi(2, ceili(h.w / (h.d * 0.75)))
		for i in n: # círculos a lo largo del frente que cubren la planta
			var u: float = (float(i) / (n - 1) - 0.5) * (h.w - h.d * 0.6)
			cols.add_col_h(h.x + sd.x * u, h.z + sd.y * u, h.d * 0.5 + 0.1, top - h.lo, h.lo)
		for b in w.bushes: # sin arbustos dentro de las casas
			var dx: float = float(b.x) - h.x
			var dz: float = float(b.z) - h.z
			if absf(dx * sd.x + dz * sd.y) < h.w * 0.5 + 0.8 and absf(dx * f.x + dz * f.y) < h.d * 0.5 + 0.8:
				b.removed = true
	for st in stalls():
		cols.add_col_h(st.x, st.z, 1.35, 3.0, st.y)

