## Equipo élfico (scripts/sim/elf_gear.gd, scripts/game/elf_gear_models.gd): objetos y estadísticas, golpes
## propios distintos de la katana, ventana de parada, armadura ligera con resistencias, receta en el banco
## élfico, mercaderes élficos, botín de los guardias, elfos equipados, modelos y guardado.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Gear := preload("res://scripts/sim/elf_gear.gd")
const Models := preload("res://scripts/game/elf_gear_models.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Cr := preload("res://scripts/sim/crafting.gd")
const Markets := preload("res://scripts/sim/markets.gd")
const Civs := preload("res://scripts/sim/civs.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Attr := preload("res://scripts/sim/attributes.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0
const SAVE_PATH := "user://test_elf_gear_save.json"


func run(h) -> void:
	_items(h)
	_swing_timing(h)
	_parry(h)
	_armor(h)
	_recipes(h)
	_markets(h)
	_drops(h)
	_npcs(h)
	_hero_models(h)
	_save(h)
	h.finished = true


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(30, Terrain.ground(30, 40), 40)
	w.P.st = 100.0
	return w


# ---------------------------------------------------------------- objetos
func _items(h) -> void:
	var IT: Dictionary = Ref.t("ITEMS")
	var EQ: Dictionary = Ref.t("EQUIP")
	for k in Gear.KEYS:
		h.ok(IT.has(k) and EQ.has(k), "%s en ITEMS y EQUIP" % k)
	h.eq(Ref.item_name("hoja_elfica"), "Hoja élfica", "nombre de la espada")
	h.eq(Ref.item_name("hoja_alba"), "Hoja del alba", "nombre de la espada mayor")
	h.eq(Ref.item_name("arm_hojas"), "Armadura de hojas de plata", "nombre de la armadura")
	h.eq(EQ.hoja_elfica.s, "arma", "la hoja va en el espacio del arma")
	h.eq(EQ.arm_hojas.s, "armadura", "la armadura en el de armadura")
	var W: Dictionary = Ref.wpn("hoja_elfica")
	var K: Dictionary = Ref.wpn("katana")
	h.eq(W.t, "elfica", "tipo de arma propio")
	h.eq(int(W.dmg), 18, "18 de daño")
	h.ok(float(W.dmg) < float(K.dmg), "algo menos de daño por golpe que la katana")
	h.ok(float(W.cd) < float(K.cd), "recuperación más corta que la katana (%.2f < %.2f)" % [W.cd, K.cd])
	h.ok(float(W.parry) > 1.0, "ventana de parada mayor")
	h.eq(int(Ref.wpn("hoja_alba").dmg), 31, "Hoja del alba: 31 de daño")
	h.eq(String(Ref.wpn("hoja_alba").glow), "#9affd8", "Hoja del alba brilla")
	h.ok(Ref.t("ATK").has("elfica") and (Ref.t("ATK").elfica as Array).size() == 2, "golpes propios (ATK.elfica)")
	h.ok(String(Ref.t("WDESC").get("elfica", "")) != "", "descripción del tipo (WDESC)")
	h.ok(EQ.arm_hojas.has("res") and float(EQ.arm_hojas.ak) == 0.2, "armadura: −20 % y resistencias")
	var KI = load("res://scripts/game/ui_kit.gd")
	h.ok(KI.ISH.has("hoja_elfica") and KI.ISH.has("arm_hojas"), "iconos del inventario")
	# los nombres son originales: nada de reinos, herreros ni espadas con nombre de otras obras
	for k in Gear.KEYS:
		var n: String = String(IT[k].n) + String(IT[k].get("d", ""))
		h.ok(n.contains("élfic") or n.contains("hoja") or n.contains("Hoja"), "%s: nombre descriptivo en español" % k)


# ---------------------------------------------------------------- golpes
func _swing_len(w, id: String, big: bool) -> Array:
	var P = w.P
	P.eq.arma = id
	P.hand = "arma"
	P.atk = null
	P.atk_cd = 0.0
	P.st = 100.0
	Combat.melee(w, big)
	var dur: float = float(P.atk.dur) if P.atk != null else -1.0
	var cd: float = P.atk_cd
	var n := 0
	while (P.atk != null or P.atk_cd > 0) and n < 600:
		Combat.update_atk(w, DT)
		n += 1
	P.dash_t = 0.0
	P.vel = Vector3.ZERO
	return [dur, cd, n * DT]


func _swing_timing(h) -> void:
	var w = _world()
	var e := _swing_len(w, "hoja_elfica", false)
	var k := _swing_len(w, "katana", false)
	var s := _swing_len(w, "espada", false)
	var Melee = load("res://scripts/sim/melee.gd")
	var te: Array = Melee.times("elfica", "sl")
	h.near(e[0], float(te[0]) + float(te[1]) + float(te[2]), 1e-6, "golpe élfico: los tiempos de la katana aligerados (melee.gd)")
	h.ok(e[0] < k[0], "el élfico es más rápido que la katana (%.2f s; katana %.2f)" % [e[0], k[0]])
	h.ok(e[2] < k[2] and e[2] < s[2], "el élfico vuelve a estar listo antes (%.2f s; katana %.2f, espada %.2f)" % [e[2], k[2], s[2]])
	h.near(e[1], 0.0, 1e-6, "sin enfriamiento aparte: la recuperación es parte del golpe")
	var eb := _swing_len(w, "hoja_elfica", true)
	var kb := _swing_len(w, "katana", true)
	var tb: Array = Melee.times("elfica", "sl", true)
	h.near(eb[0], float(tb[0]) + float(tb[1]) + float(tb[2]), 1e-6, "estocada potente: carga ×1,5")
	h.ok(eb[2] < kb[2], "la estocada se recupera antes que el corte potente de la katana")
	# daño y forma
	var me: Dictionary = Combat.melee_params("hoja_elfica", 1.0, false)
	var mk: Dictionary = Combat.melee_params("katana", 1.0, false)
	h.near(me.dmg, 18.0, 1e-6, "18 por golpe")
	h.near(me.dmg / mk.dmg, 0.9, 1e-6, "×0,9 del daño de la katana")
	var be: Dictionary = Combat.melee_params("hoja_elfica", 1.0, true)
	var bk: Dictionary = Combat.melee_params("katana", 1.0, true)
	h.near(be.dmg, 27.0, 1e-6, "potente ×1,5 (bigm)")
	h.ok(be.dmg < bk.dmg, "potente más flojo que la katana (%.1f < %.1f)" % [be.dmg, bk.dmg])
	h.ok(be.reach > me.reach + 0.9 and be.arc < me.arc, "estocada: más alcance y más estrecha")
	h.ok(me.arc > mk.arc, "arco ligero algo más ancho que la katana")
	h.near(Combat.melee_params("katana", 1.0, true).dmg, 34.0, 1e-6, "katana sin cambios (1,7)")
	# golpe potente sin embestida: el jugador no sale disparado hacia delante (combate limpio, melee.gd)
	var P = w.P
	P.eq.arma = "hoja_elfica"
	P.atk = null
	P.atk_cd = 0.0
	P.st = 100.0
	Combat.melee(w, true)
	h.ok(P.atk != null and P.atk.q == null, "golpe potente sin embestida (q)")
	h.near(Vector2(P.vel.x, P.vel.z).length(), 0.0, 1e-4, "sin impulso hacia delante")
	h.ok(float(Ref.wpn("hoja_elfica").st) < float(Ref.wpn("katana").st), "gasta menos estamina por golpe")
	# pose del héroe: arcos que alternan de lado y vuelven a la guardia; la potente es una estocada
	var a: Dictionary = Models.swing_pose(0.45, 1.0, false)
	var b: Dictionary = Models.swing_pose(0.45, -1.0, false)
	h.ok(signf(a.tw) != signf(b.tw) and absf(a.tw) > 0.3, "el arco cambia de lado con el combo")
	var end: Dictionary = Models.swing_pose(1.0, 1.0, false)
	h.ok(absf(end.tw) < 0.05, "el remate devuelve el torso (giro %.2f)" % end.tw)
	var th: Dictionary = Models.swing_pose(0.55, 1.0, true)
	h.near(th.hx, PI, 1e-4, "estocada: hoja al frente")
	h.ok(th.lL < -0.6 and th.lean > 0.3 and th.aR < -1.5, "estocada: zancada, cuerpo adelante, brazo extendido")
	var hm = HeroModel.new()
	var root: Node3D = hm.build()
	hm.set_gear("hoja_elfica", null, "arma")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"p": 0.0, "side": 1, "big": false, "w": "elfica"}}, 0.0)
	var r0: Vector3 = hm.arm_r.rotation
	hm.anim({"hs": 0.0, "ground": true, "atk": {"p": 0.45, "side": 1, "big": false, "w": "elfica"}}, 0.1)
	var r1: Vector3 = hm.arm_r.rotation
	hm.anim({"hs": 0.0, "ground": true, "atk": {"p": 0.45, "side": 1, "big": false, "w": "katana"}}, 0.2)
	var r2: Vector3 = hm.arm_r.rotation
	h.ok(r0.distance_to(r1) > 0.3, "el brazo se mueve durante el golpe élfico")
	h.ok(r1.distance_to(r2) > 0.05, "la pose élfica no es la de la katana")
	root.free()


# ---------------------------------------------------------------- parada
func _parry(h) -> void:
	var w = _world()
	var P = w.P
	P.face = 0.0
	P.yaw = 0.0
	P.hand = "arma"
	P.eq.arma = "katana"
	h.near(Duel.parry_window(P), Duel.PARRY_WINDOW, 1e-9, "katana: ventana normal")
	P.eq.arma = "hoja_elfica"
	h.near(Duel.parry_window(P), Duel.PARRY_WINDOW * 1.5, 1e-9, "hoja élfica: ventana ×1,5")
	P.hand = "baculo"
	h.near(Duel.parry_window(P), Duel.PARRY_WINDOW, 1e-9, "con el báculo en la mano no cuenta")
	P.hand = "arma"
	# un golpe a los 0,5 s de subir la guardia: bloqueo con la katana, parada con la élfica
	var res := {}
	for id in ["katana", "hoja_elfica"]:
		P.eq.arma = id
		P.st = 100.0
		P.grd = true
		P.grd_t = 0.5
		var g: Dictionary = Duel.guard_hit(w, 10.0, 0.0, -6.0)
		res[id] = g.res
		P.grd = false
	h.eq(res.katana, "block", "katana a 0,5 s: bloqueo")
	h.eq(res.hoja_elfica, "parry", "hoja élfica a 0,5 s: parada")
	# ventana perfecta también más amplia
	P.st = 100.0
	P.grd = true
	P.grd_t = 0.12 # > 0,09 normal, < 0,135 élfica
	h.eq(Duel.guard_hit(w, 10.0, 0.0, -6.0).res, "perfect", "parada perfecta algo más amplia")
	P.grd = false


# ---------------------------------------------------------------- armadura
func _armor(h) -> void:
	var w = _world()
	var P = w.P
	P.eq.armadura = null
	var st0: float = P.mst()
	var sp0: float = P.spd_mul()
	P.eq.armadura = "arm_hojas"
	h.near(P.armor_k(), 0.2, 1e-9, "−20 % de daño")
	h.near(P.mst(), st0, 1e-9, "no baja la estamina máxima")
	h.near(P.spd_mul(), sp0, 1e-9, "no frena")
	h.ok(Attr.item_weight("arm_hojas") < Attr.item_weight("armcuero"), "más ligera que la de cuero (%.1f)" % Attr.item_weight("arm_hojas"))
	h.near(Gear.resist(P, "magia"), 0.3, 1e-9, "resiste la magia 30 %")
	h.near(Gear.resist(P, "fuego"), 0.2, 1e-9, "resiste el fuego 20 %")
	h.near(Gear.resist(P, ""), 0.0, 1e-9, "golpe físico: sin resistencia")
	P.eq.armadura = "armhierro"
	h.near(Gear.resist(P, "magia"), 0.0, 1e-9, "la de hierro no resiste la magia")
	# daño real: físico vs elemental
	P.eq.armadura = "arm_hojas"
	P.hp = 100.0
	PlayerSim.damage_player(w, 20.0, 0.0, 0.0)
	h.near(100.0 - P.hp, 16.0, 1e-6, "golpe físico: solo −20 %")
	P.hp = 100.0
	P.hurt_t = 0.0
	PlayerSim.damage_player(w, 20.0, 0.0, 0.0, "fuego")
	h.near(100.0 - P.hp, 20.0 * 0.8 * 0.8, 1e-6, "fuego: −20 % y −20 %")
	# un orbe de magia que alcanza al jugador
	P.hp = 100.0
	w.orbs.clear()
	Combat.shoot_orb(w, P.pos + Vector3(0, 1.1, 0), Vector3(0, 0, 0.1), "#7aff9a", 10.0)
	Combat.update_orbs(w, DT)
	h.near(100.0 - P.hp, 10.0 * 0.7 * 0.8, 1e-4, "orbe de magia: resiste el 30 %")
	P.eq.armadura = "armcuero"
	P.hp = 100.0
	Combat.shoot_orb(w, P.pos + Vector3(0, 1.1, 0), Vector3(0, 0, 0.1), "#7aff9a", 10.0)
	Combat.update_orbs(w, DT)
	h.near(100.0 - P.hp, 10.0 * 0.85, 1e-4, "con cuero el orbe pega igual que antes")


# ---------------------------------------------------------------- recetas
func _recipes(h) -> void:
	var R: Array = Cr.recipes()
	for k in Gear.KEYS:
		var i := Cr.recipe_index(k)
		h.ok(i >= 0 and R[i].get("st") == "elfica", "%s se fabrica en el banco élfico" % k)
	h.ok(Cr.recipe_index("hoja_elfica") > Cr.recipe_index("h_oscuro"), "recetas añadidas al final")
	var w = _world()
	var P = w.P
	for k in ["hierro", "seda", "madera"]:
		P.inv[k] = 10
	h.eq(Cr.craft(w, "hoja_elfica"), false, "sin banco élfico no se fabrica")
	h.ok(w.msgs.back().contains("banco élfico"), "aviso del banco élfico")
	h.eq(Cr.ok_r(w, R[Cr.recipe_index("hoja_elfica")]), false, "okR: falta el banco")
	w.camps.append({"civ": "elfo", "x": P.pos.x + 10.0, "z": P.pos.z, "R": 24.0})
	h.ok(Gear.near_bench(w), "dentro del santuario élfico hay banco")
	h.eq(Cr.craft(w, "hoja_elfica"), true, "fabrica la Hoja élfica")
	h.eq(int(P.inv.hoja_elfica), 1, "+1 Hoja élfica")
	h.eq(int(P.inv.hierro), 7, "−3 hierro")
	w.camps.clear()
	h.ok(not Gear.near_bench(w), "fuera del santuario, sin banco")
	w.set_meta("markets", [{"mer": [{"race": "elfo", "x": P.pos.x + 2.0, "z": P.pos.z, "stock": []}]}])
	h.ok(Gear.near_bench(w), "junto a un mercader élfico también hay banco")
	w.set_meta("markets", [{"mer": [{"race": "orco", "x": P.pos.x + 2.0, "z": P.pos.z, "stock": []}]}])
	h.ok(not Gear.near_bench(w), "un mercader orco no sirve")


# ---------------------------------------------------------------- mercados
func _markets(h) -> void:
	var w = _world()
	var P = w.P
	var elf := {"race": "elfo", "n": "Mercader élfico", "x": P.pos.x + 1.0, "z": P.pos.z, "y": P.pos.y, "stock": ["bayas", "madera"]}
	var orc := {"race": "orco", "n": "Mercader orco", "x": P.pos.x - 1.0, "z": P.pos.z, "y": P.pos.y, "stock": ["carne"]}
	w.set_meta("markets", [{"x": P.pos.x + 60.0, "z": P.pos.z, "R": 18.0, "mer": [elf, orc]}])
	Gear.stock_markets(w)
	Gear.stock_markets(w)
	h.eq(elf.stock, ["bayas", "madera", "hoja_elfica", "arm_hojas", "hoja_alba"], "el élfico vende el equipo (una vez)")
	h.eq(orc.stock, ["carne"], "el orco no")
	h.eq(Civs.price("hoja_elfica"), 150, "precio de la Hoja élfica")
	h.eq(Markets.price("arm_hojas"), 260, "precio de la armadura")
	h.eq(Civs.sell_price("hoja_alba"), 168, "se vende al 40 %")
	h.eq(Civs.price("katana"), 60, "los demás precios no cambian")
	P.inv.moneda = 500
	h.ok(Markets.buy(w, elf, "hoja_elfica"), "compra la Hoja élfica")
	h.eq(int(P.inv.moneda), 350, "pagó 150")
	h.eq(int(P.inv.hoja_elfica), 1, "en la mochila")
	h.ok(not Markets.buy(w, orc, "hoja_elfica"), "el orco no la vende")
	w.set_meta("trade_m", elf)
	h.ok(Civs.trade(w, "arm_hojas", true), "comercio (civs.gd): compra la armadura")
	h.eq(int(P.inv.arm_hojas), 1, "armadura comprada")


# ---------------------------------------------------------------- botín
func _drops(h) -> void:
	var w = World.new(11, false)
	w.spawning = false
	w.P.pos = Vector3(200, Terrain.ground(200, 0), 0)
	var got := {}
	for i in 60:
		var o: Dictionary = Mobs.mk_mob(w, "elfo_gue", 205, 0, null, {"lvl": 40, "rar": 0})
		Combat.kill(w, o)
	for l in w.loot:
		got[l.item] = int(got.get(l.item, 0)) + int(l.n)
	h.ok(int(got.get("hoja_elfica", 0)) >= 1, "los espadachines élficos sueltan la Hoja élfica (%d de 60)" % int(got.get("hoja_elfica", 0)))
	h.ok(int(got.get("arm_hojas", 0)) >= 1, "…y a veces la armadura (%d de 60)" % int(got.get("arm_hojas", 0)))
	h.ok(int(got.get("hoja_elfica", 0)) < 30, "pero no siempre")
	w.loot.clear()
	var q: Dictionary = Mobs.mk_mob(w, "elfo_rey", 205, 0, null, {"lvl": 40, "rar": 0})
	Combat.kill(w, q)
	var gq := []
	for l in w.loot:
		gq.append(l.item)
	h.ok(gq.has("hoja_alba"), "la Reina élfica suelta la Hoja del alba")
	w.loot.clear()
	var g: Dictionary = Mobs.mk_mob(w, "orco_gue", 205, 0, null, {"lvl": 40, "rar": 0})
	h.eq(Gear.guard_drop(w, g, Vector3(205, 0, 0)), [], "los orcos no llevan equipo élfico")
	# el botín élfico usa su propio generador: la serie de w.rnd no cambia por él
	var w2 = World.new(11, false)
	var a: float = w2.r()
	var o2: Dictionary = Mobs.mk_mob(w2, "elfo_gue", 205, 0, null, {"lvl": 40, "rar": 0})
	var w3 = World.new(11, false)
	var b: float = w3.r()
	var o3: Dictionary = Mobs.mk_mob(w3, "elfo_gue", 205, 0, null, {"lvl": 40, "rar": 0})
	Gear.guard_drop(w2, o2, Vector3(205, 0, 0))
	h.near(w2.r(), w3.r(), 1e-12, "guard_drop no gasta números de w.rnd")
	h.near(a, b, 1e-12, "mismo mundo")


# ---------------------------------------------------------------- elfos equipados
func _npcs(h) -> void:
	h.eq(Gear.npc_gear("elfo_gue"), ["hoja_elfica", "arm_hojas"], "espadachín: hoja y armadura")
	h.eq(Gear.npc_gear("elfo_esc"), ["hoja_elfica", "arm_hojas"], "guardián: hoja y armadura")
	h.eq(Gear.npc_gear("elfo_rey"), ["hoja_alba", "arm_hojas"], "reina: Hoja del alba")
	h.eq(Gear.npc_gear("delfo_gue"), [], "los elfos oscuros no")
	for k in ["elfo_gue", "elfo_esc", "elfo_rey"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.rig, "%s: modelo glTF" % k)
		h.ok(v.sword != null and String(v.sword.name) == "ElfBlade" and v.sword.visible, "%s: empuña la espada élfica" % k)
		h.eq(String(v.get_meta("elf_blade", "")), Gear.npc_gear(k)[0], "%s: la espada que le toca" % k)
		var old := v.find_child("Elf_Curved_Sword", true, false) as Node3D
		h.ok(old == null or not old.visible, "%s: la espada del modelo, oculta" % k)
		var ai: bool = String(v.model_path).begins_with("res://assets/elf_ai/") # el cuerpo de IA trae su armadura
		for n in ["ElfArmorChest", "ElfArmorSkirt", "ElfArmorPauldronL", "ElfArmorPauldronR"]:
			h.ok((v.find_child(n, true, false) != null) != ai, "%s: %s %s" % [k, n, "no (cuerpo IA)" if ai else ""])
		if v.sword is MeshInstance3D:
			var bb: AABB = (v.sword as MeshInstance3D).mesh.get_aabb()
			var tip: Vector3 = v.sword.transform * Vector3(0, bb.end.y, 0)
			h.ok(tip.length() > 0.5 and tip.length() < 1.3, "%s: la hoja tiene un largo sensato (%.2f)" % [k, tip.length()])
		v.free()
	for k in ["elfo_arq", "elfo_cha", "delfo_gue"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.find_child("ElfArmorChest", true, false) == null and v.find_child("ElfBlade", true, false) == null, "%s: sin equipo élfico" % k)
		v.free()


# ---------------------------------------------------------------- modelos del héroe
func _hero_models(h) -> void:
	for id in Gear.SWORDS:
		var g: Node3D = HeroModel.w_mesh(id)
		h.ok(g.has_meta("elven") and not g.has_meta("oath"), "%s: modelo élfico propio" % id)
		h.eq(String(g.get_meta("t")), "elfica", "%s: tipo" % id)
		var b := g.get_node_or_null("Blade") as MeshInstance3D
		h.ok(b != null and b.mesh.get_surface_count() >= 3, "%s: una malla, varios materiales" % id)
		if b:
			var bb := b.mesh.get_aabb()
			h.ok(bb.position.y < -0.2 and bb.end.y > 0.8 and bb.end.y < 0.95, "%s: empuñadura en el origen, punta a %.2f" % [id, bb.end.y])
			h.ok(bb.size.x < 0.25 and bb.size.z < 0.06, "%s: hoja esbelta (%.2f × %.2f)" % [id, bb.size.x, bb.size.z])
		g.free()
	var alba := HeroModel.w_mesh("hoja_alba").get_node("Blade") as MeshInstance3D
	var glows := false
	for i in alba.mesh.get_surface_count():
		var m := alba.mesh.surface_get_material(i) as StandardMaterial3D
		glows = glows or (m != null and m.emission_enabled)
	h.ok(glows, "la Hoja del alba brilla")
	alba.get_parent().free()
	var hm = HeroModel.new()
	var root: Node3D = hm.build()
	Models.dress_hero(hm, "arm_hojas")
	h.ok(hm.body.get_node_or_null("ElfArmorChest") != null and hm.body.get_node_or_null("ElfArmorSkirt") != null, "armadura en el torso del héroe")
	h.ok(hm.arm_l.get_node_or_null("ElfArmorPauldron") != null and hm.arm_r.get_node_or_null("ElfArmorPauldron") != null, "hombreras")
	Models.dress_hero(hm, "arm_hojas")
	h.eq(hm.body.get_children().filter(func(c): return String(c.name).begins_with("ElfArmor")).size(), 2, "no se duplica")
	Models.dress_hero(hm, "armhierro")
	h.ok(hm.body.get_node_or_null("ElfArmorChest") == null and hm.arm_r.get_node_or_null("ElfArmorPauldron") == null, "se quita al cambiar de armadura")
	root.free()


# ---------------------------------------------------------------- guardado
func _save(h) -> void:
	var w = World.new()
	var P = w.P
	P.inv.hoja_elfica = 2
	P.inv.arm_hojas = 1
	P.eq = {"arma": "hoja_alba", "baculo": "aprendiz", "armadura": "arm_hojas", "botas": null}
	P.fus = {"hoja_alba": {"e": "hielo", "r": 2, "lv": 1}}
	h.ok(Save.save(w, SAVE_PATH), "guarda")
	var w2 = World.new()
	h.ok(Save.load_game(w2, SAVE_PATH), "carga")
	var Q = w2.P
	h.eq(int(Q.inv.hoja_elfica), 2, "inventario: Hoja élfica")
	h.eq(int(Q.inv.arm_hojas), 1, "inventario: armadura")
	h.eq(Q.eq.arma, "hoja_alba", "equipada: Hoja del alba")
	h.eq(Q.eq.armadura, "arm_hojas", "equipada: armadura")
	h.eq(Q.fus, {"hoja_alba": {"e": "hielo", "r": 2, "lv": 1}}, "fusión en la espada élfica")
	# partida vieja (sin las claves nuevas): carga igual, con 0 de cada
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	for k in Gear.KEYS:
		raw.inv.erase(k)
	raw.eq = {"arma": "katana", "baculo": "aprendiz", "armadura": "armcuero", "botas": null}
	raw.fus = {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var w3 = World.new()
	h.ok(Save.load_game(w3, SAVE_PATH), "carga una partida sin equipo élfico")
	h.eq(int(w3.P.inv.hoja_elfica), 0, "0 Hojas élficas")
	h.eq(w3.P.eq.arma, "katana", "katana equipada")
	h.eq(w3.P.eq.armadura, "armcuero", "armadura de cuero")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
