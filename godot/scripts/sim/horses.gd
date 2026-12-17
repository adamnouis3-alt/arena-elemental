## Wild horses (kind caballo, oath_kinds.gd; not in the reference; user request): herds of HERD_MIN..HERD_MAX
## graze on the grassland (Terrain.biome "pradera"), flee from whoever runs at them or hurts them, and can be
## tamed (3 bayas, no need to wear them down: pets.gd) and ridden with H: the fastest mount (MOUNT.caballo).
##
## tick(w, dt) — every sim step (world.gd sim()). Host-only (Coop.auth), nothing with /ai off or
## w.spawning == false. Every CHECK s, if fewer than MIN_NEAR wild horses are within NEAR m of the local
## player, one try (chance TRY_P) at a herd SPAWN_D0..SPAWN_D1 m away on open grassland. The tries are a
## hash of the tick counter and the player's cell, not w.rnd draws (Mobs.mk_mob draws its own as for any
## spawn). Herd members share o.herd; o.camp stays null, so Mobs.spawn_tick's far despawn takes them away.
## Behaviour (mobs.gd generic path + spooked() hook, like the deer): a horse that is hurt (o.angry) or that
## someone closes on faster than SPOOK_SPD m/s within SPOOK_R m bolts for SPOOK_T s at MOB.spd; otherwise
## it wanders / grazes. A walking player (5.4 m/s, closing ~5) can come up to it and tame it.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")

const KIND := "caballo"
const HERD_MIN := 3
const HERD_MAX := 6
const CHECK := 5.0
const TRY_P := 0.45
const NEAR := 140.0
const MIN_NEAR := 3
const SPAWN_D0 := 55.0
const SPAWN_D1 := 95.0
const SPOOK_R := 14.0
const SPOOK_SPD := 6.5
const SPOOK_T := 4.0
const META_T := "horses_t"
const META_N := "horses_n"


## Deterministic 0..1 from integers (no w.rnd draws).
static func h01(a: int, b: int, c: int) -> float:
	var x: int = hash([a, b, c])
	return float(absi(x) % 100003) / 100003.0


static func is_horse(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == KIND


static func tick(w, dt: float) -> void:
	# getting on / off a mount (pets.gd): here because this runs after the player's own update, on every peer
	load("res://scripts/sim/pets.gd").mount_tick(w, dt)
	load("res://scripts/sim/wyvern_ride.gd").tick(w, dt) # montada en el wyvern: vuela
	if not Coop.auth(w) or w.P.adm.noai or not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, 0.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	var n: int = int(w.get_meta(META_N, 0)) + 1
	w.set_meta(META_N, n)
	try_herd(w, n)


## Wild horses within NEAR m of (x, z).
static func count_near(w, x: float, z: float) -> int:
	var c := 0
	for o in w.ents:
		if is_horse(o) and not o.gone and not o.tame and JS.hypot(o.pos.x - x, o.pos.z - z) < NEAR:
			c += 1
	return c


## Open grassland where a herd may graze.
static func grazing_ground(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.half_x() - 30. or absf(z) > Terrain.half_z() - 30. or JS.hypot(x, z) < Terrain.PLAZA + 40:
		return false
	if Terrain.biome(x, z) != "pradera" or Terrain.ground(x, z) < 0.8 or Terrain.slope_at(x, z) > 0.45:
		return false
	if w.near_fire(x, z, 25) or load("res://scripts/sim/civs.gd").in_safe(w, x, z, 30):
		return false
	return true


## One attempt at a herd near the local player (`n`: tick counter). Returns the new horses.
static func try_herd(w, n: int) -> Array:
	var out: Array = []
	var P = w.P
	if P.dead > 0 or count_near(w, P.pos.x, P.pos.z) >= MIN_NEAR:
		return out
	var cx := int(floor(P.pos.x / 40.0))
	var cz := int(floor(P.pos.z / 40.0))
	if h01(n, cx, cz) > TRY_P:
		return out
	for k in 6:
		var a := h01(n, k, 1) * TAU
		var d := lerpf(SPAWN_D0, SPAWN_D1, h01(n, k, 2))
		var x: float = P.pos.x + sin(a) * d
		var z: float = P.pos.z + cos(a) * d
		if not grazing_ground(w, x, z):
			continue
		var size := HERD_MIN + int(h01(n, k, 3) * (HERD_MAX - HERD_MIN + 1)) % (HERD_MAX - HERD_MIN + 1)
		return spawn_herd(w, x, z, size, "h%d_%d" % [n, k])
	return out


## A herd of `size` horses around (x, z), on grassland cells only.
static func spawn_herd(w, x: float, z: float, size: int, herd: String) -> Array:
	var out: Array = []
	var Mobs = load("res://scripts/sim/mobs.gd")
	for i in size:
		var a := TAU * i / float(size) + 0.4
		var r := 0.0 if i == 0 else 2.2 + (i % 2) * 1.3
		var hx := x + sin(a) * r
		var hz := z + cos(a) * r
		if i > 0 and not grazing_ground(w, hx, hz):
			hx = x + (i - size * 0.5) * 1.6
			hz = z
		var o: Dictionary = Mobs.mk_mob(w, KIND, hx, hz)
		o.herd = herd
		out.append(o)
	return out


## mobs.gd hook (generic path, like the deer): true while the horse should bolt from target `q` at distance
## `d`: it was hurt (o.angry), or `q` closed on it faster than SPOOK_SPD within SPOOK_R m (o.spook timer).
static func spooked(o: Dictionary, q, d: float, dt: float) -> bool:
	if q == null:
		o.erase("prev_d")
		return false
	if float(o.angry) > 0 and d < 80:
		return true
	var prev: float = float(o.get("prev_d", d))
	o.prev_d = d
	var closing := (prev - d) / maxf(dt, 1e-4)
	var s := maxf(0.0, float(o.get("spook", 0.0)) - dt)
	if d < SPOOK_R and closing > SPOOK_SPD and closing < 60.0:
		s = SPOOK_T
	o.spook = s
	return s > 0.0 and d < 60.0
