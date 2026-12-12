## Co-op (mundo.html 2143-2237 onMsg/applyEnts/applyWelcome/entsMsg/stMsg + auth() call sites).
## Part 1: protocol.gd encoders/decoders (shapes, rounding, validation/clamping of onMsg).
## Part 2: real ENet on 127.0.0.1 inside one process: a host World+Coop and client Worlds+Coops, each with its
##   own ENetMultiplayerPeer + SceneMultiplayer, polled in a loop (no external network). Handshake, welcome
##   world state, ents snapshot mirrored on the client, client melee-hit request applied by the host with the
##   reference's rule (fxLoc=false → no admin multiplier), kill → die/loot to client, tame/tamed, ride,
##   pets respawn, build/unbuild, harv, bfx, dmg, orb, pick, join/leave relays, room full, disconnects.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Building := preload("res://scripts/sim/building.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Net := preload("res://scripts/net/net.gd")

var _coops: Array = []


func run(h) -> void:
	ip_tests(h)
	protocol_tests(h)
	enet_tests(h)
	for c in _coops:
		c.shutdown()
	_coops.clear()
	h.finished = true


## Room-code address: the user's room showed Docker's 172.17.0.1 instead of the Wi-Fi 192.168.1.34.
func ip_tests(h) -> void:
	var docker_first := [
		{"name": "lo", "addresses": ["127.0.0.1", "::1"]},
		{"name": "docker0", "addresses": ["172.17.0.1"]},
		{"name": "wlp5s0", "addresses": ["fe80::1", "192.168.1.34"]},
	]
	h.eq(Net.pick_ip(docker_first), "192.168.1.34", "room IP skips docker0, picks the Wi-Fi LAN address")
	h.eq(Net.pick_ip([{"name": "br-12ab", "addresses": ["172.18.0.1"]}, {"name": "veth9", "addresses": ["10.0.0.5"]},
		{"name": "enp3s0", "addresses": ["10.1.2.3"]}]), "10.1.2.3", "bridge/veth skipped, ethernet 10.x used")
	h.eq(Net.pick_ip([{"name": "tailscale0", "addresses": ["100.101.102.103"]}, {"name": "eth0", "addresses": ["192.168.0.9"]}]),
		"192.168.0.9", "LAN preferred over Tailscale")
	h.eq(Net.pick_ip([{"name": "tailscale0", "addresses": ["100.101.102.103"]}, {"name": "eth0", "addresses": ["81.2.3.4"]}]),
		"100.101.102.103", "Tailscale preferred over other addresses")
	h.eq(Net.pick_ip([{"name": "lo", "addresses": ["127.0.0.1"]}]), "127.0.0.1", "only loopback → 127.0.0.1")


# ---------------------------------------------------------------- protocol
func protocol_tests(h) -> void:
	# +v.toFixed(n)
	h.eq(Protocol.fx(1.005), 1.0, "toFixed(2) 1.005 → 1.00 (binary value below the tie)")
	h.eq(Protocol.fx(2.345), 2.35, "toFixed(2) 2.345 → 2.35")
	h.eq(Protocol.fx(0.125), 0.13, "toFixed(2) exact tie 0.125 → 0.13")
	h.eq(Protocol.fx(-0.125), -0.13, "toFixed(2) -0.125 → -0.13")
	h.eq(Protocol.fx(1.45, 1), 1.4, "toFixed(1) 1.45 → 1.4")
	h.eq(Protocol.fx(0.123456, 4), 0.1235, "toFixed(4) dayT")
	h.eq(Protocol.r3(Vector3(1.234, -5.678, 9.999)), [1.23, -5.68, 10.0], "r3")
	h.eq(Protocol.TYPES.size(), 31, "26 message types in onMsg + 'pvp' (friendly damage) + 'deny' (version check) + 'prj' (projectiles.gd) + 'bye', 'pickno' (online play)")
	h.ok(Protocol.is_unreliable({"t": "st"}) and Protocol.is_unreliable({"t": "ents"}) and not Protocol.is_unreliable({"t": "mh"}), "st/ents unreliable, rest reliable")

	# framing: every encoder survives var_to_bytes/bytes_to_var unchanged
	var w = World.new()
	var o: Dictionary = Mobs.mk_mob(w, "lobo", 12.345, -7.891)
	var msgs := [Protocol.hello("Ana"), Protocol.join("p5", "Ana"), Protocol.leave("p5"), Protocol.full(),
		Protocol.st(w.P, "Ana", true), Protocol.ents(w), Protocol.cast("fuego", true, Vector3(1, 2, 3), Vector3(0, 0, 1), Vector3(4, 5, 6), Vector3(7, 8, 9), 1.23456),
		Protocol.mel("katana", true, -1), Protocol.mh({"p": Vector3(1, 2, 3), "f": 0.12345, "w": "katana", "big": true, "mu": 1.2, "sd": 1, "q": null}),
		Protocol.dmg(10, 0.5, -0.25), Protocol.orb(Vector3.ONE, Vector3(0, 0, 16), "#ff7a2a", 12), Protocol.arw(Vector3.ONE, Vector3(1, 2, 3), 9),
		Protocol.bfx({"k": "roar", "n": "Lobo Alfa", "x": 1.0, "z": 2.0}), Protocol.xp(25, "lobo", Vector3(1.26, 0, 2.34)),
		Protocol.tame("e1"), Protocol.tamed("e1", "lobo"), Protocol.pets([{"id": "e1", "kind": "lobo"}]), Protocol.petdie("e1", "lobo"),
		Protocol.ride("e1", true), Protocol.ride("e1", false, 3.456, 7.891), Protocol.die(Vector3(1, 2, 3), "#ffffff"),
		Protocol.loot("l1", "carne", 2, Vector3(1, 2, 3)), Protocol.pick("l1"), Protocol.build({"id": "b", "type": "suelo", "x": 1.0, "y": 2.0, "z": 3.0, "r": 0}),
		Protocol.unbuild("b"), Protocol.harv("tree", 3), Protocol.pvp(12, 3, -4, "host"), Protocol.deny("otra versión"), Protocol.prj({"a": "p", "i": "host:1"}), Protocol.bye(), Protocol.pickno("l1"),
		Protocol.welcome("127.0.0.1:24680", "Host", Vector3(1, 2, 3), [], Protocol.world_state(w), Protocol.loot_list(w))]
	var types := {}
	for m in msgs:
		var back := Protocol.unpack(Protocol.pack(m))
		h.ok(back == m, "pack/unpack round trip of '%s'" % m.t)
		types[m.t] = true
	h.eq(types.size(), Protocol.TYPES.size(), "an encoder for every message type")
	for t in Protocol.TYPES:
		h.ok(types.has(t), "encoder for '%s'" % t)
	h.eq(Protocol.unpack(PackedByteArray([1, 2, 3])), {}, "short garbage → ignored")
	h.eq(Protocol.unpack(var_to_bytes([1, 2])), {}, "non-Dictionary → ignored")
	h.eq(Protocol.unpack(Protocol.pack({"x": 1})), {}, "no t → ignored (if(!m||!m.t)return)")

	# exact payload shapes
	var r := Protocol.ride("e1", false, 3.456, 7.891)
	h.eq(r.p, [3.46, 0, 7.89], "ride off: p:[+x.toFixed(2),0,+z.toFixed(2)]")
	h.eq(Protocol.xp(25, "lobo", Vector3(1.26, 0, 2.34)).p, [1.3, 2.3], "xp p:[x.toFixed(1),z.toFixed(1)]")
	h.eq(Protocol.dmg(10, 0.5, -0.25), {"t": "dmg", "d": 10.0, "kx": 3.0, "kz": -1.5}, "dmg kx*6/kz*6")
	h.eq(Protocol.mel("katana", true, -1), {"t": "mel", "w": "katana", "big": 1, "sd": -1}, "mel big 1/0")
	var c := Protocol.cast("fuego", true, Vector3(1, 2, 3), Vector3(0, 0, 1), Vector3(4, 5, 6), Vector3(7, 8, 9), 1.23456)
	h.eq(c.mu, 1.235, "cast mu toFixed(3)")

	# st (stMsg): flags bitmask and fields
	var P = w.P
	P.on_ground = true
	P.fly = true
	P.cast_t = 0.2
	P.hp = 87.6
	P.hand = "baculo"
	P.mount = {"id": "e9", "kind": "lobo"}
	var s := Protocol.st(P, "Ana", false)
	h.eq(s.a, 1 | 4 | 16 | 64, "st flags ground|fly|cast|mount")
	h.eq(s.hp, 88, "st hp Math.round")
	h.eq(s.mk, 1, "st mk = KINDS.indexOf('lobo')")
	h.eq(s.hd, 1, "st hd baculo")
	h.eq(s.wa, "katana", "st wa")
	h.ok(not s.has("id"), "client st has no id")
	h.eq(Protocol.st(P, "Host", true).id, "host", "host st id 'host'")

	# ents rows
	o.hp = 33.6
	o.rot_y = 1.23456
	var row := Protocol.ent_row(o)
	h.eq(row.size(), 19, "ents row includes animation, captivity and return-home state")
	h.eq(row[0], o.id, "row id")
	h.eq(row[1], 1, "row kind index (KINDS order: lobo=1)")
	h.eq(row[2], 12.35, "row x toFixed(2)")
	h.eq(row[4], -7.89, "row z toFixed(2)")
	h.eq(row[5], 1.23, "row rotY toFixed(2)")
	h.eq(row[6], 34, "row hp Math.round")
	h.eq(row[8], 0, "row dead 0")
	h.eq(row[9], 0, "row owner||0")
	h.eq(row[12], int(o.lvl), "row lvl")
	var dr := Protocol.decode_ent_row(row)
	h.eq(dr.id, o.id, "decode row id")
	h.eq(dr.own, "", "decode row no owner")
	o.bond = "returning"
	o.bond_race = "orco"
	o.return_home = {"x": 25.0, "z": -30.0, "camp": 2}
	var captive_row := Protocol.decode_ent_row(Protocol.ent_row(o))
	h.eq(captive_row.bond, "returning", "decode replicated captive state")
	h.eq(captive_row.bond_race, "orco", "decode captive race")
	h.eq(captive_row.return_home.camp, 2, "decode validated return home")
	h.eq(Protocol.decode_ent_row([1, 2]), {}, "malformed row ignored")
	h.eq(Protocol.ents(w).d, 0.3, "ents d = +dayT.toFixed(4)")

	# mh validation (case 'mh')
	h.eq(Protocol.decode_mh({"t": "mh", "w": "nope", "p": [0, 0, 0]}), {}, "mh with unknown weapon ignored")
	h.eq(Protocol.decode_mh({"t": "mh", "w": "katana", "p": 5}), {}, "mh without p array ignored")
	var mm := Protocol.decode_mh({"t": "mh", "w": "katana", "p": [1, 2, 3], "f": 0.5, "mu": 99, "big": 1, "fe": "fuego", "fr": 9, "fl": 0, "q": [4, 5, 6]})
	h.eq(mm.mu, 13.0, "mh mu clamped to 13")
	h.eq(mm.fr, 5, "mh fr clamped to 5")
	h.eq(mm.fl, 1, "mh fl clamped to 1")
	h.eq(mm.q, Vector3(4, 5, 6), "mh q as Vector3")
	h.eq(mm.big, true, "mh big")
	var mm2 := Protocol.decode_mh({"t": "mh", "w": "katana", "p": [1, 2, 3], "mu": 0, "fe": "nope"})
	h.eq(mm2.mu, 1.0, "mh mu +m.mu||1")
	h.ok(not mm2.has("fe"), "mh unknown fusion element dropped")
	h.eq(mm2.q, null, "mh without q")

	# address parsing (room code = host IP:port)
	h.eq(Net.parse_address("192.168.1.5:3000"), ["192.168.1.5", 3000], "address ip:port")
	h.eq(Net.parse_address("192.168.1.5"), ["192.168.1.5", 24680], "address default port 24680")
	h.eq(Net.parse_address("ab"), [], "code shorter than 4 → rejected")


# ---------------------------------------------------------------- ENet
func _pump(cs: Array, cond: Callable, max_ms: int = 4000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_ms:
		for c in cs:
			c.poll()
		if cond.call():
			return true
		OS.delay_msec(2)
	return false


func _coop(w, nm: String):
	var c = Coop.new(w)
	c.name = nm
	_coops.append(c)
	return c


func enet_tests(h) -> void:
	var wh = World.new()
	# host state before opening the room
	wh.day_t = 0.42
	var wolf: Dictionary = Mobs.mk_mob(wh, "lobo", 20, 20)
	var boar: Dictionary = Mobs.mk_mob(wh, "jabali", 26, 18)
	Mobs.mk_mob(wh, "ciervo", -30, 25)
	Building.add_piece(wh, {"id": "b1", "type": "suelo", "x": 10.0, "y": Terrain.ground(10, 10), "z": 10.0, "r": 0})
	Interact.deplete(wh, "tree", 3)
	Combat.drop_loot(wh, "carne", 2, Vector3(5, 0, 5))
	var ch = _coop(wh, "Anfitrión")
	var port := 0
	for i in 20:
		if ch.host_room(Net.DEFAULT_PORT + 37 + i, "127.0.0.1", "127.0.0.1") == OK:
			port = Net.DEFAULT_PORT + 37 + i
			break
	h.ok(port != 0, "ENet host listening on 127.0.0.1")
	if port == 0:
		return
	var code := "127.0.0.1:%d" % port
	h.eq(ch.role(), "host", "host role")
	h.eq(ch.net.code, code, "room code = host IP:port")
	h.eq(wh.last_msg(), "Sala creada: %s · compártelo" % code, "host message")
	# a second game on the same port (old window still open) gets a clear message
	var busy = _coop(World.new(), "Otra ventana")
	h.ok(busy.host_room(port, "127.0.0.1", "127.0.0.1") != OK, "second host on a busy port fails")
	h.ok(busy.net_msg.contains("puerto %d está ocupado" % port), "busy-port message names the port")
	busy.shutdown()
	_coops.erase(busy)

	# ---- client 1 joins
	var wc = World.new()
	Mobs.mk_mob(wc, "oso", 40, 40) # solo creature, must vanish on welcome
	wc.P.pets = [{"id": "pet9", "kind": "lobo"}] # saved pet → 'pets' request
	var cc = _coop(wc, "Ana")
	h.eq(cc.join_room(code), OK, "join starts")
	h.eq(cc.net_msg, "Conectando…", "client 'Conectando…'")
	h.ok(_pump([ch, cc], func(): return cc.welcomed), "handshake hello → welcome")
	var cid: String = cc.my_id()
	h.ok(cid.begins_with("p") and cid != "host", "client net id p<n>")
	h.eq(cc.role(), "client", "client role")
	h.eq(ch.net.conns.size(), 1, "host has 1 connection")
	h.ok(ch.remotes.has(cid) and ch.remotes[cid].name == "Ana", "host remote with the client's name")
	h.ok(wh.msgs.has("Ana está en la sala"), "host: 'Ana está en la sala'")
	h.eq(wc.last_msg(), "Te has unido a la sala " + code, "client: 'Te has unido a la sala …'")
	h.ok(cc.remotes.has("host") and cc.remotes.host.name == "Anfitrión", "client sees the host as a remote")
	h.ok(wc.msgs.has("Anfitrión está en la sala"), "client: 'Anfitrión está en la sala'")
	h.ok(Building.pieces(wc).has("b1"), "welcome world: builds")
	h.ok(Interact._dep(wc).tree.has(3), "welcome world: depleted tree 3")
	h.near(wc.day_t, 0.42, 1e-9, "welcome world: dayT")
	h.eq(wc.loot.size(), 1, "welcome loot")
	h.ok(wc.loot.size() == 1 and wc.loot[0].item == "carne" and wc.loot[0].n == 2 and wc.loot[0].id == wh.loot[0].id, "welcome loot item/n/id")
	h.eq(wc.ents.size(), 0, "client's solo creatures removed on welcome")
	h.near(wc.P.pos.x, Protocol.fx(wh.P.pos.x) + 2, 1e-6, "client spawns at host x+2")
	h.near(wc.P.pos.z, Protocol.fx(wh.P.pos.z) + 2, 1e-6, "client spawns at host z+2")
	h.eq(ch.room_hud(), "Sala %s · 2/4 jugadores" % code, "host roomHud")
	h.eq(cc.room_hud(), "Sala %s · 2 jugadores" % code, "client roomHud")
	var pl: Array = ch.plist_remotes()
	h.ok(pl.size() == 1 and pl[0].id == cid and pl[0].alive and not pl[0].local, "remote player in host plist (plist_remotes)")
	h.ok(_pump([ch, cc], func(): return wh.find_ent("pet9") != null), "client's saved pet spawned on the host ('pets')")
	var pet = wh.find_ent("pet9")
	h.ok(pet != null and pet.tame and pet.owner == cid, "pet9 tame, owner = client id")
	h.ok(ch.owner_of(pet) != null and not ch.owner_of(pet).has("local"), "host ownerOf(pet9) → the remote")
	h.ok(ch.pet_label(pet) == "Lobo de Ana", "host petLabel 'Lobo de Ana'")

	# ---- ents snapshot (host → client)
	ch.tick(0.1)
	h.ok(_pump([ch, cc], func(): return wc.find_ent(wolf.id) != null and cc.remotes.host.tp != null), "client receives ents + host st")
	h.eq(wc.ents.size(), wh.ents.size(), "client mirrors every host creature")
	var ok_all := true
	for o in wh.ents:
		var m = wc.find_ent(o.id)
		if m == null or m.kind != o.kind or m.tp.distance_to(o.pos) > 0.009 or m.pos.distance_to(o.pos) > 0.009 \
				or m.hp != JS.js_round(o.hp) or m.max != o.max or m.lvl != o.lvl or m.rar != o.rar or m.tame != o.tame:
			ok_all = false
			h.ok(false, "mirror of %s %s differs" % [o.id, o.kind])
	h.ok(ok_all, "mirrors match host (kind, pos ±0.01, hp, max, lvl, rar, tame)")
	var cpet = wc.find_ent("pet9")
	h.ok(cpet != null and cpet.tame and cpet.owner == cid, "client mirror of its pet with owner = own id")
	h.ok(cc.owner_of(cpet) != null and cc.owner_of(cpet).local, "client ownerOf(own pet) is local")
	h.near(cc.remotes.host.tp.z, Protocol.fx(wh.P.pos.z), 1e-6, "client got host st position")
	# proxies play the host's snapshots back (updateProxies; online play: snapshot buffer, see test_online.gd)
	var cw = wc.find_ent(wolf.id)
	h.ok(cw.get("nb") is Array and cw.nb.size() >= 1, "proxy keeps a snapshot buffer")
	cw.pos = cw.tp + Vector3(1, 0, 0)
	cc.update_proxies(0.05)
	h.near(cw.pos.x, cw.tp.x, 1e-5, "proxy drawn at its (only) snapshot")
	var cbuf = cw.nb
	cw.nb = null # an ent without a buffer still uses the old lerp
	cw.pos = cw.tp + Vector3(1, 0, 0)
	cc.update_proxies(0.05)
	h.near(cw.pos.x, cw.tp.x + 0.5, 1e-5, "proxy without buffer lerps min(1,dt*10)")
	cw.pos = cw.tp + Vector3(20, 0, 0)
	cc.update_proxies(0.01)
	h.near(cw.pos.x, cw.tp.x, 1e-6, "proxy snaps when > 12 m away")
	cw.nb = cbuf

	# ---- client st → host remote
	wc.P.pos = Vector3(3, Terrain.ground(3, 4), 4)
	cc.net_t = 0
	cc.tick(0.01)
	h.ok(_pump([ch, cc], func(): return ch.remotes[cid].tp != null and absf(ch.remotes[cid].tp.x - 3) < 0.01), "host receives client st")
	ch.update_remotes(0.1)
	h.near(ch.remotes[cid].pos.x, 3.0, 1e-6, "remote position follows st")
	h.eq(ch.plist_remotes()[0].pos, ch.remotes[cid].pos, "plist uses the remote's position")

	# ---- client melee hit request → host applies (meleeHit(mm,false): no admin multiplier)
	wh.P.adm.dm = 3.0
	var hp0: float = wolf.hp
	var at: Vector3 = wolf.pos - Vector3(0, 0, 1.5)
	cc.send_melee_hit({"p": at, "f": 0.0, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "q": null})
	h.ok(_pump([ch, cc], func(): return wolf.hp != hp0), "host applied the client's hit")
	var exp1: float = JS.js_round(float(Ref.wpn("katana").dmg) * 1.0)
	h.eq(exp1, 20.0, "katana normal hit = 20 (WPN.katana.dmg)")
	h.eq(wolf.hp, hp0 - exp1, "wolf hp reduced by round(W.dmg*mu) — host P.adm.dm (3) not applied")
	h.eq(wh.P.adm.dm, 3.0, "host admin multiplier restored")
	h.eq(wolf.angry, 15.0, "hit wolf is angry 15")
	# big hit with mu 1.4: round(20*1.4*1.7)=48 kills the wolf → die/loot to the client
	var nloot: int = wh.loot.size()
	var hp1: float = wolf.hp
	cc.send_melee_hit({"p": at, "f": 0.0, "w": "katana", "big": true, "mu": 1.4, "sd": 1, "q": null})
	h.ok(_pump([ch, cc], func(): return wolf.gone or wolf.hp != hp1), "host applied the big hit")
	h.eq(JS.js_round(20 * 1.4 * 1.7), 48.0, "katana big hit mu 1.4 = 48")
	h.ok(hp1 <= 48 and wolf.gone and wh.find_ent(wolf.id) == null, "wolf (hp %s ≤ 48) killed on the host" % hp1)
	h.ok(wh.loot.size() > nloot, "host dropped loot")
	wc.events.clear()
	ch.tick(0.1)
	h.ok(_pump([ch, cc], func(): return wc.find_ent(wolf.id) == null and wc.loot.size() == wh.loot.size()), "client: wolf removed by ents, loot spawned")
	var got_die := false
	for e in wc.events:
		if e.k == "die":
			got_die = true
	h.ok(got_die, "client got the 'die' effect")

	# ---- tame request (client) → tamed (host)
	var cb = wc.find_ent(boar.id)
	boar.hp = boar.max * 0.4
	wc.P.inv.bayas = 5
	cc.request_tame(cb, "bayas", 3)
	h.ok(_pump([ch, cc], func(): return cc.pending_tame == null), "tamed reply")
	h.ok(boar.tame and boar.owner == cid, "host tamed the boar for the client")
	h.eq(wc.P.inv.bayas, 2, "client pays 3 bayas on 'tamed'")
	h.ok(wc.P.pets.any(func(p): return p.id == boar.id), "boar in client's pets")
	h.ok(wc.msgs.has("¡Has domado un jabalí! Pulsa H para montarlo"), "client tame message")
	# ride on/off
	cc.send_ride(boar.id, true)
	h.ok(_pump([ch, cc], func(): return boar.ridden == true), "host: boar ridden by its owner")
	cc.send_ride(boar.id, false, 7.004, 9.006)
	h.ok(_pump([ch, cc], func(): return boar.ridden == false), "host: boar dismounted")
	h.near(boar.pos.x, 7.0, 1e-9, "dismount p x toFixed(2)")
	h.near(boar.pos.y, Terrain.ground(7.0, 9.01), 1e-5, "dismount y = ground (Vector3 is float32)")

	# ---- build / unbuild / harv
	Building.add_piece(wc, {"id": "c1", "type": "suelo", "x": 13.0, "y": Terrain.ground(13, 10), "z": 10.0, "r": 0})
	cc.tick(0.01)
	h.ok(_pump([ch, cc], func(): return Building.pieces(wh).has("c1")), "client build → host")
	Building.remove_piece(wh, "b1")
	Interact.deplete(wh, "rock", 7)
	ch.tick(0.01)
	h.ok(_pump([ch, cc], func(): return not Building.pieces(wc).has("b1") and Interact._dep(wc).rock.has(7)), "host unbuild + harv → client")
	h.ok(Building.pieces(wc).has("c1"), "client keeps its own piece (no echo removal)")

	# ---- bfx, dmg, orb
	wh.fx({"k": "roar", "n": "Lobo Alfa", "x": 0.0, "z": 0.0})
	Combat.shoot_orb(wh, Vector3(1, 5, 1), Vector3(0, 0, 16), "#ff7a2a", 12)
	# (the client may have levelled up from the host's 'xp' broadcast of the earlier kill, so hp can exceed 100)
	var chp0: float = wc.P.hp
	ch.send_dmg(cid, 10, 0.5, 0)
	ch.tick(0.01)
	h.ok(_pump([ch, cc], func(): return wc.msgs.has("¡Lobo Alfa despierta!") and wc.orbs.size() == 1 and wc.P.hp < chp0), "bfx/orb/dmg reach the client")
	h.near(wc.P.hp, chp0 - 10.0, 1e-9, "dmg 10 on the client (no armour)")
	h.near(wc.P.vel.x, 3.0, 1e-6, "dmg knockback kx*6")
	h.ok(wc.orbs.size() == 1 and wc.orbs[0].pos == Vector3(1, 5, 1) and wc.orbs[0].dmg == 12, "orb origin/damage")

	# ---- pick (client picks up → host removes)
	var lid: String = wc.loot[0].id
	wc.loot.remove_at(0)
	cc.tick(0.01)
	h.ok(_pump([ch, cc], func(): return not wh.loot.any(func(l): return l.id == lid)), "client 'pick' removes the loot on the host")

	# ---- second client: join relay + players list + leave relay
	var w2 = World.new()
	var c2 = _coop(w2, "Beto")
	c2.join_room(code)
	h.ok(_pump([ch, cc, c2], func(): return c2.welcomed and cc.remotes.size() == 2), "second client welcomed; first gets 'join'")
	h.ok(wc.msgs.has("Beto está en la sala"), "client 1: 'Beto está en la sala'")
	h.ok(c2.remotes.has(cid) and c2.remotes[cid].name == "Ana", "welcome players list has Ana")
	cc.net_t = 0
	cc.tick(0.01)
	h.ok(_pump([ch, cc, c2], func(): return c2.remotes[cid].tp != null), "client st relayed to the other client (id added)")
	c2.leave_room()
	h.ok(_pump([ch, cc], func(): return cc.remotes.size() == 1), "host relays 'leave'")
	h.ok(wc.msgs.has("Beto ha salido"), "client 1: 'Beto ha salido'")
	h.ok(w2.last_msg() == "Se ha cerrado la sala: sigues jugando solo" and c2.role() == "solo", "leaving client back to solo")

	# ---- client 1 disconnects: host cleans up remote + its pets
	h.ok(wh.ents.any(func(o): return o.get("owner") == cid), "client pets exist on host before leaving")
	cc.leave_room()
	h.ok(_pump([ch], func(): return ch.remotes.is_empty()), "host removes the remote on disconnect")
	h.ok(wh.msgs.has("Ana ha salido"), "host: 'Ana ha salido'")
	h.ok(not wh.ents.any(func(o): return o.get("owner") == cid), "client's pets removed on the host (delRemote)")
	h.eq(ch.plist_remotes().size(), 0, "plist back to the host only")
	h.eq(ch.net.conns.size(), 0, "no connections")
	h.eq(cc.role(), "solo", "client role solo")
	h.ok(wc.ents.all(func(o): return o.owner == "host"), "client keeps only its respawned own pets (owner 'host')")

	# ---- room full (host + 3) and host closing
	var cs: Array = []
	var ws: Array = [] # Coop holds its World weakly: keep them alive
	for i in 3:
		var wi = World.new()
		ws.append(wi)
		var ci = _coop(wi, "J%d" % i)
		ci.join_room(code)
		cs.append(ci)
	h.ok(_pump([ch] + cs, func(): return cs.all(func(x): return x.welcomed)), "3 clients in the room")
	h.eq(ch.room_hud(), "Sala %s · 4/4 jugadores" % code, "roomHud 4/4")
	var w4 = World.new()
	var c4 = _coop(w4, "Lleno")
	c4.join_room(code)
	h.ok(_pump([ch, c4] + cs, func(): return c4.net_msg == "La sala está llena (máximo 4 jugadores)." and c4.role() == "solo", 5000), "4th client: 'La sala está llena (máximo 4 jugadores).' and dropped")
	h.eq(ch.net.conns.size(), 3, "host keeps 3 clients")
	h.ok(not c4.welcomed, "4th client never welcomed")
	ch.leave_room()
	h.ok(_pump(cs, func(): return cs.all(func(x): return x.role() == "solo")), "clients notice the host closing")
	h.ok(cs.all(func(x): return x.w.last_msg() == "Se ha cerrado la sala: sigues jugando solo" and x.remotes.is_empty()), "clients: 'Se ha cerrado la sala: sigues jugando solo', remotes cleared")
	h.eq(ch.role(), "solo", "host back to solo")
	h.ok(ch.remotes.is_empty(), "host remotes cleared")
	# a failed connection (nobody listening)
	var w5 = World.new()
	var c5 = _coop(w5, "Nadie")
	c5.join_room("127.0.0.1:%d" % (port + 100))
	var nobody: String = Net.no_answer_reason("127.0.0.1", port + 100)
	h.ok(_pump([c5], func(): return c5.net_msg == nobody, 15000), "no host → '%s'" % nobody)
