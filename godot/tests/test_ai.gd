## Creature AI parity: updateMobs wild branch (mundo.html 2030-2072), updateBoss (2073-2124: alfa, titan, wyvern),
## updateGolems (2020-2026), spawnTick (2125-2136), with mkMob/zoneLvl (897-907, 960), hurt/kill (1270-1290).
## Every expected number is read from those lines. World.new() (no worldgen), spawning off, creatures placed with
## Mobs.mk_mob(..., {lvl:1, rar:0}) so stats are the MOB table values.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Fly := preload("res://scripts/sim/flyers.gd")

const DT := 1.0 / 60.0
const DAY_T := 0.3 # sin((.3-.25)*2PI) > 0: day
const NIGHT_T := 0.85 # sin(1.2 PI) < -.06: night

var spot := Vector2.ZERO
var sdir := Vector2(0, 1)


func run(h) -> void:
	_find_flat(h)
	_check_tables(h)
	_sight_ranges(h)
	_melee(h)
	_ciervo(h)
	_espectro(h)
	_wander(h)
	_timers_and_pushes(h)
	_spawn_tick(h)
	_alfa(h)
	_titan(h)
	_wyvern(h)
	_boss_common(h)
	_golems(h)
	h.finished = true


# ---------------------------------------------------------------- helpers
func _find_flat(h) -> void:
	for i in 600:
		var a := i * 0.7
		var r := 60.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := true
		for k in 33:
			var px := x + sin(a) * (k - 16) * 2.5
			var pz := z + cos(a) * (k - 16) * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera" or JS.hypot(px, pz) < 45:
				good = false
		if good:
			spot = Vector2(x, z)
			sdir = Vector2(sin(a), cos(a))
			return
	h.ok(false, "found a flat spot (+-40 m)")


func fresh(night := false) -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false # IA salvaje de la referencia; la fauna nueva (manadas, osos) está en test_wildlife.gd
	w.mob_pace = 1.0 # reference speeds
	w.day_t = NIGHT_T if night else DAY_T
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.food = 20.0 # no hp regen: damage is read exactly
	return w


func at(d: float) -> Vector2:
	return spot + sdir * d


## a creature on the flat spot with the player d metres away (along the flat line up to 40 m, radially outwards
## beyond); no wandering, attack not ready
func mob_at(w, kind: String, d: float) -> Dictionary:
	var pp := at(d) if d <= 40 else spot + spot.normalized() * d
	w.P.pos = Vector3(pp.x, Terrain.ground(pp.x, pp.y), pp.y)
	var o := Mobs.mk_mob(w, kind, spot.x, spot.y, null, {"lvl": 1, "rar": 0})
	o.wt = 1000.0
	o.ntc = 10.0 # already noticed the player (npc_ai.gd animal_notice); the noticing tests reset it
	o.wmove = false
	o.atk = 50.0
	return o


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


## component of the creature's velocity towards the player
func toward(w, o: Dictionary) -> float:
	var to := Vector2(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z).normalized()
	return Vector2(o.vx, o.vz).dot(to)


func spd(kind: String) -> float:
	return float(Ref.mob(kind).spd)


func _check_tables(h) -> void:
	# MOB (mundo.html 746-749) values the AI depends on
	var tbl := {"lobo": [7.4, 8, 1.1], "jabali": [6.4, 12, 1.5], "ciervo": [9.5, 0, 2], "oso": [7, 24, 1.6], "arana": [8.5, 11, 1.2],
		"escorpion": [6.5, 14, 1.4], "espectro": [4.6, 10, 2.6], "alfa": [9.5, 16, 1.2], "titan": [3.6, 28, 2], "wyvern": [11, 30, 2]}
	for k in tbl:
		var d: Dictionary = Ref.mob(k)
		h.near(float(d.spd), float(tbl[k][0]), 1e-9, "MOB.%s.spd" % k)
		h.near(float(d.dmg), float(tbl[k][1]), 1e-9, "MOB.%s.dmg" % k)
		h.near(float(d.cd), float(tbl[k][2]), 1e-9, "MOB.%s.cd" % k)
	h.eq(int(Ref.mob("alfa").hp), 1100, "MOB.alfa.hp")
	h.eq(int(Ref.mob("titan").hp), 1600, "MOB.titan.hp")
	h.eq(int(Ref.mob("wyvern").hp), 2000, "MOB.wyvern.hp")
	h.ok(Ref.mob("golem").is_empty(), "golem is not in MOB (spawnTick never counts/removes golems)")


# ---------------------------------------------------------------- sight ranges
## RNG={lobo:night?36:24,espectro:40,oso:night?16:14,arana:28,escorpion:22}; jabali/ciervo: 0
func _sight_ranges(h) -> void:
	var cases := [["lobo", false, 24.0], ["lobo", true, 36.0], ["oso", false, 14.0], ["oso", true, 16.0],
		["arana", false, 28.0], ["arana", true, 28.0], ["escorpion", false, 22.0], ["escorpion", true, 22.0], ["espectro", true, 40.0]]
	for c in cases:
		var kind: String = c[0]
		var night: bool = c[1]
		var R: float = c[2]
		var w = fresh(night)
		var o := mob_at(w, kind, R - 1.0)
		var tag := "%s %s" % [kind, "night" if night else "day"]
		o.ntc = 0.0
		step(w, 1)
		h.near(toward(w, o), 0.0, 1e-9, "%s takes a moment to notice at %s (npc_ai.gd animal_notice)" % [tag, str(R - 1)])
		o.ntc = 10.0 # already noticed
		o.vx = 0.0
		o.vz = 0.0
		var eye := Vector3(o.pos.x, o.pos.y + maxf(0.9, float(o.cy) * 1.6), o.pos.z)
		var clear: bool = NpcAI.los(w, eye, w.P.pos + Vector3(0, 1.6, 0))
		step(w, 1)
		if not clear and kind != "espectro": # a rise in the ground between them: hidden (npc_ai.gd animal_notice)
			h.near(toward(w, o), 0.0, 1e-9, "%s: ground between, does not see you at %s" % [tag, str(R - 1)])
		elif kind == "espectro":
			h.ok(toward(w, o) > 0.1, "%s chases at %s (< %s)" % [tag, str(R - 1), str(R)])
		else:
			h.near(toward(w, o), spd(kind) * DT * 6, 1e-4, "%s chases at %s (< %s): vel = lerp(0,spd,dt*6)" % [tag, str(R - 1), str(R)])
		w = fresh(night)
		o = mob_at(w, kind, R + 1.0)
		step(w, 1)
		h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "%s ignores the player at %s (> %s)" % [tag, str(R + 1), str(R)])
	# noticing: within ANIMAL_NOTICE s at the edge of the range; a wall in between, or flying high, hides you
	var wn = fresh()
	var on := mob_at(wn, "lobo", 20.0)
	on.ntc = 0.0
	step(wn, int(NpcAI.ANIMAL_NOTICE / DT) + 2)
	h.ok(toward(wn, on) > 0.1, "lobo notices and chases within %.1f s" % NpcAI.ANIMAL_NOTICE)
	wn = fresh()
	on = mob_at(wn, "lobo", 20.0)
	on.ntc = 0.0
	wn.cols.add_col((on.pos.x + wn.P.pos.x) * 0.5, (on.pos.z + wn.P.pos.z) * 0.5, 1.5)
	step(wn, 120)
	h.near(JS.hypot(on.vx, on.vz), 0.0, 1e-9, "a wall between: the wolf does not see you")
	h.ok(NpcAI.high_mul(0.0, 30.0) < 0.25 and NpcAI.high_mul(0.0, 5.0) == 1.0, "flying high above: hard to notice (high_mul)")
	# jabali: never aggressive unless angry
	var w = fresh()
	var o := mob_at(w, "jabali", 3.0)
	step(w, 1)
	h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "jabali ignores the player at 3 m")
	# angry: any hostile within 70
	for c in [["jabali", 69.0, true], ["lobo", 69.0, true], ["lobo", 71.0, false]]:
		w = fresh()
		o = mob_at(w, c[0], c[1])
		o.angry = 10.0
		step(w, 1)
		if c[2]:
			h.near(toward(w, o), spd(c[0]) * DT * 6, 1e-4, "angry %s chases at %s (< 70)" % [c[0], str(c[1])])
		else:
			h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "angry %s ignores at %s (> 70)" % [c[0], str(c[1])])
	# targetFor: players within 6 of a fire are ignored
	w = fresh()
	o = mob_at(w, "lobo", 10.0)
	w.fires.append({"x": w.P.pos.x + sdir.x * 5.5, "y": w.P.pos.y, "z": w.P.pos.z + sdir.y * 5.5})
	step(w, 1)
	h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "player within 6 m of a fire is not targeted")
	# targetFor: players in the plaza (r < PLAZA+3) are ignored
	w = fresh()
	w.P.pos = Vector3(0, Terrain.ground(0, 20), 20)
	var o2 := Mobs.mk_mob(w, "lobo", 0, 38, null, {"lvl": 1, "rar": 0})
	o2.wt = 1000.0
	o2.wmove = false
	step(w, 1)
	h.near(JS.hypot(o2.vx, o2.vz), 0.0, 1e-9, "player in the plaza (r=20 < 29) is not targeted")
	# slow: x.45
	w = fresh()
	o = mob_at(w, "lobo", 10.0)
	o.slow = 2.0
	step(w, 1)
	h.near(toward(w, o), spd("lobo") * 0.45 * DT * 6, 1e-4, "slowed creature moves at x.45")


# ---------------------------------------------------------------- melee
func _melee(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_at(w, "lobo", 1.5)
	h.near(float(o.dm), 8.0 * float(Ref.t("RARS")[0].dmg), 1e-9, "lobo lvl 1 common dm = MOB.dmg")
	o.atk = 0.0
	step(w, 1)
	h.near(P.hp, 100.0 - 8.0, 1e-9, "lobo bite: 8 damage")
	h.near(float(o.atk), 1.1, 1e-9, "after a bite atk = MOB.cd")
	h.eq(o.pose, 1, "jawed bite pose")
	h.near(float(o.pose_t), 0.36, 1e-9, "bite poseT .36")
	h.near(float(o.kx), -sdir.x * 2 * exp(-4 * DT), 1e-4, "wolf recoils 2 (then knockback decay)")
	h.ok(P.vel.y >= 2.5, "player knocked up")
	h.ok(Vector2(P.vel.x, P.vel.z).dot(sdir) > 0, "player pushed away from the wolf")
	step(w, 22)
	h.eq(o.pose, 0, "bite pose resets after .36 s")
	h.near(P.hp, 92.0, 1e-9, "no second bite before cd")
	# reach: d < r+1.4 ; r = MOB.r*sc*RR.sc (lobo .8*1.25)
	w = fresh()
	o = mob_at(w, "lobo", 0.8 * 1.25 + 1.6)
	o.atk = 0.0
	step(w, 1)
	h.near(w.P.hp, 100.0, 1e-9, "no bite out of reach (r+1.4)")
	# poisoned attacker: x.75
	w = fresh()
	o = mob_at(w, "oso", 1.5)
	o.atk = 0.0
	o.poi = 1
	o.poi_t = 10.0
	o.poi_d = 0.0
	step(w, 1)
	h.near(w.P.hp, 100.0 - 24.0 * 0.75, 1e-9, "poisoned oso hits for 24*.75 (wild_kinds.gd)")
	# height difference >= 2.2: no hit
	w = fresh()
	o = mob_at(w, "lobo", 1.0)
	w.P.pos.y += 3.0
	w.P.fly = true
	o.atk = 0.0
	step(w, 1)
	h.near(w.P.hp, 100.0, 1e-9, "no melee when |dy| >= 2.2")
	# armour applies to creature hits (damagePlayer)
	w = fresh()
	w.P.eq.armadura = "armhierro"
	o = mob_at(w, "escorpion", 1.5)
	o.atk = 0.0
	step(w, 1)
	h.near(w.P.hp, 100.0 - 14.0 * 0.7, 1e-9, "escorpion 14 through iron armour")


# ---------------------------------------------------------------- ciervo
func _ciervo(h) -> void:
	var w = fresh()
	var o := mob_at(w, "ciervo", 10.0)
	step(w, 1)
	h.near(toward(w, o), -9.5 * DT * 6, 1e-4, "ciervo flees at spd 9.5 when d < 16")
	h.eq(o.wt, 0.0, "fleeing resets the wander timer")
	w = fresh()
	o = mob_at(w, "ciervo", 17.0)
	step(w, 1)
	h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "calm ciervo at 17 m does not flee")
	w = fresh()
	o = mob_at(w, "ciervo", 50.0)
	o.angry = 5.0
	step(w, 1)
	h.near(toward(w, o), -9.5 * DT * 6, 1e-4, "angry ciervo flees up to 60 m")
	w = fresh()
	o = mob_at(w, "ciervo", 61.0)
	o.angry = 5.0
	step(w, 1)
	h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "angry ciervo beyond 60 m: no flee")
	w = fresh()
	o = mob_at(w, "ciervo", 1.2)
	o.atk = 0.0
	step(w, 30)
	h.near(w.P.hp, 100.0, 1e-9, "ciervo never attacks")


# ---------------------------------------------------------------- espectro
func _espectro(h) -> void:
	# day: fades out after 1.5 s
	var w = fresh()
	var o := mob_at(w, "espectro", 100.0)
	step(w, 85)
	h.ok(not o.gone, "espectro still there at 1.42 s of daylight")
	step(w, 10)
	h.ok(o.gone and not w.ents.has(o), "espectro removed after 1.5 s of daylight")
	h.ok(w.events.any(func(e): return e.k == "die"), "espectro fade: die fx")
	# night: orb at d<32
	w = fresh(true)
	var P = w.P
	o = mob_at(w, "espectro", 20.0)
	o.atk = 0.0
	var gy: float = o.pos.y
	step(w, 1)
	h.eq(w.orbs.size(), 1, "espectro shoots one orb at d<32")
	if w.orbs.size():
		var ob: Dictionary = w.orbs[0]
		h.eq(ob.c, "#b07aff", "orb colour #b07aff")
		h.near(float(ob.dmg), 10.0, 1e-9, "orb damage round(dm) = 10")
		h.near(ob.vel.length(), 14.0, 1e-4, "orb speed 14")
		var from := Vector3(o.pos.x, gy + 1.6, o.pos.z)
		var aim: Vector3 = (Vector3(P.pos.x, P.pos.y + 1.1, P.pos.z) - from).normalized()
		h.near(ob.vel.normalized().dot(aim), 1.0, 1e-3, "orb aimed at the player's chest (+1.1)")
		h.near(ob.pos.y, gy + 1.6 + ob.vel.y * DT, 0.05, "orb launched from y+1.6")
	h.near(float(o.atk), 2.6, 1e-9, "espectro atk = cd 2.6")
	w = fresh(true)
	o = mob_at(w, "espectro", 33.0)
	o.atk = 0.0
	step(w, 1)
	h.eq(w.orbs.size(), 0, "no orb at d>=32")
	h.ok(toward(w, o) > 0, "espectro closes in at 33 m (want=1 when d>14)")
	# want: d<8 back off, 8..14 orbit only
	w = fresh(true)
	o = mob_at(w, "espectro", 5.0)
	step(w, 1)
	h.ok(toward(w, o) < 0, "espectro backs off when d<8")
	w = fresh(true)
	o = mob_at(w, "espectro", 11.0)
	step(w, 1)
	h.near(toward(w, o), 0.0, 1e-4, "espectro orbits (no radial speed) at 8<d<14")
	# orb hits the player: hitPlayer(q,dmg,vel/14) -> damagePlayer
	w = fresh(true)
	o = mob_at(w, "espectro", 12.0)
	o.atk = 0.0
	var hit := false
	for f in 120:
		step(w, 1)
		if w.P.hp < 100:
			hit = true
			break
	h.ok(hit, "espectro orb reaches the player")
	h.near(w.P.hp, 90.0, 1e-9, "espectro orb deals 10")


# ---------------------------------------------------------------- wander (rnd order wt, wh, wmove)
func _wander(h) -> void:
	var seen := {true: false, false: false}
	for kind in ["lobo", "espectro"]:
		var w = fresh(true)
		var o := mob_at(w, kind, 120.0)
		for trial in 12:
			o.wt = 0.0
			o.vx = 0.0
			o.vz = 0.0
			o.kx = 0.0
			o.kz = 0.0
			var R := JS.Mulberry.new(0)
			R.a = w.rnd.a
			var ewt: float = 2 + R.next() * 4
			var ewh: float = R.next() * 6.283
			var emove: bool = R.next() < 0.6
			Mobs.update_mobs(w, DT, w.T)
			h.near(float(o.wt), ewt, 1e-12, "%s wander timer 2+rnd*4" % kind)
			h.near(float(o.wh), ewh, 1e-12, "%s wander heading rnd*6.283" % kind)
			h.eq(o.wmove, emove, "%s wander moves with p .6" % kind)
			var ws := 1.5 if kind == "espectro" else 1.7
			var evx: float = sin(ewh) * ws * DT * 6 if emove else 0.0
			var evz: float = cos(ewh) * ws * DT * 6 if emove else 0.0
			h.near(o.vx, evx, 1e-9, "%s wander vx (speed %s)" % [kind, str(ws)])
			h.near(o.vz, evz, 1e-9, "%s wander vz" % kind)
			seen[emove] = true
		# timer counts down without redrawing
		o.wt = 3.0
		var a0: int = w.rnd.a
		Mobs.update_mobs(w, DT, w.T)
		h.near(float(o.wt), 3.0 - DT, 1e-12, "%s wander timer counts down" % kind)
		h.eq(w.rnd.a, a0, "%s no rnd draw while the wander timer runs" % kind)
	h.ok(seen[true] and seen[false], "wander covered both moving and idle draws")


# ---------------------------------------------------------------- timers, plaza/fire/water pushes
func _timers_and_pushes(h) -> void:
	var w = fresh()
	var o := mob_at(w, "jabali", 100.0)
	Combat.hurt(w, o, 1)
	h.eq(o.angry, 15.0, "hurt makes a creature angry for 15 s")
	step(w, 60)
	h.near(float(o.angry), 14.0, 1e-6, "angry counts down 1/s")
	# plaza: wild creatures pushed out to r = PLAZA+6
	w = fresh()
	var p := Mobs.mk_mob(w, "jabali", 0, 20, null, {"lvl": 1, "rar": 0})
	p.wt = 1000.0
	p.wmove = false
	Mobs.update_mobs(w, DT, 0)
	h.near(JS.hypot(p.pos.x, p.pos.z), Terrain.PLAZA + 6, 1e-4, "creature pushed out of the plaza to r=32")
	# fires: wild creatures kept 5 m away
	w = fresh()
	var fp := at(-30.0)
	w.fires.append({"x": fp.x, "y": Terrain.ground(fp.x, fp.y), "z": fp.y})
	var q := Mobs.mk_mob(w, "jabali", fp.x + 3, fp.y, null, {"lvl": 1, "rar": 0})
	q.wt = 1000.0
	q.wmove = false
	Mobs.update_mobs(w, DT, 0)
	h.near(JS.hypot(q.pos.x - fp.x, q.pos.z - fp.y), 5.0, 1e-4, "creature pushed to 5 m from a fire")
	# water: an idle wanderer's step into deep water (below Mobs.DEEP) is undone and the heading flips.
	# Shallows are waded and anyone with a target swims (tests/test_water.gd).
	var shore := Vector2.INF
	var dirv := Vector2.ZERO
	for i in 20000:
		var a := i * 0.37
		var r := 60.0 + i * 0.012
		var x := sin(a) * r
		var z := cos(a) * r
		if Terrain.ground(x, z) < -0.3 or JS.hypot(x - spot.x, z - spot.y) < 80:
			continue
		for k in 8:
			var b := k * TAU / 8
			if Terrain.ground(x + sin(b) * 3.0, z + cos(b) * 3.0) < Mobs.DEEP - 0.05:
				shore = Vector2(x, z)
				dirv = Vector2(sin(b), cos(b))
				break
		if shore != Vector2.INF:
			break
	h.ok(shore != Vector2.INF, "found a shore")
	if shore != Vector2.INF:
		w = fresh()
		var s := Mobs.mk_mob(w, "jabali", shore.x, shore.y, null, {"lvl": 1, "rar": 0})
		s.wt = 1000.0
		s.wmove = false
		s.wh = 1.0
		s.kx = dirv.x * 180.0 # 3 m in one frame, into deep water
		s.kz = dirv.y * 180.0
		Mobs.update_mobs(w, DT, 0)
		h.near(s.pos.x, shore.x, 1e-4, "step into water undone (x)")
		h.near(s.pos.z, shore.y, 1e-4, "step into water undone (z)")
		h.near(float(s.wh), 1.0 + PI, 1e-9, "heading flipped by PI at the water's edge")


# ---------------------------------------------------------------- spawnTick
const PRADERA_KINDS := ["lobo", "jabali", "ciervo", "oso"]


func _allowed(kind: String, bi: String, night: bool) -> bool:
	if night and (kind == "espectro" or kind == "arana"):
		return true
	if bi == "desierto":
		return kind == "escorpion" or kind == "jabali"
	if bi == "tundra":
		return kind == "lobo" or kind == "oso" or kind == "ciervo"
	return PRADERA_KINDS.has(kind)


func _spawn_tick(h) -> void:
	# despawn beyond 140 m of every player; tame / boss / camp creatures stay
	var w = fresh()
	var P = w.P
	var far := Mobs.mk_mob(w, "lobo", P.pos.x + 141, P.pos.z, null, {"lvl": 1, "rar": 0})
	var near := Mobs.mk_mob(w, "lobo", P.pos.x + 139, P.pos.z, null, {"lvl": 1, "rar": 0})
	var pet := Mobs.mk_mob(w, "lobo", P.pos.x - 150, P.pos.z, null, {"lvl": 1, "rar": 0})
	pet.tame = true
	pet.owner = "host"
	var camp := Mobs.mk_mob(w, "gob_gue", P.pos.x, P.pos.z + 150, null, {"lvl": 1, "rar": 0})
	camp.camp = 0
	var boss := Mobs.mk_mob(w, "titan", P.pos.x, P.pos.z - 200)
	Mobs.spawn_tick(w)
	h.ok(far.gone, "creature at 141 m despawns")
	h.ok(not near.gone, "creature at 139 m stays")
	h.ok(not pet.gone, "pets never despawn")
	h.ok(not camp.gone, "camp goblins never despawn")
	h.ok(not boss.gone, "bosses never despawn")
	# population cap: 9 by day, 14 by night (+4 per extra player)
	for c in [[false, 9, false], [false, 8, true], [true, 14, false], [true, 13, true]]:
		w = fresh(c[0])
		for i in c[1]:
			Mobs.mk_mob(w, "jabali", w.P.pos.x + 30 + i, w.P.pos.z, null, {"lvl": 1, "rar": 0})
		var n0: int = w.ents.size()
		var a0: int = w.rnd.a
		Mobs.spawn_tick(w)
		if c[2]:
			h.ok(w.ents.size() > n0 or w.rnd.a != a0, "%s with %d creatures: tries to spawn" % ["night" if c[0] else "day", c[1]])
		else:
			h.eq(w.ents.size(), n0, "%s cap %d: no spawn" % ["night" if c[0] else "day", c[1]])
			h.eq(w.rnd.a, a0, "%s cap: no rnd draw" % ["night" if c[0] else "day"])
	# composition by biome / time of day, positions 45..85 m from the player, goblin squads by day
	var centers: Array = [spot]
	var want := {"desierto": false, "tundra": false}
	for i in 3000:
		var a := i * 0.53
		var r := 80.0 + i * 0.07
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 100 or absf(z) > Terrain.HALF - 100:
			continue
		var bi := Terrain.biome(x, z)
		if want.has(bi) and not want[bi] and Terrain.ground(x, z) > 1:
			want[bi] = true
			centers.append(Vector2(x, z))
	h.ok(want.desierto and want.tundra, "found desert and tundra centres")
	var seen := {}
	var gob_squads := 0
	var bad := 0
	var ticks := 0
	for night in [false, true]:
		w = fresh(night)
		for c in centers:
			w.P.pos = Vector3(c.x, Terrain.ground(c.x, c.y), c.y)
			for t in 150:
				w.ents.clear()
				Mobs.spawn_tick(w)
				ticks += 1
				if w.ents.is_empty():
					continue
				var o0: Dictionary = w.ents[0]
				var x0: float = o0.pos.x
				var z0: float = o0.pos.z
				var dd := JS.hypot(x0 - c.x, z0 - c.y)
				if dd < 45 - 1e-6 or dd > 85 + 1e-6:
					bad += 1
					h.ok(false, "spawn distance 45..85 (%s)" % str(dd))
				if Terrain.ground(x0, z0) < 0.5 or Terrain.slope_at(x0, z0) > 0.7 or JS.hypot(x0, z0) < Terrain.PLAZA + 30:
					bad += 1
					h.ok(false, "spawn point rules (ground>=.5, slope<=.7, r>=56)")
				var bi := Terrain.biome(x0, z0)
				if o0.kind.begins_with("gob_"):
					gob_squads += 1
					var ok: bool = not night and bi != "desierto" and o0.kind == "gob_exp" and w.ents.size() >= 2 and w.ents.size() <= 3
					ok = ok and (w.ents[1].kind == "gob_gue" or w.ents[1].kind == "gob_arq")
					if w.ents.size() == 3:
						ok = ok and w.ents[2].kind == "gob_gue"
					for i in w.ents.size():
						var e: Dictionary = w.ents[i]
						ok = ok and e.lvl == o0.lvl and absf(e.pos.x - (x0 + i * 1.4)) < 1e-4 and absf(e.pos.z - (z0 + i * 0.8)) < 1e-4
					if not ok:
						bad += 1
						h.ok(false, "goblin squad rules (day, not desert, exp + gue|arq + gue?, same lvl, x+i*1.4, z+i*.8)")
					seen["gob_%s" % ("night" if night else "day")] = true
					continue
				var kind: String = o0.kind
				seen["%s_%s_%s" % [kind, bi, "night" if night else "day"]] = true
				seen[kind] = true
				var ok2: bool = _allowed(kind, bi, night)
				for e in w.ents:
					ok2 = ok2 and e.kind == kind
				var n: int = w.ents.size()
				if kind == "lobo" or kind == "ciervo":
					ok2 = ok2 and n >= 1 and n <= 2
					if n == 2:
						ok2 = ok2 and absf(w.ents[1].pos.x - (x0 + 1.6)) < 1e-4 and absf(w.ents[1].pos.z - (z0 + 1)) < 1e-4
				else:
					ok2 = ok2 and n == 1
				if not night and (kind == "espectro" or kind == "arana"):
					ok2 = false
				if not ok2:
					bad += 1
					h.ok(false, "spawn kind %s x%d allowed in %s at %s" % [kind, n, bi, "night" if night else "day"])
	h.eq(bad, 0, "all %d spawn ticks followed the reference rules" % ticks)
	h.ok(gob_squads > 0 and seen.has("gob_day") and not seen.has("gob_night"), "goblin squads spawn by day only (%d)" % gob_squads)
	for k in ["lobo", "jabali", "ciervo", "oso", "espectro", "arana"]: # el escorpión ya no aparece
		h.ok(seen.has(k), "spawnTick produced %s" % k)
	# nearFire(x,z,25): no spawn point within 25 m of a fire
	w = fresh()
	var fp := spot + spot.normalized() * 65.0
	w.fires.append({"x": fp.x, "y": 0.0, "z": fp.y})
	var spawned := 0
	var near_fire := 0
	for t in 300:
		w.ents.clear()
		Mobs.spawn_tick(w)
		if w.ents.size():
			spawned += 1
			if JS.hypot(w.ents[0].pos.x - fp.x, w.ents[0].pos.z - fp.y) < 25:
				near_fire += 1
	h.ok(spawned > 0, "spawns happen with a fire around")
	h.eq(near_fire, 0, "no spawn within 25 m of a fire")


# ---------------------------------------------------------------- bosses
func boss_at(w, kind: String, home_d: float) -> Dictionary:
	var p := at(home_d)
	var o := Mobs.mk_mob(w, kind, p.x, p.y)
	return o


func engage(w, o: Dictionary) -> void:
	Mobs.update_boss(w, o, DT, w.T)


func _alfa(h) -> void:
	var w = fresh()
	var P = w.P
	var o := boss_at(w, "alfa", 20.0)
	h.eq(o.lvl, 4, "alfa level = MOB.lvl 4")
	h.near(float(o.hp), 1100.0, 1e-9, "alfa hp 1100 (bosses ignore level/rarity)")
	engage(w, o)
	h.eq(o.fight, true, "player within 40 m of the lair: fight")
	h.near(float(o.max), 1100.0, 1e-9, "solo fight max hp = round(hp*(1+.6*0))")
	h.near(float(o.atk), 1.5, 1e-9, "fight start atk 1.5")
	h.eq(o.howls, 0, "howls reset")
	h.ok(w.events.any(func(e): return e.k == "roar" and e.n == "Lobo Alfa"), "roar fx with the boss name")
	# leash: a player beyond 40 m from home is not a target
	var w2 = fresh()
	var o2 := boss_at(w2, "alfa", 41.0)
	engage(w2, o2)
	h.eq(o2.fight, false, "player 41 m from the lair: no fight")
	# melee: d < r+2.2 -> 16 (enraged 20), atk 1.2 (.9)
	w = fresh()
	P = w.P
	o = boss_at(w, "alfa", 3.0)
	engage(w, o)
	o.atk = 0.0
	engage(w, o)
	h.near(P.hp, 100.0 - 16.0, 1e-9, "alfa bite 16")
	h.near(float(o.atk), 1.2, 1e-9, "alfa bite cooldown 1.2")
	o.hp = o.max * 0.45
	o.howls = 2
	o.atk = 0.0
	P.hp = 100.0
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.vel = Vector3.ZERO
	o.pos = Vector3(at(3.0).x, o.pos.y, at(3.0).y)
	engage(w, o)
	h.near(P.hp, 100.0 - 20.0, 1e-9, "enraged alfa bite 20")
	h.near(float(o.atk), 0.9, 1e-9, "enraged bite cooldown .9")
	# charge: 7<d<32, ccd<=0 -> wind .6 s -> charge .75 s at 27, 22 damage once, then atk .8
	w = fresh()
	P = w.P
	o = boss_at(w, "alfa", 15.0)
	engage(w, o)
	o.atk = 0.0
	engage(w, o)
	h.eq(o.st, "wind", "alfa winds up a charge at 15 m")
	h.near(float(o.st_t), 0.6, 1e-9, "wind-up .6 s")
	h.near(float(o.ccd), 4.5, 1e-9, "charge cooldown 4.5")
	h.ok(w.events.any(func(e): return e.k == "tele" and is_equal_approx(float(e.r), 2.6)), "charge telegraph r 2.6")
	var frames := 0
	while o.st == "wind" and frames < 100:
		engage(w, o)
		frames += 1
	h.ok(frames >= 35 and frames <= 37, "wind lasts .6 s (%d frames)" % frames)
	h.eq(o.st, "charge", "then charges")
	var top := 0.0
	frames = 0
	while o.st == "charge" and frames < 200:
		engage(w, o)
		top = maxf(top, JS.hypot(o.vx, o.vz))
		frames += 1
	h.ok(frames >= 44 and frames <= 46, "charge lasts .75 s (%d frames)" % frames)
	h.ok(top > 25.0 and top <= 27.0, "charge speed -> 27 (%s)" % str(top))
	h.near(P.hp, 100.0 - 22.0, 1e-9, "charge hits once for 22")
	h.near(float(o.atk), 0.8, 1e-9, "after the charge atk .8")
	# howls at 66 % and 33 %: 2 then 3 angry wolves
	w = fresh()
	o = boss_at(w, "alfa", 20.0)
	engage(w, o)
	o.hp = o.max * 0.6
	engage(w, o)
	var wolves: Array = w.ents.filter(func(e): return e.kind == "lobo")
	h.eq(o.howls, 1, "first howl under 66 %")
	h.eq(wolves.size(), 2, "first howl: 1+1 wolves")
	h.ok(wolves.all(func(e): return e.angry == 40.0), "howl wolves angry 40")
	h.ok(wolves.all(func(e): return absf(JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) - 6) < 0.5), "howl wolves 6 m around")
	h.ok(w.events.any(func(e): return e.k == "howl"), "howl fx")
	engage(w, o)
	h.eq(w.ents.filter(func(e): return e.kind == "lobo").size(), 2, "no second howl above 33 %")
	o.hp = o.max * 0.3
	engage(w, o)
	h.eq(o.howls, 2, "second howl under 33 %")
	h.eq(w.ents.filter(func(e): return e.kind == "lobo").size(), 5, "second howl: 1+2 more wolves")
	o.hp = o.max * 0.1
	engage(w, o)
	h.eq(w.ents.filter(func(e): return e.kind == "lobo").size(), 5, "never more than 2 howls")


func _titan(h) -> void:
	var w = fresh()
	var P = w.P
	var o := boss_at(w, "titan", 6.0)
	engage(w, o)
	o.atk = 0.0
	engage(w, o)
	h.eq(o.st, "slam", "titan slams at d<9")
	h.near(float(o.st_t), 1.1, 1e-9, "slam wind-up 1.1")
	var to := (Vector2(P.pos.x, P.pos.z) - Vector2(o.pos.x, o.pos.z)).normalized()
	h.near(float(o.sx), snappedf(o.pos.x + to.x * 2.5, 0.01), 0.03, "slam centre 2.5 m ahead (x)")
	h.ok(w.events.any(func(e): return e.k == "tele" and is_equal_approx(float(e.r), 9.0) and e.c == "#ff3a1a"), "slam telegraph r 9 #ff3a1a")
	var frames := 0
	while o.st == "slam" and frames < 200:
		engage(w, o)
		frames += 1
	h.ok(frames >= 65 and frames <= 67, "slam lands after 1.1 s (%d)" % frames)
	h.near(P.hp, 100.0 - 28.0, 1e-9, "slam 28 damage within 9 m")
	h.near(float(o.atk), 2.4, 1e-9, "after slam atk 2.4")
	h.ok(w.events.any(func(e): return e.k == "boom" and is_equal_approx(float(e.r), 9.0)), "slam boom r 9")
	# enraged slam
	w = fresh()
	P = w.P
	o = boss_at(w, "titan", 6.0)
	engage(w, o)
	o.hp = o.max * 0.4
	o.atk = 0.0
	engage(w, o)
	h.near(float(o.st_t), 0.8, 1e-9, "enraged slam wind-up .8")
	while o.st == "slam":
		engage(w, o)
	h.near(P.hp, 100.0 - 34.0, 1e-9, "enraged slam 34")
	h.near(float(o.atk), 1.6, 1e-9, "enraged after slam atk 1.6")
	# volley: 9<=d<44 -> 3 orbs (5 enraged), speed 18, 14 dmg, #ff6a2b, atk 3.2 (2.2)
	for enr in [false, true]:
		w = fresh()
		P = w.P
		o = boss_at(w, "titan", 20.0)
		engage(w, o)
		if enr:
			o.hp = o.max * 0.4
		o.atk = 0.0
		engage(w, o)
		var n := 5 if enr else 3
		h.eq(w.orbs.size(), n, "titan volley %d orbs%s" % [n, " (enraged)" if enr else ""])
		h.near(float(o.atk), 2.2 if enr else 3.2, 1e-9, "titan volley cooldown")
		h.near(float(o.pose_t), 0.45 - DT, 1e-9, "titan volley poseT .45 (minus this frame's decay, mundo.html 2114)")
		var all_ok := true
		for ob in w.orbs:
			all_ok = all_ok and ob.c == "#ff6a2b" and is_equal_approx(float(ob.dmg), 14.0) and absf(ob.vel.length() - 18.0) < 1e-3
		h.ok(all_ok, "titan orbs: #ff6a2b, 14 dmg, speed 18")
		if w.orbs.size() == n:
			var mid: Dictionary = w.orbs[(n - 1) / 2]
			var a1: Dictionary = w.orbs[(n - 1) / 2 + 1]
			var ang := Vector2(mid.vel.x, mid.vel.z).angle_to(Vector2(a1.vel.x, a1.vel.z))
			h.near(absf(ang), 0.17, 1e-3, "titan fan step .17 rad")
			h.near(mid.pos.y, o.pos.y + float(o.cy) + 1.4, 0.2, "titan orbs from y+cy+1.4")
	# walks in at 3.6 when d>6
	w = fresh()
	o = boss_at(w, "titan", 20.0)
	engage(w, o)
	o.atk = 100.0
	for i in 120:
		engage(w, o)
	h.near(JS.hypot(o.vx, o.vz), 3.6, 1e-3, "titan walks at 3.6")


func _wyvern(h) -> void:
	var w = fresh()
	var P = w.P
	var o := boss_at(w, "wyvern", 20.0)
	engage(w, o)
	h.eq(o.fight, true, "wyvern engages")
	h.near(float(o.dcd), 4.0 - DT, 1e-9, "dive cooldown starts at 4")
	# volley: 3 orbs speed 22, 16 dmg, #ffe14a, atk 2.6; enraged 5, atk 1.8
	for enr in [false, true]:
		w = fresh()
		o = boss_at(w, "wyvern", 20.0)
		engage(w, o)
		if enr:
			o.hp = o.max * 0.4
		o.atk = 0.0
		o.dcd = 10.0
		engage(w, o)
		var n := 5 if enr else 3
		h.eq(w.orbs.size(), n, "wyvern volley %d orbs" % n)
		h.near(float(o.atk), 1.8 if enr else 2.6, 1e-9, "wyvern volley cooldown")
		var all_ok := true
		for ob in w.orbs:
			all_ok = all_ok and ob.c == "#ffe14a" and is_equal_approx(float(ob.dmg), 16.0) and absf(ob.vel.length() - 22.0) < 1e-3
		h.ok(all_ok, "wyvern orbs: #ffe14a, 16 dmg, speed 22")
		if w.orbs.size() == n:
			var mid: Dictionary = w.orbs[(n - 1) / 2]
			var a1: Dictionary = w.orbs[(n - 1) / 2 + 1]
			h.near(absf(Vector2(mid.vel.x, mid.vel.z).angle_to(Vector2(a1.vel.x, a1.vel.z))), 0.15, 1e-3, "wyvern fan step .15 rad")
	# circling flight height 14+sin(t*.7)*3
	w = fresh()
	o = boss_at(w, "wyvern", 20.0)
	engage(w, o)
	o.atk = 1000.0
	o.dcd = 1000.0
	o.scd = 1000.0 # sin pasada rasante en medio de la medida
	var ys: Array = []
	for i in 900:
		Mobs.update_boss(w, o, DT, 0.0)
		if i >= 300:
			ys.append(float(o.y))
	h.near(float(o.fh), 14.0, 1e-9, "wyvern circles at fh 14+sin(t*.7)*3 (t=0)")
	# la altura se integra en el mundo, con el suelo suavizado y vista adelantada (flyer_roam.gd fly_y): sobre una ladera
	# ronda fh sin copiar los baches ni rozar el suelo (antes era un lerp exacto a fh sobre el suelo de debajo)
	var mean: float = ys.reduce(func(a, b): return a + b, 0.0) / ys.size()
	h.ok(ys.min() > 3.0 and mean > 9.0 and mean < 22.0, "wyvern height rides around fh (media %.1f, mín %.1f)" % [mean, ys.min()])
	# dive: dcd<=0 and d<34 -> aim 1.3 s (fh 18) -> dive 1.1 s -> 30 dmg within 5 m, dcd 9, atk 1.5
	w = fresh()
	P = w.P
	o = boss_at(w, "wyvern", 20.0)
	engage(w, o)
	o.dcd = 0.0
	o.atk = 1000.0
	engage(w, o)
	h.eq(o.st, "aim", "wyvern aims a dive")
	h.near(float(o.st_t), 1.3, 1e-9, "aim 1.3 s")
	h.near(float(o.sx), snappedf(P.pos.x, 0.01), 0.006, "dive target = player x (toFixed 2)")
	h.ok(w.events.any(func(e): return e.k == "tele" and is_equal_approx(float(e.r), 5.0) and is_equal_approx(float(e.d), 1.8)), "dive telegraph r 5, d stT+.5")
	var frames := 0
	while o.st == "aim" and frames < 200:
		engage(w, o)
		frames += 1
	h.ok(frames >= 77 and frames <= 79, "aim lasts 1.3 s (%d)" % frames)
	h.near(float(o.fh), 18.0, 1e-9, "aim height 18")
	h.eq(o.st, "dive", "then dives")
	h.eq(o.pose, 2, "dive pose 2")
	frames = 0
	while o.st == "dive" and frames < 200:
		engage(w, o)
		frames += 1
	h.ok(frames <= 67, "dive ends within 1.1 s (%d)" % frames)
	h.near(P.hp, 100.0 - 30.0, 1e-9, "dive impact 30")
	h.near(float(o.dcd), Fly.WYV_DIVE_CD, 1e-9, "dive cooldown %.1f (más frecuente, flyers.gd)" % Fly.WYV_DIVE_CD)
	h.near(float(o.atk), 1.5, 1e-9, "after dive atk 1.5")
	h.ok(w.events.any(func(e): return e.k == "boom" and is_equal_approx(float(e.r), 5.0) and e.c == "#ffe14a"), "dive boom r 5")
	# enraged dive cooldown 6, aim .9
	w = fresh()
	o = boss_at(w, "wyvern", 20.0)
	engage(w, o)
	o.hp = o.max * 0.4
	o.dcd = 0.0
	o.atk = 1000.0
	engage(w, o)
	h.near(float(o.st_t), 0.9, 1e-9, "enraged aim .9 s")
	while o.st != "walk":
		engage(w, o)
	h.near(float(o.dcd), Fly.WYV_DIVE_CD * 0.75, 1e-9, "enraged dive cooldown %.1f" % (Fly.WYV_DIVE_CD * 0.75))


func _boss_common(h) -> void:
	# no target: walk home at spd, regen 8 %/s, leash radius 34 (wyvern 52)
	var w = fresh()
	var o := boss_at(w, "alfa", 0.0)
	w.P.pos = Vector3(at(-60).x, w.P.pos.y, at(-60).y)
	var H0: Dictionary = o.home
	o.pos = Vector3(H0.x + sdir.x * 40, o.pos.y, H0.z + sdir.y * 40)
	Mobs.update_boss(w, o, DT, 0)
	h.near(JS.hypot(o.pos.x - H0.x, o.pos.z - H0.z), 34.0, 1e-4, "alfa leashed to 34 m from its lair")
	o.hp = 500.0
	for i in 60:
		Mobs.update_boss(w, o, DT, 0)
	h.near(float(o.hp), 500.0 + 1100.0 * 0.08, 1e-6, "out of combat regen 8 %/s")
	for i in 600:
		Mobs.update_boss(w, o, DT, 0)
	h.ok(JS.hypot(o.pos.x - H0.x, o.pos.z - H0.z) <= 2.2, "boss walks back home")
	w = fresh()
	o = boss_at(w, "wyvern", 0.0)
	w.P.pos = Vector3(at(-60).x, w.P.pos.y, at(-60).y)
	H0 = o.home
	o.pos = Vector3(H0.x + 60, o.pos.y, H0.z)
	Mobs.update_boss(w, o, DT, 0)
	h.ok(JS.hypot(o.pos.x - H0.x, o.pos.z - H0.z) > 52.0, "wyvern has no leash: it hunts anywhere (flyer_roam.gd)")
	# fight ends when the player leaves
	w = fresh()
	o = boss_at(w, "titan", 10.0)
	engage(w, o)
	h.eq(o.fight, true, "titan engaged")
	w.P.pos = Vector3(at(60).x, w.P.pos.y, at(60).y)
	engage(w, o)
	h.eq(o.fight, false, "player beyond 40 m of the lair: fight over")
	h.eq(o.st, "walk", "back to walk state")
	# kill -> dead 600 -> respawn at home with full hp
	w = fresh()
	o = boss_at(w, "titan", 10.0)
	Combat.kill(w, o)
	h.eq(o.dead, 600.0, "boss respawns after 600 s")
	o.dead = 0.5
	o.pos = Vector3(o.pos.x + 5, o.pos.y, o.pos.z)
	for i in 31:
		Mobs.update_boss(w, o, DT, 0)
	h.eq(o.dead, 0.0, "boss alive again")
	h.near(float(o.hp), 1600.0, 1e-9, "respawn hp = MOB.hp")
	h.near(o.pos.x, float(o.home.x), 1e-4, "respawn at the lair")


# ---------------------------------------------------------------- golems
func mk_golem(w, p: Vector2) -> Dictionary:
	# fields as mundo.html 744
	var o := {"id": "g0", "kind": "golem", "pos": Vector3(p.x, Terrain.ground(p.x, p.y), p.y), "rot_y": 0.0, "vscale": 1.0,
		"col": "#ffffff", "el": "fuego", "home": {"x": p.x, "z": p.y}, "hp": 140.0, "max": 140.0, "dead": 0.0, "flash": 0.0,
		"kx": 0.0, "kz": 0.0, "vx": 0.0, "vz": 0.0, "vy": 0.0, "y": 0.0, "slow": 0.0, "bar_t": 0.0, "wob": 0.0, "cy": 1.5, "r": 1.26, "mv": 0.0,
		"tame": false, "gone": false, "boss": false, "camp": null, "perch": null, "ridden": false, "owner": null, "angry": 0.0, "xpv": 0,
		"burn": null, "poi": 0, "poi_t": 0.0, "poi_d": 0.0, "b_acc": 0.0, "pose": 0, "lvl": 1, "rar": 0, "gob": false, "sc": 1.0}
	w.ents.append(o)
	return o


func _golems(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mk_golem(w, at(10.0))
	var target := atan2(P.pos.x - o.pos.x, P.pos.z - o.pos.z)
	Mobs.update_golems(w, DT, 0)
	h.near(float(o.rot_y), JS.wrap_a(target) * DT * 3, 1e-6, "golem turns to the player at dt*3")
	o.rot_y = 0.0
	o.slow = 1.0
	Mobs.update_golems(w, DT, 0)
	h.near(float(o.rot_y), JS.wrap_a(target) * DT * 1, 1e-4, "slowed golem turns at dt*1")
	w = fresh()
	o = mk_golem(w, at(19.0))
	Mobs.update_golems(w, DT, 0)
	h.eq(o.rot_y, 0.0, "golem ignores the player beyond 18 m")
	# knockback with exp(-4dt) decay
	o.kx = 10.0
	var x0: float = o.pos.x
	Mobs.update_golems(w, DT, 0)
	h.near(o.pos.x - x0, 10.0 * DT, 1e-4, "golem knockback moves it")
	h.near(float(o.kx), 10.0 * exp(-4 * DT), 1e-9, "golem knockback decays exp(-4dt)")
	# golems never attack, updateMobs skips them
	w = fresh()
	P = w.P
	o = mk_golem(w, at(1.5))
	var p0: Vector3 = o.pos
	step(w, 300)
	h.near(P.hp, 100.0, 1e-9, "golems never attack")
	h.ok(o.pos.distance_to(p0) < 1e-4, "golems stand still")
	# destroyed -> dead 14 s -> back at home with 140 hp
	w = fresh()
	o = mk_golem(w, at(10.0))
	o.pos = Vector3(o.pos.x + 2, o.pos.y, o.pos.z)
	Combat.hurt(w, o, 500)
	h.eq(o.dead, 14.0, "golem destroyed: dead 14")
	h.eq(w.last_msg(), "¡Gólem destruido!", "golem destroyed message")
	h.eq(o.angry, 0.0, "golems never get angry")
	for i in 14 * 60 - 2:
		Mobs.update_golems(w, DT, 0)
	h.ok(o.dead > 0, "still down just before 14 s")
	for i in 4:
		Mobs.update_golems(w, DT, 0)
	h.eq(o.dead, 0.0, "golem back after 14 s")
	h.near(float(o.hp), 140.0, 1e-9, "golem back at 140 hp")
	h.near(o.pos.x, float(o.home.x), 1e-4, "golem back at its spot")
	# spawnTick leaves far golems alone
	w = fresh()
	o = mk_golem(w, Vector2(w.P.pos.x + 200, w.P.pos.z))
	Mobs.spawn_tick(w)
	h.ok(not o.gone and w.ents.has(o), "spawnTick never removes golems")
