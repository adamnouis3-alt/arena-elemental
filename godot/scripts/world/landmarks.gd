## Landmarks of the open world (not in the reference): the Torre Oscura in its dark zone, the «Tierras
## Sombrías», and the Salón de la Colina, the dwarves' hill town. Pure data, no nodes, no `w.rnd` draws.
## Call place(w) once AFTER worldgen.gd and CivsGen.generate(w): the sites keep clear of the plaza, the
## settlements, camps, markets, village, ruins, lairs and of each other.
##
## Both models are the user's glTF landmarks (assets/capitals/), scaled by TOWER_S / TOWN_S and turned about
## y. Their walkable floors come from data/landmark_walk.json, baked from the same glTF files by
## tools/bake_landmark_walk.py: per cell of the model grid the floor height reached by walking in from the
## entrance (escalinata of the tower, gate of the town), or null. At runtime (add_walk) every landmark gets
##  * one collision surface (collision.gd surfs) whose height is the baked floor (bilinear on stairs/slopes);
##  * wall circles on every cell edge between a walkable cell and an occupied / outside / much higher one,
##    except the entrance, so the models are entered only by their door;
##  * an apron ramp from the entrance down to the terrain (the base sits at the highest ground under it).
## The tower is exterior-only: escalinata, gatehouse and the courtyard round the keep are walkable; the keep and
## the watchtowers are solid (no cut-out door, no interior). L.keep = {x, z, y}: the keep's centre and plinth.
## The bake also gives H, the top of the geometry per cell: cam_blocked() keeps the camera out of solid mass.
## The dark zone is an overlay (dark_k): Terrain.height/biome are untouched; the terrain colour, trees,
## bushes, grass and light are tinted by the visual layer.
## Records live in w.get_meta("landmarks"); they are not saved, every load / co-op peer rebuilds them.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")

const WALK_PATH := "res://data/landmark_walk.json"

const TOWER_KEY := "torre_oscura"
const TOWER_NAME := "Torre Oscura"
const TOWER_MODEL := "res://assets/capitals/torre_oscura.gltf"
const TOWER_S := 0.25 # keep ~26 m across, 160 m tall (must match tools/bake_landmark_walk.py)
const TOWER_FOOT := 50.0 # footprint radius (m): the stepped octagon is 320 x 290 model units
const TOWER_MIN_D := 200.0 # distance of the tower from the plaza
const KEEP_C := Vector2(1.0, -11.0) # model x,z of the keep's centre
const KEEP_FLOOR := 38.5 # model y of the plinth / keep hall floor
const COURT_Y := 21.0 # model y of the courtyard
const TOWER_ENTRY := Rect2(-10.0, 138.0, 20.0, 30.0) # model x,z rect of the escalinata foot (no wall circles)
const TOWER_FOOT_M := Vector2(0.0, 146.0) # model x,z of the stair foot, apron starts there

const ZONE_NAME := "Tierras Sombrías"
const ZONE_R := 105.0 # radius of the dark zone around the tower
const ZONE_EDGE := 0.3 # outer fraction of the radius that fades

const TOWN_KEY := "salon_colina"
const TOWN_NAME := "Salón de la Colina"
const TOWN_MODEL := "res://assets/capitals/salon_colina.gltf"
const TOWN_S := 0.42 # hill ~110 m across, ~19 m high (must match the bake)
const TOWN_FOOT := 57.0
const TOWN_ENTRY := Rect2(-10.0, 118.0, 24.0, 20.0)
const TOWN_FOOT_M := Vector2(2.0, 126.0)
const TOWN_HALL := Vector2(1.0, 5.0) # model x,z of the great hall

const WALL_R := 0.5 # wall circle radius in cells (circles on cell edges, spaced one cell)
const STEP_WALL := 1.5 # metres: neighbour floors differing more get a wall circle
const SMOOTH := 1.5 # metres: bilinear floor when the 4 cells differ less (stairs, slopes)
const APRON_SLOPE := 0.45
const APRON_HALF := 3.0
const APRON_MAX := 50.0


# ---------------- placement ----------------
## Places the tower (with its dark zone) and the town once and returns the list. No w.rnd draws.
static func place(w) -> Array:
	if w.has_meta("landmarks"):
		return w.get_meta("landmarks")
	var lst: Array = []
	w.set_meta("landmarks", lst)
	var hg := HeightGrid.new()
	var L := find_tower_site(w, hg)
	if not L.is_empty():
		_finish(w, L, TOWER_KEY, TOWER_NAME, TOWER_MODEL, "torre", TOWER_FOOT)
		L.zone = {"x": L.x, "z": L.z, "r": ZONE_R}
		var kc := to_world(L, KEEP_C.x, KEEP_C.y)
		L.keep = {"x": kc.x, "z": kc.y, "y": world_y(L, KEEP_FLOOR)}
		lst.append(L)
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


static func tower(w) -> Dictionary:
	return by_key(w, TOWER_KEY)


static func town(w) -> Dictionary:
	return by_key(w, TOWN_KEY)


## Place name for hud.place_name(): the tower or the town, or "" (hud.gd names the dark zone itself, after
## the camps / lairs / ruins that may lie in it).
static func name_at(w, x: float, z: float) -> String:
	for L in list(w):
		if JS.hypot(x - float(L.x), z - float(L.z)) < float(L.r) + 6.0:
			return String(L.n)
	return ""


## 0 outside the dark zone, 1 in its core, smooth in between.
static func dark_k(w, x: float, z: float) -> float:
	var L := tower(w)
	if L.is_empty():
		return 0.0
	return zone_k(L.zone, x, z)


static func zone_k(Z: Dictionary, x: float, z: float) -> float:
	var r: float = float(Z.r)
	var d := JS.hypot(x - float(Z.x), z - float(Z.z))
	return 1.0 - JS.smooth(r * (1.0 - ZONE_EDGE), r, d)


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


## Deterministic search (no randomness) for the tower: >= TOWER_MIN_D from the plaza, inside the map, dry,
## flat (spread of the ground under the footprint), clear of every POI; strict pass first (no settlement,
## camp, market or village inside the dark zone, no lair/ruin near), then relaxed passes. The front (stairs)
## faces the quarter turn with the highest ground at the stair foot (shortest apron; the plaza side on ties),
## always a quarter turn so the door boxes stay axis-aligned. The map is hilly: the ground under the footprint
## spreads ~20 m at best, so the base sits on the highest ground and the visual adds a crag under the low side.
static func find_tower_site(w, hg = null) -> Dictionary:
	if hg == null:
		hg = HeightGrid.new()
	var poi := pois(w)
	var lim := T.HALF - 22.0 - TOWER_FOOT
	for pass_ in 3:
		var best := {}
		var x := -lim
		while x <= lim:
			var z := -lim
			while z <= lim:
				var d0 := JS.hypot(x, z)
				if d0 >= TOWER_MIN_D:
					var L := _eval_tower(x, z, poi, hg, pass_)
					if not L.is_empty() and (best.is_empty() or float(L.score) < float(best.score)):
						best = L
				z += 6.0
			x += 6.0
		if not best.is_empty():
			best.pass = pass_
			return best
	return {}


static func _eval_tower(x: float, z: float, poi: Array, hg, pass_: int) -> Dictionary:
	var sp := _ground_span(hg, x, z, TOWER_FOOT)
	if sp.x < 1.5:
		return {}
	var spread := sp.y - sp.x
	if spread > float([24.0, 28.0, 34.0][pass_]): # the hilly map has no 100 m spot flatter than ~20 m: the tower stands on a crag (landmark_visual.gd foundation)
		return {}
	var zone: float = ZONE_R * float([0.85, 0.55, 0.0][pass_])
	var pen := 0.0
	for q in poi:
		var d := JS.hypot(float(q[0]) - x, float(q[1]) - z)
		if d < TOWER_FOOT + float(q[2]) + 6.0:
			return {}
		if bool(q[3]) and d < zone + float(q[2]):
			return {}
		if d < ZONE_R + float(q[2]):
			pen += 3.0 if bool(q[3]) else 0.5
	# front: the quarter turn whose stair foot has the highest ground (shortest apron), ties towards the plaza
	var ideal := snappedf(atan2(-x, -z), PI / 2)
	var rot := ideal
	var drop := 1e9
	for k in 4:
		var r := ideal + k * PI / 2
		var fd := TOWER_FOOT_M.y * TOWER_S + 4.0
		var dr: float = sp.y - hg.at(x + sin(r) * fd, z + cos(r) * fd)
		if dr < drop - 0.5:
			drop = dr
			rot = wrapf(r, -PI, PI)
	return {"x": x, "z": z, "rot": rot, "s": TOWER_S, "score": spread + pen + drop * 0.5 + absf(JS.hypot(x, z) - TOWER_MIN_D) * 0.01, "lo": sp.x, "hi": sp.y}


## The town: next to the dwarves' settlement (civs_gen.gd) when there is one, else anywhere; clear of the
## plaza, every POI, the tower and its dark zone; the gate faces the settlement (or the plaza).
static func find_town_site(w, hg = null) -> Dictionary:
	if hg == null:
		hg = HeightGrid.new()
	var poi := pois(w)
	var Tw := tower(w)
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
				var L := _eval_town(x, z, poi, hg, pass_, Tw, c)
				if not L.is_empty() and (best.is_empty() or float(L.score) < float(best.score)):
					best = L
				z += 6.0
			x += 6.0
		if not best.is_empty():
			return best
	return {}


static func _eval_town(x: float, z: float, poi: Array, hg, pass_: int, Tw: Dictionary, c) -> Dictionary:
	if JS.hypot(x, z) < T.PLAZA + TOWN_FOOT + 30.0:
		return {}
	if not Tw.is_empty() and JS.hypot(x - float(Tw.x), z - float(Tw.z)) < ZONE_R + TOWN_FOOT * float([0.6, 0.2, -0.3][pass_]):
		return {}
	var sp := _ground_span(hg, x, z, TOWN_FOOT)
	if sp.x < 1.5:
		return {}
	var spread := sp.y - sp.x
	if spread > float([24.0, 28.0, 34.0][pass_]): # crag foundation as for the tower
		return {}
	for q in poi:
		if JS.hypot(float(q[0]) - x, float(q[1]) - z) < TOWN_FOOT + float(q[2]) + 6.0:
			return {}
	var tx := 0.0
	var tz := 0.0
	var dc := 0.0
	if c != null:
		tx = float(c.x)
		tz = float(c.z)
		dc = JS.hypot(tx - x, tz - z)
	var rot := atan2(tx - x, tz - z)
	return {"x": x, "z": z, "rot": rot, "s": TOWN_S, "score": spread + dc * 0.05, "lo": sp.x, "hi": sp.y}


## Common finishing: exact base height, name, walk data (surface, walls, apron), cleared resources.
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
	var i0 := int(floorf(fi))
	var j0 := int(floorf(fj))
	if i0 >= 0 and j0 >= 0 and i0 + 1 < nx and j0 + 1 < nz:
		var a: float = F[j0 * nx + i0]
		var b: float = F[j0 * nx + i0 + 1]
		var c: float = F[(j0 + 1) * nx + i0]
		var d: float = F[(j0 + 1) * nx + i0 + 1]
		if not (is_nan(a) or is_nan(b) or is_nan(c) or is_nan(d)):
			if maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d)) <= SMOOTH / float(L.s):
				var u := fi - i0
				var v := fj - j0
				fn = lerpf(lerpf(a, b, u), lerpf(c, d, u), v)
	return world_y(L, fn)


## Apron ramp in front of the entrance (world y or -1e9): from the stair foot down at APRON_SLOPE.
static func apron_h(L: Dictionary, x: float, z: float) -> float:
	var A: Dictionary = L.apron
	var m := to_model(L, x, z)
	var s: float = float(L.s)
	var along := (m.y - float(A.mz)) * s
	var side := absf(m.x - float(A.mx)) * s
	if along < -0.5 or along > float(A.len) or side > APRON_HALF:
		return -1e9
	return float(A.y) - maxf(0.0, along) * APRON_SLOPE


## Extra ramps (not in the reference): the landmark stands on a foundation above the terrain, so besides
## the front apron up to RAMPS_MAX more ramps run from open floor edges (no building mass) down to the
## terrain on other sides, shortest first and at least RAMP_SPREAD apart (angle around the centre).
const RAMPS_MAX := 5
const RAMP_LEN_MAX := 60.0
const RAMP_SPREAD := 0.9


static func ramp_h(L: Dictionary, R: Dictionary, x: float, z: float) -> float:
	var m := to_model(L, x, z)
	var s: float = float(L.s)
	var rel := (m - Vector2(float(R.mx), float(R.mz))) * s
	var dir := Vector2(float(R.dx), float(R.dz))
	var along := rel.dot(dir)
	var side := absf(rel.dot(Vector2(dir.y, -dir.x)))
	if along < -0.5 or along > float(R.len) or side > APRON_HALF:
		return -1e9
	return float(R.y) - maxf(0.0, along) * APRON_SLOPE


## Model cell (i,j) for a model point, or (-1,-1) outside the bake grid.
static func _cell_of(D: Dictionary, m: Vector2) -> Vector2i:
	var i := int(floorf((m.x - float(D.x0)) / float(D.cell)))
	var j := int(floorf((m.y - float(D.z0)) / float(D.cell)))
	if i < 0 or j < 0 or i >= int(D.nx) or j >= int(D.nz):
		return Vector2i(-1, -1)
	return Vector2i(i, j)


static func add_ramps(w, L: Dictionary, D: Dictionary) -> void:
	var s: float = float(L.s)
	var cell: float = D.cell
	var nx: int = D.nx
	var nz: int = D.nz
	var F: PackedFloat32Array = D.F
	var O: PackedByteArray = D.O
	var c0 := Vector2(float(L.x), float(L.z))
	var cands: Array = []
	for j in range(0, nz, 2):
		for i in range(0, nx, 2):
			var f: float = F[j * nx + i]
			if is_nan(f):
				continue
			var fy := world_y(L, f)
			for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var a: int = i + dd.x
				var b: int = j + dd.y
				if a >= 0 and b >= 0 and a < nx and b < nz and (not is_nan(F[b * nx + a]) or O[b * nx + a] == 1):
					continue # not an open edge
				var dir := Vector2(dd.x, dd.y)
				var st: Vector2 = _cell_center(D, i, j) + dir * cell * 0.5
				var ln := 0.0
				var ok := true
				while ln <= RAMP_LEN_MAX:
					var mq: Vector2 = st + dir * (ln / s)
					var ci := _cell_of(D, mq)
					if ln > 1.0 and ci.x >= 0 and (not is_nan(F[ci.y * nx + ci.x]) or O[ci.y * nx + ci.x] == 1):
						ok = false # runs back over the model
						break
					var q := to_world(L, mq.x, mq.y)
					if fy - ln * APRON_SLOPE <= T.ground(q.x, q.y):
						break
					ln += 1.0
				if not ok or ln > RAMP_LEN_MAX or ln < 1.5:
					continue # unreachable, or already level with the terrain (walk straight in)
				var wq := to_world(L, st.x, st.y)
				var wd: Vector2 = to_world(L, st.x + dir.x, st.y + dir.y) - wq
				if wd.dot(wq - c0) <= 0.0:
					continue # must point away from the centre
				cands.append({"mx": st.x, "mz": st.y, "dx": dir.x, "dz": dir.y, "y": fy, "len": ln, "ang": atan2(wq.y - c0.y, wq.x - c0.x)})
	cands.sort_custom(func(p, q): return float(p.len) < float(q.len))
	var taken: Array = []
	if L.has("apron") and float(L.apron.len) > 0.0:
		var fa := to_world(L, float(L.apron.mx), float(L.apron.mz))
		taken.append(atan2(fa.y - c0.y, fa.x - c0.x))
	var ramps: Array = []
	for R in cands:
		if ramps.size() >= RAMPS_MAX:
			break
		if taken.any(func(a): return absf(JS.wrap_a(float(R.ang) - float(a))) < RAMP_SPREAD):
			continue
		taken.append(R.ang)
		ramps.append(R)
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		var dir := Vector2(float(R.dx), float(R.dz))
		var pp := Vector2(dir.y, -dir.x)
		for sd in [-1.0, 1.0]:
			for az in [-0.5, float(R.len)]:
				var mq: Vector2 = Vector2(float(R.mx), float(R.mz)) + (dir * az + pp * sd * APRON_HALF) / s
				var cq := to_world(L, mq.x, mq.y)
				lo = Vector2(minf(lo.x, cq.x), minf(lo.y, cq.y))
				hi = Vector2(maxf(hi.x, cq.x), maxf(hi.y, cq.y))
		var RR: Dictionary = R
		w.cols.surfs.append({"x0": lo.x, "x1": hi.x, "z0": lo.y, "z1": hi.y, "h": func(x: float, z: float) -> float: return ramp_h(L, RR, x, z), "lm": L.k})
	L.ramps = ramps


## True on any of the landmark's ramps (front apron or the extra ones).
static func on_ramp(L: Dictionary, x: float, z: float) -> bool:
	if L.has("apron") and float(L.apron.len) > 0.0 and apron_h(L, x, z) > -1e8:
		return true
	for R in L.get("ramps", []):
		if ramp_h(L, R, x, z) > -1e8:
			return true
	return false


static func _cell_center(D: Dictionary, i: int, j: int) -> Vector2:
	return Vector2(float(D.x0) + (i + 0.5) * float(D.cell), float(D.z0) + (j + 0.5) * float(D.cell))


## Adds the landmark's surface, apron and wall circles; returns the circles.
static func add_walk(w, L: Dictionary) -> Array:
	var D := walk_data(String(L.walk))
	var made: Array = []
	if D.is_empty():
		return made
	var s: float = float(L.s)
	var cell: float = D.cell
	var nx: int = D.nx
	var nz: int = D.nz
	var F: PackedFloat32Array = D.F
	var O: PackedByteArray = D.O
	# surface over the model's bounding box
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in [Vector2(D.x0, D.z0), Vector2(float(D.x0) + nx * cell, D.z0), Vector2(D.x0, float(D.z0) + nz * cell), Vector2(float(D.x0) + nx * cell, float(D.z0) + nz * cell)]:
		var q := to_world(L, p.x, p.y)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	w.cols.surfs.append({"x0": lo.x, "x1": hi.x, "z0": lo.y, "z1": hi.y, "h": func(x: float, z: float) -> float: return walk_floor(L, x, z), "lm": L.k})
	# apron: from the stair foot outwards until it meets the terrain
	var footm: Vector2 = TOWER_FOOT_M if String(L.walk) == "torre" else TOWN_FOOT_M
	var fw := to_world(L, footm.x, footm.y)
	var fy := walk_floor(L, fw.x, fw.y)
	if fy < -1e8:
		fy = float(L.y)
	var A := {"mx": footm.x, "mz": footm.y, "y": fy, "len": 0.0}
	var ln := 0.0
	while ln < APRON_MAX:
		var q := to_world(L, footm.x, footm.y + ln / s)
		if fy - ln * APRON_SLOPE <= T.ground(q.x, q.y):
			break
		ln += 0.5
	A.len = ln
	L.apron = A
	if ln > 0.0:
		var alo := Vector2(1e9, 1e9)
		var ahi := Vector2(-1e9, -1e9)
		for sx in [-1.0, 1.0]:
			for az in [-0.5, ln]:
				var cq := to_world(L, footm.x + sx * APRON_HALF / s, footm.y + az / s)
				alo = Vector2(minf(alo.x, cq.x), minf(alo.y, cq.y))
				ahi = Vector2(maxf(ahi.x, cq.x), maxf(ahi.y, cq.y))
		w.cols.surfs.append({"x0": alo.x, "x1": ahi.x, "z0": alo.y, "z1": ahi.y, "h": func(x: float, z: float) -> float: return apron_h(L, x, z), "lm": L.k})
		# no fence circles along the ramp: stepping off it is a drop, and the ledge rule keeps you from
		# climbing onto it from the side
	add_ramps(w, L, D)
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
					if not _near_ramp_top(L, q):
						# a finite pillar (collision.gd heights): from below the floor / terrain up to the top of the
						# building mass next to it, so flying over the town is free
						var base := minf(world_y(L, f), T.ground(q.x, q.y))
						var top := maxf(world_y(L, float(D.H[n])), world_y(L, f) + 2.5)
						made.append(w.cols.set_span(w.cols.add_col(q.x, q.y, r, null, -1, false), base - 2.0, top))
	return made


## A wall circle at a ramp's top would close it: keep the full ramp width open there.
static func _near_ramp_top(L: Dictionary, q: Vector2) -> bool:
	var m := to_model(L, q.x, q.y)
	var s: float = float(L.s)
	for R in L.get("ramps", []):
		var rel := (m - Vector2(float(R.mx), float(R.mz))) * s
		var dir := Vector2(float(R.dx), float(R.dz))
		var along := rel.dot(dir)
		if along > -2.0 and along < 1.0 and absf(rel.dot(Vector2(dir.y, -dir.x))) < APRON_HALF + 0.6:
			return true
	return false


## Removes (like worldgen's clear) the trees, rocks, bushes and cacti under the footprint.
static func clear_resources(w, L: Dictionary) -> int:
	var n := 0
	var D := walk_data(String(L.walk))
	for kind in ["tree", "rock", "bush", "cactus"]:
		var arr: Array = w.cacti if kind == "cactus" else (w.trees if kind == "tree" else (w.rocks if kind == "rock" else w.bushes))
		for i in arr.size():
			var o: Dictionary = arr[i]
			if JS.hypot(float(o.x) - float(L.x), float(o.z) - float(L.z)) > float(L.r) + 8.0 + RAMP_LEN_MAX:
				continue
			if not covers(L, float(o.x), float(o.z), 3.0) and not on_ramp(L, o.x, o.z):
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


## Camera occlusion (main.gd _update_cam): true when world point x,y,z is inside a landmark's solid mass (an
## occupied, non-walkable cell below the top of its geometry) or under a walkable floor. The camera then
## pulls in towards the player, as underground (dungeons.gd cam_blocked).
const CAM_PAD := 0.3
static func cam_blocked(w, x: float, y: float, z: float) -> bool:
	for L in list(w):
		if JS.hypot(x - float(L.x), z - float(L.z)) > float(L.r) + 12.0:
			continue
		var D := walk_data(String(L.walk))
		if D.is_empty():
			continue
		var ci := _cell_of(D, to_model(L, x, z))
		if ci.x < 0:
			continue
		var c: int = ci.y * int(D.nx) + ci.x
		var f: float = D.F[c]
		if not is_nan(f):
			if y < world_y(L, f) + CAM_PAD:
				return true
		elif D.O[c] == 1 and y < world_y(L, float(D.H[c])) + CAM_PAD:
			return true
	return false


## Old saves (save_game.gd load_game): a position inside a landmark's solid mass (e.g. the tower keep's
## removed interior) moves to the nearest walkable cell of that landmark; anywhere else pos is returned as is.
static func rescue(w, pos: Vector3) -> Vector3:
	for L in list(w):
		if JS.hypot(pos.x - float(L.x), pos.z - float(L.z)) > float(L.r) + 6.0:
			continue
		var D := walk_data(String(L.walk))
		if D.is_empty():
			continue
		var m := to_model(L, pos.x, pos.z)
		var ci := _cell_of(D, m)
		if ci.x < 0:
			continue
		var c: int = ci.y * int(D.nx) + ci.x
		if not is_nan(D.F[c]) or D.O[c] == 0 or on_ramp(L, pos.x, pos.z):
			continue # on a floor, or on open ground
		if pos.y < T.ground(pos.x, pos.z) + 0.5:
			continue # on the terrain against the model: not inside it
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
