## Criaturas (petición del usuario): tabla de perfiles (creature_profiles.gd), pelaje y tamaño por individuo
## y nivel, papeles (creature_roles.gd: manada / solitario / acechador / emboscado / territorial / asustadizo),
## choque de cuerpos (crowd.gd), derribo, forcejeo, sangrado y veneno (afflictions.gd), agarre del wyvern,
## red y guardado. Mundo sin generar; la maleza y los árboles se ponen a mano.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const WL := preload("res://scripts/sim/wildlife.gd")
const Prof := preload("res://scripts/data/creature_profiles.gd")
const Roles := preload("res://scripts/sim/creature_roles.gd")
const Aff := preload("res://scripts/sim/afflictions.gd")
const Crowd := preload("res://scripts/sim/crowd.gd")
const Fly := preload("res://scripts/sim/flyers.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Looks := preload("res://scripts/game/wild_looks.gd")
const CV := preload("res://scripts/game/creature_visual.gd")

const DT := 1.0 / 60.0
const ANIMALS := ["lobo", "oso", "ciervo", "jabali", "arana", "escorpion", "espectro"]

var spot := Vector2.ZERO


func run(h) -> void:
	_find_flat(h)
	_profiles(h)
	_skin_size(h)
	_collision(h)
	_roles_assign(h)
	_stalker(h)
	_struggle(h)
	_bleed(h)
	_npc(h)
	_net_save(h)
	_territorial(h)
	_ambushers(h)
	_solitary(h)
	_stampede(h)
	_visuals(h)
	h.finished = true


func _find_flat(h) -> void:
	for i in 900:
		var a := i * 0.7
		var r := 60.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.biome(x, z) == "pradera"
		for rr in [0.0, 15.0, 30.0, 45.0]:
			for k in 16:
				var px: float = x + sin(k * 0.39) * rr
				var pz: float = z + cos(k * 0.39) * rr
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
	w.P.food = 20.0 # sin regeneración: el daño se lee exacto
	return w


func put_player(w, dx: float, dz: float = 0.0) -> void:
	var x := spot.x + dx
	var z := spot.y + dz
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)


func look_at(w, p: Vector3) -> void:
	w.P.yaw = atan2(p.x - w.P.pos.x, p.z - w.P.pos.z)


func bush(w, dx: float, dz: float) -> void:
	w.bushes.append({"x": spot.x + dx, "z": spot.y + dz, "h": 1.0, "removed": false})
	if w.has_meta("cover_grid"):
		w.remove_meta("cover_grid")


func step(w, n: int) -> void:
	for i in n:
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)
		WL.tick(w, DT)


func mob(w, kind: String, dx: float, dz: float = 0.0, opt: Dictionary = {"lvl": 1, "rar": 0}) -> Dictionary:
	return Mobs.mk_mob(w, kind, spot.x + dx, spot.y + dz, null, opt)


# ======================================================================= tabla de perfiles
func _profiles(h) -> void:
	var ok := true
	var bad := []
	for k in Prof.PROFILE:
		var p: Dictionary = Prof.PROFILE[k]
		if Ref.mob(k).is_empty():
			bad.append(k + ": no existe en MOB")
		var sum := 0.0
		for r in p.get("roles", {}):
			if not ["pack", "solitary", "stalker", "ambusher", "territorial", "skittish"].has(r):
				bad.append(k + ": papel " + r)
			sum += float(p.roles[r])
		if sum > 1.0001:
			bad.append(k + ": pesos > 1")
		var d := String(p.get("def", ""))
		if d != "" and not p.roles.has(d):
			bad.append(k + ": def fuera de roles")
		for f in p.get("fx", {}):
			if not ["pin", "knock", "grab", "bleed", "poison", "back"].has(f):
				bad.append(k + ": fx " + f)
		for s in p.get("skins", []):
			if s.size() != 4 or not (s[1] is Color) or not (s[2] is Color) or int(s[3]) < 0 or int(s[3]) > 4:
				bad.append(k + ": pelaje " + str(s))
	h.ok(bad.is_empty(), "tabla de perfiles válida %s" % str(bad))
	for k in ANIMALS:
		var p := Prof.of(k)
		h.ok(p.get("skins", []).size() >= 3 and p.get("size", false), "%s: pelajes y tamaño por nivel" % k)
	# un representante de cada papel
	var have := {}
	for k in Prof.PROFILE:
		for r in Prof.PROFILE[k].get("roles", {}):
			have[r] = true
	for r in ["pack", "solitary", "stalker", "ambusher", "territorial", "skittish"]:
		h.ok(have.has(r), "algún perfil tiene el papel %s" % r)
	h.ok(Prof.of("oso").fx.has("pin") and float(Prof.of("oso").fx.bleed[0]) > float(Prof.of("lobo").fx.bleed[0]), "oso: te inmoviliza y sangras más")
	h.ok(Prof.of("arana").fx.has("poison") and not Prof.of("arana").fx.has("bleed"), "araña: veneno, no sangrado")
	h.ok(Prof.of("jabali").fx.has("knock") and not Prof.of("jabali").fx.has("pin") and float(Prof.of("jabali").fx.bleed[1]) < 5, "jabalí: derriba y cornea (sangrado corto), sin inmovilizar")
	h.ok(Prof.of("wyvern").fx.has("grab"), "wyvern: agarra desde el aire")
	h.ok(Prof.of("gob_exp").fx.has("back") and String(Prof.of("gob_exp").hide) == "group", "goblin explorador: puñalada por la espalda en grupo")
	h.eq(Prof.pick_role("lobo", 0.1), "pack", "pick_role: pesos (manada)")
	h.eq(Prof.pick_role("lobo", 0.7), "solitary", "pick_role: pesos (solitario)")
	h.eq(Prof.pick_role("lobo", 0.95), "stalker", "pick_role: pesos (acechador)")


# ======================================================================= pelaje y tamaño
func _skin_size(h) -> void:
	h.eq(Prof.skin_index("lobo", "e123"), Prof.skin_index("lobo", "e123"), "pelaje: mismo id → mismo pelaje")
	h.near(Prof.size_k(10, "e7"), Prof.size_k(10, "e7"), 1e-12, "tamaño: mismo id y nivel → mismo tamaño")
	var seen := {}
	for i in 60:
		seen[Prof.skin(String("lobo"), "e%d" % i)[0]] = true
	h.ok(seen.size() == 4, "lobos: salen los 4 pelajes (%s)" % str(seen.keys()))
	var bs := {}
	for i in 60:
		bs[Prof.skin("oso", "o%d" % i)[0]] = true
	h.ok(bs.has("pardo") and bs.has("negro") and bs.has("grizzly") and bs.has("pálido"), "osos: pardo, negro, grizzly, pálido")
	var w = fresh()
	var lo: Dictionary = mob(w, "lobo", 0, 0, {"lvl": 1, "rar": 0})
	var hi: Dictionary = mob(w, "lobo", 5, 0, {"lvl": 40, "rar": 0})
	h.ok(float(lo.szk) < 0.9 and float(hi.szk) > 1.25, "nivel 1 pequeño (%.2f), nivel 40 grande (%.2f)" % [lo.szk, hi.szk])
	h.ok(float(hi.vscale) > float(lo.vscale) * 1.4 and float(hi.r) > float(lo.r) * 1.4, "más escala y radio de choque con el nivel")
	var base_lo: Dictionary = Mobs.mob_stats(Ref.mob("lobo"), 1, Ref.t("RARS")[0])
	var base_hi: Dictionary = Mobs.mob_stats(Ref.mob("lobo"), 40, Ref.t("RARS")[0])
	h.near(float(lo.hp), float(JS.js_round(float(base_lo.hp) * float(lo.szk))), 1e-9, "vida × tamaño (pequeño)")
	h.near(float(hi.hp), float(JS.js_round(float(base_hi.hp) * float(hi.szk))), 1e-9, "vida × tamaño (grande)")
	h.ok(float(hi.dm) / float(base_hi.dm) > float(lo.dm) / float(base_lo.dm), "daño escala con el tamaño")
	h.ok(float(hi.spm) > 1.0 and float(lo.spm) < 1.0, "velocidad escala con el tamaño")
	# el alfa de una manada aún mayor
	var pk: Dictionary = WL.spawn_pack(w, spot.x + 50, spot.y, 4, {"lvl": 20, "rar": 0})
	var a = w.find_ent(pk.alpha)
	var o = w.find_ent(pk.ids[1])
	h.ok(float(a.vscale) > float(o.vscale), "el alfa, más grande que los suyos")
	# sin fauna (pruebas de paridad): nada cambia
	var w0 = fresh()
	w0.fauna = false
	var plain: Dictionary = Mobs.mk_mob(w0, "lobo", spot.x, spot.y, null, {"lvl": 1, "rar": 0})
	h.ok(not plain.has("szk") and not plain.has("role"), "fauna desactivada: el lobo de la referencia")


# ======================================================================= choque de cuerpos
func _collision(h) -> void:
	var w = fresh()
	var a: Dictionary = mob(w, "lobo", 0, 0)
	var b: Dictionary = mob(w, "lobo", 0.05, 0)
	for i in 30:
		Crowd.tick(w, DT)
	var d := JS.hypot(a.pos.x - b.pos.x, a.pos.z - b.pos.z)
	h.ok(d >= (float(a.r) + float(b.r)) * Crowd.SOFT * 0.95, "dos lobos encima: se separan (%.2f m)" % d)
	var w2 = fresh()
	var wolf: Dictionary = mob(w2, "lobo", 0, 0)
	var bear: Dictionary = mob(w2, "oso", 0.3, 0)
	var w0: Vector3 = wolf.pos
	var b0: Vector3 = bear.pos
	Crowd.tick(w2, DT)
	h.ok(w0.distance_to(wolf.pos) > b0.distance_to(bear.pos) * 1.5, "el oso, más pesado, se mueve menos (%.2f frente a %.2f)" % [b0.distance_to(bear.pos), w0.distance_to(wolf.pos)])
	var w3 = fresh()
	put_player(w3, 0)
	var c: Dictionary = mob(w3, "lobo", 0.1, 0)
	for i in 30:
		Crowd.tick(w3, DT)
	var dp := JS.hypot(c.pos.x - w3.P.pos.x, c.pos.z - w3.P.pos.z)
	h.ok(dp >= Crowd.PLAYER_R + float(c.r) * Crowd.SOFT * 0.95, "nadie atraviesa al jugador (%.2f m)" % dp)
	h.near(w3.P.pos.x, spot.x, 1e-9, "al jugador no se le empuja (lo lleva su equipo)")
	# una manada alrededor de su presa: repartida, sin solaparse
	var w4 = fresh()
	var deer: Dictionary = mob(w4, "ciervo", 0, 0)
	var ms: Array = []
	for i in 5:
		ms.append(mob(w4, "lobo", 0.2 * i, 0.1))
	for i in 60:
		Crowd.tick(w4, DT)
	var worst := 99.0
	for i in ms.size():
		for j in range(i + 1, ms.size()):
			worst = minf(worst, JS.hypot(ms[i].pos.x - ms[j].pos.x, ms[i].pos.z - ms[j].pos.z) / ((float(ms[i].r) + float(ms[j].r)) * Crowd.SOFT))
	h.ok(worst > 0.9, "la manada se reparte alrededor de la presa (%.2f × radios)" % worst)


# ======================================================================= papeles
func _roles_assign(h) -> void:
	var w = fresh()
	var roles := {}
	for i in 60:
		var n0: int = w.ents.size()
		WL.spawn_group(w, "lobo", spot.x + i * 200, spot.y)
		for o in w.ents.slice(n0):
			if o.kind == "lobo":
				roles[String(o.role)] = int(roles.get(String(o.role), 0)) + 1
	h.ok(roles.has("pack") and roles.has("solitary") and roles.has("stalker"), "lobos: manada, solitario y acechador (%s)" % str(roles))
	var br := {}
	for i in 40:
		var n1: int = w.ents.size()
		WL.spawn_group(w, "oso", spot.x - i * 200, spot.y)
		for o in w.ents.slice(n1):
			br[String(o.role)] = true
	h.ok(br.has("territorial") and br.has("ambusher"), "osos: territoriales y alguno emboscado (%s)" % str(br.keys()))
	var w2 = fresh()
	h.eq(String(mob(w2, "ciervo", 0).role), "skittish", "ciervo: asustadizo")
	h.eq(String(mob(w2, "arana", 3).role), "ambusher", "araña suelta: emboscada")
	h.eq(String(mob(w2, "lobo", 6).role), "pack", "lobo suelto: de manada")
	h.eq(String(mob(w2, "lobo", 9, 0, {"lvl": 1, "rar": 0, "role": "stalker"}).role), "stalker", "opt.role manda")


# ======================================================================= acechador
func _stalker(h) -> void:
	var w = fresh()
	put_player(w, 0)
	for i in 8:
		bush(w, 8.0 + i * 3.5, (i % 2) * 3.0 - 1.5)
	var o: Dictionary = mob(w, "lobo", 32, 0, {"lvl": 1, "rar": 0, "role": "stalker"})
	var hp0: float = w.P.hp
	var hid := false
	for i in 60 * 15: # atento: lo mira todo el rato
		look_at(w, o.pos)
		step(w, 1)
		hid = hid or int(o.pose) == Roles.POSE_HIDE
	h.ok(hid, "el acechador se agazapa en la maleza")
	h.eq(w.pins.size(), 0, "mientras lo miras no se abalanza")
	h.near(w.P.hp, hp0, 1e-6, "ni te muerde")
	h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) > 6.0, "se queda a distancia")
	# de espaldas (distraído): se abalanza desde la maleza
	var pinned := false
	var pounce_fx := false
	for i in 60 * 20:
		w.P.yaw = atan2(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) # de espaldas al lobo
		step(w, 1)
		pounce_fx = pounce_fx or w.events.any(func(e): return e.k == "pounce")
		w.events.clear()
		if Aff.my_pin(w) != null:
			pinned = true
			break
	h.ok(pounce_fx, "sale de la maleza (evento pounce)")
	h.ok(pinned, "distraído: te derriba y te inmoviliza")
	h.ok(w.P.hp < hp0, "con daño")
	h.ok(Aff.status_t(w, "me", "bleed") > 0, "y sangras")
	h.ok(o.has("pinning") and int(o.pose) == Aff.POSE_PIN, "el lobo encima (pose %d)" % Aff.POSE_PIN)
	# distraído también si peleas o tienes un menú abierto
	var w2 = fresh()
	put_player(w2, 0)
	var o2: Dictionary = mob(w2, "lobo", 8, 0, {"lvl": 1, "rar": 0, "role": "stalker"})
	var q: Dictionary = w2.plist()[0]
	look_at(w2, o2.pos)
	h.ok(not Roles.distracted(w2, q, o2), "mirándolo y quieto: atento")
	w2.ui_open = true
	h.ok(Roles.distracted(w2, q, o2), "con un menú abierto: distraído")
	w2.ui_open = false
	w2.P.st = 10.0
	h.ok(Roles.distracted(w2, q, o2), "sin aguante: distraído")
	w2.P.st = 100.0
	w2.P.gather_cd = 0.5
	h.ok(Roles.distracted(w2, q, o2), "recogiendo: distraído")


# ======================================================================= forcejeo
func _struggle(h) -> void:
	var w = fresh()
	put_player(w, 0)
	var o: Dictionary = mob(w, "lobo", 1.0, 0)
	var q: Dictionary = w.plist()[0]
	h.eq(Aff.pounce_hit(w, o, q), "pin", "el lobo te inmoviliza")
	var pin = Aff.my_pin(w)
	var need := int(pin.need)
	h.ok(need >= 4 and need <= 16, "golpes de clic para quitártelo: %d" % need)
	h.ok(Aff.player_tick(w, DT) and w.P.has_meta("pin"), "inmovilizado: sin control")
	w.input.fw = 1.0
	w.playing = true
	var p0: Vector3 = w.P.pos
	load("res://scripts/sim/player_sim.gd").update_player(w, DT, 0.0)
	h.ok(w.P.pos.distance_to(p0) < 1e-6, "no te puedes mover")
	w.input.fw = 0.0
	var hp_atk: float = o.hp
	for i in need + 3: # la barra baja sola: unos clics de más
		if Aff.my_pin(w) == null:
			break
		w.attack(false) # cada clic cuenta para el forcejeo
		step(w, 3)
	h.eq(Aff.my_pin(w), null, "llenas la barra: te lo quitas de encima")
	h.near(float(o.hp), hp_atk, 1e-9, "los clics no son golpes")
	h.eq(int(o.pose), Aff.POSE_THROWN, "sale despedido")
	h.ok(float(o.get("stun", 0.0)) > 0 and JS.hypot(o.kx, o.kz) > 2.0, "aturdido y empujado")
	h.ok(not w.P.has_meta("pin") or not Aff.player_tick(w, DT), "vuelves a moverte")
	# sin clics: muerde con saña
	var w2 = fresh()
	put_player(w2, 0)
	var o2: Dictionary = mob(w2, "lobo", 1.0, 0)
	Aff.pounce_hit(w2, o2, w2.plist()[0])
	var hp1: float = w2.P.hp
	var T: float = Aff.my_pin(w2).T
	var released := false
	for i in int(T / DT) + 30:
		step(w2, 1)
		if Aff.my_pin(w2) == null:
			released = true
			break
	h.ok(released, "se acaba el tiempo y se aparta")
	h.ok(hp1 - w2.P.hp >= Aff.FAIL_BITES * float(o2.dm), "mordiscos extra (%.1f)" % (hp1 - w2.P.hp))
	h.ok(float(o2.get("stun", 0.0)) <= 0, "sin aturdir")
	# el tamaño manda: un oso cuesta mucho más
	var w3 = fresh()
	put_player(w3, 0)
	var bear: Dictionary = mob(w3, "oso", 1.5, 0, {"lvl": 20, "rar": 0})
	var wolf: Dictionary = mob(w3, "lobo", -1.5, 0, {"lvl": 1, "rar": 0})
	var nb := Aff.need_for(w3, bear, "me", "p", int(Prof.of("oso").fx.pin[1]))
	var nw := Aff.need_for(w3, wolf, "me", "p", int(Prof.of("lobo").fx.pin[1]))
	h.ok(nb > nw * 2, "oso grande: forcejeo mucho más duro (%d frente a %d)" % [nb, nw])
	# un aliado le pega al lobo: te libera
	var w4 = fresh()
	put_player(w4, 0)
	var o4: Dictionary = mob(w4, "lobo", 1.0, 0)
	Aff.pounce_hit(w4, o4, w4.plist()[0])
	load("res://scripts/sim/combat.gd").hurt(w4, o4, 5.0, "", 0.0, 0.0)
	step(w4, 1)
	h.eq(Aff.my_pin(w4), null, "un aliado le pega: te suelta")
	h.ok(w4.msgs.any(func(m): return String(m).contains("liberado")), "«¡Te han liberado!»")


# ======================================================================= sangrado / veneno
func _bleed(h) -> void:
	var w = fresh()
	put_player(w, 0)
	var hp0: float = w.P.hp
	Aff.add_status(w, "me", "p", "bleed", 4.0, 3.0)
	h.ok(w.msgs.any(func(m): return String(m).contains("Sangrado")), "aviso «Sangrado»")
	for i in 60 * 4:
		Aff.tick(w, DT)
	h.near(hp0 - w.P.hp, 12.0, 1.01, "4/s durante 3 s ≈ 12 de daño")
	h.eq(Aff.status_t(w, "me", "bleed"), 0.0, "y se acaba")
	var w2 = fresh()
	put_player(w2, 0)
	w2.P.hp = 60.0
	Aff.add_status(w2, "me", "p", "bleed", 3.0, 30.0)
	Aff.add_status(w2, "me", "p", "poison", 2.0, 30.0)
	for i in 30:
		Aff.tick(w2, DT)
	w2.P.hp += 25.0 # una poción
	Aff.tick(w2, DT)
	h.eq(Aff.status_t(w2, "me", "bleed"), 0.0, "curarte corta el sangrado")
	h.eq(Aff.status_t(w2, "me", "poison"), 0.0, "y el veneno")
	h.ok(w2.msgs.any(func(m): return String(m) == Aff.MSG_STOP), "«Dejas de sangrar»")


# ======================================================================= PNJ
func _npc(h) -> void:
	var w = fresh()
	var npc: Dictionary = mob(w, "aldeano_colina", 0, 0)
	npc.folk = true
	var o: Dictionary = mob(w, "lobo", 1.0, 0)
	h.eq(Aff.pounce_hit(w, o, npc), "pin", "a un vecino también lo derriba")
	var p = Aff.pinned_by(w, String(npc.id))
	h.eq(String(p.vt), "e", "víctima PNJ")
	var done := false
	for i in int(float(p.T) / DT) + 60:
		Aff.tick(w, DT)
		if Aff.pinned_by(w, String(npc.id)) == null:
			done = true
			break
	h.ok(done and not npc.has("pinned"), "el forcejeo del PNJ se resuelve solo")
	h.ok(float(npc.hp) >= 1.0, "los vecinos quedan malheridos, no mueren")


# ======================================================================= red y guardado
func _net_save(h) -> void:
	var w = fresh()
	put_player(w, 0)
	var o: Dictionary = mob(w, "lobo", 1.0, 0)
	Aff.pounce_hit(w, o, w.plist()[0])
	var ns: Dictionary = Aff.net_state(w)
	h.eq(ns.pn.size(), 1, "instantánea: el jugador atrapado")
	h.eq(String(ns.pn[0][0]), "host", "con el id de red del anfitrión")
	h.ok(ns.af.has("host"), "y su sangrado")
	var proto: Dictionary = load("res://scripts/net/protocol.gd").ents(w)
	h.ok(proto.has("pn") and proto.has("af"), "van en el mensaje de criaturas (protocol.gd)")
	# un cliente con id "host" (el espejo) lo aplica como suyo
	var g = fresh()
	Aff.apply_net(g, ns.pn, ns.af, "host")
	var gp = Aff.my_pin(g)
	h.ok(gp != null and String(gp.kind) == "pin" and int(gp.need) == int(Aff.my_pin(w).need), "el cliente se ve atrapado")
	h.ok(Aff.status_t(g, "me", "bleed") > 0, "y sangrando (HUD)")
	h.ok(Aff.player_tick(g, DT), "y sin control")
	Aff.apply_net(g, [], {}, "host")
	h.eq(Aff.my_pin(g), null, "libre al llegar la siguiente instantánea")
	# un clic de un cliente llega al anfitrión
	var pr0: float = float(Aff.my_pin(w).prog)
	w.pins[0].vid = "c7"
	w.pins[0].vt = "r"
	Aff.mash_remote(w, "c7")
	h.ok(float(w.pins[0].prog) > pr0, "clic remoto: sube la barra en el anfitrión")
	w.pins[0].vid = "me"
	w.pins[0].vt = "p"
	# guardar atrapado y sangrando: al cargar, libre
	var path := "user://test_creatures_save.json"
	h.ok(Save.save(w, path), "se guarda atrapado y sangrando")
	var w2 = fresh()
	h.ok(Save.load_game(w2, path), "y se carga")
	h.eq(w2.pins.size(), 0, "al cargar no sigues atrapado")
	h.eq(w2.afflictions.size(), 0, "ni sangrando")
	h.ok(not w2.P.has_meta("pin"), "ni retenido")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ======================================================================= territorial (jabalí)
func _territorial(h) -> void:
	var w = fresh()
	var o: Dictionary = mob(w, "jabali", 0, 0, {"lvl": 1, "rar": 0, "role": "territorial"})
	put_player(w, 9)
	look_at(w, o.pos)
	var warned := false
	var knocked := false
	for i in 60 * 6:
		step(w, 1)
		warned = warned or int(o.pose) == 3
		var p = Aff.my_pin(w)
		if p != null and String(p.kind) == "knock":
			knocked = true
			break
	h.ok(warned, "jabalí: avisa escarbando")
	h.ok(knocked, "y si no te vas, carga y te derriba")
	h.ok(Aff.status_t(w, "me", "bleed") > 0, "te cornea (sangrado corto)")
	# fuera de su sitio: no te persigue
	var w2 = fresh()
	var o2: Dictionary = mob(w2, "jabali", 0, 0, {"lvl": 1, "rar": 0, "role": "territorial"})
	put_player(w2, 40)
	step(w2, 120)
	h.ok(JS.hypot(o2.pos.x - spot.x, o2.pos.z - spot.y) < 4.0, "lejos de su sitio te deja en paz")


# ======================================================================= emboscados
func _ambushers(h) -> void:
	# araña colgada de un árbol: se descuelga sobre quien pasa por debajo (veneno)
	var w = fresh()
	w.trees.append({"x": spot.x, "z": spot.y, "removed": false})
	var sp: Dictionary = mob(w, "arana", 3, 0)
	put_player(w, 40)
	step(w, 120)
	h.ok(float(sp.y) > 3.0 and int(sp.pose) == Roles.POSE_HIDE, "araña colgada del árbol (y %.1f)" % sp.y)
	put_player(w, 1.5)
	var hit := false
	for i in 60 * 4:
		step(w, 1)
		if Aff.status_t(w, "me", "poison") > 0:
			hit = true
			break
	h.ok(hit, "se descuelga: veneno")
	h.eq(Aff.status_t(w, "me", "bleed"), 0.0, "sin sangrado")
	# escorpión enterrado
	var w2 = fresh()
	var sc: Dictionary = mob(w2, "escorpion", 0, 0)
	put_player(w2, 30)
	step(w2, 30)
	h.eq(int(sc.pose), Roles.POSE_HIDE, "escorpión enterrado")
	put_player(w2, 3.5)
	w2.P.atk_cd = 1.0 # abre la ventana del aguijón: acaba de atacar
	var hit2 := false
	for i in 60 * 3:
		step(w2, 1)
		if Aff.status_t(w2, "me", "poison") > 0:
			hit2 = true
			break
	h.ok(hit2, "sale de la arena y te envenena")
	# wyvern: te agarra, te eleva y te suelta
	var w3 = fresh()
	put_player(w3, 0)
	var wy: Dictionary = Mobs.mk_mob(w3, "wyvern", spot.x + 2, spot.y, "wyvern")
	Fly._grab(w3, wy, w3.plist()[0])
	var gp = Aff.my_pin(w3)
	h.ok(gp != null and String(gp.kind) == "grab", "wyvern: te agarra")
	var top := 0.0
	var hp0: float = w3.P.hp
	for i in 60 * 3:
		Aff.tick(w3, DT)
		Aff.player_tick(w3, DT)
		top = maxf(top, w3.P.pos.y - Terrain.ground(w3.P.pos.x, w3.P.pos.z))
	h.ok(top > 3.0, "te eleva (%.1f m)" % top)
	h.eq(Aff.my_pin(w3), null, "y te suelta")
	h.ok(w3.P.hp < hp0, "la caída duele")
	# puñalada por la espalda (goblin explorador)
	var w4 = fresh()
	put_player(w4, 0)
	var g: Dictionary = mob(w4, "gob_exp", 0, -1.0)
	var q: Dictionary = w4.plist()[0]
	w4.P.yaw = 0.0 # mira a +z; el goblin está detrás
	var h0: float = w4.P.hp
	Aff.pounce_hit(w4, g, q)
	var back: float = h0 - w4.P.hp
	var w5 = fresh()
	put_player(w5, 0)
	var g2: Dictionary = mob(w5, "gob_exp", 0, -1.0)
	w5.P.yaw = PI # de frente
	var h1: float = w5.P.hp
	Aff.pounce_hit(w5, g2, w5.plist()[0])
	h.ok(back > (h1 - w5.P.hp) * 1.5, "por la espalda, el doble (%.1f frente a %.1f)" % [back, h1 - w5.P.hp])


# ======================================================================= lobo solitario
func _solitary(h) -> void:
	var w = fresh()
	var o: Dictionary = mob(w, "lobo", 0, 0, {"lvl": 1, "rar": 0, "role": "solitary"})
	put_player(w, 9)
	step(w, 90)
	h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) > 9.5, "solitario: guarda las distancias")
	h.eq(w.packs.size(), 0, "no forma manada")
	o.hp = o.max * 0.3
	var d0 := JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
	step(w, 120)
	h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) > d0 + 8.0, "herido, huye")


# ======================================================================= estampida
func _stampede(h) -> void:
	var w = fresh()
	var h1: Array = WL.spawn_herd(w, spot.x, spot.y, 3, {"lvl": 1, "rar": 0})
	var h2: Array = WL.spawn_herd(w, spot.x + 12, spot.y + 6, 3, {"lvl": 1, "rar": 0})
	put_player(w, -12)
	step(w, 10)
	var all := true
	for d in h2:
		all = all and float(d.get("flee_t", 0.0)) > 0
	h.ok(float(h1[0].flee_t) > 0 and all, "estampida: la alarma salta de un rebaño al de al lado")


# ======================================================================= aspecto
func _visuals(h) -> void:
	# el oso de pivotes (el nuevo, bear_rig.gd, trae su pelaje pintado; el lobo nuevo solo tiñe su textura: test_wolf_rig.gd)
	load("res://scripts/game/bear_rig.gd").off = true
	var cv = CV.new()
	cv.setup("oso")
	var o := {"id": "e5", "kind": "oso", "wob": 0.0, "pose": 0, "pose_t": 0.0, "pos": Vector3.ZERO, "y": 0.0}
	cv.anim(o, 0.0, 0.0, DT)
	var n := 0
	for mi in cv.find_children("*", "MeshInstance3D", true, false):
		# one shared material per coat (no per-instance uniforms: they overflowed the global buffer)
		var ov = (mi as MeshInstance3D).material_overlay
		if ov is ShaderMaterial and (ov as ShaderMaterial).shader == Looks.skin_material().shader:
			n += 1
	h.ok(n > 0, "el pelaje va como capa compartida (%d mallas)" % n)
	var cv2 = CV.new()
	cv2.setup("oso")
	cv2.anim(o, 0.0, 0.0, DT)
	h.ok((cv2.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_overlay != null)[0] as MeshInstance3D).material_overlay == \
		(cv.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_overlay != null)[0] as MeshInstance3D).material_overlay, "mismo pelaje → mismo material")
	cv2.free()
	h.eq(String(cv.get_meta("skin")), String(Prof.skin("oso", "e5")[0]), "pelaje del individuo")
	o.pose = Roles.POSE_HIDE
	for i in 30:
		cv.scale = Vector3.ONE
		cv.anim(o, 0.0, i * DT, DT)
	h.ok(cv.scale.y < 0.8, "agazapado (%.2f)" % cv.scale.y)
	cv.free()
	load("res://scripts/game/bear_rig.gd").off = false
