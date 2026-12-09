## Árbol de habilidades (skills.gd; mundo.html SK/skFree/skUp): puntos, requisitos de rama, efectos en
## las fórmulas del jugador, guardado, consola de admin y pestaña del inventario.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Skills := preload("res://scripts/sim/skills.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const GoblinAI := preload("res://scripts/sim/goblin_ai.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")


func run(h) -> void:
	table(h)
	points(h)
	effects(h)
	regen(h)
	save_load(h)
	admin(h)
	ui(h)
	h.finished = true


func new_world():
	var w = World.new()
	w.spawning = false
	return w


func table(h) -> void:
	h.eq(Skills.SK.size(), 3, "3 ramas")
	var ks: Array = Skills.keys()
	h.eq(ks.size(), 16, "16 habilidades")
	var seen := {}
	for k in ks:
		seen[k] = true
	h.eq(seen.size(), 16, "claves únicas")
	h.eq(Skills.find("eje")[1], 4, "eje es la quinta de Guerrero")
	h.eq(Skills.find("nope")[0], null, "clave desconocida")


func points(h) -> void:
	var w = new_world()
	var P = w.P
	h.eq(Skills.free_points(P), 0, "nivel 1: sin puntos")
	h.ok(not Skills.up(w, "fue"), "no sube sin puntos")
	P.lvl = 4
	h.eq(Skills.free_points(P), 3, "nivel 4: 3 puntos")
	h.ok(not Skills.up(w, "vit"), "vit necesita fue")
	h.eq(Skills.why_not(P, "vit"), "Necesitas Fuerza", "motivo del requisito")
	h.ok(Skills.up(w, "fue"), "sube fue")
	h.eq(P.skv("fue"), 1, "fue rango 1")
	h.ok(Skills.up(w, "vit"), "ahora sube vit")
	h.eq(Skills.free_points(P), 1, "queda 1 punto")
	h.ok(w.last_msg().begins_with("Vitalidad · rango 1"), "mensaje de rango")
	P.lvl = 30
	for i in 10:
		Skills.up(w, "fue")
	h.eq(P.skv("fue"), 5, "máximo rango 5")
	h.eq(Skills.why_not(P, "fue"), "Rango máximo", "motivo del máximo")
	Skills.reset(w)
	h.eq(Skills.spent(P), 0, "reiniciar devuelve los puntos")
	h.eq(Skills.free_points(P), 29, "29 puntos tras reiniciar")


func effects(h) -> void:
	var w = new_world()
	var P = w.P
	var hp0: float = P.mhp()
	var mp0: float = P.mmp()
	var spd0: float = P.spd_mul()
	var pm0: float = P.p_mul()
	P.sk = {"vit": 2, "men": 3, "pie": 5, "agi": 5, "arc": 1}
	h.near(P.mhp() - hp0, 24.0, 0.001, "vit +12 por rango")
	h.near(P.mmp() - mp0, 30.0, 0.001, "men +10 por rango")
	h.near(P.armor_k(), 0.2, 0.001, "pie −4 % por rango sin armadura")
	P.eq.armadura = "armhierro"
	h.near(P.armor_k(), 0.5, 0.001, "pie se suma a la armadura")
	P.sk.pie = 5
	P.eq.armadura = "armhierro"
	h.ok(P.armor_k() <= 0.75, "armadura con tope 0,75")
	h.near(P.spd_mul() / spd0, 1.2, 0.001, "agi +4 % por rango")
	h.near(P.p_mul() / pm0, 1.07, 0.001, "arc +7 % daño mágico")
	# sigilo: −8 % de visibilidad por rango (jugador local quieto de día)
	P.sk = {}
	var q := {"local": true, "pos": Vector3(500, 0, 500)}
	P.hs = 4.0
	var v0: float = GoblinAI.vis_of(w, q, false)
	P.sk = {"sig": 5}
	h.near(GoblinAI.vis_of(w, q, false) / v0, 0.6, 0.001, "sig −8 % por rango")
	# ejecutor: +10 % por rango a enemigos con menos del 35 % de vida
	var C = load("res://scripts/sim/combat.gd")
	var Mobs = load("res://scripts/sim/mobs.gd")
	var lo: Dictionary = Mobs.mk_mob(w, "lobo", 400, 400, null, {"lvl": 1})
	lo.max = 1000.0
	lo.hp = 300.0
	C.hurt(w, lo, 100.0)
	var d0: float = 300.0 - float(lo.hp)
	P.sk = {"eje": 5}
	lo.hp = 300.0
	C.hurt(w, lo, 100.0)
	h.near((300.0 - float(lo.hp)) / d0, 1.5, 0.02, "eje +10 % por rango bajo el 35 %")
	lo.hp = 900.0
	C.hurt(w, lo, 100.0)
	h.near(900.0 - float(lo.hp), d0, 0.5, "eje no cuenta con vida alta")


func regen(h) -> void:
	var w = new_world()
	var P = w.P
	P.pos = Vector3(300, 50, 300)
	P.food = 100.0
	P.water = 100.0
	P.hp = 50.0
	P.mp = 10.0
	P.fly = false
	PlayerSim.update_player(w, 1.0, 1.0)
	var dh0: float = P.hp - 50.0
	var dm0: float = P.mp - 10.0
	var w2 = new_world()
	var P2 = w2.P
	P2.pos = Vector3(300, 50, 300)
	P2.food = 100.0
	P2.water = 100.0
	P2.hp = 50.0
	P2.mp = 10.0
	P2.sk = {"reg": 5, "flu": 5}
	PlayerSim.update_player(w2, 1.0, 1.0)
	h.near((P2.hp - 50.0) - dh0, 3.0, 0.05, "reg +0,6 vida/s por rango")
	h.near((P2.mp - 10.0) / dm0, 1.6, 0.02, "flu +12 % maná por rango")


func save_load(h) -> void:
	var path := "user://test-skills-save.json"
	var w = new_world()
	w.P.lvl = 10
	w.P.sk = {"fue": 3, "vit": 2}
	h.ok(Save.save(w, path), "guarda")
	var w2 = new_world()
	h.ok(Save.load_game(w2, path), "carga")
	h.eq(w2.P.skv("fue"), 3, "fue guardado")
	h.eq(w2.P.skv("vit"), 2, "vit guardado")
	# datos malos: claves raras, rangos fuera de rango, más puntos que niveles
	h.eq(Skills.sanitize({"fue": 9, "xx": 3, "vit": "a", "agi": -2}), {"fue": 5}, "sanitize limpia")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lvl": 2, "sk": {"fue": 5, "vit": 5}}))
	f.close()
	var w3 = new_world()
	Save.load_game(w3, path)
	h.eq(w3.P.sk, {}, "más rangos que niveles: se reinicia")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func admin(h) -> void:
	var w = new_world()
	Admin.run_cmd(w, "/skills max")
	h.eq(w.P.skv("reg"), 5, "/skills max")
	h.ok(Skills.free_points(w.P) >= 0, "/skills max deja puntos coherentes")
	Admin.run_cmd(w, "/skills reset")
	h.eq(w.P.sk, {}, "/skills reset")


func ui(h) -> void:
	var w = new_world()
	w.P.lvl = 3
	var UiRoot = load("res://scripts/game/ui_root.gd")
	var UI = load("res://scripts/game/ui_inv.gd")
	h.ok(UI.TABS.any(func(t): return t[0] == "hab"), "pestaña Habilidades")
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	ui.refresh(w, "", 0.016)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_K
	e.keycode = KEY_K
	e.pressed = true
	h.eq(ui.handle_input(e), true, "K consumida")
	ui.refresh(w, "", 0.016)
	h.ok(ui.inv.visible, "K abre el inventario")
	h.eq(String(w.get_meta("iv_tab", "")), "hab", "K abre la pestaña Habilidades")
	var b = ui.find_child("sk_fue", true, false)
	h.ok(b != null and not b.disabled, "Fuerza se puede subir")
	var b2 = ui.find_child("sk_vit", true, false)
	h.ok(b2 != null and b2.disabled, "Vitalidad bloqueada sin Fuerza")
	if b != null:
		b.pressed.emit()
	h.eq(w.P.skv("fue"), 1, "pulsar + sube el rango")
	var b3 = ui.find_child("sk_vit", true, false)
	h.ok(b3 != null and not b3.disabled, "Vitalidad desbloqueada")
	ui.queue_free()
