## Online play over the Internet (not in the reference): compressed snapshots, room codes (IPv6, pasted text,
## DNS names), Spanish connection errors, snapshot interpolation under jitter, lost-host detection, and a real
## two-process game: this process hosts, a second headless Godot (tests/online_peer.gd) joins over 127.0.0.1 with
## simulated lag / jitter / loss, sees the host walk smoothly, kills the host's wolf and picks up its loot.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Net := preload("res://scripts/net/net.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Combat := preload("res://scripts/sim/combat.gd")

var _coops: Array = []
var _worlds: Array = []


func run(h) -> void:
	zip_tests(h)
	address_tests(h)
	interp_tests(h)
	two_process_tests(h)
	lost_host_tests(h)
	welcome_timeout_tests(h)
	world_sync_tests(h)
	help_tests(h)
	for c in _coops:
		c.shutdown()
	h.finished = true


func _coop(w, nm: String):
	_worlds.append(w)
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
		OS.delay_msec(5)
	return false


func _host(c, base: int, bind := "127.0.0.1") -> int:
	for i in 30:
		if c.host_room(base + i, bind, "127.0.0.1") == OK:
			return base + i
	return 0


# ---------------------------------------------------------------- compressed packets
func zip_tests(h) -> void:
	var w = World.new()
	for i in 40:
		Mobs.mk_mob(w, "lobo" if i % 2 else "ciervo", 10.0 + i * 3.1, -20.0 + i * 1.7)
	var m := Protocol.ents(w, 12.5)
	var plain := var_to_bytes(m)
	var b := Protocol.pack(m)
	h.ok(Protocol.is_zipped(b), "a 40-creature snapshot goes out compressed")
	h.ok(b.size() * 3 < plain.size(), "compressed snapshot is < 1/3 of the plain one (%d → %d bytes)" % [plain.size(), b.size()])
	h.ok(b.size() < 1400, "40 creatures fit in one UDP packet (%d bytes)" % b.size())
	h.eq(Protocol.unpack(b), m, "compressed snapshot round-trips")
	h.near(float(m.ts), 12.5, 1e-9, "ents carries the host clock ts")
	var small := Protocol.pack(Protocol.pick("L1"))
	h.ok(not Protocol.is_zipped(small), "small messages stay plain")
	var bad := b.duplicate()
	bad.encode_u32(4, Protocol.ZIP_MAX + 1)
	h.eq(Protocol.unpack(bad), {}, "oversized inflate size refused")
	var trunc := b.slice(0, 20)
	h.eq(Protocol.unpack(trunc), {}, "truncated compressed packet ignored")
	var st := Protocol.st(w.P, "Ana", false, 3.25)
	h.near(float(st.ts), 3.25, 1e-9, "st carries the sender clock ts")


# ---------------------------------------------------------------- room codes and errors
func address_tests(h) -> void:
	h.eq(Net.parse_address("[2001:db8::7]:3000"), ["2001:db8::7", 3000], "IPv6 code [v6]:port")
	h.eq(Net.parse_address("[::1]"), ["::1", 24680], "IPv6 in brackets, default port")
	h.eq(Net.parse_address("2001:db8::7"), ["2001:db8::7", 24680], "bare IPv6, default port")
	h.eq(Net.parse_address("Sala creada: 85.60.12.7:24680 · compártelo"), ["85.60.12.7", 24680], "pasted line: the address in it")
	h.eq(Net.parse_address("  mi-casa.duckdns.org:24680 "), ["mi-casa.duckdns.org", 24680], "dynamic-DNS name")
	h.eq(Net.parse_address("hola que tal"), [], "words without an address → rejected")
	h.eq(Net.parse_address("1.2.3.4:abc"), [], "bad port → rejected")
	h.eq(Net.parse_address("1.2.3.4:70000"), [], "port out of range → rejected")
	h.eq(Net.parse_address("evil/../x:1"), [], "odd characters → rejected")
	h.eq(Net.format_code("2001:db8::7", 24680), "[2001:db8::7]:24680", "IPv6 code is bracketed")
	h.eq(Net.format_code("85.60.12.7", 24680), "85.60.12.7:24680", "IPv4 code")
	h.ok(Net.no_answer_reason("192.168.1.34", 24680).contains("misma wifi"), "LAN code from far away: explains it only works at home")
	h.ok(Net.no_answer_reason("100.72.1.9", 24680).contains("Tailscale"), "Tailscale address: check Tailscale")
	var pub := Net.no_answer_reason("85.60.12.7", 24680)
	h.ok(pub.contains("UDP 24680") and pub.contains("Tailscale"), "public address: port + Tailscale advice")
	h.ok(Net.no_answer_reason("2001:db8::7", 24680).contains("IPv6"), "IPv6 address: IPv6 advice")
	h.eq(Net.pick_ipv6([{"name": "lo", "addresses": ["::1"]}, {"name": "docker0", "addresses": ["2001:db8::d"]},
		{"name": "wlp5s0", "addresses": ["fe80::1", "192.168.1.34", "2a02:9130:1:2::5"]}]), "2a02:9130:1:2::5", "global IPv6 (skips loopback, link-local, docker)")
	h.eq(Net.pick_ipv6([{"name": "eth0", "addresses": ["fe80::1", "fd00::2", "10.0.0.2"]}]), "", "no global IPv6")
	# a name that does not resolve → clear message, no ENet attempt
	var c = _coop(World.new(), "Ana")
	c.join_room("no-existe.invalid:24680")
	h.ok(c.net_msg.contains("No se encuentra la dirección") and c.role() == "solo", "unknown name: 'No se encuentra la dirección…'")


# ---------------------------------------------------------------- snapshot interpolation
func interp_tests(h) -> void:
	var buf: Array = []
	Coop.push_snap(buf, 1.0, Vector3(0, 0, 0), 0.0)
	Coop.push_snap(buf, 1.1, Vector3(1, 0, 0), 0.2)
	Coop.push_snap(buf, 1.05, Vector3(9, 9, 9), 0.0)
	h.eq(buf.size(), 2, "out-of-order snapshot ignored")
	h.near(Coop.sample(buf, 1.05).p.x, 0.5, 1e-5, "midway between two snapshots")
	h.near(Coop.sample(buf, 1.05).r, 0.1, 1e-5, "facing interpolated")
	h.near(Coop.sample(buf, 0.5).p.x, 0.0, 1e-6, "before the oldest → oldest")
	h.near(Coop.sample(buf, 1.15).p.x, 1.5, 1e-5, "short extrapolation past the newest")
	h.near(Coop.sample(buf, 9.0).p.x, 1.0 + 10.0 * Coop.EXTRAP_MAX, 1e-4, "extrapolation capped at EXTRAP_MAX")
	Coop.push_snap(buf, 1.2, Vector3(50, 0, 0), 0.0)
	h.near(Coop.sample(buf, 1.15).p.x, 50.0, 1e-6, "teleport (> SNAP_D) not blended")
	for i in 20:
		Coop.push_snap(buf, 2.0 + i * 0.1, Vector3(i, 0, 0), 0.0)
	h.eq(buf.size(), Coop.BUF_N, "buffer capped at BUF_N")

	# A creature walking 10 m/s, host snapshots every 0.1 s arriving 50-130 ms late (jitter) and 1 in 5 lost.
	# Played back on the client at 60 fps it must move steadily: never backwards, no big leaps.
	var w = World.new()
	var c = _coop(w, "Cliente")
	c.net.role = "client"
	var o: Dictionary = Mobs.mk_mob(w, "lobo", 0, 0)
	o.tp = o.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var arrivals: Array = [] # [local arrival time, host ts]
	for k in 60:
		if k % 5 == 3:
			continue # lost
		arrivals.append([100.0 + k * 0.1 + 0.05 + rng.randf() * 0.08, k * 0.1])
	arrivals.sort_custom(func(a, b): return a[0] < b[0])
	var ai := 0
	var prev := -1e9
	var back := 0
	var max_step := 0.0
	var max_err := 0.0
	var t := 100.3
	while t < 105.5:
		while ai < arrivals.size() and arrivals[ai][0] <= t:
			c.clock_override = arrivals[ai][0]
			var ts: float = arrivals[ai][1]
			c.apply_ents({"t": "ents", "d": 0.5, "ts": ts, "e": [[o.id, Protocol.kind_index("lobo"), ts * 10.0, 0.0, 0.0, 0.0, 30, 30, 0, 0, 0, 0, 1, 0]]})
			ai += 1
		c.clock_override = t
		c.update_proxies(1.0 / 60.0)
		var x: float = o.pos.x
		if prev > -1e8:
			if x < prev - 1e-4:
				back += 1
			max_step = maxf(max_step, x - prev)
		prev = x
		max_err = maxf(max_err, absf(x - (c._render_t("host")) * 10.0))
		t += 1.0 / 60.0
	h.eq(back, 0, "jittery snapshots: playback never moves backwards")
	h.ok(max_step < 10.0 / 60.0 * 2.5, "jittery snapshots: no leaps (largest frame step %.3f m)" % max_step)
	h.ok(max_err < 0.05, "linear walk reproduced exactly despite jitter and loss (error %.4f m)" % max_err)


# ---------------------------------------------------------------- two processes
func two_process_tests(h) -> void:
	var wh = World.new()
	_worlds.append(wh)
	var wolf: Dictionary = Mobs.mk_mob(wh, "lobo", 6, 6)
	var ch = _coop(wh, "Anfitriona")
	ch.net.sim_lag_ms = 40 # host → client: 40-70 ms, 10 % of snapshots lost
	ch.net.sim_jitter_ms = 30
	ch.net.sim_loss = 0.1
	var port := _host(ch, Net.DEFAULT_PORT + 211)
	h.ok(port != 0, "host listening for the second process")
	if port == 0:
		return
	var out := "user://online_peer_result.json"
	if FileAccess.file_exists(out):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(out))
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/online_peer.gd", "--",
		"127.0.0.1:%d" % port, out, "40", "30", "0.1"]
	var pid := OS.create_process(OS.get_executable_path(), args)
	h.ok(pid > 0, "second Godot process started")
	if pid <= 0:
		return
	# host loop: walk along +x at 3 m/s, the wolf ambles along z, 12 st + 10 ents a second
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var cid := ""
	var killed_on_host := false
	while Time.get_ticks_msec() - t0 < 60000 and OS.is_process_running(pid):
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		last = now
		ch.poll()
		var x: float = wh.P.pos.x + 3.0 * dt
		wh.P.pos = Vector3(x, Terrain.ground(x, 0.0), 0.0)
		if not wolf.get("gone", false):
			wolf.pos = Vector3(6, Terrain.ground(6, wolf.pos.z), wolf.pos.z + 0.5 * dt)
		else:
			killed_on_host = true
		ch.tick(dt)
		if cid == "" and not ch.remotes.is_empty():
			cid = ch.remotes.keys()[0]
		OS.delay_msec(10)
	if OS.is_process_running(pid):
		OS.kill(pid)
		h.ok(false, "second process finished in time")
	for i in 50: # its leave
		ch.poll()
		OS.delay_msec(10)
	h.ok(cid != "", "host saw the second process join")
	h.ok(killed_on_host or wh.find_ent(wolf.id) == null, "the client's hits killed the host's wolf (host authority)")
	h.ok(wh.msgs.has("Cliente está en la sala") and wh.msgs.has("Cliente ha salido"), "host: join + leave messages")
	h.ok(ch.remotes.is_empty(), "host cleaned up after the client left")
	var txt := FileAccess.get_file_as_string(out)
	var r = JSON.parse_string(txt) if txt != "" else null
	h.ok(r is Dictionary, "client process wrote its result")
	if not (r is Dictionary):
		return
	print("    online_peer: ", txt)
	h.ok(r.welcomed, "client welcomed over a lossy link")
	h.eq(String(r.remote_name), "Anfitriona", "client sees the host by name")
	h.ok(r.saw_wolf, "client mirrors the host's wolf")
	h.ok(r.host_moves, "client sees the host walk")
	h.eq(int(r.back_steps), 0, "remote player never jumps backwards (lag 40-70 ms each way, 10 % loss)")
	# Smoothness as a player sees it (a single slow frame on a loaded PC is not a leap): no frame jumps more than
	# 0.3 m (a snap / teleport, or the old lerp's catch-ups, ~0.27+ m at this speed and lag) and 95 % of frames
	# draw the 3 m/s walk below 4.5 m/s (steady playback, no stutter).
	h.ok(float(r.max_step) < 0.3, "remote player (walking 3 m/s) never snaps (largest frame step %.3f m)" % float(r.max_step))
	h.ok(float(r.p95_speed) < 4.5, "remote player drawn at a steady speed (95th percentile %.2f m/s, fastest frame %.2f m/s)" % [float(r.p95_speed), float(r.max_speed)])
	h.ok(r.killed, "client saw the wolf die")
	h.ok(int(r.loot_seen) > 0, "client got the wolf's loot")
	h.ok(String(r.picked) != "" and not wh.loot.any(func(l): return l.id == String(r.picked)), "client's pickup removed the item on the host (shared loot)")
	h.ok(int(r.ping) >= 0, "client knows its ping (%d ms)" % int(r.ping))
	ch.leave_room()


# ---------------------------------------------------------------- host vanishes
func lost_host_tests(h) -> void:
	var ch = _coop(World.new(), "Anfitrión")
	var port := _host(ch, Net.DEFAULT_PORT + 251)
	h.ok(port != 0, "host listening (lost-host test)")
	if port == 0:
		return
	var cc = _coop(World.new(), "Ana")
	cc.join_room("127.0.0.1:%d" % port)
	h.ok(_pump([ch, cc], func(): return cc.welcomed), "client in the room")
	h.eq(cc.quality_hud().begins_with(" · ") and cc.quality_hud().ends_with(" ms"), true, "HUD shows the ping")
	# the host's game freezes / its Internet drops: nothing more is serviced on its side
	h.ok(_pump([cc], func(): return cc.quality_hud() == " · conexión inestable…", 5000), "silent host → 'conexión inestable…' in the HUD")
	var t0 := Time.get_ticks_msec()
	h.ok(_pump([cc], func(): return cc.role() == "solo", Net.PEER_TIMEOUT_MAX + 6000), "client drops the dead host")
	h.ok(Time.get_ticks_msec() - t0 < Net.PEER_TIMEOUT_MAX + 4000, "…within ~%d s, not ENet's default 30 s" % (Net.PEER_TIMEOUT_MAX / 1000))
	h.eq(cc.w.last_msg(), "Se perdió la conexión con el anfitrión: sigues jugando solo", "lost connection is told apart from a closed room")
	ch.leave_room()


# ---------------------------------------------------------------- connected, but no welcome
func welcome_timeout_tests(h) -> void:
	var raw := ENetMultiplayerPeer.new()
	var port := 0
	for i in 30:
		if raw.create_server(Net.DEFAULT_PORT + 281 + i, 4, 2) == OK:
			port = Net.DEFAULT_PORT + 281 + i
			break
	h.ok(port != 0, "silent server listening")
	if port == 0:
		return
	var cc = _coop(World.new(), "Ana")
	cc.join_room("127.0.0.1:%d" % port)
	var ok := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < Net.WELCOME_TIMEOUT_MS + 5000:
		raw.poll()
		cc.poll()
		if cc.role() == "solo" and cc.net_msg.contains("no contestó"):
			ok = true
			break
		OS.delay_msec(5)
	h.ok(ok, "connected but never welcomed → 'El anfitrión aceptó la conexión pero no contestó…'")
	raw.close()


# ---------------------------------------------------------------- round 2: world the client sees
func world_sync_tests(h) -> void:
	var wh = World.new()
	var ch = _coop(wh, "Anfitrión")
	var port := _host(ch, Net.DEFAULT_PORT + 311)
	h.ok(port != 0, "host listening (world sync)")
	if port == 0:
		return
	var wc = World.new()
	var cc = _coop(wc, "Ana")
	cc.join_room("127.0.0.1:%d" % port)
	h.ok(_pump([ch, cc], func(): return cc.welcomed), "client in the room (world sync)")
	# weather: each game rolls its own timers, so before the fix it rained on one screen only
	var hw: Dictionary = Weather.state(wh)
	hw.on = true
	hw.t = 50.0
	var cw: Dictionary = Weather.state(wc)
	cw.on = false
	cw.t = 300.0
	# a carcass (wildlife kill) and a burning patch (dragon fire): host-only before the fix
	wh.carcasses.append({"kind": "ciervo", "x": 12.0, "y": 3.0, "z": -4.0, "rot": 0.5, "sc": 1.0, "t": 40.0, "id": "c77"})
	wh.fire_patches.append({"x": 20.0, "z": 5.0, "y": 2.0, "r": 3.0, "t": 6.0, "tick": 0.25})
	var ok := false
	for i in Protocol.WV_EVERY + 1:
		ch.tick(0.1)
		if _pump([ch, cc], func(): return Weather.state(wc).on and wc.carcasses.size() == 1, 300):
			ok = true
			break
	h.ok(ok, "world visuals reach the client within %d snapshots" % (Protocol.WV_EVERY + 1))
	h.ok(Weather.state(wc).on and absf(float(Weather.state(wc).t) - 50.0) < 1.0, "client weather follows the host (raining, same timer)")
	h.ok(wc.carcasses.size() == 1 and wc.carcasses[0].id == "c77" and wc.carcasses[0].kind == "ciervo" and absf(float(wc.carcasses[0].x) - 12.0) < 0.01,
		"client sees the host's carcass")
	h.ok(wc.fire_patches.size() == 1 and absf(float(wc.fire_patches[0].r) - 3.0) < 0.01, "client sees the dragon-fire patch")
	h.ok(wc.fire_patches.size() == 1 and float(wc.fire_patches[0].tick) > 1e6, "client's fire patch never burns by itself (the host deals it)")
	var keep: Dictionary = wc.carcasses[0] if wc.carcasses.size() else {}
	wh.carcasses.clear()
	wh.fire_patches.clear()
	hw.on = false
	ok = false
	for i in Protocol.WV_EVERY + 1:
		ch.tick(0.1)
		if _pump([ch, cc], func(): return wc.carcasses.is_empty() and wc.fire_patches.is_empty() and not Weather.state(wc).on, 300):
			ok = true
			break
	h.ok(ok, "carcass gone, fire out, sky clear on the client too")
	h.ok(not keep.is_empty(), "(carcass dict existed)")
	h.ok(Protocol.pack(Protocol.ents(wh, 1.0)).size() < 1400, "ents with world visuals still one packet")

	# loot: two players walk over the same item at once → only the first gets it
	Combat.drop_loot(wh, "carne", 2, Vector3(5, 0, 5))
	ch.tick(0.01)
	h.ok(_pump([ch, cc], func(): return wc.loot.size() == 1), "client sees the dropped meat")
	var lid: String = wh.loot[0].id
	var inv0: int = int(wc.P.inv.carne)
	# the host steps on it first; its 'pick' is still on the way when the client steps on it too
	wh.P.inv.carne += 2
	wh.loot.clear()
	ch.tick(0.01)
	wc.P.inv.carne += 2
	wc.loot.clear()
	cc.tick(0.01)
	h.ok(_pump([ch, cc], func(): return int(wc.P.inv.carne) == inv0, 3000), "client's late pickup refused: the meat is taken back")
	h.ok(wc.msgs.any(func(m): return String(m).begins_with("Otro jugador cogió")), "client told: 'Otro jugador cogió … antes que tú'")
	# a normal pickup (nobody else) still works
	Combat.drop_loot(wh, "bayas", 3, Vector3(6, 0, 6))
	ch.tick(0.01)
	h.ok(_pump([ch, cc], func(): return wc.loot.size() == 1), "client sees the berries")
	var b0: int = int(wc.P.inv.bayas)
	var bid: String = wc.loot[0].id
	wc.P.inv.bayas += 3
	wc.loot.clear()
	cc.tick(0.01)
	h.ok(_pump([ch, cc], func(): return not wh.loot.any(func(l): return l.id == bid)), "client's pickup removes the berries on the host")
	_pump([ch, cc], func(): return false, 300)
	h.eq(int(wc.P.inv.bayas), b0 + 3, "uncontested pickup kept")
	h.ok(lid != bid, "(two different items)")
	ch.leave_room()


func help_tests(h) -> void:
	var M = load("res://scripts/game/main_menu.gd")
	var txt := "\n".join(M.ONLINE_HELP)
	h.ok(txt.contains("Crear sala") and txt.contains("PARA AMIGOS LEJOS") and txt.contains("Otra sala"), "help: host, share the code, join")
	h.ok(txt.contains("UDP 24680") and txt.contains("UPnP") and txt.contains("Tailscale"), "help: what to try when it does not connect")
	var src := FileAccess.get_file_as_string("res://scripts/game/main_menu.gd")
	h.eq(src.count("_online_help("), 3, "help card in «Crear sala» and «Partidas públicas» (+ its builder)")
