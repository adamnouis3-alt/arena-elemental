## Goblin AI: visibility, detection and behaviour by role (visOf + gobAI, mundo.html ~1176-1205).
## Roles (MOB[k].gob): gue guerrero, exp explorador/asesino, arq arquero, cha chamán, esc escudero,
## rey rey goblin. Returns [mx, mz, speed, target] like the reference; mobs.gd update_mobs moves the
## goblin with it (and pins perched archers to their tower).
## Per-goblin runtime keys (absent from mk_mob, read with .get): sw, aim, hc, sk, lk, home, perch, king,
## summ, st_t (stT), sx, sz. Archer arrows / shaman orbs go through camps.gd gob_shoot.
## Civilisations (WIP site/mundo_razas_wip.html gobAI ~1322-1344): the same AI drives the 24 race kinds
## (MOB[k].gob = role, MOB[k].civ = race): CV=CIV[def.civ||'gob']; dark elves see as well at night, elves
## see 25 % farther, shamans only heal their own race, the leader's slam/telegraph use CV.mc and its guard
## is CV.k[gue|exp]. Factions: as in the WIP, every race only targets players and pets (targetFor), races
## do not fight each other.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Reach := preload("res://scripts/sim/reach.gd") # vertical reach / 3D sight vs flyers


## const visOf=(q,night)=>... — how visible target q is (night, running/sneaking, flying, hidden in a
## forest/among obstacles: `blocked(q.pos.x,q.pos.z,2.4)` unless the local player flies).
static func vis_of(w, q: Dictionary, night: bool) -> float:
	var P = w.P
	var v := 0.6 if night else 1.0
	var local: bool = q.get("local", false)
	if local:
		v *= (1.25 if P.hs > 7.5 else (0.7 if P.hs < 2.5 else 1.0)) * (1.0 - P.skv("sig") * 0.08) # Sigilo
		if P.fly:
			v *= 1.2
	if w.cols.blocked(q.pos.x, q.pos.z, 2.4) and not (local and P.fly):
		v *= 0.45
	elif load("res://scripts/sim/bush_cover.gd").inside(w, q.pos): # matas del valle (bush_cover.gd)
		v *= 0.5
	return v


## Detection radius before visibility: arq 32 perched / 24, exp 26, rey 18, others 20.
static func base_sight(role: String, perched: bool) -> float:
	if role == "arq":
		return 32.0 if perched else 24.0
	if role == "exp":
		return 26.0
	if role == "rey":
		return 18.0
	return 20.0


## function gobAI(o,dt,t,night) — returns [mx, mz, sp, tgt]
static func gob_ai(w, o: Dictionary, dt: float, t: float, night: bool) -> Array:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var Combat = load("res://scripts/sim/combat.gd")
	var Camps = load("res://scripts/sim/camps.gd")
	var def: Dictionary = Ref.mob(o.kind)
	var gp: Vector3 = o.pos
	var role: String = def.gob
	var civ: String = String(def.get("civ", ""))
	var CV: Dictionary = Ref.civ(civ)
	var c = w.camps[o.camp] if o.get("camp") != null else null
	var spd: float = def.spd
	o.sw = maxf(0, float(o.get("sw", 0.0)) - dt * 2.2)
	o.aim = false
	o.hc = float(o.get("hc", 0.0)) - dt
	o.sk = float(o.get("sk", 0.0)) - dt
	var perch = o.get("perch")
	var tf: Array = Mobs.target_for(w, o)
	var q = tf[0]
	var d: float = tf[1]
	var vis := vis_of(w, q, night and civ != "delfo") if q != null else 0.0
	# sight in 3D with a "looking up" penalty (reach.gd): a high, far flyer is lost
	var dv: float = Reach.sight_dist(gp + Vector3(0, 1.4, 0), q.pos + Vector3(0, 1.2, 0)) if q != null else d
	var sees: bool = q != null and dv < base_sight(role, perch != null) * (1.25 if civ == "elfo" else 1.0) * vis
	if o.has("aws"): # npc_ai.gd perception ran (mobs.gd): it sees you only once alert (vision cone, LOS, noise)
		sees = q != null and int(o.aws) >= 2 and dv < 70
	var tgt = null
	if sees:
		o.lk = {"x": q.pos.x, "z": q.pos.z}
	# A live animal hunt (o.prey) stays the target until a real blow. Seeing the player only
	# raises angry to 0.6 (npc_ai.gd _keep_alert); combat.gd hurt sets it to 15.
	var hunting: bool = o.get("prey") != null and float(o.angry) <= 1.0
	if hunting and sees and dv < load("res://scripts/sim/npc_ai.gd").HUNT_DROP_R:
		hunting = false # you walked right up to them: the hunt can wait
		o.prey = null
	if c != null and sees:
		c.spot = maxf(float(c.get("spot", 0.0)), 1.4 if role == "exp" else 1.0)
	if hunting:
		pass
	elif c != null:
		var lim := 110.0 if role == "exp" else (70.0 if role == "rey" else 65.0)
		var in_r: bool = q != null and JS.hypot(q.pos.x - c.x, q.pos.z - c.z) < lim
		if role == "rey" and not c.king_out and o.angry <= 0:
			tgt = null
		elif q != null and in_r and (c.alarm > 15 or o.angry > 0 or (sees and role == "arq")):
			tgt = q
	elif q != null and (sees or (o.angry > 0 and dv < 70)):
		tgt = q
	# chamán: heal hurt goblins within 11 m every 7 s
	if role == "cha" and o.hc <= 0:
		o.hc = 7.0
		var healed := false
		for e in w.ents:
			if e == o or e.gone or e.dead or not Ref.mob(e.kind).has("gob") or Ref.civ_of(e.kind) != civ or e.hp >= e.max:
				continue
			if JS.hypot(e.pos.x - gp.x, e.pos.z - gp.z) < 11:
				e.hp = minf(e.max, e.hp + e.max * 0.25)
				w.fx({"k": "burst", "p": Combat.g_center(e), "c": "#7aff7a"})
				healed = true
		if healed:
			o.sw = 1.0
			w.fx({"k": "burst", "p": Combat.g_center(o), "c": "#7aff7a"})
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	if tgt == null:
		var lk = o.get("lk")
		if c != null and role == "exp" and c.alarm > 0 and lk != null:
			var ldx: float = lk.x - gp.x
			var ldz: float = lk.z - gp.z
			var ll := JS.hypot(ldx, ldz)
			if ll > 2:
				mx = ldx / ll
				mz = ldz / ll
				sp = spd
				o.face = atan2(ldx, ldz)
			else:
				o.lk = null
			return [mx, mz, sp, null]
		var H0 = o.get("home")
		var king: bool = o.get("king", false)
		if H0 != null:
			var hdx: float = H0.x - gp.x
			var hdz: float = H0.z - gp.z
			var hl := JS.hypot(hdx, hdz)
			if hl > (1.2 if king else 5.0):
				return [hdx / hl, hdz / hl, spd * 0.6, null]
			if king or perch != null:
				if c != null:
					o.face = atan2(c.x - gp.x, c.z - gp.z) if king else atan2(gp.x - c.x, gp.z - c.z)
				return [0.0, 0.0, 0.0, null]
		o.wt -= dt
		if o.wt <= 0:
			o.wt = 2 + w.r() * 4
			o.wh = w.r() * 6.283
			o.wmove = w.r() < 0.5
		if o.wmove:
			mx = sin(o.wh)
			mz = cos(o.wh)
			sp = 1.6
		if H0 != null and JS.hypot(H0.x - gp.x, H0.z - gp.z) > 4.5:
			var hdx2: float = H0.x - gp.x
			var hdz2: float = H0.z - gp.z
			var hl2 := JS.hypot(hdx2, hdz2)
			mx = hdx2 / hl2
			mz = hdz2 / hl2
		return [mx, mz, sp, null]
	var dx: float = tgt.pos.x - gp.x
	var dz: float = tgt.pos.z - gp.z
	var l := JS.hypot(dx, dz)
	if l == 0:
		l = 1
	o.face = atan2(dx, dz)
	var dy: float = absf(tgt.pos.y - gp.y)
	var d3: float = gp.distance_to(tgt.pos) # ranged: 3D range (a flyer overhead is in range, one far up is not)
	if role == "arq":
		o.aim = true
		if perch == null:
			var want := 1.0 if d > 20 else (-1.0 if d < 9 else 0.0)
			var sw2 := 0.5 * sin(t * 0.6 + o.wob)
			mx = dx / l * want - dz / l * sw2
			mz = dz / l * want + dx / l * sw2
			sp = spd * (1.0 if want else 0.5)
		if o.atk <= 0 and d3 < (36 if perch != null else 28):
			o.atk = float(def.cd)
			o.sw = 1.0
			Camps.gob_shoot(w, o, tgt, "arw")
	elif role == "cha":
		var want2 := 1.0 if d > 15 else (-1.0 if d < 8 else 0.0)
		mx = dx / l * want2
		mz = dz / l * want2
		sp = spd * (1.0 if want2 else 0.0)
		if o.atk <= 0 and d3 < 26:
			o.atk = float(def.cd)
			o.sw = 1.0
			Camps.gob_shoot(w, o, tgt, "orb")
	elif role == "rey":
		if o.st == "slam":
			o.st_t -= dt
			o.pose = 1
			if o.st_t <= 0:
				o.st = "walk"
				o.atk = 1.4
				var R := 6.0
				for q2 in w.targets():
					if not q2.alive:
						continue
					var qd := JS.hypot(q2.pos.x - o.sx, q2.pos.z - o.sz)
					if qd < R and q2.pos.y - Terrain.ground(q2.pos.x, q2.pos.z) < 3:
						var qn := qd if qd else 1.0
						Combat.hit_target(w, q2, o.dm * 1.5, (q2.pos.x - o.sx) / qn * 2.4, (q2.pos.z - o.sz) / qn * 2.4, "", o)
				w.fx({"k": "boom", "x": o.sx, "z": o.sz, "r": R, "c": String(CV.mc)})
			return [0.0, 0.0, 0.0, tgt]
		if not o.get("summ", false) and o.hp < o.max * 0.5:
			o.summ = true
			Camps.bmsg(w, gp.x, gp.z, "¡%s llama a su guardia!" % Combat.mob_name(o))
			for i in 3:
				var a: float = w.r() * 6.28
				var g: Dictionary = Mobs.mk_mob(w, String(CV.k["gue" if i else "exp"]), gp.x + sin(a) * 4, gp.z + cos(a) * 4, null, {"lvl": int(o.lvl) - 6})
				g.camp = o.camp
				g.home = {"x": g.pos.x, "z": g.pos.z}
				g.angry = 40.0
		if o.sk <= 0 and d < 8 and o.atk <= 0:
			o.sk = 6.0
			o.st = "slam"
			o.st_t = 1.0
			o.sx = Camps.r2(gp.x + dx / l * 2)
			o.sz = Camps.r2(gp.z + dz / l * 2)
			o.sw = 1.0
			w.fx({"k": "tele", "x": o.sx, "z": o.sz, "r": 6, "d": 1, "c": String(CV.mc)})
			return [0.0, 0.0, 0.0, tgt]
		if d > o.r + 1.2:
			sp = spd
			mx = dx / l
			mz = dz / l
		_melee(w, o, def, tgt, d, dx, dz, l, dy)
	else:
		if role == "exp" and o.sk <= 0 and d > 4 and d < 9 and o.atk <= 0:
			o.sk = 5.0
			o.kx += dx / l * 16
			o.kz += dz / l * 16
			o.sw = 0.9
		if d > o.r + 1.1:
			sp = spd * (0.95 if role == "esc" else 1.0)
			mx = dx / l
			mz = dz / l
		_melee(w, o, def, tgt, d, dx, dz, l, dy)
	return [mx, mz, sp, tgt]


## const melee=()=>{...} inside gobAI
static func _melee(w, o: Dictionary, def: Dictionary, tgt: Dictionary, d: float, dx: float, dz: float, l: float, dy: float) -> void:
	if load("res://scripts/sim/duel_ai.gd").owns(o): # swordsmen duel (duel_ai.gd, via npc_ai.gd steer)
		return
	if d < o.r + 1.35 and o.atk <= 0 and dy < 2.2:
		o.atk = float(def.cd) * (1.4 if o.slow > 0 else 1.0)
		o.sw = 1.0
		var res: String = load("res://scripts/sim/capture.gd").mob_strike(w, o, tgt, o.dm * (0.75 if o.poi else 1.0), dx / l, dz / l) # may knock out
		o.kx -= dx / l * 1.5
		o.kz -= dz / l * 1.5
		# parried / perfectly parried by the local player: staggered (duel.gd)
		load("res://scripts/sim/duel.gd").after_mob_hit(w, o, res, dx / l, dz / l)
