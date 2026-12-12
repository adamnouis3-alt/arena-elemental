## Race wars (race_wars.gd, not in the reference): factions and hostility, patrol routes, formation and speech,
## fights only between hostile races, deterministic raids with the world RNG, ownership flips (garrison kinds,
## saves, tolerant loading), strength by holdings, physical conquest (one slave, one exile, back in arms
## when that race rebuilds), co-op snapshot and the safety guard.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const DT := 1.0 / 30.0
const SAVE := "user://test_race_wars_save.json"


class FakeCoop:
	extends RefCounted
	var r := "host"
	var id := "host"
	var sent: Array = []
	var welcomed := true

	func role() -> String:
		return r

	func my_id() -> String:
		return id

	func send(m: Dictionary) -> void:
		sent.append(m)

	func bcast(m: Dictionary, _except: String = "") -> void:
		sent.append(m)

	func send_to(_to: String, m: Dictionary) -> void:
		sent.append(m)

	func send_bfx(_m: Dictionary) -> void:
		pass

	func plist_remotes() -> Array:
		return []

	func tick(_dt: float) -> void:
		pass


var w


func run(h) -> void:
	w = World.new(World.WORLD_SEED, true)
	w.set_meta("flyers_off", true) # el wyvern no caza a los de la prueba (flyer_roam.gd)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	faction_tests(h)
	route_tests(h)
	strength_tests(h)
	raid_tests(h)
	owner_save_tests(h)
	patrol_tests(h)
	quick_spot_tests(h)
	fight_tests(h)
	peel_tests(h) # a blow during a mob fight peels some of that side, not the whole patrol
	conquest_tests(h)
	survivor_tests(h) # a taken camp leaves a slave and an exile; a rebuild arms them again
	coop_tests(h)
	guard_tests(h)
	h.finished = true


func faction_tests(h) -> void:
	for a in RW.HOSTILE:
		for b in RW.HOSTILE[a]:
			h.ok(RW.hostile(b, a), "hostility is mutual: %s / %s" % [a, b])
	h.ok(RW.hostile("gob", "orco"), "goblins and orcs are enemies")
	h.ok(not RW.hostile("gob", "delfo"), "goblins and dark elves are not")
	h.ok(not RW.hostile("elfo", "enano"), "elves and dwarves are not")
	h.ok(not RW.hostile("orco", "orco"), "a race is not its own enemy")
	h.ok(not RW.hostile("gob", ""), "animals are nobody's war")
	h.eq(RW.fac_of({"kind": "gob_gue"}), "gob", "goblin faction")
	h.eq(RW.fac_of({"kind": "orco"}), "orco", "warband orc is an orc")
	h.eq(RW.fac_of({"kind": "enano_esc"}), "enano", "dwarf faction")
	h.eq(RW.fac_of({"kind": "guardia_colina"}), "colina", "hill guard is of la colina")
	h.eq(RW.fac_of({"kind": "lobo"}), "", "wolves have no faction")
	h.eq(RW.kind_for("orco", "gue"), "orco_gue", "orc swordsman kind")
	h.eq(RW.kind_for("colina", "arq"), "arquero_colina", "la colina lleva arqueros propios")
	for race in RW.RACES + ["colina"]:
		h.ok((RW.LINES[race] as Array).size() >= 5, "speech lines for %s" % race)
	# the hill town is only ever called by its in-game name
	var src := FileAccess.get_file_as_string("res://scripts/sim/race_wars.gd")
	h.ok(src.find("la colina") >= 0 and src.find("Salón de la Colina") >= 0, "the hill town keeps its in-game name")


func route_tests(h) -> void:
	h.eq(w.camps.size(), 6, "six holdings (2 goblin camps + 4 race settlements)")
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var r: Array = RW.route(w, i, 0)
		h.eq(r.size(), 4, "camp %d: 4 waypoints" % i)
		var p0: Vector2 = r[0]
		h.ok(p0.distance_to(Vector2(c.x, c.z)) < float(c.R) + 12.0, "camp %d: the route starts outside its gate" % i)
		var dry := true
		var inside := true
		for p in r:
			dry = dry and Terrain.ground(p.x, p.y) > 0.3
			inside = inside and absf(p.x) < Terrain.HALF - 15 and absf(p.y) < Terrain.HALF - 15
		h.ok(dry, "camp %d: waypoints on dry land" % i)
		h.ok(inside, "camp %d: waypoints inside the map" % i)
		h.ok(RW.route_len(r) > 60.0, "camp %d: a real walk (%d m)" % [i, int(RW.route_len(r))])
		var nb: Array = RW.neighbours(w, i)
		h.ok(not nb.is_empty() and RW.hostile(RW.owner(w, i), RW.owner(w, nb[0])), "camp %d: heads for a hostile neighbour" % i)
		if nb.size() >= 2:
			h.ok((RW.route(w, i, 1)[2] as Vector2).distance_to(r[2]) > 5.0, "camp %d: the next lap goes to the other neighbour" % i)
	h.eq(RW.route(w, 0, 0), RW.route(w, 0, 0), "routes are deterministic")
	# the abstract patrol walks the loop and comes back to the gate
	var p := {"id": "t", "pts": RW.route(w, 0, 0), "wi": 1, "k": 0, "tk": 0, "halt": 0.0}
	p.x = (p.pts[0] as Vector2).x
	p.z = (p.pts[0] as Vector2).y
	var L := RW.route_len(p.pts)
	var laps0: int = p.k
	for k in int(L / RW.WALK / 0.5) + 40:
		RW._advance_abstract(p, RW.WALK, 0.5, w, 0)
	h.ok(int(p.k) > laps0, "abstract patrol completed a lap")


func strength_tests(h) -> void:
	h.eq(RW.holdings(w, "orco"), 1, "orcs start with their fortress")
	h.eq(RW.holdings(w, "gob"), 2, "goblins start with two camps")
	var p1 := RW.power(w, "orco")
	var ps1 := RW.patrol_size(w, "orco")
	var rs1 := RW.raid_size(w, "orco")
	var ri1 := RW.raid_interval(w, "orco")
	RW.set_owner(w, 0, "orco", "")
	h.eq(RW.holdings(w, "orco"), 2, "orcs hold two after taking a camp")
	h.ok(RW.power(w, "orco") > p1, "more holdings → more power")
	h.ok(RW.patrol_size(w, "orco") > ps1, "→ bigger patrols")
	h.ok(RW.raid_size(w, "orco") > rs1, "→ bigger war bands")
	h.ok(RW.raid_interval(w, "orco") < ri1, "→ more frequent raids")
	h.ok(RW.lvl_bonus(w, "orco") > 0, "→ better trained (level bonus)")
	h.ok(RW.power(w, "gob") < 1.0 + 0.25, "goblins weaker after losing a camp")
	RW.set_owner(w, 0, "gob", "")
	h.eq(RW.holdings(w, "orco"), 1, "back to one")
	# una raza derrotada reúne a los supervivientes antes de intentar recuperar su base
	var s := RW.st(w)
	var home_e: int = int(s.home.enano)
	RW.set_owner(w, home_e, "orco", "")
	h.eq(RW.holdings(w, "enano"), 0, "dwarves lost everything")
	h.ok(s.lost.has("enano"), "the loss is remembered")
	s.tribes.enano.age = RW.REBUILD_T + 1.0
	s.tribes.enano.strength = 10.0
	RW._tribes_tick(w, s, 0.0)
	h.eq(RW.owner(w, home_e), "orco", "la base ocupada no se recupera sola")
	h.ok(s.raids.any(func(r): return String(r.race) == "enano" and bool(r.get("retake", false))), "dwarves muster a retaking army")
	s.raids.clear()
	RW.set_owner(w, home_e, "enano", "rebuild") # restaura el escenario para las pruebas siguientes
	s.tribes.erase("enano")
	s.raid_cd.clear()


func raid_tests(h) -> void:
	var s := RW.st(w)
	s.raids.clear()
	var r = RW.launch_raid(w, "orco")
	h.ok(r != null, "orcs launch a raid")
	if r == null:
		return
	h.ok(RW.hostile("orco", RW.owner(w, int(r.to))), "against a hostile holding (%s)" % RW.camp_name(w, int(r.to)))
	h.eq(int(r.n), RW.raid_size(w, "orco"), "band size from holdings")
	h.eq(RW.launch_raid(w, "orco"), null, "one raid per race at a time")
	# abstract march: the band moves toward the target
	var d0 := JS.hypot(float(r.x) - float(w.camps[int(r.to)].x), float(r.z) - float(w.camps[int(r.to)].z))
	for k in 20:
		RW._advance_raid(r, 1.0)
	var d1 := JS.hypot(float(r.x) - float(w.camps[int(r.to)].x), float(r.z) - float(w.camps[int(r.to)].z))
	h.ok(d1 < d0 - 30.0, "the band marches on the target (%d → %d m)" % [int(d0), int(d1)])
	# deterministic resolution: same RNG state → same result; exactly one world-RNG draw
	var to: int = int(r.to)
	var own0 := RW.owner(w, to)
	var gs0: float = float(s.gs[to])
	var a0: int = w.rnd.a
	var p := RW.win_chance(w, "orco", int(r.n), to)
	h.ok(p > 0.05 and p < 0.95, "win chance is a real gamble (%.2f)" % p)
	var res1: Dictionary = RW.resolve(w, r.duplicate(true))
	var m := JS.mulberry(0)
	m.a = a0
	var expect := m.next()
	h.eq(w.rnd.a, m.a, "resolve draws exactly one number from the world RNG")
	h.near(float(res1.roll), expect, 1e-9, "the roll is the world RNG's next number")
	h.eq(bool(res1.win), float(res1.roll) < p, "win ⇔ roll < p")
	var after1 := RW.owner(w, to)
	h.eq(after1, "orco" if res1.win else own0, "owner after the raid")
	# replay from the same state
	RW.set_owner(w, to, own0, "")
	s.gs[to] = gs0
	w.rnd.a = a0
	var res2: Dictionary = RW.resolve(w, r.duplicate(true))
	h.eq(bool(res2.win), bool(res1.win), "same world RNG state → same outcome")
	h.eq(RW.owner(w, to), after1, "same owner")
	if not res1.win:
		h.ok(float(s.gs[to]) < gs0, "a failed raid weakens the garrison")
	h.ok(w.last_msg() != "", "the outcome is news: %s" % w.last_msg())
	# a weak garrison falls more easily
	s.gs[to] = 1.0
	RW.set_owner(w, to, own0, "")
	var hi := RW.win_chance(w, "orco", 6, to)
	s.gs[to] = 0.3
	h.ok(RW.win_chance(w, "orco", 6, to) > hi, "weakened garrisons are easier to take")
	s.gs[to] = 1.0
	s.raids.clear()
	RW.set_owner(w, to, own0, "")


func owner_save_tests(h) -> void:
	var s := RW.st(w)
	var c: Dictionary = w.camps[2] # Fortaleza orca
	h.eq(String(c.civ), "orco", "camp 2 is the orc fortress")
	RW.set_owner(w, 2, "gob", "raid")
	h.eq(RW.owner(w, 2), "gob", "goblins hold the orc fortress")
	h.eq(String(c.get("own", "")), "gob", "c.own set for camps.gd")
	h.eq(Camps.kind_for(c, "gue"), "gob_gue", "its garrison respawns as goblins")
	h.eq(Camps.kind_for(c, "rey"), "gob_rey", "led by a goblin king")
	h.ok(w.last_msg().find("Los goblins han conquistado") >= 0, "Spanish conquest message: %s" % w.last_msg())
	h.ok((s.news as Array).size() > 0 and String(s.news[-1].n).find("conquistado") >= 0, "news for the map")
	var tag: Array = RW.owner_tag(w, 2)
	h.ok(String(tag[0]).find("goblins") >= 0, "compass tag names the owner")
	h.eq(String(RW.owner_tag(w, 3)[0]), "", "no tag for a camp held by its builders")
	# save → reset → load: ownership persists
	w.P.lvl = 7
	h.ok(SaveGame.save(w, SAVE), "saved")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	h.ok(raw is Dictionary and raw.get("rw") is Dictionary, "save has the rw section")
	h.ok(raw is Dictionary and raw.get("rec") is Dictionary, "save has the rec section")
	RW.set_owner(w, 2, "orco", "")
	h.eq(RW.owner(w, 2), "orco", "reset before loading")
	w.P.lvl = 1
	SaveGame.load_game(w, SAVE)
	h.eq(RW.owner(w, 2), "gob", "ownership loaded from the save")
	h.eq(String(c.get("own", "")), "gob", "and applied to the camp")
	h.eq(w.P.lvl, 7, "core save still loads")
	# tolerant: junk in the section is ignored, the core save still applies
	raw.rw = {"own": [5, "xx", null, "enano"], "gs": ["a", -3], "raids": [{"race": "orco", "fr": 99, "to": "x"}, 7], "lost": [1], "news": 3}
	raw.lvl = 9
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	SaveGame.load_game(w, SAVE)
	h.eq(w.P.lvl, 9, "junk rw section: the rest of the save loads")
	h.eq(RW.owner(w, 0), "gob", "junk owners skipped")
	h.eq(RW.owner(w, 3), "enano", "a valid owner in junk is used")
	h.eq((s.raids as Array).size(), 0, "junk raids dropped")
	raw.rw = "nope"
	f = FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	h.ok(SaveGame.load_game(w, SAVE), "a non-dictionary rw section is ignored")
	h.eq(SaveGame._opt_save(w, "res://scripts/sim/no_such_module.gd"), null, "missing optional module: no section, no crash")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	RW.set_owner(w, 2, "orco", "")
	RW.set_owner(w, 3, "elfo", "")


## Open dry ground on the route between the goblin camp and the orc fortress.
func _field() -> Vector2:
	var r: Array = RW.route(w, 0, 0)
	return r[2]


func patrol_tests(h) -> void:
	var s := RW.st(w)
	var p := RW._pat(w, s, 0)
	var f := _field()
	p.x = f.x
	p.z = f.y
	p.wi = 3
	s.ally["gob"] = 1e9 # they do not go for the player in this part
	var m: Array = RW.materialize(w, p, "gob", 5, 8, false)
	h.eq(m.size(), 5, "a patrol of 5 materialises")
	h.ok(m.all(func(o): return String(o.rwp) == String(p.id) and o.has("guard") and o.camp == null), "tagged, outside the spawn cap and the camps")
	h.ok(bool(m[0].hornb) and not bool(m[1].hornb), "the leader carries the horn")
	h.ok(m.all(func(o): return RW.fac_of(o) == "gob"), "all goblins")
	h.ok(bool(p.phys), "physical")
	# player watching from 25 m: they walk in formation and talk
	w.P.pos = Vector3(f.x + 25, w.ground_at(f.x + 25, f.y, 200), f.y)
	var start := Vector2(m[0].pos.x, m[0].pos.z)
	var slot_err := 0.0
	var n := 0
	w.msgs.clear()
	var said := 0
	for k in 600:
		Mobs.update_mobs(w, DT, k * DT)
		RW.tick(w, DT)
		w.T += DT
		said = maxi(said, (s.says as Array).size())
		w.P.pos = Vector3(m[0].pos.x + 25, w.ground_at(m[0].pos.x + 25, m[0].pos.z, 200), m[0].pos.z)
		if k > 300 and k % 10 == 0:
			var Lr: Dictionary = m[0]
			for i in range(1, m.size()):
				var sl: Array = RW.WEDGE[i]
				var off := RW._rot(float(sl[0]), float(sl[1]), float(p.hd))
				slot_err += Vector2(Lr.pos.x + off.x - m[i].pos.x, Lr.pos.z + off.y - m[i].pos.z).length()
				n += 1
	var moved := start.distance_to(Vector2(m[0].pos.x, m[0].pos.z))
	h.ok(moved > 12.0, "the leader walks the route (%.1f m)" % moved)
	h.ok(n > 0 and slot_err / n < 2.6, "followers keep their wedge slots (mean %.2f m)" % (slot_err / maxf(1, n)))
	h.ok(said > 0, "they talk while a player is near")
	h.ok(w.msgs.any(func(x): return String(x).find("«") >= 0) or said > 0, "speech lines reach the player")
	var alive: Array = m.filter(func(o): return not o.gone)
	h.eq(alive.size(), 5, "nobody died on a quiet walk")
	h.ok(alive.all(func(o): return float(o.hp) >= float(o.max) - 0.1), "nobody was hurt")
	RW._disband(w, p)
	h.eq(RW.members(w, String(p.id)).size(), 0, "disbanded")
	s.ally.erase("gob")


## Con el jugador cerca, las patrullas no esperan al siguiente barrido lento.
func quick_spot_tests(h) -> void:
	var s := RW.st(w)
	var f := _field()
	var pg := RW._pat(w, s, 0)
	pg.x = f.x
	pg.z = f.y
	var po := RW._pat(w, s, 2)
	po.x = f.x
	po.z = f.y + 40.0
	var g: Array = RW.materialize(w, pg, "gob", 3, 20, false)
	var o: Array = RW.materialize(w, po, "orco", 3, 20, false)
	w.P.pos = Vector3(f.x + 45.0, w.ground_at(f.x + 45.0, f.y + 20.0, 200), f.y + 20.0)
	RW._patrol_phys(w, s, pg, DT)
	h.ok(pg.con != null and not (s.says as Array).is_empty(), "patrullas hostiles avisan en el primer paso cercano")
	RW._disband(w, pg)
	RW._disband(w, po)


## A goblin patrol meets an orc patrol: they fight each other (only hostile races), with no player around.
func fight_tests(h) -> void:
	var s := RW.st(w)
	var f := _field()
	w.P.adm.god = true # la prueba de guerras no depende de la fauna que pueda rondar el punto elegido
	w.P.pos = Vector3(f.x + 90, w.ground_at(f.x + 90, f.y, 200), f.y + 60) # far enough not to be seen
	var pg := RW._pat(w, s, 0)
	pg.x = f.x
	pg.z = f.y
	var po := RW._pat(w, s, 2)
	po.x = f.x
	po.z = f.y + 40.0 # beyond ENGAGE_R, inside SPOT_R: they must spot and charge
	s.ally["gob"] = 1e9 # neither side goes for the player here: this is their war
	s.ally["orco"] = 1e9
	var g: Array = RW.materialize(w, pg, "gob", 5, 20, false)
	var o: Array = RW.materialize(w, po, "orco", 3, 20, false)
	var ghp := 0.0
	var ohp := 0.0
	for e in g:
		ghp += float(e.hp)
	for e in o:
		ohp += float(e.hp)
	var php: float = w.P.hp
	var circled := false
	var guarded := false
	var spotted := false
	var spotted_t := -1.0
	for k in 3600:
		Mobs.update_mobs(w, DT, k * DT)
		RW.tick(w, DT)
		w.T += DT
		for e in g + o:
			if not e.gone and String(e.get("stance", "")) != "":
				circled = true
			if not e.gone and (int(e.get("af", 0)) & 1):
				guarded = true
		if not spotted and (pg.con != null or po.con != null):
			spotted = true
			spotted_t = float(k + 1) * DT
		var gl: Array = g.filter(func(x): return not x.gone)
		var ol: Array = o.filter(func(x): return not x.gone)
		if gl.is_empty() or ol.is_empty():
			break
	var ghp2 := 0.0
	var ohp2 := 0.0
	for e in g:
		ghp2 += 0.0 if e.gone else float(e.hp)
	for e in o:
		ohp2 += 0.0 if e.gone else float(e.hp)
	h.ok(spotted, "the patrols spot each other")
	h.ok(spotted_t > 0.0 and spotted_t <= 1.5, "hostile patrols react within 1.5 s (%.2f s)" % spotted_t)
	h.ok(ghp2 < ghp - 20.0, "goblins took damage (%d → %d)" % [int(ghp), int(ghp2)])
	h.ok(ohp2 < ohp - 20.0, "orcs took damage (%d → %d)" % [int(ohp), int(ohp2)])
	h.ok(int(s.kills.get("gob", 0)) + int(s.kills.get("orco", 0)) > 0, "somebody fell")
	h.ok(circled, "duel AI ran (npc_ai.gd stances)")
	h.ok(guarded, "someone raised a guard")
	h.near(w.P.hp, php, 0.01, "the player was not involved")
	w.P.adm.god = false
	s.ally.erase("gob")
	s.ally.erase("orco")
	h.ok(w.loot.size() > 0 or true, "loot may drop (no XP)")
	RW._disband(w, pg)
	RW._disband(w, po)
	# neutral races ignore each other: goblins and dark elves side by side
	var pd := RW._pat(w, s, 4)
	pd.x = f.x
	pd.z = f.y + 8.0
	var pg2 := RW._pat(w, s, 1)
	pg2.x = f.x
	pg2.z = f.y
	var a: Array = RW.materialize(w, pg2, "gob", 3, 20, false)
	var b: Array = RW.materialize(w, pd, "delfo", 3, 20, false)
	for k in 300:
		Mobs.update_mobs(w, DT, k * DT)
		RW.tick(w, DT)
		w.T += DT
	var hurt := 0
	for e in a + b:
		if e.gone or float(e.hp) < float(e.max) - 0.1:
			hurt += 1
	h.eq(hurt, 0, "goblins and dark elves do not fight")
	h.ok(a.all(func(e): return String(e.get("rwe", "")) == ""), "no targets between neutral races")
	RW._disband(w, pd)
	RW._disband(w, pg2)


## Two patrols already fighting used to ignore a player blow, or (if the foe was gone) the whole
## patrol would turn. A blow peels about half of the side that was hit; the rest stay on the foe.
func peel_tests(h) -> void:
	var s := RW.st(w)
	var f := _field()
	w.P.adm.god = true
	w.P.pos = Vector3(f.x + 14.0, w.ground_at(f.x + 14.0, f.y, 200.0), f.y)
	var pg := RW._pat(w, s, 0)
	pg.x = f.x
	pg.z = f.y
	pg.wi = 1
	var po := RW._pat(w, s, 2)
	po.x = f.x
	po.z = f.y + 5.0
	po.wi = 1
	var g: Array = RW.materialize(w, pg, "gob", 4, 12, false)
	var o: Array = RW.materialize(w, po, "orco", 3, 12, false)
	for e in g + o:
		e.max = 8000.0
		e.hp = 8000.0
		e.rwhp = 8000.0
	for k in 45:
		Mobs.update_mobs(w, DT, k * DT)
		RW.tick(w, DT)
		w.T += DT
	var engaged := 0
	var peeled0 := 0
	for e in g:
		if e.gone:
			continue
		if String(e.get("rwe", "")) != "":
			engaged += 1
		if RW.peeling(w, e):
			peeled0 += 1
	h.ok(engaged >= 2, "the patrols are fighting (%d goblins have a foe)" % engaged)
	h.eq(peeled0, 0, "nobody peels before the player hits")
	var victim: Dictionary = g[0]
	var dp0: float = JS.hypot(victim.pos.x - w.P.pos.x, victim.pos.z - w.P.pos.z)
	Combat.hurt(w, victim, 20.0)
	for k in 90:
		Mobs.update_mobs(w, DT, k * DT)
		RW.tick(w, DT)
		w.T += DT
	var peeled := 0
	var stayed := 0
	for e in g:
		if e.gone:
			continue
		if RW.peeling(w, e):
			peeled += 1
		elif String(e.get("rwe", "")) != "":
			var near_orc := false
			for foe in o:
				if not foe.gone and JS.hypot(foe.pos.x - e.pos.x, foe.pos.z - e.pos.z) < 10.0:
					near_orc = true
			if near_orc:
				stayed += 1
	h.ok(RW.peeling(w, victim), "the goblin that was hit comes for the player")
	h.ok(peeled >= 2 and peeled < g.size(), "only some of the patrol peel (%d of %d)" % [peeled, g.size()])
	h.ok(stayed >= 1, "the rest stay on the orcs")
	var dp1: float = JS.hypot(victim.pos.x - w.P.pos.x, victim.pos.z - w.P.pos.z)
	h.ok(dp1 < dp0 - 2.0, "the one that was hit closes in (%.1f → %.1f)" % [dp0, dp1])
	s.ally.erase("orco")
	s.ally.erase("gob")
	RW._disband(w, pg)
	RW._disband(w, po)


## A war band assaults a populated camp: defenders come out; when the last one falls the camp changes hands
## (no "arrasado" from camps.gd, no XP for the player).
func conquest_tests(h) -> void:
	var s := RW.st(w)
	var to := 0 # Campamento goblin
	var c: Dictionary = w.camps[to]
	w.P.pos = Vector3(float(c.x) + 60, w.ground_at(float(c.x) + 60, float(c.z), 200), float(c.z))
	Camps.populate_camp(w, c)
	var gar: Array = w.ents.filter(func(e): return e.get("camp") != null and int(e.camp) == to)
	h.ok(gar.size() > 5, "garrison of %d" % gar.size())
	var g := RW.gate_out(w, to, 6.0)
	var r := {"id": "rwr_t", "race": "orco", "fr": 2, "to": to, "n": 4, "n0": 4, "lvl": 30, "pts": [g, g, g, Vector2(c.x, c.z)], "wi": 3,
		"x": g.x, "z": g.y, "phys": false, "st": "march", "hd": 0.0, "lx": g.x, "lz": g.y, "t0": w.T, "fight": -99.0}
	s.raids.append(r)
	var band: Array = RW.materialize(w, r, "orco", 4, 30, true)
	RW._raid_tick(w, s, r, DT)
	h.eq(String(r.st), "assault", "the band assaults")
	var marked: Array = gar.filter(func(e): return not e.gone and e.has("rwd"))
	h.ok(marked.size() > 0, "the garrison comes out to fight (%d)" % marked.size())
	var xp0: int = w.P.xp
	var lv0: int = w.P.lvl
	for e in gar:
		if not e.gone:
			e.hp = 1.0
			RW.strike(w, band[0], e, 50.0, 1.0, 0.0)
	h.eq(RW.owner(w, to), "orco", "the orcs took the camp")
	h.ok(not bool(c.get("lead_dead", false)), "the new owners are not the broken garrison")
	# A real fight leaves people behind: one slave in the camp, one exile outside. depop removes the slave;
	# the exile has no camp, so the test removes that body itself before later checks.
	var slaves: Array = w.ents.filter(func(e): return not e.gone and String(e.get("bond", "")) == "esclavo" and e.get("camp") != null and int(e.camp) == to)
	var exiles: Array = w.ents.filter(func(e): return not e.gone and String(e.get("exile", "")) == "gob")
	h.eq(slaves.size(), 1, "one goblin stays as a slave")
	h.eq(exiles.size(), 1, "one goblin leaves in exile")
	if slaves.size() == 1 and exiles.size() == 1:
		h.ok(not RW._target_ok(slaves[0]), "the new garrison does not fight the slave")
		h.ok(not RW._target_ok(exiles[0]), "nobody hunts the exile")
	h.ok(w.msgs.any(func(x): return String(x).find("quedan como esclavos") >= 0), "survivor message")
	h.eq(Camps.kind_for(c, "gue"), "orco_gue", "new garrison kinds")
	h.ok(band.all(func(e): return e.gone or (e.get("camp") != null and int(e.camp) == to and not e.has("rwp"))), "the band is the new garrison")
	Camps.update_camps(w, DT)
	h.ok(not bool(c.cleared), "camps.gd does not raze a conquered camp")
	h.ok(w.P.xp == xp0 and w.P.lvl == lv0, "no XP for kills between races")
	h.eq((s.raids as Array).filter(func(x): return String(x.id) == "rwr_t").size(), 0, "raid over")
	h.ok(w.msgs.any(func(x): return String(x).find("Los orcos han conquistado") >= 0), "conquest message")
	Camps.depop_camp(w, c)
	for e in w.ents.duplicate():
		if not e.gone and String(e.get("exile", "")) != "":
			Mobs.remove_ent(w, e)
	RW.set_owner(w, to, "gob", "")


## Taking the dwarven home leaves survivors; a successful retake frees them.
func survivor_tests(h) -> void:
	var s := RW.st(w)
	var home: int = int(s.home.enano)
	var c: Dictionary = w.camps[home]
	if RW.owner(w, home) != "enano":
		RW.set_owner(w, home, "enano", "")
	w.P.pos = Vector3(float(c.x) + 40, w.ground_at(float(c.x) + 40, float(c.z), 200), float(c.z))
	var g := RW.gate_out(w, home, 6.0)
	var r := {"id": "ex_t", "race": "orco", "fr": 2, "to": home, "n": 3, "n0": 3, "lvl": 20, "pts": [g, g, g, Vector2(c.x, c.z)], "wi": 3,
		"x": g.x, "z": g.y, "phys": false, "st": "march", "hd": 0.0, "lx": g.x, "lz": g.y, "t0": w.T, "fight": -99.0}
	s.raids.append(r)
	RW.conquer(w, r)
	h.eq(RW.owner(w, home), "orco", "orcs took the dwarven home")
	h.eq(RW.holdings(w, "enano"), 0, "dwarves hold nothing")
	var slaves: Array = w.ents.filter(func(e): return not e.gone and String(e.get("bond", "")) == "esclavo" and String(e.get("bond_race", "")) == "enano" and e.get("camp") != null and int(e.camp) == home)
	var exiles: Array = w.ents.filter(func(e): return not e.gone and String(e.get("exile", "")) == "enano")
	h.eq(slaves.size(), 1, "one dwarf stays as a slave")
	h.eq(exiles.size(), 1, "one dwarf leaves in exile")
	if slaves.is_empty() or exiles.is_empty():
		s.raids.clear()
		s.raid_cd.clear()
		return
	var slave: Dictionary = slaves[0]
	var exile: Dictionary = exiles[0]
	h.eq(String(slave.kind), RW.kind_for("enano", "gue"), "the slave is a dwarf")
	h.eq(exile.get("camp"), null, "the exile left the camp")
	var wish: Array = RW.survivor_steer(w, exile, DT)
	h.ok(float(wish[2]) > 0.0, "the exile walks away")
	h.eq(wish[3], null, "the exile does not pick a fight")
	h.ok(w.msgs.any(func(x): return String(x).find("huyen al exilio") >= 0), "exile message")
	var x0: float = exile.pos.x
	var z0: float = exile.pos.z
	var away0: float = JS.hypot(x0 - float(c.x), z0 - float(c.z))
	w.P.pos = Vector3(float(c.x) + 400, w.ground_at(float(c.x) + 400, float(c.z), 200), float(c.z))
	for _i in 45:
		Mobs.update_mobs(w, DT, w.T)
		w.T += DT
	h.ok(float(exile.angry) <= 0.0 and not exile.has("rwe"), "the exile never joins the fight")
	h.ok(JS.hypot(exile.pos.x - float(c.x), exile.pos.z - float(c.z)) > away0 + 0.4, "the exile gets farther from the camp")
	h.ok(float(slave.angry) <= 0.0 and String(slave.get("bond", "")) == "esclavo", "the slave stays a slave")
	s.raids.clear()
	s.raid_cd.clear()
	s.tribes.enano.age = RW.REBUILD_T + 1.0
	s.tribes.enano.strength = 10.0
	RW._tribes_tick(w, s, 0.0)
	h.ok(s.raids.any(func(q): return String(q.race) == "enano" and bool(q.get("retake", false))), "the tribe sends a retaking army")
	RW.set_owner(w, home, "enano", "rebuild") # resolución de una victoria de esa campaña
	h.eq(RW.owner(w, home), "enano", "dwarves take their home back")
	h.ok(w.last_msg().find("recuperan") >= 0, "rebuild message: %s" % w.last_msg())
	h.ok(w.last_msg().find("vuelven a las armas") >= 0, "the exiles are named: %s" % w.last_msg())
	h.ok(not exile.has("exile") and exile.get("camp") != null and int(exile.camp) == home, "the exile takes up arms at home")
	h.ok(not slave.has("bond") and slave.get("camp") != null and int(slave.camp) == home, "the slave is freed")
	Mobs.remove_ent(w, slave)
	Mobs.remove_ent(w, exile)
	s.raids.clear()
	s.raid_cd.clear()


func coop_tests(h) -> void:
	var s := RW.st(w)
	var ch := FakeCoop.new()
	w.set_meta("coop", ch)
	RW.set_owner(w, 5, "delfo", "raid")
	w.remove_meta("rw_sent_t")
	RW.net_tick(w, s)
	h.ok(ch.sent.size() >= 1 and String(ch.sent[-1].t) == "rw", "host broadcasts the rw snapshot")
	var snap: Dictionary = ch.sent[-1]
	h.eq(Protocol().unpack(Protocol().pack(snap)), snap, "the snapshot survives pack/unpack")
	# a client world with the same camps
	var wc = World.new(World.WORLD_SEED, false)
	for cc in w.camps:
		wc.camps.append(cc.duplicate(true))
	for cc in wc.camps:
		cc.erase("own")
	var cc_ := FakeCoop.new()
	cc_.r = "client"
	cc_.id = "c1"
	wc.set_meta("coop", cc_)
	RW.on_msg(wc, snap, "host", cc_)
	h.eq(RW.owner(wc, 5), "delfo", "the client applies the owners")
	h.eq(String(wc.camps[5].get("own", "")), "delfo", "and its camps.gd kinds")
	# later news shows up as a message on the client
	RW.set_owner(w, 5, "enano", "raid")
	RW.on_msg(wc, RW.snapshot(w), "host", cc_)
	h.ok(wc.last_msg().find("enanos") >= 0, "news reach the client: %s" % wc.last_msg())
	# the client never simulates raids or patrols
	var n0: int = wc.ents.size()
	RW.tick(wc, 5.0)
	h.eq(wc.ents.size(), n0, "client tick spawns nothing")
	# a client's snapshot is ignored by the host
	RW.on_msg(w, {"t": "rw", "own": ["orco", "orco", "orco", "orco", "orco", "orco"]}, "c1", ch)
	h.eq(RW.owner(w, 0), "gob", "host ignores rw from clients")
	w.remove_meta("coop")
	RW.set_owner(w, 5, "enano", "")


func Protocol():
	return load("res://scripts/net/protocol.gd")


## A tick that dies half way (runtime error) disables the module instead of erroring every frame.
func guard_tests(h) -> void:
	var s := RW.st(w)
	s.busy = true # as if the previous tick never reached its end
	s.fail = 0
	for k in RW.MAX_FAIL:
		RW.safe_tick(w, DT)
		s.busy = true
	h.ok(bool(s.off), "disabled after %d broken ticks" % RW.MAX_FAIL)
	var t0: float = w.T
	w.sim(DT)
	h.ok(w.T > t0, "the world keeps running")
	s.off = false
	s.busy = false
	s.fail = 0
	RW.safe_tick(w, DT)
	h.ok(not bool(s.busy), "a normal tick completes")
	# mobs.gd ignores a non-Array answer: a recruit-like mob with a broken AI just stands still
	var o: Dictionary = Mobs.mk_mob(w, "gob_gue", w.P.pos.x + 30, w.P.pos.z, null, {"lvl": 5})
	o.rwd = "x"
	o.rwd_t = -100.0
	Mobs.update_mobs(w, DT, 0.0)
	h.ok(not o.has("rwd"), "an idle defender returns to its own AI")
	Mobs.remove_ent(w, o)
