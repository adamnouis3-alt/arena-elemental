## Landmarks of the open world (not in the reference): the Salón de la Colina, the dwarves' hill town («la
## montaña»). Pure data, no nodes, no `w.rnd` draws. Call place(w) once AFTER worldgen.gd and
## CivsGen.generate(w): the site keeps clear of the plaza, the settlements, camps, markets, village, ruins and lairs.
##
## The model is the user's glTF (assets/capitals/), scaled by TOWN_S and turned about y. Its walkable floors come
## from data/landmark_walk.json, baked from the same glTF by tools/bake_landmark_walk.py: per cell of the model
## grid the floor height reached by walking in from the gate, or null. The model stands on the highest ground
## under it, so around it there is a grassy mountainside (make_skirt): from the rim of the town floor it drops
## SKIRT_SLOPE per metre until it meets the terrain, on every side. At runtime (add_walk) every landmark gets
##  * one collision surface (collision.gd surfs): the baked floor, or the mountainside outside it;
##  * wall circles on every cell edge between a walkable cell and a solid one.
## The bake also gives H, the top of the geometry per cell: cam_blocked() keeps the camera out of solid mass.
## Records live in w.get_meta("landmarks"); they are not saved, every load / co-op peer rebuilds them.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")

const WALK_PATH := "res://data/landmark_walk.json"

const TOWN_KEY := "salon_colina"
const TOWN_NAME := "Salón de la Colina"
const TOWN_MODEL := "res://assets/capitals/salon_colina.gltf"
const TOWN_S := 0.42 # hill ~110 m across, ~19 m high (must match the bake)
const TOWN_FOOT := 57.0
const TOWN_ENTRY := Rect2(-10.0, 118.0, 24.0, 20.0)
const TOWN_FOOT_M := Vector2(2.0, 126.0) # model x,z outside the gate
const TOWN_HALL := Vector2(1.0, 5.0) # model x,z of the great hall
const DRAGON_SITE := Vector2(199.611293, -247.098706) # guarida fija del Dragón Negro (dragon_lair.gd)
const SKIRT_R := 100.0 # radio típico de la ladera, para elegir el sitio

const WALL_R := 0.5 # wall circle radius in cells (circles on cell edges, spaced one cell)
const SMOOTH := 1.5 # metres: bilinear floor when the 4 cells differ less (stairs, slopes)
const SKIRT_SLOPE := 0.6 # caída de la ladera por metro (31º: se sube andando)
const SKIRT_CELLS := 60 # margen de la rejilla alrededor del modelo (~60 m)


# ---------------- placement ----------------
## Places the town once and returns the list. No w.rnd draws.
static func place(w) -> Array:
	if w.has_meta("landmarks"):
		return w.get_meta("landmarks")
	var lst: Array = []
	w.set_meta("landmarks", lst)
	var hg := HeightGrid.new()
	var M := find_town_site(w, hg)
	if not M.is_empty():
		_finish(w, M, TOWN_KEY, TOWN_NAME, TOWN_MODEL, "salon", TOWN_FOOT)
		M.hall = to_world(M, TOWN_HALL.x, TOWN_HALL.y)
		lst.append(M)
	return lst


static func list(w) -> Array:
	if w == null or not w.has_meta("landmarks"):
		return []
	return w.get_meta("landmarks")


static func by_key(w, key: String) -> Dictionary:
	for L in list(w):
		if String(L.k) == key:
			return L
	return {}


static func town(w) -> Dictionary:
	return by_key(w, TOWN_KEY)


## Place name for hud.place_name(): the town, or "".
static func name_at(w, x: float, z: float) -> String:
	for L in list(w):
		if JS.hypot(x - float(L.x), z - float(L.z)) < float(L.r) + 6.0:
			return String(L.n)
	return ""


# ---------------- transforms (model frame: x, z of the glTF; y up; units * s = metres) ----------------
static func to_world(L: Dictionary, mx: float, mz: float) -> Vector2:
	var s: float = float(L.s)
	var c := cos(float(L.rot))
	var sn := sin(float(L.rot))
	return Vector2(float(L.x) + (mx * c + mz * sn) * s, float(L.z) + (-mx * sn + mz * c) * s)


static func to_model(L: Dictionary, x: float, z: float) -> Vector2:
	var s: float = float(L.s)
	var c := cos(float(L.rot))
	var sn := sin(float(L.rot))
	var dx := x - float(L.x)
	var dz := z - float(L.z)
	return Vector2((dx * c - dz * sn) / s, (dx * sn + dz * c) / s)


static func world_y(L: Dictionary, my: float) -> float:
	return float(L.y) + my * float(L.s)


static func model_transform(L: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(L.rot)) * Basis.from_scale(Vector3.ONE * float(L.s)), Vector3(L.x, L.y, L.z))


## World direction of the model's front (+z).
static func front(L: Dictionary) -> Vector2:
	return Vector2(sin(float(L.rot)), cos(float(L.rot)))


# ---------------- site search ----------------
## Terrain heights on a 4 m lattice over the whole map (bilinear lookups keep the scan fast).
class HeightGrid:
	const STEP := 4.0
	var n := 0
	var h := PackedFloat32Array()

	func _init() -> void:
		n = int(T.S / STEP) + 1
		h.resize(n * n)
		for j in n:
			for i in n:
				h[j * n + i] = T.ground(-T.HALF + i * STEP, -T.HALF + j * STEP)

	func at(x: float, z: float) -> float:
		var fx := clampf((x + T.HALF) / STEP, 0.0, n - 1.001)
		var fz := clampf((z + T.HALF) / STEP, 0.0, n - 1.001)
		var i := int(fx)
		var j := int(fz)
		var u := fx - i
		var v := fz - j
		return lerpf(lerpf(h[j * n + i], h[j * n + i + 1], u), lerpf(h[(j + 1) * n + i], h[(j + 1) * n + i + 1], u), v)


## Points of interest generated before the landmarks: [x, z, keep-out radius, is a settlement-like place].
static func pois(w) -> Array:
	var out: Array = []
	for r in w.ruins:
		out.append([float(r.x), float(r.z), 16.0, false])
	for L in w.lairs:
		out.append([float(L.x), float(L.z), 34.0, false])
	for c in w.camps:
		out.append([float(c.x), float(c.z), float(c.R) + 10.0, true])
	if w.village != null:
		out.append([float(w.village.x), float(w.village.z), 22.0, true])
	for s in w.golem_spots:
		out.append([float(s.x), float(s.z), 4.0, false])
	for c in w.chests:
		out.append([float(c.x), float(c.z), 2.0, false])
	for t in w.tunnels:
		out.append([float(t.x), float(t.z), 4.0, false])
	for t in w.traps:
		out.append([float(t.x), float(t.z), 2.0, false])
	for t in w.get_meta("civ_terr", []): # civs.gd territories (older generator, tests)
		out.append([float(t.x), float(t.z), float(t.get("R", 30.0)) + 12.0, true])
	if w.has_meta("markets"):
		for m in w.get_meta("markets"):
			out.append([float(m.x), float(m.z), float(m.get("R", 18.0)) + 12.0, true])
	return out


## Ground under a footprint of radius r: [lowest, highest] over rings at r, .6r, .25r and the centre.
static func _ground_span(hg, x: float, z: float, r: float) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for f in [1.0, 0.6, 0.25]:
		for k in 24:
			var a := k * TAU / 24.0
			var g: float = hg.at(x + sin(a) * r * f, z + cos(a) * r * f)
			lo = minf(lo, g)
			hi = maxf(hi, g)
	var g0: float = hg.at(x, z)
	return Vector2(minf(lo, g0), maxf(hi, g0))


## Deterministic search (no randomness): next to the dwarves' settlement (civs_gen.gd) when there is one, else
## anywhere; clear of the plaza and every POI; the gate faces the settlement (or the plaza).
static func find_town_site(w, hg = null) -> Dictionary:
	if hg == null:
		hg = HeightGrid.new()
	var poi := pois(w)
	poi.append([DRAGON_SITE.x, DRAGON_SITE.y, 30.0, false])
	var c = null
	for q in w.camps:
		if String(q.get("civ", "")) == "enano":
			c = q
	var lim := T.HALF - 22.0 - TOWN_FOOT
	for pass_ in 3:
		var best := {}
		var x := -lim
		while x <= lim:
			var z := -lim
			while z <= lim:
				var L := _eval_town(x, z, poi, hg, pass_, c)
				if not L.is_empty() and (best.is_empty() or float(L.score) < float(best.score)):
					best = L
				z += 6.0
			x += 6.0
		if not best.is_empty():
			return best
	return {}


static func _eval_town(x: float, z: float, poi: Array, hg, pass_: int, c) -> Dictionary:
	if JS.hypot(x, z) < T.PLAZA + TOWN_FOOT + 30.0:
		return {}
	var sp := _ground_span(hg, x, z, TOWN_FOOT)
	if sp.x < 1.5:
		return {}
	var spread := sp.y - sp.x
	if spread > float([24.0, 28.0, 34.0][pass_]): # la ladera (make_skirt) cubre el desnivel
		return {}
	var keep: float = [52.0, 34.0, 12.0][pass_] # sitio para la ladera: que no entierre nada
	for q in poi:
		if JS.hypot(float(q[0]) - x, float(q[1]) - z) < TOWN_FOOT + float(q[2]) + keep:
			return {}
	var drop := 0.0 # cuánto tendrá que bajar la ladera: cuanto menos, más compacta la montaña
	for k in 24:
		var a := k * TAU / 24.0
		drop += maxf(0.0, sp.y - maxf(0.0, hg.at(x + sin(a) * SKIRT_R * 0.8, z + cos(a) * SKIRT_R * 0.8))) / 24.0
	var tx := 0.0
	var tz := 0.0
	var dc := 0.0
	if c != null:
		tx = float(c.x)
		tz = float(c.z)
		dc = JS.hypot(tx - x, tz - z)
	var rot := atan2(tx - x, tz - z)
	return {"x": x, "z": z, "rot": rot, "s": TOWN_S, "score": spread + drop * 1.5 + dc * 0.05, "lo": sp.x, "hi": sp.y}


## Common finishing: exact base height, name, walk data (surface, walls), cleared resources.
static func _finish(w, L: Dictionary, key: String, n: String, model: String, walk_key: String, foot: float) -> void:
	var hi := -1e9
	for f in [1.0, 0.75, 0.5, 0.25]:
		for k in 36:
			var a := k * TAU / 36.0
			hi = maxf(hi, T.ground(float(L.x) + sin(a) * foot * f, float(L.z) + cos(a) * foot * f))
	hi = maxf(hi, T.ground(float(L.x), float(L.z)))
	L.y = hi - 0.3
	L.k = key
	L.n = n
	L.model = model
	L.walk = walk_key
	L.r = foot
	L.cols = add_walk(w, L)
	L.cleared = clear_resources(w, L)


# ---------------- walk data ----------------
static var _walk := {}


## The baked walk grid of a model ("torre" / "salon"): x0, z0, nx, nz, cell, F (model y, NAN = not walkable),
## O (1 = cell holds geometry), H (model y of the top of the cell's geometry, 0 when empty), cuts.
static func walk_data(key: String) -> Dictionary:
	if _walk.has(key):
		return _walk[key]
	var f := FileAccess.open(WALK_PATH, FileAccess.READ)
	if f == null:
		push_error("landmarks: cannot open " + WALK_PATH)
		return {}
	var all = JSON.parse_string(f.get_as_text())
	for k in all:
		var d: Dictionary = all[k]
		var F := PackedFloat32Array()
		var O := PackedByteArray()
		var H := PackedFloat32Array()
		F.resize(d.F.size())
		O.resize(d.O.size())
		H.resize(d.F.size())
		var hs: Array = d.get("H", [])
		for i in d.F.size():
			F[i] = NAN if d.F[i] == null else float(d.F[i])
			O[i] = int(d.O[i])
			H[i] = float(hs[i]) if i < hs.size() else 0.0
		_walk[k] = {"x0": float(d.x0), "z0": float(d.z0), "nx": int(d.nx), "nz": int(d.nz), "cell": float(d.cell), "scale": float(d.scale), "F": F, "O": O, "H": H, "cuts": d.get("cuts", [])}
	return _walk.get(key, {})


## Walkable floor (world y) of landmark L at world x,z from the baked grid, or -1e9.
static func walk_floor(L: Dictionary, x: float, z: float) -> float:
	var D := walk_data(String(L.walk))
	if D.is_empty():
		return -1e9
	var m := to_model(L, x, z)
	var cell: float = D.cell
	var nx: int = D.nx
	var nz: int = D.nz
	var F: PackedFloat32Array = D.F
	var fi := (m.x - float(D.x0)) / cell - 0.5
	var fj := (m.y - float(D.z0)) / cell - 0.5
	var ni := int(roundf(fi))
	var nj := int(roundf(fj))
	if ni < 0 or nj < 0 or ni >= nx or nj >= nz:
		return -1e9
	var fn: float = F[nj * nx + ni]
	if is_nan(fn):
		return -1e9
	# bilineal con las celdas vecinas; las que no son pisables o saltan más de SMOOTH (un poste, una terraza)
	# cuentan como la más cercana, así una escalera junto a un poste no se vuelve un escalón que frena
	var i0 := int(floorf(fi))
	var j0 := int(floorf(fj))
	var lim := SMOOTH / float(L.s)
	var v: Array[float] = []
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var a: int = i0 + d.x
		var b: int = j0 + d.y
		var f: float = F[b * nx + a] if a >= 0 and b >= 0 and a < nx and b < nz else NAN
		v.append(f if not is_nan(f) and absf(f - fn) <= lim else fn)
	fn = lerpf(lerpf(v[0], v[1], fi - i0), lerpf(v[2], v[3], fi - i0), fj - j0)
	return world_y(L, fn)


## Ladera de la montaña: altura (y de mundo) en cada celda de la rejilla del modelo, ampliada SKIRT_CELLS por
## lado. Las celdas pisables valen su suelo; las demás, la vecina más alta menos SKIRT_SLOPE por metro.
static func make_skirt(L: Dictionary, keep: Array = []) -> void:
	var D := walk_data(String(L.walk))
	var cell: float = D.cell
	var nx: int = int(D.nx) + SKIRT_CELLS * 2
	var nz: int = int(D.nz) + SKIRT_CELLS * 2
	var S := PackedFloat32Array()
	S.resize(nx * nz)
	S.fill(-1e9)
	var fixed := PackedByteArray()
	fixed.resize(nx * nz)
	for j in int(D.nz):
		for i in int(D.nx):
			var f: float = D.F[j * int(D.nx) + i]
			if not is_nan(f):
				var c := (j + SKIRT_CELLS) * nx + i + SKIRT_CELLS
				S[c] = world_y(L, f)
				fixed[c] = 1
	var d1 := cell * float(L.s) * SKIRT_SLOPE
	var d2 := d1 * 1.41421
	for sweep in 4: # dos barridos de ida y vuelta: transformada de distancia por chaflán
		var s := 1 if sweep % 2 == 0 else -1
		for jj in range(1, nz - 1):
			var j := jj if s > 0 else nz - 1 - jj
			for ii in range(1, nx - 1):
				var i := ii if s > 0 else nx - 1 - ii
				var c := j * nx + i
				if fixed[c] == 1:
					continue
				var v: float = S[c]
				v = maxf(v, S[c - s] - d1)
				v = maxf(v, S[c - s * nx] - d1)
				v = maxf(v, S[c - s * nx - s] - d2)
				v = maxf(v, S[c - s * nx + s] - d2)
				S[c] = v
	var x0: float = float(D.x0) - SKIRT_CELLS * cell
	var z0: float = float(D.z0) - SKIRT_CELLS * cell
	# alrededor de ruinas, cofres, guaridas… (keep, como pois()) la ladera se abre en cuenco y no los entierra
	var gy := PackedFloat32Array() # altura del terreno por celda, solo donde hace falta
	gy.resize(nx * nz)
	gy.fill(NAN)
	for q in keep:
		var qm := to_model(L, float(q[0]), float(q[1]))
		var reach := (float(q[2]) + 70.0) / float(L.s) / cell # más lejos el cuenco ya no recorta nada
		var ci := (qm.x - x0) / cell
		var cj := (qm.y - z0) / cell
		for j in range(maxi(0, int(cj - reach)), mini(nz, int(cj + reach) + 1)):
			for i in range(maxi(0, int(ci - reach)), mini(nx, int(ci + reach) + 1)):
				var c := j * nx + i
				if fixed[c] == 1:
					continue
				var d: float = Vector2(i + 0.5 - ci, j + 0.5 - cj).length() * cell * float(L.s)
				var open_y := maxf(0.0, d - float(q[2])) * SKIRT_SLOPE
				if float(S[c]) - open_y < 0.0:
					continue
				if is_nan(gy[c]):
					var w := to_world(L, x0 + (i + 0.5) * cell, z0 + (j + 0.5) * cell)
					gy[c] = T.ground(w.x, w.y)
				S[c] = minf(S[c], gy[c] + open_y)
	L.skirt = {"x0": x0, "z0": z0, "nx": nx, "nz": nz, "cell": cell, "S": S}
	# radio exterior: hasta dónde la ladera sobresale del terreno
	var out := float(L.r)
	for j in range(0, nz, 2):
		for i in range(0, nx, 2):
			var q := to_world(L, x0 + (i + 0.5) * cell, z0 + (j + 0.5) * cell)
			if float(S[j * nx + i]) > T.ground(q.x, q.y) + 0.3:
				out = maxf(out, JS.hypot(q.x - float(L.x), q.y - float(L.z)))
	L.out = out + 2.0


## Altura de la ladera en world x,z (bilineal), o -1e9 fuera de la rejilla.
static func skirt_h(L: Dictionary, x: float, z: float) -> float:
	var K: Dictionary = L.skirt
	var m := to_model(L, x, z)
	var fi := (m.x - float(K.x0)) / float(K.cell) - 0.5
	var fj := (m.y - float(K.z0)) / float(K.cell) - 0.5
	var nx: int = K.nx
	if fi < 0.0 or fj < 0.0 or fi >= nx - 1 or fj >= int(K.nz) - 1:
		return -1e9
	var i := int(fi)
	var j := int(fj)
	var S: PackedFloat32Array = K.S
	var u := fi - i
	var v := fj - j
	return lerpf(lerpf(S[j * nx + i], S[j * nx + i + 1], u), lerpf(S[(j + 1) * nx + i], S[(j + 1) * nx + i + 1], u), v)


## Suelo de la montaña: el suelo horneado del pueblo, y fuera de él la ladera.
static func floor_h(L: Dictionary, x: float, z: float) -> float:
	var f := walk_floor(L, x, z)
	return f if f > -1e8 else skirt_h(L, x, z)


## Model cell (i,j) for a model point, or (-1,-1) outside the bake grid.
static func _cell_of(D: Dictionary, m: Vector2) -> Vector2i:
	var i := int(floorf((m.x - float(D.x0)) / float(D.cell)))
	var j := int(floorf((m.y - float(D.z0)) / float(D.cell)))
	if i < 0 or j < 0 or i >= int(D.nx) or j >= int(D.nz):
		return Vector2i(-1, -1)
	return Vector2i(i, j)


static func _cell_center(D: Dictionary, i: int, j: int) -> Vector2:
	return Vector2(float(D.x0) + (i + 0.5) * float(D.cell), float(D.z0) + (j + 0.5) * float(D.cell))


## Adds the landmark's surface (floor + mountainside) and wall circles; returns the circles.
static func add_walk(w, L: Dictionary) -> Array:
	var D := walk_data(String(L.walk))
	var made: Array = []
	if D.is_empty():
		return made
	var keep: Array = (pois(w) + [[DRAGON_SITE.x, DRAGON_SITE.y, 30.0, false]]).filter(func(q): return JS.hypot(float(q[0]) - float(L.x), float(q[1]) - float(L.z)) < TOWN_FOOT + 75.0 + float(q[2]) and JS.hypot(float(q[0]) - float(L.x), float(q[1]) - float(L.z)) > TOWN_FOOT)
	make_skirt(L, keep)
	var s: float = float(L.s)
	var cell: float = D.cell
	var nx: int = D.nx
	var nz: int = D.nz
	var F: PackedFloat32Array = D.F
	var O: PackedByteArray = D.O
	var o: float = float(L.out)
	w.cols.surfs.append({"x0": float(L.x) - o, "x1": float(L.x) + o, "z0": float(L.z) - o, "z1": float(L.z) + o,
		"h": func(x: float, z: float) -> float: return floor_h(L, x, z), "lm": L.k})
	# wall circles on the edges of the walkable region
	var r := WALL_R * cell * s
	for j in nz:
		for i in nx:
			var c := j * nx + i
			var f: float = F[c]
			if is_nan(f):
				continue
			var mc := _cell_center(D, i, j)
			for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var a: int = i + dd.x
				var b: int = j + dd.y
				var wall := false
				# Only solid building mass blocks. Open edges and terrace steps have no circle: you can
				# drop off any ledge, and climbing onto a higher floor is stopped one way only by
				# Collision.ledge_blocked (player_sim.gd), so there are no invisible walls.
				var n := -1
				if a >= 0 and b >= 0 and a < nx and b < nz:
					n = b * nx + a
					wall = is_nan(F[n]) and O[n] == 1
				if wall:
					var e := mc + Vector2(dd.x, dd.y) * cell * 0.5
					var q := to_world(L, e.x, e.y)
					# a finite pillar (collision.gd heights): from below the floor / terrain up to the top of the
					# building mass next to it, so flying over the town is free
					var base := minf(world_y(L, f), T.ground(q.x, q.y))
					var top := maxf(world_y(L, float(D.H[n])), world_y(L, f) + 2.5)
					made.append(w.cols.set_span(w.cols.add_col(q.x, q.y, r, null, -1, false), base - 2.0, top))
	return made


## Removes (like worldgen's clear) the trees, rocks, bushes and cacti under the footprint.
static func clear_resources(w, L: Dictionary) -> int:
	var n := 0
	var D := walk_data(String(L.walk))
	for kind in ["tree", "rock", "bush", "cactus"]:
		var arr: Array = w.cacti if kind == "cactus" else (w.trees if kind == "tree" else (w.rocks if kind == "rock" else w.bushes))
		for i in arr.size():
			var o: Dictionary = arr[i]
			if JS.hypot(float(o.x) - float(L.x), float(o.z) - float(L.z)) > float(L.out) + 8.0:
				continue
			if not covers(L, float(o.x), float(o.z), 3.0) and floor_h(L, float(o.x), float(o.z)) <= T.ground(float(o.x), float(o.z)) + 0.2:
				continue
			o.removed = true
			var c = o.get("col")
			if c == null and kind == "cactus":
				for q in w.cols.near_cols(o.x, o.z):
					if q.t == "cactus" and int(q.i) == i:
						c = q
						break
			if c != null:
				c.off = true
			n += 1
	return n


## True where the model stands (an occupied or walkable cell within `margin` metres).
static func covers(L: Dictionary, x: float, z: float, margin: float = 0.0) -> bool:
	var D := walk_data(String(L.walk))
	if D.is_empty():
		return false
	var m := to_model(L, x, z)
	var cell: float = D.cell
	var rc := int(ceilf(margin / float(L.s) / cell))
	var ci := int(floorf((m.x - float(D.x0)) / cell))
	var cj := int(floorf((m.y - float(D.z0)) / cell))
	for j in range(cj - rc, cj + rc + 1):
		for i in range(ci - rc, ci + rc + 1):
			if i < 0 or j < 0 or i >= int(D.nx) or j >= int(D.nz):
				continue
			var c := j * int(D.nx) + i
			if D.O[c] == 1 or not is_nan(D.F[c]):
				return true
	return false


## Camera occlusion (main.gd _update_cam): true when world point x,y,z is inside the mountain (under the town
## floor or the mountainside) or inside a building's mass. The camera then pulls in towards the player, as
## underground (dungeons.gd cam_blocked).
const CAM_PAD := 0.3
static func cam_blocked(w, x: float, y: float, z: float) -> bool:
	for L in list(w):
		if JS.hypot(x - float(L.x), z - float(L.z)) > float(L.out) + 2.0:
			continue
		var D := walk_data(String(L.walk))
		if D.is_empty():
			continue
		var f := floor_h(L, x, z)
		if f > T.ground(x, z) + CAM_PAD and y < f + CAM_PAD:
			return true
		var ci := _cell_of(D, to_model(L, x, z))
		if ci.x < 0:
			continue
		var c: int = ci.y * int(D.nx) + ci.x
		if is_nan(D.F[c]) and D.O[c] == 1 and y < world_y(L, float(D.H[c])) + CAM_PAD and y > float(L.y):
			return true
	return false


## Old saves (save_game.gd load_game): a position now inside the mountain or inside a building's mass moves up
## onto the ground / to the nearest walkable cell; anywhere else pos is returned as is.
static func rescue(w, pos: Vector3) -> Vector3:
	for L in list(w):
		if JS.hypot(pos.x - float(L.x), pos.z - float(L.z)) > float(L.out):
			continue
		var D := walk_data(String(L.walk))
		if D.is_empty():
			continue
		var m := to_model(L, pos.x, pos.z)
		var ci := _cell_of(D, m)
		var f := floor_h(L, pos.x, pos.z)
		var c: int = -1 if ci.x < 0 else ci.y * int(D.nx) + ci.x
		if c < 0 or not is_nan(D.F[c]) or D.O[c] == 0:
			if f > T.ground(pos.x, pos.z) + 0.5 and pos.y < f - 0.5:
				pos.y = f
			continue
		var best := -1
		var bd := 1e18
		for j in int(D.nz):
			for i in int(D.nx):
				var k: int = j * int(D.nx) + i
				if is_nan(D.F[k]):
					continue
				var dd: float = _cell_center(D, i, j).distance_squared_to(m)
				if dd < bd:
					bd = dd
					best = k
		if best >= 0:
			var q := _cell_center(D, best % int(D.nx), best / int(D.nx))
			var wq := to_world(L, q.x, q.y)
			return Vector3(wq.x, world_y(L, D.F[best]), wq.y)
	return pos


## World points of walkable cells of L whose floor is within [ylo, yhi] model units (townsfolk spots,
## guard posts). Every `stride` cells.
static func walk_spots(L: Dictionary, ylo: float, yhi: float, stride: int = 4) -> Array:
	var D := walk_data(String(L.walk))
	var out: Array = []
	if D.is_empty():
		return out
	for j in range(0, int(D.nz), stride):
		for i in range(0, int(D.nx), stride):
			var f: float = D.F[j * int(D.nx) + i]
			if is_nan(f) or f < ylo or f > yhi:
				continue
			var mc := _cell_center(D, i, j)
			out.append(to_world(L, mc.x, mc.y))
	return out
