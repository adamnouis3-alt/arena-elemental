## Shaped spells (mundo.html "apuntar" ~1306-1316, "hechizos con forma" ~1317-1425, setEl ~1818).
## cast(big) -> SP costs/cooldowns, staff rules (STF), aimPoint()/handPos(), and the six SPELL shapes
## (agua wave, fuego serpent, tierra spikes, aire tornado, rayo strikes, hielo spears) as headless
## effects advanced by update(w, dt). Only timing, hit tests, damage, knockback, lift and statuses are
## ported; meshes, particles, lights and camera shake are not (they are announced through w.fx()).
##
## Simplifications / notes:
## - aimPoint() uses the camera of the reference's updateCam (~1925) recomputed at cast time from
##   P.yaw/P.pitch (3p: pivot behind/right of the player with the ground pull-in; 1p if P.cam=='1p'),
##   without the shake jitter. The reference reads the camera of the last rendered frame.
## - rnd() calls that only feed visuals (particles, bolt jitter, spike rotation) are not made, so the
##   world RNG is only consumed by gameplay (rayo potente's extra strike spots).
## - The reference's fx loop sets fxLv=f.lv; Combat.hurt has no multiplier, so the damage passed to it
##   is already dmg*lv (same multiplication order as Math.round(dmg*fxLv*P.adm.dm)).
## - Net messages (send 'cast'), remote spells (loc=false) and camp alarms are not handled here.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Combat := preload("res://scripts/sim/combat.gd")

const META := "spells"


## Live effects of world `w` (each a Dictionary with at least k, e, big, lv, t).
static func active(w) -> Array:
	if not w.has_meta(META):
		w.set_meta(META, [])
	return w.get_meta(META)


## function setEl(i){P.el=(i+6)%6;...}
static func set_el(w, i: int) -> void:
	w.P.el = (i + 6) % 6
	w.fx({"k": "set_el", "e": Ref.t("KEYS")[w.P.el]})


## function cast(big)
static func cast(w, big: bool) -> void:
	var P = w.P
	var bm = w.get("bm")
	var bm_on: bool = bm is Dictionary and bool(bm.get("on", false))
	if not w.playing or w.ui_open or bm_on or P.swim or P.dead > 0:
		return
	var e: String = Ref.t("KEYS")[P.el]
	var s: Dictionary = Ref.t("SP")[e]
	var i := 1 if big else 0
	var stf: Dictionary = Ref.t("STF")
	var has_stf: bool = P.eq.baculo != null and stf.has(P.eq.baculo)
	if P.hand != "baculo" or not has_stf:
		w.msg("Pulsa X para empuñar tu báculo: solo puedes usar magia con él" if has_stf else "Necesitas un báculo para usar magia")
		return
	var cost := JS.js_round(float(s.mp[i]) * float(stf[P.eq.baculo].cost) * (1.0 - P.skv("tor") * 0.06)) # Torrente
	if P.cd[e] > 0:
		return
	if P.mp < cost:
		w.msg("Te falta maná")
		return
	P.mp -= cost
	P.cd[e] = float(s.cd[i])
	P.cast_t = 0.32
	var T := aim_point(w)
	var o := hand_pos(P)
	var dir := (T - o).normalized()
	P.face = atan2(dir.x, dir.z)
	P.face_t = 0.7
	var o2 := hand_pos(P)
	var d2 := (T - o2).normalized()
	var mu: float = P.p_mul()
	var fu = P.fus.get(P.eq.baculo)
	if fu != null:
		var fb: float = Combat.fus_bonus(int(fu.r), int(fu.get("lv", 1))) * (1.0 + P.skv("fus") * 0.1)
		var keys: Array = Ref.t("KEYS")
		mu *= 1 + (fb if fu.e == e else (0.0 if keys.has(fu.e) else fb * 0.5))
	spawn_spell(w, e, o2, d2, T, big, P.pos, mu)
	var cn = load("res://scripts/net/coop.gd").of(w)
	if cn: # send({t:'cast',e,big,o,d,T,b,mu})
		cn.send_cast(e, big, o2, d2, T, P.pos, mu)


## function spawnSpell(e,o,d,T,big,bp,loc,lv) — local spells only (loc=true).
static func spawn_spell(w, e: String, o: Vector3, d: Vector3, T: Vector3, big: bool, bp: Vector3, lv: float = 1.0) -> void:
	var L := active(w)
	var n0 := L.size()
	match e:
		"fuego": _mk_fuego(w, o, d, big)
		"agua": _mk_agua(w, o, d, big, bp)
		"tierra": _mk_tierra(w, d, big, bp)
		"aire": _mk_aire(w, o, d, big, bp)
		"rayo": _mk_rayo(w, o, T, big)
		"hielo": _mk_hielo(w, o, d, big)
		_: return
	for k in range(n0, L.size()):
		L[k].lv = lv if lv else 1.0
	w.fx({"k": "cast", "e": e, "big": big, "o": o, "d": d, "T": T, "bp": bp})


## Camera position/direction as in updateCam (~1925), without shake.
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


# ---------------- damage helpers (fxLv applied before Combat.hurt rounds) ----------------
static func _hurt(w, o: Dictionary, dmg: float, lv: float, e: String, kx: float = 0, kz: float = 0, lift: float = 0) -> void:
	Combat.hurt(w, o, dmg * lv, e, kx, kz, lift)


## function hurtArea(c,r,dmg,e,push=0,lift=0,hitSet) with the fx's lv multiplier
static func _hurt_area(w, c: Vector3, r: float, dmg: float, lv: float, e: String, push: float = 0, lift: float = 0, hit_set = null) -> void:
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
			if hit_set != null:
				hit_set[o.id] = true


## function explode(p,color,r,dmg,e,push=8)
static func _explode(w, p: Vector3, r: float, dmg: float, lv: float, e: String, push: float) -> void:
	_hurt_area(w, p, r, dmg, lv, e, push)
	w.fx({"k": "explode", "p": p, "r": r, "e": e})


# ---------------- spell constructors ----------------
static func _mk_fuego(w, o: Vector3, dir: Vector3, big: bool) -> void:
	var side := Vector3(dir.z, 0, -dir.x).normalized()
	var up := dir.cross(side).normalized()
	active(w).append({"k": "fuego", "e": "fuego", "big": big, "lv": 1.0, "t": 0.0, "sc": 1.7 if big else 1.0,
		"pos": o, "dir": dir, "side": side, "up": up, "hp": o, "sp": 21.0 if big else 25.0})


static func _mk_agua(w, o: Vector3, dir: Vector3, big: bool, bp: Vector3) -> void:
	var d2 := Vector3(dir.x, 0, dir.z).normalized()
	active(w).append({"k": "agua", "e": "agua", "big": big, "lv": 1.0, "t": 0.0, "sc": 1.6 if big else 1.0,
		"dur": 2.1 if big else 1.5, "d2": d2, "pos": bp + d2 * 1.2, "hit": {}})
	w.fx({"k": "flash", "p": o, "c": "#3a9bff"})


static func _mk_tierra(w, dir: Vector3, big: bool, bp: Vector3) -> void:
	var d2 := Vector3(dir.x, 0, dir.z).normalized()
	var r := Vector3(d2.z, 0, -d2.x)
	var n := 16 if big else 11
	var rows: Array = [-1.3, 0.0, 1.3] if big else [0.0]
	var items: Array = []
	for i in n:
		for off in rows:
			var x: float = bp.x + d2.x * (1.8 + i * 1.35) + r.x * off * (0.6 + i * 0.06)
			var z: float = bp.z + d2.z * (1.8 + i * 1.35) + r.z * off * (0.6 + i * 0.06)
			items.append({"x": x, "z": z, "t0": i * 0.045, "s": (0.65 + float(i) / n * 0.7) * (1.35 if big else 1.0), "up": false, "k": 0.0})
	var end: float = float(items[-1].t0) + 1.75
	active(w).append({"k": "tierra", "e": "tierra", "big": big, "lv": 1.0, "t": 0.0, "items": items, "end": end, "hit": {}})


static func _mk_aire(w, o: Vector3, dir: Vector3, big: bool, bp: Vector3) -> void:
	var d2 := Vector3(dir.x, 0, dir.z).normalized()
	active(w).append({"k": "aire", "e": "aire", "big": big, "lv": 1.0, "t": 0.0, "tick": 0.0, "sc": 1.55 if big else 1.0,
		"dur": 4.5 if big else 3.0, "d2": d2, "pos": bp + d2 * 2})
	w.fx({"k": "flash", "p": o, "c": "#d6efe9"})


static func _mk_rayo(w, o: Vector3, T: Vector3, big: bool) -> void:
	var spots: Array = [T]
	if big:
		for i in 3:
			var a: float = w.r() * 6.283
			var d: float = 2.5 + w.r() * 2.5
			spots.append(T + Vector3(cos(a) * d, 0, sin(a) * d))
	for i in spots.size():
		var s: Vector3 = spots[i]
		s.y = maxf(w.ground(s.x, s.z), 0)
		active(w).append({"k": "rayo", "e": "rayo", "big": big, "lv": 1.0, "t": -i * 0.12, "s": s, "done": false})
	w.fx({"k": "burst", "p": o, "c": "#ffe14a"})


static func _mk_hielo(w, o: Vector3, dir: Vector3, big: bool) -> void:
	var n := 7 if big else 3
	var spread := 0.075
	for k in n:
		var a := (k - (n - 1) / 2.0) * spread
		var ca := cos(a)
		var sa := sin(a)
		var d := Vector3(dir.x * ca + dir.z * sa, dir.y, -dir.x * sa + dir.z * ca).normalized()
		active(w).append({"k": "hielo", "e": "hielo", "big": big, "lv": 1.0, "t": 0.0, "stuck": 0.0,
			"pos": o + d * 0.3, "vel": d * 40})
	w.fx({"k": "flash", "p": o, "c": "#8ee8ff"})


# ---------------- per-frame update ----------------
## The reference's fx loop: iterate newest first, drop effects whose update returns false.
static func update(w, dt: float) -> void:
	var L := active(w)
	var i := L.size() - 1
	while i >= 0:
		if i < L.size():
			var f: Dictionary = L[i]
			var keep := false
			match f.k:
				"fuego": keep = _up_fuego(w, f, dt)
				"agua": keep = _up_agua(w, f, dt)
				"tierra": keep = _up_tierra(w, f, dt)
				"aire": keep = _up_aire(w, f, dt)
				"rayo": keep = _up_rayo(w, f, dt)
				"hielo": keep = _up_hielo(w, f, dt)
			if not keep:
				L.remove_at(i)
		i -= 1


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
		var big: bool = f.big
		_explode(w, hp, 5.5 if big else 3.4, 55.0 if big else 26.0, f.lv, "fuego", 14.0 if big else 8.0)
		return false
	return true


static func _up_agua(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	var sc: float = f.sc
	var big: bool = f.big
	var d2: Vector3 = f.d2
	var pos: Vector3 = f.pos + d2 * (15 * dt)
	pos.y = maxf(w.ground(pos.x, pos.z), -0.2) - 0.15
	f.pos = pos
	var hit: Dictionary = f.hit
	for g in w.ents.duplicate():
		if g.dead or g.gone or hit.has(g.id):
			continue
		var v: Vector3 = Combat.g_center(g) - pos
		var fw := v.x * d2.x + v.z * d2.z
		var l := absf(v.x * d2.z - v.z * d2.x)
		if fw > -1.5 and fw < 1.8 * sc and l < 3.6 * sc and v.y < 4 * sc:
			var kb := 20.0 if big else 13.0
			_hurt(w, g, 42.0 if big else 22.0, f.lv, "agua", d2.x * kb, d2.z * kb, 3)
			hit[g.id] = true
	return t < float(f.dur)


static func _up_tierra(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	var big: bool = f.big
	for it in f.items:
		var age: float = t - float(it.t0)
		if age < 0:
			continue
		if not it.up:
			it.up = true
			var p := Vector3(it.x, w.ground(it.x, it.z) + 0.3, it.z)
			p.y += 1
			_hurt_area(w, p, 1.9 * float(it.s), 40.0 if big else 24.0, f.lv, "tierra", 3, 7, f.hit)
			w.fx({"k": "spike", "x": it.x, "z": it.z, "s": it.s})
		it.k = JS.smooth(0, 0.12, age) * (1 - JS.smooth(1.3, 1.65, age))
	return t < float(f.end)


static func _up_aire(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	var sc: float = f.sc
	var big: bool = f.big
	var d2: Vector3 = f.d2
	var pos: Vector3 = f.pos + d2 * (8.5 * dt)
	pos.y = maxf(w.ground(pos.x, pos.z), -0.3)
	f.pos = pos
	f.tick -= dt
	if f.tick <= 0:
		f.tick = 0.22
		for g in w.ents.duplicate():
			if g.dead or g.gone:
				continue
			var v := Combat.g_center(g)
			var dx := pos.x - v.x
			var dz := pos.z - v.z
			var d := JS.hypot(dx, dz)
			if d < 3 * sc and v.y - pos.y < 5 * sc:
				var dd := d if d else 1.0
				var gy: float = g.y
				_hurt(w, g, 8.0 if big else 5.0, f.lv, "aire", dx / dd * 4, dz / dd * 4, 5.0 if gy < 0.3 else 0.0)
	return t < float(f.dur)


static func _up_rayo(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	var t: float = f.t
	if t < 0:
		return true
	if t < 0.32:
		return true
	if not f.done:
		f.done = true
		var big: bool = f.big
		var s: Vector3 = f.s
		_hurt_area(w, s + Vector3(0, 1.5, 0), 3.4 if big else 3.6, 30.0 if big else 34.0, f.lv, "rayo", 6, 4)
		w.fx({"k": "strike", "p": s})
	return t < 0.62


static func _up_hielo(w, f: Dictionary, dt: float) -> bool:
	f.t += dt
	if f.stuck:
		f.stuck += dt
		return f.stuck < 2.8
	var vel: Vector3 = f.vel
	vel.y -= 5 * dt
	f.vel = vel
	var pos: Vector3 = f.pos + vel * dt
	f.pos = pos
	for g in w.ents:
		if not g.dead and not g.gone and not g.tame and Combat.g_center(g).distance_to(pos) < float(g.r):
			_hurt(w, g, 15.0 if f.big else 13.0, f.lv, "hielo", vel.x * 0.08, vel.z * 0.08)
			return false
	var gy: float = w.ground(pos.x, pos.z)
	if pos.y < gy + 0.05 or (w.cols.blocked(pos.x, pos.z, 0.05) and pos.y < gy + 4):
		f.stuck = 0.001
		return true
	return f.t < 2.2
