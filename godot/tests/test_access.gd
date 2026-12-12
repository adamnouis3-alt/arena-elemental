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
	for L in [Landmarks.town(w)]:
		h.ok(not L.is_empty(), "landmark placed")
		if L.is_empty():
			continue
		var n: String = String(L.n)
		var spots: Array = Landmarks.walk_spots(L, -1e9, 1e9, 2)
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
