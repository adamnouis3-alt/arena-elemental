## La hueste humana (human_army.gd, petición del usuario): tipos, bandos, batallas contra cada raza, consola.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const HA := preload("res://scripts/sim/human_army.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const DT := 1.0 / 30.0


func run(h) -> void:
	var K: Array = Ref.t("KINDS")
	h.ok(K.has(HA.SOLDIER) and K.find(HA.SOLDIER) > K.find("caballero_colina"), "soldado_colina appended after the knight in KINDS (network index; men_kinds.gd adds arquero_colina after it)")
	for f in HA.FOES:
		h.ok(RW.hostile("hueste", f) and RW.hostile(f, "hueste"), "the army and %s are hostile" % f)
	h.ok(not RW.hostile("hueste", "colina"), "the army leaves the hill town alone")
	h.ok(not RW.hostile("colina", "elfo"), "the hill town's relations are unchanged")
	var w = World.new(World.WORLD_SEED, true)
	w.set_meta("flyers_off", true)
	CivsGen.generate(w)
	Landmarks.place(w)
	h.ok(not w.armies, "no battles unless the game turns them on")
	w.spawning = false
	w.P.adm.god = true
	var at = HA.find_site(w, 0)
	h.ok(at != null, "there is a battlefield near the plaza")
	if at == null:
		return
	var d := Vector2(at.x - w.P.pos.x, at.y - w.P.pos.z).length()
	h.ok(d >= 60.0 and d <= 105.0, "the battlefield is 60-105 m from the player (%.0f)" % d)
	# on its own: with spawning on, a battle starts after FIRST seconds
	w.armies = true
	w.spawning = true
	var t := 0.0
	while HA.battle(w) == null and t < HA.FIRST + 5.0:
		HA.tick(w, DT)
		t += DT
	h.ok(HA.battle(w) != null, "a battle starts by itself")
	w.spawning = false
	HA.end(w, true)
	h.ok(w.ents.all(func(o): return o.gone or not o.has("rwp") or not String(o.rwp).begins_with("hu")), "ending it removes the soldiers")
	w.set_meta("flyers_off", true) # el chillido del wyvern salvaje espantaría a los soldados
	for race in HA.FOES:
		var b: Dictionary = HA.start(w, race, at.x, at.y, 0.0)
		var men: Array = RW.members(w, String(b.men))
		var foes: Array = RW.members(w, String(b.foe))
		h.eq(men.size(), HA.MEN + int(HA.MOUNTED.hueste[0]), "%s: the army company, cavalry included" % race)
		h.eq(foes.size(), int(HA.FOE_N[race]) + (int(HA.MOUNTED[race][0]) if HA.MOUNTED.has(race) else 0), "%s: the war band" % race)
		var mounts: Array = w.ents.filter(func(o): return not o.gone and o.has("goto"))
		h.eq(mounts.size(), int(HA.MOUNTED.hueste[0]) + (int(HA.MOUNTED[race][0]) if HA.MOUNTED.has(race) else 0), "%s: a mount for every rider (goblins walk)" % race)
		h.eq(RW.fac_of(men[0]), "hueste", "%s: soldiers are the army's" % race)
		h.eq(RW.fac_of(foes[0]), race, "%s: the others are %s" % [race, race])
		w.P.pos = Vector3(at.x, w.ground_at(at.x, at.y + 40, 100.0), at.y + 40)
		t = 0.0
		while HA.battle(w) != null and String(b.won) == "" and t < HA.LIMIT + 5.0:
			w.sim(DT)
			t += DT
		var m_left: int = RW.members(w, String(b.men)).size()
		var f_left: int = RW.members(w, String(b.foe)).size()
		print("  battle vs %s: winner %s after %.0f s, army %d/%d, foes %d/%d" % [race, b.won, t, m_left, men.size(), f_left, foes.size()])
		var hurt := func(a: Array) -> bool: return a.any(func(o): return o.gone or o.dead or o.hp < o.max)
		h.ok(hurt.call(men) and hurt.call(foes) and f_left < foes.size(), "%s: a real fight, blows land on both sides" % race)
		h.ok(b.won != "" and b.won != "nadie", "%s: the battle has a winner" % race)
		HA.end(w, true)
	var out: String = Admin.run_cmd(w, "/batalla enano")
	h.ok(HA.battle(w) != null and String(HA.battle(w).race) == "enano", "/batalla enano starts a battle: " + out)
	HA.end(w, true)
	var n0: int = w.ents.size()
	Admin.run_cmd(w, "/spawn soldado 3")
	h.eq(w.ents.size(), n0 + 3, "/spawn soldado 3")
	h.finished = true
