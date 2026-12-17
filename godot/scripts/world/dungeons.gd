## Mazmorras (petición del usuario, no están en la referencia): cinco mazmorras subterráneas con entrada
## visible en una ladera (boca de cueva, puerta de cripta, pozo de mina, escalinata de catacumbas). Datos puros,
## sin nodos y SIN tiradas de w.rnd: cada mazmorra usa su propio Mulberry (semilla del mundo + índice), así que
## anfitrión e invitados generan exactamente la misma planta. place(w) se llama UNA vez tras worldgen,
## civs_gen, Landmarks.place y DragonLair.place (main.gd _build_world).
##
## Planta: rejilla N x N de celdas de C metros bajo el terreno (y0 = suelo más bajo sobre la planta - DEPTH).
## Salas rectangulares (inicio, normales, llave, tesoro, jefe) unidas por pasillos en L; cada sala tiene un
## nivel (0, -2, -4 m…) y los pasillos que unen niveles distintos llevan una celda de escalera (rampa). La sala
## del jefe es una hoja del árbol y solo se entra por la PUERTA CERRADA (se abre con la llave de la sala de la
## llave). Trampas: pinchos (celdas de pasillo) y placas de presión que sueltan rocas.
## Colisión: collision.gd tiene "cuevas" (caves): dentro de su caja y por debajo de su techo el terreno y los
## círculos de superficie se ignoran; el suelo, las paredes (celdas macizas y bordes intransitables) y los
## pilares salen de aquí (floor_y, push, blocked). Así la superficie de encima queda intacta.
## Registros en w.get_meta("dungeons"); no se guardan (cada carga / invitado los reconstruye). El estado
## (cofres, llave, puerta, jefe, descubierta) vive en dungeon_sim.gd y sí se guarda.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Worldgen := preload("res://scripts/world/worldgen.gd")

const SEED := 20261204 # semilla del mundo (World.WORLD_SEED); cada mazmorra la mezcla con su índice
const N := 16 # celdas por lado
const C := 4.0 # metros por celda
const DEPTH := 15.0 # metros de roca entre el suelo más bajo de encima y el nivel 0
const TOP := 8.5 # techo de la "cueva" de colisión sobre y0
const STEP := 2.0 # desnivel entre salas
const CEIL_ROOM := 5.0
const CEIL_BOSS := 7.0
const CEIL_COR := 3.6
const WALL_TH := 0.12 # medio grosor de los bordes intransitables entre dos celdas de suelo
const PASS_DH := 0.6
const DI := [1, -1, 0, 0]
const DJ := [0, 0, 1, -1]
const OPP := [1, 0, 3, 2]

const SPIDER_THEME := {"k": "arana", "n": "Guarida de la Araña", "lvl": 14, "d0": 100.0, "d1": 245.0, "ent": "telarana", "rooms": 8,
	"mobs": [["arana", 6]], "boss": "arana", "bn": "Reina Araña", "brar": 6, "drop": "colmillo_reina"}

## Temas, en orden de colocación (índice = id de la mazmorra). mobs: [kind, peso]; boss: kind existente
## (sin flag boss del MOB: lo mueve dungeon_sim.gd); drop: objeto único (dungeon_data.gd).
const THEMES := [
	{"k": "cueva", "n": "Cueva del Eco", "lvl": 6, "d0": 70.0, "d1": 190.0, "ent": "cueva", "rooms": 7,
		"mobs": [["lobo", 3], ["oso", 1], ["arana", 2]], "boss": "oso", "bn": "Gran Oso del Eco", "brar": 5, "drop": "baculo_eco"},
	{"k": "mina", "n": "Mina Abandonada", "lvl": 10, "d0": 90.0, "d1": 215.0, "ent": "mina", "rooms": 8,
		"mobs": [["gob_gue", 3], ["gob_exp", 2], ["gob_arq", 1], ["orco", 1]], "boss": "orco_jefe", "bn": "El Capataz de Hierro", "brar": 5, "drop": "hacha_capataz"},
	SPIDER_THEME,
	{"k": "cripta", "n": "Cripta de los Olvidados", "lvl": 18, "d0": 115.0, "d1": 275.0, "ent": "cripta", "rooms": 9,
		"mobs": [["espectro", 4], ["caballero_espectral", 1]], "boss": "caballero_espectral", "bn": "El Rey Olvidado", "brar": 5, "drop": "hoja_olvido"},
	{"k": "ceniza", "n": "Catacumbas de Ceniza", "lvl": 24, "d0": 130.0, "d1": 290.0, "ent": "catacumbas", "rooms": 9,
		"mobs": [["espectro", 3], ["arana", 2], ["orco", 1]], "boss": "arana", "bn": "Araña de Ceniza", "brar": 6, "drop": "coraza_ceniza"},
]
const ENT_CLEAR := 26.0 # distancia libre de la entrada a cualquier punto de interés (+ su radio)
const ENT_APART := 95.0 # entre entradas
const BB_APART := 10.0 # entre plantas


# ---------------- registro ----------------
## Coloca las mazmorras una vez y devuelve la lista. Sin tiradas de w.rnd.
static func place(w) -> Array:
	if w.has_meta("dungeons"):
		return w.get_meta("dungeons")
	var lst: Array = []
	w.set_meta("dungeons", lst)
	var hg = Landmarks.HeightGrid.new()
	var poi := _pois(w)
	var dens := _tree_density(w)
	var cand := _candidates(hg)
	for ti in THEMES.size():
		var D := _place_one(w, ti, cand, hg, poi, dens, lst)
		if D.is_empty():
			push_warning("dungeons: no hay sitio para %s" % THEMES[ti].n)
			continue
		lst.append(D)
		_install(w, D)
	var Sim = load("res://scripts/sim/dungeon_sim.gd") # tablón, altares y tesoros: también deterministas
	Sim.board(w)
	Sim.altars(w)
	Sim.map_spots(w)
	return lst


## Colocación de una sola mazmorra en un punto diseñado, sin generar la región original.
static func install_anchored(w, template: int, id: int, site: Vector2, into: Vector2, hg, theme: Dictionary) -> Dictionary:
	var placed: Array = list(w)
	var trial := [site.x,site.y,T.height(site.x,site.y),0.,into.x,into.y]
	for attempt in range(40):
		var D := _try_site(w,template,trial,attempt,hg,placed,theme)
		if D.is_empty(): continue
		D.i = id
		placed.append(D)
		w.set_meta("dungeons",placed)
		_install(w,D)
		return D
	return {}


static func list(w) -> Array:
	if w == null or not w.has_meta("dungeons"):
		return []
	return w.get_meta("dungeons")


static func by_id(w, i: int) -> Dictionary:
	for D in list(w):
		if int(D.i) == i:
			return D
	return {}


## La mazmorra cuyo interior contiene p (caja + por debajo del techo), o {}.
static func at(w, p: Vector3) -> Dictionary:
	for D in list(w):
		if inside(D, p):
			return D
	return {}


static func inside(D: Dictionary, p: Vector3) -> bool:
	return p.x >= float(D.ox) and p.x <= float(D.ox) + N * C and p.z >= float(D.oz) and p.z <= float(D.oz) + N * C \
		and p.y < float(D.y0) + TOP and p.y > float(D.y0) - 40.0


# ---------------- sitios ----------------
static func _pois(w) -> Array:
	var out: Array = Landmarks.pois(w)
	for L in Landmarks.list(w):
		out.append([float(L.x), float(L.z), float(L.out) + 20.0, true])
	for L in w.lairs:
		out.append([float(L.x), float(L.z), 34.0, false])
	out.append([0.0, 0.0, T.PLAZA + 30.0, true])
	return out


## Árboles por celda de 16 m (la guarida de la araña prefiere el bosque).
static func _tree_density(w) -> Dictionary:
	var d := {}
	for t in w.trees:
		if t.removed:
			continue
		var k := Vector2i(int(floorf(float(t.x) / 16.0)), int(floorf(float(t.z) / 16.0)))
		d[k] = int(d.get(k, 0)) + 1
	return d


static func _density_at(dens: Dictionary, x: float, z: float) -> int:
	var n := 0
	var ci := int(floorf(x / 16.0))
	var cj := int(floorf(z / 16.0))
	for a in range(-1, 2):
		for b in range(-1, 2):
			n += int(dens.get(Vector2i(ci + a, cj + b), 0))
	return n


## Puntos de ladera en una retícula de 6 m: [x, z, h, slope, ux, uz] (u = dirección cuesta arriba).
static func _candidates(hg) -> Array:
	var out: Array = []
	var lim := T.HALF - 46.0
	var x := -lim
	while x <= lim:
		var z := -lim
		while z <= lim:
			var h: float = hg.at(x, z)
			if h > 3.0 and h < 40.0:
				var gx: float = hg.at(x + 2.0, z) - hg.at(x - 2.0, z)
				var gz: float = hg.at(x, z + 2.0) - hg.at(x, z - 2.0)
				var sl := JS.hypot(gx, gz) / 4.0
				if sl > 0.2 and sl < 1.1:
					var l := JS.hypot(gx, gz)
					out.append([x, z, h, sl, gx / l, gz / l])
			z += 6.0
		x += 6.0
	return out


static func _place_one(w, ti: int, cand: Array, hg, poi: Array, dens: Dictionary, placed: Array) -> Dictionary:
	var th: Dictionary = THEMES[ti]
	var scored: Array = []
	for q in cand:
		var x: float = q[0]
		var z: float = q[1]
		var d := JS.hypot(x, z)
		if d < float(th.d0) or d > float(th.d1):
			continue
		var h: float = q[2]
		var ux: float = q[4]
		var uz: float = q[5]
		# delante de la puerta (cuesta abajo) se puede estar de pie: más bajo, seco, no un cortado
		var fx := x - ux * 5.0
		var fz := z - uz * 5.0
		var hf: float = hg.at(fx, fz)
		if hf < 1.2 or hf > h - 0.4 or h - hf > 5.5:
			continue
		var ok := true
		var clear := 1e9
		for p in poi:
			var dd := JS.hypot(float(p[0]) - x, float(p[1]) - z) - float(p[2])
			clear = minf(clear, dd)
			if dd < ENT_CLEAR:
				ok = false
				break
		if not ok:
			continue
		for D in placed:
			if JS.hypot(float(D.ex) - x, float(D.ez) - z) < ENT_APART:
				ok = false
				break
		if not ok:
			continue
		var s := _theme_score(String(th.k), x, z, h, float(q[3]), dens, w) + minf(clear, 60.0) * 0.01
		s -= absf(float(q[3]) - 0.5) * 0.6 # laderas de pendiente media
		scored.append([s, q])
	scored.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var tries := 0
	for e in scored:
		tries += 1
		if tries > 40:
			break
		var q: Array = e[1]
		for att in 6:
			var D := _try_site(w, ti, q, att, hg, placed)
			if not D.is_empty():
				return D
	return {}


static func _theme_score(k: String, x: float, z: float, h: float, sl: float, dens: Dictionary, w) -> float:
	match k:
		"cueva":
			return h * 0.03 + T.sno_w(x, z) * 1.5 + sl * 0.5
		"mina":
			return h * 0.05 - T.des_w(x, z) * 1.0
		"arana":
			return _density_at(dens, x, z) * 0.06 - T.des_w(x, z) * 2.0 - T.sno_w(x, z)
		"cripta":
			var best := 1e9
			for r in w.ruins:
				best = minf(best, JS.hypot(float(r.x) - x, float(r.z) - z))
			return -absf(best - 45.0) * 0.02
		"ceniza":
			return T.des_w(x, z) * 3.0 + h * 0.01
	return 0.0


## Genera la planta para la entrada q (intento att) y comprueba la caja: dentro del mapa, bajo tierra firme,
## lejos de los monumentos y de las otras plantas. {} si no vale.
static func _try_site(w, ti: int, q: Array, att: int, hg, placed: Array, custom: Dictionary = {}) -> Dictionary:
	var th: Dictionary = THEMES[ti] if custom.is_empty() else custom
	var rng := JS.mulberry(SEED + 7919 * (ti + 1) + 104729 * att + int(q[0] * 13.0 + q[1] * 31.0))
	var D := {"i": ti, "k": th.k, "n": th.n, "lvl": int(th.lvl), "th": th}
	if not _layout(D, rng, int(th.rooms)):
		return {}
	var ux: float = q[4]
	var uz: float = q[5]
	var S: Dictionary = D.rooms[0]
	var sx := (float(S.x) + float(S.w) * 0.5) * C
	var sz := (float(S.z) + float(S.h) * 0.5) * C
	D.ox = float(q[0]) + ux * 10.0 - sx
	D.oz = float(q[1]) + uz * 10.0 - sz
	var lim_x := T.half_x() - 14.0 if not custom.is_empty() else T.HALF - 14.0
	var lim_z := T.half_z() - 14.0 if not custom.is_empty() else T.HALF - 14.0
	if D.ox < -lim_x or D.oz < -lim_z or D.ox + N * C > lim_x or D.oz + N * C > lim_z:
		return {}
	var lo := 1e9
	var gx := 0.0
	while gx <= N * C:
		var gz := 0.0
		while gz <= N * C:
			lo = minf(lo, float(hg.at(float(D.ox) + gx, float(D.oz) + gz)))
			gz += 4.0
		gx += 4.0
	if lo < 1.0:
		return {}
	var bb := Rect2(float(D.ox), float(D.oz), N * C, N * C)
	for O in placed:
		if Rect2(float(O.ox), float(O.oz), N * C, N * C).grow(BB_APART).intersects(bb):
			return {}
	for L in Landmarks.list(w):
		if _rect_dist(bb, float(L.x), float(L.z)) < float(L.out) + 4.0:
			return {}
	for L in w.lairs:
		if _rect_dist(bb, float(L.x), float(L.z)) < 4.0: # bajo la arena de un jefe no
			return {}
	for m in w.get_meta("markets", []): # zona neutral de los mercados (civs.gd in_safe mira solo x,z)
		if _rect_dist(bb, float(m.x), float(m.z)) < float(m.get("R", 18.0)) + 4.0:
			return {}
	D.y0 = lo - DEPTH
	D.ex = float(q[0])
	D.ez = float(q[1])
	D.ey = T.ground(D.ex, D.ez)
	D.rot = atan2(-ux, -uz) # la puerta mira cuesta abajo
	D.bb = bb
	_props(D, rng)
	return D


static func _rect_dist(r: Rect2, x: float, z: float) -> float:
	var cx := clampf(x, r.position.x, r.end.x)
	var cz := clampf(z, r.position.y, r.end.y)
	return JS.hypot(x - cx, z - cz)


## Colisión de la entrada (superficie), desbroce y la "cueva" de colisión del interior.
static func _install(w, D: Dictionary) -> void:
	Worldgen._clear(w, float(D.ex), float(D.ez), 9.0, 9.0, 9.0)
	var f := front(D)
	var s := Vector2(f.y, -f.x)
	var e := Vector2(float(D.ex), float(D.ez))
	D.scols = []
	for sd in [-1.0, 1.0]:
		for k in 3:
			var p: Vector2 = e + s * sd * (2.3 + k * 0.7) - f * (0.2 + k * 0.9)
			D.scols.append(w.cols.add_col_h(p.x, p.y, 0.8, 4.0)) # door frame / rocks on the hillside (collision.gd heights)
	for k in 3:
		var p: Vector2 = e - f * (2.6 + k * 1.1) + s * (k - 1) * 1.4
		D.scols.append(w.cols.add_col_h(p.x, p.y, 1.4, 5.0))
	var cave := {"x0": float(D.ox), "x1": float(D.ox) + N * C, "z0": float(D.oz), "z1": float(D.oz) + N * C,
		"y0": float(D.y0) - 40.0, "y1": float(D.y0) + TOP, "D": D,
		"floor": func(x: float, z: float) -> float: return floor_y(D, x, z),
		"push": func(x: float, z: float, r: float) -> Vector2: return push(D, x, z, r),
		"blocked": func(x: float, z: float, r: float) -> bool: return blocked(D, x, z, r)}
	if "caves" in w.cols:
		w.cols.caves.append(cave)


## Dirección (x,z) hacia la que mira la puerta (fuera de la ladera).
static func front(D: Dictionary) -> Vector2:
	return Vector2(sin(float(D.rot)), cos(float(D.rot)))


## Punto de llegada fuera, delante de la puerta.
static func outside_spot(D: Dictionary) -> Vector3:
	var p := Vector2(float(D.ex), float(D.ez)) + front(D) * 3.6
	return Vector3(p.x, T.ground(p.x, p.y), p.y)


# ---------------- planta ----------------
static func idx(i: int, j: int) -> int:
	return j * N + i


static func cell_of(D: Dictionary, x: float, z: float) -> Vector2i:
	return Vector2i(int(floorf((x - float(D.ox)) / C)), int(floorf((z - float(D.oz)) / C)))


static func cell_center(D: Dictionary, i: int, j: int) -> Vector2:
	return Vector2(float(D.ox) + (i + 0.5) * C, float(D.oz) + (j + 0.5) * C)


static func in_grid(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < N and j < N


static func is_floor(D: Dictionary, i: int, j: int) -> bool:
	return in_grid(i, j) and int(D.cell[idx(i, j)]) != 0


## Salas + pasillos + niveles + escaleras + puerta. false si la planta no sale (el llamador reintenta).
static func _layout(D: Dictionary, rng, want: int) -> bool:
	var cell := PackedByteArray()
	cell.resize(N * N)
	var rid := PackedInt32Array()
	rid.resize(N * N)
	rid.fill(-1)
	var hh := PackedFloat32Array()
	hh.resize(N * N)
	var rooms: Array = []
	var fits := func(x: int, z: int, wd: int, ht: int) -> bool:
		if x < 1 or z < 1 or x + wd > N - 1 or z + ht > N - 1:
			return false
		for R in rooms:
			if x - 1 < int(R.x) + int(R.w) and x + wd + 1 > int(R.x) and z - 1 < int(R.z) + int(R.h) and z + ht + 1 > int(R.z):
				return false
		return true
	# sala de inicio 4x4
	var sx := 1 + int(rng.next() * (N - 6))
	var sz := 1 + int(rng.next() * (N - 6))
	rooms.append({"x": sx, "z": sz, "w": 4, "h": 4, "kind": "inicio"})
	# sala del jefe 5x5 lo más lejos posible
	var best := {}
	var bd := -1.0
	for t in 60:
		var bx := 1 + int(rng.next() * (N - 7))
		var bz := 1 + int(rng.next() * (N - 7))
		if not fits.call(bx, bz, 5, 5):
			continue
		var d := Vector2(bx + 2.5 - sx - 2, bz + 2.5 - sz - 2).length()
		if d > bd:
			bd = d
			best = {"x": bx, "z": bz, "w": 5, "h": 5, "kind": "jefe"}
	if best.is_empty() or bd < 6.0:
		return false
	rooms.append(best)
	for t in 120:
		if rooms.size() >= want:
			break
		var wd := 3 + int(rng.next() * 3)
		var ht := 3 + int(rng.next() * 3)
		var x := 1 + int(rng.next() * (N - 1 - wd))
		var z := 1 + int(rng.next() * (N - 1 - ht))
		if fits.call(x, z, wd, ht):
			rooms.append({"x": x, "z": z, "w": wd, "h": ht, "kind": "sala"})
	if rooms.size() < 6:
		return false
	for r in rooms.size():
		var R: Dictionary = rooms[r]
		R.i = r
		R.lvl = 0.0
		for j in range(int(R.z), int(R.z) + int(R.h)):
			for i in range(int(R.x), int(R.x) + int(R.w)):
				cell[idx(i, j)] = 1
				rid[idx(i, j)] = r
	var ctr := func(R: Dictionary) -> Vector2i:
		return Vector2i(int(R.x) + int(R.w) / 2, int(R.z) + int(R.h) / 2)
	# árbol (Prim) entre todas menos el jefe; el jefe cuelga de la sala normal más cercana
	var inT := {0: true}
	var edges: Array = []
	while inT.size() < rooms.size() - 1:
		var be = null
		var bdist := 1e9
		for a in inT:
			for b in rooms.size():
				if b == 1 or inT.has(b):
					continue
				var d := Vector2(ctr.call(rooms[a]) - ctr.call(rooms[b])).length()
				if d < bdist:
					bdist = d
					be = [a, b]
		if be == null:
			return false
		inT[be[1]] = true
		edges.append(be)
	var bp := -1
	var bpd := 1e9
	for r in rooms.size():
		if r == 1 or r == 0:
			continue
		var d := Vector2(ctr.call(rooms[r]) - ctr.call(rooms[1])).length()
		if d < bpd:
			bpd = d
			bp = r
	if bp < 0:
		return false
	edges.append([bp, 1])
	# BFS de niveles y tallado de pasillos en orden
	var children := {}
	for e in edges:
		if not children.has(e[0]):
			children[e[0]] = []
		children[e[0]].append(e[1])
	var stairs := {}
	var door := {}
	var q: Array = [0]
	var boss_ring := _ring(rooms[1])
	while not q.is_empty():
		var a: int = q.pop_front()
		for b in children.get(a, []):
			var RA: Dictionary = rooms[a]
			var RB: Dictionary = rooms[b]
			var down: bool = b == 1 or rng.next() < 0.45
			var hb: float = float(RA.lvl) - (STEP if down else 0.0)
			var path := _lpath(ctr.call(RA), ctr.call(RB), rng.next() < 0.5)
			if b != 1 and _hits(path, boss_ring):
				path = _lpath(ctr.call(RA), ctr.call(RB), not _lpath_first)
				if _hits(path, boss_ring):
					return false
			var res: Dictionary = _carve(path, cell, rid, hh, stairs, float(RA.lvl), hb, a, b)
			if res.is_empty():
				return false
			RB.lvl = float(res.hb)
			if b == 1:
				door = res.door
				if door.is_empty():
					return false
			q.append(b)
	# un par de lazos entre salas al mismo nivel (no el jefe)
	for t in 2:
		var a := 2 + int(rng.next() * (rooms.size() - 2))
		var b := int(rng.next() * rooms.size())
		if a == b or a == 1 or b == 1 or absf(float(rooms[a].lvl) - float(rooms[b].lvl)) > 0.01:
			continue
		var path := _lpath(ctr.call(rooms[a]), ctr.call(rooms[b]), rng.next() < 0.5)
		if _hits(path, boss_ring):
			continue
		_carve(path, cell, rid, hh, stairs, float(rooms[a].lvl), float(rooms[a].lvl), a, b)
	for r in rooms.size():
		var R: Dictionary = rooms[r]
		for j in range(int(R.z), int(R.z) + int(R.h)):
			for i in range(int(R.x), int(R.x) + int(R.w)):
				hh[idx(i, j)] = float(R.lvl)
	D.cell = cell
	D.rid = rid
	D.h = hh
	D.st = stairs
	D.rooms = rooms
	D.door = door
	D.open = false
	# validación: con la puerta cerrada todo menos el jefe; con ella abierta, todo
	var reach := flood(D, Vector2i(int(rooms[0].x) + 1, int(rooms[0].z) + 1), false)
	for r in rooms.size():
		var R: Dictionary = rooms[r]
		var got: bool = reach.has(idx(int(R.x), int(R.z)))
		if (r == 1) == got:
			return false
	D.open = true
	reach = flood(D, Vector2i(int(rooms[0].x) + 1, int(rooms[0].z) + 1), true)
	D.open = false
	for r in rooms.size():
		if not reach.has(idx(int(rooms[r].x), int(rooms[r].z))):
			return false
	# sala de la llave: la más lejana (en celdas) de las normales; tesoro: la siguiente
	var dist := flood(D, Vector2i(int(rooms[0].x) + 1, int(rooms[0].z) + 1), false)
	var order: Array = []
	for r in range(2, rooms.size()):
		order.append([int(dist.get(idx(int(rooms[r].x), int(rooms[r].z)), 0)), r])
	order.sort_custom(func(p, o): return int(p[0]) > int(o[0]))
	rooms[order[0][1]].kind = "llave"
	if order.size() > 1:
		rooms[order[1][1]].kind = "tesoro"
	return true


static var _lpath_first := false


## Celdas de una L de a a b (incluidos los extremos), en orden.
static func _lpath(a: Vector2i, b: Vector2i, x_first: bool) -> Array:
	_lpath_first = x_first
	var out: Array = [a]
	var p := a
	var legs := [0, 1] if x_first else [1, 0]
	for leg in legs:
		if leg == 0:
			while p.x != b.x:
				p.x += 1 if b.x > p.x else -1
				out.append(p)
		else:
			while p.y != b.y:
				p.y += 1 if b.y > p.y else -1
				out.append(p)
	return out


static func _ring(R: Dictionary) -> Dictionary:
	var d := {}
	for j in range(int(R.z) - 1, int(R.z) + int(R.h) + 1):
		for i in range(int(R.x) - 1, int(R.x) + int(R.w) + 1):
			d[Vector2i(i, j)] = true
	return d


static func _hits(path: Array, ring: Dictionary) -> bool:
	for p in path:
		if ring.has(p):
			return true
	return false


## Talla un pasillo a lo largo de path (de la sala a a la b). Celdas nuevas = pasillo; si hay desnivel pone
## una celda de escalera en un tramo recto de celdas nuevas (si no hay, la sala b queda al nivel de a).
## Devuelve {hb, door} (door: celda de pasillo junto a la sala del jefe y dirección hacia ella).
static func _carve(path: Array, cell: PackedByteArray, rid: PackedInt32Array, hh: PackedFloat32Array, stairs: Dictionary, ha: float, hb: float, a: int, b: int) -> Dictionary:
	var fresh: Array = []
	for k in path.size():
		var p: Vector2i = path[k]
		fresh.append(int(cell[idx(p.x, p.y)]) == 0)
	var sk := -1
	if absf(ha - hb) > 0.01:
		var cands: Array = []
		for k in range(1, path.size() - 1):
			if not fresh[k]:
				continue
			var d0: Vector2i = path[k] - path[k - 1]
			var d1: Vector2i = path[k + 1] - path[k]
			if d0 != d1:
				continue
			# las celdas de antes y después también nuevas (o la propia sala), para no empalmar con otro pasillo
			if not (fresh[k - 1] or rid[idx(path[k - 1].x, path[k - 1].y)] == a):
				continue
			if not (fresh[k + 1] or rid[idx(path[k + 1].x, path[k + 1].y)] == b):
				continue
			cands.append(k)
		if cands.is_empty():
			hb = ha
		else:
			sk = cands[cands.size() / 2]
	var cur := ha
	for k in path.size():
		var p: Vector2i = path[k]
		var c := idx(p.x, p.y)
		if k == sk:
			var dd: Vector2i = path[k + 1] - path[k]
			var ax := 0 if dd.x != 0 else 1
			var pos := (dd.x > 0) if ax == 0 else (dd.y > 0)
			cell[c] = 2
			hh[c] = (ha + hb) * 0.5
			stairs[c] = [ax, ha if pos else hb, hb if pos else ha]
			cur = hb
			continue
		if fresh[k]:
			cell[c] = 2
			hh[c] = cur
	var door := {}
	if b == 1:
		for k in range(path.size() - 1, 0, -1):
			var p: Vector2i = path[k]
			var pp: Vector2i = path[k - 1]
			if rid[idx(p.x, p.y)] == 1 and rid[idx(pp.x, pp.y)] != 1:
				var dd: Vector2i = p - pp
				var d := 0 if dd.x > 0 else (1 if dd.x < 0 else (2 if dd.y > 0 else 3))
				door = {"c": idx(pp.x, pp.y), "i": pp.x, "j": pp.y, "d": d}
				break
	return {"hb": hb, "door": door}


# ---------------- alturas y paso ----------------
## Altura (relativa a y0) de la celda c en su borde d, o NAN (laterales de una escalera).
static func edge_h(D: Dictionary, c: int, d: int) -> float:
	var s = D.st.get(c)
	if s == null:
		return float(D.h[c])
	var ax: int = s[0]
	if (ax == 0 and d < 2) or (ax == 1 and d >= 2):
		return float(s[2]) if (d == 0 or d == 2) else float(s[1])
	return NAN


static func is_door_edge(D: Dictionary, i: int, j: int, d: int) -> bool:
	var dr: Dictionary = D.door
	if dr.is_empty():
		return false
	if int(dr.i) == i and int(dr.j) == j and int(dr.d) == d:
		return true
	return int(dr.i) + DI[int(dr.d)] == i and int(dr.j) + DJ[int(dr.d)] == j and OPP[int(dr.d)] == d


## Se puede pasar de la celda (i,j) a su vecina en la dirección d.
static func passable(D: Dictionary, i: int, j: int, d: int) -> bool:
	var ni: int = i + DI[d]
	var nj: int = j + DJ[d]
	if not is_floor(D, i, j) or not is_floor(D, ni, nj):
		return false
	if not bool(D.get("open", false)) and is_door_edge(D, i, j, d):
		return false
	var a := edge_h(D, idx(i, j), d)
	var b := edge_h(D, idx(ni, nj), OPP[d])
	if is_nan(a) or is_nan(b):
		return false
	return absf(a - b) < PASS_DH


## Celdas alcanzables desde s: {idx: distancia en celdas}. door_open fuerza la puerta (si no, D.open).
static func flood(D: Dictionary, s: Vector2i, door_open: bool) -> Dictionary:
	var was: bool = bool(D.get("open", false))
	if door_open:
		D.open = true
	var dist := {idx(s.x, s.y): 0}
	var q: Array = [s]
	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		var dp: int = dist[idx(p.x, p.y)]
		for d in 4:
			if passable(D, p.x, p.y, d):
				var n := Vector2i(p.x + DI[d], p.y + DJ[d])
				var k := idx(n.x, n.y)
				if not dist.has(k):
					dist[k] = dp + 1
					q.append(n)
	D.open = was
	return dist


## Suelo relativo (a y0) en x,z (escaleras: rampa a lo largo de su eje). Celdas macizas: el de una vecina.
static func floor_rel(D: Dictionary, x: float, z: float) -> float:
	var c := cell_of(D, x, z)
	if not is_floor(D, c.x, c.y):
		for d in 4:
			if is_floor(D, c.x + DI[d], c.y + DJ[d]):
				return float(D.h[idx(c.x + DI[d], c.y + DJ[d])])
		return 0.0
	var k := idx(c.x, c.y)
	var s = D.st.get(k)
	if s == null:
		return float(D.h[k])
	var f: float
	if int(s[0]) == 0:
		f = (x - float(D.ox)) / C - c.x
	else:
		f = (z - float(D.oz)) / C - c.y
	return lerpf(float(s[1]), float(s[2]), clampf(f, 0.0, 1.0))


static func floor_y(D: Dictionary, x: float, z: float) -> float:
	return float(D.y0) + floor_rel(D, x, z)


## Techo (y del mundo) de la celda.
static func ceil_y(D: Dictionary, i: int, j: int) -> float:
	if not in_grid(i, j):
		return float(D.y0)
	var k := idx(i, j)
	var r: int = D.rid[k]
	if r >= 0:
		var R: Dictionary = D.rooms[r]
		return float(D.y0) + float(R.lvl) + (CEIL_BOSS if r == 1 else CEIL_ROOM)
	var s = D.st.get(k)
	var top: float = maxf(float(s[1]), float(s[2])) if s != null else float(D.h[k])
	return float(D.y0) + top + CEIL_COR


# ---------------- colisión ----------------
static func _push_box(px: float, pz: float, r: float, x0: float, x1: float, z0: float, z1: float) -> Vector2:
	var cx := clampf(px, x0, x1)
	var cz := clampf(pz, z0, z1)
	var dx := px - cx
	var dz := pz - cz
	var d := JS.hypot(dx, dz)
	if d >= r:
		return Vector2(px, pz)
	if d > 1e-4:
		return Vector2(cx + dx / d * r, cz + dz / d * r)
	var l := px - x0
	var rr := x1 - px
	var f := pz - z0
	var bk := z1 - pz
	var m := minf(minf(l, rr), minf(f, bk))
	if m == l:
		return Vector2(x0 - r, pz)
	if m == rr:
		return Vector2(x1 + r, pz)
	if m == f:
		return Vector2(px, z0 - r)
	return Vector2(px, z1 + r)


## Saca un círculo (x,z,r) de las celdas macizas, de los bordes intransitables (desniveles, laterales de
## escaleras, la puerta cerrada) y de los pilares de la mazmorra.
static func push(D: Dictionary, x: float, z: float, r: float) -> Vector2:
	var p := Vector2(x, z)
	var ox: float = D.ox
	var oz: float = D.oz
	for it in 2:
		var c := cell_of(D, p.x, p.y)
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var i: int = c.x + di
				var j: int = c.y + dj
				var x0 := ox + i * C
				var z0 := oz + j * C
				if not is_floor(D, i, j):
					p = _push_box(p.x, p.y, r, x0, x0 + C, z0, z0 + C)
					continue
				for d in [0, 2]: # cada borde interior una vez (+x y +z de cada celda)
					if not is_floor(D, i + DI[d], j + DJ[d]) or passable(D, i, j, d):
						continue
					if d == 0:
						p = _push_box(p.x, p.y, r, x0 + C - WALL_TH, x0 + C + WALL_TH, z0, z0 + C)
					else:
						p = _push_box(p.x, p.y, r, x0, x0 + C, z0 + C - WALL_TH, z0 + C + WALL_TH)
		for o in D.cols:
			var dx: float = p.x - float(o.x)
			var dz: float = p.y - float(o.z)
			var dd := JS.hypot(dx, dz)
			var m: float = float(o.r) + r
			if dd < m and dd > 1e-4:
				p = Vector2(float(o.x) + dx / dd * m, float(o.z) + dz / dd * m)
	return p


static func blocked(D: Dictionary, x: float, z: float, r: float) -> bool:
	var c := cell_of(D, x, z)
	if not is_floor(D, c.x, c.y):
		return true
	return push(D, x, z, r).distance_to(Vector2(x, z)) > 1e-3


## Línea de visión entre dos puntos (celdas de suelo y bordes transitables).
static func los(D: Dictionary, a: Vector2, b: Vector2) -> bool:
	var l := a.distance_to(b)
	var n := maxi(1, int(ceilf(l / 0.7)))
	var pc := cell_of(D, a.x, a.y)
	if not is_floor(D, pc.x, pc.y):
		return false
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / n)
		var c := cell_of(D, p.x, p.y)
		if c == pc:
			continue
		if not is_floor(D, c.x, c.y):
			return false
		var dd := c - pc
		if absi(dd.x) + absi(dd.y) == 1:
			var d := 0 if dd.x > 0 else (1 if dd.x < 0 else (2 if dd.y > 0 else 3))
			if not passable(D, pc.x, pc.y, d):
				return false
		else:
			return false # diagonal por una esquina: sin visión
		pc = c
	return true


## La cámara (x,y,z) choca con roca: celda maciza, por encima del techo o por debajo del suelo.
static func cam_blocked(D: Dictionary, x: float, y: float, z: float) -> bool:
	var c := cell_of(D, x, z)
	if not is_floor(D, c.x, c.y):
		return true
	if y > ceil_y(D, c.x, c.y) - 0.3:
		return true
	return y < floor_y(D, x, z) + 0.25


# ---------------- contenido ----------------
## Antorchas, cofres, llave, trampas, criaturas, jefe, salida y pilares (todo con el rng de la mazmorra).
static func _props(D: Dictionary, rng) -> void:
	var th: Dictionary = D.th
	var rooms: Array = D.rooms
	var y0: float = D.y0
	D.cols = []
	D.torches = []
	D.chests = []
	D.traps = []
	D.mobs = []
	D.deco = []
	var wall_spots := func(R: Dictionary) -> Array: # [x, z, nx, nz] centro de cada borde de pared de la sala
		var out: Array = []
		for j in range(int(R.z), int(R.z) + int(R.h)):
			for i in range(int(R.x), int(R.x) + int(R.w)):
				for d in 4:
					if is_floor(D, i + DI[d], j + DJ[d]):
						continue
					var cc := cell_center(D, i, j)
					out.append([cc.x + DI[d] * C * 0.5, cc.y + DJ[d] * C * 0.5, -float(DI[d]), -float(DJ[d]), i, j])
		return out
	# salida: escalera adosada al centro de una pared de la sala de inicio
	var S: Dictionary = rooms[0]
	var ws: Array = wall_spots.call(S)
	var ex: Array = ws[0]
	var bestd := -1.0
	for e in ws: # el hueco más centrado de su lado
		var cc := Vector2(float(D.ox) + (float(S.x) + float(S.w) * 0.5) * C, float(D.oz) + (float(S.z) + float(S.h) * 0.5) * C)
		var dd := Vector2(float(e[0]), float(e[1])).distance_to(cc)
		var score := -dd
		if bestd < 0 or score > bestd:
			bestd = score
			ex = e
	var sh: float = float(S.lvl)
	D.exit = {"x": float(ex[0]) + float(ex[2]) * 2.2, "z": float(ex[1]) + float(ex[3]) * 2.2, "y": y0 + sh, "nx": float(ex[2]), "nz": float(ex[3]),
		"wx": float(ex[0]), "wz": float(ex[1])}
	# el bloque de la escalera es macizo: dos círculos junto a la pared
	for k in 2:
		D.cols.append({"x": float(ex[0]) + float(ex[2]) * (0.6 + k * 1.0), "z": float(ex[1]) + float(ex[3]) * (0.6 + k * 1.0), "r": 0.85, "k": "escalera"})
	D.spawn = {"x": float(ex[0]) + float(ex[2]) * 3.6, "z": float(ex[1]) + float(ex[3]) * 3.6, "y": y0 + sh, "yaw": atan2(float(ex[2]), float(ex[3]))}
	for r in rooms.size():
		var R: Dictionary = rooms[r]
		var lv: float = float(R.lvl)
		var cx := float(D.ox) + (float(R.x) + float(R.w) * 0.5) * C
		var cz := float(D.oz) + (float(R.z) + float(R.h) * 0.5) * C
		R.cx = cx
		R.cz = cz
		var spots: Array = wall_spots.call(R)
		# antorchas: 2-4 por sala, repartidas
		var nt := 4 if r == 1 else (2 + int(rng.next() * 2))
		for t in nt:
			var e: Array = spots[int((t + rng.next() * 0.5) * spots.size() / nt) % spots.size()]
			if r == 0 and absf(float(e[0]) - float(ex[0])) < 2.5 and absf(float(e[1]) - float(ex[1])) < 2.5:
				continue
			D.torches.append({"x": float(e[0]) + float(e[2]) * 0.18, "y": y0 + lv + 2.6, "z": float(e[1]) + float(e[3]) * 0.18, "nx": e[2], "nz": e[3], "room": r})
		var kind: String = R.kind
		if kind == "jefe":
			D.boss = boss_spec(th)
			D.boss.merge({"x": cx, "z": cz, "y": y0 + lv, "room": r})
			for sd in [-1.0, 1.0]:
				for sd2 in [-1.0, 1.0]:
					D.cols.append({"x": cx + sd * 5.6, "z": cz + sd2 * 5.6, "r": 0.7, "k": "pilar"})
			var dd: int = int(D.door.d) # del pasillo hacia la sala: el cofre al fondo, mirando a la puerta
			D.chests.append({"x": cx + DI[dd] * (float(R.w) * C * 0.5 - 1.3), "z": cz + DJ[dd] * (float(R.h) * C * 0.5 - 1.3),
				"y": y0 + lv, "rot": atan2(-float(DI[dd]), -float(DJ[dd])), "room": r, "boss": true})
			continue
		if kind == "llave":
			D.key = {"x": cx, "z": cz, "y": y0 + lv, "room": r}
			D.cols.append({"x": cx, "z": cz, "r": 0.55, "k": "pedestal"})
		if kind == "tesoro" or (kind == "sala" and rng.next() < 0.35):
			var e: Array = spots[int(rng.next() * spots.size())]
			D.chests.append({"x": float(e[0]) + float(e[2]) * 0.9, "z": float(e[1]) + float(e[3]) * 0.9, "y": y0 + lv, "rot": atan2(float(e[2]), float(e[3])), "room": r, "boss": false})
		if kind == "tesoro":
			var e2: Array = spots[int(rng.next() * spots.size())]
			D.chests.append({"x": float(e2[0]) + float(e2[2]) * 0.9, "z": float(e2[1]) + float(e2[3]) * 0.9, "y": y0 + lv, "rot": atan2(float(e2[2]), float(e2[3])), "room": r, "boss": false})
		if r == 0:
			continue
		# criaturas: 2-3 por sala
		var nm := 2 + int(rng.next() * 2) + (1 if kind != "sala" else 0)
		for m in nm:
			var mx: float = cx + (rng.next() - 0.5) * (float(R.w) - 1.2) * C
			var mz: float = cz + (rng.next() - 0.5) * (float(R.h) - 1.2) * C
			D.mobs.append({"kind": _pick(th.mobs, rng), "x": mx, "z": mz, "y": y0 + lv, "lvl": int(th.lvl) + int(rng.next() * 3), "rar": 1 if rng.next() < 0.25 else 0, "room": r})
		# decoración de suelo (huesos, cajas, telarañas…; el visual decide la forma por tema)
		for k in 2 + int(rng.next() * 3):
			var e: Array = spots[int(rng.next() * spots.size())]
			D.deco.append({"x": float(e[0]) + float(e[2]) * (0.5 + rng.next() * 0.4), "z": float(e[1]) + float(e[3]) * (0.5 + rng.next() * 0.4), "y": y0 + lv, "rot": rng.next() * TAU, "s": 0.7 + rng.next() * 0.6, "v": int(rng.next() * 4)})
	# guardias del jefe
	if D.has("boss"):
		for sd in [-1.0, 1.0]:
			D.mobs.append({"kind": _pick(th.mobs, rng), "x": float(D.boss.x) + sd * 3.2, "z": float(D.boss.z) + 2.0, "y": float(D.boss.y), "lvl": int(th.lvl) + 2, "rar": 2, "room": 1})
	# pasillos: antorchas cada pocas celdas, trampas
	var cor: Array = []
	for j in N:
		for i in N:
			if int(D.cell[idx(i, j)]) == 2:
				cor.append(Vector2i(i, j))
	var dr: Dictionary = D.door
	var nt2 := 0
	for p in cor:
		var k := idx(p.x, p.y)
		var flat: bool = not D.st.has(k)
		var near_door: bool = absi(p.x - int(dr.i)) + absi(p.y - int(dr.j)) <= 1
		if flat and not near_door and rng.next() < 0.3:
			for d in 4:
				if not is_floor(D, p.x + DI[d], p.y + DJ[d]):
					var cc := cell_center(D, p.x, p.y)
					D.torches.append({"x": cc.x + DI[d] * (C * 0.5 - 0.18), "y": y0 + float(D.h[k]) + 2.3, "z": cc.y + DJ[d] * (C * 0.5 - 0.18), "nx": -float(DI[d]), "nz": -float(DJ[d]), "room": -1})
					break
		if flat and not near_door and nt2 < 6 and rng.next() < 0.22:
			var cc := cell_center(D, p.x, p.y)
			var tk := "pinchos" if rng.next() < 0.6 else "placa"
			D.traps.append({"k": tk, "i": p.x, "j": p.y, "x": cc.x, "z": cc.y, "y": y0 + float(D.h[k]), "ph": rng.next() * 3.0})
			nt2 += 1
	# trampas en las salas: placa delante de la llave, pinchos en la mitad de las salas normales
	for r in range(2, rooms.size()):
		var R: Dictionary = rooms[r]
		if int(R.w) < 3 or int(R.h) < 3:
			continue
		var kind: String = R.kind
		if kind != "llave" and rng.next() > 0.5:
			continue
		var ci := int(R.x) + 1 + int(rng.next() * (int(R.w) - 2))
		var cj := int(R.z) + 1 + int(rng.next() * (int(R.h) - 2))
		var cc := cell_center(D, ci, cj)
		if kind == "llave" or kind == "tesoro":
			# una celda junto al centro (no la del pedestal)
			ci = int(R.x) + int(R.w) / 2 + (1 if rng.next() < 0.5 else -1)
			cj = int(R.z) + int(R.h) / 2
			cc = cell_center(D, ci, cj)
		var taken := false
		for T2 in D.traps:
			if int(T2.i) == ci and int(T2.j) == cj:
				taken = true
		if taken:
			continue
		D.traps.append({"k": "placa" if kind == "llave" or rng.next() < 0.35 else "pinchos", "i": ci, "j": cj, "x": cc.x, "z": cc.y, "y": y0 + float(R.lvl), "ph": rng.next() * 3.0})
	# la puerta cerrada: posición en el borde
	var dc := cell_center(D, int(dr.i), int(dr.j))
	D.door.x = dc.x + DI[int(dr.d)] * C * 0.5
	D.door.z = dc.y + DJ[int(dr.d)] * C * 0.5
	D.door.y = y0 + float(edge_h(D, int(dr.c), int(dr.d)))
	D.door.rot = 0.0 if int(dr.d) >= 2 else PI / 2 # la hoja corre a lo largo del borde


static func boss_spec(th: Dictionary) -> Dictionary:
	var spec := {"kind": th.boss, "rar": int(th.brar), "lvl": int(th.get("boss_level",int(th.lvl)+4))}
	if th.has("boss_hp"): spec["hp"] = float(th.boss_hp)
	return spec


static func _pick(tbl: Array, rng) -> String:
	var tot := 0.0
	for e in tbl:
		tot += float(e[1])
	var r: float = rng.next() * tot
	for e in tbl:
		r -= float(e[1])
		if r <= 0:
			return String(e[0])
	return String(tbl[0][0])


## Celdas de suelo como lista de Vector2i (tests, visual).
static func floor_cells(D: Dictionary) -> Array:
	var out: Array = []
	for j in N:
		for i in N:
			if int(D.cell[idx(i, j)]) != 0:
				out.append(Vector2i(i, j))
	return out
