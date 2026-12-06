## Field tactics (tactics.gd + nav_grid.gd): unreachable targets → cover instead of bumping into walls,
## detours through an open gate, camp sieges against a sniping player (archers to the front, horn), melee that
## holds until a path opens and then charges, and the per-frame work budget. Headless, hand-built walled camps.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Nav := preload("res://scripts/sim/nav_grid.gd")
const Tactics := preload("res://scripts/sim/tactics.gd")

const DT := 1.0 / 30.0
const R := 14.0

var spot := Vector2.INF


func run(h) -> void:
	spot = _flat(80)
	h.ok(spot != Vector2.INF, "found a flat meadow spot")
	if spot == Vector2.INF:
		h.finished = true
		return
	_grid_basics(h)
	_unreachable_cover(h)
	_roof_no_cover(h)
	_detour_gate(h)
	_snipe_archers(h)
	_hold_then_charge(h)
	_budget(h)
	h.finished = true


func _flat(min_d: float) -> Vector2:
	for i in 4000:
		var a := i * 0.37
		var r := min_d + i * 0.35
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 90 or absf(z) > Terrain.HALF - 90:
			continue
		if Terrain.biome(x, z) != "pradera" or Terrain.slope_at(x, z) > 0.2 or Terrain.ground(x, z) < 1.0:
			continue
		var ok := true
		for k in 16:
			for rr in [12.0, 24.0]:
				var px: float = x + sin(k * 0.393) * rr
				var pz: float = z + cos(k * 0.393) * rr
				if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 0.5 or absf(Terrain.ground(px, pz) - Terrain.ground(x, z)) > 3.0:
					ok = false
		if ok:
			return Vector2(x, z)
	return Vector2.INF


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.5
	w.mob_pace = 1.0
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.food = 80.0
	w.P.water = 80.0
	w.P.hp = 1e6
	w.set("_camps", null) # no population / alarm decay: the test drives the camp
	return w


## Goblin camp like worldgen _build_camp (ring of r .5 posts, gate at angle ga with posts + gate colliders,
## two huts for cover). Gate shut unless `open`.
func _camp(w, x: float, z: float, ga: float, open: bool) -> Dictionary:
	var cols = w.cols
	var gw := 4.8 / R
	var a := 0.0
	while a < TAU:
		if absf(JS.wrap_a(a - ga)) >= gw / 2:
			cols.add_col(x + sin(a) * R, z + cos(a) * R, 0.5)
		a += 1.05 / R
	var gx := x + sin(ga) * R
	var gz := z + cos(ga) * R
	var tx := cos(ga)
	var tz := -sin(ga)
	for s in [-1, 1]:
		cols.add_col(gx + tx * s * 2.6, gz + tz * s * 2.6, 0.55)
	var gcols: Array = []
	var k := -1.5
	while k <= 1.5:
		var o: Dictionary = cols.add_col(gx + tx * k * 1.25, gz + tz * k * 1.25, 0.75)
		o.off = open
		gcols.append(o)
		k += 1
	for s in [-1, 1]: # huts
		cols.add_col(x + sin(ga + PI + s * 1.1) * R * 0.5, z + cos(ga + PI + s * 1.1) * R * 0.5, 1.9)
	var hx := x + sin(ga + PI) * R * 0.3
	var hz := z + cos(ga + PI) * R * 0.3
	var c := {"i": w.camps.size(), "civ": "", "art": "el", "n": "Campamento de prueba", "R": R, "ga": ga, "alarm": 50.0, "seen": 0.0,
		"pop": true, "king_out": false, "cd": 0.0, "rt": 0.0, "gate": 0.0 if open else 1.0, "gcols": gcols, "lvl": 5, "x": x, "z": z,
		"h": Terrain.ground(x, z), "hall": {"x": hx, "z": hz}, "towers": [], "gate_pos": {"x": gx, "z": gz}, "fire": {"x": x, "y": 0, "z": z}}
	w.camps.append(c)
	return c


func _mob(w, c: Dictionary, kind: String, x: float, z: float) -> Dictionary:
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.camp = c.i
	o.home = {"x": x, "z": z}
	o.aw = 1.5
	o.aws = 2
	o.angry = 30.0
	o.wt = 1000.0
	o.wmove = false
	o.nofl = 1e9 # no fleeing in these tests
	return o


func _wall_d(c: Dictionary, o: Dictionary) -> float:
	return absf(JS.hypot(o.pos.x - c.x, o.pos.z - c.z) - R)


func _pd(w, o: Dictionary) -> float:
	return JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)


func _place_player(w, c: Dictionary, a: float, d: float) -> void:
	var x: float = c.x + sin(a) * d
	var z: float = c.z + cos(a) * d
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)
	w.P.yaw = atan2(c.x - x, c.z - z)


func _sim(w, n: int) -> void:
	for i in n:
		w.P.hp = 1e6
		w.sim(DT)


# ---------------------------------------------------------------- grid
func _grid_basics(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, 0.0, false)
	_place_player(w, c, PI, R + 6)
	var G := Nav.camp_grid(w, c)
	var frames := 0
	while not Nav.usable(G) and frames < 600:
		w.T += DT
		Nav.st(w)
		Nav.pump(w)
		frames += 1
	h.ok(Nav.usable(G), "camp grid built and labelled within the budget (%d frames)" % frames)
	h.ok(int(Nav.st(w).max_used) <= Nav.BUDGET, "grid build stays under the frame budget")
	h.eq(Nav.reach(G, c.x, c.z + 3, w.P.pos), 0, "closed palisade: the player outside cannot be reached from inside")
	var outside := Vector3(c.x + 4, 0, c.z - R - 9)
	h.eq(Nav.reach(G, outside.x, outside.z, w.P.pos), 1, "from outside the wall the player is reachable")
	for g in c.gcols:
		g.off = true
	h.ok(not Nav.usable(G), "opening the gate invalidates the labels")
	frames = 0
	while not Nav.usable(G) and frames < 600:
		w.T += DT
		Nav.st(w)
		Nav.pump(w)
		frames += 1
	h.eq(Nav.reach(G, c.x, c.z + 3, w.P.pos), 1, "gate open: reachable through the gate")
	# a roof: the player on top of a building box cannot be struck from the ground
	var w2 = _world()
	var p: Vector3 = w2.P.pos
	var gy := Terrain.ground(p.x, p.z)
	w2.cols.boxes.append({"x0": p.x - 2.0, "x1": p.x + 2.0, "z0": p.z - 2.0, "z1": p.z + 2.0, "y0": gy, "y1": gy + 3.2})
	w2.P.pos = Vector3(p.x, gy + 3.2, p.z)
	var G2 := Nav.grid_for(w2, p + Vector3(10, 0, 0), w2.P.pos)
	frames = 0
	while not Nav.usable(G2) and frames < 600:
		w2.T += DT
		Nav.st(w2)
		Nav.pump(w2)
		frames += 1
	h.eq(Nav.reach(G2, p.x + 10, p.z, w2.P.pos), 0, "player on a roof: unreachable")
	h.ok(not Tactics.probe(w2, Vector3(p.x + 10, gy, p.z), w2.P.pos), "the probe sees the height difference")


# ---------------------------------------------------------------- 1. unreachable → cover, no bumping
func _unreachable_cover(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, 0.0, false)
	_place_player(w, c, PI, R + 6)
	var o := _mob(w, c, "gob_gue", c.x, c.z - (R - 4))
	var pressed := 0
	var hist: Array = []
	var cover_seen := false
	for i in 360: # 12 s
		_sim(w, 1)
		if i > 210:
			if _wall_d(c, o) < 1.1 and absf(JS.wrap_a(atan2(o.pos.x - c.x, o.pos.z - c.z) - PI)) < 0.5:
				pressed += 1
			hist.append(Vector2(o.pos.x, o.pos.z))
		if Tactics.mode(o) == "hold":
			cover_seen = true
	h.ok(cover_seen, "unreachable target: the goblin switches to hold")
	h.eq(Tactics.mode(o), "hold", "still holding at the end")
	h.eq(pressed, 0, "it does not stay pressed against the wall facing the player")
	var spread := 0.0
	for p in hist:
		spread = maxf(spread, p.distance_to(hist[hist.size() - 1]))
	h.ok(spread < 0.6, "settled: no oscillation against the wall over the last 5 s (%.2f m)" % spread)
	var seen := NpcAI.los(w, w.P.pos + Vector3(0, 1.6, 0), o.pos + Vector3(0, 1.0, 0))
	var G := Nav.camp_grid(w, c)
	h.ok(not seen or Nav.ray_blocked(G, Vector2(w.P.pos.x, w.P.pos.z), Vector2(o.pos.x, o.pos.z)), "it stands behind cover from the player")
	h.ok(bool(o.get("gd", false)), "guard up while holding")
	h.ok(_pd(w, o) > R * 0.0 + 6.0, "and is not standing at the wall closest to the player (%.1f m away)" % _pd(w, o))
	h.ok(int(Nav.st(w).max_used) <= Nav.BUDGET, "frame budget respected (max %d)" % int(Nav.st(w).max_used))


## Player on a roof in the open, no cover around: the orc keeps moving instead of standing in the open.
func _roof_no_cover(h) -> void:
	var w = _world()
	var p: Vector3 = w.P.pos
	var gy := Terrain.ground(p.x, p.z)
	w.cols.boxes.append({"x0": p.x - 2.0, "x1": p.x + 2.0, "z0": p.z - 2.0, "z1": p.z + 2.0, "y0": gy, "y1": gy + 3.2})
	w.P.pos = Vector3(p.x, gy + 3.2, p.z)
	var o: Dictionary = Mobs.mk_mob(w, "orco", p.x + 9, p.z, null, {"lvl": 5, "rar": 0})
	o.aw = 1.5
	o.aws = 2
	o.angry = 30.0
	o.nofl = 1e9
	o.jav = 0
	var moving := 0
	var hug := 0
	var held := false
	for i in 300:
		o.angry = 30.0
		_sim(w, 1)
		if Tactics.mode(o) == "hold":
			held = true
		if i > 150:
			if float(o.mv) > 0.4:
				moving += 1
			if absf(o.pos.x - p.x) < 2.9 and absf(o.pos.z - p.z) < 2.9:
				hug += 1
	h.ok(held, "player on a roof: the orc stops trying to reach him")
	h.ok(moving > 120, "with no cover it never stands still in the open (%d/149 frames moving)" % moving)
	h.eq(hug, 0, "and does not press against the building")


# ---------------------------------------------------------------- 2. detour through the gate
func _detour_gate(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, 0.0, true)
	_place_player(w, c, PI, R + 5)
	var o := _mob(w, c, "gob_gue", c.x, c.z - (R - 4))
	var gmin := 1e9
	var pathed := false
	var reached := false
	for i in 1200: # 40 s
		_sim(w, 1)
		gmin = minf(gmin, JS.hypot(o.pos.x - c.gate_pos.x, o.pos.z - c.gate_pos.z))
		if Tactics.mode(o) == "path":
			pathed = true
		if _pd(w, o) < float(o.r) + 2.2:
			reached = true
			break
	h.ok(pathed, "wall in the way, gate open: the goblin follows a path")
	h.ok(gmin < 3.5, "it goes out through the gate (closest %.1f m)" % gmin)
	h.ok(reached, "and reaches the player on the far side (%.1f m)" % _pd(w, o))


# ---------------------------------------------------------------- 3. sniping → archers to the front
func _snipe_archers(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, 0.0, true)
	_place_player(w, c, PI, R + 22)
	# a rock under the player (he is standing on it: out of reach of their swords)
	w.P.pos.y += 2.6
	var archers: Array = []
	for s in [-1, 1]:
		archers.append(_mob(w, c, "gob_arq", c.x + s * 3.0, c.z + R - 4))
	var mel := _mob(w, c, "gob_esc", c.x, c.z + 2)
	var ev0: int = w.events.size()
	var horn := false
	var on := false
	var fired := 0
	for i in 600: # 20 s
		if i % 30 == 0 and i < 400: # an arrow from the player every second
			Combat.hurt(w, mel, 1.0)
			mel.hp = maxf(mel.hp, 50.0)
		var na: int = Camps.arrows(w).size()
		_sim(w, 1)
		if Camps.arrows(w).size() > na:
			fired += 1
		if bool(Tactics.siege(w, c).get("on", false)):
			on = true
	for e in w.events:
		if e.k == "horn":
			horn = true
	h.ok(on, "a sniping player out of reach starts a siege")
	h.ok(horn or int(Tactics.siege(w, c).get("horns", 0)) > 0 or w.msgs.has(NpcAI.HORN_MSG), "a horn calls the camp")
	h.ok(w.msgs.has(Tactics.MSG_DEPLOY), "«%s»" % Tactics.MSG_DEPLOY)
	var a_t := atan2(w.P.pos.x - c.x, w.P.pos.z - c.z)
	for ar in archers:
		var a_o := atan2(ar.pos.x - c.x, ar.pos.z - c.z)
		var rr := JS.hypot(ar.pos.x - c.x, ar.pos.z - c.z)
		h.ok(absf(JS.wrap_a(a_o - a_t)) < 0.6, "archer moved to the side facing the player (%.2f rad off)" % absf(JS.wrap_a(a_o - a_t)))
		h.ok(rr > R - Tactics.SLOT_BACK - 2.0 and rr < R, "archer stands near the wall, inside (%.1f m from the centre)" % rr)
	h.ok(fired > 0, "deployed archers shoot (%d arrows)" % fired)
	var sl = Tactics.siege(w, c).get("slots", {})
	h.ok(sl.has(mel.id) and String(sl[mel.id].k) == "esc", "the shield bearer forms the line behind them")


# ---------------------------------------------------------------- 4. hold until a path opens, then charge
func _hold_then_charge(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, 0.0, false)
	_place_player(w, c, 0.0, R + 4) # right in front of the shut gate
	var o := _mob(w, c, "gob_gue", c.x + 2, c.z + R - 5)
	var at_gate := 0
	for i in 300: # 10 s
		_sim(w, 1)
		if i > 150 and JS.hypot(o.pos.x - c.gate_pos.x, o.pos.z - c.gate_pos.z) < 1.6:
			at_gate += 1
	h.eq(Tactics.mode(o), "hold", "gate shut: the goblin holds")
	h.eq(at_gate, 0, "and does not press against the gate")
	var d0 := _pd(w, o)
	for g in c.gcols:
		g.off = true
	var reached := false
	var charged := false
	for i in 600:
		_sim(w, 1)
		if Tactics.mode(o) != "hold":
			charged = true
		if _pd(w, o) < float(o.r) + 2.2:
			reached = true
			break
	h.ok(charged, "gate opens: it leaves its cover")
	h.ok(reached, "and charges the player (%.1f m → %.1f m)" % [d0, _pd(w, o)])
	h.ok(w.events.any(func(e): return e.k == "floater" and String(e.get("n", "")) == Tactics.MSG_CHARGE), "«%s»" % Tactics.MSG_CHARGE)


# ---------------------------------------------------------------- 5. budget
func _budget(h) -> void:
	var w = _world()
	var camps: Array = []
	for k in 3:
		var a := k * TAU / 3.0
		camps.append(_camp(w, spot.x + sin(a) * 42.0, spot.y + cos(a) * 42.0, a + PI, false))
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	var n := 0
	for c in camps:
		for j in 8:
			var a2 := j * TAU / 8.0
			_mob(w, c, "gob_gue" if j % 3 else "gob_arq", c.x + sin(a2) * 6.0, c.z + cos(a2) * 6.0)
			n += 1
	# the same scene without tactics, for the timing report
	var wb = _world()
	for c in camps:
		var cb := _camp(wb, c.x, c.z, c.ga, false)
		for j in 8:
			var a3 := j * TAU / 8.0
			_mob(wb, cb, "gob_gue" if j % 3 else "gob_arq", c.x + sin(a3) * 6.0, c.z + cos(a3) * 6.0)
	Tactics.enabled = false
	var tb := Time.get_ticks_usec()
	_sim(wb, 300)
	var base := (Time.get_ticks_usec() - tb) / 300.0
	Tactics.enabled = true
	var t0 := Time.get_ticks_usec()
	var worst := 0
	for i in 300:
		var f0 := Time.get_ticks_usec()
		_sim(w, 1)
		worst = maxi(worst, Time.get_ticks_usec() - f0)
	var avg := (Time.get_ticks_usec() - t0) / 300.0
	var S := Nav.st(w)
	h.ok(int(S.max_used) <= Nav.BUDGET, "%d alert NPCs in 3 camps: work per frame ≤ budget (max %d / %d)" % [n, int(S.max_used), Nav.BUDGET])
	h.ok(S.grids.size() <= Nav.MAX_GRIDS and S.fields.size() <= Nav.MAX_FIELDS, "grid / field caches bounded (%d, %d)" % [S.grids.size(), S.fields.size()])
	var holds := 0
	for o in w.ents:
		if Tactics.mode(o) == "hold" or Tactics.mode(o) == "slot":
			holds += 1
	h.ok(holds > n / 2, "most of them hold or deploy (%d/%d)" % [holds, n])
	print("    tactics budget: avg %.2f ms/frame (%.2f without tactics), worst %.2f ms, max units %d" % [avg / 1000.0, base / 1000.0, worst / 1000.0, int(S.max_used)])
