## Combat: hurt, kill, hurtArea, melee/updateAtk/meleeHit, fusProc/statusTick, enemy orbs, loot,
## XP and quest events (mundo.html ~1040-1050, ~1272-1305, ~1426-1470, ~1471-1486, ~1657-1680, 724).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static var _c_psim = null


static func _psim():
	if _c_psim == null:
		_c_psim = load("res://scripts/sim/player_sim.gd")
	return _c_psim


static var _c_pets = null


static func _pets():
	if _c_pets == null:
		_c_pets = load("res://scripts/sim/pets.gd")
	return _c_pets


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


static func g_center(o: Dictionary) -> Vector3:
	return Vector3(o.pos.x, o.pos.y + o.cy, o.pos.z)


## function hurt(o,dmg,e,kx=0,kz=0,lift=0) — host/solo path
static func hurt(w, o: Dictionary, dmg: float, e: String = "", kx: float = 0, kz: float = 0, lift: float = 0, by = null) -> void:
	if o.dead or o.gone or o.tame or o.get("folk", false): # townsfolk of the Salón de la Colina (town_folk.gd) are not hurt
		return
	# habilidad Ejecutor (skills.gd): +10 % por rango a enemigos con menos del 35 % de vida
	var eje: float = 1.0 + w.P.skv("eje") * 0.1 if float(o.hp) < float(o.max) * 0.35 else 1.0
	var weak: float = load("res://scripts/sim/wyvern_scream.gd").dmg_k(w, by if by != null else w.get_meta("damage_source", "me")) # chillido del wyvern
	dmg = JS.js_round(dmg * float(w.P.adm.dm) * eje * weak * load("res://scripts/sim/weather_effects.gd").elem_mul(w, e)) # clima: la lluvia apaga el fuego, etc.
	if o.boss:
		kx *= 0.1
		kz *= 0.1
		lift = 0
	if o.kind == "gob_esc" and (kx or kz) and float(o.get("gbrk", 0.0)) <= 0 and (int(o.get("parts", 0)) & 1) == 0: # gbrk: shield knocked aside (duel.gd); no shield arm (dismember.gd)
		var f: float = o.rot_y
		var l := JS.hypot(kx, kz)
		if (kx * sin(f) + kz * cos(f)) / l < -0.35:
			dmg = maxf(1, JS.js_round(dmg * 0.3))
			kx *= 0.3
			kz *= 0.3
			w.fx({"k": "block", "p": g_center(o)})
	load("res://scripts/audio/sfx.gd").play(w, "hit", g_center(o), {"kind": String(o.kind), "e": e}) # sonido del golpe (scripts/audio/sfx.gd)
	if not Coop.auth(w): # co-op client: only the local flash/number, the host applies the hit
		o.flash = 0.18
		o.bar_t = 5.0
		w.fx({"k": "floater", "p": g_center(o), "n": dmg, "e": e})
		return
	if o.boss:
		_note_boss_threat(w, o, String(w.get_meta("damage_source", "me")), dmg)
	w.fx({"k": "floater", "p": g_center(o), "n": dmg, "e": e})
	o.hp = maxf(0, o.hp - dmg)
	o.flash = 0.18
	o.bar_t = 5.0
	o.kx += kx
	o.kz += kz
	if lift:
		o.vy = maxf(o.vy, lift)
	if e == "hielo":
		o.slow = 3.0
	if o.kind != "golem":
		o.angry = 15.0
		var source = by if by != null else w.get_meta("damage_source", "me")
		load("res://scripts/sim/retaliation.gd").mark(w, o, source)
		if (o.has("rwp") or o.has("rwd")) and (source is Dictionary or String(source) not in ["", "me"]):
			o.rwhp = float(o.hp) # un golpe entre criaturas no cuenta como herida del jugador
		load("res://scripts/sim/npc_ai.gd").blow_seen(w, o) # allies who watch the blow drop their hunt and come
	if o.get("camp") != null and ResourceLoader.exists("res://scripts/sim/camps.gd"):
		load("res://scripts/sim/camps.gd").raise_alarm(w, w.camps[o.camp], 8)
	if o.hp <= 0:
		o.dk = [kx, lift, kz] # golpe mortal: hacia dónde sale despedido el cuerpo (game/ragdoll.gd)
		kill(w, o)


static func _note_boss_threat(w, o: Dictionary, id: String, dmg: float) -> void:
	if id == "" or dmg <= 0:
		return
	var threat: Dictionary = o.get("threat", {})
	var hit: Dictionary = threat.get(id, {"d": 0.0, "t": 0.0})
	var age := maxf(0.0, float(w.T) - float(hit.t))
	hit.d = float(hit.d) * exp(-age / 8.0) + dmg
	hit.t = float(w.T)
	threat[id] = hit
	o.threat = threat


## function kill(o)
static func kill(w, o: Dictionary) -> void:
	var c := g_center(o)
	if Coop.auth(w):
		load("res://scripts/sim/diplomacy.gd").on_kill(w, o, "jugador")
	load("res://scripts/sim/npc_ai.gd").on_death(w, o) # bodies raise suspicion (npc_ai.gd perception)
	w.fx({"k": "die", "p": c, "c": o.col})
	if o.get("oso_primordial",false):
		o.dead=600.
		o.fight=false
		o.pose=0
		o.mv=0.
		award_xp(w,int(o.xpv),c,"oso_primordial")
		w.stats.kills.oso_primordial=w.stats.kills.get("oso_primordial",0)+1
		w.fx({"k":"win","n":mob_name(o)})
		drop_loot(w,"cristal",4,c)
		drop_loot(w,"pocion",1,c+Vector3(.88,0.,.42))
		return
	var def: Dictionary = Ref.mob(o.kind)
	if o.boss or int(o.get("rar", 0)) >= 3 or def.has("elite") or String(o.kind).ends_with("_rey") or String(o.kind).ends_with("_jefe"):
		w.fx({"k": "kill_cam", "p": c, "boss": bool(o.boss)}) # remate a cámara lenta (game/combat_cine.gd)
	award_xp(w, 35 if o.kind == "golem" else (o.xpv if o.xpv else int(def.xp)), c, o.kind)
	w.stats.kills[o.kind] = w.stats.kills.get(o.kind, 0) + 1
	if o.boss:
		w.fx({"k": "win", "n": def.n})
		o.dead = 600.0
		o.fight = false
		o.st = "walk"
		o.pose = 0
		var off := func(a: float, r: float) -> Vector3: return Vector3(c.x + sin(a) * r, c.y, c.z + cos(a) * r)
		drop_loot(w, "cristal", 5, off.call(0, 1.5))
		drop_loot(w, "pocion", 2, off.call(2, 1.5))
		var i := 0
		for _q in w.plist():
			drop_loot(w, def.trophy, 1, off.call(4 + i * 1.3, 2.5))
			i += 1
		var ex = {"wyvern": "nrayo", "titan": "chispa", "alfa": "fhielo", "dragon_negro": "chispa"}.get(o.kind)
		if ex:
			drop_loot(w, ex, 2, off.call(1, 2))
		load("res://scripts/data/weapon_tiers.gd").drop(w, o, c) # siempre un arma épica o mejor
		load("res://scripts/sim/grimoire.gd").drop(w, o, c) # tomo de poderoso o ulti, núcleo, esencia de luz
		if o.get("tmp", false):
			_mobs().remove_ent(w, o)
		return
	if o.kind == "gob_rey":
		w.msg("¡Has derrotado al Rey goblin!")
	elif o.kind == "golem":
		w.msg("¡Gólem destruido!")
	else:
		w.msg(mob_name(o) + " derrotado")
	if o.kind == "golem":
		o.dead = 14.0
		drop_loot(w, "cristal", 1, c)
		return
	if def.has("loot"):
		var n: int
		if o.kind == "jabali":
			n = 2 + int(w.r() * 2)
		elif o.kind == "lobo":
			n = 1 + int(w.r() * 2)
		else:
			n = int(def.get("ln", 1))
		drop_loot(w, def.loot, n, c)
	if def.has("loot2") and w.r() < float(def.get("p2", 1)):
		drop_loot(w, def.loot2, int(def.get("n2", 1)), Vector3(c.x + 0.8, c.y, c.z + 0.5))
	var ri: int = o.rar
	var k := 0
	for dr in def.get("drops", []):
		if w.r() < minf(1, float(dr[3]) * (1 + ri * 0.45)):
			var a := int(dr[1])
			var b := int(dr[2])
			var n2 := a + int(w.r() * (b - a + 1)) + (1 if ri >= 3 else 0)
			drop_loot(w, dr[0], n2, Vector3(c.x + sin(k * 2.1) * 1.1, c.y, c.z + cos(k * 2.1) * 1.1))
		k += 1
	if ri >= 2 and w.r() < 0.25 * ri:
		drop_loot(w, "oro" if ri >= 4 else "cristal", ri - 1, Vector3(c.x - 0.8, c.y, c.z - 0.6))
	load("res://scripts/sim/civs.gd").coin_drop(w, o, c) # monedas de oro (civs.gd, generador propio)
	load("res://scripts/sim/elf_gear.gd").guard_drop(w, o, c) # equipo élfico de los elfos (generador propio)
	load("res://scripts/sim/camps.gd").on_leader_down(w, o) # camp morale and reinforcements (camps.gd)
	load("res://scripts/data/weapon_tiers.gd").drop(w, o, c) # armas por rareza (generador propio)
	load("res://scripts/sim/grimoire.gd").drop(w, o, c) # esencias, núcleos, tomos y báculos (generador propio)
	_mobs().remove_ent(w, o)


## function mobName(o)
static func mob_name(o: Dictionary) -> String:
	if o.has("name_custom"): return String(o.name_custom)
	var d: Dictionary = Ref.mob(o.kind)
	if d.is_empty():
		return "Gólem"
	if not d.has("gob") or d.has("civ"): # civilisations (WIP): if(!d.gob||d.civ)return d.n
		return d.n
	var L: int = o.get("lvl", 1)
	if d.gob == "gue":
		return "Goblin campeón" if L >= 30 else ("Goblin veterano" if L >= 15 else "Goblin guerrero")
	if d.gob == "exp":
		return "Goblin asesino" if L >= 15 else "Goblin explorador"
	return d.n


## function hurtArea(c,r,dmg,e,push=0,lift=0,hitSet)
static func hurt_area(w, c: Vector3, r: float, dmg: float, e: String, push: float = 0, lift: float = 0, hit_set = null) -> void:
	for o in w.ents.duplicate():
		if o.dead or o.gone or o.tame or (hit_set != null and hit_set.has(o.id)):
			continue
		var v := g_center(o)
		var d := v.distance_to(c)
		var R: float = r + o.r * 0.7
		if d < R:
			var dx := v.x - c.x
			var dz := v.z - c.z
			var l := JS.hypot(dx, dz)
			if l == 0:
				l = 1
			hurt(w, o, dmg * (1 - 0.35 * JS.clampf_js(d / R, 0, 1)), e, dx / l * push, dz / l * push, lift)
			if hit_set != null:
				hit_set[o.id] = true


# ---------------- melee ----------------
## Attack types (Chivalry 2 / Oathless, melee.gd; not in the reference): "" / "sl" slash (left click), "ov"
## overhead (wheel up: harder, narrow vertical chop), "pk" stab (wheel down: longer reach, narrow). Shape of
## the blow on the normal (non-big) attack: dmg multiplier, reach+, arc (absolute, radians half-width). Timing
## and stamina are melee.gd's (TIMES, TYPE_ST).
const STYLES := {
	"ov": {"dmg": 1.26, "reach": 0.2, "arc": 0.55},
	"pk": {"dmg": 0.9, "reach": 0.7, "arc": 0.35},
}


static var _c_melee = null


static func _melee():
	if _c_melee == null:
		_c_melee = load("res://scripts/sim/melee.gd")
	return _c_melee


static func attack(w, big: bool, style: String = "") -> void:
	if load("res://scripts/sim/afflictions.gd").mash(w): # pinned by a creature: the click is a struggle
		return
	if String(w.P.cap) == "ko" or String(w.P.cap) == "drag": # knocked out (capture.gd)
		return
	if w.P.hand == "baculo":
		if ResourceLoader.exists("res://scripts/sim/spells.gd"):
			load("res://scripts/sim/spells.gd").cast(w, big)
	else:
		if w.P.shield != null: # atacar te saca de la Barrera de sombra (spells.gd)
			w.P.shield.hid = false
		if load("res://scripts/sim/takedowns.gd").press(w, big): # stealth kill / execution (takedowns.gd)
			return
		melee(w, big, style)


## melee(big): one attack press (melee.gd press: start, morph, combo or buffer).
static func melee(w, big: bool, style: String = "") -> void:
	_melee().press(w, _melee().style_ty(style), big)


## updateAtk(dt): the swing's state machine (melee.gd tick); blows land through strike_now.
static func update_atk(w, dt: float) -> void:
	_melee().tick(w, dt)


## One blow of the player's swing A lands now: melee_hit locally, and over to the co-op host. Returns how many
## creatures it reached.
static func strike_now(w, A: Dictionary, contact := {}) -> int:
	var P = w.P
	# a riposte hits harder: folded into mu, which also travels to the co-op host
	var mu: float = P.lv_mul() * (1.0 + P.skv("fue") * 0.06) * load("res://scripts/sim/attributes.gd").melee_mul(P) * (float(_duel().RIPOSTE_DMG_MULT) if A.get("rip", false) else 1.0)
	var m := {"p": P.pos, "f": snappedf(P.face, 0.001), "w": A.id, "big": A.big, "mu": snappedf(mu, 0.001), "sd": A.side, "q": A.q,
		"ty": String(A.get("ty", "sl")), "lc": true}
	if A.has("st"):
		m.st = A.st
	var fu = P.fus.get(A.id)
	if fu:
		m.fe = fu.e
		m.fr = fu.r
		m.fl = fu.lv
	if not contact.is_empty():
		m.contact = contact
	var n := melee_hit(w, m)
	if n > 0: # the local player's own blow met someone: hit-stop (hero_visual.gd hit_stop_for)
		load("res://scripts/sim/takedowns.gd").on_hit(w, n) # execution combo (takedowns.gd)
		w.fx({"k": "hstop", "by": "P", "s": "big" if A.big else "hit"})
	var cn = Coop.of(w)
	if cn:
		m.k = A.hits.size()
		cn.send_melee_hit(m)
	return n


## meleeHit's per-weapon parameters (the `let reach=...` and `if(big){...}` statements):
## returns {reach, arc, dmg, push, lift}. Checked against the reference by tests/test_parity.gd.
static func melee_params(wid: String, mu: float, big: bool) -> Dictionary:
	var W: Dictionary = Ref.wpn(wid)
	if W.is_empty():
		W = Ref.wpn("puno")
	var T: String = W.t
	var reach := float(W.reach)
	var arc := 0.45 if T == "lanza" else (1.25 if (T == "hacha" or T == "mandoble") else (0.7 if (T == "daga" or T == "puno") else 1.0))
	var dmg := float(W.dmg) * (mu if mu else 1.0) * (float(W.get("bigm", 1.7)) if big else 1.0) # bigm: espadas élficas (elf_gear.gd)
	if T == "elfica": # arcos fluidos algo más anchos; la potente es una estocada estrecha y larga
		arc = 0.5 if big else 1.15
		if big:
			reach += 1.0
	var push := 9.0 if (T == "mandoble" or T == "hacha") else 5.0
	var lift := 5.0 if T == "mandoble" else 0.0
	if big:
		if T == "espada" or T == "hacha":
			arc = PI
			reach += 0.4
		if T == "mandoble":
			arc = PI
			reach += 1.6
			lift = 7
		if T == "lanza":
			reach += 1.5
		if T == "katana":
			reach += 0.8
			arc = 1.3
		if T == "daga":
			dmg /= 1.2
	return {"reach": reach, "arc": arc, "dmg": dmg, "push": push, "lift": lift}


## function meleeHit(m,loc)
static func melee_hit(w, m: Dictionary) -> int:
	var W: Dictionary = Ref.wpn(m.w)
	if W.is_empty():
		W = Ref.wpn("puno")
	var T: String = W.t
	var f: float = m.f
	var big: bool = m.big
	var o: Vector3 = m.p
	var mp := melee_params(m.w, m.mu, big)
	var SS: Dictionary = STYLES.get(String(m.get("st", "")), {}) if not big else {}
	if not SS.is_empty():
		mp.dmg = float(mp.dmg) * float(SS.dmg)
		mp.reach = float(mp.reach) + float(SS.reach)
		mp.arc = float(SS.arc)
	var reach: float = mp.reach
	var arc: float = mp.arc
	var dmg: float = mp.dmg
	var push: float = mp.push
	var lift: float = mp.lift
	var contact: Dictionary = m.get("contact", {})
	if contact.is_empty():
		w.fx({"k": "slash", "p": o, "f": f, "w": T, "big": big, "sd": m.sd, "glow": W.get("glow", "")})
	var n_hit := 0
	for e in w.ents.duplicate():
		if e.dead or e.gone or e.tame:
			continue
		var v := g_center(e)
		var dx := v.x - o.x
		var dz := v.z - o.z
		var d: float = JS.hypot(dx, dz) - e.r * 0.7
		var in_path := false
		if m.get("q") != null:
			var ax: float = m.q.x
			var az: float = m.q.z
			var sx := o.x - ax
			var sz := o.z - az
			var L2 := sx * sx + sz * sz
			if L2 == 0:
				L2 = 1
			var u := JS.clampf_js(((v.x - ax) * sx + (v.z - az) * sz) / L2, 0, 1)
			in_path = JS.hypot(v.x - ax - sx * u, v.z - az - sz * u) - e.r * 0.7 < 1.6
		if not contact.is_empty():
			if e.id != contact.id:
				continue
		else:
			if absf(v.y - (o.y + 1)) > 2.6 + e.cy:
				continue
			if not in_path:
				if d > reach:
					continue
				if JS.hypot(dx, dz) > 0.6 and absf(JS.wrap_a(atan2(dx, dz) - f)) > arc:
					continue
		var l := JS.hypot(dx, dz)
		if l == 0:
			l = 1
		m["dmg_est"] = dmg
		var sk: Dictionary = _duel().player_strike(w, e, m) # duelist's parry / chamber (duel_ai.gd), sneak attack
		n_hit += 1
		if sk.get("takedown", false): # silent takedown: knocked out, no damage (capture.gd)
			continue
		if sk.get("stop", false): # parried, blocked or chambered: the blade stops here
			break
		var dm2: float = dmg * float(sk.d)
		var pk: float = push * float(sk.k)
		var hp0: float = float(e.hp)
		hurt(w, e, dm2, W.get("el", ""), dx / l * pk, dz / l * pk, lift)
		if not contact.is_empty():
			w.fx({"k": "blade_contact", "p": contact.point})
		if Coop.auth(w): # cut limbs (dismember.gd): sharp heavy / overhead blows on humanoids
			load("res://scripts/sim/dismember.gd").on_hit(w, e, m, T, dm2, hp0, o)
		if m.has("fe") and Ref.t("FEL").has(m.fe):
			fus_proc(w, e, dmg, m)
	# Rams and ramps (siege.gd). Returns 0 when this world has no siege, and does not create one.
	if contact.is_empty():
		n_hit += load("res://scripts/sim/siege.gd").player_melee(w, o, f, reach, arc, dmg)
	return n_hit


## fusBonus=fu=>FB[clamp(fu.r|0,0,5)]*(1+((fu.lv||1)-1)*.15)
static func fus_bonus(r: int, lv: int) -> float:
	return float(Ref.t("FB")[int(JS.clampf_js(r, 0, 5))]) * (1 + ((lv if lv else 1) - 1) * 0.15)


## function fusProc(e,dmg,m,loc,v)
static func fus_proc(w, e: Dictionary, dmg: float, m: Dictionary) -> void:
	var F: Dictionary = Ref.t("FEL").get(m.get("fe", ""), {})
	if F.is_empty():
		return
	var b: float = dmg * fus_bonus(m.get("fr", 0), m.get("fl", 1)) * (1.0 + w.P.skv("fus") * 0.1) # Maestro de fusión
	# burst(v, FEL colour) at the hit (visual: fx_root "fus_burst")
	w.fx({"k": "fus_burst", "p": g_center(e), "c": F.c})
	var P = w.P
	if m.fe == "oscuro":
		P.hp = minf(P.mhp(), P.hp + (dmg + b) * 0.2)
	if m.fe == "fuego":
		e.burn = {"t": 3.0, "dps": b / 3}
	elif m.fe == "veneno":
		e.poi = mini(5, e.poi + 1)
		e.poi_t = 4.0
		e.poi_d = b * 0.18
	elif m.fe == "hielo":
		hurt(w, e, b * 0.8, "hielo")
	elif m.fe == "oscuro":
		hurt(w, e, b * 0.6, "")
	elif m.fe == "rayo":
		hurt(w, e, b * 0.5, "rayo")
		var a := g_center(e)
		var n := 0
		for x in w.ents.duplicate():
			if n >= 2:
				break
			if x == e or x.dead or x.gone or x.tame:
				continue
			var p := g_center(x)
			if p.distance_to(a) < 7:
				n += 1
				hurt(w, x, b, "rayo")
				w.fx({"k": "chain", "a": a, "b": p, "c": F.c}) # chainFx(a,p,F.c): .18 s bolt


## function statusTick(o,dt)
static func status_tick(w, o: Dictionary, dt: float) -> void:
	if o.burn == null and not o.poi:
		return
	if o.burn != null:
		o.burn.t -= dt
		o.b_acc += o.burn.dps * dt
		if o.burn.t <= 0:
			o.burn = null
	if o.poi:
		o.poi_t -= dt
		o.b_acc += o.poi * o.poi_d * dt
		if o.poi_t <= 0:
			o.poi = 0
	if o.b_acc >= 4 or (o.b_acc > 0 and o.burn == null and not o.poi):
		var d: float = o.b_acc
		o.b_acc = 0.0
		hurt(w, o, d, "")


# ---------------- players / pets as targets ----------------
## Returns damage_player's guard outcome for the local player ("hit", "parry", "perfect", "block", "break" or
## ""); "" for remote players (their client resolves its own guard) and pets.
## Arrows, thrown weapons, orbs and siege shots: the hit hurts but never breaks off the player's swing or
## stuns them (duel.gd _guard_hit reads the "rng_hit" meta). Only melee blows interrupt an attack.
static func hit_player_ranged(w, q: Dictionary, d: float, kx: float, kz: float, e: String = "") -> String:
	w.set_meta("rng_hit", true)
	var r := hit_player(w, q, d, kx, kz, e)
	w.set_meta("rng_hit", false)
	return r


static func hit_player(w, q: Dictionary, d: float, kx: float, kz: float, e: String = "") -> String:
	if q.local:
		return _psim().damage_player(w, d, kx * 6, kz * 6, e) # e: elemento (resistencias, elf_gear.gd)
	var cn = Coop.of(w)
	if cn:
		cn.send_dmg(q.id, d, kx, kz)
	return ""


static func hit_target(w, q: Dictionary, d: float, kx: float, kz: float, e: String = "", by = null) -> String:
	if q.has("pet"):
		_pets().pet_hurt(w, q.pet, d, by if by != null else w.get_meta("damage_source", "me"))
		return ""
	if not q.has("local"): # a creature / NPC (creature_roles.gd targets: villagers and humanoids for territorial beasts)
		hurt(w, q, d, e, kx, kz, 0.0, by)
		return ""
	return hit_player(w, q, d, kx, kz, e)


# ---------------- enemy orbs ----------------
static func shoot_orb(w, from: Vector3, v: Vector3, c: String, dmg: float) -> void:
	w.orbs.append({"pos": from, "vel": v, "c": c, "dmg": dmg, "t": 0.0})


static func update_orbs(w, dt: float) -> void:
	for ob in w.orbs.duplicate():
		ob.t += dt
		ob.pos += ob.vel * dt
		var hit := false
		for q in w.plist():
			if not q.alive:
				continue
			if Vector3(q.pos.x, q.pos.y + 1.1, q.pos.z).distance_to(ob.pos) < (1.3 if ob.dmg > 10 else 0.95):
				if Coop.auth(w):
					hit_player_ranged(w, q, ob.dmg, ob.vel.x / 14, ob.vel.z / 14, "magia") # orbes de magia (resistencias)
				w.fx({"k": "burst", "p": ob.pos, "c": ob.c})
				hit = true
				break
		if not hit and ob.get("fl", false) and Coop.auth(w): # volea de un jefe alado: también hiere a PNJ armados (flyer_roam.gd)
			var Roam = load("res://scripts/sim/flyer_roam.gd")
			for e in w.ents:
				if absf(e.pos.x - ob.pos.x) < 3.0 and absf(e.pos.z - ob.pos.z) < 3.0 and Roam.is_prey(w, e) \
						and Vector3(e.pos.x, e.pos.y + float(e.cy), e.pos.z).distance_to(ob.pos) < float(e.r) + 0.9:
					hurt(w, e, ob.dmg, "magia", ob.vel.x / 14, ob.vel.z / 14)
					w.fx({"k": "burst", "p": ob.pos, "c": ob.c})
					hit = true
					break
		if hit or not (ob.pos.y > Terrain.ground(ob.pos.x, ob.pos.z) and ob.t < 3.5):
			w.orbs.erase(ob)


# ---------------- loot ----------------
static func drop_loot(w, item: String, n: int, c: Vector3) -> void:
	if not Ref.t("ITEMS").has(item):
		return
	var y := maxf(Terrain.ground(c.x, c.z), 0) + 0.5
	if w.cols.cave_at(c.x, c.z, c.y) != null: # underground (dungeons.gd): on the dungeon floor
		y = w.ground_at(c.x, c.z, c.y) + 0.5
	var l := {"id": w.uid(), "item": item, "n": n, "x": c.x, "y": y, "z": c.z, "t": 0.0}
	load("res://scripts/sim/physics_props.gd").launch(l) # sale despedido y rebota (physics_props.gd)
	w.loot.append(l)


static func update_loot(w, dt: float, _t: float) -> void:
	var P = w.P
	var Phys = load("res://scripts/sim/physics_props.gd")
	for l in w.loot.duplicate():
		l.t += dt
		Phys.tick(w, l, dt)
		if P.dead <= 0 and JS.hypot(P.pos.x - l.x, P.pos.z - l.z) < 1.8 and absf(P.pos.y + 0.5 - l.y) < 2.5:
			P.inv[l.item] += l.n
			w.msg("+%d %s" % [l.n, Ref.item_name(l.item)])
			w.loot.erase(l)
			continue
		if l.t > 150 and Coop.auth(w):
			w.loot.erase(l)


# ---------------- XP and quests ----------------
static func award_xp(w, n: int, c: Vector3, k: String) -> void:
	if not Coop.auth(w) or not n:
		return
	if JS.hypot(w.P.pos.x - c.x, w.P.pos.z - c.z) < 70:
		gain_xp(w, n)
		q_event(w, "kill", k)
	var cn = Coop.of(w)
	if cn:
		cn.send_xp(n, c, k)


## function gainXP(n)
static func gain_xp(w, n: int) -> void:
	var P = w.P
	if n <= 0:
		return
	P.xp += n
	var up := false
	while P.lvl < 200 and P.xp >= P.xp_need(P.lvl):
		P.xp -= P.xp_need(P.lvl)
		P.lvl += 1
		up = true
	if up:
		P.hp = P.mhp()
		P.mp = P.mmp()
		w.msg("¡Nivel %d! Más vida, maná y daño" % P.lvl)


## curQuest(): story quests, then endless hunting contracts
static func cur_quest(w):
	var P = w.P
	var Q: Array = Ref.t("QUESTS")
	if P.q.i < Q.size():
		return Q[P.q.i]
	if P.q.c == null:
		var CK: Array = Ref.t("CONTRACT_K")
		var k: String = CK[int(randf() * CK.size())]
		var n := 4 + int(randf() * 5)
		P.q.c = {"t": "Contrato de caza", "d": "Derrota %d %s%s." % [n, String(Ref.mob(k).n).to_lower(), "s" if n > 1 else ""], "type": "kill", "arg": [k], "n": n, "xp": 120 + n * 25, "rew": {"oro": 1, "cristal": 2}}
	return P.q.c


## function qEvent(type,arg,n=1)
static func q_event(w, type: String, arg = null, n: int = 1) -> void:
	var P = w.P
	var Q = cur_quest(w)
	if Q == null or P.q.done or Q.type != type:
		return
	if Q.has("arg") and Q.arg != null:
		if typeof(Q.arg) == TYPE_ARRAY:
			if not Q.arg.has(arg):
				return
		elif Q.arg != arg:
			return
	P.q.n = mini(int(Q.n), P.q.n + n)
	if P.q.n >= int(Q.n):
		P.q.done = true
		w.msg("¡Misión cumplida! Vuelve con la Maestra Ilia")


## function turnIn()
static func turn_in(w) -> void:
	var P = w.P
	var Q = cur_quest(w)
	if not P.q.done:
		return
	for k in Q.rew:
		P.inv[k] += int(Q.rew[k])
	gain_xp(w, int(Q.xp))
	w.msg("Recompensa: %d XP" % int(Q.xp))
	load("res://scripts/audio/sfx.gd").play(w, "quest_complete") # misión completada (interfaz)
	if P.q.i < Ref.t("QUESTS").size():
		P.q.i += 1
	else:
		P.q.c = null
	P.q.n = 0
	P.q.done = false
	if cur_quest(w).type == "tame" and P.pets.size():
		q_event(w, "tame")
