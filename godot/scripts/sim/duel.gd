## Duel rules around the player's guard and kick, ported from Oathless's CombatTuning / Duel._land (not in
## mundo.html; user request: Chivalry 2 style melee). The swings themselves are melee.gd; the NPC swordsmen
## (their guard, parries, chambers, AI) are duel_ai.gd. Numbers: parry_window .4, perfect_parry_window .09,
## perfect_parry_drain_mult .25, perfect_parry_recoil_mult 1.6, held_block_drain_mult 1.2, block_max 2,
## block_hold_stamina 6, parry_whiff_recovery .55, parry_whiff_stamina 6, parry_arc_degrees 140,
## riposte_window .45, parried_recoil .3, guard_break_stun 1, kick 10 stamina / windup .3 / recovery .4 /
## reach 1.6 / damage 6 / guard stun .7 / guard drain 20, hit_stun .35.
##
##  - Guard (right mouse / Ctrl): a press raises it (buffered GUARD_BUFFER s). Asked for during a windup it is a
##    feint into a parry (melee.gd guard_cancel, 12 stamina); during a recovery the follow-through is dropped.
##    For PARRY_WINDOW s it parries; held it keeps blocking for at most BLOCK_MAX s (BLOCK_HOLD_ST stamina/s).
##    A blow from the front (GUARD_ARC) stopped by it does no damage: parried (opens the RIPOSTE_WINDOW; a riposte
##    of the parried blow's type is a counter), perfectly parried (raised at most PERFECT_WINDOW s before:
##    .25× stamina, longer recoil for the attacker) or blocked (held past the window: 1.2× stamina, no riposte).
##    Every guarded blow staggers the attacker. Stamina at 0 → guard broken: the blow lands, GUARD_BREAK_STUN.
##    A guard that stopped nothing costs WHIFF_ST and locks out WHIFF_LOCK s: that is what a feint punishes.
##  - Without the guard: a counter's windup turns a blow aside, and a mirrored windup started at most
##    CHAMBER_WINDOW s before the blow is a chamber (melee.gd). Otherwise the blow lands; a windup is broken off
##    and the player reels HIT_STUN s (a swing already live finishes: that is a trade).
##  - Kick (Alt / middle button): KICK_ST stamina, lands KICK_HIT_T s in, cannot be parried; it smashes a raised
##    guard (KICK_GUARD_STUN, KICK_GUARD_DRAIN) and breaks off a windup.
##  - Creatures that are not swordsmen (wolves, bears...) keep their timed blows: the "wind" telegraph shows
##    WINDUP s before each, and a parried one staggers them (after_mob_hit).
## No w.rnd draws anywhere in this file.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Melee := preload("res://scripts/sim/melee.gd")

# ---- player guard ----
const PARRY_WINDOW := 0.4
const PERFECT_WINDOW := 0.09
const BLOCK_MAX := 2.0
const BLOCK_HOLD_ST := 6.0
const BLOCK_DMG_MULT := 0.0
const BLOCK_KNOCK_MULT := 0.4
const PARRY_KNOCK_MULT := 0.15
const PARRY_DRAIN_BASE := 4.0
const PARRY_DRAIN_PER_DMG := 0.8
const HELD_BLOCK_DRAIN_MULT := 1.2
const PERFECT_DRAIN_MULT := 0.25
const WHIFF_LOCK := 0.55
const WHIFF_ST := 6.0
const GUARD_ARC := 1.2217304763960306 # half of parry_arc_degrees 140
const GUARD_BUFFER := 0.15
const GUARD_MOVE_MULT := 0.55
const GUARD_BREAK_STUN := 1.0
# ---- riposte ----
const RIPOSTE_WINDOW := 0.45
const RIPOSTE_WINDUP_MULT := Melee.RIPOSTE_WINDUP_MULT
const RIPOSTE_DMG_MULT := 1.5
# ---- attacker stagger when guarded ----
const PARRIED_STAGGER := Melee.PARRIED_RECOIL
const PERFECT_RECOIL_MULT := Melee.PERFECT_RECOIL_MULT
const PARRIED_PUSH := 3.0
# ---- kick ----
const KICK_ST := 10.0
const KICK_DUR := 0.7
const KICK_HIT_T := 0.3
const KICK_CD := 0.2
const KICK_REACH := 1.6
const KICK_ARC := 1.0
const KICK_DMG := 6.0
const KICK_PUSH := 7.0
const KICK_STUN := 0.35
const KICK_GUARD_STUN := 0.7
const KICK_GUARD_DRAIN := 20.0
const KICK_MOVE_MULT := 0.3
# ---- shield knocked aside (gob_esc, combat.gd hurt) ----
const SHIELD_BREAK := 1.5
# ---- wind-up telegraph of creatures that are not swordsmen ----
const WINDUP := 0.45
const WIND_SLACK := 0.5
# ---- sneak attacks (npc_ai.gd perception) ----
const SNEAK_MULT := 2.5
const TAKEDOWN_HP := 0.35

const NO_MELEE := ["ciervo", "espectro", "golem", "gob_arq", "gob_cha"]


static var _c_ai = null


static func _ai():
	if _c_ai == null:
		_c_ai = load("res://scripts/sim/duel_ai.gd")
	return _c_ai


# ======================================================================= player
## Ventana de parada del jugador: PARRY_WINDOW × WPN.parry del arma en la mano (espadas élficas, elf_gear.gd).
static func parry_window(P) -> float:
	return PARRY_WINDOW * load("res://scripts/sim/elf_gear.gd").parry_mul(P)


static func guard_held(w) -> bool:
	return w.playing and not w.ui_open and bool(w.input.get("guard", false))


static func can_guard(w) -> bool:
	var P = w.P
	return P.dead <= 0 and not P.swim and not P.fly and P.mount == null and P.atk == null and P.stun <= 0 \
		and P.kick_t <= 0 and P.grd_lock <= 0 and not w.bm.on


## Movement speed factor while guarding/kicking (1.0 otherwise, so plain movement is unchanged).
static func move_mul(P) -> float:
	if P.kick_t > 0:
		return KICK_MOVE_MULT
	if P.grd:
		return GUARD_MOVE_MULT
	return 1.0


static func raise_guard(w) -> void:
	var P = w.P
	P.grd = true
	P.grd_t = 0.0
	P.grd_ok = false
	P.grd_buf = 0.0
	P.face = P.yaw
	P.face_t = maxf(P.face_t, 0.12)


## Lowers the guard. A guard that stopped nothing is a whiffed parry: stamina and a lockout.
static func end_guard(w, penalty: bool = true) -> void:
	var P = w.P
	if not P.grd:
		return
	P.grd = false
	if penalty and not P.grd_ok:
		P.st = maxf(0, P.st - WHIFF_ST)
		P.grd_lock = WHIFF_LOCK
	P.grd_t = 0.0


static func reset_player(P) -> void:
	P.grd = false
	P.grd_t = 0.0
	P.grd_ok = false
	P.grd_buf = 0.0
	P.grd_lock = 0.0
	P.stun = 0.0
	P.rip_t = 0.0
	P.kick_t = 0.0
	P.kick_done = true
	P.stg = 0.0
	P.fnt_t = 0.0
	P.mbuf = null
	P.inc = null


## Per frame from player_sim.update_player (before updateAtk).
static func tick_player(w, dt: float) -> void:
	var P = w.P
	P.grd_lock = maxf(0, P.grd_lock - dt)
	P.stun = maxf(0, P.stun - dt)
	P.rip_t = maxf(0, P.rip_t - dt)
	P.kick_cd = maxf(0, P.kick_cd - dt)
	P.grd_buf = maxf(0, P.grd_buf - dt)
	if P.dead > 0:
		reset_player(P)
		P.grd_prev = false
		return
	# kick timeline
	if P.kick_t > 0:
		P.kick_t = maxf(0, P.kick_t - dt)
		if not P.kick_done and P.kick_t <= KICK_DUR - KICK_HIT_T:
			P.kick_done = true
			kick_hit(w)
	var held := guard_held(w)
	var trial: bool = w.has_meta("aurora_blade_contact")
	var tapped: bool = trial and w.playing and not w.ui_open and bool(w.input.get("guard_tap", false))
	if (held and not P.grd_prev) or tapped:
		var wait_left := 0.0
		if trial:
			wait_left = float(P.stg)
			if Melee.phase(P.atk) == "rel":
				wait_left = maxf(wait_left, float(P.atk.wu) + float(P.atk.rl) - float(P.atk.t))
		P.grd_buf = GUARD_BUFFER + wait_left
	P.grd_prev = held
	if P.grd:
		if not (P.dead <= 0 and not P.swim and not P.fly and P.mount == null and P.stun <= 0):
			end_guard(w, false)
		else:
			P.grd_t += dt
			P.face = P.yaw
			P.face_t = maxf(P.face_t, 0.12)
			var pw := parry_window(P)
			if P.grd_t > pw:
				P.st = maxf(0, P.st - BLOCK_HOLD_ST * dt)
			if (P.grd_t >= pw and not held) or P.grd_t >= BLOCK_MAX or (P.grd_t > pw and P.st <= 0):
				end_guard(w)
	elif P.grd_buf > 0 and (held or trial) and w.playing and not w.ui_open and (not trial or P.stg <= 0.0):
		if P.atk != null and P.stun <= 0 and P.grd_lock <= 0 and not w.bm.on:
			Melee.guard_cancel(w) # a windup becomes a feint into the parry; a recovery is dropped
		if can_guard(w):
			raise_guard(w)


## The blow coming at the player this frame, as its attacker announced it (duel_ai.gd sets P.inc first).
static func _incoming(w) -> Dictionary:
	var i = w.P.inc
	if i is Dictionary and absf(float(i.get("t", -1.0)) - float(w.T)) < 1e-6:
		return i
	return {}


static func _frontal_player(P, kx: float, kz: float) -> bool:
	# the attacker lies opposite to the push direction
	return absf(JS.wrap_a(atan2(-kx, -kz) - P.face)) <= GUARD_ARC


## Guard resolution for one incoming blow, called by damage_player (host and co-op clients alike).
## Returns {res: "hit"|"parry"|"perfect"|"block"|"break", d: damage mult, k: knockback mult}. Chambers and
## counters come back as "parry" (no damage; the attacker reels) with their own floaters.
static func guard_hit(w, d: float, kx: float, kz: float) -> Dictionary:
	var r := _guard_hit(w, d, kx, kz)
	# hit-stop on the local player (hero_visual.gd hit_stop_for): its guard stopped / broke under a blow, or a
	# sword blow (announced in P.inc by duel_ai.gd) landed. Pushless damage (bleed, burn) never gets here.
	var res: String = String(r.res)
	if kx != 0 or kz != 0:
		if res != "hit":
			w.fx({"k": "hstop", "to": "P", "s": res})
		elif not _incoming(w).is_empty():
			w.fx({"k": "hstop", "to": "P", "s": "hurt"})
	return r


static func _guard_hit(w, d: float, kx: float, kz: float) -> Dictionary:
	var P = w.P
	var none := {"res": "hit", "d": 1.0, "k": 1.0}
	if kx == 0 and kz == 0:
		return none
	var inc := _incoming(w)
	var hp_: Vector3 = inc.get("point", Vector3(P.pos.x + sin(P.face) * 0.5, P.pos.y + 1.2, P.pos.z + cos(P.face) * 0.5))
	var front := _frontal_player(P, kx, kz)
	var drain := PARRY_DRAIN_BASE + d * PARRY_DRAIN_PER_DMG
	if bool(inc.get("hv", false)):
		drain *= Melee.HEAVY_DRAIN_MULT
	var A = P.atk
	var ph := Melee.phase(A)
	if ph == "wind" and front and not P.grd:
		# a counter's windup turns the blow aside, and the counter goes on
		if bool(A.get("ctr", false)):
			P.st = maxf(0, P.st - drain * Melee.COUNTER_DRAIN_MULT)
			if P.st > 0:
				w.fx({"k": "parry", "p": hp_, "perfect": false})
				w.fx({"k": "floater", "p": P.pos, "n": "¡Contra!", "e": ""})
				return {"res": "parry", "d": 0.0, "k": 0.0}
		# a chamber: the mirrored attack started at the last instant
		elif not inc.is_empty() and float(A.t) <= Melee.CHAMBER_WINDOW and P.st >= Melee.CHAMBER_ST \
				and not bool(A.get("rip", false)) and Melee.mirrors(String(inc.ty), float(inc.get("sd", 1)), String(A.ty), float(A.side)):
			P.st -= Melee.CHAMBER_ST
			A.rip = true
			A.wu = minf(float(A.wu), float(A.t) + Melee.CHAMBER_FOLLOWUP)
			Melee.layout(A)
			w.fx({"k": "parry", "p": hp_, "perfect": true})
			w.fx({"k": "floater", "p": P.pos, "n": "¡Contragolpe en espejo!", "e": ""})
			return {"res": "parry", "d": 0.0, "k": 0.0}
	if not P.grd or not front:
		if not bool(w.get_meta("rng_hit", false)): # arrows / thrown: the swing goes on (combat.gd hit_player_ranged)
			_hit_reel(P)
		return none
	var in_window: bool = P.grd_t <= parry_window(P)
	var perfect: bool = P.grd_t <= PERFECT_WINDOW * load("res://scripts/sim/elf_gear.gd").parry_mul(P)
	if perfect:
		drain *= PERFECT_DRAIN_MULT
	elif not in_window:
		drain *= HELD_BLOCK_DRAIN_MULT
	P.st = maxf(0, P.st - drain)
	if P.st <= 0:
		P.grd = false
		P.grd_t = 0.0
		P.stun = GUARD_BREAK_STUN
		P.rip_t = 0.0
		w.fx({"k": "gbreak", "p": hp_})
		w.fx({"k": "floater", "p": P.pos, "n": "¡Guardia rota!", "e": ""})
		w.msg("¡Guardia rota!")
		return {"res": "break", "d": 1.0, "k": 1.0}
	P.grd_ok = true
	if in_window:
		P.rip_t = RIPOSTE_WINDOW
		P.rip_ty = String(inc.get("ty", ""))
		w.fx({"k": "parry", "p": hp_, "perfect": perfect})
		w.fx({"k": "floater", "p": P.pos, "n": "¡Parada perfecta!" if perfect else "Parada", "e": ""})
		if not perfect:
			w.fx({"k": "shake", "a": 0.12})
		return {"res": "perfect" if perfect else "parry", "d": 0.0, "k": 0.0 if perfect else PARRY_KNOCK_MULT}
	w.fx({"k": "block", "p": hp_})
	w.fx({"k": "floater", "p": P.pos, "n": "Bloqueo", "e": ""})
	return {"res": "block", "d": BLOCK_DMG_MULT, "k": BLOCK_KNOCK_MULT}


## Struck: a windup (or a follow-through) is broken off and the player reels; a live swing finishes (a trade).
static func _hit_reel(P) -> void:
	var ph := Melee.phase(P.atk)
	if ph == "wind" or ph == "rec":
		P.atk = null
	if ph != "rel":
		P.stg = maxf(float(P.stg), Melee.HIT_STUN)


static func kick(w) -> void:
	var P = w.P
	if not w.playing or w.ui_open or w.bm.on or P.dead > 0 or P.swim or P.fly or P.mount != null:
		return
	if P.atk != null or P.stun > 0 or P.kick_t > 0 or P.kick_cd > 0 or String(P.cap) == "ko" or String(P.cap) == "drag":
		return
	if P.st < KICK_ST:
		w.msg("Te falta estamina")
		return
	P.st -= KICK_ST
	if P.grd:
		P.grd_ok = true # kicking out of a guard is not a whiff
		end_guard(w)
	P.kick_t = KICK_DUR
	P.kick_done = false
	P.kick_cd = KICK_CD
	P.face = P.yaw
	P.face_t = KICK_DUR
	P.draw_t = maxf(P.draw_t, 1.0)


## The nearest creature in front of the player, within kick reach; null if none.
static func kick_target(w):
	var P = w.P
	var best = null
	var bd := 1e9
	for e in w.ents:
		if e.dead or e.gone or e.tame:
			continue
		var dx: float = e.pos.x - P.pos.x
		var dz: float = e.pos.z - P.pos.z
		var l := JS.hypot(dx, dz)
		var d: float = l - float(e.r) * 0.7
		if d > KICK_REACH or absf(float(e.pos.y) + float(e.cy) - (P.pos.y + 1)) > 2.6 + float(e.cy):
			continue
		if l > 0.6 and absf(JS.wrap_a(atan2(dx, dz) - P.face)) > KICK_ARC:
			continue
		if d < bd:
			bd = d
			best = e
	return best


static func kick_hit(w) -> void:
	var P = w.P
	var e = kick_target(w)
	var foot := Vector3(P.pos.x + sin(P.face) * 0.9, P.pos.y + 0.7, P.pos.z + cos(P.face) * 0.9)
	w.fx({"k": "kick", "p": foot, "hit": e != null})
	if e == null:
		return
	w.fx({"k": "hstop", "by": "P", "s": "kick"})
	var dx: float = e.pos.x - P.pos.x
	var dz: float = e.pos.z - P.pos.z
	var l := JS.hypot(dx, dz)
	if l == 0:
		l = 1
	var c := Vector3(e.pos.x, e.pos.y + e.cy, e.pos.z)
	if not Coop.auth(w):
		# co-op client: the host owns creatures; the kick goes over as a punch (no stun on the host)
		var cn = Coop.of(w)
		if cn:
			cn.send_melee_hit({"p": P.pos, "f": snappedf(P.face, 0.001), "w": "puno", "big": false, "mu": snappedf(P.lv_mul(), 0.001), "sd": 1, "q": null})
		w.fx({"k": "floater", "p": c, "n": "¡Patada!", "e": ""})
		return
	var AI = _ai()
	var guarding: bool = mob_guarding(e, P.pos) or shield_up(e, P.pos)
	var winding: bool = AI.owns(e) and String(AI.st(e).ph) == "wind"
	if not e.boss and e.kind != "golem" and e.kind == "gob_esc":
		e.gbrk = SHIELD_BREAK # before hurt(): the escudero's shield does not stop a kick
	w.fx({"k": "floater", "p": c, "n": "¡Patada!", "e": ""})
	if guarding:
		w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "¡Guardia rota!", "e": ""})
		w.fx({"k": "gbreak", "p": c})
		if AI.owns(e):
			AI.spend(e, KICK_GUARD_DRAIN)
	load("res://scripts/sim/combat.gd").hurt(w, e, KICK_DMG * P.lv_mul(), "", dx / l * KICK_PUSH, dz / l * KICK_PUSH)
	if e.gone or e.dead or e.hp <= 0:
		return
	stun(e, KICK_GUARD_STUN if guarding or winding else KICK_STUN)


# ======================================================================= creatures
## A swordsman driven by duel_ai.gd (every armed melee humanoid).
static func is_duelist(o: Dictionary) -> bool:
	return _ai().owns(o)


## True if this creature's guard would stop a blow from `from` right now (duel_ai.gd guard).
static func mob_guarding(o: Dictionary, from: Vector3) -> bool:
	if not _ai().owns(o) or o.dead or o.tame and not o.has("rec"):
		return false
	return _ai().guarding(o, from)


## gob_esc's shield (combat.gd hurt) faces this blow and is not knocked aside.
static func shield_up(o: Dictionary, from: Vector3) -> bool:
	return o.kind == "gob_esc" and float(o.get("gbrk", 0.0)) <= 0 and (int(o.get("parts", 0)) & 1) == 0 and _frontal(o, from)


static func _frontal(o: Dictionary, from: Vector3) -> bool:
	var dx: float = from.x - o.pos.x
	var dz: float = from.z - o.pos.z
	if JS.hypot(dx, dz) < 0.01:
		return true
	return absf(JS.wrap_a(atan2(dx, dz) - float(o.rot_y))) < GUARD_ARC


static func is_stunned(o: Dictionary) -> bool:
	return float(o.get("stun", 0.0)) > 0


static func has_stagger(o: Dictionary) -> bool:
	return not o.get("boss", false) and o.kind != "golem" and not o.get("tame", false) or o.has("rec")


## Knocked off balance for t seconds: no AI, no blows. A swordsman's swing and guard are lost (duel_ai.gd).
static func stun(o: Dictionary, t: float) -> void:
	if not has_stagger(o):
		return
	o.stun = maxf(float(o.get("stun", 0.0)), t)
	# a creature's next timed blow comes after the stun, with a full wind-up the player can read
	o.atk = maxf(float(o.atk), float(o.stun) + WINDUP + 0.05)
	o.wind = 0.0
	o.sw = 0.0
	o.bar_t = 5.0
	if o.has("ml"):
		_ai().interrupt(o)


## Called right after a creature's blow on the local player with damage_player's result.
## nx/nz: unit direction from the attacker to the target. A guarded blow staggers the attacker.
static func after_mob_hit(w, o: Dictionary, res, nx: float, nz: float) -> void:
	if typeof(res) != TYPE_STRING:
		return
	if res == "perfect" or res == "parry" or res == "block":
		var perfect: bool = res == "perfect"
		stun(o, PARRIED_STAGGER * (PERFECT_RECOIL_MULT if perfect else 1.0))
		o.kx -= nx * PARRIED_PUSH * (1.6 if perfect else 1.0)
		o.kz -= nz * PARRIED_PUSH * (1.6 if perfect else 1.0)


## combat.gd melee_hit, per creature reached by the player's swing m: sneak attacks, then a swordsman's guard,
## counter or chamber (duel_ai.gd receive). Returns {d: damage mult, k: knock mult, stop?: the blade was
## stopped, takedown?}.
static func player_strike(w, e: Dictionary, m: Dictionary) -> Dictionary:
	var r := {"d": 1.0, "k": 1.0}
	if not Coop.auth(w):
		return r # creatures belong to the host: only the local number changes
	var from: Vector3 = m.p
	var c := Vector3(e.pos.x, e.pos.y + e.cy, e.pos.z)
	var big: bool = m.big
	# sneak attack (npc_ai.gd perception): an unaware humanoid hit from behind
	var NpcAI = load("res://scripts/sim/npc_ai.gd")
	if NpcAI.drives(e) and NpcAI.unaware(e) and not _frontal(e, from):
		r.d *= SNEAK_MULT
		w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "¡Ataque furtivo!", "e": ""})
		var dmg_est: float = float(m.get("dmg_est", 0.0)) * r.d
		if big or (dmg_est > 0 and float(e.hp) - dmg_est < float(e.max) * TAKEDOWN_HP):
			r.d = 0.0
			r.k = 0.0
			r.takedown = true
			load("res://scripts/sim/capture.gd").knock_out(w, "m", String(e.id), null, null, load("res://scripts/sim/capture.gd").KO_T_TAKEDOWN)
			w.fx({"k": "floater", "p": c + Vector3(0, 0.9, 0), "n": "¡Derribo silencioso!", "e": ""})
			return r
		return r
	var AI = _ai()
	if not AI.owns(e):
		return r
	var a := {"pos": from, "ty": String(m.get("ty", m.get("st", "sl"))), "sd": float(m.get("sd", 1)), "hv": big,
		"dmg": float(m.get("dmg_est", 10.0))}
	if m.has("contact"):
		a.point = m.contact.point
	var g: Dictionary = AI.receive(w, e, a)
	var res: String = g.res
	if res == "hit" or res == "break":
		return r
	r.d = 0.0
	r.k = 0.0 if res != "block" else BLOCK_KNOCK_MULT
	r.stop = true
	if m.get("lc", false): # the local player's own swing: it stops and the player reels
		Melee.parried(w, res == "perfect")
		w.P.vel.x -= sin(float(m.f)) * PARRIED_PUSH
		w.P.vel.z -= cos(float(m.f)) * PARRIED_PUSH
	return r


## Per frame from mobs.gd update_mobs (wild creatures, after the timers): stun / shield timers and, for
## creatures that are not swordsmen, the wind-up telegraph of their timed blows.
static func tick_mob(w, o: Dictionary, dt: float) -> void:
	if o.has("stun"):
		o.stun = maxf(0, float(o.stun) - dt)
	if o.has("gbrk"):
		o.gbrk = maxf(0, float(o.gbrk) - dt)
	if not _ai().owns(o):
		_telegraph(w, o)


static func _telegraph(w, o: Dictionary) -> void:
	var was: float = float(o.get("wind", 0.0))
	var a: float = float(o.atk)
	var on := false
	if a > 0 and a <= WINDUP and not o.tame and not NO_MELEE.has(o.kind) and not is_stunned(o) and float(o.get("dm", 0.0)) > 0:
		var reach: float = float(o.r) + (1.35 if o.get("gob", false) else 1.4) + WIND_SLACK
		for q in w.plist():
			if q.alive and JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) < reach and absf(q.pos.y - o.pos.y) < 2.2:
				on = true
				break
	if on:
		o.wind = a
		if was <= 0:
			w.fx({"k": "wind", "id": o.id, "p": Vector3(o.pos.x, o.pos.y + o.cy * 2 + 0.3, o.pos.z), "d": a,
				"x": o.pos.x, "z": o.pos.z, "r": float(o.r) + 0.4})
	elif was > 0:
		o.wind = 0.0
