## Swordsmen that duel like Oathless's DuelAI (scripts/ai/duel_ai.gd, ai_profile.gd; not in mundo.html; user
## request: "enemies with swords should fight like enemies in Oathless"). Every armed melee humanoid (owns():
## goblin / race warriors, scouts, shield-bearers and leaders, orcs, spectral knights, hill-town men and
## recruits) gets a fighter state o.ml and this brain instead of the old timer blow; the old AIs (goblin_ai.gd,
## mobs.gd, race_wars.gd, dungeon_sim.gd) still choose whom to fight and how to get there.
##
## Fighter (the same rules as the player's, melee.gd / duel.gd): ph "" / "wind" / "rel" / "rec" with Melee.times
## for its weapon (npc_weapon), slash / overhead / stab (ty), heavy (hv), riposte / counter / combo windups;
## a guard (g) that parries for PARRY_WINDOW s and blocks while held, whiffs cost stamina and a lockout; a
## stamina pool (st, regen 22/s after .8 s); stagger (stg: no attacks, the guard can come up).
##
## Brain (Oathless): it only sees the target as it was reaction_time s ago (snapshots in ml.seen), so a feint
## fools it like it fools a person. One decision per incoming swing: guard (timed by parry_lead and
## timing_error), chamber, step out (dodge), stab into a feinter's windup, or nothing. After a parry it may
## riposte (a counter when it reads the direction); it attacks every think_min..think_max s when in reach with
## mixed types, feints (feint_chance) and morphs (morph_chance), heavies against a guard, combos out of a
## recovery (combo_chance; more after a hit), and after each exchange it pauses and often steps back. Footwork:
## it keeps just inside its own reach, never closer than bodies allow, strafes, and backs out when tired
## (retreat_stamina). A group takes one ring slot each: one presses when cautious, two when even, three
## when they outnumber the target, and the rest wait. A solid hit that leaves them wounded, still short of
## a rout, steps them back off the target for a moment.
## Skill comes from the profile (AIProfile presets by level: recruit < 6 ≤ soldier < 15 ≤ veteran < 28 ≤
## champion; leaders and spectral knights one step up; shield-bearers guard more, scouts dodge more).
##
## Host-authoritative (co-op clients only see o.af bits, af_bits()). Randomness: NpcAI.hrand with a per-mob
## counter (no w.rnd draws).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Melee := preload("res://scripts/sim/melee.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Reach := preload("res://scripts/sim/reach.gd") # vertical reach: no blows on a flyer overhead

const PARRY_WINDOW := 0.4
const PERFECT_WINDOW := 0.09
const BLOCK_MAX := 2.0
const BLOCK_HOLD_ST := 6.0
const WHIFF_LOCK := 0.55
const WHIFF_ST := 6.0
const GUARD_ARC := 1.2217304763960306
const RIPOSTE_WINDOW := 0.45
const GUARD_BREAK_STUN := 1.0
const MAX_ST := 100.0
const REGEN := 22.0
const REGEN_DELAY := 0.8
const SWING_ST := 6.0
const WHIFF_SWING_ST := 8.0
const DODGE_ST := 14.0
const DODGE_T := 0.35
const DODGE_PUSH := 6.5
const HEAVY_ST := 4.0
const HIT_ARC := 0.9
const SEEN_KEEP := 1.2
const MAX_PRESSING := 2
const WAIT_GAP := 2.2
const RING_R := 3.1 # where a group stands around a target while it closes (yaw 0 is +Z)
const EXCHANGE_PAUSE := 2.0
## Footwork in reach is a calm walk (share of the creature's speed); only the lunge into a swing is quick.
const FOOT := 0.36
const COMMITTED := 0.55
const LUNGE := 2.2
const APPROACH_PAD := 3.0
const ENGAGE_PAD := 4.5
# o.af bits (npc_ai.gd AF_* keep 1..256)
const AF_GUARD := 1
const AF_WIND := 2
const AF_DODGE := 16
const AF_REL := 512
const AF_REC := 1024
const AF_STAG := 2048
const AF_FEINT := 4096
const AF_OV := 8192
const AF_PK := 16384
const AF_LEFT := 32768
const AF_RIP := 65536
const AF_HEAVY := 131072
const AF_MELEE := AF_REL | AF_REC | AF_STAG | AF_FEINT | AF_OV | AF_PK | AF_LEFT | AF_RIP | AF_HEAVY

## Oathless AIProfile presets: recruit, soldier, veteran, champion.
const PROFILES := [
	{"name": "recluta", "react": 0.38, "parry": 0.35, "chamber": 0.0, "lead_min": 0.03, "lead_max": 0.40, "terr": 0.12,
		"feint": 0.05, "morph": 0.0, "adapt": 0.0, "riposte": 0.3, "combo": 0.03, "dodge": 0.03, "aggr": 0.4,
		"think_min": 1.0, "think_max": 2.0, "tired": 0.25, "hold": 0.0, "heavy": 0.05},
	{"name": "soldado", "react": 0.30, "parry": 0.55, "chamber": 0.02, "lead_min": 0.03, "lead_max": 0.26, "terr": 0.06,
		"feint": 0.15, "morph": 0.05, "adapt": 0.3, "riposte": 0.6, "combo": 0.15, "dodge": 0.06, "aggr": 0.5,
		"think_min": 0.7, "think_max": 1.5, "tired": 0.25, "hold": 0.15, "heavy": 0.12},
	{"name": "veterano", "react": 0.24, "parry": 0.70, "chamber": 0.06, "lead_min": 0.03, "lead_max": 0.22, "terr": 0.04,
		"feint": 0.25, "morph": 0.10, "adapt": 0.6, "riposte": 0.8, "combo": 0.3, "dodge": 0.10, "aggr": 0.65,
		"think_min": 0.55, "think_max": 1.2, "tired": 0.25, "hold": 0.25, "heavy": 0.18},
	{"name": "campeón", "react": 0.20, "parry": 0.82, "chamber": 0.10, "lead_min": 0.03, "lead_max": 0.18, "terr": 0.025,
		"feint": 0.30, "morph": 0.15, "adapt": 0.8, "riposte": 0.9, "combo": 0.4, "dodge": 0.12, "aggr": 0.7,
		"think_min": 0.45, "think_max": 1.0, "tired": 0.25, "hold": 0.3, "heavy": 0.22},
]
const TIER_LVL := [6, 15, 28]


static var _c_npc = null


static func _npc():
	if _c_npc == null:
		_c_npc = load("res://scripts/sim/npc_ai.gd")
	return _c_npc


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


# ======================================================================= who
## Armed melee humanoids with a weapon arm: they duel (also recruits, hill men and dungeon knights).
static func owns(o: Dictionary) -> bool:
	if o.get("folk", false) or o.get("boss", false) or String(o.get("rides", "")) != "":
		return false
	if int(o.get("parts", 0)) & 2: # no weapon arm (dismember.gd)
		return false
	if o.get("tame", false) and not o.has("rec"):
		return false
	return _npc().is_melee(String(o.kind))


## The weapon type its swings are timed with (melee.gd TIMES).
static func npc_weapon(kind: String) -> String:
	var N = _npc()
	var role: String = N.role(kind)
	if _knight(kind) or kind == "orco_jefe":
		return "mandoble"
	if role == "exp":
		return "daga"
	var civ := Ref.civ_of(kind)
	if kind == "orco" or civ == "orco" or civ == "enano":
		return "hacha"
	if civ == "elfo" or civ == "delfo":
		return "elfica"
	return "espada"


## Spectral knights (and kinds built on their body, `look`): greatsword, veteran at least.
static func _knight(kind: String) -> bool:
	return kind == "caballero_espectral" or String(Ref.mob(kind).get("look", "")) == "caballero_espectral"


## Skill profile from level, role and stance (Oathless AIProfile.preset).
static func profile(o: Dictionary) -> Dictionary:
	var lv: int = int(o.get("lvl", 1))
	var tier := 0
	for x in TIER_LVL:
		if lv >= int(x):
			tier += 1
	var N = _npc()
	var role: String = N.role(String(o.kind))
	if role == "rey" or _knight(String(o.kind)) or String(o.kind) == "orco_jefe":
		tier += 1
	if _knight(String(o.kind)):
		tier = maxi(tier, 2)
	var p: Dictionary = PROFILES[clampi(tier, 0, 3)].duplicate()
	p.tier = clampi(tier, 0, 3)
	if role == "esc":
		p.parry = minf(0.95, float(p.parry) + 0.1)
		p.hold = float(p.hold) + 0.3
		p.aggr = float(p.aggr) - 0.1
	elif role == "exp":
		p.dodge = minf(0.5, float(p.dodge) * 2.5 + 0.05)
		p.aggr = float(p.aggr) + 0.1
	match String(o.get("stance", "even")):
		"agr":
			p.aggr = minf(0.95, float(p.aggr) + 0.15)
		"cau":
			p.aggr = maxf(0.1, float(p.aggr) - 0.2)
			p.parry = minf(0.95, float(p.parry) + 0.1)
	return p


## The fighter state (created on first use).
static func st(o: Dictionary) -> Dictionary:
	if not o.has("ml"):
		o.ml = {"ph": "", "t": 0.0, "wu": 0.0, "rl": 0.0, "rc": 0.0, "ty": "sl", "sd": 1.0, "n": 0, "hit": false,
			"done": false, "cb": false, "rip": false, "ctr": false, "hv": false, "mph": false, "fat": -1.0, "mat": -1.0,
			"mty": "sl", "g": false, "gt": 0.0, "gh": 0.0, "gok": false, "glk": 0.0, "hthr": false, "rp": 0.0, "rty": "",
			"st": MAX_ST, "sr": 0.0, "stg": 0.0, "fnt": 0.0, "ck": 0.0, "rn": 0, "seen": [], "ans_id": -1,
			"ans": "none", "lead": 0.0, "terr": 0.0, "fh": 0.0, "lst": "", "think": 0.6, "strafe": 0.0, "strt": 0.0,
			"back": -1.0, "fup": false, "hvn": false, "cdec": false, "rpl": false, "rin": 0.0, "wait": false,
			"prs": true, "pct": 0.0, "tk": "", "side": 1.0, "xh": 0, "lph": ""}
	return o.ml


static func _roll(o: Dictionary) -> float:
	var m: Dictionary = st(o)
	m.rn = int(m.rn) + 1
	return _npc().hrand(o, 7000 + int(m.rn))


static func _range(o: Dictionary, a: float, b: float) -> float:
	return a + (b - a) * _roll(o)


static func spend(o: Dictionary, n: float) -> void:
	var m := st(o)
	m.st = maxf(0.0, float(m.st) - n)
	m.sr = REGEN_DELAY


## Staggered (Duel.stun) or otherwise stopped: the swing and the guard are lost.
static func interrupt(o: Dictionary) -> void:
	var m := st(o)
	m.ph = ""
	m.t = 0.0
	m.g = false
	m.rp = 0.0
	m.fat = -1.0
	m.mat = -1.0
	o.wind = 0.0


static func guarding(o: Dictionary, from: Vector3) -> bool:
	if not o.has("ml") or not bool(o.ml.g) or int(o.get("parts", 0)) & 1: # off arm cut off: no guard
		return false
	return _frontal(o, from)


static func _frontal(o: Dictionary, from: Vector3) -> bool:
	var dx: float = from.x - o.pos.x
	var dz: float = from.z - o.pos.z
	if JS.hypot(dx, dz) < 0.01:
		return true
	return absf(JS.wrap_a(atan2(dx, dz) - float(o.rot_y))) <= GUARD_ARC


static func reach_of(o: Dictionary, ty: String = "sl") -> float:
	var r: float = float(o.r) + (1.35 if o.get("gob", false) else 1.4)
	if o.get("aurora_duel", false):
		r = 1.67
	if ty == "pk":
		r += 0.35
	if npc_weapon(String(o.kind)) == "mandoble":
		r += 0.3
	return r


# ======================================================================= blows on it
## A blow arriving at swordsman e from attacker a = {pos, ty, sd, hv, dmg}: a counter's windup, its guard
## (perfect parry / parry / held block / guard break) or a chamber. Returns {res}: "hit", "break", "parry",
## "perfect", "block", "chamber" or "counter". On a hit its windup is broken off and it reels HIT_STUN s.
static func receive(w, e: Dictionary, a: Dictionary) -> Dictionary:
	var m := st(e)
	var from: Vector3 = a.pos
	var front := _frontal(e, from)
	var c: Vector3 = a.get("point", Vector3(e.pos.x, e.pos.y + float(e.cy), e.pos.z))
	var near := JS.hypot(w.P.pos.x - e.pos.x, w.P.pos.z - e.pos.z) < 45
	var drain: float = _duel().PARRY_DRAIN_BASE + float(a.get("dmg", 10.0)) * _duel().PARRY_DRAIN_PER_DMG
	if bool(a.get("hv", false)):
		drain *= Melee.HEAVY_DRAIN_MULT
	if front and String(m.ph) == "wind":
		if bool(m.ctr):
			spend(e, drain * Melee.COUNTER_DRAIN_MULT)
			if float(m.st) > 0:
				_fx(w, near, c, "parry", "Contra", false)
				return {"res": "counter"}
		elif float(m.t) <= Melee.CHAMBER_WINDOW and float(m.st) >= Melee.CHAMBER_ST and not bool(m.rip) \
				and Melee.mirrors(String(a.get("ty", "sl")), float(a.get("sd", 1.0)), String(m.ty), float(m.sd)):
			spend(e, Melee.CHAMBER_ST)
			m.rip = true
			m.wu = minf(float(m.wu), float(m.t) + Melee.CHAMBER_FOLLOWUP)
			m.fat = -1.0
			m.mat = -1.0
			_fx(w, near, c, "parry", "¡Contragolpe en espejo!", true)
			return {"res": "chamber"}
	if guarding(e, from):
		var perfect: bool = float(m.gt) <= PERFECT_WINDOW
		var held: bool = float(m.gt) > PARRY_WINDOW
		if perfect:
			drain *= _duel().PERFECT_DRAIN_MULT
		elif held:
			drain *= _duel().HELD_BLOCK_DRAIN_MULT
		spend(e, drain)
		if float(m.st) <= 0:
			m.g = false
			if near:
				w.fx({"k": "gbreak", "p": c})
				w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "¡Guardia rota!", "e": ""})
			_duel().stun(e, GUARD_BREAK_STUN)
			return {"res": "break"}
		m.gok = true
		m.xh = int(m.xh) + 1
		if held:
			if near:
				w.fx({"k": "block", "p": c})
				w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "Bloquea", "e": ""})
			return {"res": "block"}
		m.rp = RIPOSTE_WINDOW
		m.rty = String(a.get("ty", "sl"))
		if not bool(m.hthr):
			m.g = false # the guard drops, ready to strike back
		_fx(w, near, c, "parry", "¡Parada perfecta!" if perfect else "Para", perfect)
		return {"res": "perfect" if perfect else "parry"}
	# struck
	m.xh = int(m.xh) + 1
	if String(m.ph) != "rel":
		if String(m.ph) == "wind" or String(m.ph) == "rec":
			m.ph = ""
			e.wind = 0.0
		m.stg = maxf(float(m.stg), Melee.HIT_STUN)
		m.g = false
		_after_hit(e)
	return {"res": "hit"}


static func _fx(w, near: bool, c: Vector3, k: String, txt: String, perfect: bool) -> void:
	if not near:
		return
	w.fx({"k": k, "p": c, "perfect": perfect})
	w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": txt, "e": ""})


## Just hit: one who expects the follow-up raises the guard at once (it comes up during the reeling).
static func _after_hit(e: Dictionary) -> void:
	var m := st(e)
	var p := profile(e)
	if float(m.fh) > 0.3:
		return
	if _roll(e) < float(p.parry) * float(p.adapt) + 0.1 * float(p.parry):
		_raise(e, 0.35, p, false)


# ======================================================================= the target, as seen
## What can be seen of a target right now: {ph, ty, sd, n, pt (time in phase), pd (phase length), g (guard),
## open (reeling), reach (its threat distance to e's centre), r (body radius)}.
static func view(w, o: Dictionary, tgt: Dictionary) -> Dictionary:
	var v := {"ph": "", "ty": "sl", "sd": 1.0, "n": -1, "pt": 0.0, "pd": 0.0, "g": false, "open": false, "reach": 2.6, "r": 0.45, "hv": false}
	var A = null
	if tgt.get("local", false):
		var P = w.P
		A = P.atk
		v.g = P.grd
		v.open = P.stun > 0 or float(P.stg) > 0
		var W: Dictionary = Ref.wpn(P.held_w()) if String(P.hand) != "baculo" else {}
		v.reach = (float(W.get("reach", 1.9)) if not W.is_empty() else 1.6) + float(o.r) * 0.7
		if A != null and A.has("n"):
			v.n = int(A.n)
	elif tgt.has("pet") or tgt.has("kind"):
		var e: Dictionary = tgt.pet if tgt.has("pet") else tgt
		v.r = float(e.get("r", 0.6))
		v.reach = (reach_of(e) if owns(e) else float(e.get("r", 0.6)) + 1.4)
		if owns(e):
			var m := st(e)
			v.g = bool(m.g)
			v.open = float(m.stg) > 0 or _duel().is_stunned(e)
			if String(m.ph) != "":
				v.ph = String(m.ph)
				v.ty = String(m.ty)
				v.sd = float(m.sd)
				v.n = int(m.n) + hash(String(e.id)) % 100000 * 1000
				v.hv = bool(m.hv)
				v.pt = float(m.t)
				v.pd = float(m.wu) if v.ph == "wind" else (float(m.rl) if v.ph == "rel" else float(m.rc))
		else:
			v.open = _duel().is_stunned(e)
			if float(e.get("wind", 0.0)) > 0:
				v.ph = "wind"
				v.n = int(round((float(w.T) + float(e.wind)) * 4.0)) # the expected impact, constant through one windup
				v.pd = _duel().WINDUP
				v.pt = _duel().WINDUP - float(e.wind)
		return v
	else:
		var cn = Coop.of(w)
		if cn != null:
			var rr = cn.remotes.get(String(tgt.get("id", "")))
			if rr != null:
				A = rr.get("atk")
				if A != null and not A.has("n"):
					A.n = int(rr.get("an", 0)) + 1
					rr.an = A.n
				if A != null:
					v.n = int(A.n)
	if A != null and A.has("wu"):
		var ph := Melee.phase(A)
		v.ph = ph
		v.ty = String(A.get("ty", "sl"))
		v.sd = float(A.get("side", 1))
		v.hv = bool(A.get("big", false))
		var t: float = float(A.t)
		if ph == "wind":
			v.pt = t
			v.pd = float(A.wu)
		elif ph == "rel":
			v.pt = t - float(A.wu)
			v.pd = float(A.rl)
		else:
			v.pt = t - float(A.wu) - float(A.rl)
			v.pd = float(A.rc)
	return v


static func _tpos(tgt: Dictionary) -> Vector3:
	if tgt.has("pet"):
		return tgt.pet.pos
	return tgt.pos


static func _key(tgt: Dictionary) -> String:
	if tgt.has("pet"):
		return String(tgt.pet.id)
	return String(tgt.get("id", ""))


static func _remember(o: Dictionary, v: Dictionary) -> void:
	var m := st(o)
	var seen: Array = m.seen
	v.t = float(m.ck)
	seen.append(v)
	while seen.size() > 2 and float(m.ck) - float(seen[0].t) > SEEN_KEEP:
		seen.pop_front()


## The latest sighting old enough to have been reacted to.
static func _perceive(o: Dictionary, p: Dictionary) -> Dictionary:
	var m := st(o)
	var cut: float = float(m.ck) - float(p.react)
	var out := {}
	for s in m.seen:
		if float(s.t) > cut:
			break
		out = s
	return out


static func _learn(o: Dictionary, seen: Dictionary) -> void:
	if seen.is_empty():
		return
	var m := st(o)
	var now: String = String(seen.ph)
	if String(m.lst) == "wind" and now != "wind":
		if now == "rel":
			m.fh = lerpf(float(m.fh), 0.0, 0.3)
		elif not bool(seen.open):
			m.fh = lerpf(float(m.fh), 1.0, 0.5)
	m.lst = now


# ======================================================================= per frame
## No target: the swing and guard wind down, stamina comes back.
static func idle(o: Dictionary, dt: float) -> void:
	if not o.has("ml"):
		return
	var m := st(o)
	_timers(o, m, dt)
	if String(m.ph) != "" or bool(m.g):
		interrupt(o)
	m.seen = []


static func _timers(o: Dictionary, m: Dictionary, dt: float) -> void:
	m.ck = float(m.ck) + dt
	m.stg = maxf(0.0, float(m.stg) - dt)
	m.glk = maxf(0.0, float(m.glk) - dt)
	m.rp = maxf(0.0, float(m.rp) - dt)
	m.fnt = maxf(0.0, float(m.fnt) - dt)
	m.sr = maxf(0.0, float(m.sr) - dt)
	if float(m.sr) <= 0 and String(m.ph) == "" and not bool(m.g):
		m.st = minf(MAX_ST, float(m.st) + REGEN * dt)


## The duel for armed humanoid o against tgt (a plist / targets entry, or another creature). `far` is the
## [mx, mz, sp] its own AI wanted (used to close in from afar). Returns [mx, mz, sp].
static func fight(w, o: Dictionary, tgt: Dictionary, dt: float, far: Array = []) -> Array:
	var m := st(o)
	var p := profile(o)
	_timers(o, m, dt)
	o.atk = maxf(float(o.atk), 0.5) # the old timer blow never fires for a swordsman
	var tp := _tpos(tgt)
	var dx: float = tp.x - o.pos.x
	var dz: float = tp.z - o.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var ux := dx / l
	var uz := dz / l
	o.face = atan2(dx, dz)
	var v := view(w, o, tgt)
	m.tgg = bool(v.g)
	_remember(o, v)
	if int(m.xh) != int(m.get("xs", 0)):
		m.xs = int(m.xh)
		if not bool(m.fup) and float(m.rp) <= 0:
			exchange_over(o, p)
	var seen := _perceive(o, p)
	_learn(o, seen)
	_pressing(w, o, tgt, dt)
	if l > reach_of(o) + ENGAGE_PAD + 2.0:
		if String(m.ph) == "" and not bool(m.g):
			o.wind = 0.0
			if int(o.get("ring", 1)) > 1:
				return _ring_step(o, ux, uz, l, RING_R, String(o.get("stance", "even")) == "agr")
			if far.size() >= 3:
				return far
			return [ux, uz, float(Ref.mob(o.kind).get("spd", 5.0))]
	if float(o.get("dodge", 0.0)) > 0:
		_advance(w, o, tgt, v, l, dt, p)
		return [0.0, 0.0, 0.0]
	if float(m.stg) <= 0:
		_defend(w, o, seen, v, l, p)
		if Reach.vertical_ok(o, tp): # a flyer out of reach overhead: no swings (tactics.gd holds instead)
			_riposte(o, dt, p)
			_attack_ai(o, seen, v, l, dt, p)
	_advance(w, o, tgt, v, l, dt, p)
	_tend_guard(o, seen, dt, p)
	_telegraph(w, o, l)
	return _move(o, v, seen, l, ux, uz, dt, p, far)


## How many of this group may swing at once. Cautious holds to one; outnumbering allows a third.
static func _press_cap(o: Dictionary) -> int:
	match String(o.get("stance", "even")):
		"cau":
			return 1
		"agr":
			return 3
		_:
			return MAX_PRESSING


## Wounded (or stepping back from a wound): they give the turn to someone still fresh.
static func _hurt(o: Dictionary) -> bool:
	return float(o.hp) / maxf(1.0, float(o.get("max", 1.0))) < _npc().LOW_HP or float(o.get("yie", 0.0)) > 0.0


## A real blow that leaves them hurt, but not yet broken, steps them off the target. A rout stays in npc_ai.gd.
static func _note_hurt(w, o: Dictionary) -> void:
	var N = _npc()
	var hpf: float = float(o.hp) / maxf(1.0, float(o.get("max", 1.0)))
	var prev: float = float(o.get("yhp", hpf))
	o.yhp = hpf
	if float(o.get("yie", 0.0)) > 0.0 or float(o.get("flee", 0.0)) > 0.0:
		return
	if hpf >= prev - 0.04 or hpf >= N.HURT_LINE or hpf < N.FLEE_HP:
		return
	o.yie = N.YIELD_T
	interrupt(o)
	if JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) < 45.0:
		w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.3, o.pos.z), "n": "¡Retrocede!", "e": ""})


## Even places around the target, stable by id, so the group does not reshuffle every step. Alone: stay on the bearing they have.
static func _slot_of(o: Dictionary, tp: Vector3, mates: Array) -> float:
	if mates.size() <= 1:
		return atan2(o.pos.x - tp.x, o.pos.z - tp.z)
	var ids: Array = []
	for e in mates:
		ids.append(String(e.get("id", "")))
	ids.sort()
	var si: int = ids.find(String(o.get("id", "")))
	if si < 0:
		si = 0
	return float(si) * TAU / float(mates.size())


## Group fights: ring slots, and only the nearest fresh fighters press. Ties break by id, so equal distances still take turns.
static func _pressing(w, o: Dictionary, tgt: Dictionary, dt: float) -> void:
	var m := st(o)
	var k := _key(tgt)
	m.tk = k
	o.yie = maxf(0.0, float(o.get("yie", 0.0)) - dt)
	_note_hurt(w, o)
	m.pct = float(m.pct) - dt
	if float(m.pct) > 0:
		if float(o.get("yie", 0.0)) > 0.0:
			m.wait = true
			m.prs = false
			o.press = false
		return
	m.pct = 0.4
	var tp := _tpos(tgt)
	var fac: String = _npc().faction(String(o.kind))
	var mates: Array = [o]
	for e in w.ents:
		if e == o or e.gone or e.dead or not e.has("ml"):
			continue
		if String(e.ml.get("tk", "")) != k or _npc().faction(String(e.kind)) != fac:
			continue
		if JS.hypot(tp.x - e.pos.x, tp.z - e.pos.z) > 14.0:
			continue
		mates.append(e)
	o.slot = _slot_of(o, tp, mates)
	o.ring = mates.size()
	var mine_d := JS.hypot(tp.x - o.pos.x, tp.z - o.pos.z)
	var mine_hurt := _hurt(o)
	var mine_id := String(o.get("id", ""))
	var ahead := 0
	for e in mates:
		if String(e.get("id", "")) == mine_id:
			continue
		if float(e.get("yie", 0.0)) > 0.0:
			continue
		var eh: bool = _hurt(e)
		var ed := JS.hypot(tp.x - e.pos.x, tp.z - e.pos.z)
		var better := false
		if eh != mine_hurt:
			better = not eh
		elif absf(ed - mine_d) > 0.35:
			better = ed < mine_d
		else:
			better = String(e.get("id", "")) < mine_id
		if better:
			ahead += 1
	m.wait = float(o.get("yie", 0.0)) > 0.0 or ahead >= _press_cap(o)
	m.prs = not bool(m.wait)
	o.press = bool(m.prs)


## Step toward this fighter's place on the ring: close or give ground radially, and walk around rather than through the target.
static func _ring_step(o: Dictionary, ux: float, uz: float, l: float, rad: float, rush: bool) -> Array:
	var bear := atan2(-ux, -uz)
	var diff := JS.wrap_a(float(o.get("slot", bear)) - bear)
	var radial := clampf((l - rad) / 1.6, -1.0, 1.0)
	var lat := clampf(diff / 0.55, -1.0, 1.0)
	var mx := ux * radial - uz * lat
	var mz := uz * radial + ux * lat
	var nl := JS.hypot(mx, mz)
	if nl < 0.08:
		return [0.0, 0.0, 0.0]
	var spd: float = float(Ref.mob(o.kind).get("spd", 5.0))
	if rush and l > rad + 2.0:
		spd *= _npc().RUSH_MUL
	elif l < rad + 1.4:
		spd *= FOOT
	return [mx / nl, mz / nl, spd]


# ======================================================================= defence
static func _defend(w, o: Dictionary, seen: Dictionary, v: Dictionary, l: float, p: Dictionary) -> void:
	var m := st(o)
	if seen.is_empty() or String(seen.ph) != "wind":
		return
	if int(seen.n) != int(m.ans_id):
		m.ans_id = int(seen.n)
		_plan(o, seen, l, p)
	var ans := String(m.ans)
	if ans == "none" or ans == "done":
		return
	var age: float = float(m.ck) - float(seen.t)
	var left: float = float(seen.pd) - (float(seen.pt) + age) + float(m.terr)
	if l - float(v.reach) > 0.8:
		return # out of its reach: nothing to answer yet
	if ans == "stuff":
		if String(m.ph) == "":
			_begin(o, false, p, "pk")
		m.ans = "done"
		return
	if left > float(m.lead):
		return
	if String(m.ph) == "wind" and float(m.wu) - float(m.t) < left:
		m.ans = "done" # its own swing lands first and breaks theirs off
		return
	if ans == "chamber" and String(m.ph) == "":
		_begin(o, false, p, String(seen.ty), -float(seen.sd))
	elif ans == "dodge" and float(m.st) >= DODGE_ST and String(m.ph) != "rel":
		_dodge(w, o, l)
	else:
		_raise(o, maxf(left, 0.0), p, true)
	m.ans = "done"


static func _plan(o: Dictionary, seen: Dictionary, l: float, p: Dictionary) -> void:
	var m := st(o)
	m.terr = _range(o, -float(p.terr), float(p.terr))
	if _roll(o) < float(p.adapt) * float(m.fh):
		m.ans = "stuff"
		return
	var tired := float(m.st) < MAX_ST * float(p.tired)
	if _roll(o) < float(p.dodge) * (2.0 if tired else 1.0):
		m.ans = "dodge"
		m.lead = _range(o, 0.12, 0.25)
		return
	var r := _roll(o)
	if float(m.stg) > 0 or bool(m.g):
		r *= 1.0 - float(p.adapt) * 0.4
	if r < float(p.chamber):
		m.ans = "chamber"
		m.lead = _range(o, 0.08, Melee.CHAMBER_WINDOW - 0.03)
	elif r < float(p.chamber) + float(p.parry):
		m.ans = "parry"
		m.lead = _range(o, float(p.lead_min), float(p.lead_max))
	else:
		m.ans = "none"


## Puts the guard up for a blow expected in `left` s, held a little past it (expects_feints: held long).
static func _raise(o: Dictionary, left: float, p: Dictionary, may_hold: bool) -> void:
	var m := st(o)
	if float(m.glk) > 0 or String(m.ph) == "rel" or int(o.get("parts", 0)) & 1:
		return
	if String(m.ph) == "wind":
		if bool(m.rip) or float(m.st) < Melee.FEINT_ST:
			return
		spend(o, Melee.FEINT_ST) # dropping a windup into a parry is a feint
		m.fnt = Melee.FEINT_POSE_T
	m.ph = ""
	o.wind = 0.0
	var expects: bool = may_hold and float(p.hold) > 0 and _roll(o) < float(p.adapt) * float(m.fh)
	var hold: float = BLOCK_MAX if expects else float(p.hold)
	if o.kind == "gob_esc" or _npc().role(String(o.kind)) == "esc":
		hold += 0.4
	if bool(m.g):
		m.gh = maxf(float(m.gh), float(m.ck) + left + hold)
		m.hthr = bool(m.hthr) or expects
		return
	m.g = true
	m.gt = 0.0
	m.gok = false
	m.hthr = expects
	m.gh = float(m.ck) + left + hold


static func _tend_guard(o: Dictionary, seen: Dictionary, dt: float, p: Dictionary) -> void:
	var m := st(o)
	if not bool(m.g):
		return
	m.gt = float(m.gt) + dt
	if float(m.gt) > PARRY_WINDOW:
		spend(o, BLOCK_HOLD_ST * dt)
	# the swing takes longer than it looked (a heavy, a slow weapon): keep the guard up until it lands
	if not seen.is_empty() and String(seen.ph) == "wind" and int(seen.n) == int(m.ans_id) and float(p.hold) > 0:
		var age: float = float(m.ck) - float(seen.t)
		var lands: float = float(m.ck) + maxf(float(seen.pd) - float(seen.pt) - age, 0.0) + float(p.hold) * 0.5
		m.gh = maxf(float(m.gh), minf(lands, float(m.ck) - float(m.gt) + BLOCK_MAX))
	var down: bool = (float(m.ck) >= float(m.gh) and float(m.gt) >= PARRY_WINDOW) or float(m.gt) >= BLOCK_MAX \
		or (float(m.gt) > PARRY_WINDOW and float(m.st) <= MAX_ST * 0.12)
	if down:
		m.g = false
		m.hthr = false
		if not bool(m.gok):
			spend(o, WHIFF_ST)
			m.glk = WHIFF_LOCK


static func _dodge(w, o: Dictionary, l: float) -> void:
	var m := st(o)
	spend(o, DODGE_ST)
	m.ph = ""
	m.g = false
	o.wind = 0.0
	o.dodge = DODGE_T
	var f: float = float(o.face)
	var ux := sin(f)
	var uz := cos(f)
	var sd: float = 1.0 if _roll(o) < 0.5 else -1.0
	o.kx = float(o.kx) + (-ux * 0.85 + uz * sd * 0.55) * DODGE_PUSH
	o.kz = float(o.kz) + (-uz * 0.85 - ux * sd * 0.55) * DODGE_PUSH
	if JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) < 45:
		w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.3, o.pos.z), "n": "Esquiva", "e": ""})


# ======================================================================= offence
static func _riposte(o: Dictionary, dt: float, p: Dictionary) -> void:
	var m := st(o)
	if float(m.rp) <= 0:
		m.rpl = false
		return
	if not bool(m.rpl):
		m.rpl = true
		m.rin = _range(o, 0.0, 0.2) if _roll(o) < float(p.riposte) else INF
	m.rin = float(m.rin) - dt
	if float(m.rin) <= 0 and String(m.ph) == "":
		var ty := ""
		if _roll(o) < float(p.parry) * float(p.adapt):
			ty = String(m.rty) # back the way the blow came: a counter
		m.g = false
		_begin(o, false, p, ty)


static func _attack_ai(o: Dictionary, seen: Dictionary, v: Dictionary, l: float, dt: float, p: Dictionary) -> void:
	var m := st(o)
	var ph := String(m.ph)
	if ph == "wind":
		_continue(o, seen, p)
		return
	if ph == "rec":
		if String(m.lph) == "rel" and not bool(m.cdec):
			m.cdec = true
			_combo(o, seen, v, l, p)
		return
	m.cdec = false
	if ph != "" or bool(m.g) or float(m.rp) > 0 or seen.is_empty() or bool(m.wait):
		return
	m.think = float(m.think) - dt
	if float(m.think) > 0:
		return
	if l > reach_of(o) + float(v.r) * 0.3:
		return
	if (String(seen.ph) == "wind" or String(seen.ph) == "rel") and not bool(m.fup):
		return
	if float(m.st) < MAX_ST * float(p.tired):
		return
	m.think = _range(o, float(p.think_min), float(p.think_max))
	if bool(v.open):
		m.think = float(m.think) * 0.6
	if bool(m.fup) or bool(m.hvn) or _roll(o) < float(p.aggr):
		_begin(o, not bool(m.fup), p)
		m.fup = false


static func _combo(o: Dictionary, seen: Dictionary, v: Dictionary, l: float, p: Dictionary) -> void:
	var m := st(o)
	if float(m.st) < MAX_ST * float(p.tired) or l > reach_of(o) + float(v.r) * 0.3 + 0.8: # the next swing lunges in
		return
	var chance: float = float(p.combo)
	if not bool(m.hit):
		if not seen.is_empty() and String(seen.ph) == "wind":
			return
		chance = minf(chance * 2.0, 0.9) if bool(v.open) else chance * 0.3
	else:
		chance = minf(0.9, chance * 1.5)
	if _roll(o) < chance:
		_begin(o, false, p, "", 0.0, true)


## Starts a swing (ty "" = picked by weights: slashes alternate sides, overhead and stab mixed in).
static func _begin(o: Dictionary, tricks: bool, p: Dictionary, ty: String = "", sd: float = 0.0, combo: bool = false) -> void:
	var m := st(o)
	var cost: float = SWING_ST + (Melee.COMBO_ST if combo else 0.0)
	if float(m.st) < cost or float(m.stg) > 0:
		return
	var riposte: bool = float(m.rp) > 0
	if ty == "":
		var r := _roll(o) * 2.8
		ty = "sl" if r < 1.2 else ("ov" if r < 2.0 else "pk")
		if ty == String(m.ty) and _roll(o) < 0.4: # mix it up
			ty = "ov" if ty == "sl" else ("pk" if ty == "ov" else "sl")
	var heavy: bool = bool(m.hvn)
	m.hvn = false
	if not riposte and not heavy and tricks:
		heavy = _roll(o) < float(p.heavy) * (2.5 if bool(m.get("tgg", false)) else 1.0)
	if heavy and float(m.st) < cost + HEAVY_ST + WHIFF_SWING_ST:
		heavy = false
	spend(o, cost + (HEAVY_ST if heavy else 0.0))
	var T := npc_weapon(String(o.kind))
	var tm := Melee.times(T, ty, heavy)
	var wu: float = tm[0]
	var landed: bool = bool(m.hit)
	m.ctr = false
	if riposte:
		m.ctr = ty == String(m.rty)
		wu *= Melee.COUNTER_WINDUP_MULT if bool(m.ctr) else Melee.RIPOSTE_WINDUP_MULT
		m.rp = 0.0
	elif combo:
		wu *= Melee.COMBO_WINDUP_MULT if landed else Melee.COMBO_MISS_WINDUP_MULT
		if landed:
			wu = maxf(wu, Melee.COMBO_MIN_WINDUP)
	if ty == "sl":
		m.side = -float(m.side)
	m.sd = sd if sd != 0.0 else (float(m.side) if ty == "sl" else 1.0)
	m.ph = "wind"
	m.t = 0.0
	m.wu = wu
	m.rl = tm[1]
	m.rc = tm[2]
	m.ty = ty
	m.n = int(m.n) + 1
	m.hit = false
	m.done = false
	m.cb = combo
	m.rip = riposte
	m.hv = heavy
	m.mph = false
	m.fat = -1.0
	m.mat = -1.0
	m.g = false
	m.wn = false
	if tricks and not riposte and not heavy:
		var r := _roll(o)
		if r < float(p.feint) and float(m.st) >= Melee.FEINT_ST * 2.0:
			m.fat = _range(o, 0.45, 0.85)
		elif r < float(p.feint) + float(p.morph):
			m.mat = _range(o, 0.2, 0.5)
			var others := ["sl", "ov", "pk"]
			others.erase(ty)
			m.mty = others[0] if _roll(o) < 0.5 else others[1]


static func _continue(o: Dictionary, seen: Dictionary, p: Dictionary) -> void:
	var m := st(o)
	var prog: float = float(m.t) / maxf(0.001, float(m.wu))
	if float(m.fat) >= 0 and prog >= float(m.fat):
		m.fat = -1.0
		if not bool(m.rip) and float(m.st) >= Melee.FEINT_ST:
			spend(o, Melee.FEINT_ST)
			m.ph = ""
			m.fnt = Melee.FEINT_POSE_T
			o.wind = 0.0
			m.fup = true # swing for real while their guard is still recovering
			m.think = _range(o, 0.0, 0.15)
			m.feints = int(m.get("feints", 0)) + 1
	elif float(m.mat) >= 0 and prog >= float(m.mat):
		m.mat = -1.0
		if not bool(m.rip) and not bool(m.mph) and prog <= Melee.MORPH_CUTOFF and float(m.st) >= Melee.MORPH_ST:
			spend(o, Melee.MORPH_ST)
			var tm := Melee.times(npc_weapon(String(o.kind)), String(m.mty), bool(m.hv))
			m.ty = String(m.mty)
			m.sd = float(m.side) if m.ty == "sl" else 1.0
			m.mph = true
			m.wu = maxf(float(tm[0]) + Melee.MORPH_DELAY, float(m.t) + Melee.MORPH_DELAY)
			m.rl = tm[1]
			m.rc = tm[2]
			m.wn = false
			m.morphs = int(m.get("morphs", 0)) + 1


## The swing's clock: windup → release (the blow lands HIT_AT into it) → recovery.
static func _advance(w, o: Dictionary, tgt: Dictionary, v: Dictionary, l: float, dt: float, p: Dictionary) -> void:
	var m := st(o)
	m.lph = String(m.ph)
	match String(m.ph):
		"wind":
			m.t = float(m.t) + dt
			if float(m.t) >= float(m.wu):
				m.t = float(m.t) - float(m.wu)
				m.ph = "rel"
				o.wind = 0.0
				o.sw = 1.0
				var f: float = float(o.face)
				o.kx = float(o.kx) + sin(f) * LUNGE
				o.kz = float(o.kz) + cos(f) * LUNGE
				m.swings = int(m.get("swings", 0)) + 1
		"rel":
			var previous := float(m.t)
			m.t = previous + dt
			if not bool(m.done):
				if o.get("aurora_duel", false) and tgt.get("local", false):
					var blade := preload("res://scripts/game/aurora_duel_foe.gd")
					var point := blade.closest(o, previous, minf(float(m.t), float(m.rl)), _tpos(tgt))
					if point != Vector3.INF:
						m.done = true
						_deliver(w, o, tgt, point)
				elif float(m.t) >= float(m.rl) * float(Melee.HIT_AT.get(String(m.ty), 0.4)):
					m.done = true
					if l <= reach_of(o, String(m.ty)) + float(v.r) * 0.3 + 0.3 and Reach.vertical_ok(o, _tpos(tgt)) \
							and absf(JS.wrap_a(atan2(_tpos(tgt).x - o.pos.x, _tpos(tgt).z - o.pos.z) - float(o.rot_y))) <= HIT_ARC:
						_deliver(w, o, tgt)
				if String(m.ph) != "rel":
					return # parried: staggered
			if float(m.t) >= float(m.rl):
				m.t = float(m.t) - float(m.rl)
				m.ph = "rec"
				if not bool(m.hit):
					m.rc = float(m.rc) * Melee.WHIFF_RECOVERY_MULT
					spend(o, WHIFF_SWING_ST)
		"rec":
			m.t = float(m.t) + dt
			if float(m.t) >= float(m.rc):
				m.ph = ""
				m.t = 0.0


## The blow lands on tgt: through the player's guard (damage_player), a pet's, or another swordsman's.
static func _deliver(w, o: Dictionary, tgt: Dictionary, point := Vector3.INF) -> void:
	var m := st(o)
	var def: Dictionary = Ref.mob(o.kind)
	var dmg: float = (float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.get("dmg", 8.0))) * float(Melee.TYPE_DMG.get(String(m.ty), 1.0))
	if bool(m.hv):
		dmg *= Melee.HEAVY_DMG_MULT
	if o.get("poi", 0):
		dmg *= 0.75
	var tp := _tpos(tgt)
	var dx: float = tp.x - o.pos.x
	var dz: float = tp.z - o.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var nx := dx / l
	var nz := dz / l
	var a := {"pos": o.pos, "ty": String(m.ty), "sd": float(m.sd), "hv": bool(m.hv), "dmg": dmg}
	m.xh = int(m.xh) + 1
	var ent = tgt.pet if tgt.has("pet") else (tgt if tgt.has("kind") else null)
	if ent != null and owns(ent):
		var g: Dictionary = receive(w, ent, a)
		var res: String = g.res
		if res != "hit" and res != "break":
			m.hit = true
			_duel().stun(o, Melee.PARRIED_RECOIL * (Melee.PERFECT_RECOIL_MULT if res == "perfect" else 1.0))
			o.kx = float(o.kx) - nx * 2.0
			o.kz = float(o.kz) - nz * 2.0
			return
	m.hit = true
	if ent != null and not tgt.has("pet"):
		load("res://scripts/sim/race_wars.gd").strike(w, o, ent, dmg, nx, nz)
		return
	if tgt.get("local", false):
		w.P.inc = {"t": w.T, "ty": String(m.ty), "sd": float(m.sd), "hv": bool(m.hv)}
		if point != Vector3.INF:
			w.P.inc.point = point
	var res2: String = load("res://scripts/sim/capture.gd").mob_strike(w, o, tgt, dmg, nx, nz)
	if res2 == "hit" or res2 == "" or res2 == "break":
		o.kx = float(o.kx) - nx * 1.2
		o.kz = float(o.kz) - nz * 1.2
	_duel().after_mob_hit(w, o, res2, nx, nz)
	if res2 == "parry" or res2 == "perfect" or res2 == "block":
		m.hit = true


## o.wind (seconds to the blow while winding up within reach of a player) and the "wind" telegraph fx.
static func _telegraph(w, o: Dictionary, l: float) -> void:
	var m := st(o)
	if String(m.ph) != "wind":
		o.wind = 0.0
		return
	var left := maxf(0.01, float(m.wu) - float(m.t))
	if l > reach_of(o, String(m.ty)) + _duel().WIND_SLACK + 1.0:
		o.wind = 0.0
		return
	o.wind = left
	if not bool(m.get("wn", false)):
		m.wn = true
		if JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) < 45:
			w.fx({"k": "wind", "id": o.id, "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.3, o.pos.z), "d": left,
				"x": o.pos.x, "z": o.pos.z, "r": float(o.r) + 0.4, "ty": String(m.ty)})


# ======================================================================= footwork
static func _move(o: Dictionary, v: Dictionary, seen: Dictionary, l: float, ux: float, uz: float, dt: float, p: Dictionary, far: Array) -> Array:
	var m := st(o)
	var spd: float = float(Ref.mob(o.kind).get("spd", 5.0))
	var my := reach_of(o)
	var want := my - 0.25
	var tired := float(m.st) < MAX_ST * float(p.tired)
	if tired:
		want = float(v.reach) + 0.9
	elif float(m.ck) < float(m.back) and not bool(v.open) and (seen.is_empty() or String(seen.ph) != "wind"):
		want = maxf(want, float(v.reach) + 0.3)
	if float(o.get("yie", 0.0)) > 0.0:
		want = maxf(want, float(v.reach) + 2.6) # a wound: step off, then come back
	if bool(m.wait):
		want = maxf(want, float(v.reach) + WAIT_GAP)
	var min_d: float = float(o.r) * 0.7 + float(v.r) + 0.55
	want = maxf(want, min_d + 0.2)
	# A group keeps its spoke. A lone fighter still uses the old approach and the strafe.
	var ringed: bool = int(o.get("ring", 1)) > 1 and String(m.ph) == ""
	if not ringed and l > want + APPROACH_PAD and far.size() >= 3 and float(far[2]) > 0:
		return far
	var mx := 0.0
	var mz := 0.0
	var fwd := 0.0
	var s := spd * FOOT
	if ringed:
		var step: Array = _ring_step(o, ux, uz, l, want, false)
		mx = float(step[0])
		mz = float(step[1])
		s = float(step[2])
	else:
		if l > want + 0.15:
			fwd = 1.0
		elif l < want - 0.45:
			fwd = -0.7
		if l < min_d:
			fwd = -1.0
		m.strt = float(m.strt) - dt
		if float(m.strt) <= 0:
			m.strt = _range(o, 0.8, 2.0)
			var r := _roll(o)
			m.strafe = -0.5 if r < 0.33 else (0.5 if r > 0.67 else 0.0)
		var side: float = float(m.strafe)
		if bool(m.wait):
			side = float(o.get("sdir", 1.0)) * 0.6
		# right of the facing (atan2(x, z) convention)
		var rx := uz
		var rz := -ux
		mx = ux * fwd + rx * side
		mz = uz * fwd + rz * side
		if l > want + 1.2:
			s = spd * (0.6 if l < want + APPROACH_PAD else 1.0)
		if tired and fwd < 0:
			s = spd * 0.45
	var sep: Vector2 = _npc()._separation(o)
	mx += sep.x
	mz += sep.y
	var nl := JS.hypot(mx, mz)
	if nl < 0.05:
		return [0.0, 0.0, 0.0]
	mx /= nl
	mz /= nl
	if String(m.ph) != "" or bool(m.g) or float(m.stg) > 0:
		s *= COMMITTED
	return [mx, mz, s]


## An exchange ended (a blow landed or was guarded, either way): pause, often a step back (Oathless).
static func exchange_over(o: Dictionary, p: Dictionary) -> void:
	var m := st(o)
	m.think = maxf(float(m.think), _range(o, float(p.think_min), float(p.think_max)) * EXCHANGE_PAUSE * 0.5)
	if _roll(o) < (1.0 - float(p.aggr)) * 0.8 + 0.2:
		m.back = float(m.ck) + _range(o, 0.5, 1.2)


## o.af bits of the fighter state, for the visuals and co-op clients (npc_ai.gd _flags ORs them in).
static func af_bits(o: Dictionary) -> int:
	if not o.has("ml"):
		return 0
	var m: Dictionary = o.ml
	var f := 0
	match String(m.ph):
		"wind":
			f |= AF_WIND
		"rel":
			f |= AF_REL
		"rec":
			f |= AF_REC
	if bool(m.g):
		f |= AF_GUARD
	if float(m.stg) > 0 or _duel().is_stunned(o):
		f |= AF_STAG
	if float(m.fnt) > 0:
		f |= AF_FEINT
	if String(m.ph) != "":
		if String(m.ty) == "ov":
			f |= AF_OV
		elif String(m.ty) == "pk":
			f |= AF_PK
		if float(m.sd) < 0:
			f |= AF_LEFT
		if bool(m.rip):
			f |= AF_RIP
		if bool(m.hv):
			f |= AF_HEAVY
	if float(o.get("dodge", 0.0)) > 0:
		f |= AF_DODGE
	return f
