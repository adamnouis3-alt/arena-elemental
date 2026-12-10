## Townsfolk of the Salón de la Colina (landmarks.gd; not in the reference; user request): humans of the hill
## (aldeano / aldeana / herrero de la colina, dressed with the user's Oathless clothes, oath_skins.gd) who live
## in the hill town and walk its streets. They are peaceful: o.folk = true makes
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

const KINDS := ["aldeano_colina", "aldeano_colina", "herrero_colina", "aldeano_colina", "aldeano_colina"] # sin aldeana: no hay cuerpo nuevo de mujer
## Guards of the town (guardia_colina): GUARD_POSTS model x,z (two at the gate, two at the great hall), each
## snapped to the nearest walkable cell. They stand watch facing out, are NOT folk (they can be hurt) and
## fight back only when attacked: their MOB kind has no aggro range in mobs.gd's generic path, so they only
## take a target while o.angry > 0 (Combat.hurt). guard_tick() walks an idle guard back to its post through
## the generic wander fields (o.wt / o.wh / o.wmove) and turns it to face out; no mobs.gd changes.
const GUARD_KIND := "guardia_colina"
## el capitán de la guardia, en uno de los puestos de la puerta del salón (knight_kinds.gd, knight_rig.gd)
const KNIGHT_KIND := "caballero_colina"
const KNIGHT_POST := 2
const GUARD_POSTS := [Vector2(-5.0, 112.0), Vector2(9.0, 112.0), Vector2(-9.0, 16.0), Vector2(11.0, 16.0)]
const GUARD_LVL := 30
const POST_R := 1.0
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
	guard_tick(w, L, dt)
	var t: float = float(w.get_meta(META_T, 0.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	fill(w, L)
	fill_guards(w, L)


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
	if o.has("bld"): # hired builders (builders.gd) share the folk flag
		return load("res://scripts/sim/builders.gd").ai(w, o, dt)
	var L := town(w)
	var sp := spots(L)
	if sp.is_empty():
		return [0.0, 0.0, 0.0]
	var pan = load("res://scripts/sim/npc_brains.gd").folk_panic(w, o, L, dt) # a fight nearby: run (npc_brains.gd)
	if pan is Array:
		return pan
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


# ---------------------------------------------------------------------------------------------- guards

## Guard posts: [Vector2 world x,z of the post, float watch angle (facing away from the hall)]. Cached in L.posts.
static func guard_posts(L: Dictionary) -> Array:
	if L.is_empty():
		return []
	if L.has("posts"):
		return L.posts
	var cells: Array = Landmarks.walk_spots(L, SPOT_Y_MIN, 1e9, 1)
	var out: Array = []
	var hall: Vector2 = L.hall if L.has("hall") else Vector2(float(L.x), float(L.z))
	for pm in GUARD_POSTS:
		var want: Vector2 = Landmarks.to_world(L, pm.x, pm.y)
		var best := Vector2.INF
		for c in cells:
			if (c as Vector2).distance_squared_to(want) < best.distance_squared_to(want):
				best = c
		if best == Vector2.INF:
			continue
		var out_dir: Vector2 = best - hall
		if pm.y < 50.0: # hall posts face the hall door (away from the hall's centre, towards the gate)
			out_dir = Landmarks.to_world(L, 2.0, 120.0) - hall
		out.append([best, atan2(out_dir.x, out_dir.y)])
	L.posts = out
	return out


static func is_guard(o: Dictionary) -> bool:
	return o.has("hill_guard")


## Spawns the missing guards (one per post) while a player is near. Returns the new ones.
static func fill_guards(w, L: Dictionary) -> Array:
	var out: Array = []
	if not player_near(w, L):
		return out
	var posts := guard_posts(L)
	var taken := {}
	for o in w.ents:
		if not o.gone and not o.dead and is_guard(o):
			taken[int(o.hill_guard)] = true
	var Mobs = load("res://scripts/sim/mobs.gd")
	for i in posts.size():
		if taken.has(i):
			continue
		var at: Vector2 = posts[i][0]
		var o: Dictionary = Mobs.mk_mob(w, KNIGHT_KIND if i == KNIGHT_POST else GUARD_KIND, at.x, at.y, null, {"lvl": GUARD_LVL, "rar": 0})
		o.pos = Vector3(at.x, w.ground_at(at.x, at.y, Landmarks.walk_floor(L, at.x, at.y) + 0.5), at.y)
		o.hill_guard = i
		o.guard = 100 + i # landmark guardian: not counted in the wild cap (mobs.gd / orcs.gd), not a builders threat
		o.home = {"x": at.x, "z": at.y}
		o.rot_y = float(posts[i][1])
		o.face = o.rot_y
		o.wt = 5.0
		o.wmove = false
		out.append(o)
	return out


## Every sim step: an idle guard (not angry) walks back to its post and stands watch facing out.
static func guard_tick(w, L: Dictionary, dt: float) -> void:
	var posts := guard_posts(L)
	for o in w.ents:
		if o.gone or o.dead or not is_guard(o) or o.tame:
			continue
		if float(o.angry) > 0:
			continue
		var i: int = int(o.hill_guard)
		if i >= posts.size():
			continue
		var at: Vector2 = posts[i][0]
		var dx: float = at.x - o.pos.x
		var dz: float = at.y - o.pos.z
		o.wt = 5.0 # keep mobs.gd's wander from picking a random heading
		if JS.hypot(dx, dz) > POST_R:
			o.wh = atan2(dx, dz)
			o.wmove = true
		else:
			o.wmove = false
			o.rot_y = float(o.rot_y) + JS.wrap_a(float(posts[i][1]) - float(o.rot_y)) * minf(1.0, dt * 3.0)
