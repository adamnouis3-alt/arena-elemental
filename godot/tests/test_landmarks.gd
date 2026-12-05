## Landmarks (landmarks.gd + landmark_visual.gd): the Castell de Sant Ferran in the open world.
## Placement is deterministic and valid (>= 250 m from the plaza, dry ground, clear of camps / lairs /
## ruins / village / golems / chests / tunnels / traps), spends no w.rnd draws, its wall circles block a
## straight walk through a wall while the gate leads in (grid flood fill with Collision.blocked and walks
## with Collision.push_out_xz), and the visual instantiates the GLB and the sign.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const LandmarkVisual := preload("res://scripts/game/landmark_visual.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
const T := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const PLAYER_R := 0.38 # player_sim.gd push_out radius


static func _ncols(w) -> int:
	var n := 0
	for k in w.cols.grid:
		n += w.cols.grid[k].size()
	return n


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	var s0: int = w.rnd.a
	var n0 := _ncols(w)
	var t0 := Time.get_ticks_msec()
	var L: Dictionary = Landmarks.place(w)
	print("  Landmarks.place in %d ms" % (Time.get_ticks_msec() - t0))
	h.ok(not L.is_empty(), "a site was found")
	if L.is_empty():
		h.finished = true
		return
	print("  castle at x=%.2f z=%.2f rot=%.4f y=%.2f slope=(%.4f, %.4f) dev=%.2f circles=%d cleared=%d" % [
		L.x, L.z, L.rot, L.y, L.gx, L.gz, L.dev, L.cols.size(), L.cleared])
	h.eq(w.rnd.a, s0, "Landmarks.place spends no w.rnd draws")
	h.eq(_ncols(w), n0 + L.cols.size(), "only the castle's circles were added")
	_placement(h, w, L)
	_colliders(h, w, L)
	_visual(h, w, L)
	h.finished = true


func _placement(h, w, L: Dictionary) -> void:
	# deterministic: same record on a second search over the same world, and pinned values
	var again := Landmarks.find_site(w)
	for k in ["x", "z", "rot", "y", "gx", "gz"]:
		h.near(float(again[k]), float(L[k]), 1e-9, "second search gives the same " + k)
	h.near(float(L.x), -142.5, 1e-6, "pinned site x")
	h.near(float(L.z), 222.5, 1e-6, "pinned site z")
	h.ok(is_same(Landmarks.place(w), L), "place() twice returns the same record")
	h.eq(Landmarks.list(w).size(), 1, "one landmark")
	h.ok(JS.hypot(L.x, L.z) >= 250.0, "centre >= 250 m from the plaza (%.1f)" % JS.hypot(L.x, L.z))
	h.ok(float(L.r) > 70.0 and float(L.r) < 150.0, "footprint radius %.1f m (castle ~150 m across)" % float(L.r))
	# dry ground under every footprint sample (exact terrain), and not "Lago" at gate / parade
	var wet := 0
	var lo := 1e9
	var hi := -1e9
	for i in Landmarks.FOOT.size() / 2:
		var p := Landmarks.to_world(L, Landmarks.FOOT[i * 2], Landmarks.FOOT[i * 2 + 1])
		var g := T.ground(p.x, p.y)
		lo = minf(lo, g)
		hi = maxf(hi, g)
		if g < 1.0:
			wet += 1
		if absf(p.x) >= T.HALF - 10 or absf(p.y) >= T.HALF - 10:
			h.ok(false, "footprint sample %d inside the map" % i)
	print("  ground under the footprint %.2f .. %.2f m" % [lo, hi])
	h.eq(wet, 0, "no footprint sample in water")
	h.ok(float(L.gate.y) > 0.5 and float(L.parade.y) > 0.5, "gate and parade on dry ground")
	# clear of every generated point of interest
	for q in Landmarks.pois(w):
		var qx: float = q[0]
		var qz: float = q[1]
		if Landmarks.covers(L, qx, qz):
			h.ok(false, "poi (%.1f, %.1f) not under the castle" % [qx, qz])
	var near_bad := 0
	for o in L.cols:
		for Lr in w.lairs:
			if JS.hypot(float(o.x) - float(Lr.x), float(o.z) - float(Lr.z)) < 34.0:
				near_bad += 1
		for c in w.camps:
			if JS.hypot(float(o.x) - float(c.x), float(o.z) - float(c.z)) < float(c.R) + 8.0:
				near_bad += 1
		for r in w.ruins:
			if JS.hypot(float(o.x) - float(r.x), float(o.z) - float(r.z)) < 16.0:
				near_bad += 1
		if JS.hypot(float(o.x) - float(w.village.x), float(o.z) - float(w.village.z)) < 22.0:
			near_bad += 1
		for g in w.golem_spots:
			if JS.hypot(float(o.x) - float(g.x), float(o.z) - float(g.z)) < 3.0:
				near_bad += 1
	h.eq(near_bad, 0, "no castle circle in a lair, camp, ruin, the village or on a golem")
	# nothing generated still stands inside the works
	var standing := 0
	for arr in [w.trees, w.rocks, w.bushes]:
		for o in arr:
			if not o.removed and Landmarks.covers(L, o.x, o.z):
				standing += 1
	h.eq(standing, 0, "trees / rocks / bushes under the works are removed")
	# barracks / parade / rampart feet sit on the terrain once draped (rigid plane + drape field)
	var rigid := 0.0
	var worst := 0.0
	var lo_d := 1e9
	var hi_d := -1e9
	for i in Landmarks.GROUND.size() / 4:
		var u: float = Landmarks.GROUND[i * 4]
		var v: float = Landmarks.GROUND[i * 4 + 1]
		var p := Landmarks.to_world(L, u, v)
		var my := Landmarks.model_y(L, u, v, Landmarks.GROUND[i * 4 + 2])
		var g := T.ground(p.x, p.y)
		rigid = maxf(rigid, absf(g - my))
		var d: float = g - (my + Landmarks.drape_at(L, p.x, p.y))
		worst = maxf(worst, absf(d))
		lo_d = minf(lo_d, d)
		hi_d = maxf(hi_d, d)
	print("  model ground vs terrain at %d samples: rigid off by <= %.2f m, draped %.2f .. %.2f m (+ = sunk)" % [Landmarks.GROUND.size() / 4, rigid, lo_d, hi_d])
	h.ok(lo_d > -0.6, "draped barracks / parade float at most 0.6 m (%.2f)" % lo_d)
	h.ok(hi_d < 1.5, "draped barracks / parade sink at most 1.5 m (%.2f)" % hi_d)
	h.ok(worst < rigid, "the drape brings the model closer to the terrain")
	var D: Dictionary = L.drape
	var dn: int = D.n
	h.ok(float(D.x0) + (dn - 1) * float(D.step) >= float(L.x) + float(L.r), "drape grid covers the footprint")
	var img: Image = Landmarks.drape_image(L)
	var r4: Vector4 = Landmarks.drape_rect(L)
	var tp := Vector2(L.parade.x, L.parade.z)
	var tx := int((tp.x - r4.x) * r4.z * dn)
	var tz := int((tp.y - r4.y) * r4.w * dn)
	var node := Vector2(float(D.x0) + tx * float(D.step), float(D.z0) + tz * float(D.step))
	h.near(img.get_pixel(tx, tz).r, Landmarks.drape_at(L, node.x, node.y), 0.02, "drape texel = drape_at at its grid node")
	# place name
	h.eq(Landmarks.name_at(w, float(L.parade.x), float(L.parade.z)), "Castillo de Sant Ferran", "name on the parade ground")
	h.eq(Landmarks.name_at(w, 0.0, 0.0), "", "no landmark name at the plaza")


## Flood fill over a 1 m grid of cells free for the player (Collision.blocked), from `start`.
static func _flood(w, L: Dictionary, start: Vector2) -> Dictionary:
	var half := float(L.r) + 10.0
	var x0 := float(L.x) - half
	var z0 := float(L.z) - half
	var n := int(half * 2.0) + 1
	var seen := PackedByteArray()
	seen.resize(n * n)
	var free := PackedByteArray()
	free.resize(n * n)
	for j in n:
		for i in n:
			var x := x0 + i
			var z := z0 + j
			free[j * n + i] = 1 if (absf(x) < T.HALF - 10 and absf(z) < T.HALF - 10 and not w.cols.blocked(x, z, PLAYER_R)) else 0
	var si := clampi(int(roundf(start.x - x0)), 0, n - 1)
	var sj := clampi(int(roundf(start.y - z0)), 0, n - 1)
	var q: Array = [Vector2i(si, sj)]
	seen[sj * n + si] = 1
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var e: Vector2i = c + d
			if e.x < 0 or e.y < 0 or e.x >= n or e.y >= n:
				continue
			var k := e.y * n + e.x
			if seen[k] or not free[k]:
				continue
			seen[k] = 1
			q.append(e)
	return {"seen": seen, "free": free, "n": n, "x0": x0, "z0": z0, "start_free": free[sj * n + si] == 1}


static func _reached(F: Dictionary, p: Vector2, rad: float) -> bool:
	var n: int = F.n
	var seen: PackedByteArray = F.seen
	for dj in range(-int(rad), int(rad) + 1):
		for di in range(-int(rad), int(rad) + 1):
			var i := int(roundf(p.x - float(F.x0))) + di
			var j := int(roundf(p.y - float(F.z0))) + dj
			if i >= 0 and j >= 0 and i < n and j < n and seen[j * n + i]:
				return true
	return false


## Walks from a to b in 0.25 m steps with push_out_xz after each step (like player_sim.gd).
static func _walk(w, a: Vector2, b: Vector2, steps: int) -> Vector2:
	var p := a
	for s in steps:
		var d := b - p
		if d.length() < 0.25:
			break
		p += d.normalized() * 0.25
		p = w.cols.push_out_xz(p.x, p.y, PLAYER_R)
	return p


func _colliders(h, w, L: Dictionary) -> void:
	h.ok(L.cols.size() > 1500, "wall circles added (%d)" % L.cols.size())
	var c := Vector2(L.x, L.z)
	var gate := Vector2(L.gate.x, L.gate.z)
	var parade := Vector2(L.parade.x, L.parade.z)
	var outside := c + (gate - c).normalized() * (float(L.r) + 6.0)
	var F := _flood(w, L, outside)
	h.ok(F.start_free, "flood start outside the castle is free")
	h.ok(_reached(F, parade, 2.0), "parade ground reachable from outside on foot")
	h.ok(_reached(F, gate, 2.0), "gate reachable")
	# close the gate passage: the parade must become unreachable (walls are closed everywhere else)
	var plug: Array = []
	var ps: Array = Landmarks.passages(L)
	var a: Vector2 = ps[0][0]
	var b: Vector2 = ps[1][1]
	var dir := (b - a).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	for k in 9:
		var m := a.lerp(b, (k + 0.5) / 9.0)
		for s in range(-4, 5):
			plug.append(w.cols.add_col(m.x + nrm.x * s * 0.6, m.y + nrm.y * s * 0.6, 0.6))
	var F2 := _flood(w, L, outside)
	h.ok(not _reached(F2, parade, 2.0), "with the gate passage plugged the parade is closed off")
	for o in plug:
		o.off = true
	# straight walk through the wall: from outside towards the parade, away from the gate
	var blocked_walks := 0
	var tries := 0
	for k in 8:
		var ang := k / 8.0 * TAU
		var start := parade + Vector2(sin(ang), cos(ang)) * (float(L.r) + 4.0)
		if start.distance_to(gate) < 40.0 or absf(start.x) > T.HALF - 12 or absf(start.y) > T.HALF - 12:
			continue
		tries += 1
		var end := _walk(w, start, parade, 2000)
		if end.distance_to(parade) > 15.0:
			blocked_walks += 1
	h.ok(tries >= 4, "enough straight walks tried (%d)" % tries)
	h.eq(blocked_walks, tries, "every straight walk from outside to the parade is stopped by the walls")
	# the gate passage itself is walkable: through the gate from the bridge side to its parade side
	var p0: Vector2 = ps[1][1]
	var p1: Vector2 = ps[0][0]
	var end2 := _walk(w, p0, p1, 400)
	h.ok(end2.distance_to(p1) < 0.6, "walking the gate passage is not blocked (%.2f m short)" % end2.distance_to(p1))
	# one escarp face up close: the player stops in front of it
	var R0: Array = Landmarks.RINGS[0]
	var pts: Array = R0[2]
	var flags: String = R0[1]
	var best := -1
	var bl := 0.0
	for i in pts.size() / 2:
		if flags[i] != "1":
			continue
		var j := (i + 1) % (pts.size() / 2)
		var l := Vector2(pts[i * 2], pts[i * 2 + 1]).distance_to(Vector2(pts[j * 2], pts[j * 2 + 1]))
		if l > bl:
			bl = l
			best = i
	var j2 := (best + 1) % (pts.size() / 2)
	var ea := Landmarks.to_world(L, pts[best * 2], pts[best * 2 + 1])
	var eb := Landmarks.to_world(L, pts[j2 * 2], pts[j2 * 2 + 1])
	var mid := (ea + eb) * 0.5
	var inward := Vector2(-(eb - ea).normalized().y, (eb - ea).normalized().x)
	var e3 := _walk(w, mid - inward * 5.0, mid + inward * 5.0, 200)
	h.ok((e3 - mid).dot(inward) < 0.0, "walk into the longest wall face stops outside it (%.2f m)" % (e3 - mid).dot(inward))


func _visual(h, w, L: Dictionary) -> void:
	var root: Node = h.tree.root
	var lv = LandmarkVisual.new()
	root.add_child(lv)
	lv.build(L)
	h.ok(lv.model != null, "castle.glb instantiated")
	h.ok(lv.mesh_count > 300, "castle meshes (%d)" % lv.mesh_count)
	h.ok(lv.surface_count >= lv.mesh_count, "every surface restyled")
	h.ok(lv.sign_label != null and lv.sign_label.text == "Castillo de Sant Ferran", "sign text")
	h.ok(lv.sign_label.position.y > float(L.gate.y) + 5.0, "sign above the gate")
	h.ok(lv.sign_label.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "sign faces the camera")
	h.ok(lv.sign_label.visibility_range_end >= 120.0, "sign visible from >= 120 m")
	h.ok(lv.drape_tex != null and lv.drape_tex.get_width() == int(L.drape.n), "drape texture built")
	h.ok(lv._shader != null and lv._shader.code.contains("world_vertex_coords"), "castle drape shader")
	# world AABB of the model
	var box := AABB()
	var first := true
	var unstyled := 0
	var keys := {}
	var stack: Array = [lv.model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var bb: AABB = mi.global_transform * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				unstyled += 1
			for s in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(s) as ShaderMaterial
				if m == null:
					unstyled += 1
				else:
					keys[LandmarkVisual.key_of(String(mi.name), mi.mesh.surface_get_material(s))] = true
	print("  castle AABB %s" % str(box))
	h.eq(unstyled, 0, "every mesh casts shadows and has its colour material")
	h.ok(not keys.has(""), "every surface maps to a known material key")
	h.ok(box.size.x > 120.0 and box.size.x < 200.0 and box.size.z > 120.0 and box.size.z < 200.0, "castle ~150 m across (%.0f x %.0f)" % [box.size.x, box.size.z])
	var cen := box.get_center()
	h.ok(Vector2(cen.x, cen.z).distance_to(Vector2(L.x, L.z)) < 12.0, "model centred on the site")
	h.ok(box.size.y > 5.0 and box.size.y < 60.0, "model height %.1f m" % box.size.y)
	lv.free()
	# through world_props.build (as main.gd does)
	var props = WorldProps.new()
	root.add_child(props)
	var s0: int = w.rnd.a
	props.build(w)
	h.eq(w.rnd.a, s0, "world_props.build with the castle does not touch w.rnd")
	h.eq(props.landmarks.size(), 1, "world_props builds the castle visual")
	h.ok(props.landmarks.size() == 1 and props.landmarks[0].model != null, "world_props castle has its model")
	props.free()
