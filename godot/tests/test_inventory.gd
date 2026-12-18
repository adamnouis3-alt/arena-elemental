## Inventory / gear (mundo.html USE ~1632-1641, equip/unequip/useItem/eat ~1642-1645, swapHand ~1432,
## fuse ~1034, RAR/icat/itipo ~1724-1735, refreshInv bag order/stats ~1756-1772, renderHot ~1874,
## load rules ~2285-2291). Checks counts (no stack cap in the reference), every USE effect and its
## message, clamps, eat priority, equip/unequip per slot and the stats the reference derives from P.eq:
## melee damage (WPN dmg), magic multiplier wMul, armorK on damage taken, spdMul.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Ref := preload("res://scripts/data/ref_data.gd")


func run(h) -> void:
	var w = World.new()
	var P = w.P

	# ---- counts / stacking ----
	h.eq(P.inv.size(), Ref.t("ITEMS").size(), "one counter per ITEMS id")
	h.eq(Inv.count(P, "madera"), 0, "starts at 0")
	Inv.add(P, "madera", 7)
	h.eq(Inv.count(P, "madera"), 7, "add 7")
	h.eq(Inv.remove(P, "madera", 10), false, "remove more than owned fails")
	h.eq(Inv.count(P, "madera"), 7, "failed remove leaves the count")
	h.eq(Inv.remove(P, "madera", 3), true, "remove 3")
	h.eq(Inv.count(P, "madera"), 4, "4 left")
	Inv.add(P, "madera", 100000)
	h.eq(Inv.count(P, "madera"), 100004, "no stack limit in the reference")
	P.inv.madera = 0

	# ---- consumables ----
	h.eq(Inv.use_item(w, "pocion"), false, "no potion")
	h.eq(w.last_msg(), "No tienes pociones", "no potion message")
	var nm: int = w.msgs.size()
	h.eq(Inv.use_item(w, "bayas"), false, "no bayas")
	h.eq(w.msgs.size(), nm, "no message for other missing items")
	h.eq(Inv.use_item(w, "madera"), false, "materials are not usable")
	P.inv.pocion = 2
	P.hp = 40.0
	h.eq(Inv.use_item(w, "pocion"), true, "potion used")
	h.near(P.hp, 90, 1e-9, "potion +50")
	h.eq(w.last_msg(), "Poción de vida: +50 de vida", "potion message")
	h.eq(Inv.count(P, "pocion"), 1, "one potion consumed")
	P.hp = 80.0
	Inv.use_item(w, "pocion")
	h.near(P.hp, 100, 1e-9, "hp clamped to MHP")
	P.inv.bayas = 1
	P.food = 50.0
	P.water = 50.0
	Inv.use_item(w, "bayas")
	h.near(P.food, 60, 1e-9, "bayas +10 food")
	h.near(P.water, 55, 1e-9, "bayas +5 water")
	h.eq(w.last_msg(), "Comes bayas", "bayas message")
	P.inv.bayas = 1
	P.food = 98.0
	P.water = 99.0
	Inv.use_item(w, "bayas")
	h.near(P.food, 100, 1e-9, "food clamped to 100")
	h.near(P.water, 100, 1e-9, "water clamped to 100")
	P.inv.carne = 1
	P.hp = 3.0
	P.food = 10.0
	Inv.use_item(w, "carne")
	h.near(P.hp, 7, 1e-9, "carne fresca: +4 de vida (inventory_ops.gd)")
	h.near(P.food, 32, 1e-9, "carne fresca: +22 de hambre")
	h.eq(w.last_msg(), "Carne cruda… mejor ásala en una hoguera", "raw meat message")
	P.inv.asado = 1
	P.hp = 50.0
	P.food = 10.0
	Inv.use_item(w, "asado")
	h.near(P.food, 70, 1e-9, "asado: +60 de hambre")
	h.near(P.hp, 70, 1e-9, "asado: +20 de vida")
	P.inv.elixir = 1
	P.mp = 5.0
	Inv.use_item(w, "elixir")
	h.near(P.mp, P.mmp(), 1e-9, "elixir fills mana")
	h.near(P.elix_t, 40, 1e-9, "elixir 40 s")
	h.eq(w.last_msg(), "Elixir: maná al máximo", "elixir message")
	P.inv.nucleo = 1
	P.hp = 10.0
	Inv.use_item(w, "nucleo")
	h.near(P.mhp(), 125, 1e-9, "nucleo +25 max hp")
	h.near(P.hp, 125, 1e-9, "nucleo heals to new max")
	h.eq(w.last_msg(), "El núcleo arde en ti: +25 de vida máxima para siempre", "nucleo message")
	P.inv.colmillo = 1
	Inv.use_item(w, "colmillo")
	h.eq(int(P.bonus.pet), 1, "colmillo bonus.pet")
	h.eq(P.max_pets(), 2, "one more pet")
	P.inv.pluma = 1
	Inv.use_item(w, "pluma")
	h.eq(int(P.bonus.fly), 1, "pluma bonus.fly")
	P.inv.granpocion = 1
	P.hp = 5.0
	Inv.use_item(w, "granpocion")
	h.near(P.hp, 125, 1e-9, "gran poción: hp to max")
	h.eq(w.last_msg(), "Gran poción: vida al máximo", "granpocion message")
	P.dead = 1.0
	P.inv.pocion = 1
	h.eq(Inv.use_item(w, "pocion"), false, "dead: no item use")
	h.eq(Inv.count(P, "pocion"), 1, "dead: nothing consumed")
	P.dead = 0.0

	# ---- eat priority ----
	P.inv.asado = 1
	P.inv.bayas = 1
	P.inv.carne = 1
	Inv.eat(w)
	h.eq(Inv.count(P, "asado"), 0, "eat: asado first")
	Inv.eat(w)
	h.eq(Inv.count(P, "bayas"), 0, "eat: then bayas")
	h.eq(Inv.count(P, "carne"), 1, "carne kept while bayas exist")
	Inv.eat(w)
	h.eq(Inv.count(P, "carne"), 0, "eat: carne last")
	Inv.eat(w)
	h.eq(w.last_msg(), "No tienes comida: recoge bayas o caza", "no food message")

	# ---- equipment and stats ----
	h.eq(P.eq.arma, "katana", "starting weapon")
	h.eq(P.eq.baculo, "aprendiz", "starting staff")
	h.eq(Inv.stats(P)[2][3], "20", "Daño 20 with katana")
	P.inv.espada = 1
	P.hand = "baculo"
	h.eq(Inv.equip(w, "espada"), true, "equip espada")
	h.eq(P.eq.arma, "espada", "espada in arma slot")
	h.eq(Inv.count(P, "katana"), 1, "katana back to inventory")
	h.eq(Inv.count(P, "espada"), 0, "espada left inventory")
	h.eq(P.hand, "arma", "equipping a weapon puts it in hand")
	h.eq(w.last_msg(), "Equipado: " + Ref.item_name("espada"), "equip message")
	h.eq(P.held_w(), "espada", "held weapon")
	h.eq(int(Ref.wpn(P.held_w()).dmg), 27, "espada damage 27")
	h.eq(Inv.stats(P)[2][3], "27", "stats Daño 27")
	h.eq(Inv.equip(w, "madera"), false, "non-equipment cannot be equipped")

	P.inv.cetro = 1
	Inv.equip(w, "cetro")
	h.eq(P.eq.baculo, "cetro", "cetro in baculo slot")
	h.eq(P.hand, "baculo", "staff in hand")
	h.eq(Inv.count(P, "aprendiz"), 1, "aprendiz back to inventory")
	h.near(P.w_mul(), 1.4, 1e-9, "cetro magic x1.4")
	h.eq(Inv.stats(P)[3][3], "+40 %", "stats Magia +40 %")
	P.inv.astral = 1
	Inv.equip(w, "astral")
	h.near(P.w_mul(), 1.65, 1e-9, "astral magic x1.65")
	h.eq(Inv.count(P, "cetro"), 1, "cetro back")

	h.near(P.armor_k(), 0.0, 1e-9, "no armour")
	P.inv.armcuero = 1
	Inv.equip(w, "armcuero")
	h.near(P.armor_k(), 0.15, 1e-9, "armcuero 15 %")
	P.hp = 125.0
	PlayerSim.damage_player(w, 100)
	h.near(P.hp, 125 - 85, 1e-9, "armcuero: 100 dmg -> 85")
	P.inv.armhierro = 1
	Inv.equip(w, "armhierro")
	h.near(P.armor_k(), 0.3, 1e-9, "armhierro 30 %")
	h.eq(Inv.count(P, "armcuero"), 1, "armcuero back")
	h.eq(Inv.stats(P)[4][3], "30 %", "stats Defensa 30 %")
	P.hp = 125.0
	PlayerSim.damage_player(w, 100)
	h.near(P.hp, 125 - 70, 1e-9, "armhierro: 100 dmg -> 70")
	P.hp = 125.0

	h.near(P.spd_mul(), 1.0, 1e-9, "no boots")
	P.inv.botas = 1
	Inv.equip(w, "botas")
	h.near(P.spd_mul(), 1.15, 1e-9, "botas +15 % speed")
	h.eq(P.hand, "baculo", "boots do not change the hand")
	Inv.unequip(w, "botas")
	h.near(P.spd_mul(), 1.0, 1e-9, "unequipped boots")
	h.eq(Inv.count(P, "botas"), 1, "boots back")
	h.eq(w.last_msg(), "Te quitas: " + Ref.item_name("botas"), "unequip message")
	nm = w.msgs.size()
	Inv.unequip(w, "botas")
	h.eq(w.msgs.size(), nm, "unequip empty slot: nothing")
	Inv.unequip(w, "armadura")
	h.near(P.armor_k(), 0.0, 1e-9, "armour removed")
	Inv.unequip(w, "arma")
	h.eq(P.held_w(), "puno", "no weapon: fists")
	h.eq(Inv.stats(P)[2][3], "7", "stats Daño 7 (puño)")
	Inv.unequip(w, "baculo")
	h.near(P.w_mul(), 1.0, 1e-9, "no staff: x1")
	h.eq(Inv.stats(P)[3][3], "—", "stats Magia —")

	# ---- swap hand ----
	P.hand = "baculo"
	Inv.swap_hand(w)
	h.eq(P.hand, "arma", "X: to weapon")
	h.eq(w.last_msg(), "Empuñas: Puños", "fists message")
	Inv.swap_hand(w)
	h.eq(w.last_msg(), "Empuñas: sin báculo", "no staff message")
	Inv.equip(w, "katana")
	Inv.equip(w, "aprendiz")
	P.hand = "baculo"
	Inv.swap_hand(w)
	h.eq(w.last_msg(), "Empuñas: " + Ref.item_name("katana"), "weapon name message")

	# ---- hotbar ----
	P.el = 1
	var hi: Dictionary = Inv.hot_info(w)
	h.eq(hi.mag, false, "weapon in hand: hotbar dimmed")
	h.near(hi.opacity, 0.4, 1e-9, "opacity .4")
	h.eq(hi.title, "⚔ " + Ref.item_name("katana"), "weapon line")
	P.hand = "baculo"
	hi = Inv.hot_info(w)
	h.eq(hi.mag, true, "staff in hand")
	h.eq(hi.sel, 1, "selected element slot")
	h.eq(hi.title, "Rayo", "nombre del elemento (P.el 1 = rayo)")
	h.eq(hi.sub, "· tu báculo no tiene núcleo de rayo · Q: siguiente elemento · X: arma", "sin núcleo de rayo: lo dice (grimoire.gd)")
	P.nuc["aprendiz"] = ["rayo"]
	P.spl["rayo"] = [0, 2]
	h.eq(Inv.hot_info(w).sub, "· clic: Bola de rayo 10 · clic dcho: Descarga del cielo (sin tomo) · R: Tormenta eléctrica 100 · F: Escudo arcano (sin tomo) · X: arma", "con núcleo: costes y los que faltan por aprender")
	load("res://scripts/sim/grimoire.gd").unlock_all(P)
	hi = Inv.hot_info(w)
	h.eq(hi.sub, "· clic: Bola de rayo 10 · clic dcho: Descarga del cielo 33 · R: Tormenta eléctrica 100 · F: Escudo arcano 20 · X: arma", "hechizos y costes")

	# ---- fusion ----
	P.inv.h_fuego = 2
	P.adm.rar = 2
	Inv.fuse(w, "h_fuego", "arma")
	h.eq(P.fus.katana, {"e": "fuego", "r": 2, "lv": 1}, "fusion created")
	h.eq(w.last_msg(), "¡Fusión! %s de fuego · Raro" % Ref.item_name("katana"), "fusion message")
	P.adm.rar = 1
	Inv.fuse(w, "h_fuego", "arma")
	h.eq(int(P.fus.katana.lv), 2, "same element levels up")
	h.eq(int(P.fus.katana.r), 2, "rarity keeps the max")
	h.eq(w.last_msg(), "Fusión mejorada: Fuego nv 2 · Raro", "upgrade message")
	h.eq(Inv.count(P, "h_fuego"), 0, "scrolls consumed")
	P.adm.rar = -1

	# ---- rarity / categories / bag ----
	h.eq(Inv.rar("vacio"), 4, "vacio legendary (6 rarezas: weapon_tiers.gd)")
	h.eq(Inv.rar("madera"), 0, "madera common")
	h.eq(Inv.itipo("katana"), "Arma cuerpo a cuerpo · Normal", "katana type line (la básica es Normal)")
	h.eq(Inv.itipo("madera"), "Material · Normal", "madera type line")
	h.eq(Inv.itipo("nucleo"), "Trofeo de jefe · Legendario", "trophy type line")
	h.eq(Inv.itipo("h_rayo"), "Hechizo de fusión · Raro", "spell type line")
	h.eq(Inv.icat("pocion"), "con", "potion consumable")
	h.eq(Inv.icat("chispa"), "mag", "essence magic")
	h.eq(Inv.icat("pluma"), "mat", "trophy listed with materials (icat)")
	for k in P.inv:
		P.inv[k] = 0
	P.inv.madera = 3
	P.inv.oro = 1
	P.inv.pocion = 1
	P.inv.daga = 1
	P.inv.mandoble = 1
	P.inv.chispa = 1
	# dagas y mandoble son los dos Normal (weapon_tiers.gd): empate → orden de ITEMS
	h.eq(Inv.bag(P), ["daga", "mandoble", "chispa", "pocion", "oro", "madera"], "bag order: eq, mag, con, mat; rarity desc")
	h.eq(Inv.bag(P, "mat"), ["oro", "madera"], "bag filter")
	h.eq(Inv.bag_pad(6), 18, "pad to 24 cells")
	h.eq(Inv.bag_pad(25), 7, "pad to a multiple of 8")
	h.eq(Inv.stats(P)[5][3], "+0 %", "level bonus at lvl 1")

	# ---- persistence ----
	var s: Dictionary = Inv.serialize_gear(P)
	var w2 = World.new()
	Inv.deserialize_gear(w2.P, s)
	h.eq(w2.P.inv.mandoble, 1, "inv restored")
	h.eq(w2.P.eq.arma, "katana", "eq restored")
	h.eq(w2.P.fus.katana.lv, 2, "fusion restored")
	var w3 = World.new()
	Inv.deserialize_gear(w3.P, {"inv": {"madera": -4, "oro": 2.9}, "eq": {"arma": "cetro", "baculo": null, "armadura": "botas", "botas": "botas"}})
	h.eq(w3.P.inv.madera, 0, "negative counts clamp to 0")
	h.eq(w3.P.inv.oro, 2, "counts truncated (|0)")
	h.eq(w3.P.eq.baculo, "cetro", "old save: staff in arma slot moves to baculo")
	h.eq(w3.P.eq.arma, "katana", "no kit: starter katana")
	h.eq(w3.P.eq.armadura, null, "wrong-slot item dropped")
	h.eq(w3.P.eq.botas, "botas", "valid slot kept")
	h.eq(w3.P.inv.aprendiz, 1, "no kit + staff present: aprendiz goes to inv")
	h.finished = true
