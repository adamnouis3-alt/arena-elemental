## Atributos y clases (attributes.gd): puntos, clase definitiva, efectos en las fórmulas del jugador,
## carga, doma, guardado y pestaña «Atributos» del inventario (tecla L).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Attr := preload("res://scripts/sim/attributes.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Pets := preload("res://scripts/sim/pets.gd")


func run(h) -> void:
	table(h)
	points(h)
	classes(h)
	effects(h)
	carry(h)
	save_load(h)
	ui(h)
	h.finished = true


func new_world():
	var w = World.new()
	w.spawning = false
	return w


func table(h) -> void:
	h.eq(Attr.keys(), ["vida", "res", "mana", "vel", "peso", "dano"], "6 atributos")
	h.eq(Attr.CLASS_ORDER.size(), 5, "5 clases")
	for k in Attr.CLASS_ORDER:
		h.ok(Attr.CLASSES.has(k), "clase " + k)
	h.eq(Attr.PER_LEVEL, 3, "3 puntos por nivel")


func points(h) -> void:
	var w = new_world()
	var P = w.P
	h.eq(Attr.free_points(P), 0, "nivel 1: sin puntos")
	h.eq(Attr.why_not(P, "vida"), "Sin puntos libres", "no se puede subir sin puntos")
	P.lvl = 3
	h.eq(Attr.free_points(P), 6, "nivel 3: 6 puntos")
	for i in 6:
		h.ok(Attr.up(w, "vida"), "sube vida %d" % (i + 1))
	h.eq(Attr.val(P, "vida"), 6, "vida 6")
	h.ok(not Attr.up(w, "res"), "sin puntos no sube")
	h.ok(not Attr.up(w, "xx"), "atributo desconocido")
	P.lvl = 100
	P.at = {"vida": Attr.MAX_PTS}
	h.eq(Attr.why_not(P, "vida"), "Máximo", "tope por atributo")
	P.sk = {"fue": 3}
	h.eq(Attr.free_points(P), 99 * 3 - Attr.MAX_PTS, "aparte del árbol de habilidades")
	P.hp = P.mhp()
	Attr.reset(w)
	h.eq(P.at, {}, "reiniciar")
	h.ok(P.hp <= P.mhp(), "reiniciar ajusta la vida al nuevo máximo")


func classes(h) -> void:
	var w = new_world()
	var P = w.P
	h.eq(P.cls, "", "sin clase al empezar")
	h.ok(not Attr.choose_class(w, "pirata"), "clase desconocida")
	h.ok(Attr.choose_class(w, "mago"), "elige mago")
	h.ok(not Attr.choose_class(w, "guerrero"), "la clase es definitiva")
	h.eq(P.cls, "mago", "sigue siendo mago")
	P.cls = "mago"
	h.near(Attr.magic_mul(P), 1.25, 0.001, "mago +25 % magia")
	h.near(Attr.melee_mul(P), 1.0, 0.001, "mago sin bonus físico")
	P.cls = "guerrero"
	h.near(Attr.melee_mul(P), 1.25, 0.001, "guerrero +25 % físico")
	h.near(Attr.magic_mul(P), 1.0, 0.001, "guerrero sin bonus mágico")
	P.cls = "espadachin"
	h.near(Attr.magic_mul(P), 1.125, 0.001, "espadachín +12,5 % magia")
	h.near(Attr.melee_mul(P), 1.125, 0.001, "espadachín +12,5 % físico")
	P.cls = "asesino"
	var s0 := 1.0 * (1.15 if P.eq.botas != null else 1.0)
	h.near(P.spd_mul(), s0 * 1.25, 0.001, "asesino +25 % velocidad")
	P.cls = "domador"
	var mp0: int = mini(4, 1 + int(floor(P.lvl / 5.0)) + int(P.bonus.pet))
	h.eq(P.max_pets(), mp0 + 1, "domador: una mascota más")
	h.near(Attr.tame_frac(P, Pets.TAME_HP_FRAC), 0.5, 0.001, "domador doma al 50 %")
	P.cls = ""
	h.near(Attr.tame_frac(P, Pets.TAME_HP_FRAC), 0.4, 0.001, "sin clase doma al 40 %")


func effects(h) -> void:
	var w = new_world()
	var P = w.P
	var hp0: float = P.mhp()
	var mp0: float = P.mmp()
	var s0: float = P.spd_mul()
	h.eq(P.mst(), 100.0, "estamina base 100")
	P.at = {"vida": 2, "res": 3, "mana": 4, "vel": 5, "dano": 10}
	h.near(P.mhp() - hp0, 20.0, 0.001, "vida +10 por punto")
	h.near(P.mst(), 130.0, 0.001, "resistencia +10 por punto")
	h.near(P.mmp() - mp0, 32.0, 0.001, "maná +8 por punto")
	h.near(P.spd_mul() / s0, 1.1, 0.001, "velocidad +2 % por punto")
	h.near(Attr.melee_mul(P), 1.3, 0.001, "daño cuerpo a cuerpo +3 % por punto")
	P.cls = "guerrero"
	h.near(Attr.melee_mul(P), 1.3 * 1.25, 0.001, "clase y atributo se multiplican")
	# la estamina se regenera hasta el nuevo máximo
	var PlayerSim = load("res://scripts/sim/player_sim.gd")
	P.pos = Vector3(300, 50, 300)
	P.st = 120.0
	P.food = 100.0
	P.water = 100.0
	for i in 60:
		PlayerSim.update_player(w, 1.0 / 30.0, float(i) / 30.0)
	h.ok(P.st > 100.5 and P.st <= 130.0, "la estamina pasa de 100 con resistencia (%.1f)" % P.st)


func carry(h) -> void:
	var w = new_world()
	var P = w.P
	for k in P.inv:
		P.inv[k] = 0
	h.eq(Attr.carry(P), Attr.BASE_CARRY, "carga base")
	h.near(Attr.carry_mul(P), 1.0, 0.001, "sin peso: velocidad normal")
	P.inv.piedra = 100 # 80 de peso
	h.near(Attr.load_of(P), 80.0, 0.01, "100 piedras pesan 80")
	h.near(Attr.carry_mul(P), 1.0, 0.001, "bajo el límite: normal")
	P.inv.piedra = 225 # 180 = 1,5 × 120
	h.near(Attr.carry_mul(P), 0.5, 0.001, "50 % de exceso: mitad de velocidad")
	P.inv.piedra = 1000
	h.near(Attr.carry_mul(P), Attr.CARRY_MIN_SPEED, 0.001, "nunca baja del mínimo")
	P.at = {"peso": 4}
	h.eq(Attr.carry(P), Attr.BASE_CARRY + 60.0, "peso +15 por punto")
	P.inv.piedra = 225
	h.near(Attr.carry_mul(P), 1.0, 0.001, "con más peso no vas lento")
	h.near(Attr.item_weight("katana"), Attr.WEAPON_W, 0.001, "las armas pesan")
	h.near(Attr.item_weight("aprendiz"), Attr.STAFF_W, 0.001, "los báculos pesan")


func save_load(h) -> void:
	var path := "user://test-attr-save.json"
	var w = new_world()
	w.P.lvl = 5
	w.P.at = {"vida": 4, "dano": 2}
	w.P.cls = "domador"
	h.ok(Save.save(w, path), "guarda")
	var w2 = new_world()
	h.ok(Save.load_game(w2, path), "carga")
	h.eq(w2.P.at, {"vida": 4, "dano": 2}, "atributos guardados")
	h.eq(w2.P.cls, "domador", "clase guardada")
	h.eq(Attr.sanitize({"vida": 99, "xx": 3, "res": "a", "mana": -2, "vel": 2.0}), {"vida": Attr.MAX_PTS, "vel": 2}, "sanitize limpia")
	h.eq(Attr.sanitize_class("pirata"), "", "clase rara: ninguna")
	h.eq(Attr.sanitize_class(5), "", "clase no texto: ninguna")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lvl": 2, "at": {"vida": 4}, "cls": "xx"}))
	f.close()
	var w3 = new_world()
	Save.load_game(w3, path)
	h.eq(w3.P.at, {}, "más puntos que niveles: se reinicia")
	h.eq(w3.P.cls, "", "clase desconocida no se carga")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func ui(h) -> void:
	var w = new_world()
	w.P.lvl = 2
	var UiRoot = load("res://scripts/game/ui_root.gd")
	var UI = load("res://scripts/game/ui_inv.gd")
	h.ok(UI.TABS.any(func(t): return t[0] == "atr"), "pestaña Atributos")
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	ui.refresh(w, "", 0.016)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_L
	e.keycode = KEY_L
	e.pressed = true
	h.eq(ui.handle_input(e), true, "L consumida")
	ui.refresh(w, "", 0.016)
	h.ok(ui.inv.visible, "L abre el inventario")
	h.eq(String(w.get_meta("iv_tab", "")), "atr", "L abre la pestaña Atributos")
	h.ok(ui.find_child("cls_head", true, false) != null, "sin clase: se muestra el selector")
	var c = ui.find_child("cls_asesino", true, false)
	h.ok(c != null, "botón de clase asesino")
	if c != null:
		c.pressed.emit()
	h.eq(w.P.cls, "asesino", "pulsar Elegir fija la clase")
	h.ok(ui.find_child("cls_head", true, false) == null, "con clase: ya no hay selector")
	h.ok(ui.find_child("cls_guerrero", true, false) == null, "no se puede cambiar de clase")
	var b = ui.find_child("at_vel", true, false)
	h.ok(b != null and not b.disabled, "Velocidad se puede subir")
	if b != null:
		b.pressed.emit()
	h.eq(Attr.val(w.P, "vel"), 1, "pulsar + sube el atributo")
	ui.queue_free()
