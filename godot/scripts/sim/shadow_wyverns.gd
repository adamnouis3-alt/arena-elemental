## Jinetes de la Torre sobre el wyvern gris: patrullan las Tierras Sombrías y sobrevuelan campamentos.
## Conserva el rig y el vuelo del wyvern existente; este módulo solo dirige su posición y enlaza al jinete.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Coop := preload("res://scripts/net/coop.gd")
const K := "wyvern_gris"
const RIDER := "jinete_espectral"
const CHECK := 12.0
const FIRST := 210.0
const SPEED := 10.0
const TOWER := "res://scripts/world/landmarks.gd"
const MOBS := "res://scripts/sim/mobs.gd"
const SHADOW := "res://scripts/sim/shadow_riders.gd"
const RAID_CD := 48.0
const RAID_WARN := 8.0


static func _tower(w) -> Dictionary:
	# la Torre Oscura se eliminó: su base es el rincón de los espectros (spy_ops.gd origin)
	var o: Vector2 = load("res://scripts/sim/spy_ops.gd").origin(w)
	return {"keep": {"x": o.x, "z": o.y}}


static func spawn_pair(w, angle: float = 0.0) -> Array:
	var L := _tower(w)
	if L.is_empty() or not L.has("keep"):
		return []
	var cx := float(L.keep.x)
	var cz := float(L.keep.z)
	var x := cx + sin(angle) * 55.0
	var z := cz + cos(angle) * 55.0
	var wy: Dictionary = load(MOBS).mk_mob(w, K, x, z, null, {"lvl": 24, "rar": 0})
	wy.pos = Vector3(x, w.ground_at(x, z, 80.0) + 32.0, z)
	wy.y = 32.0
	wy.swy = true
	wy.swa = angle
	wy.sra = RAID_CD
	wy.swrider = ""
	wy.hp0 = wy.hp
	var r: Dictionary = load(MOBS).mk_mob(w, RIDER, x, z, null, {"lvl": 24, "rar": 0})
	r.swr = String(wy.id)
	r.srd = String(wy.id) # el rig usa el clip de montar ya existente
	r.flag = "delfo"
	r.angry = 0.0
	wy.swrider = String(r.id)
	r.pos = seat_pos(wy)
	r.y = wy.y + 2.0
	return [wy, r]


static func seat_pos(wy: Dictionary) -> Vector3:
	var f := float(wy.get("rot_y", 0.0))
	return wy.pos + Vector3(sin(f) * 0.35, 2.0, cos(f) * 0.35)


## El estado de la montura no viaja como campo extra: el cliente lo deduce de posiciones ya sincronizadas.
static func client_links(w) -> void:
	var flyers: Array = []
	for wy in w.ents:
		if String(wy.get("kind", "")) == K and not wy.gone:
			flyers.append(wy)
	for r in w.ents:
		if String(r.get("kind", "")) != RIDER or r.gone:
			continue
		r.erase("srd")
		for wy in flyers:
			if JS.hypot(r.pos.x - wy.pos.x, r.pos.z - wy.pos.z) < 1.0 and r.pos.y - wy.pos.y > 1.2 and r.pos.y - wy.pos.y < 3.2:
				r.srd = wy.id
				break


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai or not w.spawning:
		return
	var L := _tower(w)
	if L.is_empty() or not L.has("keep"):
		return
	var pairs: Array = []
	for wy in w.ents:
		if not wy.gone and bool(wy.get("swy", false)):
			pairs.append(wy)
			_update_pair(w, wy, dt, L)
	var cd := float(w.get_meta("shadow_wyvern_cd", FIRST)) - dt
	if cd <= 0.0 and pairs.is_empty():
		var q := Vector2(float(L.keep.x), float(L.keep.z))
		if JS.hypot(w.P.pos.x - q.x, w.P.pos.z - q.y) < 190.0:
			spawn_pair(w, 0.6)
			cd = CHECK
		else:
			cd = 30.0
	w.set_meta("shadow_wyvern_cd", cd)


static func _update_pair(w, wy: Dictionary, dt: float, L: Dictionary) -> void:
	var r = w.find_ent(String(wy.get("swrider", "")))
	if float(wy.hp) <= 0.0 or float(wy.hp) < float(wy.max) * 0.35:
		fall(w, wy, r)
		return
	if r == null or r.gone or float(r.hp) <= 0.0:
		wy.erase("swrider")
		wy.swy = false
		return
	wy.swa = fposmod(float(wy.get("swa", 0.0)) + dt * 0.22, TAU)
	var a := float(wy.swa)
	var rad := 56.0 + 20.0 * sin(a * 0.5)
	var x := float(L.keep.x) + sin(a) * rad
	var z := float(L.keep.z) + cos(a) * rad
	var raid_target = wy.get("srtarget")
	if raid_target is Dictionary:
		var tx := float(raid_target.x)
		var tz := float(raid_target.z)
		if bool(wy.get("srdive", false)):
			var dx: float = tx - wy.pos.x
			var dz: float = tz - wy.pos.z
			var dist := JS.hypot(dx, dz)
			if dist < 12.0:
				_raid_hit(w, wy, tx, tz)
				wy.erase("srtarget")
				wy.erase("srdive")
				wy.sra = RAID_CD
			else:
				var step: float = minf(dist, SPEED * 1.65 * dt)
				x = wy.pos.x + dx / maxf(0.01, dist) * step
				z = wy.pos.z + dz / maxf(0.01, dist) * step
		else:
			wy.srwarn = float(wy.srwarn) - dt
			if float(wy.srwarn) <= 0.0:
				wy.srdive = true
	else:
		wy.sra = float(wy.get("sra", RAID_CD)) - dt
		if float(wy.sra) <= 0.0:
			var target := _raid_target(w)
			if not target.is_empty():
				wy.srtarget = target
				wy.srwarn = RAID_WARN
				var camp: Dictionary = w.camps[int(target.i)]
				w.msg("¡El wyvern de la Torre prepara una incursión sobre %s! Busca refugio" % String(camp.get("n", "un campamento")))
	var gy: float = w.ground_at(x, z, wy.pos.y)
	var y: float = gy + 30.0 + 5.0 * sin(a * 2.0)
	wy.pos = Vector3(x, y, z)
	wy.y = y - gy
	wy.rot_y = atan2(x - wy.pos.x, z - wy.pos.z) if x != wy.pos.x or z != wy.pos.z else a + PI * 0.5
	wy.face = wy.rot_y
	wy.mv = SPEED
	wy.vx = cos(a) * SPEED
	wy.vz = -sin(a) * SPEED
	wy.st = "walk"
	r.pos = seat_pos(wy)
	r.y = wy.y + 2.0
	r.rot_y = wy.rot_y
	r.face = wy.rot_y
	r.mv = SPEED
	r.pose = 0
	r.af = 0


static func _raid_target(w) -> Dictionary:
	var RW = load("res://scripts/sim/race_wars.gd")
	var L := _tower(w)
	if L.is_empty() or not L.has("keep"):
		return {}
	var best := {}
	var bd := INF
	for i in w.camps.size():
		var race: String = RW.owner(w, i)
		if race == "delfo" or not RW.hostile("delfo", race):
			continue
		var c: Dictionary = w.camps[i]
		var d := JS.hypot(float(c.x) - float(L.keep.x), float(c.z) - float(L.keep.z))
		if d < bd:
			bd = d
			best = {"i": i, "x": float(c.x), "z": float(c.z)}
	return best


static func _raid_hit(w, wy: Dictionary, x: float, z: float) -> void:
	var Combat = load("res://scripts/sim/combat.gd")
	var hit := false
	for o in w.ents:
		if o.gone or o.dead or o.tame or o == wy:
			continue
		if JS.hypot(o.pos.x - x, o.pos.z - z) > 14.0:
			continue
		if load("res://scripts/sim/race_wars.gd").fac_of(o) == "delfo":
			continue
		Combat.hurt(w, o, 45.0, "oscura", 0.0, 0.0, 2.0)
		hit = true
		break
	w.fx({"k": "burst", "p": Vector3(x, w.ground_at(x, z, wy.pos.y) + 1.0, z), "c": "#8d24d5"})
	if hit:
		w.msg("El wyvern de la Torre golpea y se retira: los defensores resisten el ataque")
	else:
		w.msg("El wyvern de la Torre rasga las defensas y se retira")


static func rider_tick(w, r: Dictionary, _dt: float, _t: float) -> void:
	var wy = w.find_ent(String(r.get("swr", "")))
	if wy == null or wy.gone or not bool(wy.get("swy", false)):
		r.erase("swr")
		return
	r.pos = seat_pos(wy)
	r.y = wy.y + 2.0
	r.rot_y = wy.rot_y
	r.face = wy.rot_y
	r.vx = 0.0
	r.vz = 0.0
	r.mv = float(wy.mv)
	r.pose = 0
	r.af = 0


static func fall(w, wy: Dictionary, r) -> void:
	wy.swy = false
	wy.erase("swrider")
	if r == null or r.gone:
		return
	r.erase("swr")
	r.erase("srd")
	var x: float = wy.pos.x
	var z: float = wy.pos.z
	var y: float = wy.pos.y + 2.0
	r.pos = Vector3(x, y, z)
	r.y = maxf(0.0, y - w.ground_at(x, z, y))
	r.vy = 0.0
	r.angry = 12.0
	r.aws = 2
	w.msg("¡El jinete de la Torre cae del wyvern!")
