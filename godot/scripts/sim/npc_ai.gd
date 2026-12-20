## Smarter armed humanoids (not in the reference; user request). A layer on top of the existing AIs
## (goblin_ai.gd for the goblin / civ kinds, mobs.gd's generic chase for orco / orco_jefe /
## caballero_espectral): those still pick targets and land the blows; this file reshapes the movement and
## timing of every armed humanoid (faction(kind) != ""), never of animals or townsfolk (o.folk).
##
## 1. Duel behaviour (melee roles gue / exp / esc / rey): a group takes places around the target and closes
##    on that spoke (duel_ai.gd). Close in, that file fights the duel (spacing, strafing, reading the
##    wind-up to parry / chamber / dodge, feints, morphs, mixed attacks, combos, ripostes, backing off when
##    tired). Cautious: one of them attacks. Even: two. When they outnumber the target: three. The others
##    hold the ring. A solid hit that leaves them wounded, still above a rout, steps them back for a moment.
## 2. Morale every DECIDE_T s: allies (same faction, alive, within MORALE_R) / enemies (players and pets within
##    MORALE_R) → stance "agr" (≥ AGR_RATIO: rush, three may press), "cau" (≤ CAU_RATIO
##    or hp < LOW_HP: more guard, one presses, the rest wait) or "even". Cautious, hurt or
##    timid (o.wob-derived bravery) non-leaders flee for FLEE_T s and then rally allies within RALLY_R and
##    come back angry. A mob that lost its weapon arm (dismember.gd) always flees.
## 3. Horns: leaders (role rey / orco_jefe) and the first mob of a faction to fight in an area (o.hornb)
##    blow a horn once per HORN_CD when cautious or under half hp (and not more often than HORN_FCD per
##    faction): same-faction mobs within HORN_R become angry and come to the horn (o.help), settlements of
##    the faction within reach raise their alarm (camps.gd raise_alarm: gates close), "¡Suena un cuerno de
##    guerra!" and fx "horn" (fx_root.gd rings; forwarded to co-op clients as bfx).
## 4. Perception (phase 4): every PERC_T s each humanoid looks for players and pets: vision cone (CONE half
##    angle) of SIGHT m by role (shorter at night, in the Tierras Sombrías fog, much shorter to the sides and
##    behind; sneaking players are far harder to see), line of sight (terrain samples + colliders), and
##    hearing (noise radius of the target: sneak / walk / run / fight / cast; the horn is the long one).
##    o.aw (awareness) → o.aws 0 unaware, 1 suspicious ("?", turns and walks to the last stimulus o.inv,
##    searches SEARCH_T s, then goes back), 2 alert ("!", shouts to allies within SHOUT_R; keeps o.angry up so
##    the existing AIs chase). Knocked-out allies and fresh bodies (on_death) in view make them suspicious.
##    Guards idle facing outward (o.watch) with a slow sweep; some camp scouts patrol the ring.
## 5. o.af: bitmask of the state the visuals need (AF_*), sent to co-op clients by protocol.gd ent_row.
## Randomness: per-mob traits from o.wob (drawn by mk_mob from w.rnd); per-decision rolls hash o.id with a
## counter (hrand), so no extra w.rnd draws (the reference's random stream stays untouched).
extends RefCounted

const BushCover := preload("res://scripts/sim/bush_cover.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

# ---- tactics ----
const DECIDE_T := 0.3
const MORALE_R := 20.0
const ENGAGE_PAD := 4.5
const SEP_R := 2.0
const AGR_RATIO := 1.5
const CAU_RATIO := 0.75
const LOW_HP := 0.35
const FLEE_HP := 0.3
const HURT_LINE := 0.55 # a blow down to here, still above a rout, steps them back (duel_ai.gd)
const YIELD_T := 1.35
const TIMID := 0.35
const FLEE_T := 6.0
const NOFLEE_T := 25.0
const RALLY_R := 45.0
const FLANK := 0.45
const RUSH_MUL := 1.12
const WINDUP := 0.45 # duel.gd WINDUP
const MELEE_ROLES := ["gue", "exp", "esc", "rey"]
# ---- horns ----
const HORN_R := 75.0
const HORN_CD := 45.0
const HORN_FCD := 15.0
const HORN_ALARM := 60.0
const HELP_T := 25.0
const HORN_MSG := "¡Suena un cuerno de guerra!"
# ---- perception ----
const PERC_T := 0.25
const CONE := 1.15
const PERIPH := 1.9
const PERIPH_MUL := 0.3
const BEHIND_MUL := 0.12
const NIGHT_MUL := 0.6
const SNEAK_MUL := 0.22
const RUN_MUL := 1.15
const ALERT_RANGE_MUL := 1.5
const SUSP := 0.35
const ALERT := 1.0
const AW_GAIN := 0.55 # seen up close: "?" in ~0.5 s, "!" in ~1 s; at range ~2 s
const AW_DECAY := 0.12
const NOISE := {"sneak": 1.5, "walk": 4.0, "run": 14.0, "fight": 18.0, "cast": 20.0}
const SHOUT_R := 18.0
const SEARCH_T := 5.0
const INV_T := 15.0
const BODY_T := 40.0
const PATROL_P := 0.4
# ---- o.af bits ----
const AF_GUARD := 1
const AF_WIND := 2
const AF_FLEE := 4
const AF_HORN := 8
const AF_DODGE := 16
const AF_SLEEP := 32
const AF_CARRY := 64
const AF_SHOULDER := 262144 # carries a player across its shoulders (capture.gd SHOULDER_KINDS; orc_rig.gd clip carry)
const AF_SUSP := 128
const AF_ALERT := 256

static var _info := {}


# ======================================================================= kinds
## {fac, role} of a kind; fac "" = not an armed humanoid (animals, golems, bosses, unknown).
static func info(kind: String) -> Dictionary:
	if _info.has(kind):
		return _info[kind]
	var r := {"fac": "", "role": ""}
	var def: Dictionary = Ref.mob(kind)
	if kind == "orco":
		r = {"fac": "orco", "role": "gue"}
	elif kind == "orco_jefe":
		r = {"fac": "orco", "role": "rey"}
	elif kind == "caballero_espectral":
		r = {"fac": "torre", "role": "gue"}
	elif def.has("gob"):
		var civ := String(def.get("civ", ""))
		r = {"fac": civ if civ != "" else "gob", "role": String(def.gob)}
	elif def.has("human"): # men of the Salón de la Colina (oath_kinds.gd): swordsmen when they fight as recruits
		r = {"fac": "colina", "role": "gue"}
	elif def.has("npc_fac"): # data-driven (shadow_kinds.gd: jinete_espectral / heraldo_sombra, faction "sombra")
		r = {"fac": String(def.npc_fac), "role": String(def.get("npc_role", "gue"))}
	_info[kind] = r
	return r


static func faction(kind: String) -> String:
	return String(info(kind).fac)


static func role(kind: String) -> String:
	return String(info(kind).role)


static func is_humanoid(kind: String) -> bool:
	return faction(kind) != ""


static func is_melee(kind: String) -> bool:
	return is_humanoid(kind) and MELEE_ROLES.has(role(kind))


static func is_leader(kind: String) -> bool:
	return role(kind) == "rey"


## Mobs this layer drives: humanoid, wild (not tame), not a townsfolk.
## "colina" (hill-town men) is never driven from mobs.gd: recruits.gd / race_wars.gd call steer() themselves.
static func drives(o: Dictionary) -> bool:
	return not o.get("tame", false) and not o.get("folk", false) and not o.get("boss", false) and is_humanoid(o.kind) and (faction(o.kind) != "colina" or o.get("aurora_duel", false))


## Deterministic per-mob roll in [0, 1) (no w.rnd draw).
static func hrand(o: Dictionary, salt: int) -> float:
	var h: int = (hash(str(o.id)) ^ (salt * 0x9E3779B1)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF # integer mix: nearby ids / salts give unrelated rolls
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Per-mob bravery in [0, 1) from o.wob (mk_mob draws it from w.rnd).
static func bravery(o: Dictionary) -> float:
	return fposmod(float(o.get("wob", 0.0)) * 7.31, 1.0)


static var _c_dm = null


static func _dm() -> Variant:
	if _c_dm == null:
		_c_dm = load("res://scripts/sim/duel.gd")
	return _c_dm


static var _c_cap = null


static func _cap():
	if _c_cap == null:
		_c_cap = load("res://scripts/sim/capture.gd")
	return _c_cap


# ======================================================================= per frame
## Called by mobs.gd update_mobs for every driven mob after its own AI produced [mx, mz, sp] and tgt
## (null when it has no target). Returns the reshaped [mx, mz, sp].
static func steer(w, o: Dictionary, tgt, mx: float, mz: float, sp: float, dt: float, t: float) -> Array:
	o.dodge = maxf(0.0, float(o.get("dodge", 0.0)) - dt)
	o.horn_cd = maxf(0.0, float(o.get("horn_cd", 0.0)) - dt)
	o.hornt = maxf(0.0, float(o.get("hornt", 0.0)) - dt)
	o.nofl = maxf(0.0, float(o.get("nofl", 0.0)) - dt)
	o.help_t = maxf(0.0, float(o.get("help_t", 0.0)) - dt)
	o.ai_t = float(o.get("ai_t", 0.0)) - dt
	if not o.has("sdir"):
		o.sdir = 1.0 if hrand(o, 11) < 0.5 else -1.0
	var spd: float = float(Ref.mob(o.kind).spd)
	if int(o.get("parts", 0)) & 2: # weapon arm cut off (dismember.gd): no more blows
		o.atk = maxf(float(o.atk), 1.0)
	var res := [mx, mz, sp]
	var D = _dm()
	if o.get("carry") != null: # dragging a captive home (capture.gd)
		res = _cap().carry_steer(w, o, spd, dt)
		o.press = false
		_flags(o)
		return res
	if float(o.get("flee", 0.0)) > 0:
		res = _flee(w, o, tgt, spd, dt)
		_flags(o)
		return res
	if tgt == null:
		o.press = false
		o.stance = "even"
		_da().idle(o, dt)
		if o.has("warb"): # batalla de la hueste (human_army.gd): manda la marcha
			_flags(o)
			return res
		if o.ai_t <= 0:
			o.ai_t = DECIDE_T
			_hunt_pick(w, o)
		var hres = _cap().hunt_steer(w, o, spd, dt)
		if hres != null:
			_flags(o)
			return hres
		res = _idle(w, o, mx, mz, sp, spd, t, dt)
		_flags(o)
		return res
	if o.ai_t <= 0:
		_decide(w, o, tgt)
		if float(o.get("flee", 0.0)) > 0:
			res = _flee(w, o, tgt, spd, dt)
			_flags(o)
			return res
	if not _da().owns(o):
		_flags(o)
		return res
	# the duel itself (Oathless DuelAI): spacing, strafing, reading the wind-up, feints, combos, ripostes
	var far := res
	var st: String = String(o.get("stance", "even"))
	var dx: float = tgt.pos.x - o.pos.x
	var dz: float = tgt.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l > 8.0 and st == "agr" and l > 0.01: # outnumbering: come at it from the side
		var a := FLANK * float(o.sdir)
		var ux := dx / l
		var uz := dz / l
		far = [ux * cos(a) + uz * sin(a), -ux * sin(a) + uz * cos(a), spd * RUSH_MUL]
	res = _da().fight(w, o, tgt, dt, far)
	_flags(o)
	return res


static var _c_tac = null


static func _tac():
	if _c_tac == null:
		_c_tac = load("res://scripts/sim/tactics.gd")
	return _c_tac


static var _c_da = null


static func _da():
	if _c_da == null:
		_c_da = load("res://scripts/sim/duel_ai.gd")
	return _c_da


## Push away from allies closer than SEP_R (list captured at the last decision).
static func _separation(o: Dictionary) -> Vector2:
	var v := Vector2.ZERO
	for e in o.get("near", []):
		if e.gone or e.dead:
			continue
		var ex: float = o.pos.x - e.pos.x
		var ez: float = o.pos.z - e.pos.z
		var el := JS.hypot(ex, ez)
		if el < SEP_R and el > 0.01:
			var k := (SEP_R - el) / SEP_R * 2.5
			v += Vector2(ex / el * k, ez / el * k)
	return v


# ======================================================================= decisions
static func _decide(w, o: Dictionary, tgt) -> void:
	o.ai_n = int(o.get("ai_n", 0)) + 1
	var n: int = o.ai_n
	o.ai_t = DECIDE_T * (0.8 + 0.4 * hrand(o, n * 5))
	var fac := faction(o.kind)
	var gp: Vector3 = o.pos
	var allies := 1
	var enemies := 0
	var near: Array = []
	var pressing := 0
	for e in w.ents:
		if e == o or e.gone or e.dead:
			continue
		var dd := JS.hypot(e.pos.x - gp.x, e.pos.z - gp.z)
		if dd > MORALE_R:
			continue
		if e.tame:
			if not e.get("ridden", false) and String(e.get("cap", "")) == "":
				enemies += 1
			continue
		if faction(e.kind) == fac and not e.get("folk", false) and String(e.get("cap", "")) == "":
			allies += 1
			if dd < SEP_R * 2:
				near.append(e)
			if bool(e.get("press", false)):
				pressing += 1
	for q in w.plist():
		if q.alive and JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z) < MORALE_R:
			enemies += 1
	if o.has("rwp") or o.has("rwd") or o.has("rwg") or o.has("rec"): # race wars / recruits: hostile mobs count too
		var rwm = load("res://scripts/sim/race_wars.gd").morale(w, o)
		if rwm is Array and rwm.size() == 4:
			allies = rwm[0]
			enemies = rwm[1]
			near = rwm[2]
			pressing = rwm[3]
	enemies = maxi(1, enemies)
	o.near = near
	o.allies = allies
	o.enemies = enemies
	var ratio := float(allies) / float(enemies)
	var hpf: float = float(o.hp) / maxf(1.0, float(o.max))
	var st := "even"
	if ratio >= AGR_RATIO and hpf >= LOW_HP:
		st = "agr"
	elif ratio <= CAU_RATIO or hpf < LOW_HP:
		st = "cau"
	if _camp_broken(w, o):
		st = "cau" # leader dead: the camp stays scared until it is repopulated (camps.gd)
	var no_arm: bool = (int(o.get("parts", 0)) & 2) != 0 and is_melee(o.kind)
	if no_arm:
		st = "cau"
	o.stance = st
	# horn (before fleeing: a leader calls for help instead of running)
	if can_horn(w, o) and (st == "cau" or hpf < 0.5):
		blow_horn(w, o)
	# flee
	if not is_leader(o.kind) and fac != "torre" and float(o.get("nofl", 0.0)) <= 0:
		var timid := bravery(o) < TIMID
		if no_arm or (st == "cau" and (hpf < FLEE_HP or (timid and ratio <= 0.5))):
			start_flee(w, o, tgt)
			return
	if hrand(o, n * 5 + 2) < 0.12:
		o.sdir = -float(o.get("sdir", 1.0))


## True when this mob's camp lost its leader and still has fighters (camps.gd lead_dead).
static func _camp_broken(w, o: Dictionary) -> bool:
	if o.get("camp") == null:
		return false
	var i := int(o.camp)
	if i < 0 or i >= w.camps.size():
		return false
	return bool(w.camps[i].get("lead_dead", false))


static func start_flee(w, o: Dictionary, tgt) -> void:
	o.flee = FLEE_T
	o.press = false
	if o.has("ml"):
		_da().interrupt(o)
	if tgt != null:
		o.fth = {"x": tgt.pos.x, "z": tgt.pos.z}
	w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.3, o.pos.z), "n": "¡Huye!", "e": ""})


static func _flee(w, o: Dictionary, tgt, spd: float, dt: float) -> Array:
	o.flee = float(o.flee) - dt
	o.press = false
	o.atk = maxf(float(o.atk), WINDUP + 0.1)
	if tgt != null:
		o.fth = {"x": tgt.pos.x, "z": tgt.pos.z}
	var th = o.get("fth")
	var gp: Vector3 = o.pos
	var ax := 0.0
	var az := 1.0
	if th != null:
		ax = gp.x - float(th.x)
		az = gp.z - float(th.z)
	var al := JS.hypot(ax, az)
	if al < 0.01:
		ax = sin(float(o.rot_y) + PI)
		az = cos(float(o.rot_y) + PI)
		al = 1.0
	ax /= al
	az /= al
	o.face = atan2(ax, az)
	if float(o.flee) <= 0:
		rally(w, o)
	return [ax, az, spd * 1.05]


## End of a flight: call allies within RALLY_R and come back angry.
static func rally(w, o: Dictionary) -> int:
	o.flee = 0.0
	o.nofl = NOFLEE_T
	o.angry = maxf(float(o.angry), 25.0)
	var n := alert_allies(w, o, RALLY_R, 25.0)
	if n > 0:
		load("res://scripts/sim/camps.gd").bmsg(w, o.pos.x, o.pos.z, "¡%s vuelve con refuerzos!" % load("res://scripts/sim/combat.gd").mob_name(o))
	return n


## Same-faction wild mobs within r: angry, aware, heading to o (o.help). Returns how many.
static func alert_allies(w, o: Dictionary, r: float, angry: float) -> int:
	var fac := faction(o.kind)
	if fac == "colina": # a recruit's rally must not turn the town guards on the player (recruits.gd has its horn)
		return 0
	var n := 0
	for e in w.ents:
		if e == o or e.gone or e.dead or e.tame or e.get("folk", false) or faction(e.kind) != fac:
			continue
		if String(e.get("cap", "")) != "":
			continue
		if JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) > r:
			continue
		e.angry = maxf(float(e.angry), angry)
		e.help = {"x": o.pos.x, "z": o.pos.z}
		e.help_t = HELP_T
		e.aw = maxf(float(e.get("aw", 0.0)), ALERT)
		e.aws = 2
		e.ai_t = 0.0
		n += 1
	return n


# ======================================================================= horns
## Leaders always carry a horn; otherwise the first of its faction to fight with no horn-bearer within HORN_R.
static func can_horn(w, o: Dictionary) -> bool:
	if float(o.get("horn_cd", 0.0)) > 0:
		return false
	if not (is_leader(o.kind) or bool(o.get("hornb", false))):
		if o.has("hornb"):
			return false
		o.hornb = true
		var fac := faction(o.kind)
		for e in w.ents:
			if e != o and not e.gone and not e.dead and not e.tame and faction(e.kind) == fac and (is_leader(e.kind) or bool(e.get("hornb", false))) \
					and JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < HORN_R:
				o.hornb = false
				return false
	var fcd: Dictionary = w.get_meta("horn_fcd", {})
	return w.T - float(fcd.get(faction(o.kind), -1e9)) >= HORN_FCD


## Blows the horn: allies within HORN_R come to help, the faction's settlements nearby raise the alarm.
## Returns how many mobs were alerted.
static func blow_horn(w, o: Dictionary) -> int:
	var fac := faction(o.kind)
	o.horn_cd = HORN_CD
	o.hornt = 1.4
	var fcd: Dictionary = w.get_meta("horn_fcd", {})
	fcd[fac] = w.T
	w.set_meta("horn_fcd", fcd)
	var p := Vector3(o.pos.x, o.pos.y + float(o.cy) * 2, o.pos.z)
	w.fx({"k": "horn", "x": o.pos.x, "z": o.pos.z, "p": p, "r": HORN_R, "fac": fac}) # fac: each race's own horn (samples.gd)
	var Camps = load("res://scripts/sim/camps.gd")
	Camps.bmsg(w, o.pos.x, o.pos.z, HORN_MSG, 0.15)
	var n := alert_allies(w, o, HORN_R, 30.0)
	for c in w.camps:
		var cf := String(c.get("civ", ""))
		if (cf if cf != "" else "gob") != fac:
			continue
		if JS.hypot(float(c.x) - o.pos.x, float(c.z) - o.pos.z) < float(c.get("R", 20.0)) + HORN_R:
			Camps.raise_alarm(w, c, HORN_ALARM)
	return n


# ======================================================================= idle: help, investigate, watch, patrol
static func _idle(w, o: Dictionary, mx: float, mz: float, sp: float, spd: float, t: float, dt: float) -> Array:
	var gp: Vector3 = o.pos
	# answering a horn / a rally
	var hp_ = o.get("help")
	if hp_ != null and float(o.help_t) > 0:
		var hx: float = float(hp_.x) - gp.x
		var hz: float = float(hp_.z) - gp.z
		var hl := JS.hypot(hx, hz)
		if hl > 5:
			var via = _tac().go_to(w, o, Vector3(float(hp_.x), gp.y, float(hp_.z)), spd, dt) # puertas y rodeos (tactics.gd)
			if via is Array:
				return via
			o.face = atan2(hx, hz)
			return [hx / hl, hz / hl, spd]
		o.help = null
	# suspicious: walk to the last stimulus, look around, then go back
	if int(o.get("aws", 0)) == 1 and o.get("inv") != null:
		var iv = o.inv
		var ix: float = float(iv.x) - gp.x
		var iz: float = float(iv.z) - gp.z
		var il := JS.hypot(ix, iz)
		if il > 1.5 and float(o.get("srch", 0.0)) <= 0:
			o.face = atan2(ix, iz)
			return [ix / il, iz / il, spd * 0.5]
		o.srch = float(o.get("srch", 0.0)) + dt
		o.rot_y += 0.03 * sin(t * 1.3 + float(o.wob)) # looking around
		return [0.0, 0.0, 0.0]
	if int(o.get("aws", 0)) == 0:
		o.srch = 0.0
	# patrol (camp scouts) or stand watch facing outward with a slow sweep
	var c = w.camps[o.camp] if o.get("camp") != null and int(o.camp) < w.camps.size() else null
	if c != null and o.get("perch") == null and not o.get("king", false) and hrand(o, 77) < PATROL_P and role(o.kind) in ["exp", "gue"]:
		var R: float = float(c.get("R", 20.0)) * 0.7
		var k: int = int(o.get("pw", int(hrand(o, 78) * 6)))
		var a: float = float(c.get("ga", 0.0)) + k * TAU / 6.0
		var px: float = float(c.x) + sin(a) * R - gp.x
		var pz: float = float(c.z) + cos(a) * R - gp.z
		var pl := JS.hypot(px, pz)
		if pl < 1.5:
			o.pw = (k + int(o.get("sdir", 1.0))) % 6
			if int(o.pw) < 0:
				o.pw = int(o.pw) + 6
		else:
			o.pw = k
			if not w.cols.blocked(gp.x + px / pl * 0.8, gp.z + pz / pl * 0.8, 0.3):
				return [px / pl, pz / pl, spd * 0.4]
	if sp < 0.3:
		var watch = o.get("watch")
		if watch == null:
			if c != null:
				watch = atan2(gp.x - float(c.x), gp.z - float(c.z))
			if watch != null:
				o.watch = watch
		if watch != null and o.get("perch") == null and not o.get("king", false):
			var want: float = float(watch) + sin(t * 0.25 + float(o.wob)) * 0.7
			o.rot_y += JS.wrap_a(want - float(o.rot_y)) * 0.03
	return [mx, mz, sp]


static func _hunt_pick(w, o: Dictionary) -> void:
	_cap().hunt_pick(w, o)


# ======================================================================= perception
## Per frame for driven mobs, before their AI (mobs.gd). Throttled to PERC_T.
static func perceive(w, o: Dictionary, dt: float) -> void:
	o.pt = float(o.get("pt", 0.0)) - dt
	if o.has("dst"):
		o.dst = maxf(0.0, float(o.dst) - DST_DECAY * dt)
	if not o.has("aws"):
		o.aws = 0
	if not o.has("aw"):
		o.aw = 0.0
	if float(o.angry) > 1.0: # hurt / horn / rally / camp reinforcements: they know
		o.aw = maxf(float(o.aw), ALERT)
	if float(o.pt) > 0:
		_keep_alert(o)
		return
	o.pt = PERC_T
	var gain := 0.0
	var stim = null
	var seen_q = null
	for q in w.targets():
		if not q.alive:
			continue
		var g := sense(w, o, q)
		if g > gain:
			gain = g
			stim = {"x": q.pos.x, "z": q.pos.z}
			if g >= 1.0:
				seen_q = q
	# knocked-out allies and fresh bodies in view
	if gain < SUSP * 2:
		var b = _body_seen(w, o)
		if b != null:
			gain = maxf(gain, SUSP * 2.2)
			stim = b
	var was: int = int(o.aws)
	o.inv_t = maxf(0.0, float(o.get("inv_t", 0.0)) - PERC_T)
	if gain > 0:
		o.aw = minf(2.0, float(o.aw) + gain * AW_GAIN * PERC_T)
		o.inv = stim
		o.inv_t = INV_T
		o.srch = 0.0
		if seen_q != null:
			o.lk = {"x": seen_q.pos.x, "z": seen_q.pos.z}
	else:
		# suspicious: no decay until it has searched the spot (or given up after INV_T s), then it fades fast
		var rate := AW_DECAY
		if was == 1 and o.get("inv") != null:
			if float(o.get("srch", 0.0)) >= SEARCH_T or float(o.inv_t) <= 0:
				rate *= 3.0
			else:
				rate = 0.0
		o.aw = maxf(0.0, float(o.aw) - rate * PERC_T)
	o.aws = 2 if float(o.aw) >= ALERT else (1 if float(o.aw) >= SUSP else 0)
	if o.aws == 2 and was != 2:
		w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.5, o.pos.z), "n": "!", "e": ""})
		_shout(w, o)
	if o.aws == 1 and was == 0:
		w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.5, o.pos.z), "n": "?", "e": ""})
	if o.aws == 0 and was > 0:
		o.inv = null
	_keep_alert(o)


static func _keep_alert(o: Dictionary) -> void:
	if int(o.get("aws", 0)) == 2:
		o.angry = maxf(float(o.angry), 0.6) # the existing AIs chase angry mobs' targets within 70 m


## A blow on o: its own people close by saw it. Those who were not busy come (angry above 1). A hunter
## (o.prey) mostly keeps its hunt, wary; it drops the prey and comes when it is close to the player or the
## victim, when the player is inside its camp, when there has been too much trouble (DISTURB blows seen
## recently, o.dst decays in perceive), or for about BLOW_PULL of them. Before this only the one hit reacted.
const BLOW_SEEN_R := 16.0
const HUNT_DROP_R := 5.0 # a hunter who sees you this close drops the hunt (mobs.gd, goblin_ai.gd)
const BLOW_NEAR_P := 10.0
const BLOW_NEAR_V := 6.0
const DISTURB := 3.0
const DST_DECAY := 0.2 # per second
const BLOW_PULL := 0.4

static func blow_seen(w, o: Dictionary) -> void:
	var fac := faction(o.kind)
	if fac == "":
		return
	for e in w.ents:
		if e == o or e.gone or e.dead or e.tame or e.get("folk", false) or faction(e.kind) != fac:
			continue
		if String(e.get("bond", "")) != "" or String(e.get("cap", "")) != "" or e.has("rwp"):
			continue # workers, captives, and war bands (race_wars.gd peels its own) stay out of it
		var dv: float = JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if dv >= BLOW_SEEN_R:
			continue
		e.dst = float(e.get("dst", 0.0)) + 1.0
		e.aw = maxf(float(e.get("aw", 0.0)), ALERT)
		e.aws = 2
		if e.get("prey") != null and not _drops_hunt(w, e, dv):
			continue # stays on its prey, but alert
		e.angry = maxf(float(e.angry), 3.0)
		e.prey = null


static func _drops_hunt(w, e: Dictionary, dv: float) -> bool:
	var P = w.P
	if JS.hypot(e.pos.x - P.pos.x, e.pos.z - P.pos.z) < BLOW_NEAR_P or dv < BLOW_NEAR_V:
		return true
	if float(e.get("dst", 0.0)) >= DISTURB:
		return true
	if e.get("camp") != null and int(e.camp) >= 0 and int(e.camp) < w.camps.size():
		var c = w.camps[int(e.camp)]
		if JS.hypot(P.pos.x - float(c.x), P.pos.z - float(c.z)) < float(c.get("R", 20.0)) + 4.0:
			return true
	return hrand(e, 9100 + int(float(e.dst) * 7.0)) < BLOW_PULL


## Shout: allies within SHOUT_R that can hear become alert too.
static func _shout(w, o: Dictionary) -> void:
	var fac := faction(o.kind)
	for e in w.ents:
		if e == o or e.gone or e.dead or e.tame or e.get("folk", false) or faction(e.kind) != fac:
			continue
		if JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < SHOUT_R and float(e.get("aw", 0.0)) < ALERT:
			e.aw = ALERT
			e.aws = 2
			e.inv = o.get("inv")
			e.lk = o.get("lk")


## How strongly o perceives target q this tick: >= 1 seen, (0, 1) heard / glimpsed, 0 nothing.
static func sense(w, o: Dictionary, q: Dictionary) -> float:
	var gp: Vector3 = o.pos
	var dx: float = q.pos.x - gp.x
	var dz: float = q.pos.z - gp.z
	# 3D distance with a "looking up" penalty (reach.gd): a flyer high up and far away goes unseen / is lost,
	# one hovering close overhead is still seen
	var d: float = load("res://scripts/sim/reach.gd").sight_dist(gp + Vector3(0, float(o.cy) * 1.6, 0), q.pos + Vector3(0, 1.2, 0))
	if d > 60:
		return 0.0
	var aws: int = int(o.get("aws", 0))
	var rng := sight(w, o) * stealth_mul(w, q)
	var ang := absf(JS.wrap_a(atan2(dx, dz) - float(o.rot_y))) if d > 0.01 else 0.0
	if aws == 2:
		rng *= ALERT_RANGE_MUL
		if d < rng * 0.6:
			ang = 0.0 # alert and close: they keep track all around
	if ang > CONE:
		rng *= PERIPH_MUL if ang < PERIPH else BEHIND_MUL
	if aws < 2: # they don't look up: someone flying high above is hard to notice
		rng *= high_mul(gp.y + float(o.cy) * 1.6, q.pos.y, Terrain.ground(q.pos.x, q.pos.z))
	var g := 0.0
	if d < rng and los(w, gp + Vector3(0, float(o.cy) * 1.6, 0), q.pos + Vector3(0, 1.2, 0)):
		g = 1.0 + (1.0 - d / rng) * 1.5
	var nr := noise_r(w, q)
	if d < nr:
		g = maxf(g, (1.0 - d / nr) * 0.9 + 0.15) if d > 2.0 else maxf(g, 1.2)
	return g


## Sight range of a humanoid (goblin_ai base_sight by role, elves +25 %), night / fog shortened.
static func sight(w, o: Dictionary) -> float:
	var r := role(o.kind)
	var s: float = 30.0 if r == "arq" else (32.0 if r == "exp" else (24.0 if r == "rey" else 26.0))
	if o.get("perch") != null:
		s += 8.0
	var fac := faction(o.kind)
	if fac == "elfo":
		s *= 1.25
	if w.is_night() and fac != "delfo" and fac != "torre":
		s *= NIGHT_MUL
	if o.get("lsl", false): # dormido (npc_life.gd): solo le despierta el ruido o alguien encima
		s *= 0.15
	return s


## Target visibility factor: sneaking players are hard to see, running ones easy; hidden / flying as goblin_ai.
static func stealth_mul(w, q: Dictionary) -> float:
	if q.has("pet"):
		return 1.0
	var m := 1.0
	if q.get("local", false):
		var P = w.P
		if P.sneak:
			m *= SNEAK_MUL * (0.7 if P.hs < 0.5 else 1.0) # crouched and still: harder yet
		elif P.hs > 7.5:
			m *= RUN_MUL
		m *= 1.0 - P.skv("sig") * 0.08 # Sigilo
		if P.fly:
			m *= 1.2
	elif q.get("sneak", false):
		m *= SNEAK_MUL
	return m


## Noise radius of a target (players only; pets: walking).
static func noise_r(w, q: Dictionary) -> float:
	if q.has("pet"):
		return NOISE.walk
	if q.get("local", false):
		var P = w.P
		if P.chan != null or P.cast_t > 0:
			return NOISE.cast
		if P.atk != null or P.kick_t > 0 or P.hurt_t > 0:
			return NOISE.fight
		if P.hs < 0.5:
			return NOISE.sneak * 0.5
		if P.sneak:
			return NOISE.sneak
		return NOISE.run if P.hs > 7.5 else NOISE.walk
	if q.get("sneak", false):
		return NOISE.sneak
	return NOISE.run if float(q.get("hs", 0.0)) > 7.5 else NOISE.walk


## Line of sight between two points: terrain samples along the ray, then every blocking collider circle
## (walls, gate posts, trees, cell bars) the ray crosses below its top (3.5 m over the ground).
static func los(w, a: Vector3, b: Vector3) -> bool:
	var dx := b.x - a.x
	var dz := b.z - a.z
	var d := Vector2(dx, dz).length()
	var n := clampi(int(d / 2.5), 2, 16)
	for i in range(1, n):
		var k := float(i) / n
		if Terrain.ground(a.x + dx * k, a.z + dz * k) > a.y + (b.y - a.y) * k - 0.15:
			return false
	if w.cols == null or d < 0.01:
		return true
	var L2 := d * d
	var steps := int(d / 8.0) + 1
	for i in steps + 1:
		var k0 := float(i) / steps
		for c in w.cols.near_cols(a.x + dx * k0, a.z + dz * k0):
			if c.off or c.nb:
				continue
			var t := clampf(((float(c.x) - a.x) * dx + (float(c.z) - a.z) * dz) / L2, 0.0, 1.0)
			if t * d < 1.0 or (1.0 - t) * d < 1.0:
				continue # the eyes' / the target's own spot
			var px := a.x + dx * t
			var pz := a.z + dz * t
			if JS.hypot(px - float(c.x), pz - float(c.z)) < float(c.r) and a.y + (b.y - a.y) * t < Terrain.ground(px, pz) + 3.5:
				return false
	return true


## A knocked-out ally or a fresh body of its faction in view; its position or null.
static func _body_seen(w, o: Dictionary):
	var fac := faction(o.kind)
	var gp: Vector3 = o.pos
	var sr := sight(w, o) * 0.8
	for e in w.ents:
		if e == o or e.gone or String(e.get("cap", "")) == "" or faction(e.kind) != fac:
			continue
		if _in_view(w, o, e.pos, sr):
			return {"x": e.pos.x, "z": e.pos.z}
	for b in w.get_meta("bodies", []):
		if String(b.fac) == fac and w.T - float(b.t) < BODY_T and _in_view(w, o, Vector3(b.x, b.y, b.z), sr):
			return {"x": b.x, "z": b.z}
	return null


static func _in_view(w, o: Dictionary, p: Vector3, r: float) -> bool:
	var dx: float = p.x - o.pos.x
	var dz: float = p.z - o.pos.z
	var d := JS.hypot(dx, dz)
	if d > r:
		return false
	if d > 1 and absf(JS.wrap_a(atan2(dx, dz) - float(o.rot_y))) > CONE:
		return false
	return los(w, o.pos + Vector3(0, float(o.cy) * 1.6, 0), p + Vector3(0, 0.4, 0))


## Combat.kill hook: a humanoid's body is remembered BODY_T s (seen by its faction → suspicion).
static func on_death(w, o: Dictionary) -> void:
	if not is_humanoid(o.kind) or o.get("tame", false):
		return
	var b: Array = w.get_meta("bodies", [])
	var keep: Array = []
	for x in b:
		if w.T - float(x.t) < BODY_T:
			keep.append(x)
	keep.append({"fac": faction(o.kind), "x": o.pos.x, "y": o.pos.y, "z": o.pos.z, "t": w.T})
	if keep.size() > 24:
		keep = keep.slice(keep.size() - 24)
	w.set_meta("bodies", keep)


## Sight range factor for a target high above the viewer's eyes: full up to HIGH_FREE m, down to
## 1 - HIGH_CUT at HIGH_FULL m and above (nobody scans the sky).
const HIGH_FREE := 6.0
const HIGH_FULL := 18.0
const HIGH_CUT := 0.8
## Height = above the viewer's eyes AND above the ground under the target (a hilltop is not "the sky").
static func high_mul(eye_y: float, q_y: float, ground_y := -INF) -> float:
	var hgt := minf(q_y - eye_y, q_y - ground_y)
	return 1.0 - HIGH_CUT * clampf((hgt - HIGH_FREE) / (HIGH_FULL - HIGH_FREE), 0.0, 1.0)


## Animals (mobs.gd generic branch): within range they need a clear line of sight and a short while to
## notice you (o.ntc): ANIMAL_NOTICE s at the edge of their range, about a third of that up close.
const ANIMAL_NOTICE := 0.9
static func animal_notice(w, o: Dictionary, q, d: float, rng: float, dt: float) -> bool:
	var eye := Vector3(o.pos.x, o.pos.y + maxf(0.9, float(o.cy) * 1.6), o.pos.z)
	if d > 3.0 and not los(w, eye, q.pos + Vector3(0, 1.6, 0)): # your head over a bump is enough
		o.ntc = maxf(0.0, float(o.get("ntc", 0.0)) - dt)
		return false
	o.ntc = float(o.get("ntc", 0.0)) + dt
	if d < 4.0: # right beside it: no delay
		return true
	return float(o.ntc) >= ANIMAL_NOTICE * clampf(d / maxf(rng, 0.01), 0.35, 1.0)


## Generic-branch range multiplier for animals (mobs.gd RNG table): sneaking players are noticed closer.
static func animal_sense(w, q) -> float:
	if q == null or not q.get("local", false):
		var sn: bool = q != null and q.get("sneak", false)
		return (SNEAK_MUL * 1.4 if sn else 1.0) * BushCover.sense_mul(w, q, sn)
	# Metido en una mata del valle se te nota menos (bush_cover.gd).
	return (SNEAK_MUL * 1.4 if w.P.sneak else 1.0) * BushCover.sense_mul(w, q, w.P.sneak)


## Unaware or suspicious (a sneak attack works on it).
static func unaware(o: Dictionary) -> bool:
	return int(o.get("aws", 2 if float(o.get("angry", 0.0)) > 0 else 0)) < 2 and float(o.get("angry", 0.0)) <= 1.0


# ======================================================================= visuals state
## Guard raised (duel_ai.gd fighter state).
static func guard_up(o: Dictionary) -> bool:
	return o.has("ml") and bool(o.ml.g)


static func _flags(o: Dictionary) -> void:
	var f := 0
	if guard_up(o) and float(o.get("flee", 0.0)) <= 0:
		f |= AF_GUARD
	if float(o.get("wind", 0.0)) > 0:
		f |= AF_WIND
	if float(o.get("flee", 0.0)) > 0:
		f |= AF_FLEE
	if float(o.get("hornt", 0.0)) > 0:
		f |= AF_HORN
	if float(o.get("dodge", 0.0)) > 0:
		f |= AF_DODGE
	if o.get("carry") != null:
		f |= AF_CARRY
		if bool(o.get("cshl", false)):
			f |= AF_SHOULDER
	var aws: int = int(o.get("aws", 0))
	if aws == 1:
		f |= AF_SUSP
	elif aws == 2:
		f |= AF_ALERT
	f |= int(o.get("af", 0)) & AF_SLEEP
	if float(o.get("flee", 0.0)) <= 0:
		f |= _da().af_bits(o) # swing phase / type / side, stagger, feint (duel_ai.gd)
	o.af = f
