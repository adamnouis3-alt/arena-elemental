## Inventory and gear logic (no drawing): mundo.html ~1632-1644 (USE, equip, unequip, useItem, eat),
## ~1432 swapHand, ~1034 fuse, ~1720-1735 rarity/category tables, ~1756-1772 bag list and stats,
## ~1874 renderHot, ~2285-2291 load sanitising of inv/eq/hand/fus.
##
## API (all static; `w` = World, `P` = w.P):
##   count(P,k) / add(P,k,n) / remove(P,k,n)->bool    item counts. The reference has NO stack limit:
##                                                    P.inv[k] is an unbounded integer per item id.
##   can_use(k) / use_label(k)                         has a USE action / its button text (Comer, Beber, Absorber, Equipar)
##   use_item(w,k)                                     useItem: consumes 1, applies effect, clamps food/water/hp, msg
##   eat(w)                                            R: asado > bayas > carne, else 'No tienes comida…'
##   equip(w,k) = use_item(w,k) for EQUIP items        old item of that slot returns to inv; arma/baculo also set P.hand
##   unequip(w,slot)                                   'Te quitas: …', item back to inv
##   swap_hand(w)                                      X: arma <-> baculo, 'Empuñas: …'
##   fuse(w,k,slot)                                    spell scroll + equipped arma/baculo (FUS_W rarity, levels to 5)
##   rar(k) / rar_name(k) / icat(k) / itipo(k)         rarity 0..5 (RAR / weapon_tiers), Normal…Mítico, category eq/mag/con/mat, type line
##   IDESC / SLOTN / TROF / SLOTS                      description strings, slot names, boss trophies, slot order + labels
##   bag(P, fil) -> Array[String]                      owned item ids filtered ('all','eq','con','mag','mat') in panel order
##   bag_pad(n) -> int                                 empty cells after n items (max(24, ceil(n/8)*8) - n)
##   stats(P) -> Array[[icon,color,label,value]]       #ivstats rows (Vida, Maná, Daño, Magia, Defensa, Nivel)
##   hot_info(w, touch) -> Dictionary                  renderHot: {sel, mag, opacity, title, sub}
##   serialize_gear(P) / deserialize_gear(P, s)        save fields inv/eq/hand/fus/kit and the load rules
## Item rarity (RAR) is display-only in the reference: it never changes stats. Stats come only from the
## equipped ids via P.w_mul() (STF mul), P.armor_k() (armcuero .15 / armhierro .3), P.spd_mul() (botas 1.15)
## and WPN[eq.arma].dmg; fusion rarity/level changes fusion damage via combat.fus_bonus.
## Not in the reference (so not here): dropping items, selling, stack caps, hotbar item slots.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

## const RAR={…} (mundo.html ~1724)
## 6 rarezas (Normal … Mítico, scripts/data/weapon_tiers.gd): lo que era Legendario (3) pasa a 4; las armas
## cuerpo a cuerpo toman la rareza de su versión (katana = Normal, katana_r3 = Épico).
const RAR := {"cristal": 1, "hierro": 1, "oro": 2, "seda": 1, "quitina": 1, "pocion": 1, "elixir": 1, "granpocion": 2, "nucleo": 4, "colmillo": 4, "pluma": 4, "baston": 1, "cetro": 2, "astral": 4,
	"armcuero": 1, "armhierro": 2, "botas": 1, "chispa": 1, "veneno": 1, "fhielo": 1, "nrayo": 2, "oscura": 2, "h_fuego": 2, "h_rayo": 2, "h_veneno": 2, "h_hielo": 2, "h_oscuro": 2}
const RNAME := ["Normal", "Poco común", "Raro", "Épico", "Legendario", "Mítico"]
const WT := preload("res://scripts/data/weapon_tiers.gd")
## const IDESC={…} (mundo.html ~1726-1732)
const IDESC := {"madera": "Material básico. Tala árboles (E) para conseguirla.", "piedra": "Material de construcción. Pica rocas (E).", "bayas": "Fruta de los arbustos. Comer: +10 de hambre y +5 de sed.",
	"carne": "Cae de los animales. Carne fresca: +22 de hambre y +4 de vida; asada en una hoguera da mucho más.", "asado": "Carne asada en la hoguera, jugosa y con su punto de ahumado. Comer: +60 de hambre y +20 de vida.", "cristal": "Cristal mágico. Sale a veces al picar rocas y de los espectros.",
	"pocion": "Cura 50 de vida al instante (tecla T).", "elixir": "Llena el maná y lo regenera el doble durante 40 s.", "granpocion": "Cura toda la vida al instante.",
	"nucleo": "Trofeo del Titán de Magma. Absórbelo para +25 de vida máxima o fórjalo en la Katana carmesí.", "colmillo": "Trofeo del Lobo Alfa. Absórbelo para potenciar a tus mascotas o fórjalo en el Hacha de escarcha.",
	"pluma": "Trofeo del Wyvern de Tormenta. Absórbela para volar gastando menos maná o fórjala en el Mandoble del vacío.", "cuero": "Piel de lobos, jabalíes, ciervos y osos.", "hierro": "Mineral de las rocas con vetas rojizas.",
	"oro": "Mineral raro de las rocas doradas, más común en las alturas.", "seda": "La sueltan las arañas gigantes.", "quitina": "Caparazón de los escorpiones gigantes.", "chispa": "Esencia de fuego. La sueltan los goblins chamanes, el Rey goblin y el Titán de Magma.", "veneno": "De arañas y escorpiones gigantes (y algún goblin explorador).", "fhielo": "De osos y del Lobo Alfa.", "nrayo": "Del Wyvern de Tormenta (el dragón eléctrico) y, rara vez, de espectros.", "oscura": "La sueltan los espectros de noche."}
const TROF := ["nucleo", "colmillo", "pluma"]
const SLOTN := {"arma": "Arma cuerpo a cuerpo", "baculo": "Báculo mágico", "armadura": "Armadura", "botas": "Botas", "yelmo": "Yelmo", "hombreras": "Hombreras", "brazales": "Brazales", "guantes": "Guantes", "quijotes": "Quijotes", "grebas": "Grebas"}
## refreshInv SL: slot order, label, empty-slot icon shape (mundo.html ~1762)
const SLOTS := [["arma", "Arma", "sword"], ["baculo", "Báculo", "staff"], ["armadura", "Armadura", "armor"], ["botas", "Botas", "boots"], ["yelmo", "Yelmo", "helm"], ["hombreras", "Hombreras", "pauldron"], ["brazales", "Brazales", "bracer"], ["guantes", "Guantes", "gauntlet"], ["quijotes", "Quijotes", "cuisse"], ["grebas", "Grebas", "greaves"]]
const ORD := {"eq": 0, "mag": 1, "con": 2, "mat": 3}


# ---------------- counts ----------------
static func count(P, k: String) -> int:
	return int(P.inv.get(k, 0))


static func add(P, k: String, n: int = 1) -> void:
	P.inv[k] = count(P, k) + n


## Removes n if available (all-or-nothing); returns false otherwise.
static func remove(P, k: String, n: int = 1) -> bool:
	if count(P, k) < n:
		return false
	P.inv[k] = count(P, k) - n
	return true


# ---------------- classification ----------------
static func rar(k) -> int:
	var t := WT.tier(k) # armas por rareza (weapon_tiers.gd)
	if t >= 0:
		return t
	return int(RAR.get(k, Ref.t("ITEMS").get(k, {}).get("rar", 0))) # "rar": dungeon_data.gd items


static func rar_name(k) -> String:
	return RNAME[rar(k)]


static func is_equip(k) -> bool:
	return Ref.t("EQUIP").has(k)


static func can_use(k) -> bool:
	return Ref.t("USE").has(k) or is_equip(k)


static func use_label(k) -> String:
	if is_equip(k):
		return "Equipar"
	var u = Ref.t("USE").get(k)
	return u.b if u != null else ""


## icat=k=>EQUIP[k]?'eq':FUSE[k]||ESS.includes(k)?'mag':USE[k]&&!TROF.includes(k)?'con':'mat'
static func icat(k) -> String:
	if is_equip(k):
		return "eq"
	if Ref.t("FUSE").has(k) or Ref.t("ESS").has(k):
		return "mag"
	if can_use(k) and not TROF.has(k):
		return "con"
	return "mat"


static func itipo(k) -> String:
	var s: String
	if is_equip(k):
		s = SLOTN[Ref.t("EQUIP")[k].s]
	elif Ref.t("FUSE").has(k):
		s = "Hechizo de fusión"
	elif Ref.t("ESS").has(k):
		s = "Esencia mágica"
	elif TROF.has(k):
		s = "Trofeo de jefe"
	elif can_use(k):
		s = "Consumible"
	else:
		s = "Material"
	return s + " · " + RNAME[rar(k)]


## have.filter(fil).sort((a,b)=>ord[icat(a)]-ord[icat(b)]||rar(b)-rar(a)) — stable, ITEMS order.
static func bag(P, fil: String = "all") -> Array:
	var keys: Array = []
	var idx := 0
	for k in Ref.t("ITEMS"):
		if count(P, k) > 0 and (fil == "all" or icat(k) == fil):
			keys.append([ORD[icat(k)], -rar(k), idx, k])
		idx += 1
	keys.sort()
	var out: Array = []
	for e in keys:
		out.append(e[3])
	return out


static func bag_pad(n: int) -> int:
	return maxi(24, int(ceil(n / 8.0)) * 8) - n


# ---------------- use / equip ----------------
static func _clamp_after_use(P) -> void:
	P.food = minf(100, P.food)
	P.water = minf(100, P.water)
	P.hp = minf(P.mhp(), P.hp)


## USE[k].f() — returns the message USE[k].m.
static func _apply(w, k: String) -> String:
	var P = w.P
	if is_equip(k):
		var s: String = Ref.t("EQUIP")[k].s
		var old = P.eq[s]
		if old:
			add(P, old, 1)
		P.eq[s] = k
		if s == "arma" or s == "baculo":
			P.hand = s
		return "Equipado: " + Ref.item_name(k)
	var Grim = load("res://scripts/sim/grimoire.gd") # tomos y núcleos (grimoire.gd)
	if k.begins_with("tomo_"):
		return Grim.learn(w, k)
	if Grim.core_elem(k) != "":
		return Grim.socket(w, k)
	match k:
		"asado":
			P.food += 60
			P.hp += 20
		"bayas":
			P.food += 10
			P.water += 5
		"cubo_leche": # leche del ganado del valle: se devuelve el cubo vacío
			P.food += 30
			P.water += 40
			P.hp += 12
			add(P, "cubo", 1)
		"carne":
			P.food += 22
			P.hp += 4
		"pocion":
			P.hp += 50
		"elixir":
			P.mp = P.mmp()
			P.elix_t = 40.0
		"nucleo":
			P.bonus.hp += 25
			P.hp = P.mhp()
		"colmillo":
			P.bonus.pet += 1
		"pluma":
			P.bonus.fly = 1
		"h_vuelo": # Hechizo de vuelo (flight.gd)
			load("res://scripts/sim/flight.gd").read_spell(w)
		"granpocion":
			P.hp = P.mhp()
		"mapa_tesoro": # mazmorras (dungeon_sim.gd): marca el tesoro enterrado en la brújula
			return load("res://scripts/sim/dungeon_sim.gd").read_map(w)
	return Ref.t("USE")[k].m


## function useItem(k) — returns true if the item was used.
static func use_item(w, k: String) -> bool:
	var P = w.P
	if P.dead > 0:
		return false
	if not can_use(k) or not count(P, k) > 0:
		if k == "pocion":
			w.msg("No tienes pociones")
		return false
	P.inv[k] = count(P, k) - 1
	var m := _apply(w, k)
	_clamp_after_use(P)
	w.msg(m)
	if not is_equip(k):
		w.fx({"k": "use_item", "item": k})
	return true


static func equip(w, k: String) -> bool:
	return is_equip(k) and use_item(w, k)


## function eat()
static func eat(w) -> void:
	var P = w.P
	var k := "asado" if count(P, "asado") > 0 else ("bayas" if count(P, "bayas") > 0 else ("carne" if count(P, "carne") > 0 else ""))
	if k != "":
		use_item(w, k)
	else:
		w.msg("No tienes comida: recoge bayas o caza")


## function unequip(s)
static func unequip(w, s: String) -> void:
	var P = w.P
	var k = P.eq.get(s)
	if not k:
		return
	add(P, k, 1)
	P.eq[s] = null
	w.msg("Te quitas: " + Ref.item_name(k))


## function swapHand()
static func swap_hand(w) -> void:
	var P = w.P
	if P.atk != null:
		return
	P.hand = "baculo" if P.hand == "arma" else "arma"
	var n: String
	if P.hand == "arma":
		n = Ref.item_name(P.eq.arma) if P.eq.arma else "Puños"
	else:
		n = Ref.item_name(P.eq.baculo) if P.eq.baculo else "sin báculo"
	w.msg("Empuñas: " + n)


## function fuse(k,slot)
static func fuse(w, k: String, slot: String) -> void:
	var P = w.P
	var wid = P.eq.get(slot)
	var e = Ref.t("FUSE").get(k)
	if not wid or e == null or not count(P, k) > 0:
		return
	P.inv[k] = count(P, k) - 1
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
	w.fx({"k": "fuse", "e": e})


# ---------------- panel data ----------------
## #ivstats rows
static func stats(P) -> Array:
	var W: Dictionary = Ref.t("WPN")
	var wd: Dictionary = W.get(P.eq.arma, W.puno) if P.eq.arma else W.puno
	return [["heart", "#ff5a6a", "Vida", "%d/%d" % [int(JS.js_round(P.hp)), int(P.mhp())]],
		["drop", "#5aa0ff", "Maná", "%d/%d" % [int(JS.js_round(P.mp)), int(P.mmp())]],
		["sword", "#ffd0a0", "Daño", str(int(wd.dmg))],
		["staff", "#c070ff", "Magia", ("+%d %%" % int(JS.js_round((P.w_mul() - 1) * 100))) if P.eq.baculo else "—"],
		["armor", "#a8b8c8", "Defensa", "%d %%" % int(JS.js_round(P.armor_k() * 100))],
		["gem", "#e9c46a", "Nivel", "+%d %%" % int(JS.js_round((P.lv_mul() - 1) * 100))]]


## renderHot(): selected element slot, staff-in-hand flag and the spell/weapon line.
static func hot_info(w, touch: bool = false) -> Dictionary:
	var P = w.P
	var Magic = load("res://scripts/data/magic_data.gd")
	var Sp = load("res://scripts/sim/spells.gd")
	var e: String = Magic.elem(P.el)
	var mag: bool = P.hand == "baculo" and P.eq.baculo != null and Ref.t("STF").has(P.eq.baculo)
	var k := "Arma/Báculo" if touch else "X"
	var title: String
	var sub: String
	if mag:
		title = String(Magic.EL[e].n)
		if P.chan != null: # cargando: nombre y segundos que faltan
			title = "Cargando %s… %.1f s" % [Magic.spell_name(P.chan.e, P.chan.tier), maxf(0, float(P.chan.dur) - float(P.chan.t))]
		elif P.shield != null:
			title += " · %s %d" % [Magic.spell_name(P.shield.e, Magic.ESCUDO), int(ceil(float(P.shield.hp)))]
		var G = load("res://scripts/sim/grimoire.gd") # núcleos del báculo y tomos aprendidos
		if not G.staff_has(P, e):
			sub = "· tu báculo no tiene núcleo de %s · Q: siguiente elemento · %s: arma" % [String(Magic.EL[e].n).to_lower(), k]
		else:
			var sp := func(t: int) -> String:
				return ("%s %d" % [Magic.spell_name(e, t), Sp.cost_of(P, t)]) if G.knows(P, e, t) else "%s (sin tomo)" % Magic.spell_name(e, t)
			sub = "· clic: %s · clic dcho: %s · R: %s · F: %s · %s: arma" % [sp.call(0), sp.call(1), sp.call(2), sp.call(3), k]
	else:
		var id: String = P.held_w()
		title = "⚔ " + ("Puños" if id == "puno" else Ref.item_name(id))
		sub = "· %s · %s: %s" % ["fabrica un arma en la forja" if id == "puno" else Ref.t("WDESC")[Ref.wpn(id).t], k, "báculo (magia)" if P.eq.baculo else "sin báculo"]
	return {"sel": int(P.el), "mag": mag, "opacity": 1.0 if mag else 0.4, "title": title, "sub": sub}


# ---------------- persistence ----------------
static func _i(v) -> int:
	return int(v) if (v is int or v is float) else 0


static func serialize_gear(P) -> Dictionary:
	return {"inv": P.inv.duplicate(), "eq": P.eq.duplicate(), "hand": P.hand, "kit": 1, "fus": P.fus.duplicate(true)}


## load(): inv/eq/hand/fus rules (mundo.html ~2285-2291)
static func deserialize_gear(P, s: Dictionary) -> void:
	if s.get("inv") is Dictionary:
		for k in P.inv:
			P.inv[k] = maxi(0, _i(s.inv.get(k, 0)))
	if s.get("eq") is Dictionary:
		var e: Dictionary = s.eq.duplicate()
		var STF: Dictionary = Ref.t("STF")
		var EQ: Dictionary = Ref.t("EQUIP")
		if e.get("arma") != null and STF.has(e.arma):
			if not e.get("baculo"):
				e.baculo = e.arma
			else:
				P.inv[e.arma] = count(P, e.arma) + 1
			e.arma = null
		for k in P.eq:
			var v = e.get(k)
			P.eq[k] = v if v and EQ.has(v) and EQ[v].s == k else null
		if not s.get("kit"):
			if not P.eq.arma:
				P.eq.arma = "katana"
			else:
				add(P, "katana", 1)
			if not P.eq.baculo:
				P.eq.baculo = "aprendiz"
			else:
				add(P, "aprendiz", 1)
	if s.get("hand") == "baculo" or s.get("hand") == "arma":
		P.hand = s.hand
	if s.get("fus") is Dictionary:
		var FEL: Dictionary = Ref.t("FEL")
		for k in s.fus:
			var q = s.fus[k]
			if is_equip(k) and q is Dictionary and FEL.has(q.get("e")):
				P.fus[k] = {"e": q.e, "r": clampi(_i(q.get("r")), 0, 5), "lv": clampi(_i(q.get("lv")), 1, 5)}
