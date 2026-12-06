## Planos y constructores (builders.gd): free blueprint placement with building.gd's rules, house templates,
## cost / time estimate, pay → builders, builders completing a plan in order (real pieces with collision
## replace the blueprints), materials charged, a creature pausing the work, save/load mid-construction,
## co-op messages (client requests, host snapshots) and the blueprint scene layer.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const B := preload("res://scripts/sim/building.gd")
const BL := preload("res://scripts/sim/builders.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


class FakeNet:
	var r := "host"
	var id := "host"
	var out: Array = []
	func role() -> String:
		return r
	func my_id() -> String:
		return id
	func send(m: Dictionary) -> void:
		out.append(m)
	func bcast(m: Dictionary, _e: String = "") -> void:
		out.append(m)
	func plist_remotes() -> Array:
		return []


func hit_at(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.ground(x, z), z)


func sel(w, id: String) -> void:
	B.select_piece(w, B.ptypes().find(id))


func fresh(x: float = 70.0, z: float = 0.0):
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)
	w.P.yaw = 0.0
	for k in ["madera", "piedra", "hierro", "moneda"]:
		w.P.inv[k] = 0
	B.toggle_build(w)
	return w


## Runs mobs + builders for `secs` (or until done()); returns the elapsed sim time.
func run_sim(w, secs: float, done: Callable = func(): return false, with_mobs := true) -> float:
	var dt := 0.05
	var t := 0.0
	while t < secs:
		w.T += dt
		if with_mobs:
			Mobs.update_mobs(w, dt, w.T)
		BL.tick(w, dt)
		t += dt
		if done.call():
			break
	return t


func run(h) -> void:
	# ---------------- planning ----------------
	var w = fresh()
	var P = w.P
	BL.toggle_plan(w)
	h.ok(BL.plan_on(w), "P turns plan mode on")
	sel(w, "suelo")
	var made: Array = BL.place_plan(w, hit_at(66, 0))
	h.eq(made.size(), 1, "one blueprint planned")
	h.eq(B.pieces(w).size(), 0, "no real piece")
	h.eq(int(P.inv.madera), 0, "blueprint costs nothing (no materials)")
	h.eq(w.last_msg(), "Pieza añadida al plano", "plan message")
	h.eq(BL.place_plan(w, hit_at(66.2, 0.1)).size(), 0, "same spot again refused")
	h.eq(w.last_msg(), "Ya hay una pieza ahí", "dup message")
	h.eq(BL.place_plan(w, hit_at(95, 0)).size(), 0, "too far (>16 m) refused")
	h.eq(w.last_msg(), "No puedes planear ahí", "too far message")
	var fy: float = float(made[0].y)
	sel(w, "pared")
	var pt = BL.plan_target(w, hit_at(66, 1.0))
	h.near(float(pt.y), fy + 0.25, 1e-6, "a planned wall stands on the planned floor")
	h.eq(int(pt.r), 0, "wall side from the aim point")
	var ah = BL.aim(w, Vector3(66, fy + 3, -0.5), Vector3(0, -1, 0))
	h.ok(ah != null and absf(ah.y - (fy + 0.25)) < 0.12, "plan aim stops on the blueprint floor")
	var hit_x := Vector3(66, fy + 0.1, 0)
	h.eq(BL.remove_plan(w, hit_x), made[0].id, "X removes the blueprint")
	h.eq(BL.bps(w).size(), 0, "blueprint gone")
	h.eq(BL.remove_plan(w, hit_x), "", "nothing left to remove")

	# ---------------- templates ----------------
	var T: Array = BL.templates()
	h.eq(T.map(func(t): return t.n), ["Cabaña", "Casa de piedra", "Torre de vigía", "Muralla con puerta"], "template names")
	for ti in T.size():
		for rot in 4:
			var wt = fresh()
			var ex: Array = BL.expand(wt, ti, hit_at(64, 3), rot)
			h.eq(ex.size(), T[ti].p.size(), "%s rot %d: every piece expanded" % [T[ti].n, rot])
			h.ok(ex.all(func(e): return e.ok and B.ptypes().has(e.type)), "%s rot %d: all pieces valid" % [T[ti].n, rot])
			for i in ex.size():
				B.add_piece(wt, {"id": "t%d" % i, "type": ex[i].type, "x": ex[i].x, "y": ex[i].y, "z": ex[i].z, "r": ex[i].r})
			h.eq(B.pieces(wt).size(), ex.size(), "%s rot %d: no piece rejected by add_piece" % [T[ti].n, rot])
			h.eq(BL.expand(wt, ti, hit_at(64, 3), rot).filter(func(e): return e.ok).size(), 0, "%s rot %d: stamping again over it is refused" % [T[ti].n, rot])
	var wt2 = fresh()
	var far: Array = BL.expand(wt2, 0, hit_at(110, 0), 0)
	h.ok(far.all(func(e): return not e.ok), "template far from the player refused")
	var plaza: Array = BL.expand(wt2, 0, hit_at(3, 3), 0)
	h.ok(plaza.any(func(e): return not e.ok), "template in the plaza refused")
	# cabaña: 8 floors + 7 wooden walls; walls of a floored template sit on its floor
	var cab: Array = BL.expand(wt2, 0, hit_at(64, 3), 0)
	h.eq(BL.need_of(cab), {"madera": 60}, "cabaña costs 60 madera")
	var f0: float = cab.filter(func(e): return e.type == "suelo")[0].y
	h.ok(cab.filter(func(e): return e.type == "pared").all(func(e): return absf(e.y - (f0 + 0.25)) < 1e-6), "cabaña walls on its floor")
	h.ok(cab.filter(func(e): return e.type == "suelo" and e.y > f0 + 1).all(func(e): return absf(e.y - (f0 + 3.25)) < 1e-6), "cabaña roof on top of the walls")
	# stamp a template through the click
	var w2 = fresh()
	BL.next_template(w2)
	h.ok(BL.plan_on(w2), "N turns the plan on")
	h.eq(int(B.bm(w2).tpl), 1, "N: first template (Cabaña)")
	h.eq(w2.last_msg(), "Plano: Cabaña", "template message")
	var stamped: Array = BL.place_plan(w2, hit_at(64, 3))
	h.eq(stamped.size(), 15, "cabaña: 15 blueprints at once")
	h.eq(w2.last_msg(), "Plano: Cabaña (15 piezas)", "stamp message")
	h.eq(int(w2.P.inv.madera), 0, "stamping costs nothing")
	BL.update_target(w2, hit_at(64, 3))
	h.eq((B.bm(w2).pt as Array).size(), 15, "preview lists the template pieces")
	h.ok(w2.bm.t == null, "the single-piece ghost is hidden in plan mode")

	# ---------------- costs ----------------
	var work := BL.work_of(stamped)
	h.eq(work, 8 * 6.0 + 7 * 8.0, "cabaña work (s of one builder)")
	var prev_t := 1e9
	var prev_w := 0
	for n in range(1, 7):
		var et := BL.est_time(work, n)
		h.ok(et < prev_t, "%d builders faster than %d" % [n, n - 1])
		h.ok(BL.wage(work, n) > prev_w, "%d builders cost more than %d" % [n, n - 1])
		prev_t = et
		prev_w = BL.wage(work, n)
	h.near(BL.est_time(work, 1), work, 1e-9, "1 builder: time = work")
	var pw := 0
	for c in range(0, 400, 5):
		var n := BL.workers_for_pay(work, c)
		h.ok(n >= pw, "more pay never fewer builders (%d coins)" % c)
		pw = n
	h.eq(BL.workers_for_pay(work, BL.wage(work, 4)), 4, "paying wage(4) buys 4 builders")
	h.eq(BL.workers_for_pay(work, 0), 0, "no pay, no builders")
	h.eq(BL.supply_cost({"madera": 60}), 150, "crew-supplied materials: 60 madera × 2 × 1.25")
	h.ok(BL.hud_text(w2).contains("Tiempo estimado"), "HUD: plan summary with estimated time")

	# ---------------- hiring ----------------
	BL.toggle_hire(w2)
	h.ok(BL.hire_open(w2), "K opens the hiring dialog")
	var ht := BL.hud_text(w2)
	h.ok(ht.contains("Contratar constructores") and ht.contains("Pago"), "dialog text")
	h.ok(BL.key(w2, KEY_3, null) and int(B.bm(w2).hn) == 3, "3 picks three builders")
	h.ok(BL.hire(w2, 3, false) == null, "no coins: refused")
	h.ok(w2.last_msg().begins_with("No tienes suficientes monedas"), "no coins message")
	w2.P.inv.moneda = 500
	h.ok(BL.hire(w2, 3, false) == null, "no materials: refused")
	h.ok(w2.last_msg().begins_with("Te faltan materiales"), "materials message")
	w2.P.inv.madera = 70
	var j = BL.hire(w2, 3, false)
	h.ok(j != null and int(j.n) == 3, "hired 3 builders")
	h.eq(int(w2.P.inv.moneda), 500 - BL.wage(work, 3), "wage paid in coins")
	h.eq(int(w2.P.inv.madera), 10, "materials paid up front")
	h.ok(not BL.hire_open(w2), "dialog closes")
	h.ok(BL.free_plan(w2).is_empty(), "plan contracted (no longer free)")
	h.eq(j.ids.size(), 15, "job covers the plan")
	var types: Array = j.ids.map(func(id): return BL.bps(w2)[id].type)
	h.eq(types.slice(0, 4), ["suelo", "suelo", "suelo", "suelo"], "floors first")
	h.eq(types.slice(4, 11), ["pared", "pared", "pared", "pared", "pared", "pared", "pared"], "then walls")
	h.eq(types.slice(11), ["suelo", "suelo", "suelo", "suelo"], "roof last")

	# ---------------- building ----------------
	var order: Array = []
	var boxes0: int = w2.cols.boxes.size()
	var surfs0: int = w2.cols.surfs.size()
	run_sim(w2, 1.0)
	var cw: Array = BL.crew(w2, j)
	h.eq(cw.size(), 3, "three builder NPCs spawned")
	h.ok(cw.all(func(o): return o.folk and BL.builder_kinds().has(o.kind)), "peaceful humanoid builders")
	h.ok(cw.all(func(o): return Vector2(o.pos.x - j.x, o.pos.z - j.z).length() > 15), "they arrive from afar")
	var hp0: float = cw[0].hp
	load("res://scripts/sim/combat.gd").hurt(w2, cw[0], 50.0)
	h.eq(float(cw[0].hp), hp0, "players cannot hurt builders")
	var known := {}
	var swung := [false] # lambdas capture locals by value
	var el := run_sim(w2, 200.0, func():
		for id in B.pieces(w2):
			if not known.has(id):
				known[id] = true
				order.append(B.pieces(w2)[id].type)
		for o in BL.crew(w2, j):
			if float(o.get("sw", 0.0)) > 0.5:
				swung[0] = true
		return j.st == "leave")
	h.eq(j.st, "leave", "plan finished (%.1f s)" % el)
	h.ok(el < BL.est_time(work, 3) + 40, "within estimate + walking (%.1f s vs %.1f)" % [el, BL.est_time(work, 3)])
	h.ok(el > BL.est_time(work, 3) * 0.9, "not faster than the estimate")
	h.ok(swung[0], "builders swing their hammers")
	h.eq(order, types, "real pieces appear in the planned order")
	h.eq(B.pieces(w2).size(), 15, "15 real pieces")
	h.eq(BL.bps(w2).size(), 0, "blueprints replaced")
	h.eq(w2.cols.boxes.size() - boxes0, 7, "wall collision boxes added")
	h.eq(w2.cols.surfs.size() - surfs0, 8, "floor surfaces added")
	h.ok(w2.msgs.has("¡Construcción terminada!"), "¡Construcción terminada!")
	h.eq(int(w2.P.inv.madera), 10, "nothing else charged")
	run_sim(w2, BL.LEAVE_T + 1.0)
	h.eq(BL.jobs(w2).size(), 0, "job closed")
	h.eq(w2.ents.filter(func(o): return o.has("bld")).size(), 0, "builders left")

	# ---------------- speed: more builders finish sooner ----------------
	var times: Array = []
	for n in [1, 2, 4, 6]:
		var ws = fresh()
		BL.toggle_plan(ws)
		ws.P.adm.free = true
		B.bm(ws).tpl = 3 # Torre de vigía
		BL.place_plan(ws, hit_at(64, 3))
		var js = BL.hire(ws, n, true)
		ws.P.pos = Vector3(300, 0, 300) # nobody near: the work goes on without NPCs
		times.append(run_sim(ws, 400.0, func(): return js.st == "leave", false))
	h.ok(times[0] > times[1] and times[1] > times[2] and times[2] > times[3], "more builders build faster %s" % [times])
	h.near(times[0], BL.work_of([{"type": "suelo"}, {"type": "suelo"}, {"type": "muro"}, {"type": "muro"}, {"type": "muro"},
		{"type": "rampa"}, {"type": "suelo"}, {"type": "pared"}, {"type": "pared"}, {"type": "pared"}]), 0.6, "1 builder: time = work")

	# ---------------- crew supplies the materials ----------------
	var wm = fresh()
	BL.toggle_plan(wm)
	B.bm(wm).tpl = 4 # muralla
	h.eq(BL.place_plan(wm, hit_at(64, 3)).size(), 9, "muralla: 9 blueprints")
	var mwork := BL.work_of(BL.free_plan(wm))
	var mcost := BL.wage(mwork, 2) + BL.supply_cost({"piedra": 45})
	wm.P.inv.moneda = mcost
	var jm = BL.hire(wm, 2, true)
	h.ok(jm != null, "crew-supplied hire with just enough coins")
	h.eq(int(wm.P.inv.moneda), 0, "coins: wage + materials")
	h.eq(int(wm.P.inv.piedra), 0, "no stone needed")

	# ---------------- interruption ----------------
	var wi = fresh()
	BL.toggle_plan(wi)
	wi.P.adm.free = true
	B.bm(wi).tpl = 1
	BL.place_plan(wi, hit_at(64, 3))
	var ji = BL.hire(wi, 2, true)
	run_sim(wi, 60.0, func(): return ji.st == "work" and float(ji.prog) > 0.3)
	h.eq(ji.st, "work", "working before the wolf")
	var wolf: Dictionary = Mobs.mk_mob(wi, "lobo", float(ji.x) + 2, float(ji.z) + 2, null, {"lvl": 5, "rar": 0})
	wolf.pos = Vector3(float(ji.x) + 2, Terrain.ground(float(ji.x) + 2, float(ji.z) + 2), float(ji.z) + 2)
	BL.tick(wi, 0.05)
	h.eq(ji.st, "flee", "a wolf near the site: builders flee")
	h.ok(wi.last_msg().begins_with("¡Los constructores huyen!"), "flee message")
	var pr: float = ji.prog
	var built: int = ji.built
	var c0: Dictionary = BL.crew(wi, ji)[0]
	var d0 := Vector2(c0.pos.x - wolf.pos.x, c0.pos.z - wolf.pos.z).length()
	var hurt := false
	for k in 60:
		wi.T += 0.05
		wolf.pos = c0.pos + Vector3(0.5, 0, 0) # keeps on its heels
		BL.tick(wi, 0.05)
		Mobs.update_mobs(wi, 0.05, wi.T)
		if float(c0.hp) < float(c0.max):
			hurt = true
	h.ok(hurt, "the wolf hurts a builder")
	h.ok(float(c0.hp) >= 1.0, "never below 1 hp")
	h.eq(float(ji.prog), pr, "no progress while fleeing")
	h.eq(int(ji.built), built, "nothing built while fleeing")
	h.ok(d0 > 0, "builder positions valid")
	Mobs.remove_ent(wi, wolf)
	run_sim(wi, BL.CALM_T + 0.5, func(): return ji.st == "work")
	h.eq(ji.st, "work", "calm again: back to work")
	h.ok(wi.msgs.has("Los constructores vuelven al trabajo"), "resume message")
	run_sim(wi, 120.0, func(): return float(ji.prog) > pr + 0.05 or int(ji.built) > built)
	h.ok(float(ji.prog) > pr or int(ji.built) > built, "work resumed")

	# ---------------- save / load mid-construction ----------------
	var path := "user://test_builders_save.json"
	var bp_left: int = BL.bps(wi).size()
	h.ok(SaveGame.save(wi, path), "saved")
	var wl = fresh()
	h.ok(SaveGame.load_game(wl, path), "loaded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	h.eq(BL.bps(wl).size(), bp_left, "blueprints restored")
	h.eq(BL.jobs(wl).size(), 1, "contract restored")
	var jl: Dictionary = BL.jobs(wl)[0]
	h.eq(int(jl.built), int(ji.built), "progress restored")
	h.eq(jl.ids, ji.ids, "order restored")
	h.ok(jl.ids.all(func(id): return BL.bps(wl).has(id)), "ids still point at blueprints")
	var pieces_before: int = B.pieces(wl).size()
	h.eq(pieces_before, B.pieces(wi).size(), "real pieces restored")
	wl.P.pos = Vector3(300, 0, 300)
	run_sim(wl, 300.0, func(): return jl.st == "leave", false)
	h.eq(jl.st, "leave", "loaded contract finishes")
	h.eq(B.pieces(wl).size(), 15, "all pieces built after load")
	var nid := BL.new_id(wl)
	h.ok(not BL.bps(wl).has(nid) and not B.pieces(wl).has(nid), "id counter restored (no clash)")

	# ---------------- co-op ----------------
	var wh = fresh()
	var wc = fresh()
	var nh := FakeNet.new()
	var nc := FakeNet.new()
	nc.r = "client"
	nc.id = "p1"
	wh.set_meta("coop", nh)
	wc.set_meta("coop", nc)
	BL.toggle_plan(wc)
	B.bm(wc).tpl = 3
	var cm: Array = BL.place_plan(wc, hit_at(64, 3))
	h.eq(cm.size(), 10, "client plans a tower")
	h.ok(String(cm[0].id).begins_with("bp1_"), "client blueprint ids carry its net id")
	var q: Dictionary = nc.out.pop_back()
	h.eq([q.t, q.op, q.p.size()], ["bldq", "add", 10], "client sends bldq add")
	BL.on_msg(wh, q, "p1", nh)
	h.eq(BL.bps(wh).size(), 10, "host has the client's blueprints")
	wc.P.inv.moneda = 1000
	wc.P.inv.madera = 50
	wc.P.inv.piedra = 50
	var pend = BL.hire(wc, 2, false)
	h.ok(pend != null and pend.get("pending", false), "client hire is a request")
	h.eq(int(wc.P.inv.moneda), 1000 - BL.wage(BL.work_of(cm), 2), "client pays its own coins")
	q = nc.out.pop_back()
	h.eq([q.t, q.op, int(q.n)], ["bldq", "hire", 2], "client sends bldq hire")
	BL.on_msg(wh, q, "p1", nh)
	h.eq(BL.jobs(wh).size(), 1, "host made the contract")
	h.ok(BL.net_tick(wh, nh, 1000.0), "host broadcasts on change")
	var snap: Dictionary = nh.out.pop_back()
	h.eq(snap.t, "bld", "snapshot message")
	h.ok(not BL.net_tick(wh, nh, 1100.0), "no rebroadcast within 250 ms")
	BL.on_msg(wc, snap, "host", nc)
	h.eq(BL.jobs(wc).size(), 1, "client mirrors the contract")
	h.ok(BL.bps(wc).values().all(func(b): return b.job == BL.jobs(wh)[0].id), "client blueprints marked contracted")
	BL.on_msg(wc, {"t": "bldq", "op": "del", "id": cm[0].id}, "x", nc)
	h.eq(BL.bps(wc).size(), 10, "clients ignore requests")
	var jh: Dictionary = BL.jobs(wh)[0]
	wh.P.pos = Vector3(300, 0, 300)
	run_sim(wh, 300.0, func(): return jh.st == "leave", false)
	h.eq(B.pieces(wh).size(), 10, "host built the tower")
	BL.net_tick(wh, nh, 5000.0)
	BL.on_msg(wc, nh.out.pop_back(), "host", nc)
	h.eq(BL.bps(wc).size(), 0, "client blueprints gone")
	h.ok(wc.msgs.has("¡Construcción terminada!"), "client told: ¡Construcción terminada!")
	BL.tick(wc, 0.1)
	h.eq(wc.ents.size(), 0, "clients never spawn builders")
	BL.on_msg(wh, {"t": "bldq", "op": "add", "p": [cm[1]]}, "p1", nh)
	h.eq(BL.bps(wh).size(), 0, "a blueprint over a built piece is refused")
	var nb: Dictionary = cm[1].duplicate()
	nb.x = float(nb.x) + 15
	nb.id = "bp1_99"
	BL.on_msg(wh, {"t": "bldq", "op": "add", "p": [nb]}, "p1", nh)
	h.eq(BL.bps(wh).size(), 1, "host adds a client blueprint")
	BL.on_msg(wh, {"t": "bldq", "op": "add", "p": [nb]}, "p1", nh)
	h.eq(BL.bps(wh).size(), 1, "duplicate add ignored")
	BL.on_msg(wh, {"t": "bldq", "op": "del", "id": nb.id}, "p1", nh)
	h.eq(BL.bps(wh).size(), 0, "host applies bldq del")
	h.ok(FileAccess.get_file_as_string("res://scripts/net/coop.gd").contains("builders.gd"), "coop.gd routes bld/bldq")

	# ---------------- scene layer ----------------
	var wv = fresh()
	BL.toggle_plan(wv)
	B.bm(wv).tpl = 1
	BL.place_plan(wv, hit_at(64, 3))
	wv.P.adm.free = true
	var jv = BL.hire(wv, 1, true)
	jv.prog = 0.5
	BL.update_target(wv, hit_at(70, 9))
	var vis = load("res://scripts/game/blueprint_visual.gd").new()
	vis.sync(wv)
	h.eq(vis.bp_nodes.size(), 15, "one node per blueprint")
	h.eq(vis.carts.size(), 1, "a cart at the site")
	h.near(vis.bp_nodes[jv.ids[0]].pivot.scale.y, 0.15 + 0.85 * 0.5, 1e-6, "piece under construction rises with progress")
	h.ok(vis.prev_nodes.size() > 0, "plan preview drawn")
	vis.free()
	h.finished = true
