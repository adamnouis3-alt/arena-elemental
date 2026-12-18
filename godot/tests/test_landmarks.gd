## Landmarks (landmarks.gd, landmark_visual.gd): the Salón de la Colina, the hill town («la montaña»). The world
## is built as main.gd does (worldgen, civs_gen.gd, then Landmarks.place). Checks:
##  * placement: deterministic, no w.rnd draws, clear of the plaza and every POI, nothing buried by the hill;
##  * the mountainside: continuous, meets the terrain, walkable from outside on most sides (player_sim.gd
##    update_player, real collisions), no falling through;
##  * town on foot: from the terrain through the gate and up the streets to the great hall;
##  * camera: Landmarks.cam_blocked inside the mountain, free above it;
##  * old saves: Landmarks.rescue lifts a position that is now inside the mountain;
##  * visual: the glTF drawn whole plus the mountainside, which matches the walked heights.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const LandmarkVisual := preload("res://scripts/game/landmark_visual.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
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
	var M := Landmarks.town(w)
	h.ok(not M.is_empty(), "town placed")
	if M.is_empty():
		h.finished = true
		return
	h.eq(w.rnd.a, s0, "Landmarks.place spends no w.rnd draws")
	h.ok(is_same(Landmarks.place(w), lst), "place() twice returns the same list")
	print("  town at x=%.1f z=%.1f y=%.2f rot=%.4f out=%.1f, great hall at x=%.1f z=%.1f, circles=%d" % [M.x, M.z, M.y, M.rot, M.out, M.hall.x, M.hall.y, M.cols.size()])
	h.eq(_ncols(w), n0 + M.cols.size(), "only the landmark's circles were added")
	_placement(h, w, M)
	_mountain(h, w, M)
	_town_walk(h, w, M)
	_camera(h, w, M)
	_rescue(h, w, M)
	_visual(h, w, M)
	h.finished = true


# ---------------- placement ----------------
func _placement(h, w, M: Dictionary) -> void:
	var w2 = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w2)
	var lst2: Array = Landmarks.place(w2)
	h.eq(lst2.size(), 1, "fresh world: one landmark")
	for k in ["x", "z", "rot", "y"]:
		h.near(float(lst2[0][k]), float(M[k]), 1e-9, "fresh world: same town " + k)
	h.ok(JS.hypot(M.x, M.z) > float(M.out) + T.PLAZA, "the mountain stays clear of the plaza (%.1f m)" % JS.hypot(M.x, M.z))
	var bad := 0
	var buried: Array = []
	for q in Landmarks.pois(w) + [[Landmarks.DRAGON_SITE.x, Landmarks.DRAGON_SITE.y, 30.0, false]]:
		if JS.hypot(float(q[0]) - float(M.x), float(q[1]) - float(M.z)) < Landmarks.TOWN_FOOT + float(q[2]):
			bad += 1
		if Landmarks.floor_h(M, q[0], q[1]) > T.ground(q[0], q[1]) + 0.5:
			buried.append(q)
	h.eq(bad, 0, "town footprint clear of every POI")
	h.eq(buried, [], "the mountainside buries no ruin, chest, camp or lair")
	var standing := 0
	for arr in [w.trees, w.rocks, w.bushes]:
		for o in arr:
			if not o.removed and (Landmarks.covers(M, o.x, o.z) or Landmarks.floor_h(M, o.x, o.z) > T.ground(o.x, o.z) + 0.3):
				standing += 1
	h.eq(standing, 0, "trees / rocks / bushes under the mountain are removed")
	h.eq(Landmarks.name_at(w, float(M.x), float(M.z)), Landmarks.TOWN_NAME, "name at the town")
	h.eq(Landmarks.name_at(w, 0.0, 0.0), "", "no landmark name at the plaza")


# ---------------- the mountainside ----------------
func _mountain(h, w, M: Dictionary) -> void:
	var c := Vector2(float(M.x), float(M.z))
	# continuous outside the town: no wall in the heights the player walks on
	var steps := 0
	var jumps := 0
	for k in 32:
		var dir := Vector2(sin(k * TAU / 32.0), cos(k * TAU / 32.0))
		var prev := -1e9
		var d := float(M.out) + 6.0
		while d > 0.0:
			var q := c + dir * d
			if Landmarks.walk_floor(M, q.x, q.y) > -1e8:
				break
			var y := maxf(T.ground(q.x, q.y), Landmarks.skirt_h(M, q.x, q.y))
			if prev > -1e8:
				steps += 1
				if y - prev > 0.55:
					jumps += 1
			prev = y
			d -= 0.5
	h.ok(steps > 1000 and jumps * 100 < steps, "mountainside climbs without walls (%d steep samples of %d)" % [jumps, steps])
	# straight walks up from the terrain on 8 sides reach the town's height, never under the floor
	var tried := 0
	var up := 0
	var rim := float(M.y)
	for k in 8:
		var dir := Vector2(sin(k * TAU / 8.0), cos(k * TAU / 8.0))
		var st := c + dir * (float(M.out) + 4.0)
		if absf(st.x) > T.HALF - 14 or absf(st.y) > T.HALF - 14 or T.ground(st.x, st.y) < 0.5:
			continue
		tried += 1
		_put(w, st.x, st.y, T.ground(st.x, st.y) + 1.0)
		_go(w, c, 0.5, 6000) # andando (1,15 m/s): la subida entera
		var f := Landmarks.floor_h(M, w.P.pos.x, w.P.pos.z)
		h.ok(w.P.pos.y > f - 0.6, "side %d: standing on the mountain, not inside it (y %.1f floor %.1f)" % [k, w.P.pos.y, f])
		if w.P.pos.y > rim - 0.5:
			up += 1
	h.ok(tried >= 6 and up * 3 >= tried * 2, "a straight walk climbs the mountain on %d of %d sides" % [up, tried])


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


## Cheapest path over the baked grid of L (4-neighbour, floors within 1.5 m, so no wall circle on the
## way) between two model points; cells with an edge that is not passable (a wall circle touches them) cost
## more, so the path keeps to the middle of streets and stairs. Dial's algorithm. World waypoints.
static func _grid_path(L: Dictionary, from_m: Vector2, to_m: Vector2) -> Array:
	var D := Landmarks.walk_data(String(L.walk))
	var nx: int = D.nx
	var nz: int = D.nz
	var cell: float = D.cell
	var F: PackedFloat32Array = D.F
	var stepm: float = 1.5 / float(L.s)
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


## Camera (main.gd _update_cam): blocked inside the mountain, free above it.
func _camera(h, w, M: Dictionary) -> void:
	var c := Vector2(float(M.x), float(M.z))
	var q := c + Vector2(0, -1) * (Landmarks.TOWN_FOOT + 12.0)
	var f := Landmarks.floor_h(M, q.x, q.y)
	h.ok(f > T.ground(q.x, q.y) + 1.0, "a point on the mountainside (%.1f m above the terrain)" % (f - T.ground(q.x, q.y)))
	h.ok(Landmarks.cam_blocked(w, q.x, f - 0.5, q.y), "camera blocked inside the mountain")
	h.ok(not Landmarks.cam_blocked(w, q.x, f + 2.0, q.y), "camera free above the mountainside")
	h.ok(not Landmarks.cam_blocked(w, float(M.x) - 300.0, 50.0, float(M.z)), "camera free far from the town")


## Old saves: a position now inside the mountain is lifted onto it; others are kept.
func _rescue(h, w, M: Dictionary) -> void:
	var c := Vector2(float(M.x), float(M.z))
	var q := c + Vector2(0, -1) * (Landmarks.TOWN_FOOT + 12.0)
	var f := Landmarks.floor_h(M, q.x, q.y)
	var p := Landmarks.rescue(w, Vector3(q.x, T.ground(q.x, q.y), q.y))
	h.near(p.y, f, 0.05, "old save under the mountainside moves up onto it")
	var mi: Array = Landmarks.walk_spots(M, -1e9, 1e9, 6)
	var tp: Vector2 = mi[mi.size() / 2]
	var town_p := Vector3(tp.x, Landmarks.walk_floor(M, tp.x, tp.y), tp.y)
	h.ok(Landmarks.rescue(w, town_p) == town_p, "old save on a town street: unchanged")
	var far := Vector3(float(M.x) - 300.0, 10.0, float(M.z))
	h.ok(Landmarks.rescue(w, far) == far, "old save far away: unchanged")


# ---------------- visual ----------------
func _visual(h, w, M: Dictionary) -> void:
	var root: Node = h.tree.root
	var tv = LandmarkVisual.new()
	root.add_child(tv)
	tv.build(M)
	h.ok(tv.model != null and tv.mesh_count > 0, "town glTF instantiated (%d meshes)" % tv.mesh_count)
	h.ok(tv.sign_label == null and tv.find_children("*", "Label3D", true, false).is_empty(), "no floating name")
	h.ok(tv.skirt_n > 3000 and tv.find_child("Ladera", false, false) != null, "mountainside drawn (%d triangles)" % tv.skirt_n)
	tv.free()
	var props = WorldProps.new()
	root.add_child(props)
	var s0: int = w.rnd.a
	props.build(w)
	h.eq(w.rnd.a, s0, "world_props.build does not touch w.rnd")
	h.eq(props.landmarks.size(), 1, "world_props builds the landmark visual")
	props.free()


# ---------------- town ----------------
func _town_walk(h, w, M: Dictionary) -> void:
	var s: float = M.s
	var foot := Landmarks.to_world(M, Landmarks.TOWN_FOOT_M.x, Landmarks.TOWN_FOOT_M.y - 2.0)
	var c := Vector2(float(M.x), float(M.z))
	var st := c + (foot - c).normalized() * (float(M.out) + 4.0)
	_put(w, st.x, st.y, T.ground(st.x, st.y) + 1.0)
	var y0: float = w.P.pos.y
	h.ok(_go(w, foot, 0.8, 6000), "up the mountain to the town gate") # andando (1,15 m/s)
	var path := _grid_path(M, Landmarks.TOWN_FOOT_M + Vector2(0, -4), Landmarks.TOWN_HALL)
	h.ok(path.size() > 40, "baked path from the gate to the great hall (%d cells)" % path.size())
	var miss := _go_path(w, path, 0.7, M)
	h.eq(miss, -1, "player walks through the gate and up the streets to the great hall")
	if miss >= 0:
		print("    town: stuck before waypoint %d/%d at %s (wanted %s)" % [miss, path.size(), str(w.P.pos), str(path[miss])])
		return
	var hall: Vector2 = M.hall
	h.ok(Vector2(w.P.pos.x, w.P.pos.z).distance_to(hall) < 10.0, "at the great hall's front (%.1f m from its centre; the hall itself is solid)" % Vector2(w.P.pos.x, w.P.pos.z).distance_to(hall))
	print("  town: start y %.2f, great hall y %.2f" % [y0, w.P.pos.y])
	h.ok(w.P.pos.y > y0 + 12.0, "the great hall is up the mountain (%.1f m above the start)" % (w.P.pos.y - y0))
	h.near(w.P.pos.y, Landmarks.walk_floor(M, w.P.pos.x, w.P.pos.z), 0.3, "standing on the baked street floor")
