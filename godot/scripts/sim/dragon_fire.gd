## Aliento de fuego del Dragón Negro (petición del usuario, no está en la referencia).
## El estado del chorro vive en el propio dragón: o.br = {"m": boca, "a": punto de mira, "on": true} mientras
## escupe fuego (flyers.gd decide cuándo: pasadas en vuelo y aliento en tierra con barrido). Cada TICK hace
## daño a jugadores, mascotas y criaturas dentro del cono boca→mira; cada PATCH_EVERY deja una mancha de fuego
## en el suelo (w.fire_patches) que quema unos segundos (idea de Oathless scripts/combat/fire_patch.gd).
## El aviso previo (cabeza en alto, garganta encendida: pose 1) y el cono rojo en el suelo ("dfire_tele")
## dan tiempo a apartarse. Solo el anfitrión simula; los dibujos están en scripts/game/wild_fx.gd.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Combat := preload("res://scripts/sim/combat.gd")

## Boca respecto al pie del dragón, por unidad de escala (modelo de 4.8 m de alto, cabeza a ~3.3 m y 2.5 m
## por delante del pie).
const MOUTH_Y := 3.3
const MOUTH_Z := 2.5
const CONE_HALF := 0.3 # rad, medio ancho del cono
const RANGE := 26.0 # alcance máximo del chorro desde la boca
const TICK := 0.4 # s entre golpes de fuego
const DMG := 10.0 # por golpe a jugadores y mascotas (25/s)
const DMG_MOB := 14.0 # por golpe a criaturas salvajes
const PATCH_EVERY := 0.22 # s entre manchas nuevas mientras escupe
const PATCH_R := 2.6
const PATCH_T := 5.0 # s que arde una mancha
const PATCH_TICK := 0.5
const PATCH_DMG := 5.0 # por golpe de mancha (10/s)
const PATCH_MAX := 48


static func fwd(o: Dictionary) -> Vector3:
	return Vector3(sin(float(o.rot_y)), 0, cos(float(o.rot_y)))


## Boca del dragón en el mundo (aproximación de la simulación; el dibujo usa el hueso Head).
static func mouth(o: Dictionary) -> Vector3:
	var sc: float = float(o.get("vscale", 1.0))
	return o.pos + Vector3(0, MOUTH_Y * sc, 0) + fwd(o) * (MOUTH_Z * sc)


## Punto del suelo a `dist` metros (en horizontal) en la dirección `a` desde el dragón.
static func ground_aim(o: Dictionary, a: float, dist: float) -> Vector3:
	var x: float = o.pos.x + sin(a) * dist
	var z: float = o.pos.z + cos(a) * dist
	return Vector3(x, maxf(Terrain.ground(x, z), 0.0) + 0.3, z)


## ¿Está p dentro del cono m→a (alcance RANGE, medio ancho CONE_HALF, más `pad` metros de holgura)?
static func in_cone(m: Vector3, a: Vector3, p: Vector3, pad: float = 0.8) -> bool:
	var axis := a - m
	var L := axis.length()
	if L < 0.01:
		return false
	axis /= L
	var v := p - m
	var along := v.dot(axis)
	if along < 0 or along > minf(RANGE, L + 3.0):
		return false
	var perp := (v - axis * along).length()
	return perp <= along * tan(CONE_HALF) + pad


## Un fotograma de aliento: guarda o.br, hace daño por golpes y siembra manchas de fuego en la mira.
static func breathe(w, o: Dictionary, aim: Vector3, dt: float) -> void:
	var m := mouth(o)
	o.br = {"m": m, "a": aim, "on": true}
	o.br_tick = float(o.get("br_tick", 0.0)) - dt
	if o.br_tick <= 0:
		o.br_tick = TICK
		_cone_hits(w, o, m, aim)
	o.br_patch = float(o.get("br_patch", 0.0)) - dt
	if o.br_patch <= 0:
		o.br_patch = PATCH_EVERY
		var jx: float = (w.r() - 0.5) * 2.0
		var jz: float = (w.r() - 0.5) * 2.0
		add_patch(w, aim.x + jx, aim.z + jz, String(o.id))


static func stop(o: Dictionary) -> void:
	o.br = null
	o.br_tick = 0.0
	o.br_patch = 0.0


static func _cone_hits(w, o: Dictionary, m: Vector3, a: Vector3) -> void:
	var dir := (a - m).normalized()
	for q in w.targets():
		if not q.alive:
			continue
		if in_cone(m, a, q.pos + Vector3(0, 1.0, 0)):
			Combat.hit_target(w, q, DMG, dir.x * 0.6, dir.z * 0.6, "fuego", o)
	var WL = load("res://scripts/sim/wildlife.gd")
	for e in w.ents.duplicate():
		if e == o or e.gone or e.dead or e.boss or e.tame or e.get("folk", false) or String(e.get("cap", "")) != "":
			continue
		if in_cone(m, a, e.pos + Vector3(0, float(e.cy), 0), float(e.r) * 0.6 + 0.5):
			WL.nat_hurt(w, e, DMG_MOB, dir.x * 1.5, dir.z * 1.5, o)


static func add_patch(w, x: float, z: float, by: String = "") -> void:
	var g := Terrain.ground(x, z)
	if g < -0.2: # sobre el agua no arde
		return
	w.fire_patches.append({"x": x, "z": z, "y": w.ground_at(x, z, g + 2.0), "r": PATCH_R, "t": PATCH_T, "tick": PATCH_TICK * 0.5, "by": by})
	while w.fire_patches.size() > PATCH_MAX:
		w.fire_patches.pop_front()


## Manchas de fuego: queman a quien las pisa y se apagan a los PATCH_T segundos.
static func tick_patches(w, dt: float) -> void:
	if w.fire_patches.is_empty():
		return
	var hits := {}
	for p in w.fire_patches.duplicate():
		p.t -= dt
		if p.t <= 0:
			w.fire_patches.erase(p)
			continue
		p.tick -= dt
		if p.tick > 0:
			continue
		p.tick = PATCH_TICK
		for q in w.targets():
			if not q.alive or hits.has(q.id):
				continue
			if JS.hypot(q.pos.x - p.x, q.pos.z - p.z) < p.r and absf(q.pos.y - p.y) < 2.5:
				hits[q.id] = true
				Combat.hit_target(w, q, PATCH_DMG, 0, 0, "fuego", String(p.get("by", "npc")))
		var WL = load("res://scripts/sim/wildlife.gd")
		for e in w.ents.duplicate():
			if e.gone or e.dead or e.boss or e.tame or e.get("folk", false) or hits.has(e.id):
				continue
			if JS.hypot(e.pos.x - p.x, e.pos.z - p.z) < p.r + float(e.r) * 0.5 and absf(e.pos.y - p.y) < 2.5:
				hits[e.id] = true
				WL.nat_hurt(w, e, PATCH_DMG, 0, 0, String(p.get("by", "npc")))


## Aviso del aliento en tierra: abanico rojo en el suelo durante `d` segundos (wild_fx.gd lo dibuja).
static func tele_cone(w, o: Dictionary, a: float, sweep: float, r: float, d: float) -> void:
	w.fx({"k": "dfire_tele", "x": o.pos.x, "z": o.pos.z, "a": a, "s": sweep + CONE_HALF, "r": r, "d": d, "id": o.id})
