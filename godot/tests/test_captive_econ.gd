## Camps take other races when they outnumber them or find someone alone, walk them home in a chain,
## and set them to work. Stalls buy and sell that stock. A save without "ce" still loads.
## Humanoids are not left in the cell (captive_econ.gd). The player and wild animals still are.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Capture := preload("res://scripts/sim/capture.gd")
const CE := preload("res://scripts/sim/captive_econ.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Civs := preload("res://scripts/sim/civs.gd")

const PATH := "user://test_captive_econ.json"
const PATH_OLD := "user://test_captive_econ_old.json"

var spot := Vector2.INF


func run(h) -> void:
	spot = _flat(80)
	h.ok(spot != Vector2.INF, "found a flat spot")
	if spot == Vector2.INF:
		h.finished = true
		return
	_lone(h)
	_refuses(h)
	_chain(h)
	_work(h)
	_market(h)
	_panel(h)
	_save(h)
	_still_jailed(h)
	for p in [PATH, PATH_OLD]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	h.finished = true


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
			var px := x + sin(k * 0.785) * 24
			var pz := z + cos(k * 0.785) * 24
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0:
				ok = false
		if ok:
			return Vector2(x, z)
	return Vector2.INF


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w._camps = null
	w.day_t = 0.5
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.inv.moneda = 0
	return w


func _camp(w, x: float, z: float) -> Dictionary:
	var c := {"i": w.camps.size(), "civ": "orco", "art": "el", "n": "Campamento de prueba", "R": 18.0, "ga": 0.0,
		"alarm": 0.0, "seen": 0.0, "pop": true, "king_out": false, "cd": 0.0, "rt": 0.0, "gate": 0.0, "gcols": [],
		"lvl": 5, "x": x, "z": z, "h": Terrain.ground(x, z), "hall": {"x": x, "z": z}, "towers": [],
		"gate_pos": {"x": x + 14.0, "z": z}, "cleared": false}
	w.camps.append(c)
	return c


func _at(w, kind: String, x: float, z: float) -> Dictionary:
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.angry = 0.0
	o.aw = 0.0
	o.aws = 0
	return o


func _orc(w, c: Dictionary, x: float, z: float) -> Dictionary:
	var o := _at(w, "orco", x, z)
	o.camp = c.i
	o.home = {"x": x, "z": z}
	return o


## One goblin alone, two orcs at home: the camp takes them. world.sim runs the scan.
func _lone(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y)
	w.set_meta("rw", {"own": ["orco"], "gs": [1.0], "home": {}, "lost": {}, "raid_cd": {}, "raids": [], "pat": {},
		"ally": {}, "news": [], "says": [], "nid": 0, "rev": 0, "clr": [false], "kills": {}, "fail": 0, "busy": false, "off": true})
	var ox: float = c.x + 2.0
	var oz: float = c.z
	var a := _orc(w, c, ox, oz)
	_orc(w, c, ox, oz + 2.0)
	var g := _at(w, "gob_gue", c.x + 12.0, c.z)
	w.sim(0.5)
	var r = Capture.rec_of(w, String(g.id))
	h.ok(r != null and String(r.st) == "drag", "a lone goblin is dragged home")
	var took := false
	for e in w.ents:
		var cy = e.get("carry", null)
		if cy != null and str(cy) == str(g.id):
			took = true
	h.ok(took, "an orc of the camp carries them")
	h.eq(str(g.get("cap", "")), "ko", "the captive is asleep, not fighting")
	h.ok(str(a.get("carry", "")) == str(g.id) or took, "the drag has a carrier")


## A fight, a shut gate, a bigger band, a patrol and a conquest slave are left alone.
func _refuses(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y)
	_orc(w, c, c.x + 2.0, c.z)
	_orc(w, c, c.x + 2.0, c.z + 2.0)
	var angry := _at(w, "gob_gue", c.x + 12.0, c.z)
	angry.angry = 5.0
	h.ok(not CE.consider(w), "someone already fighting is not taken")
	h.eq(str(angry.get("cap", "")), "", "the angry goblin stays free")
	c.alarm = 40.0
	var quiet := _at(w, "gob_gue", c.x + 10.0, c.z + 4.0)
	h.ok(not CE.consider(w), "a camp under alarm does not go slaving")
	h.eq(str(quiet.get("cap", "")), "", "alarm: the goblin stays free")
	c.alarm = 0.0
	quiet.rwp = "p"
	h.ok(not CE.consider(w), "a patrol member is not taken")
	quiet.erase("rwp")
	quiet.bond = "esclavo"
	quiet.bond_race = "gob"
	h.ok(not CE.consider(w), "a conquest slave is not taken again")
	Mobs.remove_ent(w, quiet)
	Mobs.remove_ent(w, angry)
	# one orc against three goblins standing together
	var w2 = _world()
	var c2 := _camp(w2, spot.x, spot.y)
	_orc(w2, c2, c2.x + 1.0, c2.z)
	for i in 3:
		_at(w2, "gob_gue", c2.x + 12.0, c2.z + float(i) * 3.0)
	h.ok(not CE.consider(w2), "three together are not taken by one orc")


## Two goblins, three orcs: a chain. At the cell both become workers.
func _chain(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y)
	var ox: float = c.x + 2.0
	# two captives need twice that many fighters
	_orc(w, c, ox, c.z)
	_orc(w, c, ox, c.z + 2.0)
	_orc(w, c, ox, c.z + 4.0)
	var carrier := _orc(w, c, ox + 1.0, c.z)
	var g1 := _at(w, "gob_gue", c.x + 12.0, c.z)
	var g2 := _at(w, "gob_gue", c.x + 12.0, c.z + 5.0)
	h.ok(CE.consider(w), "the camp starts a chain")
	var r1 = Capture.rec_of(w, String(g1.id))
	var r2 = Capture.rec_of(w, String(g2.id))
	h.ok(r1 != null and String(r1.st) == "drag", "the nearer goblin is the lead")
	h.ok(r2 != null and String(r2.st) == "line" and bool(r2.line), "the second walks in the line")
	h.eq(str(r2.get("link", "")), str(g1.id), "the line links to the person ahead")
	h.eq(str(carrier.get("carry", "")), str(g1.id), "one orc carries the lead")
	Capture.tick(w, 0.05)
	var gap: float = JS.hypot(g2.pos.x - g1.pos.x, g2.pos.z - g1.pos.z)
	h.near(gap, CE.GAP, 0.05, "the line keeps its gap")
	var home = Capture.home_for(w, carrier)
	var cell := Capture.cell_for(w, home)
	carrier.pos = Vector3(float(cell.x), float(cell.y), float(cell.z))
	Capture.tick(w, 0.05)
	h.eq(String(g1.bond), "peon", "the lead becomes a worker")
	h.eq(String(g2.bond), "peon", "the follower becomes a worker in the same tick")
	h.eq(String(g1.cap), "", "the lead is not left in the cell")
	h.eq(String(g2.cap), "", "the follower is not left in the cell")
	h.eq(String(cell.occ), "", "the cell is empty")
	h.ok(CE.JOBS.has(String(g1.bond_job)) and CE.JOBS.has(String(g2.bond_job)), "each worker has a job")
	h.eq(String(g1.bond_race), "gob", "the worker keeps their race")
	h.ok(w.msgs.has("Traen encadenado a un goblin. Servirá en el campamento."), "the player hears they were brought in")
	h.ok(not RW._target_ok(g1), "the new garrison does not fight its workers")
	var wish: Array = CE.steer(w, g1, 0.05)
	h.eq(wish.size(), 5, "a worker still returns a steer")
	h.eq(wish[3], null, "a worker has no target")


func _work(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y)
	var o := _at(w, "gob_gue", c.x, c.z)
	o.bond = "peon"
	o.bond_race = "gob"
	o.bond_job = "mina"
	o.camp = c.i
	o.home = {"x": c.x, "z": c.z}
	o.pos = Vector3(c.x + 8.0, Terrain.ground(c.x + 8.0, c.z), c.z)
	CE.steer(w, o, 5.1)
	h.ok(int(o.get("stones", 0)) >= 1, "a miner piles stone")
	h.eq(int(o.pose), 1, "a miner swings")
	var saw := false
	for e in w.events:
		if String(e.get("k", "")) == "floater" and String(e.get("n", "")) == "+ piedra":
			saw = true
	h.ok(saw, "the mine shows + piedra")
	o.bond_job = "obra"
	o.built = false
	o.work_t = 0.0
	o.pos = Vector3(c.x + 4.0, Terrain.ground(c.x + 4.0, c.z + 4.0), c.z + 4.0)
	var n0: int = w.msgs.size()
	CE.steer(w, o, 8.1)
	h.ok(w.msgs.size() == n0 + 1 and String(w.msgs[-1]) == "Los esclavos levantan un puesto de trabajo.", "builders raise a post")
	CE.steer(w, o, 8.1)
	h.eq(w.msgs.size(), n0 + 1, "the build line is said once")
	o.bond_job = "acarreo"
	o.haul = false
	o.pos = Vector3(c.x, Terrain.ground(c.x, c.z), c.z)
	CE.steer(w, o, 0.1)
	h.eq(bool(o.haul), true, "a hauler who reached the hall turns back toward the gate")
	var back: Array = CE.steer(w, o, 0.1)
	h.ok(float(back[2]) > 0.0, "the hauler walks the other way")
	o.master = "me"
	w.P.pos = Vector3(c.x + 10.0, w.P.pos.y, c.z)
	var fol: Array = CE.steer(w, o, 0.1)
	h.ok(float(fol[2]) > 0.0, "a bought worker follows the player")
	h.eq(fol[3], null, "a bought worker still does not fight")


func _market(h) -> void:
	var w = _world()
	var mer := {"race": "orco", "n": "Prueba, mercader", "x": w.P.pos.x, "z": w.P.pos.z, "y": w.P.pos.y,
		"stock": [], "captives": ["elfo"], "market": 0, "i": 0}
	w.set_meta("markets", [{"i": 0, "n": "Mercado", "R": 18.0, "mer": [mer]}])
	w.set_meta("trade_m", mer)
	w.P.inv.moneda = 10
	h.ok(not CE.buy(w), "too poor to buy a captive")
	h.eq(w.last_msg(), "No tienes monedas suficientes para un cautivo.", "poor message")
	h.eq(mer.captives.size(), 1, "the stock stays")
	w.P.inv.moneda = 100
	h.ok(CE.buy(w), "buy a captive")
	h.eq(int(w.P.inv.moneda), 20, "100 − 80")
	h.eq(mer.captives.size(), 0, "the stall gives up that race")
	h.eq(w.last_msg(), "Compras un cautivo por 80 monedas.", "buy message")
	var bought = CE.peon_near(w, 8.0)
	h.ok(bought != null and String(bought.bond) == "peon" and String(bought.master) == "me", "the bought one follows you")
	h.eq(String(bought.bond_race), "elfo", "bought race")
	h.eq(String(bought.bond_job), "acarreo", "a bought worker hauls")
	h.ok(CE.sell(w), "sell them back")
	h.eq(int(w.P.inv.moneda), 52, "20 + 32")
	h.eq(w.last_msg(), "Vendes al cautivo por 32 monedas.", "sell message")
	h.eq(mer.captives, ["elfo"], "the race is back on the stall")
	h.eq(CE.peon_near(w, 8.0), null, "the sold worker is gone")


func _panel(h) -> void:
	var w = _world()
	var mer := {"race": "orco", "n": "Prueba, mercader", "x": w.P.pos.x, "z": w.P.pos.z, "y": w.P.pos.y,
		"stock": [], "captives": ["gob"], "market": 0, "i": 0}
	w.set_meta("markets", [{"i": 0, "n": "Mercado", "R": 18.0, "mer": [mer]}])
	w.set_meta("trade_m", mer)
	w.set_meta("iv_tab", "trade")
	w.P.inv.moneda = 200
	var ui = load("res://scripts/game/ui_inv.gd").new()
	h.tree.root.add_child(ui)
	ui.refresh_inv(w)
	var b = ui.find_child("buy_captive", true, false)
	h.ok(b != null and not b.disabled, "the stall shows Comprar cautivo")
	if b != null:
		b.pressed.emit()
	h.eq(int(w.P.inv.moneda), 120, "the button buys")
	h.eq(w.last_msg(), "Compras un cautivo por 80 monedas.", "the button says so")
	var s = ui.find_child("sell_captive", true, false)
	h.ok(s != null, "the stall shows Vender cautivo when one is with you")
	ui.queue_free()


func _save(h) -> void:
	var w = _world()
	var mer := {"race": "enano", "n": "Prueba, mercader", "x": 0.0, "z": 0.0, "y": 0.0, "stock": {},
		"captives": ["gob", "orco", "no-es-raza"], "market": 0, "i": 0}
	w.set_meta("markets", [{"i": 0, "n": "Mercado", "R": 18.0, "mer": [mer]}])
	h.ok(Save.save(w, PATH), "save writes")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	h.ok(raw is Dictionary and raw.has("ce"), "the stock is a save section")
	h.eq(raw.ce.caps, ["gob", "orco"], "unknown races are dropped, and only races are stored")
	var w2 = _world()
	var mer2 := {"race": "enano", "n": "Prueba, mercader", "x": 0.0, "z": 0.0, "y": 0.0, "stock": {}, "captives": [], "market": 0, "i": 0}
	w2.set_meta("markets", [{"i": 0, "n": "Mercado", "R": 18.0, "mer": [mer2]}])
	h.ok(Save.load_game(w2, PATH), "load applies ce")
	h.eq(mer2.captives, ["gob", "orco"], "the first stall receives the stock")
	raw.erase("ce")
	var f := FileAccess.open(PATH_OLD, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var w3 = _world()
	var mer3 := {"race": "enano", "n": "Prueba, mercader", "x": 0.0, "z": 0.0, "y": 0.0, "stock": {}, "captives": ["elfo"], "market": 0, "i": 0}
	w3.set_meta("markets", [{"i": 0, "n": "Mercado", "R": 18.0, "mer": [mer3]}])
	h.ok(Save.load_game(w3, PATH_OLD), "a save with no ce still loads")
	h.eq(mer3.captives, ["elfo"], "a missing ce does not wipe the stall")


## The player and a caged wolf stay on the old jail path.
func _still_jailed(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x + 30.0, spot.y)
	var o := _orc(w, c, c.x, c.z)
	var home = Capture.home_for(w, o)
	var cell := Capture.cell_for(w, home)
	var rp := Capture.knock_out(w, "p", "me", null, home, 25.0)
	Capture.jail(w, rp, cell)
	h.eq(String(w.P.cap), "jail", "the player still wakes in the cell")
	h.eq(String(cell.occ), "me", "the player's cell stays shut on them")
	var w2 = _world()
	var c2 := _camp(w2, spot.x + 30.0, spot.y + 30.0)
	var o2 := _orc(w2, c2, c2.x, c2.z)
	var wolf := _at(w2, "lobo", c2.x + 3.0, c2.z)
	var home2 = Capture.home_for(w2, o2)
	var cell2 := Capture.cell_for(w2, home2)
	var rm := Capture.knock_out(w2, "m", String(wolf.id), null, home2, 25.0)
	Capture.jail(w2, rm, cell2)
	h.eq(String(wolf.cap), "jail", "a wolf is still caged")
	h.eq(String(wolf.get("bond", "")), "", "a wolf is not a worker")
