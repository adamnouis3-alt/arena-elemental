## World generation parity: data/world_fixture.json comes from tools/extract_world.mjs, which executes the
## reference's own top-level generation code (with THREE/DOM stubbed) and records the seeded layout.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const TOL := 1e-6


func run(h) -> void:
	var fx = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_fixture.json"))
	var t0 := Time.get_ticks_msec()
	var w = World.new(World.WORLD_SEED, true)
	print("  worldgen took %d ms" % (Time.get_ticks_msec() - t0))
	h.eq(w.ruins.size(), fx.ruins.size(), "ruins count")
	for i in mini(w.ruins.size(), fx.ruins.size()):
		h.near(w.ruins[i].x, fx.ruins[i].x, TOL, "ruin %d x" % i)
		h.near(w.ruins[i].z, fx.ruins[i].z, TOL, "ruin %d z" % i)
	h.eq(w.golem_spots.size(), fx.golemSpots.size(), "golem spots")
	h.eq(w.trees.size(), fx.trees.size(), "trees count")
	var bad := 0
	for i in mini(w.trees.size(), fx.trees.size()):
		var a: Dictionary = w.trees[i]
		var b: Dictionary = fx.trees[i]
		if absf(a.x - b.x) > TOL or absf(a.z - b.z) > TOL or absf(a.s - b.s) > TOL or a.k != int(b.k):
			bad += 1
	h.eq(bad, 0, "trees x/z/s/k mismatches")
	h.eq(w.cacti.size(), fx.cacti.size(), "cacti count")
	h.eq(w.rocks.size(), fx.rocks.size(), "rocks count")
	bad = 0
	for i in mini(w.rocks.size(), fx.rocks.size()):
		var a: Dictionary = w.rocks[i]
		var b: Dictionary = fx.rocks[i]
		if absf(a.x - b.x) > TOL or absf(a.z - b.z) > TOL or absf(a.s - b.s) > TOL or a.ore != b.ore:
			bad += 1
	h.eq(bad, 0, "rocks x/z/s/ore mismatches")
	h.eq(w.bushes.size(), fx.bushes.size(), "bushes count")
	bad = 0
	for i in mini(w.bushes.size(), fx.bushes.size()):
		if absf(w.bushes[i].x - fx.bushes[i].x) > TOL or absf(w.bushes[i].z - fx.bushes[i].z) > TOL:
			bad += 1
	h.eq(bad, 0, "bush mismatches")
	var golems: Array = w.ents.filter(func(o): return o.kind == "golem")
	h.eq(golems.size(), fx.golems.size(), "golems")
	for i in mini(golems.size(), fx.golems.size()):
		h.eq(golems[i].col, fx.golems[i].col, "golem %d element colour" % i)
		h.near(golems[i].rot_y, fx.golems[i].rot, TOL, "golem %d rotation" % i)
		h.near(golems[i].wob, fx.golems[i].wob, TOL, "golem %d wob" % i)
	h.eq(w.lairs.size(), fx.lairs.size(), "lairs")
	for i in mini(w.lairs.size(), fx.lairs.size()):
		h.eq(w.lairs[i].k, fx.lairs[i].k, "lair %d kind" % i)
		h.near(w.lairs[i].x, fx.lairs[i].x, TOL, "lair %d x" % i)
		h.near(w.lairs[i].z, fx.lairs[i].z, TOL, "lair %d z" % i)
	for k in ["x", "z", "fx", "fz", "ax", "az"]:
		h.near(w.village[k], fx.village[k], TOL, "village " + k)
	h.eq(w.chests.size(), fx.chests.size(), "chests")
	for i in mini(w.chests.size(), fx.chests.size()):
		h.near(w.chests[i].x, fx.chests[i].x, TOL, "chest %d x" % i)
		h.near(w.chests[i].z, fx.chests[i].z, TOL, "chest %d z" % i)
	h.eq(w.camps.size(), fx.camps.size(), "camps")
	for i in mini(w.camps.size(), fx.camps.size()):
		h.near(w.camps[i].x, fx.camps[i].x, TOL, "camp %d x" % i)
		h.near(w.camps[i].z, fx.camps[i].z, TOL, "camp %d z" % i)
		h.eq(float(w.camps[i].R), float(fx.camps[i].R), "camp %d R" % i)
	var ncols := 0
	for k in w.cols.grid:
		ncols += w.cols.grid[k].size()
	h.eq(ncols, int(fx.cols), "collision circles")
	h.eq(w.ents.size(), fx.ents.size(), "entities after generation (golems + bosses)")
	# RNG state after the whole top-level script: next draws must match
	for i in fx.next.size():
		h.eq(int(w.r() * 4294967296.0), int(fx.next[i]), "rnd draw #%d after generation" % i)
	h.finished = true
