## Zorro de nueve colas: vive en el centro del santuario, donde apareces. Está tranquilo (te mira) hasta que lo hieren;
## entonces muerde, da zarpazos y lanza fuego espiritual con aviso en el suelo. Si dejas de hacerle daño, vuelve al
## centro y se cura. Solo lo mueve quien manda (anfitrión o partida a solas); los invitados reciben posición y `pose`.
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const KIND := "zorro_nueve_colas"
const CALM_T := 14.0 # segundos sin recibir daño antes de calmarse
const LEASH := 30.0
# pose que ve el modelo (fox_rig.gd) y duración de cada acción, igual que su clip
const BITE := 1
const SWIPE := 2
const FIRE := 3
const LEN := {BITE: 1.33, SWIPE: 1.45, FIRE: 3.29}
const BITE_HIT := 0.58
const SWIPE_HIT := 0.68
const FIRE_WARN := 0.2
const FIRE_HIT := 1.97 # las llamas salen de las colas a 1.62 s y tardan 0.35 s en caer
const FIRE_R := 3.6


## Lo pone junto a la fuente de la plaza si todavía no está (al empezar la partida). El centro es el monumento
## (scripts/world/town.gd): antes vivía en (0, 0) y ahora quedaría dentro de la fuente.
const SPOT := Vector2(7.5, -5.0)
static func ensure(w) -> void:
	if not load("res://scripts/net/coop.gd").auth(w):
		return
	for o in w.ents:
		if o.kind == KIND and not o.gone:
			return
	var o: Dictionary = load("res://scripts/sim/mobs.gd").mk_mob(w, KIND, SPOT.x, SPOT.y)
	o.rot_y = atan2(-SPOT.x, 8.0 - SPOT.y) # mira hacia donde apareces (0, 8)
	o.face = o.rot_y


## Quién le ha hecho daño hace poco; null = está tranquilo.
static func _enemy(w, o: Dictionary):
	var best = null
	var score := 0.0
	var threat: Dictionary = o.get("threat", {})
	for q in w.targets():
		var hit: Dictionary = threat.get(String(q.id), {})
		if not q.alive or hit.is_empty() or float(w.T) - float(hit.t) > CALM_T:
			continue
		if Vector2(q.pos.x - o.home.x, q.pos.z - o.home.z).length() > LEASH + 12.0:
			continue
		var s := float(hit.d) * exp(-(float(w.T) - float(hit.t)) / 8.0)
		if s > score:
			score = s
			best = q
	return best


static func _strike(w, o: Dictionary, reach: float, arc: float, dmg: float, push: float) -> void:
	var fw := Vector2(sin(o.rot_y), cos(o.rot_y))
	for q in w.targets():
		if not q.alive:
			continue
		var d := Vector2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d.length() > reach or absf(q.pos.y - o.pos.y) > 3.0 or (d.length() > 0.6 and fw.dot(d.normalized()) < arc):
			continue
		var n := d.normalized()
		load("res://scripts/sim/combat.gd").hit_target(w, q, dmg, n.x * push, n.y * push, "", o)


static func _burn(w, o: Dictionary, dmg: float) -> void:
	w.fx({"k": "boom", "x": o.sx, "z": o.sz, "r": FIRE_R, "c": "#ff2a4a"})
	for q in w.targets():
		if not q.alive:
			continue
		var d := Vector2(q.pos.x - o.sx, q.pos.z - o.sz)
		if d.length() < FIRE_R and q.pos.y - Terrain.ground(q.pos.x, q.pos.z) < 3.0:
			var n := d.normalized()
			load("res://scripts/sim/combat.gd").hit_target(w, q, dmg, n.x * 1.6, n.y * 1.6, "fuego", o)


static func tick(w, o: Dictionary, dt: float, _t: float) -> void:
	var def: Dictionary = Ref.mob(KIND)
	var gp: Vector3 = o.pos
	o.flash = maxf(0, o.flash - dt)
	o.slow = maxf(0, o.slow - dt)
	if o.dead:
		o.dead -= dt
		if o.dead <= 0:
			o.dead = 0.0
			o.max = float(def.hp)
			o.hp = o.max
			o.pos = Vector3(o.home.x, Terrain.ground(o.home.x, o.home.z), o.home.z)
			o.st = "walk"
			o.pose = 0
			o.threat = {}
		return
	o.atk -= dt
	o.ccd = float(o.get("ccd", 0.0)) - dt
	var tgt = _enemy(w, o)
	var enraged: bool = o.hp < o.max * 0.5
	if tgt != null and not o.fight:
		o.fight = true
		var lost: float = o.max - o.hp
		o.max = roundf(float(def.hp) * (1.0 + 0.6 * (w.plist().size() - 1)))
		o.hp = maxf(1.0, o.max - lost)
		o.atk = 0.8
		o.ccd = 4.0
		w.fx({"k": "roar", "n": def.n, "x": gp.x, "z": gp.z})
	elif tgt == null and o.fight:
		o.fight = false
	var move := Vector2.ZERO
	var sp := 0.0
	if o.st == "act":
		var was: float = o.st_t
		o.st_t += dt
		var now: float = o.st_t
		if tgt != null and now < (BITE_HIT if o.pose == BITE else 0.3): # sigue encarado mientras prepara
			o.face = atan2(tgt.pos.x - gp.x, tgt.pos.z - gp.z)
		if o.pose == BITE and was < BITE_HIT and now >= BITE_HIT:
			_strike(w, o, o.r + 2.6, 0.55, float(def.dmg) * 1.2, 1.0)
		elif o.pose == SWIPE and was < SWIPE_HIT and now >= SWIPE_HIT:
			_strike(w, o, o.r + 3.0, -0.1, float(def.dmg), 2.4)
		elif o.pose == FIRE:
			if was < FIRE_WARN and now >= FIRE_WARN and tgt != null:
				o.sx = snappedf(tgt.pos.x, 0.01)
				o.sz = snappedf(tgt.pos.z, 0.01)
				o.lit = true
				w.fx({"k": "tele", "x": o.sx, "z": o.sz, "r": FIRE_R, "d": FIRE_HIT - FIRE_WARN, "c": "#ff2a4a"})
			if was < FIRE_HIT and now >= FIRE_HIT and o.get("lit", false):
				o.lit = false
				_burn(w, o, float(def.dmg) * 1.35)
		if now >= LEN[o.pose]:
			o.st = "walk"
			o.pose = 0
			o.atk = float(def.cd) * (0.6 if enraged else 1.0)
	elif tgt != null:
		var to := Vector2(tgt.pos.x - gp.x, tgt.pos.z - gp.z)
		var d := to.length()
		o.face = atan2(to.x, to.y)
		var close: float = o.r + 2.0
		var act := 0
		if o.atk <= 0:
			if d <= close:
				o.n_atk = int(o.get("n_atk", 0)) + 1
				act = SWIPE if o.n_atk % 3 == 0 else BITE
			elif d < 24.0 and o.ccd <= 0:
				act = FIRE
				o.ccd = 6.0 if enraged else 9.0
		if act:
			o.st = "act"
			o.st_t = 0.0
			o.pose = act
		elif d > close - 0.4:
			move = to / maxf(d, 0.01)
			sp = float(def.spd) * (1.2 if enraged else 1.0)
	else:
		var home := Vector2(o.home.x - gp.x, o.home.z - gp.z)
		var hd := home.length()
		if hd > 0.5:
			move = home / hd
			sp = float(def.spd) if hd > 8.0 else minf(1.6, hd + 0.4)
			o.face = atan2(home.x, home.y)
		else: # en su sitio: sigue con la mirada a quien se acerque
			var near := 16.0
			o.face = 0.0
			for q in w.plist():
				var d := Vector2(q.pos.x - gp.x, q.pos.z - gp.z)
				if d.length() < near and d.length() > 1.0:
					near = d.length()
					o.face = atan2(d.x, d.y)
		if float(w.T) - float(o.get("lhit", -1e9)) > 8.0:
			o.hp = minf(o.max, o.hp + o.max * 0.08 * dt)
	if o.slow > 0:
		sp *= 0.6
	var k := minf(1.0, dt * 6.0)
	o.vx = lerpf(o.vx, move.x * sp, k)
	o.vz = lerpf(o.vz, move.y * sp, k)
	gp.x += (o.vx + o.kx) * dt
	gp.z += (o.vz + o.kz) * dt
	var kd := exp(-4 * dt)
	o.kx *= kd
	o.kz *= kd
	var off := Vector2(gp.x - o.home.x, gp.z - o.home.z)
	if off.length() > LEASH:
		off = off.normalized() * LEASH
		gp.x = o.home.x + off.x
		gp.z = o.home.z + off.y
	var p2: Vector2 = w.cols.push_out_xz(gp.x, gp.z, 1.2)
	gp.x = p2.x
	gp.z = p2.y
	gp.y = Terrain.ground(gp.x, gp.z)
	o.pos = gp
	o.mv = Vector2(o.vx, o.vz).length()
	o.rot_y += wrapf(o.face - o.rot_y, -PI, PI) * minf(1.0, dt * (4.0 if o.mv > 0.2 or o.fight else 1.6))
