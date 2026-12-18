## Fight -> tame -> ride, driven through the same entry points the keyboard uses
## (world.input, world.attack, world.interact, world.mount_press) at a fixed 60 Hz step.
## Scenario A (lobo): kill a wolf, pick up its meat, weaken a second wolf to <= 40 %, tame it with
##   1 carne, mount it, check MOUNT.lobo walk (14) and run (20) speeds, dismount.
## Scenario B (jabalí): needs 3 bayas; checks refusal above 40 % hp and without food, then tames,
##   mounts and checks MOUNT.jabali speeds (12 / 17). Also checks maxPets refusal.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0


## Deterministic flat, dry spot outside the plaza (mobs are pushed out of r < 32 and ignore players at r < 29).
func flat_spot(h) -> Vector2:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 16:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			return Vector2(x, z)
	h.ok(false, "found a flat spot")
	return Vector2(60, 0)


func new_world(spot: Vector2) -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false # flujo de la referencia (lobo suelto); las manadas nuevas están en test_wildlife.gd
	w.mob_pace = 1.0 # reference speeds
	w.day_t = 0.3 # day
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func face_to(w, p: Vector3) -> float:
	var P = w.P
	P.yaw = atan2(p.x - P.pos.x, p.z - P.pos.z)
	return JS.hypot(p.x - P.pos.x, p.z - P.pos.z)


## Chase and hit `o` with normal attacks until `until_fn(o)` is true (or o dies). Returns frames used.
func fight(w, o: Dictionary, until_fn: Callable, max_frames: int = 3600) -> int:
	for f in max_frames:
		if o.gone or until_fn.call(o):
			w.input.fw = 0.0
			w.input.run = false
			return f
		var d := face_to(w, o.pos)
		w.input.fw = 1.0 if d > 1.8 else 0.0
		w.input.run = d > 4.0 # andar es lento (WALK_SPD 1,15): para alcanzarlo se corre, como con Mayús
		if d < 2.6 and w.P.atk == null and w.P.atk_cd <= 0:
			w.attack(false)
		w.sim(DT)
	w.input.fw = 0.0
	w.input.run = false
	return max_frames


func walk_to(w, p: Vector3, within: float, max_frames: int = 1200) -> bool:
	for f in max_frames:
		var d := face_to(w, p)
		if d < within:
			w.input.fw = 0.0
			w.input.run = false
			return true
		w.input.fw = 1.0
		w.input.run = d > within + 2.0
		w.sim(DT)
	w.input.fw = 0.0
	w.input.run = false
	return false


## Como walk_to, pero sigue la posición viva de la criatura (la mascota se mueve mientras te acercas).
func approach(w, o: Dictionary, within: float, max_frames: int = 1200) -> bool:
	for f in max_frames:
		var d := face_to(w, o.pos)
		if d < within:
			w.input.fw = 0.0
			w.input.run = false
			return true
		w.input.fw = 1.0
		w.input.run = d > within + 2.0
		w.sim(DT)
	w.input.fw = 0.0
	w.input.run = false
	return false


## Ride straight ahead for `secs`; returns the horizontal speed averaged over the last second.
func ride(w, run: bool, secs: float) -> float:
	w.input.fw = 1.0
	w.input.run = run
	var n := int(secs / DT)
	var acc := 0.0
	var cnt := 0
	for i in n:
		w.sim(DT)
		if i >= n - 60:
			acc += w.P.hs
			cnt += 1
	w.input.fw = 0.0
	w.input.run = false
	step(w, 30)
	return acc / cnt


func run(h) -> void:
	var spot := flat_spot(h)
	_scenario_wolf(h, spot)
	_scenario_boar(h, spot)
	h.finished = true


func _scenario_wolf(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var P = w.P
	P.sk = {"dom": 5}
	h.eq(P.held_w(), "katana", "default weapon is the katana")
	# --- fight: first wolf to the death, for its meat
	var a := Vector3(spot.x, 0, spot.y) + Vector3(sin(P.yaw) * 6, 0, cos(P.yaw) * 6)
	var w1: Dictionary = Mobs.mk_mob(w, "lobo", a.x, a.z, null, {"lvl": 1, "rar": 0})
	h.eq(w1.hp, 55.0, "lobo L1 común hp = MOB.lobo.hp")
	var carne0: int = int(P.inv.get("carne", 0))
	var frames := fight(w, w1, func(o): return false)
	h.ok(w1.gone, "first wolf killed (frames=%d)" % frames)
	h.eq(w.stats.kills.get("lobo", 0), 1, "kill counted")
	h.ok(P.xp >= 25 or P.lvl > 1, "XP from wolf (MOB.lobo.xp=25) awarded")
	print("  A: wolf1 killed in %d frames; player hp %s, lvl %d xp %d" % [frames, P.hp, P.lvl, P.xp])
	# the meat may already be in the bag (picked up on the spot: the wolf fell within 1.8 m)
	var got: int = int(P.inv.get("carne", 0)) - carne0
	h.ok(w.loot.size() >= 1 or got >= 1, "wolf dropped loot")
	var meat := got
	for l in w.loot:
		if l.item == "carne":
			meat += l.n
	h.ok(meat >= 1 and meat <= 2, "lobo drops 1-2 carne (got %d)" % meat)
	# pick up everything
	for tries in 6: # el botín rueda y rebota (physics_props.gd): se vuelve a por lo que quede
		for l in w.loot.duplicate():
			walk_to(w, Vector3(l.x, l.y, l.z), 0.5)
			step(w, 5)
	h.eq(w.loot.size(), 0, "all loot picked up")
	h.ok(P.inv.carne >= 1, "carne in inventory (%d)" % P.inv.carne)
	# --- second wolf: weaken to <= 40 % then tame
	var b: Vector3 = P.pos + Vector3(sin(P.yaw) * 6, 0, cos(P.yaw) * 6)
	var w2: Dictionary = Mobs.mk_mob(w, "lobo", b.x, b.z, null, {"lvl": 1, "rar": 0})
	# above the threshold: not offered as a tame target
	walk_to(w, w2.pos, 2.5)
	h.ok(Pets.find_tame_target(w) == null, "full-health wolf is not tamable")
	fight(w, w2, func(o): return o.hp <= o.max * 0.4)
	h.ok(not w2.gone, "second wolf alive after weakening")
	h.ok(w2.hp <= w2.max * 0.4, "second wolf at <= 40%% hp (%s/%s)" % [w2.hp, w2.max])
	h.eq(w2.hp, 15.0, "katana 20 dmg x2 on 55 hp -> 15")
	var carne_before: int = P.inv.carne
	var xp_lvl_before: int = P.lvl * 100000 + P.xp
	walk_to(w, w2.pos, 2.5)
	h.ok(Pets.find_tame_target(w) == w2, "weakened wolf is the tame target")
	h.eq(Pets.tame_label(w2), "Domar lobo (1 carne)", "tame prompt text")
	w.interact()
	h.ok(w2.tame, "wolf tamed")
	h.eq(w2.owner, "host", "owner is the local player")
	h.eq(P.inv.carne, carne_before - 1, "TAME.lobo.n=1 carne consumed")
	h.eq(w2.hp, 140.0, "tamed wolf hp = TAME.lobo.hp")
	h.eq(w2.max, 140.0, "tamed wolf max = TAME.lobo.hp")
	h.near(w2.vscale, 1.25 * 1.3, 1e-9, "tamed scale = MOB.lobo.sc*1.3")
	h.eq(P.pets.size(), 1, "pet registered")
	h.ok(P.lvl * 100000 + P.xp > xp_lvl_before, "+50 XP for taming")
	h.eq(w.last_msg(), "¡Has domado un lobo! Pulsa H para montarlo", "tame message")
	# pet follows the player and is not attacked by the player's melee
	step(w, 120)
	h.ok(JS.hypot(w2.pos.x - P.pos.x, w2.pos.z - P.pos.z) < 6, "pet follows the player")
	# --- mount and ride
	approach(w, w2, 2.0)
	w.mount_press()
	_settle_mount(w)
	h.ok(P.mount != null and P.mount.id == w2.id, "mounted the wolf")
	h.ok(w2.ridden, "pet flagged as ridden")
	h.eq(w.last_msg(), "Montas a tu lobo", "mount message")
	var walk := ride(w, false, 2.0)
	print("  A: mounted walk avg speed %s" % walk)
	h.near(walk, float(Ref.mount("lobo").spd), 0.35, "mounted wolf walk speed MOUNT.lobo.spd")
	var runs := ride(w, true, 2.0)
	print("  A: mounted run avg speed %s, stamina %s" % [runs, P.st])
	h.near(runs, float(Ref.mount("lobo").run), 0.5, "mounted wolf run speed MOUNT.lobo.run")
	h.ok(JS.hypot(w2.pos.x - P.pos.x, w2.pos.z - P.pos.z) < 0.01, "ridden pet moves with the player")
	# mounted jump uses MOUNT.lobo.jump
	w.jump_press()
	h.near(P.vel.y, float(Ref.mount("lobo").jump), 1e-6, "mounted jump = MOUNT.lobo.jump")
	step(w, 90)
	w.mount_press()
	_settle_mount(w)
	h.ok(P.mount == null and not w2.ridden, "dismounted")
	h.ok(JS.hypot(w2.pos.x - P.pos.x, w2.pos.z - P.pos.z) < 2.0, "pet placed next to player on dismount")
	# a second pet is refused at level < 5 (maxPets = 1)
	if P.lvl < 5:
		var c: Vector3 = P.pos + Vector3(2, 0, 0)
		var w3: Dictionary = Mobs.mk_mob(w, "lobo", c.x, c.z, null, {"lvl": 1, "rar": 0})
		w3.hp = 10.0
		P.inv.carne = 5
		w3.pos = P.pos + Vector3(1.5, 0, 0)
		w.P.gather_cd = 0
		w.interact()
		h.ok(not w3.tame, "second pet refused at maxPets")
		h.ok(w.last_msg().begins_with("Ya tienes 1 mascota"), "maxPets message: " + w.last_msg())


func _scenario_boar(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var P = w.P
	P.sk = {"dom": 5}
	var a: Vector3 = P.pos + Vector3(sin(P.yaw) * 6, 0, cos(P.yaw) * 6)
	var j: Dictionary = Mobs.mk_mob(w, "jabali", a.x, a.z, null, {"lvl": 1, "rar": 0})
	h.eq(j.hp, 80.0, "jabali L1 común hp")
	h.near(j.dm, 12.0, 1e-9, "jabali L1 común dmg")
	fight(w, j, func(o): return o.hp <= o.max * 0.4)
	h.ok(j.hp <= 32.0 and not j.gone, "boar weakened to <= 40%% (%s)" % j.hp)
	h.eq(j.hp, 20.0, "katana 20 dmg x3 on 80 hp -> 20")
	walk_to(w, j.pos, 2.5)
	P.gather_cd = 0
	w.interact()
	h.ok(not j.tame, "no bayas -> not tamed")
	h.eq(w.last_msg(), "Necesitas 3 bayas para domarlo", "missing food message")
	P.inv.bayas = 2
	step(w, 30)
	walk_to(w, j.pos, 2.5)
	w.interact()
	h.ok(not j.tame, "2 bayas is not enough")
	P.inv.bayas = 3
	step(w, 30)
	walk_to(w, j.pos, 2.5)
	w.interact()
	h.ok(j.tame, "boar tamed with 3 bayas")
	h.eq(P.inv.bayas, 0, "3 bayas consumed")
	h.eq(j.hp, 200.0, "tamed boar hp = TAME.jabali.hp")
	approach(w, j, 2.0)
	w.mount_press()
	_settle_mount(w)
	h.ok(P.mount != null and P.mount.kind == "jabali", "mounted the boar")
	h.near(ride(w, false, 2.0), float(Ref.mount("jabali").spd), 0.35, "boar walk speed MOUNT.jabali.spd")
	h.near(ride(w, true, 2.0), float(Ref.mount("jabali").run), 0.5, "boar run speed MOUNT.jabali.run")
	# a pet takes damage from wild creatures (targets() includes pets) and the player is unhurt while it fights
	w.mount_press()
	_settle_mount(w)
	step(w, 10)
	var hostile: Vector3 = P.pos + Vector3(3, 0, 3)
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", hostile.x, hostile.z, null, {"lvl": 1, "rar": 0})
	wolf.angry = 15.0
	step(w, 600)
	print("  B: angry wolf vs pet boar after 10 s: gone=%s hp=%s; boar hp %s; player hp %s" % [wolf.gone, wolf.hp, j.hp, P.hp])
	h.ok(wolf.gone or wolf.hp < wolf.max, "pet boar fights an angry wolf (wolf hp %s)" % wolf.hp)


## Getting on / off takes a moment now (pets.gd mount_tick): step the world until it is done.
func _settle_mount(w) -> void:
	for i in 300:
		if not w.P.has_meta("mnt"):
			return
		w.sim(1.0 / 60.0)
