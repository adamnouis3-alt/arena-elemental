## Saves (mundo.html ~2275-2300): save → new World → load restores every saved field; load-time
## validation (bounds, clamps, eq migration, kit, expired chests, pets filter, quest contract filter);
## autosave every 5 s once started. Positions are Vector3 (float32): compared with 1e-4.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Save := preload("res://scripts/sim/save_game.gd")

const PATH := "user://test_save_rt.json"
const PATH2 := "user://test_save_val.json"


func run(h) -> void:
	round_trip(h)
	validation(h)
	autosave(h)
	for p in [PATH, PATH2]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	h.ok(not FileAccess.file_exists(PATH) and not FileAccess.file_exists(PATH2), "test save files deleted")
	h.finished = true


func round_trip(h) -> void:
	var w = World.new()
	var P = w.P
	P.pos = Vector3(40.126, 9.0, -55.334)
	P.yaw = 1.2345
	P.inv.madera = 17
	P.inv.oro = 3
	P.inv.h_fuego = 2
	P.lvl = 12
	P.xp = 345
	P.bonus = {"hp": 20, "pet": 1, "fly": 2}
	P.hp = 150.4
	P.mp = 80.6
	P.food = 55.5
	P.water = 44.4
	P.eq = {"arma": "espada", "baculo": "cetro", "armadura": "armcuero", "botas": "botas"}
	P.hand = "baculo"
	P.fus = {"espada": {"e": "fuego", "r": 4, "lv": 3}}
	P.pets = [{"id": "e7", "kind": "lobo"}, {"id": "e9", "kind": "jabali"}]
	P.q = {"i": 3, "n": 2, "done": false, "c": null}
	var fut := Save.now_ms() + 600000.0
	P.chest = {2: fut}
	P.spawn = [10.0, 3.5, -4.0]
	w.day_t = 0.61237
	h.ok(Save.save(w, PATH), "save() wrote the file")
	h.ok(FileAccess.file_exists(PATH), "file exists at the test path")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	h.eq(raw.kit, 1.0, "kit:1 saved")
	h.eq(raw.pos, [40.13, 9.0, -55.33], "pos r3 (2 decimals)")
	h.eq(raw.yaw, 1.23, "yaw toFixed(2)")
	h.eq(raw.hp, 150.0, "hp Math.round")
	h.eq(raw.mp, 81.0, "mp Math.round")
	h.eq(raw.food, 56.0, "food Math.round")
	h.eq(raw.dayT, 0.6124, "dayT toFixed(4)")
	h.eq(raw.builds, [], "builds [] (no building system / no old builds)")
	for k in ["pos", "yaw", "inv", "hp", "mp", "food", "water", "spawn", "dayT", "builds", "lvl", "xp", "pets", "bonus", "eq", "q", "chest", "hand", "kit", "fus"]:
		h.ok(raw.has(k), "save has field " + k)
	# the reference's 20 fields + sections added by this port (skills, builders, attributes/class, dungeons,
	# race wars, recruits): nothing else sneaks into the save
	var extra := ["sk", "bld", "at", "cls", "dng", "rw", "rec", "life", "spl", "nuc"] # spl / nuc: grimoire.gd
	var unknown: Array = raw.keys().filter(func(k): return not extra.has(k) and not ["pos", "yaw", "inv", "hp", "mp", "food", "water", "spawn", "dayT", "builds", "lvl", "xp", "pets", "bonus", "eq", "q", "chest", "hand", "kit", "fus"].has(k))
	h.eq(unknown, [], "the reference's 20 fields + %s" % ", ".join(extra))

	var w2 = World.new()
	h.ok(Save.load_game(w2, PATH), "load_game applied the save")
	var Q = w2.P
	h.near(Q.pos.x, 40.13, 1e-4, "pos.x")
	h.near(Q.pos.z, -55.33, 1e-4, "pos.z")
	h.near(Q.pos.y, w2.ground_at(40.13, -55.33, 10.0), 1e-4, "pos.y = groundAt(x,z,y+1)")
	h.near(Q.yaw, 1.23, 1e-9, "yaw")
	h.near(Q.face, 1.23, 1e-9, "face = yaw")
	h.eq(Q.inv.madera, 17, "inv madera (int)")
	h.eq(Q.inv.oro, 3, "inv oro")
	h.eq(Q.inv.h_fuego, 2, "inv h_fuego")
	h.eq(Q.inv.katana, 0, "inv katana unchanged (kit:1)")
	h.eq(Q.lvl, 12, "lvl")
	h.eq(Q.xp, 345, "xp")
	h.eq(Q.bonus, {"hp": 20, "pet": 1, "fly": 2}, "bonus")
	h.near(Q.hp, 150.0, 1e-9, "hp")
	h.near(Q.mp, 81.0, 1e-9, "mp")
	h.near(Q.food, 56.0, 1e-9, "food")
	h.near(Q.water, 44.0, 1e-9, "water")
	h.eq(Q.eq, {"arma": "espada", "baculo": "cetro", "armadura": "armcuero", "botas": "botas", "yelmo": null, "hombreras": null, "brazales": null, "guantes": null, "quijotes": null, "grebas": null}, "eq (las ranuras de armadura nuevas quedan vacías)")
	h.eq(Q.hand, "baculo", "hand")
	h.eq(Q.fus, {"espada": {"e": "fuego", "r": 4, "lv": 3}}, "fus")
	h.eq(Q.pets, [{"id": "e7", "kind": "lobo"}, {"id": "e9", "kind": "jabali"}], "pets")
	h.eq(Q.q, {"i": 3, "n": 2, "done": false, "c": null}, "q")
	h.ok(Q.chest.has(2) and absf(float(Q.chest[2]) - fut) < 1.0, "chest timer restored with int key")
	h.eq(Q.spawn, [10.0, 3.5, -4.0], "spawn")
	h.near(w2.day_t, 0.6124, 1e-9, "dayT")

	# quest hunting contract survives (type kill + rew), with int fields
	P.q = {"i": 8, "n": 1, "done": false, "c": {"t": "Contrato de caza", "d": "x", "type": "kill", "arg": ["lobo"], "n": 5, "xp": 245, "rew": {"oro": 1, "cristal": 2}}}
	Save.save(w, PATH)
	var w3 = World.new()
	Save.load_game(w3, PATH)
	h.eq(w3.P.q.c.n, 5, "contract n int")
	h.eq(w3.P.q.c.xp, 245, "contract xp int")
	h.eq(w3.P.q.c.rew.cristal, 2, "contract rew int")
	h.eq(w3.P.q.c.arg, ["lobo"], "contract arg")


func _write(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func validation(h) -> void:
	var w0 = World.new()
	h.ok(not Save.load_game(w0, "user://test_save_missing.json"), "missing file → false")
	h.near(w0.P.pos.z, 8.0, 1e-9, "missing file leaves P.pos")
	var past := Save.now_ms() - 1000.0
	var fut := Save.now_ms() + 100000.0
	_write(PATH2, {
		"pos": [400, 5, 0], "yaw": "x", "inv": {"madera": -4, "piedra": 3.9},
		"lvl": 500, "xp": -3, "bonus": {"hp": -5, "pet": 2.7},
		"eq": {"arma": "cetro", "baculo": "aprendiz", "armadura": "katana", "botas": "nope"},
		"hand": "otro", "fus": {"katana": {"e": "fuego", "r": 9, "lv": 0}, "madera": {"e": "fuego", "r": 1, "lv": 1}, "daga": {"e": "agua", "r": 1, "lv": 1}},
		"q": {"i": 99, "n": -1, "done": 1, "c": {"type": "gather", "rew": {}}},
		"chest": {"0": past, "1": fut, "3": "x"},
		"pets": [{"id": "a", "kind": "lobo"}, {"id": 3, "kind": "lobo"}, {"id": "b", "kind": "goblin"}, {"id": "c", "kind": "oso"}, {"id": "d", "kind": "ciervo"}, {"id": "e", "kind": "jabali"}, {"id": "f", "kind": "lobo"}],
		"hp": 5, "mp": 9999, "food": -3, "water": 50, "dayT": 0.9,
	})
	var w = World.new()
	h.ok(Save.load_game(w, PATH2), "validation save loaded")
	var P = w.P
	h.near(P.pos.x, 0.0, 1e-9, "pos out of bounds (|x| ≥ HALF-10) ignored")
	h.eq(P.yaw, 0.0, "non-number yaw → 0")
	h.eq(P.inv.madera, 0, "inv clamped ≥ 0")
	h.eq(P.inv.piedra, 3, "inv |0")
	h.eq(P.lvl, 200, "lvl clamp 200")
	h.eq(P.xp, 0, "xp ≥ 0")
	h.eq(P.bonus, {"hp": 0, "pet": 2, "fly": 0}, "bonus sanitised")
	# staff in arma: baculo already set → cetro back to inventory, arma null; then no kit → katana kit + aprendiz to inv
	h.eq(P.inv.cetro, 1, "staff in weapon slot returned to inventory")
	h.eq(P.eq.arma, "katana", "no kit → katana equipped")
	h.eq(P.eq.baculo, "aprendiz", "baculo kept")
	h.eq(P.inv.aprendiz, 1, "no kit with baculo set → +1 aprendiz")
	h.eq(P.eq.armadura, null, "wrong-slot item dropped")
	h.eq(P.eq.botas, null, "unknown item dropped")
	h.eq(P.hand, "arma", "invalid hand ignored")
	h.eq(P.fus, {"katana": {"e": "fuego", "r": 5, "lv": 1}}, "fus clamped, non-EQUIP / unknown element dropped")
	h.eq(P.q, {"i": Ref_quests(), "n": 0, "done": true, "c": null}, "q clamped, non-kill contract dropped")
	h.ok(not P.chest.has(0) and P.chest.has(1) and not P.chest.has(3), "expired / non-number chest timers dropped")
	var ids: Array = P.pets.map(func(p): return p.id)
	h.eq(ids, ["a", "c", "d", "e"], "pets filtered (TAME kind, string id) and sliced to 4")
	h.near(P.hp, 30.0, 1e-9, "hp min 30")
	h.near(P.mp, P.mmp(), 1e-9, "mp max MMP")
	h.near(P.food, 0.0, 1e-9, "food min 0")
	h.near(w.day_t, 0.9, 1e-9, "dayT")

	# a save without kit and with an empty arma gets the katana kit
	_write(PATH2, {"eq": {"arma": null, "baculo": null}})
	var w2 = World.new()
	Save.load_game(w2, PATH2)
	h.eq(w2.P.eq.arma, "katana", "kit: katana")
	h.eq(w2.P.eq.baculo, "aprendiz", "kit: aprendiz")
	h.eq(w2.P.inv.katana, 0, "kit: no extra katana")
	# staff in arma with empty baculo → moved to baculo
	_write(PATH2, {"eq": {"arma": "astral", "baculo": null}, "kit": 1})
	var w3 = World.new()
	Save.load_game(w3, PATH2)
	h.eq(w3.P.eq.baculo, "astral", "staff moved to baculo slot")
	h.eq(w3.P.eq.arma, null, "arma emptied (kit:1, no katana added)")
	# old builds are carried over when nothing replaces them
	_write(PATH2, {"builds": [{"id": "b1", "type": "muro", "x": 1, "y": 2, "z": 3, "r": 0}], "spawn": [1, 2, 3]})
	var w4 = World.new()
	Save.save(w4, PATH2)
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH2))
	if not ResourceLoader.exists(Save.BUILDING):
		h.eq(raw.builds.size(), 1, "old builds kept when building.gd is absent")
	else:
		h.eq(raw.builds, [], "solo host: builds = current pieces (building.gd), old builds replaced")
	h.eq(raw.spawn, null, "spawn = P.spawn (solo host overwrites old.spawn)")
	# chest expiry uses the same clock override as interact.gd (w meta now_ms)
	_write(PATH2, {"chest": {"4": 5000.0, "5": 20000.0}})
	var w5 = World.new()
	w5.set_meta("now_ms", 10000.0)
	Save.load_game(w5, PATH2)
	h.ok(not w5.P.chest.has(4) and w5.P.chest.has(5), "chest expiry vs now_ms override")
	builds(h)


func builds(h) -> void:
	if not ResourceLoader.exists(Save.BUILDING):
		h.ok(true, "building.gd absent: builds round-trip skipped")
		return
	var B = load(Save.BUILDING)
	var w = World.new()
	B.add_piece(w, {"id": "b1", "type": "suelo", "x": 3.0, "y": 2.5, "z": 4.0, "r": 1})
	B.add_piece(w, {"id": "b2", "type": "hoguera", "x": -6.123, "y": 2.0, "z": 9.0, "r": 0})
	h.ok(Save.save(w, PATH2), "save with builds")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH2))
	h.eq(raw.builds.size(), 2, "2 builds saved")
	var w2 = World.new()
	Save.load_game(w2, PATH2)
	var ps: Dictionary = B.pieces(w2)
	h.eq(ps.size(), 2, "2 pieces restored")
	h.ok(ps.has("b1") and ps.b1.type == "suelo" and ps.b1.r == 1 and ps.b1.x == 3.0, "suelo restored (type, r, x)")
	h.ok(ps.has("b2") and ps.b2.x == -6.12, "hoguera restored with toFixed(2) x")
	h.eq(w2.fires.size(), 1, "restored hoguera is a fire")
	h.eq(B.serialize(w2), B.serialize(w), "builds identical after round trip (serialize)")


func Ref_quests() -> int:
	return preload("res://scripts/data/ref_data.gd").t("QUESTS").size()


func autosave(h) -> void:
	var w = World.new()
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var saved := 0
	for i in 299: # 4.983 s
		if Save.autosave_tick(w, 1.0 / 60.0, true, PATH):
			saved += 1
	h.eq(saved, 0, "no autosave before 5 s")
	h.ok(not FileAccess.file_exists(PATH), "no file before 5 s")
	for i in 2:
		if Save.autosave_tick(w, 1.0 / 60.0, true, PATH):
			saved += 1
	h.eq(saved, 1, "autosave at 5 s")
	h.ok(FileAccess.file_exists(PATH), "autosave wrote the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var n := 0
	for i in 600:
		if Save.autosave_tick(w, 1.0 / 60.0, false, PATH):
			n += 1
	h.eq(n, 0, "no autosave before the game started")
	h.ok(not FileAccess.file_exists(PATH), "nothing written while not started")
