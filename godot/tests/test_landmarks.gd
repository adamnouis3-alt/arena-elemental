## Landmarks (landmarks.gd, tower_interior.gd, landmark_visual.gd): the Torre Oscura in its dark zone (the
## "Tierras Sombrías") and the Salón de la Colina. The world is built as main.gd does (worldgen, civs_gen.gd,
## then Landmarks.place). Checks:
##  * placement: deterministic, no w.rnd draws, tower >= TOWER_MIN_D from the plaza and clear of every POI,
##    no settlement / camp / market / village inside the dark zone, town clear of the zone;
##  * zone: dark_k 1 at the tower, 0 outside, the terrain vertex tint only inside, darkened plants;
##  * tower on foot (player_sim.gd update_player, real collisions): apron -> escalinata -> courtyard -> stair
##    -> door into the hall -> spiral ramp -> top floor; the door is passable, walls stop straight walks
##    elsewhere (keep shell from the plinth, rail from the hall, outer tiers from the terrain);
##  * visual: glTF + cuts + interior (walls, ramp, torches with lights); the keep hides while inside;
##  * town on foot: through the gate and up the streets to the great hall.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const TI := preload("res://scripts/world/tower_interior.gd")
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
	var I: Dictionary = L.interior
	print("  tower at x=%.1f z=%.1f y=%.2f rot=%.4f pass=%d (%.1f m from the plaza), keep hall at x=%.1f z=%.1f y=%.2f, circles=%d cleared=%d" % [
		L.x, L.z, L.y, L.rot, int(L.pass), JS.hypot(L.x, L.z), I.x, I.z, I.y0, L.cols.size(), L.cleared])
	print("  dark zone centre x=%.1f z=%.1f r=%.0f m" % [L.zone.x, L.zone.z, L.zone.r])
	print("  town at x=%.1f z=%.1f y=%.2f rot=%.4f, great hall at x=%.1f z=%.1f, circles=%d" % [M.x, M.z, M.y, M.rot, M.hall.x, M.hall.y, M.cols.size()])
	h.eq(_ncols(w), n0 + L.cols.size() + I.cols.size() + M.cols.size(), "only the landmarks' circles were added")
	_placement(h, w, L, M)
	_zone(h, w, L)
	_tower_walk(h, w, L)
	_interior_walls(h, w, L)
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


## Waypoints of the keep, local metres -> world.
static func _loc(I: Dictionary, pts: Array) -> Array:
	return pts.map(func(p: Vector2) -> Vector2: return TI.to_world(I, p.x, p.y))


func _tower_walk(h, w, L: Dictionary) -> void:
	var I: Dictionary = L.interior
	var y0: float = I.y0
	var s: float = L.s
	# start on the terrain in front of the apron
	var A: Dictionary = L.apron
	var st := Landmarks.to_world(L, Landmarks.TOWER_FOOT_M.x, Landmarks.TOWER_FOOT_M.y + (float(A.len) + 3.0) / s)
	_put(w, st.x, st.y, T.ground(st.x, st.y) + 1.0)
	h.near(w.P.pos.y, T.ground(st.x, st.y), 0.05, "start on the terrain")
	# apron to the stair foot
	var foot := Landmarks.to_world(L, Landmarks.TOWER_FOOT_M.x, Landmarks.TOWER_FOOT_M.y - 2.0)
	h.ok(_go(w, foot, 0.6, 900), "up the apron to the escalinata")
	# the door of the keep: just outside the front face (model z 40.7), on the plinth
	var door_m := Vector2(Landmarks.KEEP_C.x, 48.0)
	var path := _grid_path(L, Landmarks.TOWER_FOOT_M + Vector2(0, -3), door_m)
	h.ok(path.size() > 15, "baked path from the stair foot to the keep door (%d cells)" % path.size())
	var miss := _go_path(w, path, 0.7, L)
	h.eq(miss, -1, "player walks the escalinata, gatehouse, courtyard and stair to the door")
	if miss >= 0:
		print("    stuck before waypoint %d/%d at %s (wanted %s)" % [miss, path.size(), str(w.P.pos), str(path[miss])])
		return
	var court := Landmarks.world_y(L, Landmarks.KEEP_FLOOR)
	h.near(w.P.pos.y, court, 0.6, "at the door on the plinth (y %.2f)" % w.P.pos.y)
	# through the door into the hall
	miss = _go_path(w, _loc(I, [Vector2(0, 13.5), Vector2(0, 9.0), Vector2(0, 4.0), Vector2(0, 0)]))
	h.eq(miss, -1, "through the door into the hall")
	h.ok(TI.inside(I, w.P.pos), "inside the keep")
	h.near(w.P.pos.y, y0, 0.35, "standing on the hall floor (y %.2f, hall %.2f)" % [w.P.pos.y, y0])
	# round the throne to the ramp foot at the back, then three turns of the ramp
	var pts: Array = [Vector2(2.3, -4.0), Vector2(1.9, -6.8), Vector2(0, -8.6), Vector2(0, -9.6)]
	var r := 9.6
	var a := PI
	while a < PI + 3.0 * TAU + 0.45:
		a += 0.12
		pts.append(Vector2(sin(a) * r, cos(a) * r))
	miss = _go_path(w, _loc(I, pts), 0.8)
	h.eq(miss, -1, "up the spiral ramp (3 turns)")
	if miss >= 0:
		var l := TI.to_local(I, w.P.pos.x, w.P.pos.z)
		print("    ramp: stuck before waypoint %d/%d, local %s y=%.2f (rel %.2f)" % [miss, pts.size(), str(l), w.P.pos.y, w.P.pos.y - y0])
		return
	h.near(w.P.pos.y - y0, float(TI.LV[3]), 0.4, "on the top floor (%.2f m above the hall)" % (w.P.pos.y - y0))
	# through the back landing to the chest
	miss = _go_path(w, _loc(I, [Vector2(0, -9.6), Vector2(0, -7.4), Vector2(2.2, -6.0), Vector2(2.2, 0.0), Vector2(0.4, 1.8)]))
	h.eq(miss, -1, "across the top floor to the chest")
	h.near(w.P.pos.y - y0, float(TI.LV[3]), 0.3, "top floor y")
	h.ok(TI.inside(I, w.P.pos), "still inside the keep on the top floor")
	var ch: Dictionary = I.chest
	h.ok(JS.hypot(float(ch.x) - w.P.pos.x, float(ch.z) - w.P.pos.z) < 2.5 and absf(float(ch.y) - w.P.pos.y) < 0.3, "the tower chest is reachable")
	h.ok(w.chests.has(ch), "the tower chest is a world chest")
	# heights of the floors / ramp
	var c := Vector2(float(I.x), float(I.z))
	h.near(w.ground_at(c.x, c.y, y0 + 0.2), y0, 0.3, "hall floor under the centre")
	h.near(w.ground_at(c.x, c.y, y0 + float(TI.LV[1]) + 0.2), y0 + float(TI.LV[1]), 1e-4, "floor 1")
	h.near(w.ground_at(c.x, c.y, y0 + float(TI.LV[2]) + 0.2), y0 + float(TI.LV[2]), 1e-4, "floor 2")
	h.near(w.ground_at(c.x, c.y, y0 + 40.0), y0 + float(TI.LV[3]), 1e-4, "top floor")
	var rp := TI.to_world(I, -10.0, 0.0) # a quarter turn up the ramp
	h.near(w.ground_at(rp.x, rp.y, y0 + 2.5), y0 + TI.TURN * 0.25, 1e-3, "ramp a quarter turn up")


## Straight walks that must be stopped.
func _interior_walls(h, w, L: Dictionary) -> void:
	var I: Dictionary = L.interior
	var y0: float = I.y0
	# hall: the rail keeps you off the ramp band except at the landings
	var c := TI.to_world(I, 0, 0)
	_put(w, c.x, c.y, y0 + 0.5)
	_go(w, TI.to_world(I, 20.0, 0.0), 0.5, 300)
	var l := TI.to_local(I, w.P.pos.x, w.P.pos.z)
	h.ok(l.length() < TI.R_RAIL, "hall: the rail stops a walk to the side (r %.2f)" % l.length())
	# ramp band at hall level: the keep shell stops a walk out of the back
	var b := TI.to_world(I, 0, -9.6)
	_put(w, b.x, b.y, y0 + 0.5)
	_go(w, TI.to_world(I, 0.0, -25.0), 0.5, 300)
	l = TI.to_local(I, w.P.pos.x, w.P.pos.z)
	h.ok(l.length() < 13.5 and absf(w.P.pos.y - y0) < 1.0, "hall: the keep wall stops a walk out of the back (r %.2f)" % l.length())
	# the ramp passes over the door: the closed door column stops a walk out from the ramp
	var rd := TI.to_world(I, 0, 9.4)
	_put(w, rd.x, rd.y, y0 + TI.TURN * 0.5 + 0.3)
	h.near(w.P.pos.y - y0, TI.TURN * 0.5, 0.05, "on the ramp above the door")
	_go(w, TI.to_world(I, 0.0, 25.0), 0.5, 300)
	l = TI.to_local(I, w.P.pos.x, w.P.pos.z)
	h.ok(l.y < 10.6 and w.P.pos.y > y0 + 3.0, "ramp: the wall over the door stops a walk out (local z %.2f)" % l.y)
	# the keep's front face beside the door
	for sd in [-1.0, 1.0]:
		var fp := TI.to_world(I, sd * 2.4, 14.0)
		_put(w, fp.x, fp.y, y0 + 0.5)
		_go(w, TI.to_world(I, sd * 9.0, 0.0), 0.5, 300)
		l = TI.to_local(I, w.P.pos.x, w.P.pos.z)
		h.ok(absf(l.x) < TI.DOOR_HALF or l.y > 11.0, "front face beside the door: no way in through the wall (local %s)" % str(l))
	# terrain: the tiers stop straight walks to the tower from the sides and the back
	var Lc := Vector2(float(L.x), float(L.z))
	var court_y := Landmarks.world_y(L, Landmarks.COURT_Y)
	var tried := 0
	var stopped := 0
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


# ---------------- visual ----------------
func _visual(h, w, L: Dictionary, M: Dictionary) -> void:
	var root: Node = h.tree.root
	var lv = LandmarkVisual.new()
	root.add_child(lv)
	lv.build(L)
	h.ok(lv.model != null and lv.mesh_count > 0, "tower glTF instantiated (%d meshes)" % lv.mesh_count)
	h.ok(lv.keep_node != null and lv.watch_node != null, "keep and watchtower nodes found")
	h.ok(lv.cut_tris > 0, "door / passage cut out of the model (%d triangles)" % lv.cut_tris)
	h.ok(lv.interior != null and lv.interior.get_child_count() > 8, "procedural interior built")
	h.ok(lv.lights.size() >= 8, "torch lights (%d)" % lv.lights.size())
	h.ok(lv.sign_label == null and lv.find_children("*", "Label3D", true, false).is_empty(), "no floating name")
	var I: Dictionary = L.interior
	lv.update(Vector3(I.x, float(I.y0) + 1.0, I.z), 0.1)
	h.ok(lv.inside and not lv.keep_node.visible and not lv.watch_node.visible, "inside: the glTF keep and watchtowers hide")
	h.ok(lv.lights.all(func(l): return l.visible), "inside: torches lit")
	lv.update(Vector3(float(I.x) + 300.0, 0, I.z), 0.1)
	h.ok(not lv.inside and lv.keep_node.visible and lv.watch_node.visible, "outside: the keep shows again")
	h.ok(lv.lights.all(func(l): return not l.visible), "far: torch lights off")
	lv.free()
	var tv = LandmarkVisual.new()
	root.add_child(tv)
	tv.build(M)
	h.ok(tv.model != null and tv.mesh_count > 0 and tv.interior == null, "town glTF instantiated (%d meshes)" % tv.mesh_count)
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
