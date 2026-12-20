## Extra NPC smarts (not in the reference; user request "improve the npcs intelligence"). Small, cheap layers
## that mobs.gd and town_folk.gd call from inside one creature's own step. Nothing here loops over every
## entity per creature; the only scan of w.ents is the town threat list, once every THR_T s for the whole town.
##
## 1. Potions (armed humanoids, npc_ai.gd drives()): one wounded below POT_HP of its health, with a target or
##    while fleeing (once POT_SAFE m away), and not toe to toe (POT_CLOSE m), stops fighting, backs off and drinks for POT_T s
##    ("¡Poción!" over its head). The drink heals POT_HEAL of its max health. A hit while drinking spills
##    it ("¡Poción derramada!"): hit them while they drink. One potion per life, and only POT_P of them
##    carry one (hrand on the id, no w.rnd draw). Called before NpcAI.steer; while drinking that steer is
##    skipped, so there is no swing, no duel step and no horn that frame.
## 2. Beasts surround (arana / escorpion / jabali / oso / lobo in mobs.gd's generic chase, w.fauna only): each
##    comes in on its own side of the target (slot_angle, up to ±SURR_A rad off the straight line) and only
##    turns straight in for the last SURR_IN m. Three spiders now arrive from three sides instead of a queue.
## 3. Wounded beasts back off: the same beasts, below BACK_HP of their health, turn tail for BACK_T s once
##    per life (no bites meanwhile), lick their wounds (BACK_HEAL of max health), then come back.
## 4. Townsfolk panic (town_folk.gd ai): a fight within PANIC_R m (a player swinging or casting, or a
##    creature with o.angry / o.eng) sends them running the other way at PANIC_SP for PANIC_T s, still inside
##    the town. The first one to see it shouts for the guards ("¡Socorro! ¡Guardias!"), at most every SHOUT_CD
##    s per town; nearby idle guards (guardia_colina) turn to the fight.
## 5. Ranged spacing (archers / shamans on the ground, mobs.gd after goblin_ai.gd): keep inside KEEP, run when
##    you are on top of them, and sidestep for RS_T s after each shot, alternating sides. See ranged().
## 6. Camp sally (tactics.gd _camp_tick): a sniper on the ground outside, and the camp's melee clearly
##    outnumber the players: the gate opens for SALLY_T s and they charge out. See sally().
## 7. Leaders keep to their hall (tactics.gd hold, and while the path grid builds). See king_hold().
##
## En el juego (resumen para jugadores):
## - Los heridos (orcos, goblins, elfos, enanos) se apartan y beben una poción; si les pegas mientras beben,
##   la derraman. Una por vida.
## - Arañas, escorpiones, jabalíes, osos y lobos sueltos te rodean, cada uno por su lado.
## - Esas bestias, muy heridas, huyen un momento, se lamen las heridas y vuelven.
## - En el Salón de la Colina, los aldeanos huyen de las peleas y piden ayuda a los guardias.
## - Arqueros y chamanes guardan la distancia: retroceden si te acercas y dan un paso al lado tras cada disparo.
## - Si disparas a un campamento desde fuera y te superan en número, abren la puerta y salen a por ti
##   ("¡Abrid las puertas! ¡A por él!").
## - El jefe del campamento no sale de su salón a buscar cobijo: te espera dentro, en guardia.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")

# ---- potions ----
const POT_HP := 0.4
const POT_P := 0.7
const POT_T := 1.2
const POT_HEAL := 0.45
const POT_CLOSE := 2.6
const POT_SAFE := 8.0 # a fleeing one drinks once it has got this far away
const POT_BACK := 0.45 # × speed while drinking, away from the target
const POT_MSG_CD := 4.0
# ---- beasts ----
const BEASTS := ["arana", "escorpion", "jabali", "oso", "lobo"]
const SURR_A := 1.2
const SURR_IN := 3.0
const SURR_FAR := 22.0
const BACK_HP := 0.25
const BACK_T := 3.5
const BACK_SP := 0.85
const BACK_HEAL := 0.12
# ---- townsfolk ----
const PANIC_R := 14.0
const PANIC_T := 5.0
const PANIC_SP := 4.2
const THR_T := 0.4
const THR_PAD := 20.0
const SHOUT_CD := 8.0
const GUARD_R := 45.0
const SHOUTS := ["¡Socorro! ¡Guardias!", "¡Una pelea! ¡Corred!", "¡Guardias, aquí!"]
const META_THR := "folk_thr"
const META_SHOUT := "folk_shout_t"
const META_POT := "pot_msg_t"
const META_SLOT := "beast_slot_n"


# ============================================================================================ potions
## Called by mobs.gd for an armed humanoid that is not stunned, before NpcAI.steer. null: carry on as usual.
## [mx, mz, sp]: drinking (the steer is skipped this frame).
static func drink(w, o: Dictionary, tgt, dt: float):
	if o.get("aurora_duel", false):
		return null
	if o.has("pot_t"):
		if float(o.hp) < float(o.pot_hp) - 0.01: # hit while drinking: spilled
			o.erase("pot_t")
			_floater(w, o, "¡Poción derramada!")
			w.fx({"k": "burst", "p": _head(o), "c": "#8a6a3a"})
			return null
		o.pot_t = float(o.pot_t) - dt
		o.atk = maxf(float(o.atk), 0.3)
		if float(o.pot_t) <= 0.0:
			o.erase("pot_t")
			o.hp = minf(float(o.max), float(o.hp) + float(o.max) * POT_HEAL)
			w.fx({"k": "burst", "p": _head(o), "c": "#7aff7a"})
			return null
		var spd: float = float(load("res://scripts/data/ref_data.gd").mob(o.kind).get("spd", 4.0))
		if tgt == null:
			return [0.0, 0.0, 0.0]
		var dx: float = o.pos.x - tgt.pos.x
		var dz: float = o.pos.z - tgt.pos.z
		var l := JS.hypot(dx, dz)
		if l < 0.01:
			return [0.0, 0.0, 0.0]
		o.face = atan2(-dx, -dz) # keeps an eye on you
		return [dx / l, dz / l, spd * POT_BACK]
	if bool(o.get("pot_used", false)) or float(o.hp) <= 0.0 or float(o.hp) >= float(o.max) * POT_HP:
		return null
	var fleeing: bool = float(o.get("flee", 0.0)) > 0.0
	if tgt == null and not fleeing:
		return null
	if tgt != null and JS.hypot(tgt.pos.x - o.pos.x, tgt.pos.z - o.pos.z) < (POT_SAFE if fleeing else POT_CLOSE):
		return null # right in your face (or still running from you): no time to drink yet
	o.pot_used = true
	if NpcAI.hrand(o, 71) >= POT_P:
		return null # carries none
	o.pot_t = POT_T
	o.pot_hp = float(o.hp)
	o.press = false
	if o.has("ml"):
		load("res://scripts/sim/duel_ai.gd").interrupt(o)
	_floater(w, o, "¡Poción!")
	var cd: float = float(w.get_meta(META_POT, -1e9))
	if float(w.T) - cd >= POT_MSG_CD or float(w.T) < cd:
		w.set_meta(META_POT, float(w.T))
		load("res://scripts/sim/camps.gd").bmsg(w, o.pos.x, o.pos.z, "%s bebe una poción. ¡Golpéale antes de que se cure!" % load("res://scripts/sim/combat.gd").mob_name(o))
	return [0.0, 0.0, 0.0]


static func drinking(o: Dictionary) -> bool:
	return o.has("pot_t")


# ============================================================================================= beasts
static func is_beast(o: Dictionary) -> bool:
	return BEASTS.has(String(o.kind)) and not o.get("tame", false) and not o.get("folk", false)


## Generic chase of a beast in mobs.gd. dx, dz, l: from the beast to its target. spd: its chase speed.
## Returns [mx, mz, sp, may_bite].
static func beast(w, o: Dictionary, dx: float, dz: float, l: float, spd: float, reach: float, dt: float) -> Array:
	if o.has("bk_t"):
		o.bk_t = float(o.bk_t) - dt
		if float(o.bk_t) <= 0.0:
			o.erase("bk_t")
			o.hp = minf(float(o.max), float(o.hp) + float(o.max) * BACK_HEAL)
		else:
			o.face = atan2(-dx, -dz) # tail turned
			return [-dx / l, -dz / l, spd * BACK_SP, false]
	if not bool(o.get("bk_done", false)) and float(o.hp) > 0.0 and float(o.hp) < float(o.max) * BACK_HP and l < 12.0:
		o.bk_done = true
		o.bk_t = BACK_T
		o.face = atan2(-dx, -dz)
		return [-dx / l, -dz / l, spd * BACK_SP, false]
	if l <= reach + SURR_IN or l > SURR_FAR:
		return [dx / l, dz / l, spd, true]
	# its own side of the target: aim at a point on a ring around the target, rotated by the slot angle
	var a: float = slot_angle(w, o)
	var ux := -dx / l # target → beast
	var uz := -dz / l
	var rx := ux * cos(a) + uz * sin(a)
	var rz := -ux * sin(a) + uz * cos(a)
	var ring := minf(l * 0.6, reach + SURR_IN + 1.5)
	var px := dx + rx * ring # point, relative to the beast
	var pz := dz + rz * ring
	var pl := JS.hypot(px, pz)
	if pl < 0.01:
		return [dx / l, dz / l, spd, true]
	return [px / pl, pz / pl, spd, true]


## Slot angle of a beast, fixed the first time it closes in. Beasts take slots in the order they close in,
## along a golden-ratio sequence (-1, +0.24, -0.53, +0.71, -0.06 … × SURR_A), so any few that arrive
## together get well spread sides. The counter lives on the world (meta), one int.
static func slot_angle(w, o: Dictionary) -> float:
	if not o.has("sslot"):
		var n: int = int(w.get_meta(META_SLOT, 0))
		w.set_meta(META_SLOT, (n + 1) % 1000)
		o.sslot = (fposmod(n * 0.618034, 1.0) * 2.0 - 1.0) * SURR_A
	return float(o.sslot)


# ========================================================================================== townsfolk
## Fights near the town: Array of Vector2, rebuilt at most every THR_T s of w.T (one pass over w.ents).
static func threats(w, L: Dictionary) -> Array:
	var c: Dictionary = w.get_meta(META_THR, {})
	var now: float = float(w.T)
	if not c.is_empty() and now - float(c.t) < THR_T and now >= float(c.t):
		return c.list
	var list: Array = c.get("list", [])
	list.clear()
	var cx: float = float(L.x)
	var cz: float = float(L.z)
	var rr: float = float(L.r) + THR_PAD
	for q in w.plist():
		if bool(q.get("dead", false)) or JS.hypot(q.pos.x - cx, q.pos.z - cz) > rr:
			continue
		if NpcAI.noise_r(w, q) >= float(NpcAI.NOISE.fight):
			list.append(Vector2(q.pos.x, q.pos.z))
	for e in w.ents:
		if e.gone or e.get("folk", false) or e.tame or float(e.get("dead", 0.0)) > 0.0 or float(e.hp) <= 0.0:
			continue
		if float(e.angry) <= 0.0 and not bool(e.get("eng", false)):
			continue
		if JS.hypot(e.pos.x - cx, e.pos.z - cz) > rr:
			continue
		list.append(Vector2(e.pos.x, e.pos.z))
	w.set_meta(META_THR, {"t": now, "list": list})
	return list


## Called first thing in TownFolk.ai for a townsperson. null: walk as usual. [mx, mz, sp]: running away.
static func folk_panic(w, o: Dictionary, L: Dictionary, dt: float):
	o.pan_t = maxf(0.0, float(o.get("pan_t", 0.0)) - dt)
	var near := Vector2.INF
	var bd := PANIC_R
	for p in threats(w, L):
		var d := JS.hypot(p.x - o.pos.x, p.y - o.pos.z)
		if d < bd:
			bd = d
			near = p
	if near != Vector2.INF:
		if float(o.pan_t) <= 0.0:
			_folk_shout(w, o, L, near)
		o.pan_t = PANIC_T
		o.pan_x = near.x
		o.pan_z = near.y
	if float(o.pan_t) <= 0.0:
		return null
	var dx: float = o.pos.x - float(o.pan_x)
	var dz: float = o.pos.z - float(o.pan_z)
	# keep inside the town: past its edge, bend back toward the home spot
	if JS.hypot(o.pos.x - float(L.x), o.pos.z - float(L.z)) > float(L.r) - 2.0 and o.has("home"):
		dx += (float(o.home.x) - o.pos.x) * 0.5
		dz += (float(o.home.z) - o.pos.z) * 0.5
	var l := JS.hypot(dx, dz)
	if l < 0.01:
		dx = sin(float(o.get("wob", 0.0)))
		dz = cos(float(o.get("wob", 0.0)))
		l = 1.0
	o.face = atan2(dx, dz)
	o.folk_stuck = 0.0
	return [dx / l, dz / l, PANIC_SP]


static func panicking(o: Dictionary) -> bool:
	return float(o.get("pan_t", 0.0)) > 0.0


static func _folk_shout(w, o: Dictionary, L: Dictionary, at: Vector2) -> void:
	var last: float = float(w.get_meta(META_SHOUT, -1e9))
	var now: float = float(w.T)
	if now - last < SHOUT_CD and now >= last:
		return
	w.set_meta(META_SHOUT, now)
	var n: String = SHOUTS[int(o.get("folk_slot", 0)) % SHOUTS.size()]
	_floater(w, o, n)
	load("res://scripts/sim/camps.gd").bmsg(w, o.pos.x, o.pos.z, n)
	# idle guards nearby turn to face the fight (guard_tick walks them back to watch later)
	for e in w.ents:
		if e.gone or String(e.kind) != "guardia_colina" or float(e.angry) > 0.0:
			continue
		var ex: float = at.x - e.pos.x
		var ez: float = at.y - e.pos.z
		if JS.hypot(ex, ez) < GUARD_R:
			e.face = atan2(ex, ez)
			e.rot_y = e.face


# ============================================================================================= helpers
static func _head(o: Dictionary) -> Vector3:
	return Vector3(o.pos.x, o.pos.y + float(o.get("cy", 0.8)) * 2.0 + 0.3, o.pos.z)


static func _floater(w, o: Dictionary, n: String) -> void:
	w.fx({"k": "floater", "p": _head(o), "n": n, "e": ""})


# ===================================================================================== ranged spacing
## Archers (arq) and shamans (cha) on the ground, with a target (mobs.gd, right after goblin_ai.gd): they keep
## inside their KEEP band (back off when you close in, come closer when you are far), sprint back when you
## are right on them (KEEP.x × RS_PANIC), and right after each shot (o.sw just set to 1 by goblin_ai.gd) they
## sidestep for RS_T s, alternating sides, instead of standing still. Between shots they stand and aim.
const KEEP := {"arq": Vector2(11.0, 22.0), "cha": Vector2(9.0, 16.0)}
const RS_T := 0.75
const RS_SP := 0.85
const RS_PANIC := 0.6


static func is_ranged(o: Dictionary) -> bool:
	return KEEP.has(NpcAI.role(String(o.kind))) and o.get("perch") == null


## [mx, mz, sp] for a ranged humanoid with a target.
static func ranged(w, o: Dictionary, tgt: Dictionary, dt: float) -> Array:
	var band: Vector2 = KEEP[NpcAI.role(String(o.kind))]
	var spd: float = float(load("res://scripts/data/ref_data.gd").mob(o.kind).get("spd", 4.0))
	var dx: float = tgt.pos.x - o.pos.x
	var dz: float = tgt.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < 0.01:
		return [0.0, 0.0, 0.0]
	var ux := dx / l
	var uz := dz / l
	o.rs_t = maxf(0.0, float(o.get("rs_t", 0.0)) - dt)
	if not o.has("rs_dir"):
		o.rs_dir = 1.0 if NpcAI.hrand(o, 61) < 0.5 else -1.0
	if float(o.get("sw", 0.0)) >= 0.999 and float(o.rs_t) <= 0.0: # just loosed a shot
		o.rs_t = RS_T
		o.rs_dir = -float(o.rs_dir)
	if l < band.x * RS_PANIC:
		return [-ux, -uz, spd] # you are on top of it: run
	var want := -1.0 if l < band.x else (1.0 if l > band.y else 0.0)
	var side: float = float(o.rs_dir) if float(o.rs_t) > 0.0 else 0.0
	var mx := ux * want - uz * side
	var mz := uz * want + ux * side
	var ml := JS.hypot(mx, mz)
	if ml < 0.01:
		return [0.0, 0.0, 0.0]
	return [mx / ml, mz / ml, spd * (1.0 if want != 0.0 else RS_SP)]


# ========================================================================================= camp sally
## Camps sally out (tactics.gd _camp_tick, every SIEGE_T s): a player sniping the camp from outside, standing
## on the ground (not on a rock or in the air), when the camp's melee clearly outnumber the players nearby
## (≥ SALLY_MIN and ≥ SALLY_RATIO per player): the gate is held open for SALLY_T s (camps.gd camp_vis reads
## c.sally_t), every melee member gets angry and alert, and "¡Abrid las puertas! ¡A por él!". The leader
## stays home. Once per SALLY_CD s per camp. The gate path then sends them out (tactics.gd path / charge).
const SALLY_MIN := 3
const SALLY_RATIO := 3
const SALLY_T := 14.0
const SALLY_CD := 40.0
const SALLY_HIGH := 1.5
const SALLY_MSG := "¡Abrid las puertas! ¡A por él!"


static func sallying(w, c: Dictionary) -> bool:
	return float(c.get("sally_t", -1e9)) > float(w.T)


## true while a sally is on (started now or before).
static func sally(w, c: Dictionary, members: Array, q, outside: bool, sniped: bool, nps: int) -> bool:
	var now: float = float(w.T)
	if sallying(w, c):
		return true
	if q == null or not (sniped and outside) or bool(c.get("gbrk", false)):
		return false
	var last: float = float(c.get("sally_at", -1e9))
	if now - last < SALLY_CD and now >= last:
		return false
	if load("res://scripts/sim/reach.gd").airborne(w, q):
		return false
	if float(q.pos.y) - load("res://scripts/world/terrain.gd").ground(q.pos.x, q.pos.z) > SALLY_HIGH:
		return false # on a rock or a ledge: the gate would not help
	var melee: Array = []
	for m in members:
		if NpcAI.is_melee(String(m.kind)) and not NpcAI.is_leader(String(m.kind)) and not bool(m.get("king", false)) \
				and float(m.get("flee", 0.0)) <= 0.0 and float(m.hp) > 0.0:
			melee.append(m)
	if melee.size() < SALLY_MIN or melee.size() < SALLY_RATIO * maxi(1, nps):
		return false
	c.sally_t = now + SALLY_T
	c.sally_at = now
	for m in melee:
		m.angry = maxf(float(m.angry), 15.0)
		m.aws = 2
		m.aw = maxf(float(m.get("aw", 0.0)), 1.5)
	load("res://scripts/sim/camps.gd").bmsg(w, float(c.x), float(c.z), SALLY_MSG)
	return true


# ======================================================================================= leader at home
## A camp leader (o.king) that cannot reach its target (tactics.gd _hold) does not go looking for cover
## outside: it walks back to its place in the hall (o.home), faces the threat and raises its guard.
## null: not a camp leader with a home (the usual hold rules apply).
static func king_hold(o: Dictionary, tgt: Dictionary):
	if not bool(o.get("king", false)) or o.get("home") == null:
		return null
	var hx: float = float(o.home.x) - o.pos.x
	var hz: float = float(o.home.z) - o.pos.z
	var hl := JS.hypot(hx, hz)
	o.press = false
	if hl > 1.2:
		o.face = atan2(hx, hz)
		return [hx / hl, hz / hl, float(load("res://scripts/data/ref_data.gd").mob(o.kind).get("spd", 4.0)) * 0.8]
	o.face = atan2(tgt.pos.x - o.pos.x, tgt.pos.z - o.pos.z)
	o.gd = (int(o.get("parts", 0)) & 1) == 0
	return [0.0, 0.0, 0.0]
