## Crafting and spell fusion: port of can/pay (mundo.html:1562-1563), RECIPES + nearForge + craft
## (~1641-1648), nearArcana (1144), the inventory's okR filter (1756) and fuse(k,slot) (1034-1037).
## RECIPES comes from data/reference_tables.json (already mapped: d from EQUIP, st 'forja' for every EQUIP
## item except aprendiz/armcuero/botas, st 'arcana' for the h_* spells).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static func recipes() -> Array:
	return Ref.t("RECIPES")


static func recipe_index(id: String) -> int:
	var R := recipes()
	for i in R.size():
		if R[i].k == id:
			return i
	return -1


## const can=need=>P.adm.free||every(P.inv[k]>=v)
static func can(w, need: Dictionary) -> bool:
	if w.P.adm.free:
		return true
	for k in need:
		if int(w.P.inv.get(k, 0)) < int(need[k]):
			return false
	return true


## const pay=need=>{if(P.adm.free)return;P.inv[k]-=v}
static func pay(w, need: Dictionary) -> void:
	if w.P.adm.free:
		return
	for k in need:
		w.P.inv[k] -= int(need[k])


static func _pieces(w):
	if ResourceLoader.exists("res://scripts/sim/building.gd"):
		return load("res://scripts/sim/building.gd").pieces(w)
	var p = w.get("pieces")
	if p != null:
		return p
	return w.get_meta("pieces", {})


## const nearForge=()=>built forja within 5 m || village forge within 5 m
static func near_forge(w) -> bool:
	var P = w.P
	var ps = _pieces(w)
	for q in (ps.values() if typeof(ps) == TYPE_DICTIONARY else ps):
		if q.type == "forja" and JS.hypot(q.x - P.pos.x, q.z - P.pos.z) < 5:
			return true
	var V = w.village
	return V != null and V.has("fx") and JS.hypot(V.fx - P.pos.x, V.fz - P.pos.z) < 5


## const nearArcana=()=>Math.hypot(VILLAGE.ax-P.pos.x,VILLAGE.az-P.pos.z)<5
static func near_arcana(w) -> bool:
	var V = w.village
	return V != null and V.get("ax") != null and JS.hypot(V.ax - w.P.pos.x, V.az - w.P.pos.z) < 5


## okR (craft tab): can pay and is at the required station
static func ok_r(w, r: Dictionary) -> bool:
	if not can(w, r.need):
		return false
	var st = r.get("st")
	if st == null:
		return true
	if st == "elfica": # banco élfico (elf_gear.gd)
		return load("res://scripts/sim/elf_gear.gd").near_bench(w)
	return near_arcana(w) if st == "arcana" else near_forge(w)


## function craft(i) — accepts the RECIPES index or the item id. Returns true if crafted.
static func craft(w, id) -> bool:
	var i: int = id if typeof(id) == TYPE_INT else recipe_index(String(id))
	var R := recipes()
	if i < 0 or i >= R.size():
		return false
	var r: Dictionary = R[i]
	if not can(w, r.need):
		return false
	var st = r.get("st")
	if st == "forja" and not near_forge(w):
		w.msg("Necesitas estar junto a una forja")
		return false
	if st == "arcana" and not near_arcana(w):
		w.msg("Necesitas la mesa arcana de la aldea")
		return false
	if st == "elfica" and not load("res://scripts/sim/elf_gear.gd").near_bench(w):
		w.msg("Necesitas un banco élfico: en el santuario élfico o junto a un mercader élfico")
		return false
	pay(w, r.need)
	var made := int(r.get("n", 1)) # "n": recetas que dan varias unidades (flechas, arrojadizas: ranged_data.gd)
	w.P.inv[r.k] += made
	w.msg("Fabricado: " + Ref.item_name(r.k) + (" ×%d" % made if made > 1 else ""))
	load("res://scripts/audio/sfx.gd").play(w, "craft", w.P.pos + Vector3(0, 1.0, 0)) # scripts/audio/sfx.gd
	_combat().gain_xp(w, 25 if st != null else 8)
	_combat().q_event(w, "craft", r.k)
	return true


## function fuse(k,slot): fuse a spell item (h_*) into the weapon equipped in `slot`.
static func fuse(w, k: String, slot: String) -> void:
	var P = w.P
	var wid = P.eq.get(slot)
	var FUSE: Dictionary = Ref.t("FUSE")
	if wid == null or not FUSE.has(k) or not (int(P.inv.get(k, 0)) > 0):
		return
	var e: String = FUSE[k]
	P.inv[k] -= 1
	var cur = P.fus.get(wid)
	var r: int = mini(5, int(P.adm.rar)) if P.adm.rar >= 0 else load("res://scripts/sim/mobs.gd").roll_w(w, Ref.t("FUS_W"))
	var FEL: Dictionary = Ref.t("FEL")
	var RARS: Array = Ref.t("RARS")
	if cur != null and cur.e == e:
		cur.lv = mini(5, int(cur.lv) + 1)
		cur.r = maxi(int(cur.r), r)
		w.msg("Fusión mejorada: %s nv %d · %s" % [FEL[e].n, cur.lv, RARS[cur.r].n])
	else:
		P.fus[wid] = {"e": e, "r": r, "lv": 1}
		w.msg("¡Fusión! %s de %s · %s" % [Ref.item_name(wid), String(FEL[e].n).to_lower(), RARS[r].n])
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1.1, 0), "c": FEL[e].c})
	w.fx({"k": "flash", "p": P.pos + Vector3(0, 1.1, 0), "c": FEL[e].c})
