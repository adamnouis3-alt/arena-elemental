## Guardianes del castillo (not in the reference; user request): "Caballero espectral" (kind caballero_espectral,
## appended to MOB/KINDS) guards the Sant Ferran fortress placed by landmarks.gd. The look is the spectral knight
## of the user's Oathless prototype (mob_models.gd _caballero_espectral).
##
## tick(w, dt) — call every sim step (world.gd sim(), after Orcs.spawn_tick). Host-only (Coop.auth), nothing
## with /ai off or w.spawning == false. Every CHECK s: if a player is within NEAR m of the castle's parade
## ground, every guard post (posts(L): two at the gate, the rest round the parade) without a living guardian
## gets one (zone level + LVL_BONUS, at least MIN_LVL). Guardians are tagged o.guard = post index and o.camp
## stays null, so Mobs.spawn_tick's far despawn removes them when everyone leaves; they come back next visit.
## AI: mobs.gd's generic chase/melee path; a guardian with a target within AGGRO m stays angry, one without
## walks back to its post (o.home). No w.rnd draws here (Mobs.mk_mob draws its own as for any spawn).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")

const KIND := "caballero_espectral"
const NEAR := 120.0
const AGGRO := 24.0
const AGGRO_HOLD := 0.3
const CHECK := 3.0
const LVL_BONUS := 4
const MIN_LVL := 8
const META_T := "castle_guard_t"


## The castle record (landmarks.gd), or {}.
static func castle(w) -> Dictionary:
	for L in Landmarks.list(w):
		if String(L.get("k", "")) == Landmarks.KEY:
			return L
	return {}


## Guard posts (x, z): two flanking the gate, four round the parade, two halfway gate→parade.
static func posts(L: Dictionary) -> Array:
	if L.is_empty() or not L.has("gate") or not L.has("parade"):
		return []
	var g: Vector3 = L.gate
	var p: Vector3 = L.parade
	var d := Vector2(p.x - g.x, p.z - g.z)
	var dir := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
	var side := Vector2(-dir.y, dir.x)
	var out: Array = []
	var at := Vector2(g.x, g.z) + dir * 6.0
	out.append(at + side * 3.5)
	out.append(at - side * 3.5)
	var mid := Vector2(g.x, g.z).lerp(Vector2(p.x, p.z), 0.5)
	out.append(mid + side * 4.0)
	out.append(mid - side * 4.0)
	for i in 4:
		var a := i * PI / 2 + PI / 4
		out.append(Vector2(p.x, p.z) + Vector2(cos(a), sin(a)) * 9.0)
	return out


static func is_guard(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == KIND


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai:
		return
	var L := castle(w)
	if L.is_empty():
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


## A player within NEAR m of the parade?
static func player_near(w, L: Dictionary) -> bool:
	var p: Vector3 = L.parade
	for q in w.plist():
		if not bool(q.get("dead", false)) and JS.hypot(q.pos.x - p.x, q.pos.z - p.z) < NEAR:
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
		var at: Vector2 = ps[i]
		var lvl: int = int(w.P.adm.ml) if w.P.adm.ml else maxi(MIN_LVL, Mobs.zone_lvl(w, at.x, at.y) + LVL_BONUS)
		var o: Dictionary = Mobs.mk_mob(w, KIND, at.x, at.y, null, {"lvl": lvl})
		o.guard = i
		o.home = {"x": at.x, "z": at.y}
		out.append(o)
	return out


## Angry while someone is within AGGRO m; otherwise back to the post.
static func behave(w) -> void:
	for o in w.ents:
		if o.gone or o.dead or o.tame or not is_guard(o):
			continue
		var tf: Array = Mobs.target_for(w, o)
		if tf[0] != null and float(tf[1]) < AGGRO:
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
