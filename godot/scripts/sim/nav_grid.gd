## Coarse walkability grids for NPC tactics (tactics.gd). Not in the reference; no nodes, host-side only.
##
## A grid covers a square region (a camp and its surroundings, or an ad-hoc area around a fight) in CELL m cells:
##   blk  bit 1 static blocker (collider circle + CLEAR_R, player building box), bit 2 water (terrain < WATER),
##        bit 4 dynamic blocker (a camp gate collider: walkable only while every gate collider there is `off`),
##        bit 8 landmark floor (h holds the floor top; ledges between cells over STEP_UP are not walkable).
##   comp connected component of walkable cells (current gate state; relabelled when a gate opens / shuts).
## Fields: a BFS distance field from a target's strike cells (cells near it whose height is within ELEV of the
## target), so a melee NPC can follow the gradient around walls, through gates and up ramps.
##
## Cost is bounded: every piece of work is counted in units (≈ one cell visit) against BUDGET per sim step
## (frame = w.T). Grids are built and labelled incrementally by pump() (at most PUMP_SHARE of the budget), fields
## too; queries that need a lump of work (cover search) ask can_spend() first and retry next frame otherwise.
## Grids are cached (MAX_GRIDS, LRU, GRID_TTL s); fields per (grid, target) (MAX_FIELDS).
## All state lives in w.get_meta("nav") (never saved, never sent to co-op clients).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const CELL := 1.0
const CLEAR_R := 0.35 # NPC clearance added to collider radii
const WATER := -0.4 # mobs.gd: creatures never walk where the terrain is below this
const STEP_UP := 0.6 # collision.gd STEP_UP
const DROP := 1.2 # mobs.gd: a creature does not drop more than this off a landmark floor
const ELEV := 2.0 # a target this far above / below the cell cannot be struck from it (melee dy < 2.2)
const BUDGET := 1200 # work units per sim step
const PUMP_SHARE := 0.4 # share of the budget the background jobs (build / label / fields) may use
const MAX_GRIDS := 6
const MAX_FIELDS := 10
const GRID_TTL := 45.0
const FIELD_IDLE := 3.0 # a field nobody asked for in this long is dropped
const REFIELD_MOVE := 2.5 # the target moved this far: the field restarts
const REFIELD_AGE := 1.0
const DI := [1, -1, 0, 0, 1, 1, -1, -1]
const DJ := [0, 0, 1, -1, 1, -1, 1, -1]


# ======================================================================= state / budget
static func st(w) -> Dictionary:
	if not w.has_meta("nav"):
		w.set_meta("nav", {"grids": {}, "fields": {}, "used": 0, "fT": -1.0, "max_used": 0, "frames": 0, "rr": 0})
	var S: Dictionary = w.get_meta("nav")
	if float(S.fT) != float(w.T):
		S.fT = float(w.T)
		S.used = 0
		S.frames = int(S.frames) + 1
	return S


static func left(w) -> int:
	var S := st(w)
	return BUDGET - int(S.used)


static func can_spend(w, n: int) -> bool:
	return left(w) >= n


static func spend(w, n: int) -> void:
	var S := st(w)
	S.used = int(S.used) + n
	S.max_used = maxi(int(S.max_used), int(S.used))


static func reset(w) -> void:
	if w.has_meta("nav"):
		w.remove_meta("nav")


# ======================================================================= grids
## Cached grid that holds both points (with margin), else a new one: the camp's when the camp holds them,
## otherwise an area around their midpoint.
static func grid_for(w, a: Vector3, b: Vector3, camp = null) -> Dictionary:
	var S := st(w)
	if camp != null: # camp members: the camp's grid while they are in it (a target beyond it is clamped to its edge)
		var Gc := camp_grid(w, camp)
		if _holds(Gc, a.x, a.z, 3.0):
			return Gc
	var best = null
	for G in S.grids.values():
		if _holds(G, a.x, a.z, 3.0) and _holds(G, b.x, b.z, 3.0):
			if best == null or (bool(G.camp) and not bool(best.camp)):
				best = G
	if best != null:
		best.used_t = float(w.T)
		return best
	var cx := snappedf((a.x + b.x) * 0.5, 16.0)
	var cz := snappedf((a.z + b.z) * 0.5, 16.0)
	var ext := maxf(maxf(absf(a.x - cx), absf(a.z - cz)), maxf(absf(b.x - cx), absf(b.z - cz)))
	var half := minf(ceilf(clampf(ext + 10.0, 24.0, 48.0) / 8.0) * 8.0, 48.0)
	return _grid(w, "a%d,%d,%d" % [int(cx), int(cz), int(half)], cx, cz, half, false)


## A target beyond the grid is taken at the nearest point 2 m inside its edge (flag: clamped).
static func clamp_in(G: Dictionary, p: Vector3) -> Array:
	var e: float = float(G.n) * CELL
	var x := clampf(p.x, float(G.x0) + 2.0, float(G.x0) + e - 2.0)
	var z := clampf(p.z, float(G.z0) + 2.0, float(G.z0) + e - 2.0)
	return [Vector3(x, p.y, z), x != p.x or z != p.z]


## The grid of a camp / settlement: the ring and 30 m around it.
static func camp_grid(w, c: Dictionary) -> Dictionary:
	return _grid(w, "c%d" % int(c.get("i", 0)), float(c.x), float(c.z), float(c.get("R", 20.0)) + 30.0, true)


static func _grid(w, key: String, cx: float, cz: float, half: float, camp: bool) -> Dictionary:
	var S := st(w)
	var G = S.grids.get(key)
	if G != null and float(w.T) - float(G.t0) > GRID_TTL and bool(G.ready):
		S.grids.erase(key) # trees felled, buildings placed: rebuild now and then
		G = null
	if G != null:
		G.used_t = float(w.T)
		return G
	if S.grids.size() >= MAX_GRIDS: # LRU
		var old = null
		for k in S.grids:
			if old == null or float(S.grids[k].used_t) < float(S.grids[old].used_t):
				old = k
		_drop_grid(w, old)
	var n := int(ceilf(half * 2.0 / CELL))
	var x0 := cx - n * CELL * 0.5
	var z0 := cz - n * CELL * 0.5
	var blk := PackedByteArray()
	blk.resize(n * n)
	blk.fill(0)
	var h := PackedFloat32Array()
	h.resize(n * n)
	h.fill(0.0)
	var comp := PackedInt32Array()
	comp.resize(n * n)
	comp.fill(0)
	G = {"key": key, "x0": x0, "z0": z0, "n": n, "blk": blk, "h": h, "comp": comp, "dyn": {}, "dcols": [], "camp": camp,
		"phase": 0, "cur": 0, "ready": false, "lab": false, "sig": -1, "t0": float(w.T), "used_t": float(w.T), "lm": [],
		"bk": [], "ncomp": 0, "lq": PackedInt32Array()}
	# gate colliders are dynamic (camps.gd camp_vis toggles their `off`)
	for c in w.camps:
		for g in c.get("gcols", []):
			g.dyn = true
	# landmark floors overlapping the region
	if w.cols != null:
		for s in w.cols.surfs:
			if s.has("lm") and float(s.x1) >= x0 and float(s.x0) <= x0 + n * CELL and float(s.z1) >= z0 and float(s.z0) <= z0 + n * CELL:
				G.lm.append(s)
		var g0 := int(floorf(x0 / 8.0)) - 1
		var g1 := int(floorf((x0 + n * CELL) / 8.0)) + 1
		var h0 := int(floorf(z0 / 8.0)) - 1
		var h1 := int(floorf((z0 + n * CELL) / 8.0)) + 1
		for gi in range(g0, g1 + 1):
			for gj in range(h0, h1 + 1):
				var k := str(gi) + "," + str(gj)
				if w.cols.grid.has(k):
					G.bk.append(k)
	S.grids[key] = G
	return G


static func _drop_grid(w, key) -> void:
	var S := st(w)
	S.grids.erase(key)
	for fk in S.fields.keys():
		if String(S.fields[fk].gk) == String(key):
			S.fields.erase(fk)


static func _holds(G: Dictionary, x: float, z: float, m: float) -> bool:
	var e: float = float(G.n) * CELL
	return x >= float(G.x0) + m and z >= float(G.z0) + m and x <= float(G.x0) + e - m and z <= float(G.z0) + e - m


static func idx_of(G: Dictionary, x: float, z: float) -> int:
	var i := int(floorf((x - float(G.x0)) / CELL))
	var j := int(floorf((z - float(G.z0)) / CELL))
	var n: int = G.n
	if i < 0 or j < 0 or i >= n or j >= n:
		return -1
	return j * n + i


static func center(G: Dictionary, k: int) -> Vector2:
	var n: int = G.n
	return Vector2(float(G.x0) + (k % n + 0.5) * CELL, float(G.z0) + (k / n + 0.5) * CELL)


## Background build step: heights / water, landmark floors (phase 0, by rows), collider circles (1, by
## buckets), building boxes (2); then component labelling (3). Returns units spent.
static func _build_step(w, G: Dictionary, units: int) -> int:
	var spent := 0
	var n: int = G.n
	var blk: PackedByteArray = G.blk
	var hh: PackedFloat32Array = G.h
	while spent < units and not bool(G.ready):
		match int(G.phase):
			0:
				var j: int = G.cur
				if j >= n:
					G.phase = 1
					G.cur = 0
					continue
				var z: float = float(G.z0) + (j + 0.5) * CELL
				var lm: bool = not G.lm.is_empty()
				for i in n:
					var k := j * n + i
					if j % 2 == 1:
						hh[k] = hh[k - n]
					elif i % 2 == 1:
						hh[k] = hh[k - 1]
					else:
						hh[k] = Terrain.ground(float(G.x0) + (i + 0.5) * CELL, z)
					if hh[k] < WATER:
						blk[k] = blk[k] | 2
					if lm:
						var top: float = w.cols.ledge_top(float(G.x0) + (i + 0.5) * CELL, z)
						if top > -1e8 and top > hh[k] - 0.3:
							hh[k] = top
							blk[k] = blk[k] | 8
				spent += (n * 3) / 2 + (n * 2 if lm else 0)
				G.cur = j + 1
			1:
				var b: int = G.cur
				if b >= G.bk.size():
					G.phase = 2
					G.cur = 0
					continue
				for c in w.cols.grid.get(G.bk[b], []):
					spent += 1 + _raster(G, c)
				G.cur = b + 1
			2:
				for bx in w.cols.boxes:
					spent += _raster_box(G, bx)
				G.phase = 3
				G.cur = 0
				G.blk = blk
				G.h = hh
				G.ready = true
	G.blk = blk
	G.h = hh
	return spent


static func _raster(G: Dictionary, c: Dictionary) -> int:
	if bool(c.get("nb", false)):
		return 0
	var dyn: bool = bool(c.get("dyn", false))
	if bool(c.off) and not dyn:
		return 0
	var r: float = float(c.r) + CLEAR_R
	var n: int = G.n
	var i0 := maxi(0, int(floorf((float(c.x) - r - float(G.x0)) / CELL)))
	var i1 := mini(n - 1, int(floorf((float(c.x) + r - float(G.x0)) / CELL)))
	var j0 := maxi(0, int(floorf((float(c.z) - r - float(G.z0)) / CELL)))
	var j1 := mini(n - 1, int(floorf((float(c.z) + r - float(G.z0)) / CELL)))
	if i0 > i1 or j0 > j1:
		return 0
	var blk: PackedByteArray = G.blk
	var cnt := 0
	if dyn:
		G.dcols.append(c)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var p := Vector2(float(G.x0) + (i + 0.5) * CELL, float(G.z0) + (j + 0.5) * CELL)
			if p.distance_to(Vector2(float(c.x), float(c.z))) < r:
				var k := j * n + i
				if dyn:
					blk[k] = blk[k] | 4
					if not G.dyn.has(k):
						G.dyn[k] = []
					G.dyn[k].append(c)
				else:
					blk[k] = blk[k] | 1
			cnt += 1
	G.blk = blk
	return cnt


## Building boxes that stand on the ground (walls, houses) block; floating ones (roofs above head height) do not.
static func _raster_box(G: Dictionary, b: Dictionary) -> int:
	var n: int = G.n
	var i0 := maxi(0, int(floorf((float(b.x0) - CLEAR_R - float(G.x0)) / CELL)))
	var i1 := mini(n - 1, int(floorf((float(b.x1) + CLEAR_R - float(G.x0)) / CELL)))
	var j0 := maxi(0, int(floorf((float(b.z0) - CLEAR_R - float(G.z0)) / CELL)))
	var j1 := mini(n - 1, int(floorf((float(b.z1) + CLEAR_R - float(G.z0)) / CELL)))
	if i0 > i1 or j0 > j1:
		return 1
	var blk: PackedByteArray = G.blk
	var hh: PackedFloat32Array = G.h
	var cnt := 1
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := j * n + i
			if float(b.y0) < hh[k] + 1.6 and float(b.y1) > hh[k] + 0.6:
				blk[k] = blk[k] | 1
			cnt += 1
	G.blk = blk
	return cnt


## Signature of the gate state (bit per dynamic collider that is shut).
static func gate_sig(G: Dictionary) -> int:
	var s := 0
	var b := 1
	for c in G.dcols:
		if not bool(c.off):
			s += b
		b = (b * 2) % 1000003
	return s


static func walkable(G: Dictionary, k: int) -> bool:
	if k < 0 or k >= G.blk.size():
		return false
	var b: int = G.blk[k]
	if b & 3:
		return false
	if b & 4:
		for c in G.dyn.get(k, []):
			if not bool(c.off):
				return false
	return true


## Can a creature step from cell a to its neighbour b (direction d)?
static func step_ok(G: Dictionary, a: int, b: int, d: int) -> bool:
	if not walkable(G, b):
		return false
	var n: int = G.n
	if d >= 4: # diagonal: no corner cutting
		if not walkable(G, a + DI[d]) or not walkable(G, a + DJ[d] * n):
			return false
	var blk: PackedByteArray = G.blk
	if (blk[a] | blk[b]) & 8:
		var dh: float = G.h[b] - G.h[a]
		if dh > STEP_UP or -dh > DROP:
			return false
	return true


static func _nb(G: Dictionary, k: int, d: int) -> int:
	var n: int = G.n
	var i: int = k % n + DI[d]
	var j: int = k / n + DJ[d]
	if i < 0 or j < 0 or i >= n or j >= n:
		return -1
	return j * n + i


## Background labelling of connected components (symmetric steps). Returns units spent.
static func _label_step(G: Dictionary, units: int) -> int:
	var n: int = G.n
	var comp: PackedInt32Array = G.comp
	var q: PackedInt32Array = G.lq
	var spent := 0
	if not bool(G.get("lini", false)):
		G.lini = true
		comp.fill(0)
		G.ncomp = 0
	while spent < units:
		if q.is_empty():
			# next unlabelled walkable cell
			var k: int = G.cur
			while k < n * n and (comp[k] != 0 or not walkable(G, k)):
				k += 1
				spent += 1
				if spent >= units:
					break
			G.cur = k
			if k >= n * n:
				G.lab = true
				G.comp = comp
				G.lq = q
				return spent
			if spent >= units:
				break
			G.ncomp = int(G.ncomp) + 1
			comp[k] = G.ncomp
			q.append(k)
		var cur: int = q[q.size() - 1]
		q.resize(q.size() - 1)
		for d in 8:
			var m := _nb(G, cur, d)
			if m >= 0 and comp[m] == 0 and step_ok(G, cur, m, d) and step_ok(G, m, cur, _opp(d)):
				comp[m] = comp[cur]
				q.append(m)
		spent += 3
	G.comp = comp
	G.lq = q
	return spent


static func _opp(d: int) -> int:
	return [1, 0, 3, 2, 7, 6, 5, 4][d]


## Ready and labelled for the current gate state (relabels when a gate changed).
static func usable(G: Dictionary) -> bool:
	if not bool(G.ready):
		return false
	var s := gate_sig(G)
	if s != int(G.sig):
		G.sig = s
		G.lab = false
		G.lini = false
		G.cur = 0
		G.lq = PackedInt32Array()
		return false
	return bool(G.lab)


## Nearest walkable cell to (x,z) within r cells, or -1.
static func near_walk(G: Dictionary, x: float, z: float, r: int = 2) -> int:
	var k := idx_of(G, x, z)
	if k < 0:
		return -1
	if walkable(G, k):
		return k
	var best := -1
	var bd := 1e9
	var n: int = G.n
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var i: int = k % n + di
			var j: int = k / n + dj
			if i < 0 or j < 0 or i >= n or j >= n:
				continue
			var m := j * n + i
			if walkable(G, m):
				var dd := center(G, m).distance_squared_to(Vector2(x, z))
				if dd < bd:
					bd = dd
					best = m
	return best


## Cells a creature could strike the target from: near it and within ELEV of its height.
static func goal_cells(G: Dictionary, p0: Vector3) -> PackedInt32Array:
	var cl := clamp_in(G, p0)
	var p: Vector3 = cl[0]
	var any_h: bool = cl[1]
	var out := PackedInt32Array()
	for r in [1.7, 2.6]:
		var n: int = G.n
		var ci := int(floorf((p.x - float(G.x0)) / CELL))
		var cj := int(floorf((p.z - float(G.z0)) / CELL))
		var rr := int(ceilf(r))
		for dj in range(-rr, rr + 1):
			for di in range(-rr, rr + 1):
				var i := ci + di
				var j := cj + dj
				if i < 0 or j < 0 or i >= n or j >= n:
					continue
				var k := j * n + i
				if center(G, k).distance_to(Vector2(p.x, p.z)) > r or not walkable(G, k):
					continue
				var hk: float = G.h[k] if (int(G.blk[k]) & 8) else Terrain.ground(center(G, k).x, center(G, k).y)
				if any_h or absf(p.y - hk) < ELEV:
					out.append(k)
		if not out.is_empty():
			break
	return out


## Reachability of a target from (x,z): 1 reachable, 0 unreachable, -1 unknown yet (grid building / labelling).
static func reach(G: Dictionary, x: float, z: float, tgt: Vector3) -> int:
	if not usable(G):
		return -1
	var a := near_walk(G, x, z, 2)
	if a < 0:
		return -1
	var ca: int = G.comp[a]
	for g in goal_cells(G, tgt):
		if int(G.comp[g]) == ca:
			return 1
	return 0


# ======================================================================= fields
## Distance field to target `tid` at p in grid G (created / restarted as needed; filled by pump()).
static func field(w, G: Dictionary, tid: String, p: Vector3) -> Dictionary:
	var S := st(w)
	var key := String(G.key) + "|" + tid
	var F = S.fields.get(key)
	if F != null and (Vector2(float(F.tx), float(F.tz)).distance_to(Vector2(p.x, p.z)) > REFIELD_MOVE and float(w.T) - float(F.t0) > REFIELD_AGE \
			or int(F.sig) != int(G.sig)):
		F = null
	if F == null:
		if S.fields.size() >= MAX_FIELDS:
			var old = null
			for k in S.fields:
				if old == null or float(S.fields[k].ask) < float(S.fields[old].ask):
					old = k
			S.fields.erase(old)
		var n: int = G.n
		var dist := PackedInt32Array()
		dist.resize(n * n)
		dist.fill(-1)
		F = {"gk": G.key, "tid": tid, "tx": p.x, "tz": p.z, "ty": p.y, "dist": dist, "q": PackedInt32Array(), "head": 0,
			"done": false, "seeded": false, "t0": float(w.T), "ask": float(w.T), "sig": int(G.sig)}
		S.fields[key] = F
	F.ask = float(w.T)
	return F


static func _field_step(G: Dictionary, F: Dictionary, units: int) -> int:
	if not usable(G):
		return 0
	var spent := 0
	var dist: PackedInt32Array = F.dist
	var q: PackedInt32Array = F.q
	if not bool(F.seeded):
		F.seeded = true
		for g in goal_cells(G, Vector3(float(F.tx), float(F.ty), float(F.tz))):
			dist[g] = 0
			q.append(g)
		spent += 30
	var head: int = F.head
	while spent < units and head < q.size():
		var cur: int = q[head]
		head += 1
		for d in 8:
			var m := _nb(G, cur, d)
			if m >= 0 and dist[m] < 0 and step_ok(G, m, cur, _opp(d)):
				dist[m] = dist[cur] + 1
				q.append(m)
		spent += 3
	F.head = head
	F.q = q
	F.dist = dist
	if head >= q.size():
		F.done = true
	return spent


## Steps from (x,z) to the target along the field: >= 0, -1 unreachable (field complete), -2 not known yet.
static func dist_at(G: Dictionary, F: Dictionary, x: float, z: float) -> int:
	var k := near_walk(G, x, z, 1)
	if k < 0:
		return -2
	var d: int = F.dist[k]
	if d >= 0:
		return d
	return -1 if bool(F.done) else -2


## Next waypoint along the field from (x,z): the farthest cell down the gradient (up to 8 steps) that can be
## walked to in a straight line. Vector2.INF when there is none.
static func waypoint(w, G: Dictionary, F: Dictionary, x: float, z: float) -> Vector2:
	var k := near_walk(G, x, z, 1)
	if k < 0 or int(F.dist[k]) < 0:
		return Vector2.INF
	var cur := k
	var best := Vector2.INF
	var from := Vector2(x, z)
	for s in 8:
		var nxt := -1
		var nd: int = F.dist[cur]
		for d in 8:
			var m := _nb(G, cur, d)
			if m >= 0 and int(F.dist[m]) >= 0 and int(F.dist[m]) < nd and step_ok(G, cur, m, d):
				nd = F.dist[m]
				nxt = m
		if nxt < 0:
			break
		cur = nxt
		var c := center(G, cur)
		if s == 0 or line_ok(w, G, from, c):
			best = c
		else:
			break
	spend(w, 24)
	return best


## Straight walk between two points over walkable cells (0.5 m samples).
static func line_ok(_w, G: Dictionary, a: Vector2, b: Vector2) -> bool:
	var l := a.distance_to(b)
	var n := maxi(1, int(ceilf(l / 0.5)))
	for s in range(1, n + 1):
		var p := a.lerp(b, float(s) / n)
		if not walkable(G, idx_of(G, p.x, p.y)):
			return false
	return true


## Is the ray from a (the shooter) to b (the hider) blocked by a static / dynamic blocker? Leading blocked
## cells around the shooter (the roof or rock it stands on) do not count. 1 m samples.
static func ray_blocked(G: Dictionary, a: Vector2, b: Vector2) -> bool:
	var l := a.distance_to(b)
	var n := maxi(1, int(ceilf(l / 1.0)))
	var lead := true
	for s in range(1, n):
		var p := a.lerp(b, float(s) / n)
		if p.distance_to(b) < 0.6:
			break
		var k := idx_of(G, p.x, p.y)
		if k < 0:
			lead = false
			continue
		var b8: int = G.blk[k]
		var solid: bool = (b8 & 1) != 0 or ((b8 & 4) != 0 and not walkable(G, k))
		if solid and not lead:
			return true
		if not solid and p.distance_to(a) > 1.5:
			lead = false
	return false


## Limited BFS from (x,z) over cells a creature can walk to: {order, parent, steps} or null (no budget / no cell).
## cost ≈ 3 units per cell.
static func search(w, G: Dictionary, x: float, z: float, max_cells: int, max_steps: int):
	if not usable(G) or not can_spend(w, max_cells * 3 + 20):
		return null
	var s := near_walk(G, x, z, 2)
	if s < 0:
		return null
	var order := PackedInt32Array([s])
	var steps := {s: 0}
	var parent := {s: -1}
	var head := 0
	while head < order.size() and order.size() < max_cells:
		var cur: int = order[head]
		head += 1
		if int(steps[cur]) >= max_steps:
			continue
		for d in 8:
			var m := _nb(G, cur, d)
			if m >= 0 and not steps.has(m) and step_ok(G, cur, m, d):
				steps[m] = int(steps[cur]) + 1
				parent[m] = cur
				order.append(m)
	spend(w, head * 3 + 20)
	return {"order": order, "parent": parent, "steps": steps}


## Waypoints (string-pulled cell centres) from the search start to cell k.
static func path_to(w, G: Dictionary, sr: Dictionary, k: int, from: Vector2) -> Array:
	var cells: Array = []
	var c := k
	while c >= 0 and cells.size() < 200:
		cells.push_front(c)
		c = int(sr.parent.get(c, -1))
	var pts: Array = []
	var a := from
	var i := 0
	while i < cells.size():
		var far := i
		var j := cells.size() - 1
		while j > i:
			if line_ok(w, G, a, center(G, cells[j])):
				far = j
				break
			j -= 1
		var p := center(G, cells[far])
		pts.append(p)
		a = p
		i = far + 1
	spend(w, cells.size() * 2)
	return pts


# ======================================================================= background work
## Advance grid builds, labelling and fields within PUMP_SHARE of the frame budget (round robin).
static func pump(w) -> void:
	var S := st(w)
	var cap := int(BUDGET * PUMP_SHARE)
	var jobs: Array = []
	for G in S.grids.values():
		if not bool(G.ready) or not usable(G):
			jobs.append(G)
	for k in S.fields.keys():
		var F: Dictionary = S.fields[k]
		if float(w.T) - float(F.ask) > FIELD_IDLE:
			S.fields.erase(k)
			continue
		if not bool(F.done):
			jobs.append(F)
	if jobs.is_empty():
		return
	S.rr = (int(S.rr) + 1) % jobs.size()
	var i := 0
	while i < jobs.size():
		var room := mini(cap - int(S.used), left(w))
		if room < 20:
			break
		var J: Dictionary = jobs[(int(S.rr) + i) % jobs.size()]
		var share := maxi(40, room / maxi(1, jobs.size() - i))
		var used := 0
		if J.has("phase"):
			if not bool(J.ready):
				used = _build_step(w, J, share)
			elif not usable(J):
				used = _label_step(J, share)
		else:
			var G = S.grids.get(J.gk)
			if G != null:
				used = _field_step(G, J, share)
		spend(w, used)
		i += 1
