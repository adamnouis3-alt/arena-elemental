## Tower guardians (tower_guard.gd, not in the reference): Caballero espectral posts at the Torre Oscura (two at
## the outer stair, six in the courtyard; the keep is solid, no hall), spawned on their floors only with a player
## near, no w.rnd draws without a spawn, walk back to the post, duel guard, visual.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const TG := preload("res://scripts/sim/tower_guard.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const MM := preload("res://scripts/game/mob_models.gd")
const CV := preload("res://scripts/game/creature_visual.gd")
const JS := preload("res://scripts/core/jsmath.gd")


func run(h) -> void:
	var def: Dictionary = Ref.mob(TG.KIND)
	h.eq(String(def.get("n", "")), "Caballero espectral", "MOB name")
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	var L: Dictionary = Landmarks.tower(w)
	h.ok(not L.is_empty() and L.has("keep") and not L.has("interior"), "tower placed, exterior-only")
	if L.is_empty():
		h.finished = true
		return
	var ps: Array = TG.posts(L)
	h.eq(ps.size(), 8, "8 guard posts")
	var court_y := Landmarks.world_y(L, Landmarks.COURT_Y)
	var in_court := 0
	for p in ps:
		var f := Landmarks.walk_floor(L, p.x, p.z)
		if f > -1e8 and absf(f - court_y) < 0.3 and absf(p.y - f) < 1e-6:
			in_court += 1
	h.eq(in_court, 6, "6 posts on the courtyard floor")
	h.ok(ps.all(func(p): return not w.cols.blocked(p.x, p.z, 0.6)), "no post against a wall")
	var pr: Vector3 = TG.prison(L)
	h.near(pr.y, Landmarks.walk_floor(L, pr.x, pr.z), 1e-6, "tower prison on the courtyard floor")
	var kc := TG.keep_xz(L)
	w.spawning = true
	var s0: int = w.rnd.a
	w.P.pos = Vector3(kc.x + 400.0, 0, kc.y)
	h.eq(TG.fill_posts(w, L).size(), 0, "nobody near: no guardians")
	h.eq(w.rnd.a, s0, "no draws without a spawn")
	w.P.pos = Vector3(kc.x + 30.0, 0, kc.y)
	var made: Array = TG.fill_posts(w, L)
	h.eq(made.size(), 8, "player near: one guardian per post")
	h.ok(made.all(func(o): return o.kind == TG.KIND and o.camp == null and int(o.lvl) >= TG.MIN_LVL), "guardian kind, no camp, level >= MIN_LVL")
	var on_floor := 0
	for i in made.size():
		var o: Dictionary = made[i]
		var p: Vector3 = ps[int(o.guard)]
		if absf(o.pos.y - w.ground_at(p.x, p.z, p.y + 0.5)) < 1e-4 and absf(o.pos.y - p.y) < 1.0:
			on_floor += 1
	h.eq(on_floor, 8, "every guardian stands on its post's floor (courtyard guards on the courtyard, not the terrain)")
	var court_g: Array = made.filter(func(o): return absf(o.pos.y - court_y) < 0.5)
	h.eq(court_g.size(), 6, "6 guardians in the courtyard")
	h.eq(TG.fill_posts(w, L).size(), 0, "posts already manned")
	made[0].dead = true
	h.eq(TG.fill_posts(w, L).size(), 1, "a fallen post is manned again")
	# a courtyard guardian keeps to the courtyard floor while the sim runs (mobs.gd uses w.ground_at)
	var g: Dictionary = court_g[0]
	w.P.pos = Vector3(kc.x + 90.0, 0, kc.y)
	for k in 60:
		Mobs.update_mobs(w, 1.0 / 30.0, k / 30.0)
	h.near(g.pos.y, court_y, 0.3, "courtyard guardian stays on the courtyard floor (y %.2f)" % g.pos.y)
	# idle guardian walks home
	var g2: Dictionary = made[1]
	g2.pos.x += 10.0
	TG.behave(w)
	h.ok(g2.wmove and absf(wrapf(g2.wh - atan2(float(g2.home.x) - g2.pos.x, float(g2.home.z) - g2.pos.z), -PI, PI)) < 1e-6, "idle guardian heads back to its post")
	# visual
	var m: Node3D = MM.build(TG.KIND)
	h.ok(m.find_child("Head", true, false) != null and m.find_child("Sword", true, false) != null, "spectral knight: hood + sword")
	h.ok(m.get_meta("legs", []).size() == 2, "two legs for the gait")
	m.free()
	var v = CV.new()
	v.setup(TG.KIND)
	h.ok(v.has_meta("wraith_glb"), "the guardian wears the dark spectral model (shadow_rig.gd)")
	v.free()
	var SR = load("res://scripts/game/shadow_rig.gd")
	SR.off = true
	v = CV.new()
	v.setup(TG.KIND)
	h.ok(v.legs.size() == 2, "without the model, the procedural knight")
	v.free()
	SR.off = false
	h.finished = true
