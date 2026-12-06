## Townsfolk of the Salón de la Colina (town_folk.gd, not in the reference): humans (the *_colina kinds, oath_skins.gd) spawned on
## the town's streets only with a player near, peaceful (no target, no damage to the player, not hurt), and
## they stay in town while the sim runs.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const TF := preload("res://scripts/sim/town_folk.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")


func run(h) -> void:
	for k in TF.KINDS:
		h.ok(not Ref.mob(k).is_empty(), "%s is a MOB kind" % k)
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	var L: Dictionary = Landmarks.town(w)
	h.ok(not L.is_empty(), "town placed")
	if L.is_empty():
		h.finished = true
		return
	var sp: Array = TF.spots(L)
	h.ok(sp.size() >= TF.COUNT, "street spots (%d)" % sp.size())
	h.ok(sp.all(func(p): return Landmarks.walk_floor(L, p.x, p.y) > -1e8), "every spot is on the baked floor")
	w.spawning = true
	var s0: int = w.rnd.a
	w.P.pos = Vector3(float(L.x) + 300.0, 0, L.z)
	h.eq(TF.fill(w, L).size(), 0, "nobody near: no townsfolk")
	h.eq(w.rnd.a, s0, "no draws without a spawn")
	var hall: Vector2 = L.hall
	w.P.pos = Vector3(hall.x, Landmarks.walk_floor(L, hall.x, hall.y), hall.y)
	var made: Array = TF.fill(w, L)
	h.eq(made.size(), TF.COUNT, "player near: %d townsfolk" % TF.COUNT)
	h.ok(made.all(func(o): return TF.KINDS.has(o.kind) and o.folk and o.camp == null), "townsfolk kinds, folk, no camp")
	var on_floor := 0
	for o in made:
		if absf(o.pos.y - Landmarks.walk_floor(L, o.pos.x, o.pos.z)) < 0.5:
			on_floor += 1
	h.eq(on_floor, made.size(), "townsfolk stand on the streets, not the terrain under the hill")
	h.eq(TF.fill(w, L).size(), 0, "already populated")
	# peaceful: not hurt
	var o0: Dictionary = made[0]
	var hp0: float = o0.hp
	Combat.hurt(w, o0, 50.0)
	h.eq(float(o0.hp), hp0, "townsfolk are not hurt")
	# run the sim for 40 s with the player standing among them
	var P = w.P
	var php: float = P.hp
	var moved := 0
	var start: Array = made.map(func(o): return Vector2(o.pos.x, o.pos.z))
	var max_out := -1e9
	var fell := 0
	for k in 1200:
		Mobs.update_mobs(w, 1.0 / 30.0, k / 30.0)
		for o in made:
			max_out = maxf(max_out, JS.hypot(o.pos.x - float(L.x), o.pos.z - float(L.z)) - float(L.r))
			if o.pos.y < Landmarks.walk_floor(L, o.pos.x, o.pos.z) - 1.0:
				fell += 1
	for i in made.size():
		if Vector2(made[i].pos.x, made[i].pos.z).distance_to(start[i]) > 2.0:
			moved += 1
	h.ok(made.all(func(o): return not o.gone and not o.dead), "all townsfolk alive")
	h.eq(float(P.hp), php, "the player is never attacked")
	h.ok(moved >= TF.COUNT / 2, "townsfolk walk the streets (%d moved)" % moved)
	h.ok(max_out < 0.0, "townsfolk stay inside the town (%.1f m)" % max_out)
	h.eq(fell, 0, "townsfolk never drop below the street floor")
	h.ok(made.all(func(o): return not bool(o.get("eng", false))), "never engaged")
	h.finished = true
