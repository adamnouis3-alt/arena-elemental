## Vuelo de los jefes alados, llamado desde mobs.gd update_boss (antes estaba allí mismo):
##  - Wyvern de Tormenta: la referencia (updateBoss ~2073-2124: círculo, volea de 3/5 orbes, picado con aviso)
##    pero más ligero y rápido (petición del usuario): WYV_SPD × velocidad, círculo más cerrado y rápido,
##    giros y ascensos más vivos, picado más veloz y frecuente y una pasada rasante ("swoop") con garras.
##  - Dragón Negro: vuela más alto y más lento; su ataque principal es el aliento de fuego (dragon_fire.gd):
##    pasadas en vuelo quemando una franja que cruza al objetivo y aterrizajes con aliento en abanico. Ambos
##    van avisados (pose 1: cabeza en alto y garganta encendida; anillos/abanico en el suelo). Las voleas de
##    orbes carmesí quedan como ataque secundario.
## Devuelve [mx, mz, sp] como las demás ramas de update_boss; o.fh es la altura deseada sobre el suelo.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Fire := preload("res://scripts/sim/dragon_fire.gd")

# ---- wyvern: más rápido y ágil (valores de la referencia entre paréntesis)
const WYV_SPD := 1.45 # × MOB.spd (11 → 16 m/s)
const WYV_CIRCLE_R := 13.0 # (16)
const WYV_CIRCLE_W := 0.95 # rad/s alrededor del objetivo (.55; enfurecido ×1.35)
const WYV_DIVE_SPD := 46.0 # (34)
const WYV_DIVE_CD := 6.0 # (9; enfurecido 4.5, ref 6)
const WYV_STEER := 9.0 # respuesta de la velocidad (5)
const WYV_TURN := 8.0 # giro del cuerpo (4)
const WYV_CLIMB := 2.6 # subida/bajada (1.5; en picado o rasante 5, ref 3.5)
const WYV_SWOOP_CD := 7.0
const WYV_JINK_T := 2.5 # s entre cambios de sentido (+0..2.5)
const WYV_JINK_R := 4.0 # m que entra y sale del círculo
const WYV_SWOOP_T := 1.6
const WYV_SWOOP_SPD := 30.0
const WYV_SWOOP_FH := 2.5
const WYV_SWOOP_DMG := 18.0
# ---- dragón negro
const DRG_FH := 20.0 # altura de crucero
const DRG_CIRCLE_R := 24.0
const DRG_CIRCLE_W := 0.35
const DRG_SPD := 1.0 # × MOB.spd
const DRG_STEER := 3.5
const DRG_TURN := 3.5
const DRG_CLIMB := 1.2
const DRG_LEASH := 60.0
const DRG_BREATH_CD := 7.0 # enfurecido 5
const DRG_ORB_CD := 3.4 # enfurecido 2.6
const DRG_ORB_DMG := 18.0
const DRG_STRAFE_WIND := 1.4 # aviso de la pasada (enfurecido 1.0)
const DRG_STRAFE_FH := 8.0
const DRG_STRAFE_SPD := 20.0
const DRG_STRAFE_T := 2.4
const DRG_STRAFE_LEN := 18.0 # la franja va de 18 m antes a 18 m después del objetivo
const DRG_STRAFE_AIM := 9.0 # el chorro cae 9 m por delante
const DRG_LAND_D := 15.0 # aterriza a esta distancia del objetivo
const DRG_GROUND_WIND := 1.3 # aviso del aliento en tierra (enfurecido 0.9)
const DRG_GROUND_T := 3.0
const DRG_SWEEP := 0.75 # medio barrido (rad)
const DRG_GROUND_RANGE := 18.0


static func is_dragon(o: Dictionary) -> bool:
	return o.kind == "dragon_negro"


static func steer(o: Dictionary) -> float:
	return DRG_STEER if is_dragon(o) else WYV_STEER


static func turn(o: Dictionary) -> float:
	return DRG_TURN if is_dragon(o) else WYV_TURN


static func leash(o: Dictionary) -> float:
	return DRG_LEASH if is_dragon(o) else 52.0


static func climb(o: Dictionary) -> float:
	var fast: bool = o.st == "dive" or o.st == "swoop"
	if is_dragon(o):
		return 2.0 if o.st == "land" or o.st == "strafe_wind" else DRG_CLIMB
	return 5.0 if fast else WYV_CLIMB


## Altura deseada sin objetivo (de vuelta a la guarida); también corta el aliento.
static func home_fh(o: Dictionary, far: bool) -> float:
	Fire.stop(o)
	var cruise := DRG_FH if is_dragon(o) else 14.0
	return cruise if o.fight else (8.0 if far else 0.0)


static func tick(w, o: Dictionary, tgt, d: float, dt: float, t: float, enr: bool) -> Array:
	if is_dragon(o):
		return _dragon(w, o, tgt, d, dt, t, enr)
	return _wyvern(w, o, tgt, d, dt, t, enr)


static func _spd(o: Dictionary) -> float:
	return float(load("res://scripts/data/ref_data.gd").mob(o.kind).spd)


# ======================================================================= wyvern
static func _wyvern(w, o: Dictionary, tgt, d: float, dt: float, t: float, enr: bool) -> Array:
	var gp: Vector3 = o.pos
	var dx: float = tgt.pos.x - gp.x
	var dz: float = tgt.pos.z - gp.z
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	var bcol := "#ffe14a"
	o.dcd = o.get("dcd", 4.0) - dt
	o.scd = o.get("scd", 5.0) - dt
	if o.st == "aim":
		o.st_t -= dt
		o.pose = 1
		o.fh = 18.0
		o.face = atan2(o.sx - gp.x, o.sz - gp.z)
		if o.st_t <= 0:
			o.st = "dive"
			o.st_t = 1.1
			o.pose = 2
	elif o.st == "dive":
		o.st_t -= dt
		o.fh = 0.0
		var ex: float = o.sx - gp.x
		var ez: float = o.sz - gp.z
		var el := JS.hypot(ex, ez)
		o.face = atan2(ex, ez)
		if el > 1:
			mx = ex / el
			mz = ez / el
			sp = minf(WYV_DIVE_SPD, el * 7)
		if (el < 2 and o.y < 3) or o.st_t <= 0:
			o.st = "walk"
			o.pose = 0
			o.dcd = WYV_DIVE_CD * 0.75 if enr else WYV_DIVE_CD
			o.atk = 1.5
			var R := 5.0
			for q in w.targets():
				if not q.alive:
					continue
				var qd := JS.hypot(q.pos.x - o.sx, q.pos.z - o.sz)
				if qd < R and q.pos.y - Terrain.ground(q.pos.x, q.pos.z) < 4:
					var qn := qd if qd else 1.0
					Combat.hit_target(w, q, 30, (q.pos.x - o.sx) / qn * 2.5, (q.pos.z - o.sz) / qn * 2.5)
			w.fx({"k": "boom", "x": o.sx, "z": o.sz, "r": R, "c": bcol})
	elif o.st == "swoop":
		# pasada rasante: baja en picado suave, cruza al objetivo con las garras y vuelve a subir
		o.st_t -= dt
		o.pose = 2
		o.fh = WYV_SWOOP_FH if o.st_t > 0.45 else 12.0
		mx = o.cdx
		mz = o.cdz
		sp = WYV_SWOOP_SPD
		o.face = atan2(mx, mz)
		for q in w.targets():
			if not q.alive or o.hit_s.has(q.id):
				continue
			if JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z) < float(o.r) + 1.2 and absf(gp.y - q.pos.y) < 5.5: # not someone far above
				o.hit_s[q.id] = true
				Combat.hit_target(w, q, WYV_SWOOP_DMG, o.cdx * 2.5, o.cdz * 2.5)
				_grab(w, o, q)
		if o.st_t <= 0:
			o.st = "walk"
			o.pose = 0
			o.atk = maxf(float(o.atk), 1.0)
	else:
		o.fh = 14 + sin(t * 0.7) * 3
		# vuelo nervioso: cambia de sentido de vez en cuando y el radio respira (quiebros)
		o.jt = float(o.get("jt", 3.0)) - dt
		if o.jt <= 0:
			o.jt = WYV_JINK_T + w.r() * 2.5
			o.cdir = -float(o.get("cdir", 1.0))
		o.ca = o.get("ca", 0.0) + dt * WYV_CIRCLE_W * (1.35 if enr else 1.0) * float(o.get("cdir", 1.0))
		o.face = atan2(dx, dz)
		var cr := WYV_CIRCLE_R + WYV_JINK_R * sin(t * 1.9 + float(o.wob))
		var cx: float = tgt.pos.x + sin(o.ca) * cr
		var cz: float = tgt.pos.z + cos(o.ca) * cr
		var ex2: float = cx - gp.x
		var ez2: float = cz - gp.z
		var el2 := JS.hypot(ex2, ez2)
		if el2 > 1:
			mx = ex2 / el2
			mz = ez2 / el2
			sp = minf(_spd(o) * WYV_SPD * (1.3 if enr else 1.0), el2 * 2.5)
		if o.dcd <= 0 and d < 34:
			o.st = "aim"
			o.st_t = 0.9 if enr else 1.3
			o.sx = snappedf(tgt.pos.x, 0.01)
			o.sz = snappedf(tgt.pos.z, 0.01)
			w.fx({"k": "tele", "x": o.sx, "z": o.sz, "r": 5, "d": o.st_t + 0.5, "c": bcol})
		elif o.scd <= 0 and d < 30 and d > 6:
			var l := maxf(0.01, JS.hypot(dx, dz))
			o.st = "swoop"
			o.st_t = WYV_SWOOP_T
			o.cdx = dx / l
			o.cdz = dz / l
			o.hit_s = {}
			o.scd = WYV_SWOOP_CD * (0.7 if enr else 1.0)
			w.fx({"k": "tele", "x": tgt.pos.x, "z": tgt.pos.z, "r": 3, "d": 0.7, "c": bcol})
		elif o.atk <= 0 and d < 46:
			o.atk = 1.8 if enr else 2.6
			o.pose = 1
			o.pose_t = 0.4
			fan(w, Vector3(gp.x, gp.y + 2.6, gp.z), tgt, 5 if enr else 3, 0.15, 22, bcol, 16)
	return [mx, mz, sp]


# ======================================================================= dragón negro
static func _dragon(w, o: Dictionary, tgt, d: float, dt: float, t: float, enr: bool) -> Array:
	var gp: Vector3 = o.pos
	var dx: float = tgt.pos.x - gp.x
	var dz: float = tgt.pos.z - gp.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	var spd := _spd(o) * DRG_SPD
	var bcol := "#ff2a3a"
	o.bcd = o.get("bcd", 4.0) - dt
	match String(o.st):
		"strafe_wind":
			# aviso: sube la cabeza (garganta encendida) mientras baja hacia el inicio de la franja
			o.st_t -= dt
			o.pose = 1
			o.fh = DRG_STRAFE_FH
			var ex: float = o.sx - gp.x
			var ez: float = o.sz - gp.z
			var el := JS.hypot(ex, ez)
			if el > 2:
				mx = ex / el
				mz = ez / el
				sp = minf(spd * 1.6, el * 2)
			o.face = atan2(o.cdx, o.cdz)
			if o.st_t <= 0:
				o.st = "strafe"
				o.st_t = DRG_STRAFE_T
				o.pose = 3
		"strafe":
			o.st_t -= dt
			o.pose = 3
			o.fh = DRG_STRAFE_FH
			mx = o.cdx
			mz = o.cdz
			sp = DRG_STRAFE_SPD
			o.face = atan2(o.cdx, o.cdz)
			Fire.breathe(w, o, Fire.ground_aim(o, o.face, DRG_STRAFE_AIM + float(o.vscale) * Fire.MOUTH_Z), dt)
			if o.st_t <= 0:
				_end_breath(o, enr)
		"land":
			o.st_t -= dt
			o.pose = 0
			o.fh = 0.0
			var ex: float = o.sx - gp.x
			var ez: float = o.sz - gp.z
			var el := JS.hypot(ex, ez)
			if el > 1.5:
				mx = ex / el
				mz = ez / el
				sp = minf(spd * 1.3, el * 1.5)
			o.face = atan2(dx, dz)
			if (o.y < 0.8 and el < 4) or o.st_t <= 0:
				o.st = "breath_wind"
				o.st_t = 0.9 if enr else DRG_GROUND_WIND
				o.pose = 1
				o.bfa = atan2(dx, dz)
				o.bsg = 1.0 if w.r() < 0.5 else -1.0
				Fire.tele_cone(w, o, o.bfa, DRG_SWEEP, DRG_GROUND_RANGE + float(o.vscale) * Fire.MOUTH_Z, o.st_t + DRG_GROUND_T)
		"breath_wind":
			o.st_t -= dt
			o.pose = 1
			o.fh = 0.0
			o.face = o.bfa - o.bsg * DRG_SWEEP
			if o.st_t <= 0:
				o.st = "breath"
				o.st_t = DRG_GROUND_T
				o.pose = 3
		"breath":
			o.st_t -= dt
			o.pose = 3
			o.fh = 0.0
			var k := clampf(1.0 - o.st_t / DRG_GROUND_T, 0.0, 1.0)
			o.face = o.bfa + o.bsg * DRG_SWEEP * (2.0 * k - 1.0)
			# el chorro sigue a la cabeza (rot_y), que va un poco por detrás del barrido deseado
			Fire.breathe(w, o, Fire.ground_aim(o, float(o.rot_y), DRG_GROUND_RANGE * (0.55 + 0.45 * k) + float(o.vscale) * Fire.MOUTH_Z * 0.5), dt)
			if o.st_t <= 0:
				_end_breath(o, enr)
		_:
			o.fh = DRG_FH + sin(t * 0.5) * 3
			o.ca = o.get("ca", 0.0) + dt * DRG_CIRCLE_W * (1.3 if enr else 1.0)
			o.face = atan2(dx, dz)
			var cx: float = tgt.pos.x + sin(o.ca) * DRG_CIRCLE_R
			var cz: float = tgt.pos.z + cos(o.ca) * DRG_CIRCLE_R
			var ex2: float = cx - gp.x
			var ez2: float = cz - gp.z
			var el2 := JS.hypot(ex2, ez2)
			if el2 > 1:
				mx = ex2 / el2
				mz = ez2 / el2
				sp = minf(spd * (1.2 if enr else 1.0), el2 * 2)
			if o.bcd <= 0 and d < 55:
				if w.r() < 0.55:
					# pasada: franja que cruza al objetivo en la dirección dragón→objetivo
					o.st = "strafe_wind"
					o.st_t = 1.0 if enr else DRG_STRAFE_WIND
					o.cdx = dx / l
					o.cdz = dz / l
					o.sx = tgt.pos.x - o.cdx * DRG_STRAFE_LEN
					o.sz = tgt.pos.z - o.cdz * DRG_STRAFE_LEN
					for i in 5:
						var f := -0.6 + i * 0.5
						w.fx({"k": "tele", "x": tgt.pos.x + o.cdx * DRG_STRAFE_LEN * f, "z": tgt.pos.z + o.cdz * DRG_STRAFE_LEN * f,
							"r": 3.4, "d": o.st_t + DRG_STRAFE_T * (0.3 + 0.15 * i), "c": bcol})
				else:
					o.st = "land"
					o.st_t = 5.0
					o.sx = tgt.pos.x - dx / l * DRG_LAND_D
					o.sz = tgt.pos.z - dz / l * DRG_LAND_D
				w.fx({"k": "dragon_roar", "x": gp.x, "z": gp.z, "id": o.id})
			elif o.atk <= 0 and d < 50:
				o.atk = 2.6 if enr else DRG_ORB_CD
				o.pose = 1
				o.pose_t = 0.5
				fan(w, Fire.mouth(o), tgt, 5 if enr else 3, 0.15, 22, bcol, DRG_ORB_DMG)
	return [mx, mz, sp]


static func _end_breath(o: Dictionary, enr: bool) -> void:
	Fire.stop(o)
	o.st = "walk"
	o.pose = 0
	o.bcd = DRG_BREATH_CD * (5.0 / 7.0 if enr else 1.0)
	o.atk = maxf(float(o.atk), 1.2)


## Abanico de n orbes hacia tgt (voleas del wyvern y del dragón; igual que mobs.gd _fan).
static func fan(w, from: Vector3, tgt, n: int, step: float, speed: float, c: String, dmg: float) -> void:
	var to: Vector3 = (Vector3(tgt.pos.x, tgt.pos.y + 1.1, tgt.pos.z) - from).normalized()
	for i in n:
		var a := (i - (n - 1) / 2.0) * step
		var ca := cos(a)
		var sa := sin(a)
		var v := Vector3(to.x * ca + to.z * sa, to.y, -to.x * sa + to.z * ca) * speed
		Combat.shoot_orb(w, from, v, c, dmg)


## Pasada rasante del wyvern: atrapa a un jugador con las garras, lo eleva y lo suelta (afflictions.gd;
## forcejear lo suelta antes). Uno cada vez.
static func _grab(w, o: Dictionary, q: Dictionary) -> void:
	if not w.fauna or q.has("pet") or o.has("pinning") or not q.alive:
		return
	var Aff = load("res://scripts/sim/afflictions.gd")
	var v: Array = Aff.victim_of(q)
	if Aff.pinned_by(w, v[0]) != null:
		return
	var g: Array = load("res://scripts/data/creature_profiles.gd").of(o.kind).get("fx", {}).get("grab", [])
	if g.size() >= 3:
		Aff.start(w, o, v[0], v[1], "grab", float(g[0]), int(g[1]), 0.0, float(g[2]))
