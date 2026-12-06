## Armas por rareza (weapon_tiers.gd): 6 rarezas por arma básica, daño creciente, recetas de mejora en la forja,
## botín (las míticas solo de criaturas míticas/únicas y jefes), precios, rareza en la mochila y modelos de Blender.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const WT := preload("res://scripts/data/weapon_tiers.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Civs := preload("res://scripts/sim/civs.gd")
const HM := preload("res://scripts/game/hero_model.gd")


func run(h) -> void:
	tables(h)
	rarity(h)
	recipes(h)
	drops(h)
	prices(h)
	models(h)
	h.finished = true


func new_world():
	var w = World.new()
	w.spawning = false
	return w


func tables(h) -> void:
	h.eq(WT.NAMES, ["Normal", "Poco común", "Raro", "Épico", "Legendario", "Mítico"], "6 rarezas")
	var WPN: Dictionary = Ref.t("WPN")
	var ITEMS: Dictionary = Ref.t("ITEMS")
	var EQ: Dictionary = Ref.t("EQUIP")
	for b in WT.BASES:
		var prev := 0
		for r in 6:
			var id := WT.id_of(b, r)
			h.ok(WPN.has(id) and ITEMS.has(id) and EQ.has(id), "existe " + id)
			h.eq(WT.tier(id), r, "rareza de " + id)
			h.eq(WT.base_of(id), b, "básica de " + id)
			h.eq(String(WPN[id].t), String(WPN[b].t), "mismo tipo de ataque " + id)
			h.ok(int(WPN[id].dmg) > prev, "más daño que la anterior: " + id)
			prev = int(WPN[id].dmg)
			if r > 0:
				h.eq(String(EQ[id].s), "arma", "se equipa como arma " + id)
	h.eq(String(ITEMS["katana_r3"].n), "Katana de glicinia", "nombre épico")
	h.eq(int(WPN["katana_r5"].dmg), 52, "katana mítica: 20 × 2,6")
	h.eq(WT.tier("madera"), -1, "no es un arma")
	h.eq(WT.tier("katana_r9"), -1, "rareza inexistente")
	h.eq(WT.tier("carmesi"), 4, "las de jefe son legendarias")


func rarity(h) -> void:
	h.eq(Inv.RNAME.size(), 6, "6 nombres de rareza en la mochila")
	h.eq(Inv.rar("katana"), 0, "katana normal")
	h.eq(Inv.rar("espada_r2"), 2, "espada rara")
	h.eq(Inv.rar("vacio"), 4, "arma de jefe legendaria")
	h.eq(Inv.rar("nucleo"), 4, "trofeo legendario")
	h.eq(Inv.itipo("lanza_r5"), "Arma cuerpo a cuerpo · Mítico", "línea de tipo")
	h.eq(Inv.itipo("madera"), "Material · Normal", "material normal")


func recipes(h) -> void:
	var ups: Array = []
	for r in Ref.t("RECIPES"):
		if r.get("up", false):
			ups.append(r)
	h.eq(ups.size(), 24, "24 mejoras (6 armas × 4 rarezas forjables)")
	for r in ups:
		h.ok(WT.tier(r.k) >= 1 and WT.tier(r.k) <= 4, "mejora forjable: " + String(r.k))
		h.eq(String(r.st), "forja", "en la forja: " + String(r.k))
		var prev := WT.id_of(WT.base_of(r.k), WT.tier(r.k) - 1)
		h.eq(int(r.need.get(prev, 0)), 1, "pide la anterior: " + String(r.k))
	for b in WT.BASES:
		h.eq(load("res://scripts/sim/crafting.gd").recipe_index(WT.id_of(b, 5)), -1, "la mítica no se forja: " + b)
	var lg: Dictionary = {}
	for r in ups:
		if r.k == "katana_r4":
			lg = r.need
	h.eq(int(lg.get("nucleo", 0)), 1, "la legendaria pide trofeo de jefe")
	# forjar una mejora junto a la forja
	var w = new_world()
	var P = w.P
	P.inv["katana"] = 1
	P.inv["hierro"] = 4
	P.inv["cuero"] = 2
	w.village = {"fx": P.pos.x, "fz": P.pos.z}
	h.ok(load("res://scripts/sim/crafting.gd").craft(w, "katana_r1"), "forja la katana de jade")
	h.eq(int(P.inv["katana_r1"]), 1, "katana de jade en la mochila")
	h.eq(int(P.inv["katana"]), 0, "gasta la katana normal")


func drops(h) -> void:
	var w = new_world()
	var c := Vector3(10, 0, 10)
	# jefe: siempre suelta un arma épica o mejor
	var best := 0
	for i in 40:
		w.loot.clear()
		var id := WT.drop(w, {"kind": "alfa", "rar": 0, "boss": true}, c)
		h.ok(id != "" and WT.tier(id) >= 3, "jefe suelta épica o mejor (%d)" % i)
		best = maxi(best, WT.tier(id))
		h.eq(w.loot.size(), 1, "aparece en el suelo")
	h.ok(best >= 4, "algún jefe suelta legendaria o mítica")
	# criatura normal: pocas armas y nunca épicas ni míticas
	var n := 0
	for i in 2000:
		var id := WT.drop(w, {"kind": "lobo", "rar": 0}, c)
		if id != "":
			n += 1
			h.ok(WT.tier(id) <= 2, "criatura común: como mucho rara")
	h.ok(n > 20 and n < 140, "criatura común: ~3 %% de las veces (%d de 2000)" % n)
	# mascotas y gólems no sueltan nada
	h.eq(WT.drop(w, {"kind": "lobo", "rar": 6, "tame": true}, c), "", "mascota no suelta")
	h.eq(WT.drop(w, {"kind": "golem", "rar": 0}, c), "", "gólem no suelta")
	# no toca el generador del mundo
	var w2 = new_world()
	var w3 = new_world()
	for i in 50:
		WT.drop(w2, {"kind": "lobo", "rar": 5}, c)
	h.eq(w2.r(), w3.r(), "el botín de armas no mueve w.r()")


func prices(h) -> void:
	var prev := 0
	for r in 6:
		var p := Civs.price(WT.id_of("katana", r))
		h.ok(p > prev, "precio sube con la rareza (%d)" % r)
		prev = p
	h.eq(Civs.price("katana"), 60, "katana normal: precio de siempre")


func models(h) -> void:
	var TK = load("res://scripts/game/toon_kit.gd")
	var was: bool = TK._active
	TK._active = true # the Blender weapons are the anime style's (hero_model.gd w_mesh); classic keeps Oathless
	_models(h)
	TK._active = was


func _models(h) -> void:
	for b in WT.BASES:
		for r in 6:
			var id := WT.id_of(b, r)
			var g: Node3D = HM.w_mesh(id)
			h.ok(g.get_meta("glb", false), "modelo de Blender: " + id)
			h.eq(int(g.get_meta("tier", -1)), r, "rareza en el modelo: " + id)
			h.ok(g.find_child("Blade", true, false) != null, "tiene hoja: " + id)
			if r >= 2:
				h.ok(g.find_child("Sparks", true, false) != null, "partículas desde rara: " + id)
			g.free()
