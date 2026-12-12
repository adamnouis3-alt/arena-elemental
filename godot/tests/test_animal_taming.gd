## Doma de toda la fauna, monturas y patrullas humanas y élficas.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Riders := preload("res://scripts/sim/horse_riders.gd")
const Skills := preload("res://scripts/sim/skills.gd")


func run(h) -> void:
	var w = World.new()
	w.spawning = false
	var animals := ["lobo", "jabali", "ciervo", "oso", "arana", "escorpion", "caballo", "jabali_acorazado", "corcel_sombrio", "lobo_corrupto", "wyvern_gris"]
	for i in animals.size():
		var kind: String = animals[i]
		var o: Dictionary = Mobs.mk_mob(w, kind, 400 + i * 5, 400)
		h.ok(not Ref.tame(kind).is_empty(), "%s has taming data" % kind)
		h.ok(Pets.tame_roll(w, o, 0.0), "%s tames on forced success" % kind)
		h.ok(o.tame, "%s tame state" % kind)
		h.ok(not Ref.mount(kind).is_empty(), "%s mount data" % kind)
	var spider: Dictionary = Mobs.mk_mob(w, "arana", 500, 500)
	h.ok(not Ref.mount("arana").is_empty(), "spider is rideable")
	w.P.pets = [{"id": spider.id, "kind": "arana"}]
	Pets.tame_ent(w, spider, "host")
	w.P.pos = spider.pos + Vector3(0, 0, 1)
	Pets.mount_press(w)
	for i in 200:
		if not w.P.has_meta("mnt"):
			break
		Pets.mount_tick(w, 1.0 / 60.0)
	h.eq(w.P.mount.kind, "arana", "player can ride a large tamed animal")
	Pets.dismount(w)

	for pair in [["colina", "caballo"], ["elfo", "caballo"], ["delfo", "corcel_sombrio"]]:
		var spawned: Array = Riders.spawn_pair(w, pair[0], 600 + pair[1].hash() % 30, 600)
		h.eq(spawned[0].kind, pair[1], "%s patrol uses the right horse" % pair[0])
		h.eq(spawned[1].hrides, spawned[0].id, "%s rider seated" % pair[0])
		w.P.pos = spawned[0].pos
		h.eq(Pets.find_tame_target(w), null, "%s horse cannot be tamed under its rider" % pair[0])
		spawned[0].hp = 0.0
		Riders.tick(w, 1.0 / 60.0)
		h.ok(not spawned[1].has("hrides"), "%s rider falls when horse dies" % pair[0])
		spawned[0].hp = float(spawned[0].max) * Pets.TAME_HP_FRAC
		h.eq(Pets.find_tame_target(w), spawned[0], "%s fallen horse becomes tamable" % pair[0])
		Mobs.remove_ent(w, spawned[0])
		Mobs.remove_ent(w, spawned[1])
	var combat_pair: Array = Riders.spawn_pair(w, "elfo", 800, 800, 1)
	w.P.pos = combat_pair[0].pos + Vector3(0, 0, 2)
	var hp0: float = w.P.hp
	Riders.ai(w, combat_pair[0], 0.1)
	h.ok(float(combat_pair[0].get("hwind", 0.0)) > 0.0 and combat_pair[1].af != 0, "mounted attack has a visible wind-up")
	for i in 8:
		Riders.ai(w, combat_pair[0], 0.1)
	h.ok(w.P.hp < hp0, "mounted attack lands after its warning")
	h.ok(float(combat_pair[0].get("hcd", 0.0)) > 0.0, "mounted attack starts a cooldown")

	var P = w.P
	P.lvl = 8
	var hard: Dictionary = Mobs.mk_mob(w, "escorpion", 700, 700, null, {"lvl": 10})
	var chance := Pets.tame_chance(P, hard)
	P.sk = {"sig": 5}
	h.near(Pets.tame_chance(P, hard), chance, 0.0001, "unrelated stealth skill does not affect taming")
	P.sk = {"dom": 5}
	h.ok(Pets.tame_chance(P, hard) > chance, "taming skill improves chance")
	P.cls = "domador"
	h.ok(Pets.tame_chance(P, hard) > chance, "domador improves taming chance")
	h.ok(Skills.keys().has("dom"), "taming skill is available")
	var patrol_world = World.new()
	patrol_world.spawning = true
	patrol_world.camps = [
		{"civ": "colina", "x": 5.0, "z": 0.0, "lvl": 8},
		{"civ": "elfo", "x": 10.0, "z": 0.0, "lvl": 8},
		{"civ": "delfo", "x": 15.0, "z": 0.0, "lvl": 8}]
	Riders.tick(patrol_world, 1.0 / 60.0)
	var patrol_mounts := {}
	for m in patrol_world.ents:
		if m.has("hrider"):
			patrol_mounts[String(patrol_world.find_ent(String(m.hrider)).horse_race)] = String(m.kind)
	h.eq(patrol_mounts.get("colina", ""), "caballo", "human patrol spawns horse riders")
	h.eq(patrol_mounts.get("elfo", ""), "caballo", "elf patrol spawns horse riders")
	h.eq(patrol_mounts.get("delfo", ""), "corcel_sombrio", "dark elf patrol spawns dark horses")
	h.finished = true
