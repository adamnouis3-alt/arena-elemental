## Melee à la Chivalry 2 / Oathless (not in the reference; user request: "enemies with swords should fight like
## enemies in Oathless ... feints with Q, combos with scroll up / scroll down"). This replaces the old swing
## model (one timed animation + a cooldown) with Oathless's fighter state machine (scripts/combat/fighter.gd):
##
##   WINDUP   the swing is drawn back and readable. It can be feinted (Q, or by raising the guard: that is a
##            feint into a parry) or morphed into another attack (press another attack before MORPH_CUTOFF).
##   RELEASE  the blade is live; the blow lands at HIT_AT of the release. Committed.
##   RECOVERY follow-through. Another attack pressed here (or buffered during the release) chains straight into
##            the next swing (a combo) instead of waiting out the recovery; the guard can come up.
##
## Attack types (o.ty / P.atk.ty): "sl" slash (left click; consecutive slashes alternate sides), "ov" overhead
## (wheel up), "pk" stab (wheel down). A slash held HEAVY_HOLD s into its windup turns heavy (P.atk.big: the
## weapon's own heavy move, slower windup).
##
## Timings are Oathless's AttackData per weapon (TIMES: windup, release, recovery in seconds and the weapon's
## heft) at its Chivalry 2 tempo (WINDUP_SCALE 1.2, RELEASE_SCALE 1.5, RECOVERY_SCALE 1.15, CombatTuning).
## Our weapon types map onto Oathless weapons: puno fists, daga dagger, katana falchion, espada arming sword,
## lanza spear, hacha war axe, mandoble greatsword, elfica falchion lightened (heft .9). The rules numbers are
## CombatTuning's: feint 12 stamina / .1 s, morph 8 stamina / cutoff .6 / +.08 s, combos ×1 after a hit ×1.2
## after a miss and never under .6 s after a hit, whiffs recover ×1.3, ripostes wind up ×.75, a riposte in the
## same direction as the parried blow is a counter (×.6, and its windup turns blows aside), a chamber is the
## mirrored attack started at most .25 s before the blow lands (15 stamina; the counter lands .15 s later).
##
## The player's swing lives in P.atk = {w, id, t, dur, hits, big, side, st?, q, p, ty, wu, rl, rc, n, hit, cb,
## rip, ctr, mph, nx}; `p` is the pose progress (pose_p: windup, strike and follow-through mapped onto the hero's
## swing curves) and `hits` the release fractions of `dur` where blows land. NPC swordsmen use the same tables
## through duel_ai.gd. No w.rnd draws here.
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")

# ---- tempo (CombatTuning) ----
const WINDUP_SCALE := 1.2
const RELEASE_SCALE := 1.5
const RECOVERY_SCALE := 1.15
const WHIFF_RECOVERY_MULT := 1.3
## Oathless AttackData per weapon type: [windup, release, recovery] for overhead / slash / stab, and heft.
const TIMES := {
	"puno": {"h": 0.88, "ov": [0.34, 0.16, 0.26], "sl": [0.28, 0.16, 0.24], "pk": [0.24, 0.14, 0.22]},
	"daga": {"h": 0.88, "ov": [0.36, 0.18, 0.28], "sl": [0.30, 0.18, 0.24], "pk": [0.26, 0.16, 0.24]},
	"katana": {"h": 0.96, "ov": [0.50, 0.23, 0.36], "sl": [0.40, 0.23, 0.32], "pk": [0.38, 0.20, 0.32]},
	"elfica": {"h": 0.9, "ov": [0.50, 0.23, 0.36], "sl": [0.40, 0.23, 0.32], "pk": [0.38, 0.20, 0.32]},
	"espada": {"h": 1.05, "ov": [0.45, 0.22, 0.32], "sl": [0.36, 0.22, 0.28], "pk": [0.32, 0.18, 0.28]},
	"lanza": {"h": 1.05, "ov": [0.60, 0.25, 0.45], "sl": [0.50, 0.25, 0.42], "pk": [0.42, 0.20, 0.36]},
	"hacha": {"h": 1.04, "ov": [0.65, 0.25, 0.50], "sl": [0.55, 0.25, 0.45], "pk": [0.45, 0.20, 0.40]},
	"mandoble": {"h": 1.1, "ov": [0.68, 0.27, 0.50], "sl": [0.58, 0.27, 0.46], "pk": [0.48, 0.22, 0.42]},
}
## Where in the release the blade meets the target (CombatTuning: a slash crosses mid-sweep, overhead_sweep .35,
## stab_start .45).
const HIT_AT := {"sl": 0.4, "ov": 0.35, "pk": 0.45}
## Damage of each type relative to the slash (Oathless arming sword: overhead 34 / slash 27 / stab 24).
const TYPE_DMG := {"sl": 1.0, "ov": 1.26, "pk": 0.9}
# ---- rules (CombatTuning) ----
const FEINT_ST := 12.0
const FEINT_RECOVERY := 0.1
const MORPH_ST := 8.0
const MORPH_CUTOFF := 0.6
const MORPH_DELAY := 0.08
const COMBO_ST := 4.0 # Oathless combo_stamina 8, halved: here every swing already costs the weapon's own stamina
const COMBO_WINDUP_MULT := 1.0
const COMBO_MISS_WINDUP_MULT := 1.2
const COMBO_MIN_WINDUP := 0.6
const HEAVY_HOLD := 0.18
const HEAVY_WINDUP_MULT := 1.5
const HEAVY_DMG_MULT := 1.3
const HEAVY_DRAIN_MULT := 1.5
const RIPOSTE_WINDUP_MULT := 0.75
const COUNTER_WINDUP_MULT := 0.6
const COUNTER_DRAIN_MULT := 0.6
const CHAMBER_WINDOW := 0.25
const CHAMBER_ST := 15.0
const CHAMBER_FOLLOWUP := 0.15
const INPUT_BUFFER := 0.2
const HIT_STUN := 0.35
const PARRIED_RECOIL := 0.3
const PERFECT_RECOIL_MULT := 1.6
const FEINT_POSE_T := 0.3
## Stamina of a swing, as a share of the weapon's WPN.st: the overhead is the tiring one, the stab the cheap one.
const TYPE_ST := {"sl": 1.0, "ov": 1.5, "pk": 0.8}
const BIG_ST := 3.0
## Hero swing curves (hero_model.gd): pose progress at the end of the windup and of the strike, per curve.
const POSE_W := {"ov": [0.45, 0.7], "pk": [0.35, 0.55], "puno": [0.45, 0.7], "daga": [0.15, 0.85], "elfica": [0.22, 0.6],
	"katana": [0.3, 0.62], "espada": [0.35, 0.65], "lanza": [0.35, 0.55], "hacha": [0.42, 0.7], "mandoble": [0.45, 0.68]}
const POSE_BIG := {"elfica": [0.32, 0.55], "espada": [0.1, 0.85], "hacha": [0.05, 0.9], "mandoble": [0.5, 0.65], "daga": [0.1, 0.9]}


# ======================================================================= tables
static func style_ty(style: String) -> String:
	return style if style == "ov" or style == "pk" else "sl"


## [windup, release, recovery] seconds of a fresh swing of this type with weapon type T (heavy: windup ×1.5).
static func times(T: String, ty: String, heavy: bool = false) -> Array:
	var tb: Dictionary = TIMES.get(T, TIMES.espada)
	var a: Array = tb.get(ty, tb.sl)
	var h: float = float(tb.h)
	var wu: float = float(a[0]) * WINDUP_SCALE * h * (HEAVY_WINDUP_MULT if heavy else 1.0)
	return [wu, float(a[1]) * RELEASE_SCALE * h, float(a[2]) * RECOVERY_SCALE * h]


## The direction a chamber must come from: the same type, and for slashes the other side (a slash from the
## attacker's right arrives on the defender's left).
static func mirrors(ty_a: String, sd_a: float, ty_d: String, sd_d: float) -> bool:
	if ty_a != ty_d:
		return false
	return ty_a != "sl" or signf(sd_a) != signf(sd_d)


## "wind", "rel" or "rec" for a swing dictionary with wu / rl / rc / t.
static func phase(A) -> String:
	if A == null or not (A is Dictionary) or not A.has("wu"):
		return ""
	var t: float = float(A.t)
	if t < float(A.wu):
		return "wind"
	if t < float(A.wu) + float(A.rl):
		return "rel"
	return "rec"


## Pose progress 0..1 of a swing: the windup, strike and follow-through stretched onto the hero's swing curve
## (POSE_W), so a long windup is a long, readable draw-back.
static func pose_p(A: Dictionary) -> float:
	if not A.has("wu"):
		return clampf(float(A.t) / maxf(0.001, float(A.dur)), 0.0, 1.0)
	var w: String = String(A.get("w", "espada"))
	var key: String = String(A.get("st", "")) if String(A.get("st", "")) != "" else w
	var pw: Array = POSE_BIG.get(w, POSE_W.get(w, [0.35, 0.65])) if A.get("big", false) else POSE_W.get(key, [0.35, 0.65])
	var t: float = float(A.t)
	var wu: float = float(A.wu)
	var rl: float = float(A.rl)
	var rc: float = maxf(0.001, float(A.rc))
	if t < wu:
		return float(pw[0]) * t / maxf(0.001, wu)
	if t < wu + rl:
		return float(pw[0]) + (float(pw[1]) - float(pw[0])) * (t - wu) / maxf(0.001, rl)
	return minf(1.0, float(pw[1]) + (1.0 - float(pw[1])) * (t - wu - rl) / rc)


## Re-lays a swing out after its windup / release / recovery changed: total length and blow times.
static func layout(A: Dictionary) -> void:
	A.dur = float(A.wu) + float(A.rl) + float(A.rc)
	var n: int = int(A.get("nh", 1))
	var hits: Array = []
	for i in n:
		var at: float = float(HIT_AT.get(String(A.ty), 0.4)) if n == 1 else (i + 0.5) / float(n)
		hits.append((float(A.wu) + float(A.rl) * at) / float(A.dur))
	A.hits = hits


## A swing dictionary for a remote co-op player's "mel" message (coop.gd), for its HeroVisual and the host's AIs.
static func remote_atk(T: String, big: bool, sd: int, st: String) -> Dictionary:
	var ty := style_ty(st)
	var tm := times(T, ty, big)
	var A := {"w": T, "t": 0.0, "big": big, "side": sd if sd else 1, "p": 0.0, "ty": ty, "wu": tm[0], "rl": tm[1], "rc": tm[2], "hits": []}
	if ty != "sl" and not big:
		A.st = ty
	layout(A)
	A.hits = []
	return A


# ======================================================================= player
static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


static func can_swing(w) -> bool:
	var P = w.P
	if not w.playing or w.ui_open or w.bm.on or P.swim or P.dead > 0 or P.stun > 0 or P.kick_t > 0:
		return false
	return String(P.cap) != "ko" and String(P.cap) != "drag"


## Combat.melee entry: an attack button (ty "sl" / "ov" / "pk"; big = the heavy move, F). Starts a swing, morphs
## the windup, queues a combo during the release or chains it during the recovery. Pressed too early (reeling,
## a feint's recovery) it is remembered INPUT_BUFFER s.
static func press(w, ty: String, big: bool) -> void:
	var P = w.P
	if not can_swing(w):
		return
	var A = P.atk
	if A == null:
		if P.atk_cd > 0 or float(P.stg) > 0:
			var buffer := INPUT_BUFFER
			if w.has_meta("aurora_blade_contact"):
				buffer += maxf(float(P.atk_cd), float(P.stg))
			P.mbuf = {"ty": ty, "big": big, "t": buffer}
			return
		start(w, ty, big)
		return
	if not A.has("wu"):
		return
	match phase(A):
		"wind":
			morph(w, ty)
		"rel":
			A.nx = {"ty": ty, "big": big}
		"rec":
			start(w, ty, big, true)


static func _cost(P, W: Dictionary, ty: String, big: bool) -> float:
	return float(W.st) * (BIG_ST if big else float(TYPE_ST.get(ty, 1.0))) * (1.0 - P.skv("agu") * 0.08) # Aguante


## Starts a swing (combo: chained out of the previous one's recovery).
static func start(w, ty: String, big: bool, combo: bool = false) -> bool:
	var P = w.P
	var id: String = P.held_w()
	var W: Dictionary = Ref.wpn(id)
	if W.is_empty():
		W = Ref.wpn("puno")
	var cost: float = _cost(P, W, ty, big) + (COMBO_ST if combo else 0.0)
	if P.st < cost:
		w.msg("Te falta estamina")
		return false
	P.st -= cost
	var T: String = W.t
	var prev = P.atk
	var landed: bool = prev != null and bool(prev.get("hit", false))
	var tm := times(T, ty, big)
	var wu: float = tm[0]
	var rip := false
	var ctr := false
	if P.rip_t > 0:
		rip = true
		ctr = String(P.rip_ty) != "" and String(P.rip_ty) == ty and not big
		wu *= COUNTER_WINDUP_MULT if ctr else RIPOSTE_WINDUP_MULT
		P.rip_t = 0.0
		w.fx({"k": "floater", "p": P.pos, "n": "Contraataque", "e": ""})
	elif combo:
		wu *= COMBO_WINDUP_MULT if landed else COMBO_MISS_WINDUP_MULT
		if landed:
			wu = maxf(wu, COMBO_MIN_WINDUP)
	var side := 1
	if ty == "sl" or big:
		P.combo ^= 1
		side = 1 if P.combo else -1
	P.atk_n = int(P.atk_n) + 1
	var nh: int = 1
	if T == "daga":
		nh = 4 if big else 2
	var dash_q = null
	# no lunges: heavy blows are planted swings (Chiv2 feel), the player is never thrown forward
	var A := {"w": T, "id": id, "t": 0.0, "dur": 0.0, "hits": [], "big": big, "side": side, "q": dash_q, "p": 0.0,
		"ty": ty, "wu": wu, "rl": tm[1], "rc": tm[2], "n": int(P.atk_n), "hit": false, "cb": combo, "rip": rip,
		"ctr": ctr, "mph": false, "nx": null, "nh": nh}
	if ty != "sl" and not big:
		A.st = ty
	layout(A)
	P.atk = A
	P.atk_cd = 0.0
	P.mbuf = null
	P.face = P.yaw
	P.face_t = float(A.dur) + 0.15
	P.draw_t = 3.0
	if P.grd: # swinging lowers the guard (a guard that stopped nothing is a whiff)
		_duel().end_guard(w)
	w.fx({"k": "slash_start", "w": T, "big": big, "ty": ty})
	var cn = Coop.of(w)
	if cn:
		cn.send_melee(id, big, side, String(A.get("st", "")))
	return true


## Turns the windup into another attack type (Oathless _morph): before MORPH_CUTOFF of the windup, not a riposte,
## once per swing. The time already spent winding up is kept.
static func morph(w, ty: String) -> bool:
	var P = w.P
	var A = P.atk
	if A == null or phase(A) != "wind" or A.rip or A.mph or A.big:
		return false
	if ty == String(A.ty) or float(A.t) > float(A.wu) * MORPH_CUTOFF or P.st < MORPH_ST:
		return false
	P.st -= MORPH_ST
	var tm := times(String(A.w), ty, false)
	A.ty = ty
	A.mph = true
	if ty == "sl":
		A.erase("st")
		P.combo ^= 1
		A.side = 1 if P.combo else -1
	else:
		A.st = ty
		A.side = 1
	A.wu = maxf(float(tm[0]) + MORPH_DELAY, float(A.t) + MORPH_DELAY)
	A.rl = tm[1]
	A.rc = tm[2]
	layout(A)
	P.face_t = float(A.dur) + 0.15
	w.fx({"k": "floater", "p": P.pos, "n": "Cambio", "e": ""})
	var cn = Coop.of(w)
	if cn:
		cn.send_melee(String(A.id), false, int(A.side), String(A.get("st", "")))
	return true


## Q: cancels the windup (not a riposte). The opponent has already seen the swing start: that is the feint.
static func feint(w, into_guard: bool = false) -> bool:
	var P = w.P
	var A = P.atk
	if A == null or phase(A) != "wind" or A.get("rip", false) or P.st < FEINT_ST:
		return false
	P.st -= FEINT_ST
	P.atk = null
	P.atk_cd = 0.0 if into_guard else FEINT_RECOVERY
	P.fnt_t = FEINT_POSE_T
	P.face_t = 0.0
	w.fx({"k": "floater", "p": P.pos, "n": "Finta", "e": ""})
	w.fx({"k": "feint", "p": P.pos})
	var cn = Coop.of(w)
	if cn:
		cn.send_melee(String(A.id), false, int(A.side), "fe")
	return true


## The guard asked for while swinging (duel.gd): from the windup it is a feint into a parry; from the recovery
## the follow-through is dropped. Returns true if the swing is gone and the guard can come up.
static func guard_cancel(w) -> bool:
	var P = w.P
	var A = P.atk
	if A == null:
		return true
	match phase(A):
		"wind":
			return feint(w, true)
		"rec":
			P.atk = null
			return true
	return false


## Heavy: the attack button still down HEAVY_HOLD s into a slash's windup (w.input.atk, main.gd).
static func _heavy_hold(w, A: Dictionary) -> void:
	var P = w.P
	if A.big or A.rip or A.mph or String(A.ty) != "sl" or float(A.t) < HEAVY_HOLD or phase(A) != "wind":
		return
	if not bool(w.input.get("atk", false)) or A.get("lh", false):
		return
	A.lh = true # one look per swing
	var W: Dictionary = Ref.wpn(String(A.id))
	var extra: float = _cost(P, W, "sl", true) - _cost(P, W, "sl", false)
	if P.st < extra:
		return
	P.st -= extra
	A.big = true
	var T: String = String(A.w)
	A.wu = maxf(float(A.wu) * HEAVY_WINDUP_MULT, float(A.t) + 0.05)
	if T == "daga":
		A.nh = 4
	layout(A)
	P.face_t = float(A.dur) - float(A.t) + 0.15
	w.fx({"k": "floater", "p": P.pos, "n": "Golpe potente", "e": ""})
	var cn = Coop.of(w)
	if cn:
		cn.send_melee(String(A.id), true, int(A.side), "")


## Per frame (Combat.update_atk): timers, input buffer, heavy hold, blows, whiff, combo chaining, the end.
static func tick(w, dt: float) -> void:
	var P = w.P
	P.atk_cd = maxf(0, P.atk_cd - dt)
	P.draw_t = maxf(0, P.draw_t - dt)
	if P.armed: # desenvainada con Z (sheath.gd): no vuelve sola a la espalda
		P.draw_t = maxf(P.draw_t, 0.5)
	P.stg =maxf(0.0, float(P.stg) - dt)
	P.fnt_t = maxf(0.0, float(P.fnt_t) - dt)
	var A = P.atk
	if A == null:
		var b = P.mbuf
		if b != null:
			b.t = float(b.t) - dt
			if b.t <= 0:
				P.mbuf = null
			elif P.atk_cd <= 0 and float(P.stg) <= 0 and can_swing(w):
				P.mbuf = null
				start(w, String(b.ty), bool(b.big))
		return
	if not A.has("wu"): # an old-style swing (tests, or a pose test): plain timeline
		A.t += dt
		A.p = A.t / A.dur
		if A.p >= 1:
			P.atk = null
		return
	var was := phase(A)
	var previous_time := float(A.t)
	A.t += dt * float(w.get_meta("hs_k", 1.0)) # hit-stop: only this swing's clock slows (main.gd, hero_visual.gd)
	_heavy_hold(w, A)
	var p_raw: float = float(A.t) / float(A.dur)
	var contact := {}
	if w.has_meta("aurora_blade_contact"):
		contact = w.get_meta("aurora_blade_contact").call(w, A, previous_time)
	if not contact.is_empty():
		A.hits.clear()
		if not String(contact.id).is_empty() and _combat().strike_now(w, A, contact) > 0:
			A.hit = true
	else:
		while A.hits.size() and p_raw >= float(A.hits[0]):
			A.hits.pop_front()
			if _combat().strike_now(w, A) > 0:
				A.hit = true
		if P.atk != A: # parried / chambered on the way in: the swing is gone
			return
	var now := phase(A)
	if was == "rel" and now == "rec" and not A.hit and not A.get("wf", false):
		A.wf = true # a swing that hit nothing recovers longer: a miss is an opening
		A.rc = float(A.rc) * WHIFF_RECOVERY_MULT
		A.dur = float(A.wu) + float(A.rl) + float(A.rc)
	A.p = pose_p(A)
	if now == "rec" and A.nx != null:
		var nx: Dictionary = A.nx
		A.nx = null
		if start(w, String(nx.ty), bool(nx.big), true):
			return
	if now == "rec" and P.mbuf != null and float(A.t) >= float(A.wu) + float(A.rl) + float(A.rc) * 0.72:
		var b = P.mbuf
		P.mbuf = null
		if start(w, String(b.ty), bool(b.big), true):
			return
	if float(A.t) >= float(A.dur):
		P.atk = null
		var b = P.mbuf
		if b != null:
			P.mbuf = null
			start(w, String(b.ty), bool(b.big))


## A blow on the way in was parried, blocked or chambered (duel_ai.gd): the swing stops and the player reels.
static func parried(w, perfect: bool) -> void:
	var P = w.P
	P.atk = null
	P.stg = PARRIED_RECOIL * (PERFECT_RECOIL_MULT if perfect else 1.0)
	P.face_t = 0.0
