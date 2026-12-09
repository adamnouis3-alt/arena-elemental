## Smarter armed NPCs (npc_ai.gd), knockout / drag / cells (capture.gd), dismemberment (dismember.gd) and
## perception / sneaking (npc_ai.gd perceive). Headless; the scene parts (poses, cage, gib meshes) are only
## checked for existing / not crashing elsewhere.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const DuelAI := preload("res://scripts/sim/duel_ai.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Capture := preload("res://scripts/sim/capture.gd")
const Dismember := preload("res://scripts/sim/dismember.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Coop := preload("res://scripts/net/coop.gd")

const DT := 1.0 / 60.0

var spot := Vector2.INF


func run(h) -> void:
	spot = _flat(60)
	h.ok(spot != Vector2.INF, "found a flat meadow spot")
	if spot == Vector2.INF:
		h.finished = true
		return
	_kinds(h)
	_circling(h)
	_surround(h) # a group takes places around the player and takes turns; a wound steps one back
	_telegraph_parry(h)
	_guard_and_kick(h)
	_morale(h)
	_flee(h)
	_horn(h)
	_folk(h)
	_knockout_drag(h)
	_drag_through_gate(h) # walled camp: the drag used to push the palisade and never arrive
	_cells(h)
	_animals_caged(h)
	_hunt_stays(h) # an orc hunting a deer does not drop it just because the player is in sight
	_capture_net(h)
	_sever_rules(h)
	_sever_effects(h)
	_gibs(h)
	_perception(h)
	_investigate(h)
	_sneak_attack(h)
	_alert_spread(h)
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


## A mob `d` m from the player along angle `a`, facing the player (or away).
func _mob(w, kind: String, d: float, a: float = 0.0, facing := true) -> Dictionary:
	var x: float = w.P.pos.x + sin(a) * d
	var z: float = w.P.pos.z + cos(a) * d
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.rot_y = atan2(w.P.pos.x - x, w.P.pos.z - z) + (0.0 if facing else PI)
	o.wt = 1000.0
	o.wmove = false
	return o


func _alert(o: Dictionary) -> void:
	o.aw = 1.5
	o.aws = 2
	o.angry = 5.0


func _dist(w, o: Dictionary) -> float:
	return JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)


## A fake orc settlement (camps-like dictionary) at (x, z).
func _camp(w, x: float, z: float, civ := "orco") -> Dictionary:
	var c := {"i": w.camps.size(), "civ": civ, "art": "el", "n": "Campamento de prueba", "R": 20.0, "ga": 0.0, "alarm": 0.0,
		"seen": 0.0, "pop": true, "king_out": false, "cd": 0.0, "rt": 0.0, "gate": 0.0, "gcols": [], "lvl": 5,
		"x": x, "z": z, "h": Terrain.ground(x, z), "hall": {"x": x, "z": z}, "towers": []}
	w.camps.append(c)
	w.set("_camps", null) # no camp population / clearing in these tests (raise_alarm still works)
	return c


func _sim(w, n: int) -> void:
	for i in n:
		w.sim(DT)


# ---------------------------------------------------------------- kinds
func _kinds(h) -> void:
	h.eq(NpcAI.faction("orco"), "orco", "orco: faction orco")
	h.eq(NpcAI.role("orco_jefe"), "rey", "orco_jefe leads")
	h.eq(NpcAI.faction("gob_gue"), "gob", "goblins: faction gob")
	h.eq(NpcAI.faction("elfo_gue"), "elfo", "elves: faction elfo")
	h.eq(NpcAI.faction("caballero_espectral"), "torre", "tower guards: faction torre")
	for k in ["lobo", "jabali", "oso", "ciervo", "golem", "alfa"]:
		h.ok(not NpcAI.is_humanoid(k), "%s is not driven by npc_ai" % k)
	h.ok(NpcAI.is_melee("delfo_esc") and not NpcAI.is_melee("elfo_arq"), "melee roles: esc yes, arq no")
	h.ok(Duel.is_duelist({"kind": "enano_gue"}) and not Duel.is_duelist({"kind": "elfo_arq"}), "race swordsmen duel, archers do not")
	h.eq(DuelAI.npc_weapon("enano_exp"), "daga", "scouts duel with a dagger")


# ---------------------------------------------------------------- 1. spacing (the duel itself: test_melee.gd)
func _circling(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 5.0)
	_alert(o)
	var dmin := 99.0
	var a0 := atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
	var turn := 0.0
	var prev := a0
	for i in 300:
		w.P.hp = 100.0
		w.sim(DT)
		dmin = minf(dmin, _dist(w, o))
		var a1 := atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
		turn += absf(JS.wrap_a(a1 - prev))
		prev = a1
	h.ok(dmin > float(o.r) * 0.7 + 0.45 + 0.3, "orc keeps its distance instead of bumping in (min %.2f m)" % dmin)
	h.ok(turn > 0.1, "orc moves around the player, not only in and out (%.2f rad)" % turn)
	h.ok(o.has("ml"), "the orc fights through duel_ai")
	# animals unchanged: a wolf runs straight in
	var w2 = _world()
	var l := _mob(w2, "lobo", 5.0)
	l.angry = 5.0
	l.atk = 50.0
	var d0 := _dist(w2, l)
	_sim(w2, 60)
	h.ok(_dist(w2, l) < d0 - 2.5, "wolf still charges straight in (%.2f → %.2f)" % [d0, _dist(w2, l)])
	h.ok(not l.has("stance") and not l.has("aws") and not l.has("ml"), "wolf gets no npc_ai / duel state")
	# a group spreads around the player instead of stacking
	var w3 = _world()
	var g: Array = []
	for i in 3:
		var e := _mob(w3, "orco", 6.0, 0.15 * i)
		_alert(e)
		g.append(e)
	var sep := 99.0
	for f in 300:
		w3.P.hp = 100.0
		w3.sim(DT)
		if f > 150:
			for i in 3:
				for j in range(i + 1, 3):
					sep = minf(sep, JS.hypot(g[i].pos.x - g[j].pos.x, g[i].pos.z - g[j].pos.z))
	h.ok(sep > 0.9, "a group keeps spacing (closest pair %.2f m)" % sep)


## Bearings around the player, as one number: TAU minus the biggest empty gap.
func _span(w, g: Array) -> float:
	var angs: Array = []
	for e in g:
		angs.append(atan2(e.pos.x - w.P.pos.x, e.pos.z - w.P.pos.z))
	angs.sort()
	var n: int = angs.size()
	var max_gap := 0.0
	for i in n:
		var a0: float = float(angs[i])
		var a1: float = float(angs[0]) + TAU if i + 1 == n else float(angs[i + 1])
		max_gap = maxf(max_gap, a1 - a0)
	return TAU - max_gap


# ---------------------------------------------------------------- surround, turns, step back when hurt
func _surround(h) -> void:
	var w = _world()
	var g: Array = []
	for i in 4:
		var e := _mob(w, "orco", 7.0 + float(i) * 0.35, 0.04 * float(i))
		_alert(e)
		e.nofl = 99.0
		g.append(e)
	var span0 := _span(w, g)
	for f in 360:
		w.P.hp = 100.0
		w.sim(DT)
	var span1 := _span(w, g)
	h.ok(span1 > span0 + 1.2, "four orcs spread around the player (%.2f → %.2f rad)" % [span0, span1])
	var sep := 99.0
	for i in 4:
		for j in range(i + 1, 4):
			sep = minf(sep, JS.hypot(g[i].pos.x - g[j].pos.x, g[i].pos.z - g[j].pos.z))
	h.ok(sep > 1.2, "they do not stack on one spot (closest pair %.2f m)" % sep)
	# equal distances used to let every one of them swing; rank breaks the tie
	var w2 = _world()
	var tgt := {"id": "hero", "pos": w2.P.pos}
	var crew: Array = []
	for i in 4:
		var e2 := _mob(w2, "orco", 2.4, float(i) * TAU / 4.0)
		_alert(e2)
		e2.nofl = 99.0
		var m: Dictionary = DuelAI.st(e2)
		m.tk = "hero"
		m.pct = 0.0
		crew.append(e2)
	for stance in ["even", "cau", "agr"]:
		var pressing := 0
		for e3 in crew:
			e3.stance = stance
			e3.ml.pct = 0.0
			e3.hp = float(e3.max)
			DuelAI._pressing(w2, e3, tgt, 0.05)
		for e4 in crew:
			if not bool(e4.ml.wait):
				pressing += 1
		var want := 2 if stance == "even" else (1 if stance == "cau" else 3)
		h.eq(pressing, want, "%s: %d press, the rest wait" % [stance, want])
	crew[0].hp = float(crew[0].max) * 0.32
	crew[0].yhp = crew[0].hp # already wounded: this checks the turn, not the step-back
	for e5 in crew:
		e5.stance = "even"
		e5.ml.pct = 0.0
		DuelAI._pressing(w2, e5, tgt, 0.05)
	h.ok(bool(crew[0].ml.wait), "a wounded fighter gives the turn to someone still fresh")
	# one solid hit, not a rout: he steps back and says so
	var w3 = _world()
	var o := _mob(w3, "orco", 2.6)
	_alert(o)
	o.nofl = 99.0
	for i in 20:
		w3.P.hp = 100.0
		w3.sim(DT)
	var d0 := _dist(w3, o)
	o.hp = float(o.max) * 0.42
	for i in 45:
		w3.P.hp = 100.0
		w3.sim(DT)
	h.ok(float(o.get("flee", 0.0)) <= 0.0, "a solid hit is not a rout")
	h.ok(_dist(w3, o) > d0 + 0.55, "the wounded orc steps back (%.2f → %.2f m)" % [d0, _dist(w3, o)])
	var said := false
	for ev in w3.events:
		if String(ev.get("k", "")) == "floater" and String(ev.get("n", "")) == "¡Retrocede!":
			said = true
	h.ok(said, "«¡Retrocede!»")


# ---------------------------------------------------------------- telegraph + parry
func _telegraph_parry(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 4.0)
	_alert(o)
	var hp0: float = w.P.hp
	var saw_wind := false
	var stunned := false
	for i in 900:
		w.P.yaw = atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) # facing the orc (the guard covers the front)
		w.input.guard = w.P.grd
		w.sim(DT)
		if float(o.get("wind", 0.0)) > 0:
			saw_wind = true
			if not w.P.grd and float(o.wind) < 0.25 and w.P.grd_lock <= 0:
				w.input.guard = true
				Duel.raise_guard(w)
		if Duel.is_stunned(o):
			stunned = true
			break
	h.ok(saw_wind, "the blow comes with a readable wind-up (o.wind)")
	h.ok(stunned, "parrying the telegraphed blow staggers the orc")
	h.eq(w.P.hp, hp0, "parried: no damage")


# ---------------------------------------------------------------- guard + kick
func _guard_and_kick(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 1.3)
	_alert(o)
	var m: Dictionary = DuelAI.st(o)
	m.g = true
	m.gt = 0.2
	h.ok(Duel.mob_guarding(o, w.P.pos), "orc with its guard up blocks a frontal blow")
	h.ok(NpcAI.guard_up(o), "guard_up reads the duel guard")
	var r: Dictionary = Duel.player_strike(w, o, {"big": false, "p": w.P.pos, "f": 0.0, "dmg_est": 10.0})
	h.near(float(r.d), 0.0, 1e-9, "parried swing: no damage")
	h.ok(r.get("stop", false), "the blade is stopped")
	m.g = false
	h.ok(not Duel.mob_guarding(o, w.P.pos), "guard down: no block")
	m.g = true
	m.gt = 0.2
	w.P.face = atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
	Duel.kick_hit(w)
	h.ok(Duel.is_stunned(o), "the kick smashes the orc's guard: it reels")
	h.ok(not Duel.mob_guarding(o, w.P.pos), "no guard while reeling")
	h.ok(not NpcAI.guard_up(o), "af guard bit off while reeling")


# ---------------------------------------------------------------- morale
func _morale(h) -> void:
	var w = _world()
	var g: Array = []
	for i in 4:
		var e := _mob(w, "orco", 6.0, i * 1.2)
		_alert(e)
		g.append(e)
	NpcAI._decide(w, g[0], w.plist()[0])
	h.eq(String(g[0].stance), "agr", "4 orcs vs 1 player: aggressive")
	var w2 = _world()
	var o := _mob(w2, "orco", 6.0)
	_alert(o)
	o.nofl = 99.0 # no flight here: just the stance
	for i in 2:
		var p := Mobs.mk_mob(w2, "lobo", w2.P.pos.x + 1 + i, w2.P.pos.z, null, {"lvl": 5, "rar": 0})
		Pets.tame_ent(w2, p, "host")
	NpcAI._decide(w2, o, w2.plist()[0])
	h.eq(String(o.stance), "cau", "1 orc vs player + 2 pets: cautious")
	# the stance shapes the duel profile: cautious parries more, aggressive attacks more
	var pa: Dictionary = DuelAI.profile(g[0])
	var pc: Dictionary = DuelAI.profile(o)
	h.ok(float(pc.parry) > float(pa.parry) and float(pa.aggr) > float(pc.aggr), "cautious guards more, aggressive presses more")


# ---------------------------------------------------------------- fleeing + rally
func _flee(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 5.0)
	_alert(o)
	o.hp = float(o.max) * 0.2
	var ally := _mob(w, "orco", 38.0, PI)
	ally.angry = 0.0
	NpcAI._decide(w, o, w.plist()[0])
	h.ok(float(o.get("flee", 0.0)) > 0, "a badly hurt, outnumbered orc flees")
	var d0 := _dist(w, o)
	_sim(w, 90)
	h.ok(_dist(w, o) > d0 + 3.0, "the fleeing orc runs away (%.1f → %.1f m)" % [d0, _dist(w, o)])
	h.ok((int(o.af) & NpcAI.AF_FLEE) != 0, "af flee bit")
	var n := NpcAI.rally(w, o)
	h.ok(n >= 1 and float(ally.angry) > 0 and ally.get("help") != null, "after fleeing it comes back with help (%d allies)" % n)
	h.ok(float(o.nofl) > 0 and float(o.flee) <= 0, "rallied: back in the fight, no new flight for a while")
	# leaders never flee
	var j := _mob(w, "orco_jefe", 5.0, 2.0)
	_alert(j)
	j.hp = float(j.max) * 0.1
	NpcAI._decide(w, j, w.plist()[0])
	h.ok(float(j.get("flee", 0.0)) <= 0, "an orco jefe never flees")


# ---------------------------------------------------------------- horn
func _horn(h) -> void:
	var w = _world()
	var c := _camp(w, w.P.pos.x + 60, w.P.pos.z)
	var j := _mob(w, "orco_jefe", 5.0)
	_alert(j)
	j.hp = float(j.max) * 0.4
	var near := _mob(w, "orco", 50.0, PI)
	var far := _mob(w, "orco", 110.0, PI)
	near.angry = 0.0
	far.angry = 0.0
	var elf := _mob(w, "elfo_gue", 40.0, PI)
	elf.angry = 0.0
	h.ok(NpcAI.can_horn(w, j), "the jefe carries a horn")
	NpcAI._decide(w, j, w.plist()[0])
	h.ok(float(j.horn_cd) > 0, "hurt jefe blows its horn")
	h.ok(float(near.angry) > 0 and near.get("help") != null, "an orc 50 m away answers the horn")
	h.eq(float(far.angry), 0.0, "an orc 110 m away does not hear it")
	h.eq(float(elf.angry), 0.0, "other factions ignore the horn")
	h.ok(w.msgs.has(NpcAI.HORN_MSG), "«¡Suena un cuerno de guerra!»")
	var ev := false
	for e in w.events:
		if e.k == "horn":
			ev = true
	h.ok(ev, "horn fx event")
	h.ok(float(c.alarm) >= 40, "the orc settlement raises its alarm (gates close)")
	h.ok(Coop.BFX_KINDS.has("horn"), "co-op clients get the horn as bfx")
	h.ok(not NpcAI.can_horn(w, j), "horn cooldown")
	j.horn_cd = 0.0
	h.ok(not NpcAI.can_horn(w, j), "faction cooldown")
	w.T += NpcAI.HORN_FCD + 1
	h.ok(NpcAI.can_horn(w, j), "horn again after the cooldowns")
	# without a leader the first orc in the fight takes the horn, a second one does not
	var w2 = _world()
	var a := _mob(w2, "orco", 5.0)
	var b := _mob(w2, "orco", 5.0, 1.0)
	h.ok(NpcAI.can_horn(w2, a), "first orc becomes the horn-bearer")
	h.ok(not NpcAI.can_horn(w2, b), "second orc nearby has no horn")


# ---------------------------------------------------------------- folk
func _folk(h) -> void:
	var w = _world()
	var o := _mob(w, "enano_gue", 2.0)
	o.folk = true
	o.angry = 5.0
	var hp0: float = w.P.hp
	_sim(w, 180)
	h.ok(not NpcAI.drives(o), "townsfolk are not driven by npc_ai")
	h.eq(w.P.hp, hp0, "townsfolk stay peaceful")


# ---------------------------------------------------------------- knockout + drag
func _knockout_drag(h) -> void:
	var w = _world()
	var c := _camp(w, w.P.pos.x + 40, w.P.pos.z + 10)
	w.P.hp = 10.0
	var ko := false
	var o = null
	for i in 12:
		var e := _mob(w, "orco", 1.5, i * 0.5)
		e.stance = "agr"
		if Capture.mob_strike(w, e, w.plist()[0], 20.0, 0, 1) == "ko":
			ko = true
			o = e
			break
	h.ok(ko, "a blow that would kill knocks the player out instead (some orc rolls it)")
	h.near(w.P.hp, 10.0, 1e-9, "knocked out: no damage taken")
	h.ok(w.P.dead <= 0, "not dead")
	h.eq(String(w.P.cap), "drag", "the knocker drags the player")
	h.ok(not w.plist()[0].alive, "a captive is not a target")
	if o == null:
		return
	var cell := Capture.cell_for(w, Capture.home_for(w, o))
	var d0 := JS.hypot(o.pos.x - float(cell.x), o.pos.z - float(cell.z))
	_sim(w, 120)
	var d1 := JS.hypot(o.pos.x - float(cell.x), o.pos.z - float(cell.z))
	h.ok(d1 < d0 - 3.0, "the captor walks home (%.1f → %.1f m)" % [d0, d1])
	h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) < 2.2, "the sleeper is dragged behind it")
	h.ok((int(o.af) & NpcAI.AF_CARRY) != 0, "af carry bit")
	# an orc carries a player across its shoulders (orc_rig.gd clip carry), not along the ground
	h.ok(bool(o.get("cshl", false)) and (int(o.af) & NpcAI.AF_SHOULDER) != 0, "an orc shoulders the player")
	h.near(w.P.pos.y - o.pos.y, Capture.SHOULDER_Y * float(o.get("vscale", 1.0)), 0.05, "the player rides at shoulder height")
	h.ok(Capture.shoulder_of(w, w.P.pos) == o, "shoulder_of finds the carrier")
	Combat.attack(w, false)
	h.ok(w.P.atk == null, "no attacking while knocked out")
	# the captor dies: the sleeper drops there
	o.hp = 0.0
	Combat.kill(w, o)
	_sim(w, 2)
	var p0: Vector3 = w.P.pos
	_sim(w, 30)
	h.eq(String(w.P.cap), "ko", "captor killed: dropped, still asleep")
	h.ok(w.P.pos.distance_to(p0) < 0.05, "dropped where it was")
	h.near(w.P.pos.y, w.ground_at(w.P.pos.x, w.P.pos.z, w.P.pos.y + 0.5), 0.05, "dropped off the shoulders onto the ground")
	# wakes after the knockout time
	var r = Capture.rec_of(w, "me")
	r.ko = 0.1
	_sim(w, 12)
	h.eq(String(w.P.cap), "", "wakes up when the knockout wears off")
	h.ok(c.has("alarm"), "camp untouched")


# ---------------------------------------------------------------- drag around a shut gate
## The captor used to steer in a straight line, so a palisade (and the gate the alarm shuts) stopped the
## drag forever. The camp grid must route them out through the gate and around an inner wall; the gate
## stays open while they carry and shuts again after the captive is in the cell.
func _drag_through_gate(h) -> void:
	var w = _world()
	w._camps = load("res://scripts/sim/camps.gd") # camp_vis would shut the gate; the drag has to hold it
	w.mob_pace = 1.0
	w.fauna = false
	var R := 12.0
	var c := _ring_camp(w, w.P.pos.x, w.P.pos.z, R)
	var ox: float = c.x + (R + 7.0)
	var oz: float = c.z
	h.ok(w.cols.blocked(c.x, c.z - R, 0.2), "palisade blocks the straight line home")
	h.ok(w.cols.blocked(c.x, c.z + R * 0.35, 0.2), "an inner wall blocks the line from the gate to the cell")
	h.ok(not w.cols.blocked(ox, oz, 0.6), "captor starts in the open")
	var o := _mob(w, "orco", 1.0)
	var y: float = Terrain.ground(ox, oz)
	o.pos = Vector3(ox, y, oz)
	o.camp = c.i
	o.home = {"x": ox, "z": oz}
	w.P.pos = o.pos
	w.P.hp = 200.0
	var home = Capture.home_for(w, o)
	h.ok(home != null, "the orc has this camp as a home")
	if home == null:
		return
	Capture.knock_out(w, "p", "me", o, home, 80.0)
	h.eq(String(w.P.cap), "drag", "the drag starts outside the wall")
	var gmin := 1e9
	var gap_z: float = c.z + R * 0.35
	var gap := Vector2(c.x - 7.0, gap_z)
	var gmin_gap := 1e9
	var shut := 0
	var arrived := false
	for i in 1600: # 26 s at 60 Hz: around the ring, through the gate, around the inner wall
		c.alarm = 80.0
		c.rt = 1.0e6
		c.seen = 0.0
		if i > 0 and String(w.P.cap) == "drag":
			for g in c.gcols:
				if not bool(g.off):
					shut += 1
		_sim(w, 1)
		gmin = minf(gmin, JS.hypot(o.pos.x - c.gate_pos.x, o.pos.z - c.gate_pos.z))
		gmin_gap = minf(gmin_gap, JS.hypot(o.pos.x - gap.x, o.pos.z - gap.y))
		if String(w.P.cap) == "jail":
			arrived = true
			break
	h.ok(arrived, "captor reaches the cell (gate %.1f m, gap %.1f m, cap %s)" % [gmin, gmin_gap, String(w.P.cap)])
	h.ok(gmin < 3.5, "the drag goes through the gate, not the palisade (closest %.1f m)" % gmin)
	h.ok(gmin_gap < 3.5, "inside, the path takes the side gap (closest %.1f m)" % gmin_gap)
	h.eq(shut, 0, "the gate stays open the whole drag even though the alarm would shut it")
	var closed := false
	for i in 90:
		c.alarm = 80.0
		c.rt = 1.0e6
		c.seen = 0.0
		_sim(w, 1)
		if not bool(c.gcols[0].off):
			closed = true
			break
	h.ok(closed, "after the captive is jailed the gate shuts again")


## Ring, gate and one inner wall with a gap on the west side. Gate starts shut.
func _ring_camp(w, x: float, z: float, R: float) -> Dictionary:
	var cols = w.cols
	var ga := 0.0
	var gw := 4.8 / R
	var a := 0.0
	while a < TAU:
		if absf(JS.wrap_a(a - ga)) >= gw / 2.0:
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
		var g: Dictionary = cols.add_col(gx + tx * k * 1.25, gz + tz * k * 1.25, 0.75)
		g.off = false
		gcols.append(g)
		k += 1.0
	# inner wall between the gate and the cell, open only on the west
	var bz: float = z + R * 0.35
	var bx: float = x - 3.0
	while bx <= x + R:
		cols.add_col(bx, bz, 0.55)
		bx += 0.9
	var c := {"i": w.camps.size(), "civ": "orco", "art": "el", "n": "Campamento de prueba", "R": R, "ga": ga,
		"alarm": 80.0, "seen": 0.0, "pop": true, "king_out": false, "cd": 0.0, "rt": 1.0e6, "gate": 1.0,
		"gcols": gcols, "lvl": 5, "x": x, "z": z, "h": Terrain.ground(x, z), "hall": {"x": x, "z": z},
		"towers": [], "gate_pos": {"x": gx, "z": gz}, "cleared": false}
	w.camps.append(c)
	return c


# ---------------------------------------------------------------- cells
func _cells(h) -> void:
	var w = _world()
	var home := {"key": "test", "x": w.P.pos.x + 4, "z": w.P.pos.z, "camp": -1}
	var cell := Capture.cell_for(w, home)
	var r := Capture.knock_out(w, "p", "me", null, home, 25.0)
	Capture.jail(w, r, cell)
	h.eq(String(w.P.cap), "jail", "jailed: awake inside the cell")
	h.ok(w.P.pos.distance_to(Vector3(cell.x, cell.y, cell.z)) < 0.1, "put in the cell")
	h.eq(w.last_msg(), Capture.MSG_JAIL, "jail message")
	w.input.fw = 1.0
	_sim(w, 150)
	w.input.fw = 0.0
	h.ok(JS.hypot(w.P.pos.x - float(cell.x), w.P.pos.z - float(cell.z)) < Capture.CELL_R, "the bars stop the player")
	# in the cell they leave you alone; forcing the door makes you a target again
	var hp0: float = w.P.hp
	w.P.esc_t = 0.0
	Combat.hit_player(w, w.plist()[0], 10.0, 0.0, 0.0)
	h.near(w.P.hp, hp0, 1e-9, "jailed and quiet: not hurt")
	h.ok(not w.plist()[0].alive, "jailed and quiet: not a target")
	w.P.esc_t = 0.5
	h.ok(w.plist()[0].alive, "forcing the door: a target again")
	Combat.hit_player(w, w.plist()[0], 10.0, 0.0, 0.0)
	h.ok(w.P.hp < hp0, "forcing the door: they can hurt you")
	w.P.hp = hp0
	w.P.esc_t = 0.0
	# escape: hold E at the door
	w.P.pos = Vector3(cell.x, cell.y, cell.z)
	w.P.vel = Vector3.ZERO
	w.input.use = true
	_sim(w, int((Capture.ESC_T - 1.0) / DT))
	h.eq(String(w.P.cap), "jail", "not out before ESC_T s")
	h.ok(Capture.esc_progress(w) > 0.5, "forcing progress shown")
	_sim(w, int(1.5 / DT))
	w.input.use = false
	h.eq(String(w.P.cap), "", "door forced: free")
	h.ok(cell.open, "the door is open")
	h.ok(bool(cell.door[0].off), "door colliders off")
	# timeout release
	var w2 = _world()
	var home2 := {"key": "t2", "x": w2.P.pos.x + 4, "z": w2.P.pos.z, "camp": -1}
	var cell2 := Capture.cell_for(w2, home2)
	var r2 := Capture.knock_out(w2, "p", "me", null, home2, 25.0)
	Capture.jail(w2, r2, cell2)
	r2.jt = 0.3
	_sim(w2, 30)
	h.eq(String(w2.P.cap), "", "released after JAIL_T s")
	h.ok(w2.msgs.has("Encuentras un hueco entre los barrotes y escapas"), "escape message")
	# killing the jailer opens it
	var w3 = _world()
	var home3 := {"key": "t3", "x": w3.P.pos.x + 4, "z": w3.P.pos.z, "camp": -1}
	var cell3 := Capture.cell_for(w3, home3)
	var j := _mob(w3, "orco", 9.0, PI)
	var r3 := Capture.knock_out(w3, "p", "me", j, home3, 25.0)
	Capture.jail(w3, r3, cell3)
	h.eq(String(cell3.jailer), String(j.id), "the captor is the jailer")
	Mobs.remove_ent(w3, j)
	_sim(w3, 2)
	h.eq(String(w3.P.cap), "", "jailer dead: the cell opens")


func _animals_caged(h) -> void:
	var w = _world()
	var home := {"key": "zoo", "x": w.P.pos.x + 6, "z": w.P.pos.z, "camp": -1}
	var cell := Capture.cell_for(w, home)
	var wolf := _mob(w, "lobo", 12.0, PI)
	var r := Capture.knock_out(w, "m", String(wolf.id), null, home, 25.0)
	h.eq(String(wolf.cap), "ko", "wolf knocked out")
	h.ok((int(wolf.af) & NpcAI.AF_SLEEP) != 0, "af sleep bit")
	Capture.jail(w, r, cell)
	h.eq(String(wolf.cap), "jail", "wolf caged")
	_sim(w, 120)
	h.eq(String(wolf.cap), "jail", "caged animals stay caged")
	h.ok(JS.hypot(wolf.pos.x - float(cell.x), wolf.pos.z - float(cell.z)) < Capture.CELL_R, "inside the cage")
	# the player opens it from outside
	var dp := Capture.door_pos(cell)
	var out := Vector2(dp.x - float(cell.x), dp.y - float(cell.z)).normalized()
	w.P.pos = Vector3(dp.x + out.x * 0.9, w.ground_at(dp.x + out.x * 0.9, dp.y + out.y * 0.9, w.P.pos.y + 1), dp.y + out.y * 0.9)
	h.eq(Capture.door_prompt(w), "Mantén E: abrir la celda", "prompt at an occupied cell")
	w.input.use = true
	_sim(w, int((Capture.RESCUE_T + 0.3) / DT))
	w.input.use = false
	h.eq(String(wolf.cap), "", "freed")
	h.ok(wolf.get("grat", false), "the freed animal is grateful")
	wolf.hp = wolf.max
	w.P.pos = Vector3(wolf.pos.x + 1, wolf.pos.y, wolf.pos.z)
	h.ok(Pets.find_tame_target(w) == wolf, "grateful animals can be tamed at full hp")
	# hunting: an orc knocks a wolf out and drags it home
	var w2 = _world()
	_camp(w2, w2.P.pos.x + 300, w2.P.pos.z)
	w2.P.pos.x += 200 # far from the hunt
	var o := Mobs.mk_mob(w2, "orco", spot.x, spot.y, null, {"lvl": 5, "rar": 0})
	var prey := Mobs.mk_mob(w2, "ciervo", spot.x + 3, spot.y, null, {"lvl": 1, "rar": 0})
	o.prey = prey.id
	o.hunt_t = 30.0
	o.aws = 0
	var caught := false
	for i in 900:
		w2.sim(DT)
		if String(prey.get("cap", "")) != "":
			caught = true
			break
	h.ok(caught, "humanoids hunt animals and knock them out")
	h.ok(prey.hp > 0 and not prey.gone, "the prey is not killed")
	var pr = null
	for i in 300:
		pr = Capture.rec_of(w2, String(prey.id))
		if pr == null or String(pr.st) == "drag":
			break
		w2.sim(DT)
	h.ok(pr != null and String(pr.st) == "drag", "the hunter drags its prey home")
	if pr != null and String(pr.st) == "drag":
		var hc = w2.find_ent(String(pr.captor))
		h.ok(hc != null and not bool(hc.get("cshl", false)) and (int(hc.af) & NpcAI.AF_SHOULDER) == 0, "an animal is dragged, not shouldered")
		h.near(prey.pos.y, w2.ground_at(prey.pos.x, prey.pos.z, prey.pos.y + 0.5), 0.1, "the dragged animal stays on the ground")


## Sight (angry held at 0.6 while alert) used to cancel hunt_steer. A blow (angry 15) is what brings the hunter.
func _hunt_stays(h) -> void:
	var w = _world()
	w.P.adm.god = true
	var ox: float = spot.x
	var oz: float = spot.y
	var o := Mobs.mk_mob(w, "orco", ox, oz, null, {"lvl": 5, "rar": 0})
	var prey := Mobs.mk_mob(w, "ciervo", ox, oz + 16.0, null, {"lvl": 1, "rar": 0})
	prey.max = 8000.0
	prey.hp = 8000.0
	o.prey = prey.id
	o.hunt_t = 40.0
	o.aws = 0
	o.rot_y = 0.0 # +Z, toward the deer, with the player inside the view cone
	o.face = 0.0
	var px: float = ox + sin(0.9) * 8.0
	var pz: float = oz + cos(0.9) * 8.0
	w.P.pos = Vector3(px, w.ground_at(px, pz, o.pos.y + 2.0), pz)
	var hold: Vector3 = prey.pos
	var dd0: float = JS.hypot(prey.pos.x - o.pos.x, prey.pos.z - o.pos.z)
	for _i in 120:
		w.sim(DT)
		prey.pos = hold
		prey.vx = 0.0
		prey.vz = 0.0
	var dd1: float = JS.hypot(hold.x - o.pos.x, hold.z - o.pos.z)
	var dp1: float = JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z)
	h.ok(dd1 < dd0 - 2.0, "still closing on the deer (%.1f → %.1f)" % [dd0, dd1])
	h.ok(dp1 > 3.5, "does not run up to the player it can see (%.1f)" % dp1)
	h.eq(String(o.prey), String(prey.id), "keeps the prey")
	Combat.hurt(w, o, 10.0)
	for _i in 150:
		w.sim(DT)
		prey.pos = hold
		prey.vx = 0.0
		prey.vz = 0.0
	var dp3: float = JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z)
	h.ok(dp3 < dp1 - 2.0, "once hit, it comes (%.1f → %.1f)" % [dp1, dp3])
	# a second hunter beside it watched the blow: it drops its own hunt and comes too
	var w2 = _world()
	w2.P.adm.god = true
	var o1 := Mobs.mk_mob(w2, "orco", ox, oz, null, {"lvl": 5, "rar": 0})
	var o2 := Mobs.mk_mob(w2, "orco", ox + 5.0, oz, null, {"lvl": 5, "rar": 0})
	var deer := Mobs.mk_mob(w2, "ciervo", ox, oz + 16.0, null, {"lvl": 1, "rar": 0})
	deer.max = 8000.0
	deer.hp = 8000.0
	o2.prey = deer.id
	o2.hunt_t = 40.0
	o2.aws = 0
	w2.P.pos = Vector3(px, w2.ground_at(px, pz, o1.pos.y + 2.0), pz)
	var q0: float = JS.hypot(w2.P.pos.x - o2.pos.x, w2.P.pos.z - o2.pos.z)
	Combat.hurt(w2, o1, 10.0)
	h.ok(o2.get("prey") == null and float(o2.angry) > 1.0, "an ally 5 m away saw the blow: drops its hunt")
	for _i in 150:
		w2.sim(DT)
		deer.pos = hold
	var q1: float = JS.hypot(w2.P.pos.x - o2.pos.x, w2.P.pos.z - o2.pos.z)
	h.ok(q1 < q0 - 2.0, "that ally comes for the player too (%.1f → %.1f)" % [q0, q1])
	# a hunter farther off (12 m from the victim, ~20 m from the player) stays on its prey but alert;
	# repeated blows (disturbance) pull it in
	var w4 = _world()
	w4.P.adm.god = true
	var v4 := Mobs.mk_mob(w4, "orco", ox, oz, null, {"lvl": 5, "rar": 0})
	v4.max = 9000.0
	v4.hp = 9000.0
	var far := Mobs.mk_mob(w4, "orco", ox - 12.0, oz, null, {"lvl": 5, "rar": 0})
	var deer4 := Mobs.mk_mob(w4, "ciervo", ox - 12.0, oz + 16.0, null, {"lvl": 1, "rar": 0})
	far.prey = deer4.id
	far.hunt_t = 40.0
	w4.P.pos = Vector3(px, w4.ground_at(px, pz, v4.pos.y + 2.0), pz)
	var pulled_at := 0
	for hit in 3:
		Combat.hurt(w4, v4, 5.0)
		h.eq(int(far.aws), 2, "the far hunter is alert after blow %d" % (hit + 1))
		if far.get("prey") == null and pulled_at == 0:
			pulled_at = hit + 1
	h.ok(pulled_at >= 1 and pulled_at <= 3, "repeated blows pull the far hunter off its prey (at blow %d)" % pulled_at)
	# a hunter the player walks right up to drops the hunt
	var w3 = _world()
	w3.P.adm.god = true
	var o3 := Mobs.mk_mob(w3, "orco", ox, oz, null, {"lvl": 5, "rar": 0})
	var deer3 := Mobs.mk_mob(w3, "ciervo", ox, oz + 16.0, null, {"lvl": 1, "rar": 0})
	o3.prey = deer3.id
	o3.hunt_t = 40.0
	o3.rot_y = 0.0
	o3.face = 0.0
	var cx: float = ox + sin(0.5) * 4.0
	var cz: float = oz + cos(0.5) * 4.0
	w3.P.pos = Vector3(cx, w3.ground_at(cx, cz, o3.pos.y + 2.0), cz)
	for _i in 120:
		w3.sim(DT)
		deer3.pos = Vector3(ox, deer3.pos.y, oz + 16.0)
	h.ok(o3.get("prey") == null, "a hunter who sees the player 4 m away drops the hunt")


func _capture_net(h) -> void:
	var w = _world()
	var home := {"key": "net", "x": w.P.pos.x + 4, "z": w.P.pos.z, "camp": -1}
	var cell := Capture.cell_for(w, home)
	var r := Capture.knock_out(w, "p", "me", null, home, 25.0)
	Capture.jail(w, r, cell)
	var m: Dictionary = Protocol.ents(w)
	h.ok(m.has("cp") and m.cp.has("host"), "ents carries the captive player")
	h.ok(m.has("cl") and (m.cl as Array).size() == 1, "ents carries the cells")
	var w2 = _world()
	Capture.apply_net(w2, m.cp, m.cl, "host")
	h.eq(String(w2.P.cap), "jail", "client applies its captive state")
	h.eq(Capture.cells(w2).size(), 1, "client builds the cell")
	h.ok(not Capture.cells(w2)[0].open and Capture.cells(w2)[0].door[0].off == false, "client cell door shut (colliders on)")
	Capture.apply_net(w2, {}, m.cl, "host")
	h.eq(String(w2.P.cap), "", "freed on the host → freed on the client")
	var o := _mob(w, "orco", 6.0)
	o.af = NpcAI.AF_GUARD | NpcAI.AF_SLEEP
	o.parts = Dismember.ARM_L
	var row: Array = Protocol.ent_row(o)
	var dr: Dictionary = Protocol.decode_ent_row(row)
	h.eq(int(dr.af), NpcAI.AF_GUARD | NpcAI.AF_SLEEP, "ent row carries af")
	h.eq(int(dr.parts), Dismember.ARM_L, "ent row carries the part mask")
	var old: Array = row.slice(0, 14)
	var dro: Dictionary = Protocol.decode_ent_row(old)
	h.ok(int(dro.af) == 0 and int(dro.parts) == 0, "old 14-field rows decode with safe defaults")


# ---------------------------------------------------------------- dismemberment
func _sever_rules(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 3.0)
	var heavy := {"big": true}
	h.ok(Dismember.can_sever(o, "espada", heavy), "heavy sword blow can sever")
	h.ok(Dismember.can_sever(o, "hacha", {"big": false, "st": "ov"}), "overhead axe blow can sever")
	h.ok(not Dismember.can_sever(o, "espada", {"big": false}), "light blows never sever")
	h.ok(not Dismember.can_sever(o, "espada", {"big": false, "st": "pk"}), "stabs never sever")
	h.ok(not Dismember.can_sever(o, "puno", heavy), "fists never sever")
	h.ok(not Dismember.can_sever(o, "daga", heavy) and not Dismember.can_sever(o, "lanza", heavy), "daggers / spears never sever")
	var wolf := _mob(w, "lobo", 3.0, 1.0)
	h.ok(not Dismember.can_sever(wolf, "mandoble", heavy), "animals are not dismembered")
	var c := Dismember.arm_chance(o, 30.0, float(o.max) * 0.3, true)
	h.ok(c > 0 and c <= Dismember.ARM_MAX, "arm chance bounded (%.2f)" % c)
	h.ok(Dismember.arm_chance(o, 30.0, float(o.max) * 0.3, false) > Dismember.arm_chance(o, 5.0, float(o.max), false), "more damage / more hurt → likelier")
	# many heavy hits on hurt orcs: some limbs fly; with the option off none do
	var cut := 0
	for i in 40:
		var e := _mob(w, "orco", 2.0, i * 0.15)
		e.hp = float(e.max) * 0.5
		w.T += 0.37
		cut += 1 if Dismember.on_hit(w, e, heavy, "mandoble", 20.0, float(e.max) * 0.6, w.P.pos) != 0 else 0
		Mobs.remove_ent(w, e)
	h.ok(cut > 0, "heavy blows sometimes sever (%d of 40)" % cut)
	Dismember.enabled = false
	var cut2 := 0
	for i in 40:
		var e := _mob(w, "orco", 2.0, i * 0.15)
		e.hp = float(e.max) * 0.5
		w.T += 0.37
		cut2 += 1 if Dismember.on_hit(w, e, heavy, "mandoble", 20.0, float(e.max) * 0.6, w.P.pos) != 0 else 0
		Mobs.remove_ent(w, e)
	Dismember.enabled = true
	h.eq(cut2, 0, "Opciones → Desmembramiento off: nothing is severed")


func _sever_effects(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 1.6)
	_alert(o)
	Dismember.sever(w, o, Dismember.ARM_R, w.P.pos)
	h.ok((int(o.parts) & Dismember.ARM_R) != 0, "weapon arm gone")
	var hp0: float = w.P.hp
	o.atk = 0.0
	_sim(w, 240)
	h.eq(w.P.hp, hp0, "no weapon arm: no more blows")
	h.ok(float(o.get("flee", 0.0)) > 0 or float(o.get("nofl", 0.0)) > 0, "it flees")
	var b := _mob(w, "orco", 1.4, 1.0)
	_alert(b)
	DuelAI.st(b).g = true
	b.rot_y = atan2(w.P.pos.x - b.pos.x, w.P.pos.z - b.pos.z)
	h.ok(Duel.mob_guarding(b, w.P.pos), "guards with both arms")
	Dismember.sever(w, b, Dismember.ARM_L, w.P.pos)
	h.ok(not Duel.mob_guarding(b, w.P.pos), "no off arm: no guard")
	var esc := _mob(w, "gob_esc", 1.4, 2.0)
	h.ok(Duel.shield_up(esc, w.P.pos), "escudero shield up")
	Dismember.sever(w, esc, Dismember.ARM_L, w.P.pos)
	h.ok(not Duel.shield_up(esc, w.P.pos), "no shield arm: no shield")
	var hd := _mob(w, "orco", 2.0, 3.0)
	Dismember.sever(w, hd, Dismember.HEAD, w.P.pos)
	h.ok(hd.gone, "head off: dead")
	var sev := false
	for e in w.events:
		if e.k == "sever" and e.has("part"):
			sev = true
	h.ok(sev, "sever fx carries the piece (co-op bfx)")
	h.ok(Coop.BFX_KINDS.has("sever"), "sever forwarded to clients")


func _gibs(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 3.0)
	for i in 30:
		Dismember.spawn_gib(w, Dismember.ARM_L, "orco", "#7a9a3a", 1.0, o.pos, 0.0, 1.0, 0.0)
	h.eq(Dismember.gibs(w).size(), Dismember.MAX_GIBS, "fallen limbs capped")
	for i in 180:
		Dismember.update(w, DT)
	var g: Dictionary = Dismember.gibs(w)[0]
	h.ok(g.rest, "a limb falls and comes to rest")
	h.ok(absf(g.pos.y - (w.ground_at(g.pos.x, g.pos.z, g.pos.y + 0.5) + 0.08)) < 0.05, "lying on the ground")
	Dismember.update(w, Dismember.GIB_TTL)
	h.eq(Dismember.gibs(w).size(), 0, "fallen limbs despawn")
	var w2 = _world()
	Dismember.gib_from_fx(w2, {"part": 4, "kind": "orco", "col": "#7a9a3a", "sc": 1.1, "x": 1.0, "y": 2.0, "z": 3.0, "ry": 0.5, "ax": 1, "az": 0})
	h.eq(Dismember.gibs(w2).size(), 1, "clients drop the same piece from the bfx")


# ---------------------------------------------------------------- perception
func _perception(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 10.0, 0.0, false) # back turned
	_sim(w, 60)
	h.eq(int(o.aws), 0, "unseen from behind: not noticed")
	h.eq(float(o.angry), 0.0, "no chase")
	var w2 = _world()
	var f := _mob(w2, "orco", 10.0)
	_sim(w2, 15)
	h.ok(int(f.aws) < 2, "seen: takes a moment before the alert")
	_sim(w2, 105)
	h.eq(int(f.aws), 2, "seen in its cone with line of sight: alert")
	h.ok(float(f.angry) > 0, "alert orcs chase")
	# LOS: a wall between them
	var a := Vector3(f.pos.x, f.pos.y + 1.6, f.pos.z)
	var b := Vector3(w2.P.pos.x, w2.P.pos.y + 1.2, w2.P.pos.z)
	h.ok(NpcAI.los(w2, a, b), "clear line of sight")
	w2.cols.add_col((a.x + b.x) * 0.5, (a.z + b.z) * 0.5, 1.2)
	h.ok(not NpcAI.los(w2, a, b), "a wall blocks the view")
	h.ok(not NpcAI.los(w2, Vector3(a.x, Terrain.ground(a.x, a.z) - 3, a.z), b), "terrain blocks the view")
	# sneaking
	var w3 = _world()
	var s := _mob(w3, "orco", 12.0)
	var q: Dictionary = w3.plist()[0]
	h.ok(NpcAI.sense(w3, s, q) >= 1.0, "walking at 12 m in front: seen")
	w3.P.sneak = true
	h.eq(NpcAI.sense(w3, s, q), 0.0, "sneaking at 12 m in front: unseen")
	w3.P.sneak = false
	# noise
	var w4 = _world()
	var n := _mob(w4, "orco", 9.0, 0.0, false)
	var q4: Dictionary = w4.plist()[0]
	w4.P.hs = 0.0
	h.eq(NpcAI.sense(w4, n, q4), 0.0, "standing still behind it: silent")
	w4.P.hs = 9.0
	h.ok(NpcAI.sense(w4, n, q4) > 0.0, "running behind it: heard")
	w4.P.hs = 0.0
	w4.P.atk = {"p": 0.2}
	h.ok(NpcAI.sense(w4, n, q4) > 0.0, "fighting behind it: heard")
	w4.P.atk = null
	w4.P.hs = 9.0
	for i in 8:
		NpcAI.perceive(w4, n, NpcAI.PERC_T + 0.01)
	h.ok(int(n.aws) >= 1, "running noise makes it turn suspicious / alert")


func _investigate(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 30.0, 0.0, false)
	w.P.pos.x += 150 # nobody around: only the last stimulus
	o.aw = 0.6
	o.aws = 1
	o.inv = {"x": o.pos.x + 8, "z": o.pos.z}
	o.inv_t = NpcAI.INV_T
	var d0 := JS.hypot(o.pos.x - float(o.inv.x), o.pos.z - float(o.inv.z))
	_sim(w, 150)
	var iv = o.get("inv")
	h.ok(iv != null and JS.hypot(o.pos.x - float(iv.x), o.pos.z - float(iv.z)) < d0 - 3.0, "suspicious: walks to the noise")
	h.ok((int(o.af) & NpcAI.AF_SUSP) != 0, "af '?' bit")
	_sim(w, int((NpcAI.SEARCH_T + 6.0) / DT))
	h.eq(int(o.aws), 0, "nothing found: back to unaware")
	h.ok(o.get("inv") == null, "forgets the spot")


func _sneak_attack(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 1.5, 0.0, false)
	o.aws = 0
	o.aw = 0.0
	var behind: Vector3 = w.P.pos
	var r: Dictionary = Duel.player_strike(w, o, {"big": false, "p": behind, "dmg_est": 5.0})
	h.near(float(r.d), Duel.SNEAK_MULT, 1e-9, "sneak attack from behind: bonus damage")
	var r2: Dictionary = Duel.player_strike(w, o, {"big": true, "p": behind, "dmg_est": 5.0})
	h.ok(r2.get("takedown", false), "heavy sneak attack: silent takedown")
	h.eq(String(o.cap), "ko", "the victim is knocked out")
	var f := _mob(w, "orco", 1.5, 2.0)
	_alert(f)
	var r3: Dictionary = Duel.player_strike(w, f, {"big": false, "p": w.P.pos, "dmg_est": 5.0})
	h.ok(float(r3.d) < Duel.SNEAK_MULT, "no sneak bonus on an alert, facing enemy")
	# a guard who sees the knocked-out body grows suspicious
	var g := _mob(w, "orco", 8.0, PI + 0.2, false)
	g.rot_y = atan2(o.pos.x - g.pos.x, o.pos.z - g.pos.z)
	w.P.pos.x += 120
	for i in 6:
		NpcAI.perceive(w, g, NpcAI.PERC_T + 0.01)
	h.ok(int(g.aws) >= 1, "a body in view raises suspicion")


func _alert_spread(h) -> void:
	var w = _world()
	var a := _mob(w, "orco", 10.0)
	var b := _mob(w, "orco", 14.0, 0.0, false)
	b.pos.x += 10 # beside, back turned to the player
	_sim(w, 120)
	h.eq(int(a.aws), 2, "the orc facing you is alert")
	h.eq(int(b.aws), 2, "its shout alerts the ally beside it")
