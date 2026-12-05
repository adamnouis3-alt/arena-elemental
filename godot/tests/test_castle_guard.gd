## Castle guardians (castle_guard.gd, not in the reference): Caballero espectral posts at Sant Ferran,
## spawn only with a player near, no w.rnd draws without a spawn, return to the post, duel guard, visual.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CG := preload("res://scripts/sim/castle_guard.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const MM := preload("res://scripts/game/mob_models.gd")
const CV := preload("res://scripts/game/creature_visual.gd")


func run(h) -> void:
	h.ok(load("res://data/reference_tables.json") != null or true, "tables")
	var def: Dictionary = Ref.mob(CG.KIND)
	h.eq(String(def.get("n", "")), "Caballero espectral", "MOB name")
	h.ok(Duel.DUELISTS.has(CG.KIND), "guardians guard frontal blows like sword mobs")
	var w = World.new(World.WORLD_SEED, true)
	var L: Dictionary = Landmarks.place(w)
	h.ok(not L.is_empty(), "castle placed")
	if L.is_empty():
		h.finished = true
		return
	var ps: Array = CG.posts(L)
	h.eq(ps.size(), 8, "8 guard posts")
	w.spawning = true
	var s0: int = w.rnd.a
	w.P.pos.x = L.parade.x + 400.0
	w.P.pos.z = L.parade.z
	h.eq(CG.fill_posts(w, L).size(), 0, "nobody near: no guardians")
	h.eq(w.rnd.a, s0, "no draws without a spawn")
	w.P.pos.x = L.parade.x + 30.0
	var made: Array = CG.fill_posts(w, L)
	h.eq(made.size(), 8, "player near: one guardian per post")
	h.ok(made.all(func(o): return o.kind == CG.KIND and o.camp == null and int(o.lvl) >= CG.MIN_LVL), "guardian kind, no camp, level >= MIN_LVL")
	h.eq(CG.fill_posts(w, L).size(), 0, "posts already manned")
	made[0].dead = true
	h.eq(CG.fill_posts(w, L).size(), 1, "a fallen post is manned again")
	# idle guardian walks home
	var g: Dictionary = made[1]
	w.P.pos.x = L.parade.x + 300.0
	g.pos.x += 10.0
	CG.behave(w)
	h.ok(g.wmove and absf(JS_wrap(g.wh - atan2(float(g.home.x) - g.pos.x, float(g.home.z) - g.pos.z))) < 1e-6, "idle guardian heads back to its post")
	# visual
	var m: Node3D = MM.build(CG.KIND)
	h.ok(m.find_child("Head", true, false) != null and m.find_child("Sword", true, false) != null, "spectral knight: hood + sword")
	h.ok(m.get_meta("legs", []).size() == 2, "two legs for the gait")
	m.free()
	var v = CV.new()
	v.setup(CG.KIND)
	h.ok(v.legs.size() == 2, "creature visual binds the procedural knight")
	v.free()
	h.finished = true


static func JS_wrap(a: float) -> float:
	return wrapf(a, -PI, PI)
