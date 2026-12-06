## Landmarks (landmarks.gd, landmark_visual.gd): the Torre Oscura in its dark zone (the
## "Tierras Sombrías") and the Salón de la Colina. The world is built as main.gd does (worldgen, civs_gen.gd,
## then Landmarks.place). Checks:
##  * placement: deterministic, no w.rnd draws, tower >= TOWER_MIN_D from the plaza and clear of every POI,
##    no settlement / camp / market / village inside the dark zone, town clear of the zone;
##  * zone: dark_k 1 at the tower, 0 outside, the terrain vertex tint only inside, darkened plants;
##  * tower on foot (player_sim.gd update_player, real collisions), exterior-only: a straight walk up the
##    apron, escalinata and gatehouse into the courtyard (no circle in the entrance lane), the courtyard wings
##    and the keep's stair reachable; the keep is solid (no floor in it, a walk at it is stopped at its face);
##    every wall circle stands against tall baked mass; the outer tiers stop straight walks from the terrain;
##  * camera: Landmarks.cam_blocked inside solid mass / under floors, free over the courtyard, pulls in;
##  * old saves: Landmarks.rescue moves a position inside the (former) keep interior to a walkable cell;
##  * visual: the glTF drawn whole (no cuts, no procedural interior, no lights, no hidden nodes);
##  * town on foot: through the gate and up the streets to the great hall.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const LandmarkVisual := preload("res://scripts/game/landmark_visual.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const T := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const DT := 1.0 / 30.0


static func _ncols(w) -> int:
	var n := 0
	for k in w.cols.grid:
		n += w.cols.grid[k].size()
	return n


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	var s0: int = w.rnd.a
	var n0 := _ncols(w)
	var t0 := Time.get_ticks_msec()
	var lst: Array = Landmarks.place(w)
	print("  Landmarks.place in %d ms" % (Time.get_ticks_msec() - t0))
	var L := Landmarks.tower(w)
	var M := Landmarks.town(w)
	h.ok(not L.is_empty(), "tower placed")
	h.ok(not M.is_empty(), "town placed")
	if L.is_empty() or M.is_empty():
		h.finished = true
		return
	h.eq(w.rnd.a, s0, "Landmarks.place spends no w.rnd draws")
	h.ok(is_same(Landmarks.place(w), lst), "place() twice returns the same list")
	var K: Dictionary = L.keep
	h.ok(not L.has("interior"), "tower is exterior-only (no keep interior)")
	h.ok(not w.chests.any(func(c): return c.get("tower", false)), "no tower chest")
	print("  tower at x=%.1f z=%.1f y=%.2f rot=%.4f pass=%d (%.1f m from the plaza), keep at x=%.1f z=%.1f y=%.2f, circles=%d cleared=%d" % [
		L.x, L.z, L.y, L.rot, int(L.pass), JS.hypot(L.x, L.z), K.x, K.z, K.y, L.cols.size(), L.cleared])
	print("  dark zone centre x=%.1f z=%.1f r=%.0f m" % [L.zone.x, L.zone.z, L.zone.r])
	print("  town at x=%.1f z=%.1f y=%.2f rot=%.4f, great hall at x=%.1f z=%.1f, circles=%d" % [M.x, M.z, M.y, M.rot, M.hall.x, M.hall.y, M.cols.size()])
	h.eq(_ncols(w), n0 + L.cols.size() + M.cols.size(), "only the landmarks' circles were added")
	h.ok(not w.cols.surfs.any(func(q): return String(q.get("lm", "")) == "keep") and not w.cols.boxes.any(func(b): return String(b.get("lm", "")) == "keep"), "no keep interior surfaces / boxes")
	_placement(h, w, L, M)
	_zone(h, w, L)
	_tower_walk(h, w, L)
	_tower_walls(h, w, L)
	_circles_match(h, w, L)
	_camera(h, w, L)
	_rescue(h, w, L, M)
	_visual(h, w, L, M)
	_town_walk(h, w, M)
	h.finished = true


# ---------------- placement ----------------
func _placement(h, w, L: Dictionary, M: Dictionary) -> void:
	var w2 = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w2)
	var lst2: Array = Landmarks.place(w2)
	h.eq(lst2.size(), 2, "fresh world: two landmarks")
	for k in ["x", "z", "rot", "y"]:
		h.near(float(lst2[0][k]), float(L[k]), 1e-9, "fresh world: same tower " + k)
		h.near(float(lst2[1][k]), float(M[k]), 1e-9, "fresh world: same town " + k)
	h.ok(JS.hypot(L.x, L.z) >= Landmarks.TOWER_MIN_D, "tower >= %d m from the plaza (%.1f)" % [int(Landmarks.TOWER_MIN_D), JS.hypot(L.x, L.z)])
	h.ok(absf(float(L.rot) / (PI / 2) - roundf(float(L.rot) / (PI / 2))) < 1e-9, "tower front snapped to a quarter turn")
	h.eq(int(L.pass), 0, "strict pass: nothing settled inside the dark zone")
	var bad := 0
	var in_zone := 0
	for q in Landmarks.pois(w):
		var d := JS.hypot(float(q[0]) - float(L.x), float(q[1]) - float(L.z))
		if d < Landmarks.TOWER_FOOT + float(q[2]):
			bad += 1
		if bool(q[3]) and d < Landmarks.ZONE_R * 0.85 + float(q[2]):
			in_zone += 1
		var dm := JS.hypot(float(q[0]) - float(M.x), float(q[1]) - float(M.z))
		if dm < Landmarks.TOWN_FOOT + float(q[2]) * 0.5 and not bool(q[3]):
			bad += 1
	h.eq(bad, 0, "tower / town footprints clear of every POI")
	h.eq(in_zone, 0, "no settlement, camp, market or village inside the dark zone")
	for c in w.camps:
		if JS.hypot(float(c.x) - float(L.x), float(c.z) - float(L.z)) < Landmarks.ZONE_R:
			h.ok(false, "camp %s inside the dark zone" % c.n)
	h.ok(JS.hypot(float(M.x) - float(L.x), float(M.z) - float(L.z)) > Landmarks.ZONE_R + Landmarks.TOWN_FOOT * 0.2, "town outside the dark zone")
	var standing := 0
	for arr in [w.trees, w.rocks, w.bushes]:
		for o in arr:
			if not o.removed and (Landmarks.covers(L, o.x, o.z) or Landmarks.covers(M, o.x, o.z)):
				standing += 1
	h.eq(standing, 0, "trees / rocks / bushes under the landmarks are removed")
	h.eq(Landmarks.name_at(w, float(L.x), float(L.z)), Landmarks.TOWER_NAME, "name at the tower")
	h.eq(Landmarks.name_at(w, float(M.x), float(M.z)), Landmarks.TOWN_NAME, "name at the town")
	h.eq(Landmarks.name_at(w, 0.0, 0.0), "", "no landmark name at the plaza")


# ---------------- dark zone ----------------
func _zone(h, w, L: Dictionary) -> void:
	h.near(Landmarks.dark_k(w, L.x, L.z), 1.0, 1e-9, "dark_k 1 at the tower")
	h.near(Landmarks.dark_k(w, float(L.x) + Landmarks.ZONE_R * 0.6, L.z), 1.0, 1e-9, "dark_k 1 in the core")
	h.eq(Landmarks.dark_k(w, float(L.x) + Landmarks.ZONE_R + 1.0, L.z), 0.0, "dark_k 0 outside the zone")
	h.eq(Landmarks.dark_k(w, 0.0, 0.0), 0.0, "dark_k 0 at the plaza")
	var mid := Landmarks.dark_k(w, float(L.x) + Landmarks.ZONE_R * (1.0 - Landmarks.ZONE_EDGE * 0.5), L.z)
	h.ok(mid > 0.1 and mid < 0.9, "dark_k fades at the edge (%.2f)" % mid)
	# HUD place name: the zone shows where no other place name applies
	var hud_src := FileAccess.get_file_as_string("res://scripts/game/hud.gd")
	h.ok(hud_src.contains("Landmarks.ZONE_NAME"), "hud shows the zone name")
	h.eq(Landmarks.ZONE_NAME, "Tierras Sombrías", "zone name in Spanish")
	# terrain tint: a small mesh with vertices inside and outside
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Color(0.2, 0.5, 0.15)
	var pts := [Vector3(L.x, 0, L.z), Vector3(float(L.x) + 5, 0, L.z), Vector3(float(L.x) + Landmarks.ZONE_R + 20, 0, L.z),
		Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]
	for p in pts:
		st.set_color(g)
		st.add_vertex(p)
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	m.surface_set_material(0, mat)
	var n := TerrainMesh.tint_zones(m, [L.zone])
	h.eq(n, 2, "tint_zones recolours only the vertices inside the zone")
	var cs: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	h.ok(cs[0].get_luminance() < g.get_luminance() * 0.5 and cs[0].g < 0.2, "inside: ash ground (%s)" % str(cs[0]))
	var same := func(a: Color, b: Color) -> bool: return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02
	h.ok(same.call(cs[2], g) and same.call(cs[3], g), "outside: colour untouched (%s)" % str(cs[2]))
	h.ok(m.surface_get_material(0) == mat, "terrain material kept")
	h.ok(TerrainMesh.dark_color(g, 0, 0, 0.0) == g, "dark_color k=0 is the identity")
	h.ok(WorldProps.charred(g, 0.0) == g and WorldProps.charred(g, 1.0).get_luminance() < 0.1, "plants charred only in the zone")


# ---------------- walking (player_sim.gd) ----------------
## Resets the player at world x,z on the floor under y.
static func _put(w, x: float, z: float, y: float) -> void:
	var P = w.P
	P.vel = Vector3.ZERO
	P.fly = false
	P.dead = 0
	P.hp = P.mhp()
	P.food = 100
	P.water = 100
	P.pos = Vector3(x, w.ground_at(x, z, y), z)
	P.on_ground = true
	w.playing = true
	w.ui_open = false


## Walks (update_player, 30 fps) towards world x,z; true when within tol m.
static func _go(w, to: Vector2, tol: float = 0.6, max_steps: int = 600) -> bool:
	var P = w.P
	for s in max_steps:
		var d := to - Vector2(P.pos.x, P.pos.z)
		if d.length() < tol:
			w.input.fw = 0.0
			return true
		P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		w.input.run = false
		PlayerSim.update_player(w, DT, s * DT)
	w.input.fw = 0.0
	return false


## Walks a list of world waypoints; returns the index of the first one not reached (or -1).
## With a landmark record, also fails where the player has dropped below the baked floor (fell off).
static func _go_path(w, pts: Array, tol: float = 0.7, L: Dictionary = {}) -> int:
	for i in pts.size():
		if not _go(w, pts[i], tol if i < pts.size() - 1 else 0.6):
			return i
		if not L.is_empty():
			var f := Landmarks.walk_floor(L, w.P.pos.x, w.P.pos.z)
			if f > -1e8 and w.P.pos.y < f - 1.0:
				print("    fell below the floor at waypoint %d/%d: y %.2f floor %.2f at %s" % [i, pts.size(), w.P.pos.y, f, str(w.P.pos)])
				return i
	return -1


## Cheapest path over the baked grid of L (4-neighbour, floors within STEP_WALL m, so no wall circle on the
## way) between two model points; cells with an edge that is not passable (a wall circle touches them) cost
## more, so the path keeps to the middle of streets and stairs. Dial's algorithm. World waypoints.
static func _grid_path(L: Dictionary, from_m: Vector2, to_m: Vector2) -> Array:
	var D := Landmarks.walk_data(String(L.walk))
	var nx: int = D.nx
	var nz: int = D.nz
	var cell: float = D.cell
	var F: PackedFloat32Array = D.F
	var stepm: float = Landmarks.STEP_WALL / float(L.s)
	var cost := PackedInt32Array()
	cost.resize(nx * nz)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for j in nz:
		for i in nx:
			var f: float = F[j * nx + i]
			if is_nan(f):
				continue
			var c := 1
			for d in dirs:
				for k in [1, 2]:
					var a: int = i + d.x * k
					var b: int = j + d.y * k
					if a < 0 or b < 0 or a >= nx or b >= nz or is_nan(F[b * nx + a]) or absf(F[b * nx + a] - f) > stepm * k:
						c += 6 if k == 1 else 2
						break
			cost[j * nx + i] = c
	var cell_of := func(m: Vector2) -> int:
		var best := -1
		var bd := 1e9
		var ci := int(floorf((m.x - float(D.x0)) / cell))
		var cj := int(floorf((m.y - float(D.z0)) / cell))
		for j in range(cj - 8, cj + 9):
			for i in range(ci - 8, ci + 9):
				if i < 0 or j < 0 or i >= nx or j >= nz or is_nan(F[j * nx + i]):
					continue
				var c := Vector2(float(D.x0) + (i + 0.5) * cell, float(D.z0) + (j + 0.5) * cell)
				if c.distance_to(m) + cost[j * nx + i] * 0.3 * cell < bd:
					bd = c.distance_to(m) + cost[j * nx + i] * 0.3 * cell
					best = j * nx + i
		return best
	var a0: int = cell_of.call(from_m)
	var b0: int = cell_of.call(to_m)
	if a0 < 0 or b0 < 0:
		return []
	var dist := PackedInt32Array()
	dist.resize(nx * nz)
	dist.fill(1 << 30)
	var prev := PackedInt32Array()
	prev.resize(nx * nz)
	prev.fill(-1)
	dist[a0] = 0
	var buckets: Array = [[a0]]
	var cur := 0
	while cur < buckets.size():
		var bk: Array = buckets[cur]
		var bi := 0
		while bi < bk.size():
			var c: int = bk[bi]
			bi += 1
			if dist[c] != cur:
				continue
			if c == b0:
				break
			var i := c % nx
			var j := c / nx
			for d in dirs:
				var a: int = i + d.x
				var b: int = j + d.y
				if a < 0 or b < 0 or a >= nx or b >= nz:
					continue
				var e: int = b * nx + a
				if is_nan(F[e]) or absf(F[e] - F[c]) > stepm:
					continue
				var nd: int = cur + cost[e]
				if nd < dist[e]:
					dist[e] = nd
					prev[e] = c
					while buckets.size() <= nd:
						buckets.append([])
					buckets[nd].append(e)
		if dist[b0] <= cur:
			break
		cur += 1
	if dist[b0] >= (1 << 30):
		return []
	var cells: Array = []
	var c2 := b0
	while c2 >= 0:
		cells.push_front(c2)
		c2 = prev[c2]
	var out: Array = []
	for k in cells.size():
		var c: int = cells[k]
		out.append(Landmarks.to_world(L, float(D.x0) + (c % nx + 0.5) * cell, float(D.z0) + (c / nx + 0.5) * cell))
	return out


## Model x,z of L -> world.
static func _mw(L: Dictionary, pts: Array) -> Array:
	return pts.map(func(p: Vector2) -> Vector2: return Landmarks.to_world(L, p.x, p.y))


const COURT := Vector2(0.0, 96.0) # model x,z: the courtyard inside the gate
const STAIR_TOP := Vector2(-10.0, 66.0) # model x,z: top of the keep's stair (highest walkable cell)


func _tower_walk(h, w, L: Dictionary) -> void:
	var s: float = L.s
	var A: Dictionary = L.apron
	var court_y := Landmarks.world_y(L, Landmarks.COURT_Y)
	# the entrance lane: apron -> escalinata -> gatehouse -> courtyard, sampled every 0.25 m on the axis and
	# 1 m either side: no circle, and every step up is one a walk can take (no invisible wall, no ledge)
	var free := 0
	var bad := 0
	for sx in [-1.0, 0.0, 1.0]:
		var prev := -1e9
		var a := float(A.len) + 2.0
		while a >= -(Landmarks.TOWER_FOOT_M.y - COURT.y) * s:
			var q := Landmarks.to_world(L, Landmarks.TOWER_FOOT_M.x + sx / s, Landmarks.TOWER_FOOT_M.y + a / s)
			var y: float = maxf(T.ground(q.x, q.y), maxf(Landmarks.walk_floor(L, q.x, q.y), Landmarks.apron_h(L, q.x, q.y)))
			if w.cols.blocked(q.x, q.y, 0.38) or (prev > -1e8 and w.cols.ledge_blocked(q.x, q.y, prev)):
				bad += 1
				if bad < 4:
					print("    entrance lane blocked at side %.0f, %.2f m from the stair foot (y %.2f, prev %.2f)" % [sx, a, y, prev])
			else:
				free += 1
			prev = y
			a -= 0.25
	h.ok(free > 100, "entrance lane sampled (%d points)" % free)
	h.eq(bad, 0, "entrance lane: no invisible wall or ledge from the apron to the courtyard")
	# a straight walk in (no path finding): terrain -> apron -> escalinata -> gate -> courtyard
	var st := Landmarks.to_world(L, Landmarks.TOWER_FOOT_M.x, Landmarks.TOWER_FOOT_M.y + (float(A.len) + 3.0) / s)
	_put(w, st.x, st.y, T.ground(st.x, st.y) + 1.0)
	h.near(w.P.pos.y, T.ground(st.x, st.y), 0.05, "start on the terrain")
	var cw := Landmarks.to_world(L, COURT.x, COURT.y)
	h.ok(_go(w, cw, 0.6, 1500), "straight walk from the terrain up the escalinata and through the gate")
	h.near(w.P.pos.y, court_y, 0.4, "in the courtyard on its floor (y %.2f)" % w.P.pos.y)
	h.near(w.P.pos.y, Landmarks.walk_floor(L, w.P.pos.x, w.P.pos.z), 0.3, "standing on the baked floor")
	# the courtyard wings and the keep's stair, by the baked grid (every walkable cell is reachable)
	for tgt in [[Vector2(-110.0, 50.0), "west wing"], [Vector2(114.0, 8.0), "east side"], [STAIR_TOP, "top of the keep's stair"]]:
		_put(w, cw.x, cw.y, court_y + 0.5)
		var path := _grid_path(L, COURT, tgt[0])
		var miss := _go_path(w, path, 0.7, L)
		h.ok(path.size() > 5 and miss == -1, "courtyard -> %s (%d cells)" % [tgt[1], path.size()])
		if miss >= 0:
			print("    stuck before waypoint %d/%d at %s (wanted %s)" % [miss, path.size(), str(w.P.pos), str(path[miss])])
	h.ok(w.P.pos.y > court_y + 1.0, "up the keep's stair, above the courtyard (%.1f m)" % (w.P.pos.y - court_y))
	# every walkable cell is connected to the entrance (the bake's flood fill) and none lies in the keep
	var D := Landmarks.walk_data("torre")
	var in_keep := 0
	for j in int(D.nz):
		for i in int(D.nx):
			var f: float = D.F[j * int(D.nx) + i]
			var mc := Vector2(float(D.x0) + (i + 0.5) * float(D.cell), float(D.z0) + (j + 0.5) * float(D.cell))
			if not is_nan(f) and mc.distance_to(Landmarks.KEEP_C) < 40.0:
				in_keep += 1
	h.eq(in_keep, 0, "no walkable floor inside the keep")


## Straight walks that must be stopped: at the keep's solid face, onto the tower from the terrain.
func _tower_walls(h, w, L: Dictionary) -> void:
	var K: Dictionary = L.keep
	var court_y := Landmarks.world_y(L, Landmarks.COURT_Y)
	var kc := Vector2(float(K.x), float(K.z))
	var tried := 0
	var stopped := 0
	for p in _mw(L, [Vector2(-24.0, 80.0), Vector2(24.0, 80.0), STAIR_TOP, Vector2(114.0, 8.0)]):
		_put(w, p.x, p.y, court_y + 12.0)
		tried += 1
		_go(w, kc, 0.5, 400)
		var d := Vector2(w.P.pos.x, w.P.pos.z).distance_to(kc)
		if d > 10.0 and Landmarks.walk_floor(L, w.P.pos.x, w.P.pos.z) > -1e8:
			stopped += 1
		else:
			print("    keep entered from %s: at %s (%.1f m from its centre)" % [str(p), str(w.P.pos), d])
	h.eq(stopped, tried, "the keep's face stops every walk at it, the player stays on the courtyard floor")
	# terrain: the tiers stop straight walks to the tower from the sides and the back
	var Lc := Vector2(float(L.x), float(L.z))
	tried = 0
	stopped = 0
	for k in 8:
		var ang := float(L.rot) + PI + (k - 3.5) * TAU / 10.0 # away from the front
		var p := Lc + Vector2(sin(ang), cos(ang)) * (Landmarks.TOWER_FOOT + 12.0)
		if absf(p.x) > T.HALF - 14 or absf(p.y) > T.HALF - 14 or T.ground(p.x, p.y) < 0.5:
			continue
		tried += 1
		_put(w, p.x, p.y, T.ground(p.x, p.y) + 1.0)
		_go(w, Lc, 0.5, 900)
		if w.P.pos.y < court_y - 1.0:
			stopped += 1
	h.ok(tried >= 5, "straight walks from the terrain tried (%d)" % tried)
	h.eq(stopped, tried, "the outer tiers stop every straight walk onto the courtyard")


## Every wall circle of landmark L stands on the edge of a walkable cell against an occupied cell whose
## baked geometry rises well above that floor: no invisible walls.
func _circles_match(h, w, L: Dictionary) -> void:
	var D := Landmarks.walk_data(String(L.walk))
	var low := 0
	for c in L.cols:
		var m := Landmarks.to_model(L, float(c.x), float(c.z))
		var tall := false
		for d in [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
			var q: Vector2 = m + d * float(D.cell)
			var i := int(floorf((q.x - float(D.x0)) / float(D.cell)))
			var j := int(floorf((q.y - float(D.z0)) / float(D.cell)))
			if i < 0 or j < 0 or i >= int(D.nx) or j >= int(D.nz):
				continue
			var k: int = j * int(D.nx) + i
			var o: Vector2 = m - d * float(D.cell)
			var fo: float = Landmarks.walk_floor(L, Landmarks.to_world(L, o.x, o.y).x, Landmarks.to_world(L, o.x, o.y).y)
			if is_nan(D.F[k]) and D.O[k] == 1 and fo > -1e8 and Landmarks.world_y(L, float(D.H[k])) > fo + 1.0:
				tall = true
		if not tall:
			low += 1
	h.ok(L.cols.size() > 0, "%s: %d wall circles" % [L.n, L.cols.size()])
	h.eq(low, 0, "%s: every wall circle stands against baked mass > 1 m above the floor" % L.n)


## The player camera (main.gd _update_cam): Landmarks.cam_blocked pulls it in front of solid mass.
static func _cam_dist(w, piv: Vector3, yaw: float, pitch: float, dist: float) -> float:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var d := 0.5
	while d <= dist:
		var x := piv.x - f.x * d * cos(pitch)
		var y := piv.y + d * sin(pitch)
		var z := piv.z - f.z * d * cos(pitch)
		if y < T.ground(x, z) + 0.35 or Landmarks.cam_blocked(w, x, y, z):
			return maxf(0.6, d - 0.25)
		d += 0.25
	return dist


func _camera(h, w, L: Dictionary) -> void:
	var K: Dictionary = L.keep
	var court_y := Landmarks.world_y(L, Landmarks.COURT_Y)
	h.ok(Landmarks.cam_blocked(w, float(K.x), float(K.y) + 6.0, float(K.z)), "camera blocked inside the keep's mass")
	var cw := Landmarks.to_world(L, COURT.x, COURT.y)
	h.ok(not Landmarks.cam_blocked(w, cw.x, court_y + 2.5, cw.y), "camera free over the courtyard")
	h.ok(Landmarks.cam_blocked(w, cw.x, court_y - 0.5, cw.y), "camera blocked under the courtyard floor")
	h.ok(not Landmarks.cam_blocked(w, float(L.x) + 300.0, 50.0, float(L.z)), "camera free far from the landmarks")
	# back to the keep's face, facing out: the camera pulls in instead of sinking into the wall
	var kc := Vector2(float(K.x), float(K.z))
	_put(w, cw.x, cw.y, court_y + 0.5)
	_go(w, kc, 0.5, 400) # stopped at the keep's face
	var out := (Vector2(w.P.pos.x, w.P.pos.z) - kc).normalized()
	var piv: Vector3 = w.P.pos + Vector3(0, 1.75, 0)
	var dd := _cam_dist(w, piv, atan2(out.x, out.y), 0.25, 4.3)
	h.ok(dd < 4.3, "camera pulled in with the keep behind the player (%.2f m)" % dd)
	var f := Vector3(out.x, 0, out.y)
	var cp: Vector3 = piv - f * dd * cos(0.25) + Vector3(0, dd * sin(0.25), 0)
	h.ok(not Landmarks.cam_blocked(w, cp.x, cp.y, cp.z), "pulled-in camera outside the mass")
	# facing the keep in the open courtyard: full distance
	_put(w, cw.x, cw.y, court_y + 0.5)
	h.near(_cam_dist(w, w.P.pos + Vector3(0, 1.75, 0), atan2(kc.x - cw.x, kc.y - cw.y), 0.25, 4.3), 4.3, 1e-6, "open courtyard: camera at full distance")


## Old saves: a position inside the former keep interior is moved to a walkable cell; others are kept.
func _rescue(h, w, L: Dictionary, M: Dictionary) -> void:
	var K: Dictionary = L.keep
	for y in [0.5, 9.2, 26.6]: # hall, first floor, top floor of the old interior
		var p := Landmarks.rescue(w, Vector3(float(K.x) + 2.0, float(K.y) + y, float(K.z) - 1.0))
		var f := Landmarks.walk_floor(L, p.x, p.z)
		h.ok(f > -1e8 and absf(p.y - f) < 0.3 and Vector2(p.x, p.z).distance_to(Vector2(K.x, K.z)) < 40.0, "old save in the keep (+%.1f m) moves onto the courtyard (%s)" % [y, str(p)])
		h.near(w.ground_at(p.x, p.z, p.y + 1.0), p.y, 0.3, "and lands on that floor")
	var cw := Landmarks.to_world(L, COURT.x, COURT.y)
	var cy := Landmarks.walk_floor(L, cw.x, cw.y)
	h.ok(Landmarks.rescue(w, Vector3(cw.x, cy, cw.y)) == Vector3(cw.x, cy, cw.y), "old save in the courtyard: unchanged")
	var mi: Array = Landmarks.walk_spots(M, -1e9, 1e9, 6)
	var tp: Vector2 = mi[mi.size() / 2]
	var town_p := Vector3(tp.x, Landmarks.walk_floor(M, tp.x, tp.y), tp.y)
	h.ok(Landmarks.rescue(w, town_p) == town_p, "old save on a town street: unchanged")
	var far := Vector3(float(L.x) + 300.0, 10.0, float(L.z))
	h.ok(Landmarks.rescue(w, far) == far, "old save far away: unchanged")


# ---------------- visual ----------------
func _visual(h, w, L: Dictionary, M: Dictionary) -> void:
	var root: Node = h.tree.root
	var lv = LandmarkVisual.new()
	root.add_child(lv)
	lv.build(L)
	h.ok(lv.model != null and lv.mesh_count > 0, "tower glTF instantiated (%d meshes)" % lv.mesh_count)
	h.eq(lv.cut_tris, 0, "tower glTF drawn whole (no cut-out door or passage)")
	h.ok(lv.model.find_child("Torre del homenaje", true, false) != null or lv.model.find_child("Torre_del_homenaje", true, false) != null, "the keep is part of the drawn model")
	h.ok(lv.find_child("KeepInterior", true, false) == null, "no procedural keep interior")
	h.ok(lv.find_children("*", "OmniLight3D", true, false).is_empty(), "no interior torch lights")
	h.ok(lv.find_children("*", "MeshInstance3D", true, false).all(func(m): return m.is_visible_in_tree()), "nothing of the tower hidden")
	h.ok(not lv.has_method("update"), "no per-frame keep swap")
	h.ok(lv.sign_label == null and lv.find_children("*", "Label3D", true, false).is_empty(), "no floating name")
	lv.free()
	var tv = LandmarkVisual.new()
	root.add_child(tv)
	tv.build(M)
	h.ok(tv.model != null and tv.mesh_count > 0, "town glTF instantiated (%d meshes)" % tv.mesh_count)
	tv.free()
	var props = WorldProps.new()
	root.add_child(props)
	var s0: int = w.rnd.a
	props.build(w)
	h.eq(w.rnd.a, s0, "world_props.build does not touch w.rnd")
	h.eq(props.landmarks.size(), 2, "world_props builds both landmark visuals")
	props.free()


# ---------------- town ----------------
func _town_walk(h, w, M: Dictionary) -> void:
	var s: float = M.s
	var A: Dictionary = M.apron
	var st := Landmarks.to_world(M, Landmarks.TOWN_FOOT_M.x, Landmarks.TOWN_FOOT_M.y + (float(A.len) + 3.0) / s)
	_put(w, st.x, st.y, T.ground(st.x, st.y) + 1.0)
	var foot := Landmarks.to_world(M, Landmarks.TOWN_FOOT_M.x, Landmarks.TOWN_FOOT_M.y - 2.0)
	h.ok(_go(w, foot, 0.6, 900), "up the apron to the town gate")
	var path := _grid_path(M, Landmarks.TOWN_FOOT_M + Vector2(0, -4), Landmarks.TOWN_HALL)
	h.ok(path.size() > 40, "baked path from the gate to the great hall (%d cells)" % path.size())
	var miss := _go_path(w, path, 0.7, M)
	h.eq(miss, -1, "player walks through the gate and up the streets to the great hall")
	if miss >= 0:
		print("    town: stuck before waypoint %d/%d at %s (wanted %s)" % [miss, path.size(), str(w.P.pos), str(path[miss])])
		return
	var hall: Vector2 = M.hall
	h.ok(Vector2(w.P.pos.x, w.P.pos.z).distance_to(hall) < 10.0, "at the great hall's front (%.1f m from its centre; the hall itself is solid)" % Vector2(w.P.pos.x, w.P.pos.z).distance_to(hall))
	print("  town: gate y %.2f, great hall y %.2f" % [float(A.y), w.P.pos.y])
	h.ok(w.P.pos.y > float(A.y) + 8.0, "the great hall is up the hill (%.1f m above the gate)" % (w.P.pos.y - float(A.y)))
	h.near(w.P.pos.y, Landmarks.walk_floor(M, w.P.pos.x, w.P.pos.z), 0.3, "standing on the baked street floor")
	# a straight walk from outside the hill to its top is stopped by the dike / houses
	var c := Vector2(float(M.x), float(M.z))
	var back := c - (st - c).normalized() * (Landmarks.TOWN_FOOT + 10.0)
	if absf(back.x) < T.HALF - 14 and absf(back.y) < T.HALF - 14:
		_put(w, back.x, back.y, T.ground(back.x, back.y) + 1.0)
		_go(w, hall, 0.5, 1200)
		h.ok(w.P.pos.y < float(A.y) + 4.0, "the dike stops a straight walk up from the back (y %.1f)" % w.P.pos.y)
