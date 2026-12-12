## Ciudades de los clanes en la planta 2 (simulación). Las casas con interior salen de Blender
## (artwork/edificios/scripts/exportar_godot.py): un glTF por clan y variante y, en assets/ciudades/casas.json,
## la colisión de cada variante ya en coordenadas de Godot (el frente de la casa mira a +Z).
## Cada casa colocada es {v: variante, clan, x, z, y: suelo de la calle, rot: 0-3 (giros de 90°)}.
## Pone sus muros (cajas), suelos y escaleras (superficies) en la rejilla de ciudad de collision.gd.
## Solo datos y colisión: lo que se ve está en game/ciudad_visual.gd. Nunca usa w.rnd.
extends RefCounted

const CASAS := "res://assets/ciudades/casas.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(CASAS):
		var d = JSON.parse_string(FileAccess.get_file_as_string(CASAS))
		_data = d if d is Dictionary else {}
	return _data


static func list(w) -> Array:
	return w.get_meta("ciudad_casas", []) if w != null else []


## Giro de 90° en 90° alrededor de Y (como Node3D.rotation.y = k·π/2): de la casa al mundo.
static func rot(k: int, x: float, z: float) -> Vector2:
	match k & 3:
		1:
			return Vector2(z, -x)
		2:
			return Vector2(-x, -z)
		3:
			return Vector2(-z, x)
	return Vector2(x, z)


## Del mundo (relativo al centro de la casa) a la casa.
static func unrot(k: int, x: float, z: float) -> Vector2:
	return rot((4 - k) & 3, x, z)


## Rectángulo de la casa (x0..x1, z0..z1) en el mundo: [x0, x1, z0, z1].
static func rect(c: Dictionary, x0: float, x1: float, z0: float, z1: float) -> Array:
	var k := int(c.rot)
	var a := rot(k, x0, z0)
	var b := rot(k, x1, z1)
	return [float(c.x) + minf(a.x, b.x), float(c.x) + maxf(a.x, b.x), float(c.z) + minf(a.y, b.y), float(c.z) + maxf(a.y, b.y)]


## Un punto de la variante (mercader…) en el mundo, o null si no lo tiene.
static func point(c: Dictionary, nombre: String):
	var p = data().get(String(c.v), {}).get("puntos", {}).get(nombre)
	if p == null:
		return null
	var q := rot(int(c.rot), float(p[0]), float(p[2]))
	return Vector3(float(c.x) + q.x, float(c.y) + float(p[1]), float(c.z) + q.y)


# ---------------- trazado de una ciudad ----------------
# En coordenadas de la ciudad: u a lo largo de las calles, v de través (planta2.gd CITIES "eje" dice cuál es X).
# v: avenida |v| < AV · hilera 0 (mira a la avenida) · hilera 1 (mira a la calle) · calle · hilera 2 · hilera 3 ·
#    calle de la muralla · muralla (A + 2). Simétrico en ±v.
# u: castillo en el centro (|u| < CASTLE_U) y, hacia -u, la plaza del mercado (hasta MARKET_U) · callejones
#    LANES · muralla. Puertas en los cuatro lados, al final de las avenidas; torreones en las esquinas.
const AV := 4.0
const CASTLE_U := 24.0 # plaza del castillo: |u| < 24 y |v| < 24
const MARKET_U := 42.0 # la plaza del mercado va de -MARKET_U a -CASTLE_U
const LANES := [[29.0, 33.0], [50.0, 54.0]]
const BANDS := [[4.0, 17.0, -1], [17.0, 30.0, 1], [36.0, 49.0, -1], [49.0, 62.0, 1]] # [v0, v1, hacia dónde mira el frente]
const STREETS := [[-AV, AV], [30.0, 36.0], [-36.0, -30.0], [62.0, 67.5], [-67.5, -62.0]] # tramos de v que son calle
const SHOPS := ["tienda_a", "tienda_b", "tienda_c", "posada_a", "tienda_a", "tienda_c"]
const HOMES := ["casa_a", "casa_b", "casa_c", "kura_a", "casa_a", "tienda_b", "casa_c"]
const FRONT := 0.3 # el frente, a esta distancia del borde de la calle
const WALL_L := 12.0 # tramo de muralla (exportar_godot.py LM)

static var _ext := {}


## Huella de la variante en la casa: [x0, x1, z0, z1] (de sus cajas).
static func ext(v: String) -> Array:
	if not _ext.has(v):
		var e := [1e9, -1e9, 1e9, -1e9]
		for b in data().get(v, {}).get("cajas", []):
			e = [minf(e[0], float(b.x0)), maxf(e[1], float(b.x1)), minf(e[2], float(b.z0)), maxf(e[3], float(b.z1))]
		_ext[v] = e
	return _ext[v]


## De la ciudad (u, v) al mundo.
static func city_xz(c: Dictionary, u: float, v: float) -> Vector2:
	return Vector2(float(c.x) + u, float(c.z) + v) if int(c.eje) == 0 else Vector2(float(c.x) + v, float(c.z) + u)


## Dirección del mundo (x, z) del eje "u" o "v" de la ciudad, con signo s.
static func city_dir(c: Dictionary, axis: String, s: float) -> Vector2:
	var along_x := (axis == "u") == (int(c.eje) == 0)
	return Vector2(s, 0) if along_x else Vector2(0, s)


## Giro (0-3) para que el frente de la pieza (+Z de la casa) mire hacia d.
static func rot_to(d: Vector2) -> int:
	for k in 4:
		if rot(k, 0, 1).is_equal_approx(d):
			return k
	return 0


## Giro de una casa cuyo frente mira hacia s·v.
static func city_rot(c: Dictionary, s: int) -> int:
	return rot_to(city_dir(c, "v", s))


## ¿Está todo el rectángulo (u0..u1, v0..v1) en suelo llano de la ciudad (sin canal)?
static func _dry(c: Dictionary, u0: float, u1: float, v0: float, v1: float) -> bool:
	var T = load("res://scripts/world/terrain.gd")
	for i in 5:
		for j in 5:
			var p := city_xz(c, lerpf(u0 - 0.8, u1 + 0.8, i / 4.0), lerpf(v0 - 0.8, v1 + 0.8, j / 4.0))
			if T.height(p.x, p.y) < float(c.y) - 0.05:
				return false
	return true


## Una pieza en (u, v) mirando a d (dirección del mundo); null si cae en un canal (y se comprueba).
static func _item(c: Dictionary, v: String, u: float, vv: float, d: Vector2, check := true):
	if check:
		var e := ext(v)
		var r := maxf(maxf(absf(e[0]), absf(e[1])), maxf(absf(e[2]), absf(e[3])))
		if not _dry(c, u - r, u + r, vv - r, vv + r):
			return null
	var p := city_xz(c, u, vv)
	return {"v": v, "clan": String(c.clan), "x": p.x, "z": p.y, "y": float(c.y), "rot": rot_to(d)}


## Tramos de u con casas en la hilera bi, del lado su.
static func _segs(c: Dictionary, bi: int, su: int) -> Array:
	var end := float(c.A) - 1.5
	if bi < 2:
		var start := CASTLE_U if su > 0 else MARKET_U
		return [[start, LANES[1][0]], [LANES[1][1], end]]
	return [[AV, LANES[0][0]], [LANES[0][1], LANES[1][0]], [LANES[1][1], end]]


## Casas de la ciudad c: [{v, clan, x, z, y, rot}]. Determinista (semilla de la ciudad), nunca w.rnd.
static func layout(c: Dictionary) -> Array:
	var JS = load("res://scripts/core/jsmath.gd")
	var rr = JS.mulberry(int(c.sem))
	var out: Array = []
	for sv in [1, -1]:
		for bi in BANDS.size():
			var B: Array = BANDS[bi]
			var face: int = int(B[2]) * sv
			var vb0: float = float(B[0]) * sv
			var vb1: float = float(B[1]) * sv
			var lo := minf(vb0, vb1)
			var hi := maxf(vb0, vb1)
			var pool: Array = SHOPS if bi == 0 or (bi == 2 and rr.next() < 0.5) else HOMES
			for su in [1, -1]:
				for sg in _segs(c, bi, su):
					var u := float(sg[0])
					while u < float(sg[1]) - 4.0:
						if rr.next() < 0.06: # huerto, pozo o callejón
							u += 2.5 + rr.next() * 2.0
							continue
						var v: String = pool[int(rr.next() * pool.size())]
						var e := ext(v)
						var wd: float = e[1] - e[0]
						var dp: float = e[3] - e[2]
						if u + wd > float(sg[1]) or dp > hi - lo - FRONT:
							v = "casa_b" # la más pequeña
							e = ext(v)
							wd = e[1] - e[0]
							if u + wd > float(sg[1]):
								break
						# el frente (e[3]) en la calle: hi - FRONT si mira a +v, lo + FRONT si mira a -v
						var vc: float = (hi - FRONT - e[3]) if face > 0 else (lo + FRONT + e[3])
						var uc: float = (u + wd / 2.0) * su
						var a0: float = uc - wd / 2.0
						var a1: float = uc + wd / 2.0
						var b0: float = vc + e[2] if face > 0 else vc - e[3]
						var b1: float = vc + e[3] if face > 0 else vc - e[2]
						if _dry(c, a0, a1, b0, b1):
							var p := city_xz(c, uc, vc)
							out.append({"v": v, "clan": String(c.clan), "x": p.x, "z": p.y, "y": float(c.y), "rot": city_rot(c, face)})
						u += wd + 0.5 + rr.next() * 0.5
	return out + pieces(c)


## Muralla, puertas, torreones, castillo, mercado y faroles de la ciudad c (como casas: {v, clan, x, z, y, rot}).
static func pieces(c: Dictionary) -> Array:
	var out: Array = []
	var W := float(c.A) + 2.0 # eje de la muralla
	var add := func(it) -> void:
		if it != null:
			out.append(it)
	for axis in ["u", "v"]:
		for s in [1.0, -1.0]:
			var d := city_dir(c, axis, s) # hacia fuera
			var t := 0.0
			while t <= W - 6.0:
				for sg in ([1.0] if t == 0.0 else [1.0, -1.0]):
					var uu: float = s * W if axis == "u" else t * sg
					var vv: float = t * sg if axis == "u" else s * W
					add.call(_item(c, "puerta" if t == 0.0 else "muralla", uu, vv, d, false))
				t += WALL_L
	for su in [1.0, -1.0]:
		for sv in [1.0, -1.0]:
			# torreón: su lado de fuera es -X y +Z de la pieza
			var want := [city_dir(c, "u", su), city_dir(c, "v", sv)]
			for k in 4:
				var a := rot(k, -1, 0)
				var b := rot(k, 0, 1)
				if (a.is_equal_approx(want[0]) or a.is_equal_approx(want[1])) and (b.is_equal_approx(want[0]) or b.is_equal_approx(want[1])):
					var p := city_xz(c, su * W, sv * W)
					out.append({"v": "torre", "clan": String(c.clan), "x": p.x, "z": p.y, "y": float(c.y), "rot": k})
					break
	# castillo en el centro, con la escalera hacia la puerta de +u (su huella va de -14,5 a +21,2 en su eje)
	add.call(_item(c, "castillo", -3.37, 0.0, city_dir(c, "u", 1), false))
	for sv in [1.0, -1.0]:
		add.call(_item(c, "toro", 21.5, 3.6 * sv, city_dir(c, "u", 1)))
		add.call(_item(c, "estandarte", 21.0, 20.0 * sv, city_dir(c, "u", 1)))
		add.call(_item(c, "estandarte", -21.0, 20.0 * sv, city_dir(c, "u", -1)))
	# plaza del mercado (de -MARKET_U a -CASTLE_U): puestos a los dos lados del paso, pozo, tablón, carro y torii
	for sv in [1.0, -1.0]:
		for u in [-23.5, -29.5, -35.5]:
			add.call(_item(c, "puesto", u, 10.0 * sv, city_dir(c, "v", -sv)))
	add.call(_item(c, "pozo", -38.5, 18.0, city_dir(c, "v", -1)))
	add.call(_item(c, "tablon", -21.5, -19.5, city_dir(c, "v", 1)))
	add.call(_item(c, "carro", -38.5, -18.0, city_dir(c, "u", 1)))
	add.call(_item(c, "torii", -44.5, 0.0, city_dir(c, "u", -1)))
	# faroles: en la avenida, la calle transversal y las calles
	var lamp := []
	for u in [27.0, 40.0, 47.0, 58.0, 65.0]:
		for sg in [1.0, -1.0]:
			for sv in [1.0, -1.0]:
				if sg > 0 or u > MARKET_U + 3.0: # en la avenida (no dentro del mercado)
					lamp.append([u * sg, 3.6 * sv])
				lamp.append([3.6 * sv, u * sg]) # en la calle transversal
	for u in [16.0, 42.0, 60.0]:
		for su in [1.0, -1.0]:
			for sv in [1.0, -1.0]:
				lamp.append([u * su, 33.0 * sv])
				lamp.append([u * su, 64.8 * sv])
	for q in lamp:
		add.call(_item(c, "farol", q[0], q[1], city_dir(c, "u", 1)))
	return out


## Puentes: donde una calle cruza un canal. [{x0, x1, z0, z1 (mundo), y, eje_largo: 0 = el puente va a lo largo de X}]
static func bridges(c: Dictionary) -> Array:
	var T = load("res://scripts/world/terrain.gd")
	var out: Array = []
	var A := float(c.A)
	var y := float(c.y)
	# calles a lo largo de u (|v| en STREETS) y de través (la avenida |u| < AV y los callejones)
	var runs: Array = []
	for s in STREETS:
		runs.append({"along": "u", "a": float(s[0]), "b": float(s[1])})
	for s in [[-AV, AV]] + LANES + LANES.map(func(l): return [-float(l[1]), -float(l[0])]):
		runs.append({"along": "v", "a": float(s[0]), "b": float(s[1])})
	for r in runs:
		var mid := (float(r.a) + float(r.b)) / 2.0
		var t := -A
		var start := -1e9
		while t <= A + 0.01:
			var p := city_xz(c, t, mid) if r.along == "u" else city_xz(c, mid, t)
			var wet: bool = T.height(p.x, p.y) < y - 0.05
			if wet and start < -1e8:
				start = t
			if (not wet or t >= A) and start > -1e8:
				var t0 := maxf(-A, start - 1.5)
				var t1 := minf(A, t + 1.0)
				var q0: Vector2
				var q1: Vector2
				if r.along == "u":
					q0 = city_xz(c, t0, float(r.a))
					q1 = city_xz(c, t1, float(r.b))
				else:
					q0 = city_xz(c, float(r.a), t0)
					q1 = city_xz(c, float(r.b), t1)
				var along_x: bool = (r.along == "u") == (int(c.eje) == 0)
				out.append({"x0": minf(q0.x, q1.x), "x1": maxf(q0.x, q1.x), "z0": minf(q0.y, q1.y), "z1": maxf(q0.y, q1.y), "y": y + 0.12, "lx": along_x})
				start = -1e9
			t += 0.5
	return out


## Pone la ciudad c en el mundo: casas, puentes (suelo y barandillas).
static func place_city(w, c: Dictionary) -> int:
	var n := 0
	for h in layout(c):
		if place_house(w, h):
			n += 1
	var all: Array = w.get_meta("ciudad_puentes", [])
	for b in bridges(c):
		var hy: float = b.y
		w.cols.add_city_surf({"x0": b.x0, "x1": b.x1, "z0": b.z0, "z1": b.z1, "h": func(_x: float, _z: float) -> float: return hy})
		# barandillas a los lados largos
		if b.lx:
			w.cols.add_city_box({"x0": b.x0, "x1": b.x1, "z0": b.z0, "z1": b.z0 + 0.15, "y0": hy, "y1": hy + 1.0})
			w.cols.add_city_box({"x0": b.x0, "x1": b.x1, "z0": b.z1 - 0.15, "z1": b.z1, "y0": hy, "y1": hy + 1.0})
		else:
			w.cols.add_city_box({"x0": b.x0, "x1": b.x0 + 0.15, "z0": b.z0, "z1": b.z1, "y0": hy, "y1": hy + 1.0})
			w.cols.add_city_box({"x0": b.x1 - 0.15, "x1": b.x1, "z0": b.z0, "z1": b.z1, "y0": hy, "y1": hy + 1.0})
		b["clan"] = String(c.clan)
		all.append(b)
	w.set_meta("ciudad_puentes", all)
	return n


## Coloca una casa: su colisión entra en w.cols y la casa en la lista. false si la variante no existe.
static func place_house(w, c: Dictionary) -> bool:
	var D: Dictionary = data().get(String(c.v), {})
	if D.is_empty():
		return false
	var k := int(c.rot)
	var ox := float(c.x)
	var oz := float(c.z)
	var y0 := float(c.y)
	for b in D.cajas:
		var r := rect(c, float(b.x0), float(b.x1), float(b.z0), float(b.z1))
		w.cols.add_city_box({"x0": r[0], "x1": r[1], "z0": r[2], "z1": r[3], "y0": y0 + float(b.y0), "y1": y0 + float(b.y1)})
	for s in D.suelos:
		var r := rect(c, float(s.x0), float(s.x1), float(s.z0), float(s.z1))
		var hy := y0 + float(s.y)
		w.cols.add_city_surf({"x0": r[0], "x1": r[1], "z0": r[2], "z1": r[3], "h": func(_x: float, _z: float) -> float: return hy})
	for s in D.rampas:
		# rampa: la altura va de h0 (en z0 de la casa) a h1 (en z1)
		var r := rect(c, float(s.x0), float(s.x1), float(s.z0), float(s.z1))
		var lz0 := float(s.z0)
		var lz1 := float(s.z1)
		var h0 := y0 + float(s.h0)
		var h1 := y0 + float(s.h1)
		w.cols.add_city_surf({"x0": r[0], "x1": r[1], "z0": r[2], "z1": r[3], "h": func(x: float, z: float) -> float:
			var l := unrot(k, x - ox, z - oz)
			return lerpf(h0, h1, clampf((l.y - lz0) / (lz1 - lz0), 0.0, 1.0))})
	var all: Array = list(w)
	all.append(c)
	w.set_meta("ciudad_casas", all)
	return true
