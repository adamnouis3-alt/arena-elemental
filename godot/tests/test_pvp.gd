## Friendly damage ("daño entre amigos", scripts/sim/pvp.gd + coop/protocol 'pvp' and welcome `ff`).
## Part 1: protocol encode/decode/validation, welcome flag and old-host compatibility (no `ff` → off).
## Part 2: melee geometry (targets_in_arc) without network.
## Part 3: real ENet on 127.0.0.1 in one process (like test_net.gd, other ports): OFF → nothing; ON →
##   client→host, host→client, client→client via the host, i-frames/god/dead/range/behind, spells.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const World := preload("res://scripts/sim/world.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Net := preload("res://scripts/net/net.gd")
const Pvp := preload("res://scripts/sim/pvp.gd")

const PORT0 := Net.DEFAULT_PORT + 237 # test_net.gd uses +37..; keep clear of it

var _coops: Array = []


func run(h) -> void:
	protocol_tests(h)
	geometry_tests(h)
	enet_tests(h)
	for c in _coops:
		c.shutdown()
	_coops.clear()
	h.finished = true


func _coop(w, nm: String):
	var c = Coop.new(w)
	c.name = nm
	_coops.append(c)
	return c


func _pump(cs: Array, cond: Callable, max_ms: int = 4000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_ms:
		for c in cs:
			c.poll()
		if cond.call():
			return true
		OS.delay_msec(2)
	return false


## Pumps for `ms` (negative checks: give a message time to arrive).
func _settle(cs: Array, ms: int = 250) -> void:
	_pump(cs, func(): return false, ms)


static func _gp(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.ground(x, z), z)


static func _swing(from: Vector3, to: Vector3, wid: String = "katana", big: bool = false) -> Dictionary:
	return {"p": from, "f": atan2(to.x - from.x, to.z - from.z), "w": wid, "big": big, "mu": 1.0, "sd": 1, "q": null}


# ---------------------------------------------------------------- protocol
func protocol_tests(h) -> void:
	h.ok(Protocol.TYPES.has("pvp"), "'pvp' is a known message type")
	h.ok(not Protocol.is_unreliable({"t": "pvp"}), "pvp is reliable")
	var m := Protocol.pvp(12.34, 3.456, -4, "host")
	h.eq(m, {"t": "pvp", "d": 12.3, "kx": 3.46, "kz": -4.0, "to": "host"}, "pvp client→host shape (d toFixed(1), k toFixed(2))")
	h.eq(Protocol.unpack(Protocol.pack(m)), m, "pvp pack/unpack round trip")
	var f := Protocol.pvp(20, 0, 5, "", "p7", "fuego")
	h.eq(f, {"t": "pvp", "d": 20.0, "kx": 0.0, "kz": 5.0, "id": "p7", "e": "fuego"}, "pvp host→client shape (attacker id, element)")
	var d := Protocol.decode_pvp(f)
	h.eq(d, {"d": 20.0, "kx": 0.0, "kz": 5.0, "to": "", "id": "p7", "e": "fuego"}, "decode_pvp")
	h.eq(Protocol.decode_pvp({"t": "pvp", "d": 0, "to": "host"}), {}, "pvp d 0 ignored")
	h.eq(Protocol.decode_pvp({"t": "pvp", "d": -5, "to": "host"}), {}, "pvp negative d ignored")
	h.eq(Protocol.decode_pvp({"t": "pvp", "d": "9", "to": "host"}), {}, "pvp non-number d ignored")
	var cl := Protocol.decode_pvp({"t": "pvp", "d": 1e9, "kx": 999, "kz": -999, "to": 5, "id": [1], "e": "nope"})
	h.eq(cl.d, Protocol.PVP_MAX_D, "pvp d clamped")
	h.eq(cl.kx, Protocol.PVP_MAX_K, "pvp kx clamped")
	h.eq(cl.kz, -Protocol.PVP_MAX_K, "pvp kz clamped")
	h.ok(cl.to == "" and cl.id == "" and cl.e == "", "pvp garbage to/id/e → empty")

	# welcome carries the flag; a missing flag (host without the feature) is off
	var w = World.new()
	var on := Protocol.welcome("1.2.3.4:24680", "H", Vector3.ZERO, [], Protocol.world_state(w), [], true)
	var off := Protocol.welcome("1.2.3.4:24680", "H", Vector3.ZERO, [], Protocol.world_state(w), [])
	h.eq(on.ff, 1, "welcome ff 1 when on")
	h.eq(off.ff, 0, "welcome ff 0 by default")
	h.eq(Protocol.unpack(Protocol.pack(on)), on, "welcome with ff round trip")
	h.ok(Protocol.welcome_ff(on) and not Protocol.welcome_ff(off), "welcome_ff reads 1/0")
	var old := off.duplicate(true)
	old.erase("ff")
	h.ok(not Protocol.welcome_ff(old), "old host welcome (no ff) → off")
	h.ok(not Protocol.welcome_ff({"t": "welcome", "ff": "1"}) and not Protocol.welcome_ff({"t": "welcome", "ff": null}), "garbage ff → off")
	h.ok(Protocol.welcome_ff({"t": "welcome", "ff": true}), "ff true → on")

	# apply_welcome (no connection needed): flag taken from the message, old message turns it off
	var wc = World.new()
	var c = _coop(wc, "Ana")
	c.friendly_fire = true
	c.apply_welcome(old)
	h.ok(not c.friendly_fire, "apply_welcome of an old host's welcome → friendly_fire off")
	h.ok(not wc.msgs.has("En esta sala está activado el daño entre amigos"), "no friendly-damage notice when off")
	c.apply_welcome(on)
	h.ok(c.friendly_fire, "apply_welcome with ff 1 → friendly_fire on")
	h.ok(wc.msgs.has("En esta sala está activado el daño entre amigos"), "client notice when on")
	h.eq(wc.last_msg(), "Te has unido a la sala 1.2.3.4:24680", "join message stays last")
	h.ok(not Pvp.enabled(wc), "not enabled while not in a room (solo role)")
	c.shutdown()
	_coops.erase(c)


# ---------------------------------------------------------------- geometry
func geometry_tests(h) -> void:
	var w = World.new()
	var mp: Dictionary = Combat.melee_params("katana", 1.0, false)
	h.near(mp.reach, 2.8, 1e-9, "katana reach 2.8")
	var o := Vector3(0, 0, 0)
	var m := {"p": o, "f": 0.0, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "q": null}
	var t := func(pos: Vector3) -> Array: return [{"id": "x", "pos": pos}]
	var r: Array = Pvp.targets_in_arc(w, m, t.call(Vector3(0, 0, 2.5)))
	h.eq(r.size(), 1, "player in front within reach is hit")
	h.ok(r.size() == 1 and r[0].d == 20.0 and r[0].id == "x", "damage round(W.dmg*mu) = 20")
	h.ok(r.size() == 1 and absf(r[0].kz - 5.0) < 1e-6 and absf(r[0].kx) < 1e-6, "knockback along the hit, push 5")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(0, 0, 2.8 + 0.35 + 0.05))).size(), 0, "just beyond reach + 0.7r → not hit")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(0, 0, -1.5))).size(), 0, "behind → not hit")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(sin(1.2) * 2, 0, cos(1.2) * 2))).size(), 0, "outside the 1.0 rad arc → not hit")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(sin(0.9) * 2, 0, cos(0.9) * 2))).size(), 1, "inside the arc → hit")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(0, 4.0, 2))).size(), 0, "4 m above → not hit (height rule)")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(0, 0.3, 0.4))).size(), 1, "point blank (<0.6 m) ignores the arc")
	var big := m.duplicate()
	big.w = "espada"
	big.big = true
	var rb: Array = Pvp.targets_in_arc(w, big, t.call(Vector3(0, 0, -2)))
	h.eq(rb.size(), 1, "espada potente (arc PI) hits behind")
	h.ok(rb.size() == 1 and rb[0].d == JS.js_round(27 * 1.7), "espada potente damage round(27*1.7)")
	var dash := m.duplicate()
	dash.q = Vector3(0, 0, -6) # dash from z=-6 to z=0: a player at z=-3 is in the path even though behind
	h.eq(Pvp.targets_in_arc(w, dash, t.call(Vector3(0.5, 0, -3))).size(), 1, "katana dash path hits a player behind")
	h.eq(Pvp.targets_in_arc(w, m, t.call(Vector3(0.5, 0, -3))).size(), 0, "same spot without the dash → not hit")
	# live remotes: dead ones are skipped, no coop → nobody
	h.eq(Pvp.targets_in_arc(w, m).size(), 0, "solo: no targets")
	var c = _coop(w, "Solo")
	c.add_remote("p9", "Zoe")
	c.remotes.p9.pos = Vector3(0, 0, 2)
	h.eq(Pvp.targets_in_arc(w, m).size(), 1, "remote in front is a target")
	c.remotes.p9.flags = Protocol.F_DEAD
	h.eq(Pvp.targets_in_arc(w, m).size(), 0, "dead remote is not a target")
	h.eq(Pvp.try_hit_players(w, m), 0, "try_hit_players does nothing outside a room")
	c.shutdown()
	_coops.erase(c)


# ---------------------------------------------------------------- ENet
func _host(h, w, nm: String, ff: bool):
	var c = _coop(w, nm)
	c.friendly_fire = ff
	for i in 30:
		if c.host_room(PORT0 + i, "127.0.0.1", "127.0.0.1") == OK:
			return c
	h.ok(false, "ENet host listening on 127.0.0.1 (ports %d..)" % PORT0)
	return null


func enet_tests(h) -> void:
	var H := _gp(0, 10)
	var C1 := _gp(0, 8.5)
	var C2 := _gp(0, 6)

	# ---------- OFF (default): a client's swing at the host does nothing
	var wh = World.new()
	var ch = _host(h, wh, "Anfitrión", false)
	if ch == null:
		return
	var wc = World.new()
	var cc = _coop(wc, "Ana")
	cc.join_room(ch.net.code)
	h.ok(_pump([ch, cc], func(): return cc.welcomed), "OFF: client joined")
	var cid: String = cc.my_id()
	h.ok(not cc.friendly_fire, "OFF: client flag off from welcome")
	h.ok(not ch.room_hud().contains("daño entre amigos") and not cc.room_hud().contains("daño entre amigos"), "OFF: room HUD unchanged")
	wh.P.pos = H
	wc.P.pos = C1
	cc.remotes.host.pos = H
	cc.remotes.host.tp = H
	ch.remotes[cid].pos = C1
	ch.remotes[cid].tp = C1
	wh.P.hp = 100.0
	var sw := _swing(C1, H)
	h.eq(Pvp.targets_in_arc(wc, sw).size(), 1, "OFF: the host is inside the swing")
	h.eq(Pvp.try_hit_players(wc, sw), 0, "OFF: no friendly hit sent")
	cc.send_melee_hit(sw)
	cc.send(Protocol.pvp(30, 0, 0, "host")) # a request sent anyway is ignored by a host with the setting off
	_settle([ch, cc])
	h.eq(wh.P.hp, 100.0, "OFF: host hp unchanged")
	h.ok(not wh.msgs.has("¡Ana te ha golpeado!"), "OFF: no hit message")
	ch.leave_room()
	_pump([cc], func(): return cc.role() == "solo")

	# ---------- ON
	wh = World.new()
	ch = _host(h, wh, "Anfitrión", true)
	if ch == null:
		return
	var code: String = ch.net.code
	h.ok(wh.msgs.has("Daño entre amigos activado"), "ON: host notice")
	h.eq(wh.last_msg(), "Sala creada: %s · compártelo" % code, "ON: room message stays last")
	h.eq(ch.room_hud(), "Sala %s · 1/4 jugadores · daño entre amigos" % code, "ON: host room HUD shows the setting")
	wc = World.new()
	cc = _coop(wc, "Ana")
	var w2 = World.new()
	var c2 = _coop(w2, "Beto")
	cc.join_room(code)
	h.ok(_pump([ch, cc], func(): return cc.welcomed), "ON: client 1 joined")
	c2.join_room(code)
	h.ok(_pump([ch, cc, c2], func(): return c2.welcomed and cc.remotes.size() == 2), "ON: client 2 joined")
	cid = cc.my_id()
	var c2id: String = c2.my_id()
	h.ok(cc.friendly_fire and c2.friendly_fire, "ON: welcome carried ff to both clients")
	h.eq(cc.room_hud(), "Sala %s · 3 jugadores · daño entre amigos" % code, "ON: client room HUD shows the setting")
	h.ok(Pvp.enabled(wh) and Pvp.enabled(wc) and Pvp.enabled(w2), "ON: enabled on every peer")

	var place := func() -> void:
		wh.P.pos = H
		wc.P.pos = C1
		w2.P.pos = C2
		for pair in [[cc, "host", H], [cc, c2id, C2], [c2, "host", H], [c2, cid, C1], [ch, cid, C1], [ch, c2id, C2]]:
			var r: Dictionary = pair[0].remotes[pair[1]]
			r.pos = pair[2]
			r.tp = pair[2]
			r.flags = 1
		for ww in [wh, wc, w2]:
			ww.P.hp = 100.0
			ww.P.dead = 0
			ww.P.dash_t = 0.0
			ww.P.vel = Vector3.ZERO
	place.call()
	var all := [ch, cc, c2]

	# client 1 → host
	sw = _swing(C1, H)
	h.eq(Pvp.targets_in_arc(wc, sw).size(), 1, "client 1's swing at the host reaches only the host (client 2 is behind)")
	wc.events.clear()
	cc.send_melee_hit(sw)
	h.ok(_pump(all, func(): return wh.P.hp < 100.0), "ON: client 1's hit damages the host")
	var exp: float = 20.0 * (1 - wh.P.armor_k())
	h.near(wh.P.hp, 100.0 - exp, 1e-6, "ON: host lost round(katana 20) through damage_player")
	h.ok(wh.P.hurt_t > 0 and wh.P.vel.z > 0, "ON: damage_player ran (hurt_t, knockback away from the attacker)")
	h.ok(wh.msgs.has("¡Ana te ha golpeado!"), "ON: host message '¡Ana te ha golpeado!'")
	h.ok(wh.events.any(func(e): return e.get("k") == "floater" and e.get("n") == 20.0), "ON: host floater with the damage")
	h.ok(wc.events.any(func(e): return e.get("k") == "floater" and e.get("n") == 20.0), "ON: attacker floater on the host")
	_settle(all, 150)
	h.eq(wc.P.hp, 100.0, "ON: attacker not damaged by its own swing")
	h.eq(w2.P.hp, 100.0, "ON: client 2 (behind client 1) untouched")

	# armour applies on the target (damage_player)
	place.call()
	wh.P.eq.armadura = "armhierro"
	cc.send_melee_hit(sw)
	h.ok(_pump(all, func(): return wh.P.hp < 100.0), "ON: armoured host hit")
	h.near(wh.P.hp, 100.0 - 20.0 * 0.7, 1e-6, "ON: iron armour reduces it (×0.7)")
	h.eq(wh.msgs.count("¡Ana te ha golpeado!"), 1, "ON: hit message not repeated within 1.5 s")
	wh.P.eq.armadura = null

	# host → client 1
	place.call()
	cc.remotes.host.flags = 1
	var hs := _swing(H, C1)
	h.eq(Pvp.targets_in_arc(wh, hs).size(), 1, "host's swing reaches client 1 only (client 2 is 4 m away)")
	ch.send_melee_hit(hs)
	h.ok(_pump(all, func(): return wc.P.hp < 100.0), "ON: host's hit damages client 1")
	h.near(wc.P.hp, 80.0, 1e-6, "ON: client 1 lost 20")
	h.ok(wc.msgs.has("¡Anfitrión te ha golpeado!"), "ON: client 1 message '¡Anfitrión te ha golpeado!'")
	_settle(all, 150)
	h.eq(wh.P.hp, 100.0, "ON: host not hurt by its own swing")
	h.eq(w2.P.hp, 100.0, "ON: client 2 out of the host's reach")

	# client 1 → client 2 through the host
	place.call()
	var s12 := _swing(C1, C2)
	h.eq(Pvp.targets_in_arc(wc, s12).size(), 1, "client 1's swing at client 2 reaches only client 2 (host behind)")
	cc.send_melee_hit(s12)
	h.ok(_pump(all, func(): return w2.P.hp < 100.0), "ON: client 1 damages client 2 via the host")
	h.near(w2.P.hp, 80.0, 1e-6, "ON: client 2 lost 20")
	h.ok(w2.msgs.has("¡Ana te ha golpeado!"), "ON: client 2 message '¡Ana te ha golpeado!'")
	_settle(all, 150)
	h.eq(wh.P.hp, 100.0, "ON: host (behind client 1) untouched")

	# damage_player rules on the target: dodge i-frames, god mode, already dead
	place.call()
	wh.P.dash_t = 0.2
	cc.send_melee_hit(sw)
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: dodging host (dash i-frames) not hurt")
	wh.P.dash_t = 0.0
	wh.P.adm.god = true
	cc.send_melee_hit(sw)
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: god-mode host not hurt")
	wh.P.adm.god = false
	wh.P.dead = 4.0
	wh.P.hp = 0.0
	var nmsg: int = wh.msgs.size()
	cc.send_melee_hit(sw)
	_settle(all)
	h.ok(wh.P.hp == 0.0 and wh.msgs.size() == nmsg, "ON: a dead host takes nothing (request arrives, damage_player ignores it)")

	# attacker side: dead target / out of range / behind → nothing sent
	place.call()
	cc.remotes.host.flags = Protocol.F_DEAD
	h.eq(Pvp.try_hit_players(wc, sw), 0, "ON: a remote shown dead is not hit")
	cc.remotes.host.flags = 1
	cc.remotes.host.pos = H + Vector3(0, 0, 3)
	h.eq(Pvp.try_hit_players(wc, sw), 0, "ON: out of reach → not hit")
	cc.remotes.host.pos = H
	var away := sw.duplicate()
	away.f = sw.f + PI
	h.ok(not Pvp.targets_in_arc(wc, away).any(func(t): return t.id == "host"), "ON: facing away → host not hit (only client 2, now in front)")
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: host untouched by the misses")

	# host-side validation: dead attacker, self target, unknown target, far attacker
	place.call()
	ch.remotes[cid].flags = Protocol.F_DEAD
	cc.send(Protocol.pvp(30, 0, 0, "host"))
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: host drops a request from a dead attacker")
	ch.remotes[cid].flags = 1
	cc.send(Protocol.pvp(30, 0, 0, cid))
	cc.send(Protocol.pvp(30, 0, 0, "p99999"))
	_settle(all)
	h.eq(wc.P.hp, 100.0, "ON: no damage to yourself through the host")
	ch.remotes[cid].pos = H + Vector3(200, 0, 0)
	cc.send(Protocol.pvp(30, 0, 0, "host"))
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: host drops a request from an attacker 200 m away")
	ch.remotes[cid].pos = C1

	# spells: client 1's ball of light towards the host hits it once (20*1.2=24); a remote copy never does
	place.call()
	var L: Array = Spells.active(wc)
	L.clear()
	Spells.spawn_spell(wc, "luz", C1 + Vector3(0, 1.2, 0), Vector3(0, 0, 1), H, 0, C1, 1.0)
	for i in 20:
		Spells.update(wc, 0.03)
		Pvp.scan_spells(wc)
	h.ok(_pump(all, func(): return wh.P.hp < 100.0), "ON: client 1's bola de luz damages the host")
	_settle(all, 150)
	h.near(wh.P.hp, 100.0 - 24.0, 1e-6, "ON: bola de luz 24 once")
	h.eq(w2.P.hp, 100.0, "ON: client 2 behind the caster untouched by the ball")
	place.call()
	L.clear()
	Spells.spawn_spell(wc, "luz", C1 + Vector3(0, 1.2, 0), Vector3(0, 0, 1), H, 0, C1, 1.0)
	for f in L:
		f._remote = true
	for i in 20:
		Spells.update(wc, 0.03)
		Pvp.scan_spells(wc)
	_settle(all)
	h.eq(wh.P.hp, 100.0, "ON: a spell marked remote is not the caster's: no hit")
	# a 'cast' received from a client is marked remote on the host
	L.clear()
	var LH: Array = Spells.active(wh)
	var n0 := LH.size()
	cc.send_cast("hielo", false, C1 + Vector3(0, 1.2, 0), Vector3(0, 0, 1), H, C1, 1.0)
	h.ok(_pump(all, func(): return LH.size() > n0), "host spawned the client's cast")
	h.ok(LH.slice(n0).all(func(f): return f.get("_remote", false)), "client's spell copies on the host are marked _remote")
	# rayo strike on the host's position
	place.call()
	L.clear()
	Spells.spawn_spell(wc, "rayo", C1, Vector3(0, 0, 1), H, 1, C1, 1.0) # descarga del cielo
	for i in 15:
		Spells.update(wc, 0.03)
		Pvp.scan_spells(wc)
	h.ok(_pump(all, func(): return wh.P.hp < 100.0), "ON: client 1's rayo strike damages the host")
	h.ok(wh.P.hp <= 100.0 - JS.js_round(45 * 0.65) and wh.P.hp >= 100.0 - 45.0, "ON: rayo damage within hurtArea falloff")

	# leaving resets the client's flag
	cc.leave_room()
	h.ok(not cc.friendly_fire, "client flag reset on leaving")
	ch.leave_room()
	_pump([c2], func(): return c2.role() == "solo")
	h.ok(not c2.friendly_fire, "client flag reset when the host closes")
