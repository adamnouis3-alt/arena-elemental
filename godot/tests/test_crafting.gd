## crafting.gd (mundo.html 1562-1563 can/pay, 1641-1648 RECIPES/nearForge/craft, 1144 nearArcana,
## 1034-1037 fuse). Station checks use a hand-made village dict in an empty World (fx/fz forge, ax/az table)
## and a built 'forja' piece; quest event 'craft' on quest 6 "El arte de la forja".
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Cr := preload("res://scripts/sim/crafting.gd")
const Ref := preload("res://scripts/data/ref_data.gd")


func run(h) -> void:
	recipes_table(h)
	craft_tests(h)
	fuse_tests(h)
	h.finished = true


func recipes_table(h) -> void:
	var R: Array = Cr.recipes()
	h.eq(R.size(), 48 + load("res://scripts/data/ranged_data.gd").RECIPES.size() + load("res://scripts/sim/elf_gear.gd").RECIPES.size() + load("res://scripts/sim/flight.gd").RECIPES.size() + load("res://scripts/data/husbandry_data.gd").RECIPES.size() + 8 + 32 + 1, "24 recipes + 24 weapon-rarity upgrades (weapon_tiers.gd) + the ranged, elven and husbandry (cubo, cuerda) ones appended")
	h.eq(R[0].k, "pocion", "recipe 0 pocion")
	h.eq(R[0].need, {"bayas": 3.0, "cristal": 1.0}, "pocion needs 3 bayas + 1 cristal")
	h.eq(R[Cr.recipe_index("aprendiz")].get("st"), null, "aprendiz needs no station")
	h.eq(R[Cr.recipe_index("botas")].get("st"), null, "botas need no station")
	h.eq(R[Cr.recipe_index("espada")].st, "forja", "espada needs the forge")
	h.eq(R[Cr.recipe_index("armhierro")].st, "forja", "armhierro needs the forge")
	h.eq(R[Cr.recipe_index("h_rayo")].st, "arcana", "h_rayo needs the arcane table")


func new_world() -> Object:
	var w = World.new()
	w.spawning = false
	w.village = {"x": 0.0, "z": 0.0, "h": 0.0, "fx": 100.0, "fz": 0.0, "ax": -100.0, "az": 0.0, "nx": 3.0, "nz": 2.0}
	w.P.pos = Vector3(0, 0, 40)
	return w


func craft_tests(h) -> void:
	var w = new_world()
	var P = w.P
	# pocion, no station
	h.eq(Cr.craft(w, "pocion"), false, "cannot craft pocion without materials")
	h.eq(w.msgs.size(), 0, "missing materials: silent (no message)")
	P.inv.bayas = 4
	P.inv.cristal = 2
	h.eq(Cr.ok_r(w, Cr.recipes()[0]), true, "okR pocion")
	h.eq(Cr.craft(w, 0), true, "craft pocion by index")
	h.eq(P.inv.pocion, 1, "+1 pocion")
	h.eq(P.inv.bayas, 1, "-3 bayas")
	h.eq(P.inv.cristal, 1, "-1 cristal")
	h.eq(w.last_msg(), "Fabricado: Poción de vida", "craft message")
	h.eq(P.xp, 8, "no-station craft gives 8 XP")
	# elixir
	P.inv.bayas = 2
	h.eq(Cr.craft(w, "elixir"), true, "craft elixir")
	h.eq(P.inv.elixir, 1, "+1 elixir")
	h.eq([P.inv.bayas, P.inv.cristal], [0, 0], "elixir paid 2 bayas + 1 cristal")
	# granpocion
	P.inv.pocion = 2
	P.inv.quitina = 1
	h.eq(Cr.craft(w, "granpocion"), true, "craft granpocion")
	h.eq([P.inv.granpocion, P.inv.pocion, P.inv.quitina], [1, 0, 0], "granpocion deltas")
	# forge recipes
	P.inv.hierro = 5
	P.inv.madera = 1
	var xp0: int = P.xp
	h.eq(Cr.craft(w, "espada"), false, "espada refused away from a forge")
	h.eq(w.last_msg(), "Necesitas estar junto a una forja", "forge message")
	h.eq([P.inv.hierro, P.inv.madera, P.inv.espada], [5, 1, 0], "nothing paid when refused")
	P.pos = Vector3(100 - 4.9, 0, 0)
	h.eq(Cr.near_forge(w), true, "within 5 m of the village forge")
	P.q.i = 5 # "El arte de la forja"
	P.q.n = 0
	P.q.done = false
	h.eq(Cr.craft(w, "espada"), true, "espada crafted at the forge")
	h.eq([P.inv.hierro, P.inv.madera, P.inv.espada], [0, 0, 1], "espada deltas")
	h.eq(P.xp - xp0, 25, "station craft gives 25 XP")
	h.eq(P.q.done, true, "craft event completes 'El arte de la forja'")
	# built forge piece
	P.pos = Vector3(500, 0, 500)
	h.eq(Cr.near_forge(w), false, "far from any forge")
	var ps = Cr._pieces(w)
	ps["p1"] = {"id": "p1", "type": "forja", "x": 503.0, "z": 503.0}
	h.eq(Cr.near_forge(w), true, "built forja within 5 m counts")
	P.inv.cuero = 6
	h.eq(Cr.craft(w, "armcuero"), true, "armcuero needs no station")
	h.eq([P.inv.cuero, P.inv.armcuero], [0, 1], "armcuero deltas")
	# arcane table
	P.inv.chispa = 2
	P.inv.cristal = 2
	h.eq(Cr.craft(w, "h_fuego"), false, "spell refused away from the arcane table")
	h.eq(w.last_msg(), "Necesitas la mesa arcana de la aldea", "arcana message")
	P.pos = Vector3(-100 + 4.0, 0, 0)
	h.eq(Cr.near_arcana(w), true, "near the arcane table")
	h.eq(Cr.craft(w, "h_fuego"), true, "h_fuego crafted at the table")
	h.eq([P.inv.chispa, P.inv.cristal, P.inv.h_fuego], [0, 0, 1], "h_fuego deltas")
	h.ok(w.msgs.has("Fabricado: " + Ref.item_name("h_fuego")), "h_fuego message")
	h.eq(w.last_msg(), "¡Nivel 2! Más vida, maná y daño", "8+8+8+25+8+25 = 82 XP ≥ 65 → level 2")
	# admin free crafting
	P.adm.free = true
	h.eq(Cr.craft(w, "pocion"), true, "adm.free crafts without materials")
	h.eq(P.inv.bayas, 0, "adm.free pays nothing")
	P.adm.free = false


func fuse_tests(h) -> void:
	var w = new_world()
	var P = w.P
	P.inv.h_fuego = 2
	P.adm.rar = 2
	Cr.fuse(w, "h_fuego", "arma")
	h.eq(P.fus.katana, {"e": "fuego", "r": 2, "lv": 1}, "katana fused with fuego")
	h.eq(w.last_msg(), "¡Fusión! Katana de fuego · " + String(Ref.t("RARS")[2].n), "fusion message")
	P.adm.rar = 1
	Cr.fuse(w, "h_fuego", "arma")
	h.eq(P.fus.katana, {"e": "fuego", "r": 2, "lv": 2}, "same element: level up, rarity kept at max")
	h.eq(w.last_msg(), "Fusión mejorada: Fuego nv 2 · " + String(Ref.t("RARS")[2].n), "fusion upgrade message")
	h.eq(P.inv.h_fuego, 0, "spells consumed")
	Cr.fuse(w, "h_fuego", "arma")
	h.eq(P.fus.katana.lv, 2, "no spell left: nothing happens")
	# random rarity from FUS_W uses the world rnd stream
	P.adm.rar = -1
	P.inv.h_hielo = 1
	var a0: int = w.rnd.a
	Cr.fuse(w, "h_hielo", "baculo")
	h.ok(w.rnd.a != a0, "rollW(FUS_W) draws rnd()")
	h.eq(P.fus.aprendiz.e, "hielo", "staff fused with hielo")
