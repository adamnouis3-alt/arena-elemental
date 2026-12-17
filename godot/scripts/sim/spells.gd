## Magia elemental (normas nuevas en magic_data.gd; sustituye a los 6 SPELL de mundo.html ~1317-1425).
## 8 elementos × {bola, poderoso, ulti} + un escudo por elemento:
##   cast(w, tier) gasta el maná, y o lanza al momento (bola) o empieza la carga en P.chan; update(w, dt) avanza
##   la carga (andas a media velocidad, un golpe la cancela: interrupt), el escudo (P.shield) y los efectos vivos.
## Se conservan de la referencia aimPoint()/handPos(), la caída de daño de hurtArea y las formas del dragón
## de fuego, los pinchos de tierra, el tornado y el rayo del cielo (ahora son los ataques poderosos).
## Ninguna tirada usa w.rnd: los puntos de los rayos salen de un patrón fijo, así el anfitrión reproduce
## exactamente los hechizos que le llegan por red. Cada golpe de área se apunta en f._bl para que pvp.gd
## pueda dañar a otros jugadores con la misma geometría.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Magic := preload("res://scripts/data/magic_data.gd")

const META := "spells"


## Efectos vivos del mundo `w` (cada uno un Dictionary con al menos k, e, tier, lv, t).
static func active(w) -> Array:
	if not w.has_meta(META):
		w.set_meta(META, [])
	return w.get_meta(META)


## setEl: 8 elementos, da la vuelta en los extremos
static func set_el(w, i: int) -> void:
	w.P.el = posmod(i, Magic.ELEMS.size())
	w.fx({"k": "set_el", "e": Magic.elem(w.P.el)})
	var G = load("res://scripts/sim/grimoire.gd")
	if w.P.eq.baculo != null and not G.staff_has(w.P, Magic.elem(w.P.el)):
		w.msg("Tu báculo no tiene núcleo de %s" % String(Magic.EL[Magic.elem(w.P.el)].n).to_lower())


## Q / rueda con el báculo: el siguiente elemento que tenga núcleo en el báculo (grimoire.gd).
static func cycle_el(w, dir: int) -> void:
	var j: int = load("res://scripts/sim/grimoire.gd").next_el(w.P, dir)
	if j < 0:
		w.msg("Tu báculo no tiene núcleos: engarza uno desde el inventario")
		return
	set_el(w, j)


## true/false (Combat.attack: clic / clic derecho) o el número de tipo (0 bola, 1 poderoso, 2 ulti, 3 escudo)
static func _tier(t) -> int:
	if t is bool:
		return Magic.PODEROSO if t else Magic.BOLA
	return clampi(int(t), 0, 3)


## Maná que cuesta un tipo con el báculo y la habilidad Torrente (la ulti además se lleva todo lo que quede).
static func cost_of(P, tier: int) -> int:
	var stf: Dictionary = Ref.t("STF")
	var c := 1.0
	if P.eq.baculo != null and stf.has(P.eq.baculo):
		c = float(stf[P.eq.baculo].cost)
	return JS.js_round(float(Magic.TIERS[tier].mp) * c * (1.0 - P.skv("tor") * 0.06))


static func cast(w, t) -> void:
	var tier := _tier(t)
	var P = w.P
	var bm = w.get("bm")
	var bm_on: bool = bm is Dictionary and bool(bm.get("on", false))
	if not w.playing or w.ui_open or bm_on or P.swim or P.dead > 0:
		return
	var stf: Dictionary = Ref.t("STF")
	var has_stf: bool = P.eq.baculo != null and stf.has(P.eq.baculo)
	if P.hand != "baculo" or not has_stf:
		w.msg("Pulsa X para empuñar tu báculo: solo puedes usar magia con él" if has_stf else "Necesitas un báculo para usar magia")
		return
	if P.chan != null: # ya estás cargando otro hechizo
		return
	var key: String = Magic.TIER_KEYS[tier]
	if float(P.cd.get(key, 0.0)) > 0:
		return
	var e := Magic.elem(P.el)
	var why: String = load("res://scripts/sim/grimoire.gd").why_not(P, e, tier) # núcleo del báculo y tomo aprendido
	if why != "":
		w.msg(why)
		return
	if P.sheath: # báculo a la espalda: lo desenvaina al lanzar (sheath.gd)
		load("res://scripts/sim/sheath.gd").draw(w)
	var cost := cost_of(P, tier)
	if P.mp < cost:
		w.msg(("La ulti necesita %d de maná" % cost) if tier == Magic.ULTI else "Te falta maná")
		return
	var spent: float = P.mp if tier == Magic.ULTI else float(cost) # la ulti te deja sin maná
	P.mp -= spent
	if tier != Magic.ESCUDO:
		reveal(w)
	var carga: float = Magic.TIERS[tier].carga
	if carga <= 0:
		release(w, tier, e)
		return
	P.chan = {"tier": tier, "e": e, "t": 0.0, "dur": carga, "mp": spent}
	P.cast_t = 0.1
	w.fx({"k": "charge", "e": e, "tier": tier})
	w.msg("Cargando %s…" % Magic.spell_name(e, tier))


## Fracción de la carga (0..1), 0 si no estás cargando
static func charge_frac(P) -> float:
	if P.chan == null:
		return 0.0
	return clampf(float(P.chan.t) / float(P.chan.dur), 0, 1)


## Corta la carga; con refund devuelve la mitad del maná gastado.
static func cancel(w, refund: bool = true) -> void:
	var P = w.P
	if P.chan == null:
		return
	if refund:
		P.mp = minf(P.mmp(), P.mp + float(P.chan.mp) * Magic.CANCEL_REFUND)
		w.msg("¡Hechizo interrumpido!")
	P.chan = null


## Te han golpeado (player_sim.damage_player): se cancela la carga.
static func interrupt(w) -> void:
	if w.P.chan != null:
		cancel(w, true)


## Lanza el hechizo ya cargado (o la bola al momento).
static func release(w, tier: int, e: String) -> void:
	var P = w.P
	P.cd[Magic.TIER_KEYS[tier]] = float(Magic.TIERS[tier].cd)
	P.cast_t = 0.32
	if tier == Magic.ESCUDO:
		raise_shield(w, e)
		return
	var T := aim_point(w)
	if tier == Magic.ULTI: # el centro de la ulti no va más allá de ULTI_REACH
		var fl := Vector3(T.x - P.pos.x, 0, T.z - P.pos.z)
		if fl.length() > Magic.ULTI_REACH:
			fl = fl.normalized() * Magic.ULTI_REACH
			T = Vector3(P.pos.x + fl.x, 0, P.pos.z + fl.z)
			T.y = w.ground(T.x, T.z)
	var o := hand_pos(P)
	var dir := (T - o).normalized()
	P.face = atan2(dir.x, dir.z)
	P.face_t = 0.7
	var o2 := hand_pos(P)
	var d2 := (T - o2).normalized()
	var mu: float = P.p_mul() * load("res://scripts/sim/attributes.gd").magic_mul(P) # mago / espadachín
	var fu = P.fus.get(P.eq.baculo)
	if fu != null: # fusión del báculo: entera si es del mismo elemento, la mitad si no
		var fb: float = Combat.fus_bonus(int(fu.r), int(fu.get("lv", 1))) * (1.0 + P.skv("fus") * 0.1)
		var fe: String = "oscuridad" if fu.e == "oscuro" else String(fu.e)
		mu *= 1 + (fb if fe == e else fb * 0.5)
	spawn_spell(w, e, o2, d2, T, tier, P.pos, mu)
	var cn = Coop.of(w)
	if cn:
		cn.send_cast(e, tier, o2, d2, T, P.pos, mu)


## Crea los efectos de un hechizo (local o recibido por red). `tier` acepta bool (antiguo big).
static func spawn_spell(w, e: String, o: Vector3, d: Vector3, T: Vector3, tier, bp: Vector3, lv: float = 1.0) -> void:
	var ti := _tier(tier)
	if not Magic.EL.has(e):
		return
	var L := active(w)
	var n0 := L.size()
	if ti == Magic.BOLA:
		_mk_bola(w, e, o, d)
	elif ti == Magic.PODEROSO:
		match e:
			"fuego": _mk_fuego(w, o, d)
			"rayo": _mk_rayo(w, o, d, T)
			"hielo": _mk_point(w, "cristal", e, T, {"dur": 1.6})
			"veneno": _mk_point(w, "nube", e, T, {"dur": 6.0, "R": 5.0, "tick": 0.0})
			"oscuridad": _mk_point(w, "vortice", e, T, {"dur": 3.5, "R": 6.0, "tick": 0.0})
			"viento": _mk_tornado(w, o, d, bp)
			"tierra": _mk_tierra(w, d, bp)
			"luz": _mk_point(w, "pilar", e, T, {"dur": 1.4})
	elif ti == Magic.ULTI:
		_mk_point(w, "ulti", e, T, {"dur": Magic.ULTI_DUR, "R": Magic.ULTI_R, "tick": 0.0, "n": 0})
	else:
		return
	for k in range(n0, L.size()):
		L[k].lv = lv if lv else 1.0
		L[k].tier = ti
		L[k].big = ti > 0
		L[k]._bl = []
	w.fx({"k": "cast", "e": e, "tier": ti, "big": ti > 0, "o": o, "d": d, "T": T, "bp": bp})


# ---------------- apuntar (mundo.html 1306-1316) ----------------
## Posición/dirección de la cámara como en updateCam (~1925), sin la sacudida.
static func cam_ray(w) -> Array:
	var P = w.P
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var cp := cos(P.pitch)
	var spp := sin(P.pitch)
	var seat := 0.0
	if P.mount != null:
		seat = float(Ref.mount(P.mount.kind).get("seat", 0))
	var cam_pos: Vector3
	var cam_look: Vector3
	if P.get("cam") == "1p" and P.dead <= 0:
		cam_pos = P.pos + Vector3(0, (0.55 if P.swim else 1.62) + seat, 0) + f * 0.15
		cam_look = cam_pos + Vector3(f.x * cp, -spp, f.z * cp)
	else:
		var piv: Vector3 = P.pos + Vector3(0, 1.75 + seat, 0) + r * -0.55
		var dist := 5.4 if P.fly else (5.0 if P.mount != null else 4.3)
		var d := 0.5
		while d <= dist:
			var x := piv.x - f.x * d * cp
			var y := piv.y + d * spp
			var z := piv.z - f.z * d * cp
			if y < w.ground(x, z) + 0.35:
				dist = maxf(0.6, d - 0.25)
				break
			d += 0.25
		cam_pos = Vector3(piv.x - f.x * dist * cp, piv.y + dist * spp, piv.z - f.z * dist * cp)
		cam_look = piv + f * 2.5 + Vector3(0, -0.25, 0)
	return [cam_pos, (cam_look - cam_pos).normalized()]


## function aimPoint(maxD=80)
static func aim_point(w, max_d: float = 80.0) -> Vector3:
	var cr := cam_ray(w)
	var o: Vector3 = cr[0]
	var cd: Vector3 = cr[1]
	var best := max_d
	for g in w.ents:
		if g.dead or g.gone or g.tame:
			continue
		var c := Combat.g_center(g)
		var mx := o.x - c.x
		var my := o.y - c.y
		var mz := o.z - c.z
		var b := mx * cd.x + my * cd.y + mz * cd.z
		var gr: float = g.r
		var cc := mx * mx + my * my + mz * mz - gr * gr
		var disc := b * b - cc
		if disc > 0:
			var t := -b - sqrt(disc)
			if t > 0 and t < best:
				best = t
	var t2 := 1.0
	while t2 < best:
		var x := o.x + cd.x * t2
		var y := o.y + cd.y * t2
		var z := o.z + cd.z * t2
		if y < w.ground(x, z):
			best = t2
			break
		t2 += 0.5
	return o + cd * best


## function handPos()
static func hand_pos(P) -> Vector3:
	var f := Vector3(sin(P.face), 0, cos(P.face))
	var r := Vector3(-f.z, 0, f.x)
	return P.pos + Vector3(0, 1.45, 0) + f * 0.55 + r * -0.3


# ---------------- daño ----------------
## hurtArea(c,r,dmg,e,push,lift,hitSet) con el multiplicador del efecto. Devuelve las criaturas alcanzadas.
## push < 0 atrae hacia el centro.
static func _hurt_area(w, c: Vector3, r: float, dmg: float, lv: float, e: String, push: float = 0, lift: float = 0, hit_set = null) -> Array:
	var out: Array = []
	for o in w.ents.duplicate():
		if o.dead or o.gone or o.tame or (hit_set != null and hit_set.has(o.id)):
			continue
		var v := Combat.g_center(o)
		var d := v.distance_to(c)
		var R: float = r + o.r * 0.7
		if d < R:
			var dx := v.x - c.x
			var dz := v.z - c.z
			var l := JS.hypot(dx, dz)
			if l == 0:
				l = 1
			Combat.hurt(w, o, dmg * (1 - 0.35 * JS.clampf_js(d / R, 0, 1)) * lv, e, dx / l * push, dz / l * push, lift)
			out.append(o)
			if hit_set != null:
				hit_set[o.id] = true
	return out


## Golpe de área de un efecto: daño, estado del elemento y registro para pvp.gd (rep: puede repetirse).
static func _blast(w, f: Dictionary, c: Vector3, r: float, dmg: float, push: float = 0, lift: float = 0, hit_set = null, rep: bool = false) -> Array:
	var hits := _hurt_area(w, c, r, dmg, f.lv, f.e, push, lift, hit_set)
	for o in hits:
		_status(w, f, o, dmg * float(f.lv))
	if not f.get("_remote", false):
		if not f.has("_bl"):
			f._bl = []
		f._bl.append({"c": c, "r": r, "d": dmg * float(f.lv), "p": push, "rep": rep})
	return hits


## Efecto propio de cada elemento sobre una criatura alcanzada (d = daño ya multiplicado).
static func _status(w, f: Dictionary, o: Dictionary, d: float) -> void:
	var P = w.P
	if f.e == "oscuridad" and not f.get("_remote", false): # robo de vida del que lanza
		P.hp = minf(P.mhp(), P.hp + d * 0.1)
	if not Coop.auth(w) or o.dead or o.gone:
		return
	match f.e:
		"fuego":
			o.burn = {"t": 3.0, "dps": d * 0.15}
		"veneno":
			o.poi = mini(5, int(o.get("poi", 0)) + 1)
			o.poi_t = 4.0
			o.poi_d = d * 0.06
		"rayo":
			if int(f.get("tier", 0)) == Magic.BOLA: # la bola de rayo salta a otra criatura cercana
				var a := Combat.g_center(o)
				for x in w.ents.duplicate():
					if x == o or x.dead or x.gone or x.tame:
						continue
					var p := Combat.g_center(x)
					if p.distance_to(a) < 6:
						Combat.hurt(w, x, d * 0.5, "rayo")
						w.fx({"k": "chain", "a": a, "b": p, "c": Magic.color("rayo")})
						break
	# hielo: Combat.hurt ya ralentiza 3 s


# ---------------- constructores ----------------
static func _mk_bola(w, e: String, o: Vector3, dir: Vector3) -> void:
	# luz: +20 % de daño · viento: empuja más · tierra: empuja y levanta
	active(w).append({"k": "bola", "e": e, "lv": 1.0, "t": 0.0, "pos": o, "vel": dir * Magic.BOLA_SPD,
		"dmg": Magic.BOLA_DMG * (1.2 if e == "luz" else 1.0), "push": 10.0 if e == "viento" else (6.0 if e == "tierra" else 4.0),
		"lift": 5.0 if e == "tierra" else 0.0})
	w.fx({"k": "flash", "p": o, "c": Magic.color(e)})


## Dragón de fuego (SPELL.fuego potente de la referencia, más fuerte)
static func _mk_fuego(w, o: Vector3, dir: Vector3) -> void:
	var side := Vector3(dir.z, 0, -dir.x).normalized()
	var up := dir.cross(side).normalized()
	active(w).append({"k": "fuego", "e": "fuego", "lv": 1.0, "t": 0.0, "sc": 1.7, "pos": o, "dir": dir, "side": side, "up": up,
		"hp": o, "sp": 21.0, "dmg": 80.0, "r": 6.0, "push": 14.0})


## Descarga del cielo: el punto apuntado y 5 a su alrededor (patrón fijo, sin w.rnd)
static func _mk_rayo(w, o: Vector3, dir: Vector3, T: Vector3) -> void:
	var a0 := atan2(dir.x, dir.z)
	var spots: Array = [T]
	for i in 5:
		var a := a0 + i * TAU / 5
		spots.append(T + Vector3(sin(a) * 4.0, 0, cos(a) * 4.0))
	for i in spots.size():
		var s: Vector3 = spots[i]
		s.y = maxf(w.ground(s.x, s.z), 0)
		active(w).append({"k": "rayo", "e": "rayo", "lv": 1.0, "t": -i * 0.12, "s": s, "done": false, "dmg": 45.0, "r": 3.6})
	w.fx({"k": "burst", "p": o, "c": Magic.color("rayo")})


## Efectos que nacen en el punto apuntado: cristal, nube, vortice, pilar, ulti
static func _mk_point(w, k: String, e: String, T: Vector3, extra: Dictionary) -> void:
	var s := T
	s.y = maxf(w.ground(s.x, s.z), -0.2)
	var f := {"k": k, "e": e, "lv": 1.0, "t": 0.0, "s": s, "done": false}
	f.merge(extra)
	active(w).append(f)


static func _mk_tornado(w, o: Vector3, dir: Vector3, bp: Vector3) -> void:
	var d2 := Vector3(dir.x, 0, dir.z).normalized()
	active(w).append({"k": "tornado", "e": "viento", "lv": 1.0, "t": 0.0, "tick": 0.0, "sc": 1.55, "dur": 4.5, "d2": d2, "pos": bp + d2 * 2})
	w.fx({"k": "flash", "p": o, "c": Magic.color("viento")})


static func _mk_tierra(w, dir: Vector3, bp: Vector3) -> void:
	var d2 := Vector3(dir.x, 0, dir.z).normalized()
	var r := Vector3(d2.z, 0, -d2.x)
	var n := 16
	var items: Array = []
	for i in n:
		for off in [-1.3, 0.0, 1.3]:
			var x: float = bp.x + d2.x * (1.8 + i * 1.35) + r.x * off * (0.6 + i * 0.06)
			var z: float = bp.z + d2.z * (1.8 + i * 1.35) + r.z * off * (0.6 + i * 0.06)
			items.append({"x": x, "z": z, "t0": i * 0.045, "s": (0.65 + float(i) / n * 0.7) * 1.35, "up": false, "k": 0.0})
	var end: float = float(items[-1].t0) + 1.75
	active(w).append({"k": "tierra", "e": "tierra", "lv": 1.0, "t": 0.0, "items": items, "end": end, "hit": {}})


# ---------------- avance por frame ----------------
static func update(w, dt: float) -> void:
	_player_tick(w, dt)
	var L := active(w)
	var i := L.size() - 1
	while i >= 0:
		if i < L.size():
			var f: Dictionary = L[i]
			var keep := false
			var source = w.get_meta("damage_source", "")
			if String(f.get("_attacker", "")) != "":
				w.set_meta("damage_source", String(f._attacker))
			match f.k:
				"bola": keep = _up_bola(w, f, dt)
				"fuego": keep = _up_fuego(w, f, dt)
				"rayo": keep = _up_rayo(w, f, dt)
				"cristal": keep = _up_once(w, f, dt, 0.3, 4.5, 75.0, 3, 7)
				"pilar": keep = _up_once(w, f, dt, 0.5, 5.0, 90.0, 6, 6)
				"nube": keep = _up_nube(w, f, dt)
				"vortice": keep = _up_vortice(w, f, dt)
				"tornado": keep = _up_tornado(w, f, dt)
				"tierra": keep = _up_tierra(w, f, dt)
				"ulti": keep = _up_ulti(w, f, dt)
			if source == "":
				w.remove_meta("damage_source")
			else:
				w.set_meta("damage_source", source)
			if not keep:
				L.remove_at(i)
		i -= 1


static func _up_bola(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var pos: Vector3 = f.pos + f.vel * dt
	f.pos = pos
	var gy: float = w.ground(pos.x, pos.z)
	var hit: bool = f.t > 2.5 or pos.y < gy + 0.1 or (w.cols.blocked(pos.x, pos.z, 0.2) and pos.y < gy + 5)
	for g in w.ents:
		if not g.dead and not g.gone and not g.tame and Combat.g_center(g).distance_to(pos) < float(g.r) + 0.45:
			hit = true
	if not hit:
		return true
	_blast(w, f, pos, Magic.BOLA_R, f.dmg, f.push, f.lift)
	w.fx({"k": "explode", "p": pos, "r": Magic.BOLA_R, "e": f.e})
	return false


static func _up_fuego(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	var sc: float = f.sc
	var dir: Vector3 = f.dir
	f.pos = f.pos + dir * (float(f.sp) * dt)
	var hp: Vector3 = f.pos + f.side * (sin(t * 8) * 0.55 * sc) + f.up * (cos(t * 6.5) * 0.4 * sc)
	f.hp = hp
	var gy: float = w.ground(hp.x, hp.z)
	var hit: bool = t > 2.6 or hp.y < gy + 0.15 or (w.cols.blocked(hp.x, hp.z, 0.2) and hp.y < gy + 5)
	for g in w.ents:
		if not g.dead and not g.gone and not g.tame and Combat.g_center(g).distance_to(hp) < float(g.r) + 0.6 * sc:
			hit = true
	if hit:
		_blast(w, f, hp, f.r, f.dmg, f.push)
		w.fx({"k": "explode", "p": hp, "r": f.r, "e": "fuego"})
		return false
	return true


static func _up_rayo(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	if t < 0.32:
		return true
	if not f.done:
		f.done = true
		var s: Vector3 = f.s
		_blast(w, f, s + Vector3(0, 1.5, 0), f.r, f.dmg, 6, 4)
		w.fx({"k": "strike", "p": s})
	return t < 0.62


## Un solo golpe de área al cabo de `at` segundos (cristal de hielo, pilar de luz)
static func _up_once(w, f: Dictionary, dt: float, at: float, r: float, dmg: float, push: float, lift: float) -> bool:
	f.t += dt
	if f.t >= at and not f.done:
		f.done = true
		_blast(w, f, f.s + Vector3(0, 1, 0), r, dmg, push, lift)
		w.fx({"k": "explode", "p": f.s + Vector3(0, 0.5, 0), "r": r, "e": f.e})
	return f.t < float(f.dur)


## Nube tóxica: daño y veneno cada .5 s
static func _up_nube(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	f.tick -= dt
	if f.tick <= 0 and f.t < float(f.dur):
		f.tick = 0.5
		_blast(w, f, f.s + Vector3(0, 1, 0), f.R, 7.0, 0, 0, null, true)
	return f.t < float(f.dur)


## Agujero negro: atrae y daña cada .3 s y al final estalla
static func _up_vortice(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	f.tick -= dt
	var c: Vector3 = f.s + Vector3(0, 1, 0)
	if f.t < float(f.dur):
		if f.tick <= 0:
			f.tick = 0.3
			_blast(w, f, c, f.R, 6.0, -5.0, 0, null, true)
		return true
	if not f.done:
		f.done = true
		_blast(w, f, c, 5.0, 45.0, 10.0, 4, null, true)
		w.fx({"k": "explode", "p": c, "r": 5.0, "e": "oscuridad"})
	return false


## Tornado: avanza, atrae y levanta cada .22 s
static func _up_tornado(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var d2: Vector3 = f.d2
	var pos: Vector3 = f.pos + d2 * (8.5 * dt)
	pos.y = maxf(w.ground(pos.x, pos.z), -0.3)
	f.pos = pos
	f.tick -= dt
	if f.tick <= 0:
		f.tick = 0.22
		_blast(w, f, pos + Vector3(0, 1, 0), 3.0 * float(f.sc), 12.0, -4.0, 5.0, null, true)
	return f.t < float(f.dur)


static func _up_tierra(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	for it in f.items:
		var age: float = t - float(it.t0)
		if age < 0:
			continue
		if not it.up:
			it.up = true
			var p := Vector3(it.x, w.ground(it.x, it.z) + 1.3, it.z)
			_blast(w, f, p, 1.9 * float(it.s), 45.0, 3, 7, f.hit)
			w.fx({"k": "spike", "x": it.x, "z": it.z, "s": it.s})
		it.k = JS.smooth(0, 0.12, age) * (1 - JS.smooth(1.3, 1.65, age))
	return t < float(f.end)


## Ulti: zona enorme que daña cada ULTI_TICK y estalla al final. Cada elemento añade lo suyo.
static func _up_ulti(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	f.tick -= dt
	var e: String = f.e
	var R: float = f.R
	var c: Vector3 = f.s + Vector3(0, 1, 0)
	if f.t < float(f.dur):
		if f.tick <= 0:
			f.tick = Magic.ULTI_TICK
			f.n += 1
			var push := {"oscuridad": -6.0, "viento": -4.0}.get(e, 0.0) as float
			var lift := {"viento": 4.0, "tierra": 6.0}.get(e, 0.0) as float
			_blast(w, f, c, R, Magic.ULTI_DMG, push, lift, null, true)
			if e == "rayo": # un rayo extra en espiral
				var a := float(f.n) * 2.4
				var rr := R * (0.25 + 0.25 * (int(f.n) % 3))
				var s: Vector3 = f.s + Vector3(sin(a) * rr, 0, cos(a) * rr)
				s.y = maxf(w.ground(s.x, s.z), 0)
				_blast(w, f, s + Vector3(0, 1.5, 0), 3.5, 30.0, 6, 4, null, true)
				w.fx({"k": "strike", "p": s})
			elif e == "luz" and not f.get("_remote", false): # la luz cura al que la lanza
				w.P.hp = minf(w.P.mhp(), w.P.hp + w.P.mhp() * 0.03)
		return true
	if not f.done:
		f.done = true
		_blast(w, f, c, R, Magic.ULTI_END * (1.5 if e == "tierra" else 1.0), 12.0, 6.0, null, true)
		w.fx({"k": "explode", "p": c, "r": R * 0.6, "e": e})
	return f.t < float(f.dur) + 0.6


# ---------------- carga y escudo del jugador local ----------------
static func _player_tick(w, dt: float) -> void:
	var P = w.P
	if P.chan != null:
		if P.dead > 0 or P.swim or P.hand != "baculo":
			cancel(w, P.dead <= 0)
		else:
			P.chan.t += dt
			P.cast_t = maxf(P.cast_t, 0.1)
			if float(P.chan.t) >= float(P.chan.dur):
				var c: Dictionary = P.chan
				P.chan = null
				release(w, int(c.tier), String(c.e))
	if P.shield != null:
		if P.dead > 0:
			P.shield = null
		else:
			_shield_tick(w, dt)


static func raise_shield(w, e: String) -> void:
	var a: float = Magic.SHIELD[e].abs
	w.P.shield = {"e": e, "hp": a, "max": a, "t": Magic.SHIELD_DUR, "tick": 0.0, "hid": e == "oscuridad"}
	w.fx({"k": "shield", "e": e})
	w.msg("%s: absorbe %d de daño" % [Magic.spell_name(e, Magic.ESCUDO), int(a)])


## El escudo absorbe parte del daño `d`; devuelve lo que pasa. Se rompe al llegar a 0.
static func absorb(w, d: float) -> float:
	var P = w.P
	var S = P.shield
	if S == null or d <= 0:
		return d
	var a := minf(float(S.hp), d)
	S.hp -= a
	w.fx({"k": "shield_hit", "e": S.e})
	if S.hp <= 0:
		P.shield = null
		w.msg("Tu escudo se ha roto")
	return d - a


## La Barrera de sombra te oculta (world.gd plist: los enemigos no te ven) hasta que atacas.
static func hidden(P) -> bool:
	return P.shield != null and bool(P.shield.get("hid", false))


static func reveal(w) -> void:
	if w.P.shield != null:
		w.P.shield.hid = false


static func _shield_tick(w, dt: float) -> void:
	var P = w.P
	var S: Dictionary = P.shield
	S.t -= dt
	if S.t <= 0:
		P.shield = null
		w.msg("Tu escudo se desvanece")
		return
	var e: String = S.e
	if e == "veneno": # naturaleza: regenera
		P.hp = minf(P.mhp(), P.hp + 4.0 * dt)
	S.tick -= dt
	if S.tick > 0:
		return
	S.tick = 0.5
	var lv: float = P.p_mul()
	var host := Coop.auth(w)
	var R: float = {"fuego": 3.0, "hielo": 4.0, "luz": 3.5, "viento": 2.5}.get(e, 0.0)
	if R > 0:
		for o in w.ents.duplicate():
			if o.dead or o.gone or o.tame:
				continue
			var dx: float = o.pos.x - P.pos.x
			var dz: float = o.pos.z - P.pos.z
			var l := JS.hypot(dx, dz)
			if l >= R + float(o.r) * 0.7:
				continue
			if l == 0:
				l = 1
			match e:
				"fuego":
					if host:
						o.burn = {"t": 2.0, "dps": 6.0 * lv}
				"hielo":
					if host:
						o.slow = maxf(float(o.get("slow", 0.0)), 1.0)
				"luz":
					Combat.hurt(w, o, 5.0 * lv, "luz", dx / l * 10, dz / l * 10)
				"viento":
					if host:
						o.kx += dx / l * 8
						o.kz += dz / l * 8
	if e == "rayo" or e == "viento": # disipa orbes (y el viento también flechas)
		var c: Vector3 = P.pos + Vector3(0, 1.1, 0)
		for ob in w.orbs.duplicate():
			if (ob.pos as Vector3).distance_to(c) < 4.0:
				w.orbs.erase(ob)
				w.fx({"k": "burst", "p": ob.pos, "c": Magic.color(e)})
				if e == "rayo":
					P.mp = minf(P.mmp(), P.mp + 5)
		if e == "viento" and "arrows" in w:
			for ar in w.arrows.duplicate():
				if ar.get("pos") is Vector3 and (ar.pos as Vector3).distance_to(c) < 4.0:
					w.arrows.erase(ar)
					w.fx({"k": "burst", "p": ar.pos, "c": Magic.color(e)})
