## Landmarks are open: no invisible walls on open edges or terrace steps (landmarks.gd add_walk only
## puts circles against solid building mass). Climbing a terrace face is stopped one way by
## Collision.ledge_blocked; dropping off is always free. Creatures keep to their level (mobs.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const T := preload("res://scripts/world/terrain.gd")


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	for L in [Landmarks.town(w), Landmarks.tower(w)]:
		h.ok(not L.is_empty(), "landmark placed")
		if L.is_empty():
			continue
		var n: String = String(L.n)
		var c := Vector2(float(L.x), float(L.z))
		var spots: Array = Landmarks.walk_spots(L, -1e9, 1e9, 2)
		# side entries: floor cells near the model's edge whose ground just outside is level with them
		var entries := 0
		var dirs := {}
		for p in spots:
			var f: float = Landmarks.walk_floor(L, p.x, p.y)
			var out: Vector2 = p + (p - c).normalized() * 3.0
			if Landmarks.walk_floor(L, out.x, out.y) > -1e8:
				continue
			if absf(T.ground(out.x, out.y) - f) > 0.5:
				continue
			var free := true
			for k in 13:
				var q: Vector2 = out.lerp(p, k / 12.0)
				if w.cols.blocked(q.x, q.y, 0.38) or w.cols.ledge_blocked(q.x, q.y, maxf(T.ground(q.x, q.y), Landmarks.walk_floor(L, q.x, q.y))):
					free = false
					break
			if free:
				entries += 1
				dirs[int(floorf((atan2(p.y - c.y, p.x - c.x) + PI) / (TAU / 8.0))) % 8] = true
		# ramps: front apron + side ramps, each walkable from its foot on the terrain up to the floor
		var ramps: Array = L.get("ramps", [])
		if L == Landmarks.town(w):
			h.ok(ramps.size() >= 2, "%s: %d side ramps besides the front one" % [n, ramps.size()])
		var walked := 0
		for R in ramps:
			var dir := Vector2(float(R.dx), float(R.dz))
			var ok := true
			var a := float(R.len)
			while a >= -0.3:
				var mq: Vector2 = Vector2(float(R.mx), float(R.mz)) + dir * a / float(L.s)
				var q := Landmarks.to_world(L, mq.x, mq.y)
				var y: float = maxf(T.ground(q.x, q.y), Landmarks.ramp_h(L, R, q.x, q.y))
				if w.cols.blocked(q.x, q.y, 0.38) or w.cols.ledge_blocked(q.x, q.y, y):
					ok = false
					break
				a -= 0.5
			if ok:
				walked += 1
			var top := Landmarks.to_world(L, float(R.mx), float(R.mz))
			dirs[int(floorf((atan2(top.y - c.y, top.x - c.x) + PI) / (TAU / 8.0))) % 8] = true
		h.eq(walked, ramps.size(), "%s: every side ramp walkable from the terrain to the floor" % n)
		if L == Landmarks.town(w): # the tower is a walled fortress: its gate stays the only way in
			h.ok(dirs.size() >= 3, "%s: ways in on %d of 8 sides" % [n, dirs.size()])
		# terraces: higher neighbour → one-way ledge; dropping off a higher floor is never blocked by a circle
		var ups := 0
		var drops := 0
		var walled := 0
		for p in spots:
			var f: float = Landmarks.walk_floor(L, p.x, p.y)
			for d in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
				var q: Vector2 = p + d
				var g: float = Landmarks.walk_floor(L, q.x, q.y)
				if g < -1e8:
					continue
				if g > f + 1.0 and ups < 50:
					ups += 1
					if not w.cols.ledge_blocked(q.x, q.y, f):
						walled -= 1000
					if w.cols.ledge_blocked(q.x, q.y, g):
						walled -= 1000
				elif f > g + 1.0:
					drops += 1
					if w.cols.blocked(q.x, q.y, 0.38) and not w.cols.blocked(p.x, p.y, 0.38):
						walled += 1
		h.ok(ups > 0 and walled >= 0, "%s: %d terrace faces stop you going up, not once standing on top" % [n, ups])
		h.ok(drops == 0 or walled * 4 <= drops, "%s: drop-offs free of circles (%d walled of %d)" % [n, walled, drops])
	h.finished = true
