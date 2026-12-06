## Sieges are part of a raid, not a separate system (siege.gd, formations.gd).
## A band near the player marches in column, deploys, and the garrison mans the wall.
## A plain raid (no r.sg) still assaults the old way. A far raid still costs one world-RNG draw.
## A broken gate stays open. One conquest leaves one slave and one exile.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const SG := preload("res://scripts/sim/siege.gd")
const Fm := preload("res://scripts/sim/formations.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Save := preload("res://scripts/sim/save_game.gd")

const PATH := "user://test_siege.json"
const PATH_OLD := "user://test_siege_old.json"

var spot := Vector2.INF


func run(h) -> void:
	_formations(h)
	spot = _flat(80.0)
	h.ok(spot != Vector2.INF, "found a flat spot")
	if spot == Vector2.INF:
		_cleanup()
		h.finished = true
		return
	_plain(h)
	_band(h)
	_gate(h)
	_breach(h)
	_once(h)
	_resolve_once(h)
	_garrison(h)
	_home(h)
	_save(h)
	_net(h)
	_cleanup()
	h.finished = true


func _formations(h) -> void:
	var F := Fm.make(10.0, 20.0, 0.0)
	Fm.deal(F, [{"id": "a", "r": "shd"}, {"id": "b", "r": "shd"}, {"id": "c", "r": "arc"}])
	var col: Dictionary = Fm.column(F)
	h.eq(col.size(), 3, "a column has a slot for every man")
	var pa: Vector2 = col["a"]
	var pb: Vector2 = col["b"]
	h.ok(pa.distance_to(pb) > 0.5, "two abreast are not stacked")
	var slots: Dictionary = Fm.slots(F)
	h.ok(slots.has("c"), "archers have a place in the line")


func _plain(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, "gob")
	var s := _wars(w)
	var d := _at(w, "gob_gue", c.x + 1.0, c.z)
	d.camp = c.i
	var r := _raid(c, "rwr_plain")
	r.x = c.x
	r.z = c.z + 10.0
	r.pts = [Vector2(c.x, c.z + 40.0), Vector2(c.x, c.z + 20.0), Vector2(c.x, c.z + 10.0), Vector2(c.x, c.z)]
	r.wi = 2
	s.raids.append(r)
	var band: Array = RW.materialize(w, r, "orco", 4, 8, true)
	h.eq(band.size(), 4, "a plain raid is the old band, not a siege column")
	h.ok(not bool(r.get("sg", false)), "the old spawn does not start a siege")
	RW._raid_tick(w, s, r, 0.05)
	h.eq(String(r.st), "assault", "they still rush the camp")
	h.eq(String(d.get("rwd", "")), String(r.id), "the garrison comes out")
	h.ok(not w.has_meta("sg"), "that rush never opens a siege")
	h.ok(String(w.last_msg()).find("asaltan") >= 0, "the player hears the assault")


func _band(h) -> void:
	var w = _world()
	var home := _camp(w, spot.x, spot.y + 160.0, "orco")
	home.pop = false
	var c := _camp(w, spot.x, spot.y, "gob")
	var s := _wars(w)
	var g1 := _at(w, "gob_gue", c.x + 2.0, c.z)
	var g2 := _at(w, "gob_gue", c.x - 2.0, c.z)
	g1.camp = c.i
	g2.camp = c.i
	var r := _raid(c, "rwr_sg")
	r.fr = home.i
	s.raids.append(r)
	w.spawning = true
	RW._raid_tick(w, s, r, 0.05)
	w.spawning = false
	h.ok(bool(r.get("sg", false)), "a band the player can see is a siege")
	h.ok(bool(r.phys), "the band is on the field")
	var men: Array = RW.members(w, String(r.id))
	h.ok(men.size() >= 10, "the column has a real front (%d)" % men.size())
	var spread := false
	if men.size() >= 2:
		var p0 := Vector2(men[0].pos.x, men[0].pos.z)
		var p1 := Vector2(men[1].pos.x, men[1].pos.z)
		spread = p0.distance_to(p1) > 0.6
	h.ok(spread, "they are not standing in one spot")
	var op: Dictionary = SG.st(w).ops[String(r.id)]
	h.eq(String(op.ph), "march", "they are still on the road")
	op.F.cx = float(c.x)
	op.F.cz = float(c.z)
	RW._raid_tick(w, s, r, 0.2)
	h.eq(String(op.ph), "deploy", "they form up at the gate")
	h.eq(String(r.st), "assault", "the raid is an assault once they deploy")
	h.ok(op.ram != null, "orcs bring a ram")
	var posted := false
	for e in w.ents:
		if bool(e.get("sgd", false)):
			posted = true
	h.ok(posted, "the garrison mans the wall as the army deploys")
	var heard := String(w.last_msg()).find("murallas") >= 0 or String(w.last_msg()).find("forman") >= 0
	if not heard:
		for x in s.says:
			if String(x.n).find("Formad") >= 0 or String(x.n).find("murallas") >= 0:
				heard = true
	h.ok(heard, "someone shouts the order")
	s.off = true
	w.sim(0.05)
	var steered := false
	for o in RW.members(w, String(r.id)):
		if bool(o.get("sgx", false)):
			steered = true
	h.ok(steered, "the rank takes its own step")
	var ram: Dictionary = op.ram
	var hp0: float = float(ram.hp)
	var at := Vector3(float(ram.x), Terrain.ground(float(ram.x), float(ram.z)), float(ram.z))
	Combat.melee_hit(w, {"p": at, "f": float(ram.hd), "w": "katana", "big": false, "mu": 1.0, "sd": 1})
	h.ok(float(ram.hp) < hp0, "a sword blow hits the ram")


func _gate(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x + 40.0, spot.y, "gob")
	_wars(w)
	c.alarm = 90.0
	c.gate = 1.0
	var col := {"off": false}
	c.gcols = [col]
	c.gbrk = true
	Camps.camp_vis(w, 0.05)
	h.eq(float(c.gate), 0.0, "a broken gate stays open even with the alarm up")
	h.ok(bool(col.off), "its doors are not solid")
	c.gbrk = false
	c.gate = 1.0
	col.off = false
	SG.break_gate(w, int(c.i), false)
	Camps.camp_vis(w, 0.05)
	h.ok(bool(c.get("gbrk", false)), "the ram breaks the gate")
	h.eq(float(c.gate), 0.0, "the next frame does not shut it")
	h.ok(bool(col.off), "the breach in the gate stays walkable")
	h.ok(String(w.last_msg()).find("cede") >= 0, "the player is told the gate gave way")


func _breach(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x - 40.0, spot.y, "gob")
	_wars(w)
	h.ok(SG.damage_seg(w, int(c.i), 3, 9999.0), "a stretch of wall can be brought down")
	var rec: Dictionary = w.get_meta("sg").walls[str(c.i)]
	h.ok((rec.br as Array).has(3), "the breach is recorded")
	h.ok(String(w.last_msg()).find("Brecha") >= 0, "the player hears the wall fall")


func _once(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y + 30.0, "gob")
	var s := _wars(w)
	var r := {"id": "rwr_take", "race": "orco", "fr": c.i, "to": c.i, "n": 1, "lvl": 5, "st": "assault", "phys": true}
	var man := _at(w, "orco_gue", c.x + 6.0, c.z)
	man.rwp = "rwr_take"
	man.rws = 0
	s.raids.append(r)
	RW.conquer(w, r)
	h.eq(_bonds(w, "esclavo"), 1, "one slave stays")
	h.eq(_exiles(w), 1, "one exile leaves")
	h.ok(String(w.last_msg()).find("esclavos") >= 0, "the player is told")
	SG._conquer(w, r, {"id": "rwr_take"})
	h.eq(_bonds(w, "esclavo"), 1, "a finished siege does not take a second slave")
	h.eq(_exiles(w), 1, "and does not send a second exile")


func _resolve_once(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y - 30.0, "gob")
	c.pop = false
	var s := _wars(w)
	var r := _raid(c, "rwr_far")
	r.n = 6
	s.raids.append(r)
	var a0: int = int(w.rnd.a)
	var mb = JS.mulberry(0)
	mb.a = a0
	var expect: float = mb.next()
	var res: Dictionary = RW.resolve(w, r.duplicate(true))
	h.eq(int(w.rnd.a), int(mb.a), "resolve still draws exactly one number")
	h.near(float(res.roll), expect, 1e-9, "the roll is that number")
	h.ok(w.has_meta("sg"), "the wall remembers a far raid")
	var rec: Dictionary = w.get_meta("sg").walls[str(int(c.i))]
	var mx: float = float(SG.mat(c)[1])
	var scar := false
	for v in rec.s:
		if float(v) < mx - 1.0:
			scar = true
	h.ok(scar, "one stretch of wall is scarred")
	var gmax: float = float(SG.mat(c)[2])
	h.ok(bool(c.get("gbrk", false)) or float(rec.g) < gmax - 1.0, "the gate shows the raid")


func _garrison(h) -> void:
	var w = _world()
	var away := _camp(w, spot.x + 80.0, spot.y + 80.0, "gob")
	var stay := _camp(w, spot.x - 80.0, spot.y + 80.0, "gob")
	away.towers = []
	stay.towers = []
	away.lvl = 5
	stay.lvl = 5
	var s := _wars(w)
	s.raids.append({"id": "rwr_out", "race": "gob", "fr": away.i, "to": stay.i, "st": "march", "phys": false})
	Camps.populate_camp(w, away)
	Camps.populate_camp(w, stay)
	var n_out := _camp_n(w, int(away.i))
	var n_stay := _camp_n(w, int(stay.i))
	h.eq(n_stay, 10, "a camp at peace fills its roster (%d)" % n_stay)
	h.ok(n_out < n_stay, "a camp that marched keeps a garrison (%d)" % n_out)
	h.ok(n_out >= 4, "the garrison is not a token (%d)" % n_out)
	h.ok(_king(w, int(away.i)), "the leader stays home")
	h.ok(_king(w, int(stay.i)), "so does the leader of a quiet camp")


func _home(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x + 20.0, spot.y + 20.0, "gob")
	var other := _camp(w, spot.x + 200.0, spot.y, "orco")
	other.pop = false
	var s := _wars(w)
	s.off = true
	s.raids.append({"id": "rwr_home", "race": "gob", "fr": c.i, "to": other.i, "st": "march", "phys": false})
	var g := _at(w, "gob_gue", c.x + 3.0, c.z)
	g.camp = c.i
	g.angry = 0.0
	g.aw = 0.0
	g.aws = 0
	c.alarm = 0.0
	w.sim(0.05)
	h.ok(g.has("sgh"), "while the band is away a calm man holds the camp")
	h.eq(int(g.sgh), int(c.i), "he is posted at his own camp")
	h.eq(String(g.get("rwd", "")), "sgh", "he is not dragged into the raid")


func _save(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y + 50.0, "orco")
	_wars(w)
	h.ok(Save.save(w, PATH), "save writes")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	h.ok(raw is Dictionary and not raw.has("sg"), "an untouched wall is not a save section")
	SG.damage_seg(w, int(c.i), 4, 80.0)
	var hp: float = SG.seg_hp(w, int(c.i), 4)
	h.ok(Save.save(w, PATH), "a scarred wall saves")
	raw = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	h.ok(raw is Dictionary and raw.has("sg"), "the scar is its own section")
	var w2 = _world()
	var c2 := _camp(w2, spot.x, spot.y + 50.0, "orco")
	_wars(w2)
	h.ok(Save.load_game(w2, PATH), "load applies sg")
	h.near(SG.seg_hp(w2, int(c2.i), 4), hp, 0.2, "the same stretch is still damaged")
	raw.erase("sg")
	var f := FileAccess.open(PATH_OLD, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var w3 = _world()
	var c3 := _camp(w3, spot.x, spot.y + 50.0, "orco")
	_wars(w3)
	SG.damage_seg(w3, int(c3.i), 2, 40.0)
	var keep: float = SG.seg_hp(w3, int(c3.i), 2)
	h.ok(Save.load_game(w3, PATH_OLD), "a save with no sg still loads")
	h.near(SG.seg_hp(w3, int(c3.i), 2), keep, 0.05, "a missing sg does not heal the wall")


func _net(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x - 20.0, spot.y - 20.0, "enano")
	_wars(w)
	SG.damage_seg(w, int(c.i), 5, 100.0)
	var hp: float = SG.seg_hp(w, int(c.i), 5)
	var snap: Dictionary = SG.snapshot(w)
	h.eq(String(snap.get("t", "")), "sg", "the snapshot is a siege message")
	var w2 = _world()
	var c2 := _camp(w2, c.x, c.z, "enano")
	_wars(w2)
	SG.on_msg(w2, snap, "host", null)
	h.near(SG.seg_hp(w2, int(c2.i), 5), hp, 1.5, "a client sees the damaged wall")


func _world():
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w._camps = null
	w.day_t = 0.5
	w.T = 5.0
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	return w


func _camp(w, x: float, z: float, civ: String) -> Dictionary:
	var c := {"i": w.camps.size(), "civ": civ, "art": "el", "n": "Campamento de prueba", "R": 18.0, "ga": 0.0,
		"alarm": 0.0, "seen": 0.0, "pop": true, "king_out": false, "cd": 0.0, "rt": 0.0, "gate": 0.0, "gcols": [],
		"lvl": 5, "x": x, "z": z, "h": Terrain.ground(x, z), "hall": {"x": x, "z": z}, "towers": [],
		"gate_pos": {"x": x, "z": z + 14.0}, "cleared": false, "lead_dead": false}
	w.camps.append(c)
	return c


func _wars(w) -> Dictionary:
	var own: Array = []
	var gs: Array = []
	var clr: Array = []
	for c in w.camps:
		var civ := String(c.get("civ", ""))
		own.append(civ if civ != "" else "gob")
		gs.append(1.0)
		clr.append(false)
	var s := {"own": own, "gs": gs, "home": {}, "lost": {}, "raid_cd": {}, "raids": [], "pat": {}, "ally": {},
		"news": [], "says": [], "nid": 4, "rev": 0, "clr": clr, "kills": {}, "fail": 0, "busy": false, "off": false}
	w.set_meta("rw", s)
	return s


func _raid(c: Dictionary, id: String) -> Dictionary:
	var x := float(c.x)
	var z := float(c.z)
	var b := Vector2(x, z + 80.0)
	return {"id": id, "race": "orco", "fr": int(c.i), "to": int(c.i), "n": 4, "n0": 4, "lvl": 8,
		"pts": [Vector2(x, z + 140.0), Vector2(x, z + 120.0), b, Vector2(x, z)], "wi": 2,
		"x": b.x, "z": b.y, "phys": false, "st": "march", "hd": 0.0, "lx": b.x, "lz": b.y,
		"t0": 0.0, "fight": -99.0, "ret": false, "con": null}


func _at(w, kind: String, x: float, z: float) -> Dictionary:
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.angry = 0.0
	o.aw = 0.0
	o.aws = 0
	return o


func _bonds(w, bond: String) -> int:
	var n := 0
	for e in w.ents:
		if not e.gone and String(e.get("bond", "")) == bond:
			n += 1
	return n


func _exiles(w) -> int:
	var n := 0
	for e in w.ents:
		if not e.gone and String(e.get("exile", "")) != "":
			n += 1
	return n


func _camp_n(w, i: int) -> int:
	var n := 0
	for e in w.ents:
		if not e.gone and e.get("camp") != null and int(e.camp) == i:
			n += 1
	return n


func _king(w, i: int) -> bool:
	for e in w.ents:
		if not e.gone and e.get("camp") != null and int(e.camp) == i and bool(e.get("king", false)):
			return true
	return false


func _flat(min_d: float) -> Vector2:
	for i in 4000:
		var a := i * 0.37
		var r := min_d + i * 0.35
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 80 or absf(z) > Terrain.HALF - 80:
			continue
		if Terrain.biome(x, z) != "pradera" or Terrain.slope_at(x, z) > 0.2 or Terrain.ground(x, z) < 1.0:
			continue
		var ok := true
		for k in 8:
			var px := x + sin(k * 0.785) * 24.0
			var pz := z + cos(k * 0.785) * 24.0
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0:
				ok = false
		if ok:
			return Vector2(x, z)
	return Vector2.INF


func _cleanup() -> void:
	for p in [PATH, PATH_OLD]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
