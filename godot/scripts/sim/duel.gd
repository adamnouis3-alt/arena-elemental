## Oathless-style melee duel layer (not in mundo.html; user request): guard (parry window → block),
## perfect parry, whiff lockout, guard break, riposte, kick, enemy posture/stun and sword-mob guard.
## Numbers follow Oathless's `scripts/combat/combat_tuning.gd` where it has one (parry_window .4,
## perfect_parry_window .09, perfect_parry_drain_mult .25, perfect_parry_recoil_mult 1.6, riposte_window .45,
## riposte_windup_mult .75, parry_whiff_recovery .55, parry_whiff_stamina 6, block_hold_stamina 6, block_max 2,
## parry_arc_degrees 140, kick_stamina 10, kick_guard_stun .7, guard_break_stun 1); the rest are open-world tuning.
##
## Rules:
##  - Player guard: the guard key raises it on a press (buffered .15 s). For PARRY_WINDOW s it parries (no
##    damage, stamina drain, attacker staggered, riposte window opens); held longer it blocks (BLOCK_DMG_MULT
##    damage, more drain, BLOCK_HOLD_ST stamina/s) for at most BLOCK_MAX s. A blow that lands while the guard is
##    at most PERFECT_WINDOW s old (raised in the last instant before the impact) is a perfect parry.
##    A guard that stopped nothing costs WHIFF_ST and locks the guard out for WHIFF_LOCK s.
##    Only blows from the front (GUARD_ARC) with a direction (kx/kz) are guarded. Stamina at 0 on a blow →
##    guard broken: the blow lands in full and the player reels GUARD_BREAK_STUN s.
##  - Kick: KICK_ST stamina, hits the nearest creature in front at KICK_HIT_T; cannot be guarded, breaks a
##    guard, stuns KICK_STUN s, fills posture.
##  - Posture (o.posture): perfect/normal parries, kicks, heavy attacks and blocked hits fill it; full → stunned
##    POSTURE_STUN s (no attacks/movement) and takes STUNNED_DMG_MULT damage. Decays after POSTURE_DELAY s.
##  - Sword mobs (gob_gue/gob_rey/orco) guard frontal hits while engaged, in their attack cooldown and not in
##    their wind-up or just after a swing. gob_esc keeps its shield (combat.gd hurt) but heavies/kicks break it.
##  - Wind-up telegraph: a melee creature whose attack is due within WINDUP s with a player in reach shows
##    o.wind (seconds to impact) and emits a "wind" fx once. Its timing is the existing attack timer, so the
##    hit lands exactly as before (no behaviour change); the telegraph only tells the player when to guard.
## No w.rnd draws anywhere in this file.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")

# ---- player guard ----
const PARRY_WINDOW := 0.4
const PERFECT_WINDOW := 0.09
const BLOCK_MAX := 2.0
const BLOCK_HOLD_ST := 6.0
const BLOCK_DMG_MULT := 0.3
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
const RIPOSTE_WINDUP_MULT := 0.75
const RIPOSTE_DMG_MULT := 1.5
# ---- attacker stagger when parried ----
const PARRIED_STAGGER := 0.5
const PERFECT_RECOIL_MULT := 1.6
const PARRIED_PUSH := 3.0
# ---- kick ----
const KICK_ST := 10.0
const KICK_DUR := 0.5
const KICK_HIT_T := 0.18
const KICK_CD := 0.7
const KICK_REACH := 1.7
const KICK_ARC := 1.0
const KICK_DMG := 6.0
const KICK_PUSH := 7.0
const KICK_STUN := 0.7
const KICK_MOVE_MULT := 0.3
# ---- posture ----
const POSTURE_MAX := 100.0
const POSTURE_PERFECT := 40.0
const POSTURE_PARRY := 15.0
const POSTURE_KICK := 30.0
const POSTURE_HEAVY := 30.0
const POSTURE_GUARD_BREAK := 15.0
const POSTURE_BLOCKED := 8.0
const POSTURE_DELAY := 1.5
const POSTURE_DECAY := 15.0
const POSTURE_STUN := 2.0
const STUNNED_DMG_MULT := 1.5
# ---- mob guard ----
const MOB_GUARD_ARC := 1.05
const MOB_BLOCK_MULT := 0.2
const MOB_BLOCK_KNOCK := 0.3
const MOB_GUARD_BREAK := 1.5
const MOB_OPEN_AFTER_SWING := 0.3 # o.sw above this: still recovering from its own swing
# ---- wind-up telegraph ----
const WINDUP := 0.45
const WIND_SLACK := 0.5
# ---- sneak attacks (npc_ai.gd perception) ----
const SNEAK_MULT := 2.5
const TAKEDOWN_HP := 0.35

const DUELISTS := ["gob_gue", "gob_rey", "orco", "caballero_espectral"]
const NO_MELEE := ["ciervo", "espectro", "golem", "gob_arq", "gob_cha"]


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
	if held and not P.grd_prev:
		P.grd_buf = GUARD_BUFFER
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
	elif P.grd_buf > 0 and held and can_guard(w):
		raise_guard(w)


## Guard resolution for one incoming blow, called by damage_player (host and co-op clients alike).
## Returns {res: "hit"|"parry"|"perfect"|"block"|"break", d: damage mult, k: knockback mult}.
static func guard_hit(w, d: float, kx: float, kz: float) -> Dictionary:
	var P = w.P
	var none := {"res": "hit", "d": 1.0, "k": 1.0}
	if not P.grd or (kx == 0 and kz == 0):
		return none
	# attacker lies opposite to the push direction
	var ang := absf(JS.wrap_a(atan2(-kx, -kz) - P.face))
	if ang > GUARD_ARC:
		return none
	var in_window: bool = P.grd_t <= parry_window(P)
	var perfect: bool = P.grd_t <= PERFECT_WINDOW * load("res://scripts/sim/elf_gear.gd").parry_mul(P)
	var drain := PARRY_DRAIN_BASE + d * PARRY_DRAIN_PER_DMG
	if perfect:
		drain *= PERFECT_DRAIN_MULT
	elif not in_window:
		drain *= HELD_BLOCK_DRAIN_MULT
	P.st = maxf(0, P.st - drain)
	var hp_ := Vector3(P.pos.x + sin(P.face) * 0.5, P.pos.y + 1.2, P.pos.z + cos(P.face) * 0.5)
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
		w.fx({"k": "parry", "p": hp_, "perfect": perfect})
		w.fx({"k": "floater", "p": P.pos, "n": "¡Parada perfecta!" if perfect else "Parada", "e": ""})
		if not perfect:
			w.fx({"k": "shake", "a": 0.12})
		return {"res": "perfect" if perfect else "parry", "d": 0.0, "k": 0.0 if perfect else PARRY_KNOCK_MULT}
	w.fx({"k": "block", "p": hp_})
	w.fx({"k": "floater", "p": P.pos, "n": "Bloqueo", "e": ""})
	return {"res": "block", "d": BLOCK_DMG_MULT, "k": BLOCK_KNOCK_MULT}


## melee(): a swing started inside the riposte window is a riposte (faster wind-up, harder hit).
static func apply_riposte(w) -> void:
	var P = w.P
	if P.rip_t <= 0 or P.atk == null:
		return
	P.rip_t = 0.0
	P.atk.dur = float(P.atk.dur) * RIPOSTE_WINDUP_MULT
	P.atk.rip = true
	P.face_t = float(P.atk.dur) + 0.15
	w.fx({"k": "floater", "p": P.pos, "n": "Contraataque", "e": ""})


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
	var was_guarding := mob_guarding(e, P.pos) or shield_up(e, P.pos)
	var mult := STUNNED_DMG_MULT if float(e.get("pbrk", 0.0)) > 0 else 1.0
	if not e.boss and e.kind != "golem":
		e.gbrk = MOB_GUARD_BREAK # before hurt(): the escudero's shield does not stop a kick
	w.fx({"k": "floater", "p": c, "n": "¡Patada!", "e": ""})
	if was_guarding:
		w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "¡Guardia rota!", "e": ""})
	load("res://scripts/sim/combat.gd").hurt(w, e, KICK_DMG * P.lv_mul() * mult, "", dx / l * KICK_PUSH, dz / l * KICK_PUSH)
	if e.gone or e.dead or e.hp <= 0:
		return
	stun(e, KICK_STUN)
	add_posture(w, e, POSTURE_KICK + (POSTURE_GUARD_BREAK if was_guarding else 0.0))


# ======================================================================= creatures
static func is_duelist(o: Dictionary) -> bool:
	var k: String = o.kind
	if DUELISTS.has(k) or k == "orco" or k == "orco_jefe":
		return true
	# race swordsmen (npc_ai.gd roles gue / esc / rey); daggers (exp) dodge instead, gob_esc keeps its own
	# shield (combat.gd hurt)
	var N = load("res://scripts/sim/npc_ai.gd")
	return k != "gob_esc" and N.is_humanoid(k) and ["gue", "esc", "rey"].has(N.role(k))


static func has_posture(o: Dictionary) -> bool:
	return not o.get("boss", false) and o.kind != "golem" and not o.get("tame", false)


## True if a sword mob would raise its guard against a blow from `from` right now.
static func mob_guarding(o: Dictionary, from: Vector3) -> bool:
	if not is_duelist(o) or o.dead or o.tame or o.get("boss", false):
		return false
	# npc_ai.gd guard intent (absent: always ready) and dismember.gd: no off arm, no guard
	if not bool(o.get("gd", true)) or (int(o.get("parts", 0)) & 1) or float(o.get("flee", 0.0)) > 0:
		return false
	if float(o.get("stun", 0.0)) > 0 or float(o.get("gbrk", 0.0)) > 0:
		return false
	if not (o.get("eng", false) or float(o.get("angry", 0.0)) > 0): # unaware mobs can be caught off guard
		return false
	if float(o.atk) <= WINDUP or float(o.get("sw", 0.0)) > MOB_OPEN_AFTER_SWING:
		return false
	return _frontal(o, from)


## gob_esc's existing shield (combat.gd hurt) faces this blow and is not broken.
static func shield_up(o: Dictionary, from: Vector3) -> bool:
	return o.kind == "gob_esc" and float(o.get("gbrk", 0.0)) <= 0 and (int(o.get("parts", 0)) & 1) == 0 and _frontal(o, from)


static func guard_broken(o: Dictionary) -> bool:
	return float(o.get("gbrk", 0.0)) > 0


static func _frontal(o: Dictionary, from: Vector3) -> bool:
	var dx: float = from.x - o.pos.x
	var dz: float = from.z - o.pos.z
	if JS.hypot(dx, dz) < 0.01:
		return true
	return absf(JS.wrap_a(atan2(dx, dz) - float(o.rot_y))) < MOB_GUARD_ARC


static func is_stunned(o: Dictionary) -> bool:
	return float(o.get("stun", 0.0)) > 0


static func stun(o: Dictionary, t: float) -> void:
	if not has_posture(o):
		return
	o.stun = maxf(float(o.get("stun", 0.0)), t)
	# the next attack comes after the stun, with a full wind-up the player can read
	o.atk = maxf(float(o.atk), float(o.stun) + WINDUP + 0.05)
	o.wind = 0.0
	o.sw = 0.0
	o.bar_t = 5.0


static func add_posture(w, o: Dictionary, n: float) -> void:
	if not has_posture(o) or o.dead or o.gone:
		return
	o.posture = minf(POSTURE_MAX, float(o.get("posture", 0.0)) + n)
	o.pdl = POSTURE_DELAY
	o.bar_t = 5.0
	if o.posture >= POSTURE_MAX:
		o.posture = 0.0
		o.pbrk = POSTURE_STUN
		stun(o, POSTURE_STUN)
		var c := Vector3(o.pos.x, o.pos.y + o.cy, o.pos.z)
		w.fx({"k": "stun", "p": c})
		w.fx({"k": "floater", "p": c + Vector3(0, 0.6, 0), "n": "¡Aturdido!", "e": ""})


## Called by mobs.gd/goblin_ai.gd right after a creature's melee blow with damage_player's result.
## nx/nz: unit direction from the attacker to the target.
static func after_mob_hit(w, o: Dictionary, res, nx: float, nz: float) -> void:
	if typeof(res) != TYPE_STRING:
		return
	if res == "perfect" or res == "parry":
		var perfect: bool = res == "perfect"
		stun(o, PARRIED_STAGGER * (PERFECT_RECOIL_MULT if perfect else 1.0))
		o.kx -= nx * PARRIED_PUSH * (1.6 if perfect else 1.0)
		o.kz -= nz * PARRIED_PUSH * (1.6 if perfect else 1.0)
		add_posture(w, o, POSTURE_PERFECT if perfect else POSTURE_PARRY)


## combat.gd melee_hit, per creature hit by the player's swing: sword-mob guard, guard break by heavies,
## posture from heavies, stunned bonus, riposte already in m.mu. Returns {d: damage mult, k: knock mult}.
static func player_strike(w, e: Dictionary, m: Dictionary) -> Dictionary:
	var r := {"d": 1.0, "k": 1.0}
	if not has_posture(e):
		return r
	var big: bool = m.big
	var from: Vector3 = m.p
	var c := Vector3(e.pos.x, e.pos.y + e.cy, e.pos.z)
	if float(e.get("pbrk", 0.0)) > 0:
		r.d = STUNNED_DMG_MULT
	if not Coop.auth(w):
		return r # creatures belong to the host: only the local number changes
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
	if big:
		var broke := mob_guarding(e, from) or shield_up(e, from)
		if broke:
			e.gbrk = MOB_GUARD_BREAK
			w.fx({"k": "gbreak", "p": c})
			w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "¡Guardia rota!", "e": ""})
		add_posture(w, e, POSTURE_HEAVY + (POSTURE_GUARD_BREAK if broke else 0.0))
	elif mob_guarding(e, from):
		r.d *= MOB_BLOCK_MULT
		r.k = MOB_BLOCK_KNOCK
		e.sw = 0.0
		w.fx({"k": "block", "p": c})
		w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": "Bloquea", "e": ""})
		add_posture(w, e, POSTURE_BLOCKED)
		if String(e.get("stance", "")) == "cau" and not is_stunned(e): # cold counter-attack (npc_ai.gd)
			e.atk = minf(float(e.atk), WINDUP + 0.05)
			e.press = true
	return r


## Per frame from mobs.gd update_mobs (wild creatures, after the timers): stun/guard-break/posture timers
## and the wind-up telegraph.
static func tick_mob(w, o: Dictionary, dt: float) -> void:
	if o.has("stun"):
		o.stun = maxf(0, float(o.stun) - dt)
	if o.has("pbrk"):
		o.pbrk = maxf(0, float(o.pbrk) - dt)
	if o.has("gbrk"):
		o.gbrk = maxf(0, float(o.gbrk) - dt)
	if o.has("posture") and float(o.posture) > 0:
		o.pdl = float(o.get("pdl", 0.0)) - dt
		if o.pdl <= 0:
			o.posture = maxf(0, float(o.posture) - POSTURE_DECAY * dt)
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
