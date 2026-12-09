## Fauna (wildlife.gd, flyers.gd, dragon_fire.gd, wild_looks.gd): manadas de lobos que cazan, comen y se
## reagrupan, ciervos que huyen en rebaño, osos grandes que se yerguen, cargan y matan lobos, aliento de
## fuego del Dragón Negro (cono, aviso, manchas que se apagan), wyvern más rápido. Mundo sin generar; se
## llama a update_mobs / Wildlife.tick directamente.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const WL := preload("res://scripts/sim/wildlife.gd")
const Fly := preload("res://scripts/sim/flyers.gd")
const Fire := preload("res://scripts/sim/dragon_fire.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const CV := preload("res://scripts/game/creature_visual.gd")
const Looks := preload("res://scripts/game/wild_looks.gd")
const Combat := preload("res://scripts/sim/combat.gd")

const DT := 1.0 / 60.0
const L1 := {"lvl": 1, "rar": 0}

var spot := Vector2.ZERO


func run(h) -> void:
	_find_flat(h)
	_tables(h)
	_packs(h)
	_hunt(h)
	_deer(h)
	_bear(h)
	_encircle(h)
	_busy(h) # a hunt stays on its prey; a blow peels only some of the pack
	_dragon(h)
	_wyvern(h)
	_visuals(h)
	h.finished = true


func _find_flat(h) -> void:
	for i in 900:
		var a := i * 0.7
		var r := 60.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.biome(x, z) == "pradera"
		for k in 16:
			var px := x + sin(k * 0.39) * 45
			var pz := z + cos(k * 0.39) * 45
			if not good or Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0:
				good = false
		if good:
			spot = Vector2(x, z)
			return
	h.ok(false, "found a flat spot")


func fresh():
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	w.P.pos = Vector3(spot.x + 400, 0, spot.y)
	return w


func step(w, n: int) -> void:
	for i in n:
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)
		WL.tick(w, DT)


func _tables(h) -> void:
	h.near(float(Ref.mob("oso").sc), 1.6, 1e-9, "oso: sc 1.6 (mucho más grande)")
	h.ok(float(Ref.mob("oso").hp) > 170, "oso: más vida que la referencia")
	h.near(float(Ref.mob("dragon_negro").sc), 1.8, 1e-9, "dragón: sc 1.8")
	var w = fresh()
	var b: Dictionary = Mobs.mk_mob(w, "oso", spot.x, spot.y, null, L1)
	h.near(float(b.r), 1.2 * 1.6 * float(b.szk), 1e-6, "oso: radio de choque ×1.6 (× tamaño por nivel)")
	h.near(float(b.vscale), 1.6 * float(b.szk), 1e-6, "oso: escala visual 1.6 (× tamaño por nivel)")
	var d: Dictionary = Mobs.mk_mob(w, "dragon_negro", spot.x, spot.y, "dragon_negro")
	h.ok(float(d.r) > 5.0 and float(d.cy) > 3.0, "dragón: radio %.2f y centro %.2f más grandes" % [d.r, d.cy])


func _packs(h) -> void:
	var w = fresh()
	var sizes := {}
	for i in 30:
		var before: int = w.ents.size()
		WL.spawn_group(w, "lobo", spot.x + i * 200, spot.y)
		var wolves := 0
		for o in w.ents.slice(before):
			if o.kind == "lobo" and String(o.get("role", "")) == "pack": # los demás: solitarios / acechadores (test_creatures.gd)
				wolves += 1
		if wolves > 0:
			sizes[wolves] = true
	var ok := true
	for n in sizes:
		ok = ok and n >= WL.PACK_MIN and n <= WL.PACK_MAX
	h.ok(ok and sizes.size() >= 3, "manadas de 3 a 7 lobos (%s)" % str(sizes.keys()))
	var pk: Dictionary = w.packs.values()[0]
	var alpha = w.find_ent(pk.alpha)
	var other = w.find_ent(pk.ids[1])
	h.ok(alpha.get("alpha", false), "la manada tiene un alfa")
	h.ok(float(alpha.vscale) > float(other.vscale) and float(alpha.max) > float(other.max), "el alfa es mayor y más duro")
	var w2 = fresh()
	WL.spawn_group(w2, "ciervo", spot.x, spot.y)
	var herd := {}
	for o in w2.ents:
		if o.kind == "ciervo":
			herd[o.herd] = int(herd.get(o.herd, 0)) + 1
	h.ok(herd.size() == 1 and int(herd.values()[0]) >= WL.HERD_MIN, "los ciervos aparecen en rebaño")


func _hunt(h) -> void:
	var w = fresh()
	var pk: Dictionary = WL.spawn_pack(w, spot.x, spot.y, 5, L1)
	WL.spawn_herd(w, spot.x + 30, spot.y, 3, L1)
	var seen := {}
	var howls := 0
	for i in 60 * 70:
		step(w, 1)
		seen[pk.st] = true
		for e in w.events:
			if e.k == "aullido":
				howls += 1
		w.events.clear()
		if seen.has("regroup") and pk.st == "roam":
			break
	h.ok(seen.has("stalk"), "la manada acecha")
	h.ok(seen.has("chase"), "la manada persigue")
	h.ok(seen.has("eat"), "la manada derriba al ciervo y come")
	h.ok(seen.has("regroup"), "tras comer se reagrupa junto al alfa")
	h.ok(howls >= 2, "aúllan al cazar y al terminar (%d)" % howls)
	var deer := 0
	for o in w.ents:
		if o.kind == "ciervo":
			deer += 1
	h.eq(deer, 2, "un ciervo menos")
	h.ok(w.carcasses.size() >= 1 and w.carcasses[0].kind == "ciervo", "queda la carroña del ciervo")
	h.ok(float(pk.fed) > 0, "saciados: no cazan otra vez enseguida")
	var meat := false
	for l in w.loot:
		meat = meat or l.item == "carne"
	h.ok(meat, "la presa deja carne")
	h.eq(int(w.stats.kills.get("ciervo", 0)), 0, "la caza de los lobos no cuenta como muerte del jugador")
	# la carroña desaparece
	for c in w.carcasses:
		c.t = 0.01
	WL.tick(w, DT)
	h.eq(w.carcasses.size(), 0, "la carroña se pudre")


func _deer(h) -> void:
	var w = fresh()
	var herd: Array = WL.spawn_herd(w, spot.x, spot.y, 4, L1)
	var d0: Dictionary = herd[0]
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", spot.x - 12, spot.y, null, L1)
	wolf.pack = "none"
	w.P.adm.noai = false
	var p0: Vector3 = d0.pos
	step(w, 30)
	h.ok(float(d0.flee_t) > 0, "el ciervo ve al lobo y huye")
	var fled := 0
	for d in herd:
		if float(d.get("flee_t", 0.0)) > 0:
			fled += 1
	h.eq(fled, 4, "la alarma corre por todo el rebaño")
	h.ok(JS.hypot(d0.pos.x - wolf.pos.x, d0.pos.z - wolf.pos.z) > JS.hypot(p0.x - wolf.pos.x, p0.z - wolf.pos.z), "se aleja del lobo")
	var hopped := false
	for i in 60:
		step(w, 1)
		hopped = hopped or float(d0.y) > 0.2
	h.ok(hopped, "huye a saltos")
	# jugador
	var w2 = fresh()
	var h2: Array = WL.spawn_herd(w2, spot.x, spot.y, 3, L1)
	w2.P.pos = Vector3(spot.x - 8, Terrain.ground(spot.x - 8, spot.y), spot.y)
	step(w2, 10)
	h.ok(float(h2[0].flee_t) > 0, "huye también del jugador")
	# se cansan
	d0.stam = 0.0
	d0.flee_t = 3.0
	var r: Array = WL.ai(w, d0, DT, 0.0, false)
	h.near(float(r[2]), float(Ref.mob("ciervo").spd) * WL.DEER_TIRED, 1e-6, "ciervo cansado: más lento")


func _bear(h) -> void:
	# erguirse y rugir al ver al jugador, luego cargar
	var w = fresh()
	var b: Dictionary = Mobs.mk_mob(w, "oso", spot.x, spot.y, null, L1)
	w.P.pos = Vector3(spot.x + 12, Terrain.ground(spot.x + 12, spot.y), spot.y)
	w.P.adm.god = true
	step(w, 2)
	h.eq(int(b.pose), 3, "el oso se yergue (pose 3)")
	h.ok(w.events.any(func(e): return e.k == "oso_ruge"), "y ruge")
	var still: Vector3 = b.pos
	step(w, 30)
	h.ok(b.pos.distance_to(still) < 0.3, "erguido no se mueve")
	var charged := false
	var maxv := 0.0
	for i in 120:
		step(w, 1)
		charged = charged or bool(b.get("charging", false))
		maxv = maxf(maxv, float(b.mv))
	h.ok(charged and maxv > float(Ref.mob("oso").spd) * 1.2 * w.mob_pace, "carga contra el jugador (%.1f m/s)" % maxv)
	var swiped := false
	for i in 240:
		step(w, 1)
		swiped = swiped or int(b.pose) == 1
	h.ok(swiped, "zarpazo (pose 1)")
	# oso contra una manada grande: puede matar lobos
	var w2 = fresh()
	var pk: Dictionary = WL.spawn_pack(w2, spot.x, spot.y, 7, L1)
	var bear: Dictionary = Mobs.mk_mob(w2, "oso", spot.x + 20, spot.y, null, L1)
	var hunted := false
	for i in 60 * 50:
		step(w2, 1)
		hunted = hunted or pk.prey == bear.id
	h.ok(hunted, "manada de 7: caza al oso")
	var dead_wolves := 0
	for c in w2.carcasses:
		if c.kind == "lobo":
			dead_wolves += 1
	h.ok(dead_wolves >= 1, "el oso mata lobos (%d)" % dead_wolves)
	h.ok(float(bear.hp) < float(bear.max), "los lobos hieren al oso")
	# manada pequeña: no se atreve
	var w3 = fresh()
	var pk3: Dictionary = WL.spawn_pack(w3, spot.x, spot.y, 3, L1)
	var b3: Dictionary = Mobs.mk_mob(w3, "oso", spot.x + 20, spot.y, null, L1)
	step(w3, 200)
	h.ok(pk3.prey != b3.id, "una manada de 3 no caza osos")


func _encircle(h) -> void:
	var w = fresh()
	w.P.adm.god = true
	var pk: Dictionary = WL.spawn_pack(w, spot.x, spot.y, 6, L1)
	w.P.pos = Vector3(spot.x + 12, Terrain.ground(spot.x + 12, spot.y), spot.y)
	step(w, 60 * 6)
	h.eq(pk.st, "player", "la manada va a por el jugador")
	var angs: Array = []
	var near := 0
	for id in pk.ids:
		var o = w.find_ent(id)
		var d := JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
		if d < WL.RING_R + 3.0:
			near += 1
		angs.append(atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z))
	angs.sort()
	var gap := 0.0
	for i in angs.size():
		var a2: float = angs[(i + 1) % angs.size()] + (TAU if i == angs.size() - 1 else 0.0)
		gap = maxf(gap, a2 - float(angs[i]))
	h.ok(near >= 4, "cercan al jugador (%d de 6 a menos de %.1f m)" % [near, WL.RING_R + 3])
	h.ok(gap < PI * 0.9, "rodeándolo, no en fila (hueco máximo %.2f rad)" % gap)


## Sight used to flip a whole hunting pack (and a bear already fighting wolves) onto the player.
## The hunt stays; a blow peels the wolf that was hit plus the nearest others, not the whole pack.
func _busy(h) -> void:
	var w = fresh()
	var pk: Dictionary = WL.spawn_pack(w, spot.x, spot.y, 6, L1)
	var deer: Dictionary = WL.spawn_herd(w, spot.x + 28.0, spot.y, 1, L1)[0]
	deer.max = 8000.0
	deer.hp = 8000.0
	var started := false
	for _i in 60 * 20:
		step(w, 1)
		if (pk.st == "stalk" or pk.st == "chase") and String(pk.prey) == String(deer.id):
			started = true
			break
	h.ok(started, "la manada empieza a cazar al ciervo")
	var alpha = w.find_ent(pk.alpha)
	w.P.adm.god = true
	var px: float = alpha.pos.x + 14.0
	var pz: float = alpha.pos.z
	w.P.pos = Vector3(px, Terrain.ground(px, pz), pz)
	var prey_id := String(pk.prey)
	for _i in 60 * 4:
		step(w, 1)
	h.ok(pk.st == "stalk" or pk.st == "chase", "verte no le quita la caza (estado %s)" % pk.st)
	h.eq(String(pk.prey), prey_id, "sigue siendo el ciervo")
	h.eq((pk.get("peel", []) as Array).size(), 0, "sin golpe nadie se separa")
	var victim = null
	var far := -1.0
	for id in pk.ids:
		var e = w.find_ent(id)
		if e == null:
			continue
		var dd: float = JS.hypot(e.pos.x - w.P.pos.x, e.pos.z - w.P.pos.z)
		if dd > far:
			far = dd
			victim = e
	h.ok(victim != null, "hay un lobo que herir")
	Combat.hurt(w, victim, 8.0)
	# The chase can leave a wolf against a lip. Put this one back on the flat
	# spot so the check is the steering, not cliff pathing.
	victim.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	victim.y = 0.0
	victim.vx = 0.0
	victim.vz = 0.0
	w.P.pos = Vector3(spot.x + 9.0, Terrain.ground(spot.x + 9.0, spot.y), spot.y)
	var d0: float = JS.hypot(victim.pos.x - w.P.pos.x, victim.pos.z - w.P.pos.z)
	for _i in 60 * 2:
		step(w, 1)
	var peel: Array = pk.get("peel", [])
	h.ok(peel.has(String(victim.id)), "el lobo herido viene")
	h.eq(peel.size(), pk.ids.size(), "toda la manada ayuda al lobo herido")
	h.ok(pk.ids.all(func(id): return String(w.find_ent(String(id)).get("retaliate", "")) == "me"), "el grupo se vuelve contra quien lo atacó")
	var d1: float = JS.hypot(victim.pos.x - w.P.pos.x, victim.pos.z - w.P.pos.z)
	h.ok(d1 < d0 - 2.0, "el herido se acerca (%.1f → %.1f)" % [d0, d1])
	# bear already on the wolves: the player walking up does not steal it; a blow does
	var w2 = fresh()
	var pk2: Dictionary = WL.spawn_pack(w2, spot.x, spot.y, 6, L1)
	var bear: Dictionary = Mobs.mk_mob(w2, "oso", spot.x + 18.0, spot.y, null, L1)
	bear.max = 8000.0
	bear.hp = 8000.0
	for id2 in pk2.ids:
		var e2 = w2.find_ent(id2)
		if e2 != null:
			e2.max = 8000.0
			e2.hp = 8000.0
	var chasing := false
	for _i in 60 * 40:
		step(w2, 1)
		if pk2.prey == bear.id and pk2.st == "chase":
			chasing = true
			break
	h.ok(chasing, "la manada persigue al oso")
	w2.P.adm.god = true
	var bx: float = bear.pos.x + 11.0
	var bz: float = bear.pos.z
	w2.P.pos = Vector3(bx, Terrain.ground(bx, bz), bz)
	for _i in 60 * 3:
		step(w2, 1)
	h.ok(pk2.st != "player" and String(pk2.prey) == String(bear.id), "los lobos no sueltan al oso por verte (%s)" % pk2.st)
	h.ok(bear.pos.distance_to(w2.P.pos) > 6.0, "el oso no carga contra el jugador (%.1f m)" % bear.pos.distance_to(w2.P.pos))
	Combat.hurt(w2, bear, 12.0)
	h.eq(String(bear.get("retaliate", "")), "me", "el oso cambia de objetivo al recibir el golpe")
	var bs: Array = load("res://scripts/sim/retaliation.gd").steer(w2, bear, DT)
	h.ok(bs.size() == 4 and float(bs[2]) > 0.0, "el oso recibe dirección hacia quien lo golpeó (%s)" % str(bs))
	step(w2, 1)
	h.ok(absf(JS.wrap_a(float(bear.face) - atan2(w2.P.pos.x - bear.pos.x, w2.P.pos.z - bear.pos.z))) < 0.8, "golpeado, el oso encara al jugador en el siguiente paso")
	h.ok(pk2.st == "chase" or pk2.st == "stalk" or pk2.st == "flee", "los lobos siguen con el oso (%s)" % pk2.st)


func _dragon(h) -> void:
	var land := spot
	for i in 900:
		var a0 := i * 0.7
		var r0 := 60.0 + i * 0.5
		var x0 := sin(a0) * r0
		var z0 := cos(a0) * r0
		if Terrain.biome(x0, z0) == "pradera" and Terrain.slope_at(x0, z0) <= Fly.DRG_LAND_SLOPE and Terrain.ground(x0, z0) > 1.0:
			land = Vector2(x0, z0)
			break
	var m := Vector3(0, 5, 0)
	var a := Vector3(0, 0, 18)
	h.ok(Fire.in_cone(m, a, Vector3(0, 1, 12)), "cono: dentro en el eje")
	h.ok(not Fire.in_cone(m, a, Vector3(9, 1, 8)), "cono: fuera a un lado")
	h.ok(not Fire.in_cone(m, a, Vector3(0, 1, -4)), "cono: fuera por detrás")
	# aliento en tierra: aviso (pose 1 + abanico) y luego fuego que quema al jugador del cono
	var w = fresh()
	var o: Dictionary = Mobs.mk_mob(w, "dragon_negro", land.x, land.y, "dragon_negro")
	w.P.pos = Vector3(land.x + 14, Terrain.ground(land.x + 14, land.y), land.y)
	o.fight = true
	o.st = "land"
	o.st_t = 0.0
	o.sx = land.x
	o.sz = land.y
	o.atk = 99.0
	o.bcd = 99.0
	step(w, 1)
	h.eq(o.st, "breath_wind", "aterriza y avisa")
	h.eq(int(o.pose), 1, "aviso: cabeza en alto (pose 1)")
	h.ok(w.events.any(func(e): return e.k == "dfire_tele"), "abanico de aviso en el suelo")
	var hp0: float = w.P.hp
	var wind_t: float = o.st_t
	step(w, int(wind_t / DT) - 2)
	h.near(w.P.hp, hp0, 1e-6, "durante el aviso no quema (da tiempo a apartarse)")
	var lost := 0.0
	var breathed := false
	for i in 60 * 4:
		w.P.hp = 100.0
		step(w, 1)
		lost += 100.0 - w.P.hp
		breathed = breathed or (o.st == "breath" and o.get("br") != null)
	h.ok(breathed, "escupe fuego (o.br)")
	h.ok(lost > 20.0, "el chorro quema al jugador en el cono (%.0f)" % lost)
	h.ok(w.fire_patches.size() > 3, "deja manchas de fuego (%d)" % w.fire_patches.size())
	h.eq(o.st, "walk", "y vuelve a despegar")
	# las manchas se apagan
	var w2 = fresh()
	Fire.add_patch(w2, spot.x, spot.y)
	h.eq(w2.fire_patches.size(), 1, "mancha creada")
	for i in int(Fire.PATCH_T / DT) + 2:
		WL.tick(w2, DT)
	h.eq(w2.fire_patches.size(), 0, "la mancha se apaga a los %.0f s" % Fire.PATCH_T)
	# la mancha quema a quien la pisa
	var w3 = fresh()
	w3.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	Fire.add_patch(w3, spot.x, spot.y)
	for i in 60:
		WL.tick(w3, DT)
	h.ok(w3.P.hp < 100.0, "pisar el fuego quema")
	# quemar criaturas no da experiencia al jugador
	var w4 = fresh()
	var deer: Dictionary = Mobs.mk_mob(w4, "ciervo", spot.x, spot.y, null, L1)
	var xp0: float = float(w4.P.xp)
	WL.nat_hurt(w4, deer, 999.0)
	h.ok(deer.gone, "el fuego mata al ciervo")
	h.near(float(w4.P.xp), xp0, 1e-9, "sin experiencia para el jugador")
	# pasada en vuelo: aviso con anillos y aliento en movimiento
	var w5 = fresh()
	var o5: Dictionary = Mobs.mk_mob(w5, "dragon_negro", spot.x, spot.y, "dragon_negro")
	w5.P.pos = Vector3(spot.x + 20, Terrain.ground(spot.x + 20, spot.y), spot.y)
	w5.P.adm.god = true
	var states := {}
	for i in 60 * 40:
		step(w5, 1)
		states[o5.st] = true
		if states.has("strafe") and states.has("breath"):
			break
	h.ok(states.has("strafe_wind") and states.has("strafe"), "pasadas de fuego en vuelo")
	h.ok(states.has("land") and states.has("breath"), "y aliento en tierra")


func _wyvern(h) -> void:
	var w = fresh()
	var o: Dictionary = Mobs.mk_mob(w, "wyvern", spot.x, spot.y, "wyvern")
	o.fight = true
	o.dcd = 99.0
	o.scd = 99.0
	o.atk = 99.0
	var tgt := {"pos": Vector3(spot.x + 40, 0, spot.y), "alive": true, "id": "me"}
	var r: Array = Fly.tick(w, o, tgt, 40.0, DT, 0.0, false)
	h.ok(float(r[2]) > float(Ref.mob("wyvern").spd) * 1.3, "wyvern más rápido que antes (%.1f > 11)" % r[2])
	h.ok(Fly.steer(o) > 5.0 and Fly.turn(o) > 4.0, "giros más cerrados")
	h.ok(Fly.WYV_DIVE_SPD > 34.0 and Fly.WYV_DIVE_CD < 9.0, "picados más rápidos y frecuentes")
	o.scd = 0.0
	Fly.tick(w, o, {"pos": Vector3(spot.x + 15, 0, spot.y), "alive": true, "id": "me"}, 15.0, DT, 0.0, false)
	h.eq(o.st, "swoop", "pasada rasante")
	h.ok(Fly.steer({"kind": "dragon_negro"}) < Fly.steer(o), "el dragón vira más pesado que el wyvern")


func _visuals(h) -> void:
	var cv = CV.new()
	cv.setup("oso")
	if load("res://scripts/game/bear_rig.gd").available():
		h.ok(cv.has_meta("dragon_glb"), "oso: el nuevo rig de animación se ha enlazado")
	else:
		h.ok(cv.torso.scale.x > cv.head.scale.x * 1.8, "oso: el cuerpo es mucho mayor que la cabeza")
		h.ok(cv.has_meta("rear_piv"), "oso: pivote para erguirse")
		var o := {"wob": 0.0, "pose": 3, "pose_t": 0.0}
		for i in 60:
			cv.anim(o, 0.0, i * DT, DT)
		var piv: Node3D = cv.get_meta("rear_piv")
		h.ok(piv.rotation.x < -0.7, "oso erguido: el cuerpo se levanta (%.2f)" % piv.rotation.x)
	cv.free()
	# paso sin patinar: el pie apoyado va a la velocidad del suelo
	for sp in [1.5, 4.0, 7.0, 10.0]:
		var g: Vector2 = Looks.bear_gait(sp, 1.6)
		var foot := 2.0 * Looks.BEAR_LEG_LEN * 1.6 * sin(g.x) * g.y / PI
		h.near(foot, sp, sp * 0.15, "oso a %.1f m/s: pies sin patinar (%.2f)" % [sp, foot])
	# dragón / wyvern: proporciones por jefe
	var d = CV.new()
	d.setup("dragon_negro")
	h.ok(d.has_meta("dragon_glb") or (d.wyvern != null and d.wyvern.kind == "dragon_negro"), "dragón: modelo esquelético con su tipo")
	d.free()
