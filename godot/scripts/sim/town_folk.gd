## Townsfolk of the Salón de la Colina (landmarks.gd; not in the reference; user request): dwarves (the
## enano_* civ kinds) who live in the hill town and walk its streets. They are peaceful: o.folk = true makes
## mobs.gd use ai() below instead of the goblin/civ AI (no target, no attacks), Combat.hurt ignores them and
## pets do not hunt them.
##
## tick(w, dt) — every sim step (world.gd sim()). Host-only (Coop.auth), nothing with /ai off or
## w.spawning == false. Every CHECK s, while a player is within NEAR m of the town, up to COUNT folk are
## kept (one per slot; o.folk_slot), each placed on a street spot of the town (spots(L): walkable cells of
## the baked hill floor, inside the dike) on that spot's floor (w.ground_at). o.camp stays null, so
## Mobs.spawn_tick's far despawn removes them when everyone leaves; they come back next visit.
## AI: walk to a spot, wait a few seconds, pick the next spot within NEXT_R m. Choices are deterministic
## (spot index arithmetic on the slot and a step counter): no w.rnd draws here (Mobs.mk_mob draws its own as
## for any spawn). A walker that has left the town (pushed, knocked back) heads back to its home spot.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")

const KINDS := ["enano_gue", "enano_exp", "enano_arq", "enano_cha", "enano_esc"]
const COUNT := 10
const NEAR := 75.0 # < 140 m (Mobs.spawn_tick far despawn) minus the town radius: no spawn / despawn churn
const CHECK := 3.0
const SPEED := 1.8
const NEXT_R := 30.0
const SPOT_Y_MIN := 14.0 # model units: streets inside the dike (the outer rim is lower)
const META_T := "town_folk_t"


static func town(w) -> Dictionary:
	return Landmarks.town(w)


## Street spots (world x,z) of the town: walkable cells above SPOT_Y_MIN, every 4th cell. Cached in L.spots.
static func spots(L: Dictionary) -> Array:
	if L.is_empty():
		return []
	if not L.has("spots"):
		L.spots = Landmarks.walk_spots(L, SPOT_Y_MIN, 1e9, 4)
	return L.spots


static func is_folk(o: Dictionary) -> bool:
	return bool(o.get("folk", false))


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai or not w.spawning:
		return
	var L := town(w)
	if L.is_empty():
		return
	var t: float = float(w.get_meta(META_T, 0.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	fill(w, L)


static func player_near(w, L: Dictionary) -> bool:
	for q in w.plist():
		if not bool(q.get("dead", false)) and JS.hypot(q.pos.x - float(L.x), q.pos.z - float(L.z)) < NEAR:
			return true
	return false


## Spawns the missing townsfolk while a player is near. Returns the new ones.
static func fill(w, L: Dictionary) -> Array:
	var out: Array = []
	if not player_near(w, L):
		return out
	var sp := spots(L)
	if sp.is_empty():
		return out
	var taken := {}
	for o in w.ents:
		if not o.gone and not o.dead and is_folk(o):
			taken[int(o.folk_slot)] = true
	var Mobs = load("res://scripts/sim/mobs.gd")
	for i in COUNT:
		if taken.has(i):
			continue
		var k: int = (i * 37 + 11) % sp.size()
		var at: Vector2 = sp[k]
		var kind: String = KINDS[i % KINDS.size()]
		var o: Dictionary = Mobs.mk_mob(w, kind, at.x, at.y, null, {"lvl": 30, "rar": 0})
		o.pos = Vector3(at.x, w.ground_at(at.x, at.y, Landmarks.walk_floor(L, at.x, at.y) + 0.5), at.y)
		o.folk = true
		o.folk_slot = i
		o.folk_spot = k
		o.folk_step = 0
		o.folk_wait = 1.0 + i % 3
		o.folk_stuck = 0.0
		o.home = {"x": at.x, "z": at.y}
		out.append(o)
	return out


## Movement of one townsperson: [mx, mz, speed] for mobs.gd.
static func ai(w, o: Dictionary, dt: float) -> Array:
	var L := town(w)
	var sp := spots(L)
	if sp.is_empty():
		return [0.0, 0.0, 0.0]
	var tg: Vector2 = sp[int(o.folk_spot) % sp.size()]
	if JS.hypot(o.pos.x - float(L.x), o.pos.z - float(L.z)) > float(L.r) + 4.0:
		tg = Vector2(float(o.home.x), float(o.home.z))
	var dx: float = tg.x - o.pos.x
	var dz: float = tg.y - o.pos.z
	var d := JS.hypot(dx, dz)
	if d < 1.2:
		o.folk_wait = float(o.folk_wait) - dt
		if o.folk_wait <= 0:
			_next(o, sp)
		return [0.0, 0.0, 0.0]
	# no progress (a wall between): give up on this spot after a while
	if float(o.get("mv", 0.0)) < 0.25:
		o.folk_stuck = float(o.folk_stuck) + dt
		if o.folk_stuck > 4.0:
			_next(o, sp)
	else:
		o.folk_stuck = 0.0
	o.face = atan2(dx, dz)
	return [dx / d, dz / d, SPEED]


## Next spot: the first of a deterministic sequence that lies within NEXT_R m of the current one.
static func _next(o: Dictionary, sp: Array) -> void:
	var n := sp.size()
	var cur: Vector2 = sp[int(o.folk_spot) % n]
	o.folk_step = int(o.folk_step) + 1
	o.folk_stuck = 0.0
	o.folk_wait = 2.0 + (int(o.folk_slot) * 7 + int(o.folk_step) * 3) % 5
	for k in n:
		var j: int = (int(o.folk_spot) + 1 + (int(o.folk_slot) * 13 + int(o.folk_step) * 29 + k * 7) % n) % n
		if cur.distance_to(sp[j]) < NEXT_R and j != int(o.folk_spot):
			o.folk_spot = j
			return
	o.folk_spot = (int(o.folk_spot) + 1) % n
