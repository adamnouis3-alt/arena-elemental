## Órdenes para las mascotas domadas, alforjas y montar desde el panel (user request; not in the reference).
##
## ORDERS (one per pet; "all" sends the same order to every pet you own):
##   seg  Seguirme          the reference's pet behaviour: trot after you, bite prey within 18 m of you (default)
##   esp  Esperar aquí      hold the spot where you stood when you gave the order; bite prey within HOLD_R m of it
##   atq  Atacar mi objetivo  chase the creature you aimed at (P key / panel) until it dies or gets away, then seg
##   def  Defenderme        follow; only bite creatures that are angry / engaged within DEF_R m of you
##   pas  Pasivo            follow and never fight
##   ven  Volver a mí       stop everything and run back to you; at RECALL_ARRIVE m it becomes seg
## Pet side (host): o.pord = {o, tid, hx, hz}. Owner side: P.pets[i] {id, kind, nm, ord, hx, hz, bag}; the
## owner keeps the order (save_game.gd saves it, atq / ven saved as seg) and plan() picks it up when the
## host spawns the pet again. mobs.gd's tamed branch asks plan() / wants() each step (host only).
## CO-OP: a client sends {t:'pord', ids, ord, tid, x, z}; the host applies it to that client's pets (coop.gd).
##
## SADDLEBAGS: kinds in BAG_CAP carry alforjas holding up to BAG_CAP kg (attributes.gd item_weight). The bag
## lives with the owner (P.pets[i].bag {item: n}), so co-op needs no messages; you can only move items while the
## pet is within BAG_R m (or you ride it). When the pet dies the bag falls on the ground where it fell (host) or
## comes back to your inventory (co-op client, where loot is the host's).
## MOUNT: mount_pet starts the same walk-up-and-climb as pets.gd mount_press, but on the pet you picked.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

## [code, button text, short state text]; the index + 1 is the key in the panel (1-6)
const ORDERS := [["seg", "Seguirme", "te sigue"], ["esp", "Esperar aquí", "espera"], ["atq", "Atacar mi objetivo", "ataca"],
	["def", "Defenderme", "te defiende"], ["pas", "Pasivo", "pasivo"], ["ven", "Volver a mí", "vuelve"]]
const SAVED := ["seg", "esp", "def", "pas"]
const HOLD_R := 8.0
const HOLD_SLACK := 1.5
const DEF_R := 12.0
const CHASE_MAX := 60.0
const RECALL_ARRIVE := 4.0
const AIM_MAX := 40.0
const BAG_R := 6.0
const BAG_CAP := {"caballo": 60.0, "jabali_acorazado": 50.0, "corcel_sombrio": 45.0, "oso": 40.0, "jabali": 25.0, "ciervo": 20.0}
const NAMES := ["Canela", "Trueno", "Luna", "Brasa", "Sombra", "Niebla", "Rayo", "Copo", "Bruma", "Tizón", "Lucero",
	"Centella", "Ceniza", "Ventisca", "Pimienta", "Zarpa", "Avellana", "Relámpago", "Escarcha", "Ámbar"]


static var _c_attr = null


static func _attr():
	if _c_attr == null:
		_c_attr = load("res://scripts/sim/attributes.gd")
	return _c_attr


static func is_order(o: String) -> bool:
	for r in ORDERS:
		if r[0] == o:
			return true
	return false


static func order_text(o: String) -> String:
	for r in ORDERS:
		if r[0] == o:
			return String(r[2])
	return "te sigue"


static func me(w) -> String:
	return Coop.my_net_id(w)


# ======================================================================= roster (owner side)
static func entry(w, id: String):
	for p in w.P.pets:
		if String(p.id) == id:
			return p
	return null


## The pet's name (a fixed pick from NAMES by its id, stored the first time).
static func pet_name(p: Dictionary) -> String:
	if String(p.get("nm", "")) == "":
		p.nm = NAMES[absi(hash(String(p.id))) % NAMES.size()]
	return String(p.nm)


static func ord_of_entry(p: Dictionary) -> String:
	var o := String(p.get("ord", "seg"))
	return o if is_order(o) else "seg"


## Everything the panel shows about one pet.
static func info(w, id: String) -> Dictionary:
	var p = entry(w, id)
	if p == null:
		return {}
	var o = w.find_ent(id)
	var def: Dictionary = Ref.mob(String(p.kind))
	var ord := ord_of_entry(p)
	if o != null and o.has("pord"):
		ord = String(o.pord.o)
	var ridden: bool = w.P.mount != null and String(w.P.mount.id) == id
	return {"id": id, "nm": pet_name(p), "kind": String(p.kind), "kn": String(def.get("n", p.kind)),
		"lvl": int(o.get("lvl", w.P.lvl)) if o != null else int(w.P.lvl), "hp": float(o.hp) if o != null else 0.0,
		"max": float(o.max) if o != null else float(Ref.tame(String(p.kind)).get("hp", 1)), "here": o != null,
		"ord": ord, "ridden": ridden, "mount": not Ref.mount(String(p.kind)).is_empty(),
		"bag": bag_cap(String(p.kind)) > 0.0, "dist": JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) if o != null else INF}


# ======================================================================= giving orders
## Every pet you own gets `ord`. tid: target id for "atq" (else the aimed / nearest enemy).
static func order_all(w, ord: String, tid: String = "") -> bool:
	var ids: Array = []
	for p in w.P.pets:
		ids.append(String(p.id))
	if ids.is_empty():
		w.msg("No tienes mascotas: debilita un animal y pulsa E con comida para domarlo")
		return false
	return _issue(w, ids, ord, tid, "Tus mascotas")


static func order_one(w, id: String, ord: String, tid: String = "") -> bool:
	var p = entry(w, id)
	if p == null:
		return false
	return _issue(w, [id], ord, tid, pet_name(p))


static func _issue(w, ids: Array, ord: String, tid: String, who: String) -> bool:
	if not is_order(ord):
		return false
	var P = w.P
	if ord == "atq":
		if tid == "" or _valid_target(w, w.find_ent(tid)) == null:
			var e = _fallback_target(w)
			tid = String(e.id) if e != null else ""
		if tid == "":
			w.msg("No hay ningún enemigo al que atacar: apunta a uno y pulsa P")
			return false
	var m := {"t": "pord", "ids": ids, "ord": ord, "tid": tid, "x": P.pos.x, "z": P.pos.z}
	for id in ids:
		var p = entry(w, String(id))
		if p == null:
			continue
		p.ord = ord if ord in SAVED else ("seg" if ord == "ven" else String(p.get("ord", "seg")))
		if ord == "esp":
			p.hx = P.pos.x
			p.hz = P.pos.z
	if Coop.auth(w):
		apply(w, me(w), m)
	else:
		Coop.of(w).send(m)
	w.msg("%s: «%s»" % [who, _line(ord)])
	return true


static func _line(ord: String) -> String:
	match ord:
		"esp": return "espera aquí"
		"atq": return "¡a por él!"
		"def": return "te defiende"
		"pas": return "tranquilo, sin pelear"
		"ven": return "¡vuelve!"
	return "te sigue"


## Host: the order for the pets in m.ids that belong to `owner` (also a client's request, validated).
static func apply(w, owner: String, m: Dictionary) -> void:
	if not (m.get("ord") is String) or not is_order(String(m.ord)) or not (m.get("ids") is Array):
		return
	var ord := String(m.ord)
	var x := clampf(float(m.get("x", 0.0)), -5000.0, 5000.0) if (m.get("x") is float or m.get("x") is int) else 0.0
	var z := clampf(float(m.get("z", 0.0)), -5000.0, 5000.0) if (m.get("z") is float or m.get("z") is int) else 0.0
	var tid := String(m.get("tid", "")) if m.get("tid") is String else ""
	var n := 0
	for id in m.ids:
		n += 1
		if n > 16 or not (id is String):
			break
		var o = w.find_ent(id)
		if o == null or o.gone or not o.tame or o.has("rec") or String(o.get("owner", "")) != owner:
			continue
		o.pord = {"o": ord, "tid": tid if ord == "atq" else "", "hx": x, "hz": z}
		o.angry = 0.0


# ======================================================================= aiming
## Your pet closest to the camera ray (origin, dir), within AIM_MAX m; or null.
static func aim_pet(w, origin: Vector3, dir: Vector3):
	var best = null
	var bs := INF
	var d := dir.normalized()
	for p in w.P.pets:
		var o = w.find_ent(String(p.id))
		if o == null or o.gone:
			continue
		var c: Vector3 = o.pos + Vector3(0, float(o.get("cy", 0.6)), 0)
		var v := c - origin
		var along := v.dot(d)
		if along < 0.0 or along > AIM_MAX:
			continue
		var off := (v - d * along).length()
		var rr := float(o.get("r", 0.6)) + 0.9
		if off > rr:
			continue
		var sc := along + off * 4.0
		if sc < bs:
			bs = sc
			best = o
	return best


## The enemy you aim at (recruits.gd aim_target: crosshair within 40 m, else the nearest threat), or null.
static func aim_enemy(w, fwd: Vector3):
	return _valid_target(w, load("res://scripts/sim/recruits.gd").aim_target(w, fwd))


static func _valid_target(w, e):
	if e == null or e.gone or e.dead or e.tame or e.get("folk", false) or String(e.get("cap", "")) != "":
		return null
	if JS.hypot(e.pos.x - w.P.pos.x, e.pos.z - w.P.pos.z) > CHASE_MAX:
		return null
	return e


static func _fallback_target(w):
	var tid := String(w.get_meta("pet_aim", "")) if w.has_meta("pet_aim") else ""
	var e = _valid_target(w, w.find_ent(tid)) if tid != "" else null
	if e != null:
		return e
	var fwd := Vector3(sin(float(w.P.yaw)), 0, cos(float(w.P.yaw)))
	return aim_enemy(w, fwd)


# ======================================================================= pet AI (mobs.gd, host)
## What the pet does this step: {ord, tgt (forced target or null), fight (may look for prey), cx, cz (where prey
## is searched around), lr (that radius), hold (Vector3 spot or null), tele (may jump to the owner), run}.
static func plan(w, o: Dictionary, ow: Dictionary) -> Dictionary:
	if not o.has("pord"):
		var ord0 := "seg"
		var hx: float = o.pos.x
		var hz: float = o.pos.z
		if bool(ow.get("local", false)):
			var p = entry(w, String(o.id))
			if p != null:
				ord0 = ord_of_entry(p)
				hx = float(p.get("hx", hx))
				hz = float(p.get("hz", hz))
		o.pord = {"o": ord0, "tid": "", "hx": hx, "hz": hz}
	var po: Dictionary = o.pord
	var ord := String(po.o)
	var op: Vector3 = ow.pos
	var r := {"ord": ord, "tgt": null, "fight": true, "cx": op.x, "cz": op.z, "lr": 18.0, "hold": null, "tele": true, "run": false}
	match ord:
		"esp":
			var hx2 := float(po.hx)
			var hz2 := float(po.hz)
			r.hold = Vector3(hx2, Terrain.ground(hx2, hz2), hz2)
			r.cx = hx2
			r.cz = hz2
			r.lr = HOLD_R
			r.tele = false
		"atq":
			var e = w.find_ent(String(po.tid))
			if e == null or e.gone or e.dead or e.tame or JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) > CHASE_MAX:
				po.o = "seg" # target gone: back to following
				po.tid = ""
				r.ord = "seg"
			else:
				r.tgt = e
				r.tele = false
		"def":
			r.lr = DEF_R
		"pas":
			r.fight = false
		"ven":
			r.fight = false
			r.run = true
			if JS.hypot(op.x - o.pos.x, op.z - o.pos.z) < RECALL_ARRIVE:
				po.o = "seg"
				r.ord = "seg"
				r.run = false
				r.fight = true
	return r


## Whether a pet with plan `r` goes for prey `e` (the reference's prey rule, plus the order's own).
static func wants(r: Dictionary, e: Dictionary) -> bool:
	if not bool(r.fight):
		return false
	if JS.hypot(e.pos.x - float(r.cx), e.pos.z - float(r.cz)) > float(r.lr):
		return false
	if String(r.ord) == "def":
		return float(e.get("angry", 0.0)) > 0.0 or bool(e.get("eng", false)) or bool(e.get("boss", false))
	return true


# ======================================================================= mount
## Starts climbing onto pet `id` (the walk-up of pets.gd mount_press). True if it started.
static func mount_pet(w, id: String) -> bool:
	var P = w.P
	var Pets = load("res://scripts/sim/pets.gd")
	if P.dead > 0 or P.has_meta("mnt"):
		return false
	if P.mount != null:
		if String(P.mount.id) == id:
			Pets.mount_press(w) # the same key: get off
			return true
		w.msg("Ya vas montado: bájate primero (H)")
		return false
	var o = w.find_ent(id)
	if o == null or o.gone or not o.tame or Ref.mount(String(o.kind)).is_empty():
		w.msg("Esa mascota no se puede montar")
		return false
	if JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z) > Pets.MOUNT_DIST or absf(o.pos.y - P.pos.y) > Pets.MOUNT_DY:
		w.msg("%s está lejos: dale la orden «Volver a mí»" % pet_name(entry(w, id)))
		return false
	if P.swim:
		return false
	if P.fly:
		load("res://scripts/sim/player_sim.gd").set_fly(w, false)
	var a: float = float(o.rot_y)
	var stir: Vector3 = Pets._stirrup(o.pos, a)
	var walk := minf(Pets.WALK_MAX, Vector2(P.pos.x - stir.x, P.pos.z - stir.z).length() / Pets.WALK_SPD)
	P.set_meta("mnt", {"id": o.id, "kind": o.kind, "up": true, "t": 0.0, "dur": walk + Pets.MOUNT_DUR, "walk": walk,
			"at": o.pos, "a": a, "from": P.pos, "pk": -1.0})
	return true


# ======================================================================= saddlebags
static func bag_cap(kind: String) -> float:
	return float(BAG_CAP.get(kind, 0.0))


static func bag_of(p: Dictionary) -> Dictionary:
	if not (p.get("bag") is Dictionary):
		p.bag = {}
	return p.bag


static func bag_load(bag: Dictionary) -> float:
	var n := 0.0
	for k in bag:
		n += float(bag[k]) * _attr().item_weight(String(k))
	return n


## True when you can reach the bag of pet `id` (within BAG_R m, or riding it).
static func bag_near(w, id: String) -> bool:
	var P = w.P
	if P.mount != null and String(P.mount.id) == id:
		return true
	var o = w.find_ent(id)
	return o != null and not o.gone and JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z) <= BAG_R and absf(o.pos.y - P.pos.y) < 3.0


## Moves up to n of item k from your inventory into the bag. Returns how many moved.
static func bag_put(w, id: String, k: String, n: int = 1) -> int:
	var p = entry(w, id)
	if p == null or bag_cap(String(p.kind)) <= 0.0 or n <= 0:
		return 0
	if not bag_near(w, id):
		w.msg("Acércate a %s para usar sus alforjas" % pet_name(p))
		return 0
	var P = w.P
	var have := Inv.count(P, k)
	var worn := false
	for s in P.eq:
		if P.eq[s] == k:
			worn = true
	if worn: # equipped gear stays on you: only the spare ones go in the bag
		have -= 1
	var bag := bag_of(p)
	var wt: float = _attr().item_weight(k)
	var room := bag_cap(String(p.kind)) - bag_load(bag)
	var fit := int(floor((room + 1e-6) / wt)) if wt > 0.0 else n
	var m := mini(mini(n, have), fit)
	if m <= 0:
		if have > 0:
			w.msg("Las alforjas de %s están llenas" % pet_name(p))
		return 0
	if not Inv.remove(P, k, m):
		return 0
	bag[k] = int(bag.get(k, 0)) + m
	return m


## Moves up to n of item k from the bag into your inventory. Returns how many moved.
static func bag_take(w, id: String, k: String, n: int = 1) -> int:
	var p = entry(w, id)
	if p == null or n <= 0:
		return 0
	if not bag_near(w, id):
		w.msg("Acércate a %s para usar sus alforjas" % pet_name(p))
		return 0
	var bag := bag_of(p)
	var m := mini(n, int(bag.get(k, 0)))
	if m <= 0:
		return 0
	bag[k] = int(bag[k]) - m
	if int(bag[k]) <= 0:
		bag.erase(k)
	Inv.add(w.P, k, m)
	return m


## pets.gd on_pet_die (before the pet leaves the roster): the bag falls where it died.
static func on_died(w, id: String) -> void:
	var p = entry(w, id)
	if p == null or not (p.get("bag") is Dictionary) or p.bag.is_empty():
		return
	var o = w.find_ent(id)
	var at: Vector3 = o.pos if o != null else w.P.pos
	var C = load("res://scripts/sim/combat.gd")
	for k in p.bag:
		if Coop.auth(w):
			C.drop_loot(w, String(k), int(p.bag[k]), at + Vector3(0, 0.6, 0))
		else:
			Inv.add(w.P, String(k), int(p.bag[k]))
	w.msg("Las alforjas de %s %s" % [pet_name(p), "han caído al suelo" if Coop.auth(w) else "vuelven a tu mochila"])
	p.bag = {}


# ======================================================================= save (save_game.gd)
## Extra fields of a saved pet entry, checked: {nm, ord, hx, hz, bag}.
static func load_entry(src: Dictionary, dst: Dictionary) -> void:
	if src.get("nm") is String and String(src.nm).length() <= 24:
		dst.nm = String(src.nm)
	if src.get("ord") is String and String(src.ord) in SAVED:
		dst.ord = String(src.ord)
	for k in ["hx", "hz"]:
		var v = src.get(k)
		if (v is float or v is int) and is_finite(float(v)):
			dst[k] = clampf(float(v), -5000.0, 5000.0)
	if src.get("bag") is Dictionary and bag_cap(String(dst.get("kind", ""))) > 0.0:
		var b := {}
		for k in src.bag:
			var v = src.bag[k]
			if k is String and Ref.t("ITEMS").has(k) and (v is float or v is int) and int(v) > 0:
				b[k] = mini(int(v), 9999)
		dst.bag = b
