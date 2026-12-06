## Goblin camps and goblin AI (mundo.html ~1061-1066 gobShoot/shootArrow, ~1146-1205 campN, raiseAlarm,
## populateCamp, depopCamp, updateCamps, campVis, useTunnel, visOf, gobAI).
## Part 1 uses the seeded world (World.new(seed, true)) and drives camps.gd directly:
##   populate < 130 m / depop > 175 m, alarm thresholds 1/40/100 and their messages (only within 90 m,
##   like bossFx), spot → alarm (dt*8*spot), decay after 3 s unseen (6/s, 2.5/s at 100), king_out reset,
##   reinforcements at alarm >= 60 (2 every 9 s, capped by n < 16 / 22), gate + gate colliders,
##   leader killed: morale breaks, garrison strength -0.35, then 1 reinforcement every 18 s under half cap,
##   cleared camp (message, XP 150+lvl*25, cd 240), spike traps and tunnels.
## Part 2 uses an empty world (no trees/camps) with hand-built goblins and a hand-built camp and calls
##   goblin_ai.gd gob_ai directly: visOf factors, sight radius, archer spacing/shooting + arrow hit,
##   explorer chasing the last known position, king only engaging when king_out/angry + slam, warrior
##   melee, shaman healing, camp goblins waiting for alarm > 15.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const Gob := preload("res://scripts/sim/goblin_ai.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	camp_tests(h)
	ai_tests(h)
	h.finished = true


func camp_ents(w, c: Dictionary) -> Array:
	var a: Array = []
	for o in w.ents:
		if o.get("camp") != null and int(o.camp) == int(c.i) and not o.gone:
			a.append(o)
	return a


## Put the player `dist` metres from camp ci, on the side away from the other camp.
func place_near(w, ci: int, dist: float) -> void:
	var c: Dictionary = w.camps[ci]
	var dir := Vector2(1, 0)
	if w.camps.size() > 1:
		var o: Dictionary = w.camps[1 - ci]
		dir = Vector2(c.x - o.x, c.z - o.z).normalized()
	var x: float = c.x + dir.x * dist
	var z: float = c.z + dir.y * dist
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)


func camp_tests(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	w.spawning = false
	w.day_t = 0.3
	h.ok(w.camps.size() >= 1, "seeded world has goblin camps")
	if w.camps.is_empty():
		return
	var c: Dictionary = w.camps[0]
	h.eq(c.towers.size(), 2, "camp has 2 watch towers")
	h.eq(c.gcols.size(), 4, "camp gate has 4 colliders (k=-1.5..1.5)")

	# ---- populate / depopulate
	place_near(w, 0, 131)
	Camps.update_camps(w, DT)
	h.eq(c.pop, false, "camp not populated at 131 m")
	place_near(w, 0, 129)
	Camps.update_camps(w, DT)
	h.eq(c.pop, true, "camp populated at 129 m (< 130)")
	var comp_n: int = 14 if c.lvl > 15 else 9
	var ents: Array = camp_ents(w, c)
	h.eq(ents.size(), 2 + comp_n + 1, "population = 2 tower archers + composition + king")
	h.eq(Camps.camp_n(w, c), ents.size(), "campN counts camp goblins")
	var perched := 0
	var kings := 0
	for o in ents:
		h.ok(o.home != null and absf(o.home.x - o.pos.x) < 1e-4 and absf(o.home.z - o.pos.z) < 1e-4, "camp goblin home = spawn point (pos is float32)")
		if o.perch != null:
			perched += 1
			h.eq(o.kind, "gob_arq", "perched goblin is an archer")
		if o.get("king", false):
			kings += 1
			h.eq(o.kind, "gob_rey", "king kind")
			h.eq(int(o.lvl), int(c.lvl) + 12, "king level = camp lvl + 12")
			h.eq(int(o.rar), 6, "king rarity = 6 (Único)")
			h.near(o.pos.x, c.hall.x, 1e-4, "king spawns at the hall door x")
		elif o.perch == null:
			h.ok(o.lvl >= maxi(1, c.lvl - 3) and o.lvl <= c.lvl + 3, "camp goblin lvl in camp lvl -3..+3")
	h.eq(perched, 2, "2 perched archers")
	h.eq(kings, 1, "1 king")

	# alarm far away: raised, but bossFx messages only within 90 m
	w.msgs.clear()
	Camps.raise_alarm(w, c, 5)
	h.near(c.alarm, 5, 1e-9, "alarm raised at 129 m")
	h.eq(w.msgs.size(), 0, "no alarm message beyond 90 m")
	c.alarm = 0.0

	place_near(w, 0, 176)
	Camps.update_camps(w, DT)
	h.eq(c.pop, false, "camp depopulated beyond 175 m")
	h.eq(camp_ents(w, c).size(), 0, "depop removes all camp goblins")

	# ---- alarm thresholds (player 50 m from the camp)
	place_near(w, 0, 50)
	Camps.update_camps(w, DT)
	h.eq(c.pop, true, "camp repopulated at 50 m")
	w.msgs.clear()
	Camps.raise_alarm(w, c, 0.5)
	h.eq(w.msgs.size(), 0, "alarm 0.5: no message")
	c.seen = 2.0
	Camps.raise_alarm(w, c, 0.6)
	h.near(c.seen, 0, 0, "raiseAlarm resets seen")
	h.eq(w.last_msg(), "¡Te han descubierto! Suena la alarma en el %s" % String(c.n).to_lower(), "alarm >= 1 message")
	h.ok(w.events.any(func(e): return e.k == "shake" and is_equal_approx(e.a, 0.3)), "alarm >= 1 shakes .3")
	Camps.raise_alarm(w, c, 38.8)
	h.eq(w.msgs.size(), 1, "alarm 39.9: no new message")
	Camps.raise_alarm(w, c, 0.2)
	h.eq(w.last_msg(), "¡Cierran las puertas del campamento!", "alarm >= 40 message")
	h.eq(c.king_out, false, "king not out below 100")
	Camps.raise_alarm(w, c, 200)
	h.near(c.alarm, 100, 0, "alarm capped at 100")
	h.eq(c.king_out, true, "alarm 100 lets the king out")
	h.eq(w.last_msg(), "¡El rey goblin sale a combatir!", "alarm 100 message (civilisations WIP string)")
	h.eq(w.msgs.size(), 3, "3 alarm messages total")
	Camps.raise_alarm(w, c, 10)
	h.eq(w.msgs.size(), 3, "no repeated messages at 100")

	# ---- decay: after 3 s unseen, 2.5/s at >= 100, 6/s below; king_out cleared at 0
	c.seen = 10.0
	c.rt = 99.0 # keep reinforcements out of this part
	Camps.update_camps(w, 0.5)
	h.near(c.alarm, 100 - 0.5 * 2.5, 1e-9, "decay 2.5/s at alarm 100")
	c.alarm = 50.0
	c.seen = 0.0
	for i in 6:
		Camps.update_camps(w, 0.5)
	h.near(c.alarm, 50, 1e-9, "no decay while seen <= 3 s")
	Camps.update_camps(w, 0.5)
	h.near(c.alarm, 47, 1e-9, "decay 6/s once seen > 3 s")
	h.eq(c.king_out, true, "king stays out while alarm > 0")
	c.alarm = 1.0
	Camps.update_camps(w, 0.5)
	h.near(c.alarm, 0, 0, "alarm floors at 0")
	h.eq(c.king_out, false, "king_out cleared when alarm reaches 0")

	# ---- spot (set by gobAI) → raiseAlarm(c, dt*8*spot)
	w.msgs.clear()
	c.spot = 1.4
	Camps.update_camps(w, 0.1)
	h.near(c.alarm, 0.1 * 8 * 1.4, 1e-9, "spot 1.4 raises alarm by dt*8*1.4")
	h.near(c.spot, 0, 0, "spot consumed")
	h.near(c.seen, 0.1, 1e-9, "seen reset then advanced by dt")
	h.eq(w.last_msg(), "¡Te han descubierto! Suena la alarma en el %s" % String(c.n).to_lower(), "spot alarm message")

	# ---- reinforcements: alarm >= 60, every 9 s, 2 at a time, only while n < 16 (22 for lvl > 15)
	var n0: int = Camps.camp_n(w, c)
	c.alarm = 59.0
	c.seen = 0.0
	c.rt = 0.0
	Camps.update_camps(w, 0.1)
	h.eq(Camps.camp_n(w, c), n0, "no reinforcements below alarm 60")
	c.alarm = 70.0
	c.seen = 0.0
	c.rt = 0.05
	var before: Array = w.ents.duplicate()
	Camps.update_camps(w, 0.1)
	h.eq(Camps.camp_n(w, c), n0 + 2, "2 reinforcements at alarm >= 60")
	h.near(c.rt, 9, 0, "reinforcement timer reset to 9")
	for o in w.ents:
		if before.has(o):
			continue
		h.ok(["gob_gue", "gob_exp", "gob_arq", "gob_esc"].has(o.kind), "reinforcement kind in gue/exp/arq/esc")
		h.near(o.angry, 20, 0, "reinforcement angry 20")
		h.eq(int(o.camp), int(c.i), "reinforcement belongs to the camp")
		h.ok(absf(o.pos.x - c.hall.x) <= 1.5 and absf(o.pos.z - c.hall.z) <= 1.5, "reinforcement at the hall ±1.5")
		h.ok(o.lvl >= maxi(1, c.lvl - 2) and o.lvl <= c.lvl + 2, "reinforcement lvl camp lvl -2..+2")
	var cap: int = 22 if c.lvl > 15 else 16
	var guard := 0
	while Camps.camp_n(w, c) < cap and guard < 20:
		guard += 1
		c.seen = 0.0
		c.rt = 0.05
		Camps.update_camps(w, 0.1)
	var at_cap: int = Camps.camp_n(w, c)
	h.ok(at_cap >= cap and at_cap <= cap + 1, "waves stop once n reaches the cap %d (n=%d)" % [cap, at_cap])
	c.seen = 0.0
	c.rt = 0.05
	Camps.update_camps(w, 0.1)
	h.eq(Camps.camp_n(w, c), at_cap, "no wave at n >= %d" % cap)

	# ---- gate: shut while alarm >= 40 (rate 2.2), colliders on once gate >= .6; opens at .8
	c.alarm = 45.0
	c.gate = 0.0
	for o in c.gcols:
		o.off = true
	var gp: Dictionary = c.gate_pos
	h.eq(w.cols.blocked(gp.x, gp.z, 0.1), false, "open gate does not block")
	var k: float = minf(1, DT * 2.2)
	var expect_n := 0
	var g := 0.0
	while g < 0.6:
		g += (1 - g) * k
		expect_n += 1
	var steps := 0
	while c.gcols[0].off and steps < 600:
		Camps.camp_vis(w, DT)
		steps += 1
	h.eq(steps, expect_n, "gate colliders turn on after the gate passes .6 (rate 2.2/s)")
	h.ok(c.gate >= 0.6, "gate >= .6 when closed")
	var all_on := true
	for o in c.gcols:
		all_on = all_on and not o.off
	h.ok(all_on, "all gate colliders on")
	h.eq(w.cols.blocked(gp.x, gp.z, 0.1), true, "closed gate blocks")
	for i in 300:
		Camps.camp_vis(w, DT)
	h.near(c.gate, 1, 1e-3, "gate converges to 1")
	c.alarm = 39.0
	var g0: float = c.gate
	Camps.camp_vis(w, DT)
	h.near(c.gate, g0 + (0 - g0) * minf(1, DT * 0.8), 1e-12, "gate opens at rate .8/s below alarm 40")
	steps = 0
	while not c.gcols[0].off and steps < 2000:
		Camps.camp_vis(w, DT)
		steps += 1
	h.ok(c.gate < 0.6 and c.gcols[0].off, "gate colliders off again once gate < .6")

	# ---- spike traps
	h.ok(w.traps.size() >= 4, "camp has spike traps")
	var tp: Dictionary = w.traps[0]
	var P = w.P
	P.lvl = 50
	P.hp = 100.0
	P.fly = true
	P.pos = Vector3(tp.x, tp.y, tp.z)
	Camps.camp_vis(w, DT)
	h.near(P.hp, 100, 0, "flying over a trap does not trigger it")
	P.fly = false
	P.vel = Vector3(10, 0, 5)
	w.msgs.clear()
	Camps.camp_vis(w, DT)
	h.near(P.hp, 100 - (12 + float(tp.lvl) * 0.9) * (1 - P.armor_k()), 1e-9, "trap damage 12+lvl*.9")
	h.near(P.vel.x, 2, 1e-9, "trap slows player vel.x *= .2")
	h.near(P.vel.z, 1, 1e-9, "trap slows player vel.z *= .2")
	h.eq(w.last_msg(), "¡Trampa de pinchos!", "trap message")
	h.near(tp.cd, 3, 0, "trap cooldown 3")
	h.near(tp.t, 1.2, 0, "trap spikes up 1.2 s")
	var hp1: float = P.hp
	Camps.camp_vis(w, DT)
	h.near(P.hp, hp1, 0, "trap does not re-trigger during cooldown")
	P.hp = P.mhp()
	P.vel = Vector3.ZERO

	# ---- tunnels
	h.ok(w.tunnels.size() >= 2, "seeded world has >= 2 tunnels")
	if w.tunnels.size() >= 2:
		var tn: Dictionary = w.tunnels[0]
		var nx: Dictionary = w.tunnels[1]
		P.pos = Vector3(tn.ex, Terrain.ground(tn.ex, tn.ez), tn.ez)
		h.ok(Camps.find_tunnel(w) == tn, "find_tunnel finds the tunnel exit within 2.6 m")
		c.alarm = 50.0
		var some: Dictionary = camp_ents(w, c)[0]
		some.angry = 15.0
		some.lk = {"x": 1.0, "z": 2.0}
		Camps.use_tunnel(w, tn)
		h.near(P.pos.x, nx.ex, 1e-4, "tunnel exits at the next tunnel x")
		h.near(P.pos.z, nx.ez, 1e-4, "tunnel exits at the next tunnel z")
		h.near(P.yaw, atan2(nx.ex - nx.x, nx.ez - nx.z) + PI, 1e-9, "tunnel exit yaw")
		h.eq(w.last_msg(), "Sales por el %s: tus perseguidores te pierden el rastro" % String(nx.n).to_lower(), "tunnel message")
		h.near(c.alarm, 5, 0, "tunnel lowers camp alarm to 5")
		h.near(some.angry, 0, 0, "tunnel calms camp goblins")
		h.ok(some.lk == null, "tunnel clears last known position")

	# ---- cleared camp: message, XP 150+lvl*25, cd 240
	place_near(w, 0, 50)
	P.lvl = 50
	P.xp = 0
	h.ok(P.xp_need(50) > 150 + int(c.lvl) * 25, "no level-up during the XP check")
	for o in camp_ents(w, c):
		Mobs.remove_ent(w, o)
	w.msgs.clear()
	Camps.update_camps(w, 0.1)
	h.ok(w.msgs.has("¡%s arrasado!" % c.n), "cleared message")
	h.eq(P.xp, 150 + int(c.lvl) * 25, "cleared camp XP = 150 + lvl*25")
	h.eq(c.cleared, true, "camp cleared")
	h.eq(c.pop, false, "cleared camp unpopulated")
	h.near(c.cd, 240, 0, "cleared camp cooldown 240")
	h.near(c.alarm, 0, 0, "cleared camp alarm 0")
	Camps.update_camps(w, 1.0)
	h.eq(c.pop, false, "no repopulation during cooldown")
	c.cd = 0.05
	Camps.update_camps(w, 0.1)
	h.eq(c.pop, true, "camp repopulates after cooldown")
	h.eq(c.cleared, false, "repopulated camp no longer cleared")

	# ---- second camp (Ciudad goblin, lvl 22): bigger composition and reinforcement cap 22
	h.ok(w.camps.size() > 1 and w.camps[1].lvl > 15, "seeded world has a lvl > 15 camp (Ciudad goblin)")
	if w.camps.size() > 1 and w.camps[1].lvl > 15:
		var c2: Dictionary = w.camps[1]
		place_near(w, 1, 60)
		Camps.update_camps(w, DT)
		h.eq(c2.pop, true, "big camp populated")
		h.eq(c.pop, false, "first camp depopulated when far")
		h.eq(Camps.camp_n(w, c2), 2 + 14 + 1, "big camp population = 2 + 14 + 1")
		var seq: Array = []
		for i in 4:
			c2.alarm = 70.0
			c2.seen = 0.0
			c2.rt = 0.05
			Camps.update_camps(w, 0.1)
			seq.append(Camps.camp_n(w, c2))
		h.eq(seq, [19, 21, 23, 23], "big camp waves stop once n >= 22")
		_leader_down(h, w, c2)


## A living leader keeps the full waves above. His death is what scares the camp and halves the garrison.
func _leader_down(h, w, c: Dictionary) -> void:
	place_near(w, int(c.i), 40)
	var king = null
	for o in camp_ents(w, c):
		if o.get("king", false):
			king = o
			break
	h.ok(king != null, "the camp still has its leader")
	if king == null:
		return
	var RW = load("res://scripts/sim/race_wars.gd")
	var gs0: float = float(RW.st(w).gs[int(c.i)])
	w.msgs.clear()
	load("res://scripts/sim/combat.gd").kill(w, king)
	h.ok(bool(c.get("lead_dead", false)), "leader's death marks the camp")
	h.ok(w.msgs.any(func(m): return String(m).find("La moral se hunde") >= 0), "the camp hears that morale broke")
	h.near(float(RW.st(w).gs[int(c.i)]), maxf(0.25, gs0 - 0.35), 0.001, "garrison strength drops by 0.35")
	var man = null
	for o in camp_ents(w, c):
		man = o
		break
	h.ok(man != null, "survivors remain")
	if man == null:
		return
	man.hp = man.max
	load("res://scripts/sim/npc_ai.gd")._decide(w, man, {"id": "me", "pos": w.P.pos, "alive": true, "local": true})
	h.eq(String(man.stance), "cau", "survivors fight cautiously")
	var cap_b := 11 if int(c.lvl) > 15 else 8
	var ents: Array = camp_ents(w, c)
	while ents.size() > cap_b - 1:
		Mobs.remove_ent(w, ents.pop_back())
	h.eq(Camps.camp_n(w, c), cap_b - 1, "thinned below the broken cap")
	c.alarm = 70.0
	c.seen = 0.0
	c.rt = 0.05
	var n1: int = Camps.camp_n(w, c)
	Camps.update_camps(w, 0.1)
	h.eq(Camps.camp_n(w, c), n1 + 1, "one reinforcement, not two")
	h.near(float(c.rt), 18.0, 0.001, "reinforcements come every 18 s")
	c.seen = 0.0
	Camps.update_camps(w, 0.1)
	h.eq(Camps.camp_n(w, c), n1 + 1, "no second wave before the 18 s")


# ======================= goblin AI (empty world) =======================
func flat_spot(h) -> Vector3:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 16:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			return Vector3(x, z, a)
	h.ok(false, "found a flat spot")
	return Vector3(60, 0, 0)


func gob(w, kind: String, x: float, z: float) -> Dictionary:
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 1, "rar": 0})
	o.atk = 0.0
	return o


func ai_tests(h) -> void:
	var s: Vector3 = flat_spot(h)
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	var P = w.P
	var px := s.x
	var pz := s.y
	var hx := sin(s.z) # unit vector along the flat strip
	var hz := cos(s.z)
	P.pos = Vector3(px, Terrain.ground(px, pz), pz)
	P.hs = 5.0
	var q: Dictionary = w.plist()[0]

	# ---- visOf
	h.near(Gob.vis_of(w, q, false), 1.0, 0, "vis: day, walking")
	h.near(Gob.vis_of(w, q, true), 0.6, 1e-12, "vis: night .6")
	P.hs = 8.0
	h.near(Gob.vis_of(w, q, false), 1.25, 1e-12, "vis: running (hs > 7.5) x1.25")
	P.hs = 1.0
	h.near(Gob.vis_of(w, q, false), 0.7, 1e-12, "vis: sneaking (hs < 2.5) x.7")
	P.hs = 5.0
	var tree: Dictionary = w.cols.add_col(px + 1.5, pz, 0.5)
	h.near(Gob.vis_of(w, q, false), 0.45, 1e-12, "vis: hidden among trees x.45")
	P.fly = true
	h.near(Gob.vis_of(w, q, false), 1.2, 1e-12, "vis: flying x1.2 and trees do not hide")
	P.fly = false

	# warrior (wild) sight 20*vis: hidden at 15 m → unseen, in the open → seen + melee
	var o: Dictionary = gob(w, "gob_gue", px + hx * 15, pz + hz * 15)
	var r: Array = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] == null, "warrior does not see a player hidden in trees at 15 m (20*.45 = 9)")
	tree.off = true
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null, "warrior sees the player in the open at 15 m")
	h.near(r[2], float(Ref.mob("gob_gue").spd), 1e-12, "warrior charges at full speed")
	h.near(Vector2(r[0], r[1]).dot(Vector2(-hx, -hz)), 1, 1e-9, "warrior charges towards the player")
	h.ok(o.lk != null and absf(o.lk.x - px) < 1e-9, "warrior stores the last known position")
	Mobs.remove_ent(w, o)
	o = gob(w, "gob_gue", px + hx * 1.5, pz + hz * 1.5)
	o.pos = Vector3(o.pos.x, P.pos.y, o.pos.z)
	var hp0: float = P.hp
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	# a warrior is a swordsman (duel_ai.gd, tests/test_melee.gd): no instant timer blow, it winds up first
	h.ok(load("res://scripts/sim/duel_ai.gd").owns(o), "the warrior duels")
	h.near(P.hp, hp0, 1e-9, "warrior in reach: no instant blow (the duel AI winds up first)")
	Mobs.remove_ent(w, o)
	P.hp = 100.0
	P.vel = Vector3.ZERO

	# ---- archer (wild, not perched): keeps 9..20 m, shoots under 28 m, arrow hits
	var spd_arq := float(Ref.mob("gob_arq").spd)
	o = gob(w, "gob_arq", px + hx * 15, pz + hz * 15)
	o.wob = 0.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null, "archer sees the player at 15 m (24)")
	h.near(r[2], spd_arq * 0.5, 1e-12, "archer strafes at half speed between 9 and 20 m")
	h.near(Vector2(r[0], r[1]).dot(Vector2(-hx, -hz)), 0, 1e-9, "archer does not close in between 9 and 20 m")
	h.eq(o.aim, true, "archer aims")
	h.near(o.atk, float(Ref.mob("gob_arq").cd), 1e-12, "archer shot cooldown = def.cd")
	var arr: Array = Camps.arrows(w)
	h.eq(arr.size(), 1, "archer fired one arrow")
	hp0 = P.hp
	var frames := 0
	while arr.size() > 0 and frames < 300:
		Camps.update_arrows(w, DT)
		frames += 1
	h.near(P.hp, hp0 - JS.js_round(o.dm) * (1 - P.armor_k()), 1e-9, "arrow hits the standing player for round(o.dm)")
	h.ok(frames > 20 and frames < 60, "arrow flight ~ d/30 s (%d frames)" % frames)
	P.hp = 100.0
	P.vel = Vector3.ZERO
	o.pos = Vector3(px + hx * 5, o.pos.y, pz + hz * 5)
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.near(Vector2(r[0], r[1]).dot(Vector2(-hx, -hz)), -1, 1e-9, "archer backs off under 9 m")
	h.near(r[2], spd_arq, 1e-12, "archer backs off at full speed")
	o.pos = Vector3(px + hx * 23, o.pos.y, pz + hz * 23)
	o.atk = 0.0
	arr.clear()
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.near(Vector2(r[0], r[1]).dot(Vector2(-hx, -hz)), 1, 1e-9, "archer closes in beyond 20 m")
	h.eq(arr.size(), 1, "archer shoots at 23 m (< 28)")
	Mobs.remove_ent(w, o)
	arr.clear()

	# ---- hand-built camp around the flat spot
	var cx := px + hx * 30
	var cz := pz + hz * 30
	var c := {"i": 0, "x": cx, "z": cz, "h": Terrain.ground(cx, cz), "lvl": 8, "n": "Campamento goblin", "R": 20.0, "alarm": 0.0,
		"seen": 0.0, "pop": true, "cd": 0.0, "rt": 0.0, "king_out": false, "gate": 0.0, "gcols": [], "towers": [], "cleared": false,
		"hall": {"x": cx, "z": cz}}
	w.camps = [c]

	# camp warrior: sees the player but waits while alarm <= 15; reports spot 1
	o = gob(w, "gob_gue", px + hx * 15, pz + hz * 15)
	o.camp = 0
	o.home = {"x": o.pos.x, "z": o.pos.z}
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] == null, "camp warrior does not attack at alarm 0")
	h.near(c.get("spot", 0.0), 1, 0, "camp warrior that sees the player sets spot 1")
	c.alarm = 16.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null, "camp warrior attacks at alarm > 15")
	Mobs.remove_ent(w, o)
	c.alarm = 0.0
	c.spot = 0.0

	# camp archer: shoots on sight even at alarm 0
	o = gob(w, "gob_arq", px + hx * 15, pz + hz * 15)
	o.camp = 0
	o.home = {"x": o.pos.x, "z": o.pos.z}
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null, "camp archer engages on sight at alarm 0")
	h.eq(arr.size(), 1, "camp archer shoots")
	Mobs.remove_ent(w, o)
	arr.clear()

	# explorer: spot 1.4, sight 26; runs to the last known position while alarm > 0
	var spd_exp := float(Ref.mob("gob_exp").spd)
	o = gob(w, "gob_exp", px + hx * 25, pz + hz * 25)
	o.camp = 0
	o.home = {"x": o.pos.x, "z": o.pos.z}
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.near(c.spot, 1.4, 1e-12, "explorer that sees the player sets spot 1.4")
	h.ok(o.lk != null, "explorer remembers where it saw the player")
	c.spot = 0.0
	P.pos = Vector3(px - hx * 40, Terrain.ground(px - hx * 40, pz - hz * 40), pz - hz * 40) # out of sight (65 m)
	o.lk = {"x": px, "z": pz}
	c.alarm = 10.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] == null, "explorer has no target (unseen, alarm <= 15)")
	h.near(r[2], spd_exp, 1e-12, "explorer runs at full speed to the last known position (alarm > 0)")
	h.near(Vector2(r[0], r[1]).dot(Vector2(-hx, -hz)), 1, 1e-9, "explorer heads to the last known position")
	o.pos = Vector3(px + hx * 1.5, o.pos.y, pz + hz * 1.5)
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(o.lk == null, "explorer forgets the position once within 2 m")
	o.lk = {"x": px, "z": pz}
	c.alarm = 0.0
	o.pos = Vector3(px + hx * 25, o.pos.y, pz + hz * 25)
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[2] != spd_exp, "explorer does not hunt the last known position at alarm 0")
	Mobs.remove_ent(w, o)
	P.pos = Vector3(px, Terrain.ground(px, pz), pz)

	# explorer dash (4 < d < 9): kx += dir*16, sk = 5
	o = gob(w, "gob_exp", px + hx * 6, pz + hz * 6)
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.near(Vector2(o.kx, o.kz).dot(Vector2(-hx, -hz)), 16, 1e-9, "explorer lunges with 16 knockback towards the target")
	h.near(o.sk, 5, 0, "explorer lunge cooldown 5")
	Mobs.remove_ent(w, o)

	# king: only engages when king_out or angry; slam at d < 8
	o = gob(w, "gob_rey", px + hx * 5, pz + hz * 5)
	o.camp = 0
	o.king = true
	o.home = {"x": o.pos.x, "z": o.pos.z}
	c.alarm = 50.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] == null, "king stays in the hall while not out and not angry (alarm 50)")
	h.near(r[2], 0, 0, "king stands still at home")
	o.angry = 5.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null, "angry king engages")
	h.eq(o.st, "slam", "king starts a slam at d < 8")
	h.near(o.sk, 6, 0, "slam cooldown 6")
	h.near(o.sx, Camps.r2(o.pos.x - hx * 2), 1e-9, "slam centre 2 m towards the target (toFixed(2))")
	o.st = "walk"
	o.angry = 0.0
	c.king_out = true
	o.sk = 0.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.ok(r[3] != null and o.st == "slam", "king engages once king_out")
	hp0 = P.hp
	frames = 0
	while o.st == "slam" and frames < 120:
		r = Gob.gob_ai(w, o, DT, 0.0, false)
		frames += 1
	h.ok(frames >= 60 and frames <= 61, "slam lands after 1 s (%d frames)" % frames)
	h.near(P.hp, hp0 - o.dm * 1.5 * (1 - P.armor_k()), 1e-9, "slam hits within 6 m for dm*1.5")
	h.near(o.atk, 1.4, 0, "slam recovery 1.4")
	# summon guard under 50 % hp
	w.msgs.clear()
	var n_before: int = w.ents.size()
	o.hp = o.max * 0.4
	o.sk = 9.0
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.eq(w.ents.size(), n_before + 3, "king summons 3 guards under 50 % hp")
	h.eq(w.last_msg(), "¡Rey goblin llama a su guardia!", "king summon message (WIP: mobName)")
	var gk: Array = []
	for e in w.ents.slice(n_before):
		gk.append(e.kind)
		h.near(e.angry, 40, 0, "guard angry 40")
	h.eq(gk, ["gob_exp", "gob_gue", "gob_gue"], "guard kinds exp, gue, gue")
	r = Gob.gob_ai(w, o, DT, 0.0, false)
	h.eq(w.ents.size(), n_before + 3, "king summons only once")
	P.hp = 100.0

	# shaman heals hurt goblins within 11 m by 25 % max, every 7 s
	var sh: Dictionary = gob(w, "gob_cha", px + hx * 40, pz + hz * 40)
	var hurt1: Dictionary = gob(w, "gob_gue", px + hx * 45, pz + hz * 45)
	var far1: Dictionary = gob(w, "gob_gue", px + hx * 52, pz + hz * 52)
	hurt1.hp = 10.0
	far1.hp = 10.0
	Gob.gob_ai(w, sh, DT, 0.0, false)
	h.near(hurt1.hp, minf(hurt1.max, 10 + hurt1.max * 0.25), 1e-9, "shaman heals 25 % max within 11 m")
	h.near(far1.hp, 10, 0, "shaman does not heal beyond 11 m")
	h.near(sh.hc, 7, 0, "shaman heal cooldown 7")
	var hp_h: float = hurt1.hp
	Gob.gob_ai(w, sh, DT, 0.0, false)
	h.near(hurt1.hp, hp_h, 0, "no heal during cooldown")
