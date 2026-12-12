## Orders for tamed pets, saddlebags and mounting from the panel (pet_orders.gd, mobs.gd tamed branch,
## ui_inv.gd Mascotas tab). Fixed 60 Hz steps on a flat meadow, spawning off.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const PO := preload("res://scripts/sim/pet_orders.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0
const PATH := "user://test_pet_orders.json"


func flat_spot() -> Vector2:
	for i in 400:
		var a := i * 0.7
		var r := 60.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 20:
			for side: float in [-1.0, 1.0]:
				var px := x + sin(a) * k * 2.5 * side
				var pz := z + cos(a) * k * 2.5 * side
				if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
					good = false
		if good:
			return Vector2(x, z)
	return Vector2(60, 0)


func new_world(spot: Vector2) -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.mob_pace = 1.0
	w.day_t = 0.3
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.adm.god = true
	w.P.lvl = 20
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func pet(w, kind: String, dx: float, dz: float) -> Dictionary:
	var P = w.P
	var o: Dictionary = Mobs.mk_mob(w, kind, P.pos.x + dx, P.pos.z + dz, null, {"lvl": 1, "rar": 0})
	Pets.tame_ent(w, o, "host")
	Pets.add_pet(w, o.id, o.kind)
	return o


func dist(a: Vector3, b: Vector3) -> float:
	return JS.hypot(a.x - b.x, a.z - b.z)


## Moves the player `d` m along +x (teleport; the pets' AI does the rest).
func move_player(w, d: float) -> void:
	var p: Vector3 = w.P.pos + Vector3(d, 0, 0)
	w.P.pos = Vector3(p.x, Terrain.ground(p.x, p.z), p.z)


func run(h) -> void:
	var spot := flat_spot()
	_orders(h, spot)
	_attack(h, spot)
	_rules(h, spot)
	_bag(h, spot)
	_mount(h, spot)
	_save(h, spot)
	_panel(h, spot)
	h.finished = true


func _orders(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var wolf := pet(w, "lobo", 2, 0)
	var horse := pet(w, "caballo", -2, 0)
	step(w, 10)
	h.eq(String(wolf.pord.o), "seg", "a new pet follows (seg)")
	# esperar aquí: both hold where you stood
	var hold: Vector3 = w.P.pos
	h.ok(PO.order_all(w, "esp"), "order_all esp")
	h.eq(String(wolf.pord.o), "esp", "wolf waits")
	h.eq(String(horse.pord.o), "esp", "horse waits")
	h.eq(String(PO.entry(w, wolf.id).ord), "esp", "the roster keeps the order")
	move_player(w, 25)
	step(w, 240)
	h.ok(dist(wolf.pos, hold) < PO.HOLD_R, "the waiting wolf stays at the spot (%.1f m)" % dist(wolf.pos, hold))
	h.ok(dist(horse.pos, hold) < PO.HOLD_R, "the waiting horse stays at the spot")
	# individual order: only the wolf follows
	h.ok(PO.order_one(w, wolf.id, "seg"), "order_one seg")
	h.eq(String(horse.pord.o), "esp", "the other pet keeps its order")
	step(w, 420)
	h.ok(dist(wolf.pos, w.P.pos) < 8.0, "the wolf came after you (%.1f m)" % dist(wolf.pos, w.P.pos))
	h.ok(dist(horse.pos, hold) < PO.HOLD_R, "the horse still waits")
	# volver a mí: runs back, then follows
	h.ok(PO.order_one(w, horse.id, "ven"), "order_one ven")
	h.eq(String(PO.entry(w, horse.id).ord), "seg", "ven is kept as seg in the roster")
	var t := 0
	while String(horse.pord.o) == "ven" and t < 600:
		step(w, 1)
		t += 1
	h.eq(String(horse.pord.o), "seg", "the recalled horse arrived and follows (%d frames)" % t)
	h.ok(dist(horse.pos, w.P.pos) < PO.RECALL_ARRIVE + 0.5, "it is next to you")
	h.ok(t < 300, "it ran back fast (25 m in %.1f s)" % (t * DT))


func _attack(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var wolf := pet(w, "lobo", 2, 0)
	var boar := pet(w, "jabali", -2, 0)
	PO.order_one(w, boar.id, "pas")
	# a calm wild boar is not prey: the wolf ignores it on seg, but attacks it on «Atacar mi objetivo»
	var P = w.P
	var deer: Dictionary = Mobs.mk_mob(w, "jabali", P.pos.x + 10, P.pos.z + 3, null, {"lvl": 1, "rar": 0})
	var hp0 := float(deer.hp)
	step(w, 60)
	h.eq(float(deer.hp), hp0, "on seg the wolf leaves a calm boar alone")
	w.set_meta("pet_aim", "")
	h.ok(PO.order_one(w, wolf.id, "atq", String(deer.id)), "atq on the boar")
	h.eq(String(wolf.pord.tid), String(deer.id), "the wolf's target is the boar")
	var t := 0
	while not deer.gone and float(deer.hp) >= hp0 and t < 900:
		step(w, 1)
		t += 1

	h.ok(deer.gone or float(deer.hp) < hp0, "the wolf bites its target (%d frames)" % t)
	h.ok(float(boar.get("atk", 0.0)) <= 0.0 or dist(boar.pos, deer.pos) > 3.0, "the passive boar stays out of it")
	deer.gone = true
	step(w, 2)
	h.eq(String(wolf.pord.o), "seg", "target gone: back to following")
	# no target at all
	var w2 = new_world(spot)
	pet(w2, "lobo", 2, 0)
	h.ok(not PO.order_all(w2, "atq"), "atq with no enemy around is refused")
	h.ok(w2.last_msg().contains("enemigo"), "and says why")


func _rules(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var wolf := pet(w, "lobo", 2, 0)
	var ow := {"pos": w.P.pos, "local": true}
	var calm := {"pos": w.P.pos + Vector3(5, 0, 0), "angry": 0.0, "eng": false, "boss": false}
	var mad := {"pos": w.P.pos + Vector3(5, 0, 0), "angry": 3.0, "eng": true, "boss": false}
	var far := {"pos": w.P.pos + Vector3(15, 0, 0), "angry": 3.0, "eng": true, "boss": false}
	PO.order_one(w, wolf.id, "seg")
	var r: Dictionary = PO.plan(w, wolf, ow)
	h.ok(PO.wants(r, calm) and PO.wants(r, far), "seg: any prey within 18 m of you")
	PO.order_one(w, wolf.id, "def")
	r = PO.plan(w, wolf, ow)
	h.ok(not PO.wants(r, calm), "def: not a calm creature")
	h.ok(PO.wants(r, mad), "def: an angry one near you")
	h.ok(not PO.wants(r, far), "def: not one beyond 12 m")
	PO.order_one(w, wolf.id, "pas")
	r = PO.plan(w, wolf, ow)
	h.ok(not PO.wants(r, mad), "pas: never")
	PO.order_one(w, wolf.id, "esp")
	r = PO.plan(w, wolf, ow)
	h.ok(r.hold != null and not bool(r.tele), "esp: a held spot, no teleport to you")
	h.ok(not PO.order_one(w, wolf.id, "bailar"), "unknown orders are refused")
	# co-op: an order from someone else is ignored; a bad payload does nothing
	PO.apply(w, "otro", {"ord": "pas", "ids": [wolf.id]})
	h.eq(String(wolf.pord.o), "esp", "another player's order does not reach your pet")
	PO.apply(w, "host", {"ord": "pas", "ids": "x"})
	PO.apply(w, "host", {"ord": 3, "ids": [wolf.id]})
	h.eq(String(wolf.pord.o), "esp", "bad payloads are dropped")
	PO.apply(w, "host", {"ord": "def", "ids": [wolf.id], "x": 1e9, "z": "a"})
	h.eq(String(wolf.pord.o), "def", "a valid client order applies")
	# names and info
	var I: Dictionary = PO.info(w, wolf.id)
	h.ok(String(I.nm) in PO.NAMES, "the pet has a name (%s)" % I.nm)
	h.eq(String(I.kn), "Lobo", "kind name")
	h.ok(bool(I.mount) and not bool(I.bag), "a wolf has a saddle but no saddlebags")
	h.ok(float(I.max) > 0 and float(I.hp) > 0, "health is shown")


func _bag(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var P = w.P
	var horse := pet(w, "caballo", 2, 0)
	P.inv.madera = 200
	P.inv.hierro = 5
	h.eq(PO.bag_cap("caballo"), 60.0, "a horse carries 60 kg")
	var n := PO.bag_put(w, horse.id, "madera", 9999)
	h.eq(n, 120, "120 wood (0.5 kg) fill the 60 kg")
	h.eq(int(P.inv.madera), 80, "taken from your inventory")
	h.eq(PO.bag_put(w, horse.id, "hierro", 1), 0, "full: nothing more fits")
	h.ok(w.last_msg().contains("llenas"), "and it says so")
	h.eq(PO.bag_take(w, horse.id, "madera", 20), 20, "take 20 back")
	h.eq(int(P.inv.madera), 100, "back in your inventory")
	h.eq(PO.bag_put(w, horse.id, "hierro", 3), 3, "10 kg free: 3 iron go in")
	h.near(PO.bag_load(PO.entry(w, horse.id).bag), 53.0, 0.01, "load 50 + 3 kg")
	h.eq(PO.bag_take(w, horse.id, "oro", 1), 0, "nothing to take that is not there")
	# far away: no access
	horse.pos = P.pos + Vector3(20, 0, 0)
	h.eq(PO.bag_take(w, horse.id, "madera", 1), 0, "too far to reach the bag")
	h.ok(w.last_msg().contains("Acércate"), "it tells you to come closer")
	# riding it: access
	P.mount = {"id": horse.id, "kind": horse.kind}
	h.ok(PO.bag_near(w, horse.id), "riding it, the bag is at hand")
	P.mount = null
	horse.pos = P.pos + Vector3(2, 0, 0)
	# a wolf has no bag
	var wolf := pet(w, "lobo", -2, 0)
	h.eq(PO.bag_put(w, wolf.id, "madera", 1), 0, "a wolf has no saddlebags")
	# death: the bag falls where it died
	var loot0: int = w.loot.size()
	Pets.pet_die(w, horse)
	h.eq(PO.entry(w, horse.id), null, "the dead pet leaves the roster")
	var got := 0
	for l in w.loot:
		if l.item == "madera" or l.item == "hierro":
			got += int(l.n)
	h.eq(w.loot.size() - loot0, 2, "two loot piles fell")
	h.eq(got, 103, "everything that was in the bag is on the ground")


func _mount(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var horse := pet(w, "caballo", 2.5, 0)
	var wolf := pet(w, "lobo", -2.5, 0)
	step(w, 2)
	wolf.pos = w.P.pos + Vector3(20, 0, 0)
	h.ok(not PO.mount_pet(w, wolf.id), "a far pet cannot be mounted")
	h.ok(w.last_msg().contains("Volver a mí"), "it suggests calling it back")
	horse.pos = w.P.pos + Vector3(2.5, 0, 0)
	h.ok(PO.mount_pet(w, horse.id), "mount the chosen pet")
	h.ok(w.P.has_meta("mnt"), "the climb started")
	var t := 0
	while w.P.mount == null and t < 300:
		step(w, 1)
		t += 1
	h.ok(w.P.mount != null and String(w.P.mount.id) == String(horse.id), "in the saddle of the horse, not the wolf")
	h.ok(not PO.mount_pet(w, wolf.id), "riding: no other mount")
	h.ok(PO.mount_pet(w, horse.id), "the same pet again: get off")
	step(w, 90)
	h.ok(w.P.mount == null, "off the horse")


func _save(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var horse := pet(w, "caballo", 2, 0)
	var wolf := pet(w, "lobo", -2, 0)
	w.P.inv.madera = 10
	PO.bag_put(w, horse.id, "madera", 4)
	PO.order_one(w, horse.id, "esp")
	PO.order_one(w, wolf.id, "ven")
	var nm := PO.pet_name(PO.entry(w, horse.id))
	h.ok(Save.save(w, PATH), "save writes")
	var w2 = new_world(spot)
	h.ok(Save.load_game(w2, PATH), "load reads")
	var e2 = PO.entry(w2, horse.id)
	h.ok(e2 != null, "the horse is in the roster")
	if e2 != null:
		h.eq(String(e2.get("ord", "")), "esp", "its order is kept")
		h.eq(int(e2.get("bag", {}).get("madera", 0)), 4, "its saddlebags are kept")
		h.eq(String(e2.get("nm", "")), nm, "its name is kept")
	var w2e = PO.entry(w2, wolf.id)
	h.eq(String(w2e.get("ord", "seg")) if w2e != null else "", "seg", "a one-off order loads as seg")
	# tolerant reading
	var dst := {"id": "x", "kind": "lobo"}
	PO.load_entry({"nm": 5, "ord": "atq", "hx": "a", "bag": {"madera": 3}}, dst)
	h.ok(not dst.has("nm") and not dst.has("ord") and not dst.has("hx") and not dst.has("bag"), "bad fields are dropped (and a wolf has no bag)")
	var dst2 := {"id": "y", "kind": "caballo"}
	PO.load_entry({"bag": {"madera": 3, "no_existe": 2, "hierro": -1}}, dst2)
	h.eq(dst2.get("bag"), {"madera": 3}, "only real items with a positive count")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _panel(h, spot: Vector2) -> void:
	var w = new_world(spot)
	var horse := pet(w, "caballo", 2, 0)
	var wolf := pet(w, "lobo", -2, 0)
	w.P.inv.madera = 10
	w.set_meta("iv_tab", "pets")
	w.set_meta("pet_sel", "")
	var ui = load("res://scripts/game/ui_inv.gd").new()
	h.tree.root.add_child(ui)
	ui.refresh_inv(w)
	var b = ui.find_child("pord_all_esp", true, false)
	h.ok(b != null, "the panel shows the orders for all")
	if b != null:
		b.pressed.emit()
	h.eq(String(horse.pord.o), "esp", "the button orders the horse")
	h.eq(String(wolf.pord.o), "esp", "and the wolf")
	h.ok(ui.find_child("pet_" + String(wolf.id), true, false) != null, "one card per pet")
	h.ok(ui.pet_key(5), "key 6 = volver a mí for all")
	h.eq(String(wolf.pord.o), "ven", "key 6 recalled the wolf")
	var c = ui.find_child("pet_" + String(horse.id), true, false)
	if c != null:
		c.pressed.emit()
	h.eq(String(w.get_meta("pet_sel", "")), String(horse.id), "clicking a card chooses that pet")
	h.ok(ui.find_child("pet_mount", true, false) != null, "the horse shows its saddle and Montar")
	var bi = ui.find_child("bagin_madera", true, false)
	h.ok(bi != null, "your inventory is shown next to the saddlebags")
	if bi != null:
		bi.pressed.emit()
	h.eq(int(PO.entry(w, horse.id).bag.get("madera", 0)), 1, "clicking an item stores one")
	var bo = ui.find_child("bagout_madera", true, false)
	h.ok(bo != null, "the stored item is shown in the bag")
	ui.pet_key(3)
	h.eq(String(horse.pord.o), "def", "key 4 = defenderme, only for the chosen pet")
	h.eq(String(wolf.pord.o), "ven", "the other pet keeps its order")
	var u = ui.find_child("pet_unpick", true, false)
	if u != null:
		u.pressed.emit()
	h.eq(String(w.get_meta("pet_sel", "")), "", "Todas: back to ordering all")
	w.set_meta("pet_sel", String(wolf.id))
	ui.refresh_inv(w)
	h.ok(ui.find_child("pet_mount", true, false) != null and ui.find_child("bagin_madera", true, false) == null, "a wolf: saddle, no saddlebags")
	# aiming
	var cam_at: Vector3 = w.P.pos + Vector3(0, 1.6, -4)
	var aim = PO.aim_pet(w, cam_at, (horse.pos + Vector3(0, 0.8, 0)) - cam_at)
	h.ok(aim != null and String(aim.id) == String(horse.id), "aiming at the horse picks it")
	ui.queue_free()
