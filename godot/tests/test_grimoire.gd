## Grimorio (grimoire.gd): hechizos que se aprenden con tomos, báculos con núcleos de elemento y huecos por
## rareza, botín de magia; envainar con Z (sheath.gd); cinemáticas de combate (game/combat_cine.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Grim := preload("res://scripts/sim/grimoire.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const Magic := preload("res://scripts/data/magic_data.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Sheath := preload("res://scripts/sim/sheath.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")

const DT := 1.0 / 60.0


func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	w.P.adm.noai = true
	return w


func run(h) -> void:
	_data(h)
	_start_kit(h)
	_cast_rules(h)
	_learn(h)
	_socket(h)
	_cycle(h)
	_drops(h)
	_save(h)
	_sheath(h)
	_cine(h)
	h.finished = true


func _data(h) -> void:
	var IT: Dictionary = Ref.t("ITEMS")
	var n := 0
	for e in Magic.ELEMS:
		for t in 4:
			if IT.has(Grim.tome_id(e, t)) and Ref.t("USE").has(Grim.tome_id(e, t)):
				n += 1
	h.eq(n, 32, "32 tomos (8 elementos × bola, poderoso, ulti, escudo)")
	h.ok(Magic.ELEMS.all(func(e): return IT.has(Grim.core_id(e))), "un núcleo por elemento")
	h.ok(IT.has("eviento") and IT.has("etierra") and IT.has("eluz"), "esencias nuevas de viento, tierra y luz")
	h.ok(Ref.t("STF").has("baculo_glicinia") and Ref.t("STF").has("baculo_abismo"), "báculos épico y mítico")
	var R: Array = Ref.t("RECIPES")
	var bola = R.filter(func(r): return r.k == "tomo_luz_bola")
	h.ok(bola.size() == 1 and bola[0].st == "arcana" and bola[0].need.has("eluz"), "tomo de bola: mesa arcana con su esencia")
	var ulti = R.filter(func(r): return r.k == "tomo_fuego_ulti")
	h.ok(ulti.size() == 1 and Grim.TROPHIES.any(func(k): return ulti[0].need.has(k)), "tomo de ulti: pide un trofeo de jefe")
	h.ok(not R.any(func(r): return r.k == "baculo_abismo"), "el báculo mítico no se fabrica")
	h.eq(Grim.slots_of("aprendiz"), 1, "aprendiz: 1 hueco")
	h.eq(Grim.slots_of("astral"), 3, "astral: 3 huecos")
	h.eq(Grim.slots_of("baculo_abismo"), 4, "abismo: 4 huecos")
	h.eq(Inv.rar("baculo_abismo"), 5, "abismo: mítico")


func _start_kit(h) -> void:
	var P = fresh().P
	h.ok(Grim.knows(P, "fuego", 0), "de primeras: Bola de fuego")
	h.ok(not Grim.knows(P, "fuego", 1) and not Grim.knows(P, "rayo", 0), "de primeras: nada más")
	h.eq(Grim.cores_of(P), ["fuego"], "báculo de aprendiz con núcleo de fuego")


func _cast_rules(h) -> void:
	var w = fresh()
	var P = w.P
	P.hand = "baculo"
	Spells.cast(w, Magic.BOLA)
	h.eq(P.mp, 90.0, "Bola de fuego: se lanza")
	sim_n(w, 30)
	P.mp = 100.0
	P.cd = {}
	Spells.cast(w, Magic.PODEROSO)
	h.ok(P.chan == null and P.mp == 100.0, "Dragón de fuego sin tomo: no")
	h.ok(w.last_msg().find("No conoces") >= 0, "aviso: no conoces el hechizo")
	P.el = Magic.ELEMS.find("rayo")
	Spells.cast(w, Magic.BOLA)
	h.ok(P.mp == 100.0 and w.last_msg().find("núcleo de rayo") >= 0, "rayo sin núcleo: no se lanza y avisa")


func _learn(h) -> void:
	var w = fresh()
	var P = w.P
	P.inv["tomo_fuego_poderoso"] = 2
	h.ok(Inv.use_item(w, "tomo_fuego_poderoso"), "leer un tomo")
	h.ok(Grim.knows(P, "fuego", 1), "aprendido el Dragón de fuego")
	h.eq(int(P.inv["tomo_fuego_poderoso"]), 1, "el tomo se gasta")
	Inv.use_item(w, "tomo_fuego_poderoso")
	h.eq(int(P.inv["tomo_fuego_poderoso"]), 1, "ya lo sabías: el tomo no se gasta")
	h.ok(w.last_msg().begins_with("Ya conoces"), "aviso: ya lo conoces")
	P.hand = "baculo"
	Spells.cast(w, Magic.PODEROSO)
	h.ok(P.chan != null, "con el tomo: el poderoso se carga")


func _socket(h) -> void:
	var w = fresh()
	var P = w.P
	P.inv["nuc_rayo"] = 1
	Inv.use_item(w, "nuc_rayo")
	h.eq(Grim.cores_of(P), ["rayo"], "aprendiz lleno: el rayo sustituye al fuego")
	h.eq(int(P.inv["nuc_fuego"]), 1, "el núcleo de fuego vuelve a la bolsa")
	h.eq(Magic.elem(P.el), "rayo", "pasa al elemento engarzado")
	# un báculo de 3 huecos
	P.inv["astral"] = 1
	Inv.equip(w, "astral")
	for e in ["hielo", "luz", "tierra"]:
		P.inv[Grim.core_id(e)] = 1
		Inv.use_item(w, Grim.core_id(e))
	h.eq(Grim.cores_of(P), ["hielo", "luz", "tierra"], "astral: 3 núcleos")
	P.inv["nuc_viento"] = 1
	Inv.use_item(w, "nuc_viento")
	h.eq(Grim.cores_of(P), ["hielo", "luz", "viento"], "lleno: cambia el último")
	h.eq(int(P.inv["nuc_tierra"]), 1, "el último vuelve a la bolsa")
	h.eq(Grim.cores_of(P, "aprendiz"), ["rayo"], "cada báculo guarda sus núcleos")
	P.inv["nuc_hielo"] = 1
	Inv.use_item(w, "nuc_hielo")
	h.eq(int(P.inv["nuc_hielo"]), 1, "núcleo repetido: no se gasta")


func _cycle(h) -> void:
	var w = fresh()
	var P = w.P
	P.nuc["aprendiz"] = ["fuego"]
	P.eq.baculo = "astral"
	P.nuc["astral"] = ["hielo", "luz"]
	P.el = Magic.ELEMS.find("hielo")
	Spells.cycle_el(w, 1)
	h.eq(Magic.elem(P.el), "luz", "Q: salta al siguiente núcleo (luz)")
	Spells.cycle_el(w, 1)
	h.eq(Magic.elem(P.el), "hielo", "Q: vuelve al primero")
	Spells.cycle_el(w, -1)
	h.eq(Magic.elem(P.el), "luz", "rueda hacia atrás")


func _drops(h) -> void:
	var w = fresh()
	var got := {}
	for i in 40:
		var o := {"kind": "wyvern", "boss": true, "rar": 0, "id": "b%d" % i}
		for k in Grim.drop(w, o, w.P.pos):
			got[k] = int(got.get(k, 0)) + 1
	h.ok(got.has("eviento") and got.has("eluz"), "jefe: esencias de viento y luz")
	var tomes := got.keys().filter(func(k): return String(k).begins_with("tomo_"))
	h.ok(tomes.size() > 0 and tomes.all(func(k): return String(k).ends_with("_ulti") or String(k).ends_with("_poderoso")), "jefe: tomos de poderoso o ulti")
	h.ok(got.keys().any(func(k): return String(k).begins_with("nuc_")), "jefe: núcleos")
	var w2 = fresh()
	var weak := 0
	for i in 300:
		weak += Grim.drop(w2, {"kind": "lobo", "boss": false, "rar": 0, "id": "l%d" % i}, w2.P.pos).size()
	h.eq(weak, 0, "un lobo normal no suelta magia")
	var w3 = fresh()
	var lt := 0
	for i in 400:
		for k in Grim.drop(w3, {"kind": "lobo", "boss": false, "rar": 5, "id": "m%d" % i}, w3.P.pos):
			if String(k).begins_with("tomo_"):
				lt += 1
				h.ok(String(k).ends_with("_poderoso"), "criatura mítica: tomo de poderoso (no ulti)")
	h.ok(lt > 0, "las criaturas míticas a veces sueltan tomos (%d de 400)" % lt)


func _save(h) -> void:
	var w = fresh()
	var P = w.P
	P.spl = {"fuego": [0, 1], "luz": [3]}
	P.nuc = {"aprendiz": ["luz"], "astral": ["fuego", "rayo"]}
	var path := "user://grim-test.json"
	h.ok(SaveGame.save(w, path), "guardar")
	var w2 = fresh()
	SaveGame.load_game(w2, path)
	h.eq(w2.P.spl, {"fuego": [0, 1], "luz": [3]}, "se cargan los hechizos")
	h.eq(w2.P.nuc, {"aprendiz": ["luz"], "astral": ["fuego", "rayo"]}, "se cargan los núcleos")
	var P3 = fresh().P
	Grim.load_from(P3, {"fuego": [0, 9, "x"], "agua": [0]}, {"aprendiz": ["fuego", "rayo"], "palo": ["luz"]})
	h.eq(P3.spl, {"fuego": [0]}, "datos raros: solo elementos y tipos válidos")
	h.eq(P3.nuc, {"aprendiz": ["fuego"]}, "nunca más núcleos que huecos ni báculos inventados")
	var P4 = fresh().P
	Grim.load_from(P4, null, null)
	h.ok(Grim.knows(P4, "fuego", 0) and Grim.cores_of(P4) == ["fuego"], "partida de antes: empieza como una nueva")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _sheath(h) -> void:
	var w = fresh()
	var P = w.P
	P.hand = "arma"
	h.ok(not Sheath.drawn(P), "al empezar: la espada a la espalda")
	h.ok(Sheath.toggle(w), "Z: desenvainar")
	h.ok(P.armed and Sheath.drawn(P), "desenvainada")
	h.ok(w.events.any(func(e): return e.k == "unsheathe"), "efecto de desenvainar")
	sim_n(w, 300)
	h.ok(Sheath.drawn(P), "5 s después sigue en la mano")
	Sheath.toggle(w)
	h.ok(not P.armed and P.draw_t == 0.0, "Z otra vez: envainada")
	# báculo
	P.hand = "baculo"
	Sheath.toggle(w)
	h.ok(P.sheath and not Sheath.drawn(P), "báculo a la espalda")
	var st = load("res://scripts/game/hero_visual.gd").state_of(P)
	h.ok(st.sheath, "el modelo lo ve (state_of.sheath)")
	P.mp = 100.0
	Spells.cast(w, Magic.BOLA)
	h.ok(not P.sheath and P.mp < 100.0, "lanzar una bola saca el báculo y lanza")
	# no a mitad de golpe ni cargando
	P.chan = {"tier": 1, "e": "fuego", "t": 0.0, "dur": 3.0, "mp": 33}
	h.ok(not Sheath.toggle(w), "cargando un hechizo: no se envaina")


func _cine(h) -> void:
	var Cine = load("res://scripts/game/combat_cine.gd")
	var c = Cine.new()
	c._ready()
	var P = fresh().P
	c.read([{"k": "kill_cam", "p": P.pos + Vector3(3, 1, 0), "boss": false}], P, false)
	h.eq(c.kind, "kill", "remate cerca: cámara de remate")
	var k0: float = c.step(0.05, false)
	h.ok(k0 < 0.5, "remate: cámara lenta (%.2f)" % k0)
	var cc: Dictionary = c.cam()
	h.ok(float(cc.fov) < 0.0 and float(cc.look_k) > 0.0, "remate: zoom y mira al cuerpo")
	for i in 40:
		c.step(0.05, false)
	h.eq(c.kind, "", "el remate se acaba")
	h.eq(c.time_k, 1.0, "y vuelve la velocidad normal")
	c.read([{"k": "kill_cam", "p": P.pos + Vector3(40, 1, 0), "boss": false}], P, false)
	h.eq(c.kind, "", "remate lejos: nada")
	c.read([{"k": "kill_cam", "p": P.pos + Vector3(10, 2, 0), "boss": true}], P, false)
	h.eq(c.kind, "boss", "jefe derrotado")
	for i in 10:
		c.step(0.05, false)
	h.ok(c.time_k < 0.3 and absf(float(c.cam().yaw)) > 0.0 and c._bar_k > 0.0, "jefe: muy lenta, la cámara gira y bandas de cine")
	h.eq(c.step(0.05, true), 1.0, "en cooperativo no hay cámara lenta")
	var c2 = Cine.new()
	c2._ready()
	c2.read([{"k": "hstop", "by": "P", "s": "big"}], P, false)
	h.ok(float(c2.cam().fov) < -5.0, "golpe potente: golpe de zoom")
	c2.read([{"k": "cast", "tier": 2, "bp": P.pos, "T": P.pos + Vector3(0, 0, 20)}], P, false)
	h.eq(c2.kind, "ulti", "ulti propia: cámara de ulti")
	var c3 = Cine.new()
	c3._ready()
	c3.read([{"k": "cast", "tier": 2, "bp": P.pos + Vector3(30, 0, 0), "T": P.pos}], P, false)
	h.eq(c3.kind, "", "ulti de otro: nada")
	c.free()
	c2.free()
	c3.free()


func sim_n(w, n: int) -> void:
	for i in n:
		w.sim(DT)
