## Extra NPC smarts (npc_brains.gd): wounded humanoids drink a potion (a hit spills it), beasts come at the
## player from their own sides, a badly hurt beast backs off once and comes back, townsfolk run from a fight
## and shout for the guards. Headless.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Brains := preload("res://scripts/sim/npc_brains.gd")
const TT := preload("res://tests/test_tactics.gd") # walled camp helpers
const Camps := preload("res://scripts/sim/camps.gd")
const Tactics := preload("res://scripts/sim/tactics.gd")

const DT := 1.0 / 60.0

var spot := Vector2.INF


func run(h) -> void:
	spot = _flat(60)
	h.ok(spot != Vector2.INF, "found a flat meadow spot")
	if spot == Vector2.INF:
		h.finished = true
		return
	_potion_rules(h)
	_potion_in_sim(h)
	_potion_spilled(h)
	_beast_slots(h)
	_beasts_surround(h)
	_beast_backs_off(h)
	_folk_panic(h)
	# round 2
	_ranged_rules(h)
	_ranged_in_sim(h)
	var tt = TT.new()
	tt.spot = tt._flat(80)
	h.ok(tt.spot != Vector2.INF, "found a flat spot for a walled camp")
	if tt.spot != Vector2.INF:
		_sally(h, tt)
		_no_sally_few(h, tt)
		_king_home(h, tt)
	h.finished = true


func _flat(min_d: float) -> Vector2:
	for i in 4000:
		var a := i * 0.37
		var r := min_d + i * 0.35
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 80 or absf(z) > Terrain.HALF - 80:
			continue
		if Terrain.biome(x, z) != "pradera" or Terrain.slope_at(x, z) > 0.2 or Terrain.ground(x, z) < 1.0:
			continue
		var ok := true
		for k in 12:
			var px := x + sin(k * 0.524) * 22
			var pz := z + cos(k * 0.524) * 22
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or absf(Terrain.ground(px, pz) - Terrain.ground(x, z)) > 3.0:
				ok = false
		if ok:
			return Vector2(x, z)
	return Vector2.INF


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.5
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.food = 80.0
	w.P.water = 80.0
	return w


func _mob(w, kind: String, d: float, a: float = 0.0) -> Dictionary:
	var x: float = w.P.pos.x + sin(a) * d
	var z: float = w.P.pos.z + cos(a) * d
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.rot_y = atan2(w.P.pos.x - x, w.P.pos.z - z)
	o.wt = 1000.0
	o.wmove = false
	return o


func _alert(o: Dictionary) -> void:
	o.aw = 1.5
	o.aws = 2
	o.angry = 20.0


func _dist(w, o: Dictionary) -> float:
	return JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)


## An orc that does (want = true) or does not carry a potion.
func _orc(w, d: float, want: bool) -> Dictionary:
	for i in 60:
		var o := _mob(w, "orco", d, i * 0.1)
		if (NpcAI.hrand(o, 71) < Brains.POT_P) == want:
			return o
		Mobs.remove_ent(w, o)
	return {}


func _floater(w, n: String) -> bool:
	for e in w.events:
		if String(e.get("k", "")) == "floater" and String(e.get("n", "")) == n:
			return true
	return false


# ---------------------------------------------------------------- potions
func _potion_rules(h) -> void:
	var w = _world()
	var q: Dictionary = w.plist()[0]
	var o := _orc(w, 6.0, true)
	h.ok(not o.is_empty(), "found an orc with a potion")
	if o.is_empty():
		return
	_alert(o)
	h.eq(Brains.drink(w, o, q, DT), null, "healthy: no potion")
	o.hp = float(o.max) * 0.3
	# toe to toe: not now
	o.pos = Vector3(w.P.pos.x + 1.5, o.pos.y, w.P.pos.z)
	h.eq(Brains.drink(w, o, q, DT), null, "right in the player's face: does not drink yet")
	h.ok(not o.get("pot_used", false), "the potion is kept for later")
	# fleeing but still close: keeps running
	o.pos = Vector3(w.P.pos.x + 5.0, o.pos.y, w.P.pos.z)
	o.flee = 3.0
	h.eq(Brains.drink(w, o, q, DT), null, "fleeing and still close: keeps running")
	o.flee = 0.0
	var r = Brains.drink(w, o, q, DT)
	h.ok(r is Array and Brains.drinking(o), "wounded at 5 m: stops to drink")
	h.ok(_floater(w, "¡Poción!"), "floater ¡Poción! over its head")
	h.ok(w.msgs.any(func(m): return String(m).contains("bebe una poción")), "message: it drinks a potion")
	var hp0: float = o.hp
	var away := 0.0
	var n := 0
	while Brains.drinking(o) and n < 200:
		var s = Brains.drink(w, o, q, DT)
		if s is Array:
			away += float(s[0]) * 1.0 # player is at -x from the orc: backing off is +x
			if n == 10:
				h.ok(float(o.atk) >= 0.3, "no blows while drinking")
		n += 1
	h.near(n * DT, Brains.POT_T, 0.05, "drinks for %.1f s" % Brains.POT_T)
	h.ok(away > 0.0, "backs away while drinking")
	h.near(float(o.hp), hp0 + float(o.max) * Brains.POT_HEAL, 0.01, "healed %d %%" % int(Brains.POT_HEAL * 100))
	o.hp = float(o.max) * 0.2
	h.eq(Brains.drink(w, o, q, DT), null, "one potion per life")
	# one who carries none
	var b := _orc(w, 6.0, false)
	if not b.is_empty():
		_alert(b)
		b.hp = float(b.max) * 0.3
		h.eq(Brains.drink(w, b, q, DT), null, "an orc without a potion fights on")
		h.ok(bool(b.get("pot_used", false)), "and does not check again")


func _potion_in_sim(h) -> void:
	var w = _world()
	w.P.hp = 1e6
	var o := _orc(w, 6.0, true)
	if o.is_empty():
		return
	_alert(o)
	o.hp = float(o.max) * 0.3
	var hp0: float = o.hp
	for i in 120:
		w.sim(DT)
	h.ok(bool(o.get("pot_used", false)), "in the world sim a wounded orc reaches for its potion")
	h.ok(float(o.hp) > hp0 + float(o.max) * 0.3, "and is healed (%.0f → %.0f)" % [hp0, o.hp])


func _potion_spilled(h) -> void:
	var w = _world()
	var q: Dictionary = w.plist()[0]
	var o := _orc(w, 6.0, true)
	if o.is_empty():
		return
	_alert(o)
	o.hp = float(o.max) * 0.3
	Brains.drink(w, o, q, DT)
	Brains.drink(w, o, q, DT)
	Combat.hurt(w, o, 3.0, "", 0.0, 0.0)
	var hp1: float = o.hp
	w.events.clear()
	h.eq(Brains.drink(w, o, q, DT), null, "hit while drinking: back to the fight")
	h.ok(not Brains.drinking(o), "the potion is gone")
	h.ok(_floater(w, "¡Poción derramada!"), "floater ¡Poción derramada!")
	for i in 120:
		Brains.drink(w, o, q, DT)
	h.eq(float(o.hp), hp1, "a spilled potion heals nothing")


# ---------------------------------------------------------------- beasts
func _beast_slots(h) -> void:
	var w = _world()
	var o := _mob(w, "arana", 10.0)
	o.hp = o.max
	# from the spider to the player: straight along -z
	var far: Array = Brains.beast(w, o, 0.0, -10.0, 10.0, 6.0, 2.0, DT)
	var near: Array = Brains.beast(w, o, 0.0, -2.5, 2.5, 6.0, 2.0, DT)
	h.ok(far[3] and near[3], "a healthy beast may bite")
	h.near(float(near[1]), -1.0, 1e-6, "close in: straight at the target")
	var a: float = Brains.slot_angle(w, o)
	var o2 := _mob(w, "arana", 10.0)
	h.ok(absf(Brains.slot_angle(w, o2) - a) > 0.5, "the next beast takes another side (%.2f, %.2f rad)" % [a, o2.sslot])
	if absf(a) > 0.15:
		h.ok(absf(float(far[0])) > 0.05, "farther out: comes in on its own side (slot %.2f rad)" % a)
	h.ok(Brains.is_beast(o) and not Brains.is_beast(_mob(w, "orco", 5.0)), "spiders are beasts, orcs are not")


func _beasts_surround(h) -> void:
	var w = _world()
	w.P.hp = 1e6
	var group: Array = []
	for i in 5:
		var o := _mob(w, "arana", 16.0, 0.03 * i)
		o.angry = 30.0
		o.erase("role")
		group.append(o)
	var spread0 := _spread(w, group)
	for i in 100:
		w.sim(DT)
	var spread1 := _spread(w, group)
	h.ok(spread1 > spread0 + 0.8, "spiders spread around the player as they come (%.2f → %.2f rad)" % [spread0, spread1])
	var closer := 0
	for o in group:
		if _dist(w, o) < 9.0:
			closer += 1
	h.ok(closer >= 4, "and still close in (%d of 5)" % closer)


func _spread(w, group: Array) -> float:
	var lo := INF
	var hi := -INF
	for o in group:
		var b := atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
		lo = minf(lo, b)
		hi = maxf(hi, b)
	return hi - lo


func _beast_backs_off(h) -> void:
	var w = _world()
	var o := _mob(w, "arana", 3.0)
	o.angry = 30.0
	o.erase("role")
	o.hp = float(o.max) * 0.2
	var php: float = w.P.hp
	var d0 := _dist(w, o)
	for i in 90:
		w.sim(DT)
	h.ok(bool(o.get("bk_done", false)), "a badly hurt spider backs off")
	h.ok(_dist(w, o) > d0 + 3.0, "it runs from the player (%.1f → %.1f m)" % [d0, _dist(w, o)])
	h.eq(float(w.P.hp), php, "no bites while backing off")
	var hp1: float = o.hp
	for i in int(Brains.BACK_T * 60.0):
		w.sim(DT)
	h.ok(not o.has("bk_t"), "the retreat ends")
	h.ok(float(o.hp) > hp1, "it licked its wounds (%.0f → %.0f)" % [hp1, o.hp])
	var d1 := _dist(w, o)
	for i in 90:
		w.sim(DT)
	h.ok(_dist(w, o) < d1 - 2.0, "and comes back (%.1f → %.1f m)" % [d1, _dist(w, o)])
	o.hp = float(o.max) * 0.1
	var bk := false
	for i in 30:
		w.sim(DT)
		bk = bk or o.has("bk_t")
	h.ok(not bk, "only once per life")


# ---------------------------------------------------------------- townsfolk
func _folk_panic(h) -> void:
	var w = _world()
	var L := {"x": w.P.pos.x, "z": w.P.pos.z, "r": 40.0}
	var f := _mob(w, "aldeano_colina", 6.0)
	f.folk = true
	f.folk_slot = 0
	f.home = {"x": f.pos.x, "z": f.pos.z}
	h.eq(Brains.folk_panic(w, f, L, DT), null, "a calm player: townsfolk go about their day")
	var g := _mob(w, "guardia_colina", 20.0, PI)
	g.face = 0.0
	# a wolf fighting near the street (angry): the townsperson runs the other way
	var wolf := _mob(w, "lobo", 6.0, PI * 0.5)
	wolf.angry = 10.0
	w.T += 1.0
	var r = Brains.folk_panic(w, f, L, DT)
	h.ok(r is Array and float(r[2]) >= Brains.PANIC_SP, "a fight nearby: they run")
	if r is Array:
		var ax: float = f.pos.x - wolf.pos.x
		var az: float = f.pos.z - wolf.pos.z
		h.ok(float(r[0]) * ax + float(r[1]) * az > 0.0, "away from the fight")
	h.ok(w.msgs.any(func(m): return Brains.SHOUTS.has(String(m))), "they shout for the guards")
	var ga := atan2(wolf.pos.x - g.pos.x, wolf.pos.z - g.pos.z)
	h.near(float(g.face), ga, 0.01, "a nearby guard turns to the fight")
	# the fight ends: still frightened for a while, then calm again
	Mobs.remove_ent(w, wolf)
	w.T += 1.0
	h.ok(Brains.folk_panic(w, f, L, 0.5) is Array, "still frightened just after")
	var calm := false
	for i in 20:
		w.T += 0.5
		if Brains.folk_panic(w, f, L, 0.5) == null:
			calm = true
			break
	h.ok(calm, "calm again after %.0f s" % Brains.PANIC_T)
	# a player swinging a sword counts as a fight too
	f.pan_t = 0.0
	w.P.hurt_t = 0.5
	w.T += 1.0
	h.ok(Brains.folk_panic(w, f, L, DT) is Array, "a player fighting in the street scares them too")
	w.P.hurt_t = 0.0
	# the threat list is cached: no rebuild within THR_T
	var c0 = w.get_meta(Brains.META_THR)
	Brains.threats(w, L)
	h.ok(w.get_meta(Brains.META_THR) == c0, "threat scan cached between refreshes")


# ---------------------------------------------------------------- round 2: ranged spacing
func _ranged_rules(h) -> void:
	var w = _world()
	var q: Dictionary = w.plist()[0]
	var o := _mob(w, "gob_arq", 6.0)
	o.sw = 0.0
	o.rs_dir = 1.0
	h.ok(Brains.is_ranged(o) and not Brains.is_ranged(_mob(w, "gob_gue", 5.0)), "archers are ranged, swordsmen are not")
	var band: Vector2 = Brains.KEEP["arq"]
	var tx: float = (q.pos.x - o.pos.x) / _dist(w, o)
	var tz: float = (q.pos.z - o.pos.z) / _dist(w, o)
	var r: Array = Brains.ranged(w, o, q, DT)
	h.ok(float(r[0]) * tx + float(r[1]) * tz < -0.9 and float(r[2]) > 0.0, "too close (6 m): backs off")
	o.pos = Vector3(w.P.pos.x, o.pos.y, w.P.pos.z + 30.0)
	r = Brains.ranged(w, o, q, DT)
	h.ok(float(r[1]) < -0.9 and float(r[2]) > 0.0, "too far (30 m): comes closer")
	o.pos = Vector3(w.P.pos.x, o.pos.y, w.P.pos.z + (band.x + band.y) * 0.5)
	r = Brains.ranged(w, o, q, DT)
	h.eq(float(r[2]), 0.0, "in its band between shots: stands and aims")
	o.sw = 1.0 # just shot
	r = Brains.ranged(w, o, q, DT)
	h.ok(absf(float(r[1])) < 0.1 and absf(float(r[0])) > 0.9 and float(r[2]) > 0.0, "after a shot: a sidestep")
	var side1: float = signf(float(r[0]))
	o.sw = 0.5
	r = Brains.ranged(w, o, q, Brains.RS_T + 0.05)
	h.eq(float(r[2]), 0.0, "the sidestep is short")
	o.sw = 1.0
	r = Brains.ranged(w, o, q, DT)
	h.ok(signf(float(r[0])) == -side1, "the next shot: the other side")
	o.pos = Vector3(w.P.pos.x, o.pos.y, w.P.pos.z + 3.0)
	o.sw = 0.0
	r = Brains.ranged(w, o, q, DT)
	h.ok(float(r[1]) > 0.9, "right on top of it: runs straight back")
	var c := _mob(w, "gob_cha", 10.0)
	h.ok(Brains.is_ranged(c), "shamans keep their distance too")


func _ranged_in_sim(h) -> void:
	var w = _world()
	var o := _mob(w, "gob_arq", 5.0)
	_alert(o)
	var moved := 0.0
	var last: Vector3 = o.pos
	var side := 0.0
	for i in 240:
		w.P.hp = 1e6
		w.sim(DT)
		moved += o.pos.distance_to(last)
		var ux: float = (w.P.pos.x - o.pos.x) / maxf(_dist(w, o), 0.01)
		var uz: float = (w.P.pos.z - o.pos.z) / maxf(_dist(w, o), 0.01)
		var v: Vector3 = o.pos - last
		side += absf(v.x * -uz + v.z * ux)
		last = o.pos
	h.ok(_dist(w, o) > Brains.KEEP["arq"].x - 1.5, "in the world sim an archer backs off to its range (%.1f m)" % _dist(w, o))
	h.ok(side > 0.5, "and sidesteps after its shots (%.1f m sideways)" % side)


# ---------------------------------------------------------------- round 2: camp sally
func _snipe(tt, w, c: Dictionary, members: Array, frames: int) -> void:
	for i in frames:
		if i % 30 == 0:
			var m: Dictionary = members[0]
			Combat.hurt(w, m, 1.0)
			m.hp = maxf(float(m.hp), float(m.max) * 0.9)
		tt._sim(w, 1)
		Camps.camp_vis(w, DT) # the tactics test world turns the camps tick off: run the gate here


func _sally(h, tt) -> void:
	var w = tt._world()
	var c: Dictionary = tt._camp(w, tt.spot.x, tt.spot.y, 0.0, false)
	tt._place_player(w, c, 0.0, TT.R + 12) # in front of the shut gate, on the ground
	var members: Array = []
	for k in 4:
		members.append(tt._mob(w, c, "gob_gue", c.x + (k - 1.5) * 2.0, c.z - 2.0))
	h.ok(float(c.gate) > 0.6, "the gate starts shut")
	var opened := false
	var out := false
	for k in 20:
		_snipe(tt, w, c, members, 30)
		opened = opened or float(c.gate) < 0.6
		for m in members:
			if JS.hypot(m.pos.x - c.x, m.pos.z - c.z) > TT.R + 1.5:
				out = true
		if out:
			break
	h.ok(w.msgs.has(Brains.SALLY_MSG), "«%s»" % Brains.SALLY_MSG)
	h.ok(opened, "the camp opens its gate")
	h.ok(out, "and its warriors charge out")
	h.ok(Brains.sallying(w, c), "the sally lasts a while")


func _no_sally_few(h, tt) -> void:
	var w = tt._world()
	var c: Dictionary = tt._camp(w, tt.spot.x, tt.spot.y, 0.0, false)
	tt._place_player(w, c, 0.0, TT.R + 12)
	var members: Array = []
	for k in 2:
		members.append(tt._mob(w, c, "gob_gue", c.x + k * 2.0, c.z - 2.0))
	_snipe(tt, w, c, members, 240)
	h.ok(not w.msgs.has(Brains.SALLY_MSG) and float(c.gate) > 0.6, "two warriors do not open the gate for a sniper")
	# a sniper up on a rock: the gate would not help
	for k in 3:
		members.append(tt._mob(w, c, "gob_gue", c.x - k * 2.0, c.z - 4.0))
	w.P.pos.y += 2.6
	h.ok(not Brains.sally(w, c, members, w.plist()[0], true, true, 1), "no sally against a player on a rock")


# ---------------------------------------------------------------- round 2: leaders keep to their hall
func _king_home(h, tt) -> void:
	var w = tt._world()
	var c: Dictionary = tt._camp(w, tt.spot.x, tt.spot.y, 0.0, false)
	c.king_out = true
	tt._place_player(w, c, PI, TT.R + 10) # behind the wall: out of reach
	var k: Dictionary = tt._mob(w, c, "gob_rey", float(c.hall.x), float(c.hall.z))
	k.king = true
	var far := 0.0
	for i in 480:
		tt._sim(w, 1)
		if i > 30:
			far = maxf(far, JS.hypot(k.pos.x - float(c.hall.x), k.pos.z - float(c.hall.z)))
	h.ok(far < 2.5, "a leader who cannot reach the player stays in its hall (%.1f m away at most)" % far)
	k.pos = Vector3(float(c.hall.x) + 6.0, k.pos.y, float(c.hall.z))
	var r = Brains.king_hold(k, w.plist()[0])
	h.ok(r is Array and float(r[0]) < -0.9, "pushed out of the hall: walks back")
	h.eq(Brains.king_hold(tt._mob(w, c, "gob_gue", c.x, c.z), w.plist()[0]), null, "a warrior is not held at home")
