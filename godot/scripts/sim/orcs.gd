## Orc warbands (not in the reference; user request). Kinds "orco" and "orco_jefe" live in MOB/KINDS
## (data/reference_tables.json, appended after the reference's 17 kinds) and are driven by mobs.gd's
## generic chase/melee path (update_mobs' non-goblin branch).
##
## spawn_tick(w, dt) — call every sim step (world.gd sim(), after Mobs.spawn_tick). Host-only (Coop.auth),
## nothing with /ai off; `w.spawning == false` (tests) stops only part 2. It does two things:
##  1. aggro: mobs.gd only chases a non-angry creature within its per-kind RNG table, which has no orcs,
##     so every wild orc with a target within AGGRO m keeps `angry` at a small value (AGGRO_HOLD s); this
##     makes the generic path chase/attack it. No random draws. Harmless once mobs.gd's RNG gets orcs.
##  2. warbands: every SPAWN_EVERY_DAY s (SPAWN_EVERY_NIGHT at night) one attempt, and only then w.rnd is
##     used: chance CHANCE_DAY / CHANCE_NIGHT, then up to TRIES positions 50-85 m from a random player,
##     in tundra or forest (pradera beyond 100 m with >= FOREST_TREES standing trees within FOREST_R m),
##     away from the plaza (PLAZA+40), fires (25 m) and goblin camps (camp R + 25 m), on dry, gentle
##     ground. Band: 2-4 orcos + an orco jefe (JEFE_DAY / JEFE_NIGHT), same zone level, all tagged
##     o.band. Respects Mobs.spawn_tick's global cap ((14 night / 9 day) + 4 per extra player over
##     non-tame, non-boss, non-camp creatures; the band is trimmed to fit) and MAX_ORCS alive.
##  Far orcs (> 140 m from every player) are despawned by Mobs.spawn_tick like any wild creature.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Coop := preload("res://scripts/net/coop.gd")

const KINDS := ["orco", "orco_jefe"]
const AGGRO := 20.0
const AGGRO_HOLD := 0.3
const SPAWN_FIRST := 20.0
const SPAWN_EVERY_DAY := 25.0
const SPAWN_EVERY_NIGHT := 12.0
const CHANCE_DAY := 0.3
const CHANCE_NIGHT := 0.6
const JEFE_DAY := 0.12
const JEFE_NIGHT := 0.3
const MAX_ORCS := 10
const TRIES := 10
const FOREST_R := 14.0
const FOREST_TREES := 4
const META_T := "orc_spawn_t"
const META_BAND := "orc_band"


static func is_orc(o: Dictionary) -> bool:
	return KINDS.has(o.get("kind", ""))


## Mobs.spawn_tick's cap: (14 at night, 9 by day) + 4 per extra player.
static func cap(w) -> int:
	return (14 if w.is_night() else 9) + (w.plist().size() - 1) * 4


## Creatures that count toward the cap (same filter as Mobs.spawn_tick).
static func capped_count(w) -> int:
	var n := 0
	for o in w.ents:
		if not o.gone and not Ref.mob(o.kind).is_empty() and not o.tame and not o.boss and o.camp == null and not o.get("folk", false) and not o.has("guard"):
			n += 1
	return n


static func orc_count(w) -> int:
	var n := 0
	for o in w.ents:
		if not o.gone and is_orc(o):
			n += 1
	return n


## Forest: pradera beyond the 100 m meadow ring with enough standing trees around.
static func is_forest(w, x: float, z: float) -> bool:
	if Terrain.biome(x, z) != "pradera" or JS.hypot(x, z) < 100:
		return false
	var n := 0
	for t in w.trees:
		if t.get("removed", false):
			continue
		if absf(float(t.x) - x) < FOREST_R and absf(float(t.z) - z) < FOREST_R and JS.hypot(float(t.x) - x, float(t.z) - z) < FOREST_R:
			n += 1
			if n >= FOREST_TREES:
				return true
	return false


## Where a warband may appear (biome + distance rules, no random draws).
static func spot_ok(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.HALF - 20 or absf(z) > Terrain.HALF - 20 or JS.hypot(x, z) < Terrain.PLAZA + 40:
		return false
	if w.near_fire(x, z, 25) or load("res://scripts/sim/civs.gd").in_safe(w, x, z, 30):
		return false
	for c in w.camps:
		if JS.hypot(float(c.x) - x, float(c.z) - z) < float(c.get("R", 20.0)) + 25:
			return false
	if Terrain.ground(x, z) < 0.5 or Terrain.slope_at(x, z) > 0.7:
		return false
	return Terrain.biome(x, z) == "tundra" or is_forest(w, x, z)


static func spawn_tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai:
		return
	aggro(w)
	if not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, SPAWN_FIRST)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	var night: bool = w.is_night()
	w.set_meta(META_T, SPAWN_EVERY_NIGHT if night else SPAWN_EVERY_DAY)
	try_band(w, night)


## Keeps wild orcs angry while a target is within AGGRO m so mobs.gd's generic path chases them.
static func aggro(w) -> void:
	for o in w.ents:
		if o.gone or o.tame or not is_orc(o):
			continue
		var tf: Array = Mobs.target_for(w, o)
		# once npc_ai.gd perception runs (o.aws) only an orc that noticed you (alert) gives chase
		if tf[0] != null and float(tf[1]) < AGGRO and (not o.has("aws") or int(o.aws) >= 2):
			o.angry = maxf(float(o.angry), AGGRO_HOLD)


## One spawn attempt. Returns the spawned orcs (empty if nothing spawned). No random draw when the cap
## or MAX_ORCS leaves no room for a band of two.
static func try_band(w, night: bool) -> Array:
	var room: int = mini(cap(w) - capped_count(w), MAX_ORCS - orc_count(w))
	if room < 2:
		return []
	if w.r() >= (CHANCE_NIGHT if night else CHANCE_DAY):
		return []
	var ps: Array = w.plist()
	var q = ps[int(w.r() * ps.size())]
	for tries in TRIES:
		var a: float = w.r() * 6.283
		var d: float = 50 + w.r() * 35
		var x: float = q.pos.x + sin(a) * d
		var z: float = q.pos.z + cos(a) * d
		if not spot_ok(w, x, z):
			continue
		return spawn_band(w, x, z, room, night)
	return []


## Spawns a warband of 2-4 orcos (+ maybe an orco jefe) around (x, z), at most `room` creatures.
static func spawn_band(w, x: float, z: float, room: int, night: bool) -> Array:
	var n: int = 2 + int(w.r() * 3)
	var jefe: bool = w.r() < (JEFE_NIGHT if night else JEFE_DAY)
	var kinds: Array = []
	if jefe:
		kinds.append("orco_jefe")
	for i in n:
		kinds.append("orco")
	kinds.resize(mini(kinds.size(), room))
	var L: int = int(w.P.adm.ml) if w.P.adm.ml else Mobs.zone_lvl(w, x, z)
	var band: int = int(w.get_meta(META_BAND, 0)) + 1
	w.set_meta(META_BAND, band)
	var out: Array = []
	for i in kinds.size():
		var a := i * 2.4
		var r := 0.0 if i == 0 else 2.2
		var o: Dictionary = Mobs.mk_mob(w, kinds[i], x + sin(a) * r, z + cos(a) * r, null, {"lvl": L})
		o.band = band
		out.append(o)
	return out
