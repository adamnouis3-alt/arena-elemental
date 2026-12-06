## Guardianes de la Torre Oscura (not in the reference; user request): "Caballero espectral" (kind
## caballero_espectral, appended to MOB/KINDS) guards the tower placed by landmarks.gd. The look is the
## spectral knight of the user's Oathless prototype (mob_models.gd _caballero_espectral).
##
## tick(w, dt) — call every sim step (world.gd sim(), after Orcs.spawn_tick). Host-only (Coop.auth), nothing
## with /ai off or w.spawning == false. Every CHECK s: if a player is within NEAR m of the keep, every guard
## post (posts(L): two on the apron at the foot of the outer stair, two in the courtyard inside the gate, two at
## the foot of the keep's stair and two in the courtyard wings; the keep itself is solid, landmarks.gd) without a living guardian gets one (zone level + LVL_BONUS, at least
## MIN_LVL), standing on the post's floor (w.ground_at from the post height: mobs.gd keeps them on the
## collision surfaces). Guardians are tagged o.guard = post index and o.camp stays null, so Mobs.spawn_tick's
## far despawn removes them when everyone leaves; they come back next visit.
## AI: mobs.gd's generic chase/melee path; a guardian with a target within AGGRO m stays angry, one without
## walks back to its post (o.home). No w.rnd draws here (Mobs.mk_mob draws its own as for any spawn).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")

const KIND := "caballero_espectral"
const NEAR := 95.0 # < 140 m (Mobs.spawn_tick far despawn) minus the farthest post (~42 m from the keep)
const AGGRO := 24.0
const AGGRO_HOLD := 0.3
const CHECK := 3.0
const LVL_BONUS := 4
const MIN_LVL := 8
const META_T := "tower_guard_t"
## courtyard posts, model x,z of the tower glTF (open courtyard floor, model y COURT_Y): inside the gate, at the
## foot of the keep's stair, in the wings
const COURT_POSTS := [Vector2(14, 96), Vector2(-14, 96), Vector2(24, 80), Vector2(-24, 80), Vector2(50, 92), Vector2(-50, 92)]


## The tower record (landmarks.gd), or {}.
static func tower(w) -> Dictionary:
	return Landmarks.tower(w)


## Guard posts Vector3(x, floor y, z): two on the apron at the foot of the outer stair, six in the courtyard.
static func posts(L: Dictionary) -> Array:
	if L.is_empty() or not L.has("keep"):
		return []
	var out: Array = []
	for sd in [-1.0, 1.0]: # on the apron, either side of the way up (the tower stands on a crag)
		var p: Vector2 = Landmarks.to_world(L, sd * 8.0, 154.0)
		var fy: float = Landmarks.apron_h(L, p.x, p.y) if L.has("apron") else -1e9
		out.append(Vector3(p.x, fy if fy > -1e8 else Terrain.ground(p.x, p.y), p.y))
	for q in COURT_POSTS:
		var p: Vector2 = Landmarks.to_world(L, q.x, q.y)
		var fy: float = Landmarks.walk_floor(L, p.x, p.y)
		out.append(Vector3(p.x, fy if fy > -1e8 else Landmarks.world_y(L, Landmarks.COURT_Y), p.y))
	return out


## Centre of the keep (world x, z).
static func keep_xz(L: Dictionary) -> Vector2:
	return Vector2(float(L.keep.x), float(L.keep.z))


## Where the tower keeps prisoners (capture.gd home_for): the courtyard between the gate posts.
static func prison(L: Dictionary) -> Vector3:
	var p: Vector2 = Landmarks.to_world(L, 0.0, 96.0)
	var fy: float = Landmarks.walk_floor(L, p.x, p.y)
	return Vector3(p.x, fy if fy > -1e8 else Landmarks.world_y(L, Landmarks.COURT_Y), p.y)


static func is_guard(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == KIND


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai:
		return
	var L := tower(w)
	if L.is_empty() or not L.has("keep"):
		return
	behave(w)
	if not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, 0.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	fill_posts(w, L)


## A player within NEAR m of the keep?
static func player_near(w, L: Dictionary) -> bool:
	var p := keep_xz(L)
	for q in w.plist():
		if not bool(q.get("dead", false)) and JS.hypot(q.pos.x - p.x, q.pos.z - p.y) < NEAR:
			return true
	return false


## Spawns a guardian on every empty post while a player is near. Returns the new ones.
static func fill_posts(w, L: Dictionary) -> Array:
	var out: Array = []
	if not player_near(w, L):
		return out
	var taken := {}
	for o in w.ents:
		if not o.gone and not o.dead and is_guard(o) and o.has("guard"):
			taken[int(o.guard)] = true
	var ps := posts(L)
	for i in ps.size():
		if taken.has(i):
			continue
		var at: Vector3 = ps[i]
		var lvl: int = int(w.P.adm.ml) if w.P.adm.ml else maxi(MIN_LVL, Mobs.zone_lvl(w, at.x, at.z) + LVL_BONUS)
		var o: Dictionary = Mobs.mk_mob(w, KIND, at.x, at.z, null, {"lvl": lvl})
		o.pos = Vector3(at.x, w.ground_at(at.x, at.z, at.y + 0.5), at.z) # on the post's floor, not the terrain below
		o.guard = i
		o.home = {"x": at.x, "z": at.z}
		out.append(o)
	return out


## Angry while someone is within AGGRO m; otherwise back to the post.
static func behave(w) -> void:
	for o in w.ents:
		if o.gone or o.dead or o.tame or not is_guard(o):
			continue
		var tf: Array = Mobs.target_for(w, o)
		# once npc_ai.gd perception runs (o.aws) only a guardian that noticed you (alert) gives chase
		if tf[0] != null and float(tf[1]) < AGGRO and (not o.has("aws") or int(o.aws) >= 2):
			o.angry = maxf(float(o.angry), AGGRO_HOLD)
		elif o.has("home"):
			var hx: float = float(o.home.x) - o.pos.x
			var hz: float = float(o.home.z) - o.pos.z
			var d := JS.hypot(hx, hz)
			o.wt = 1.0 # keeps mobs.gd's idle wander from picking a random heading
			if d > 2.0:
				o.wh = atan2(hx, hz) # idle walk (mobs.gd) heads home
				o.wmove = true
			else:
				o.wmove = false
