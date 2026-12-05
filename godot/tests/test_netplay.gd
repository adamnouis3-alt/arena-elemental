## Internet play without setup (not in the reference): upnp_port.gd (router port + public code) and the
## version check on joining (hello/welcome `v`, `deny`), over real ENet on 127.0.0.1.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Net := preload("res://scripts/net/net.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Upnp := preload("res://scripts/net/upnp_port.gd")
const Boot := preload("res://scripts/boot/boot.gd")

var _coops: Array = []
var _worlds: Array = [] # Coop holds its World weakly


func run(h) -> void:
	upnp_tests(h)
	version_tests(h)
	ui_tests(h)
	for c in _coops:
		c.shutdown()
	h.finished = true


func upnp_tests(h) -> void:
	h.eq(Upnp.classify("85.60.12.7"), "public", "public IPv4")
	h.eq(Upnp.classify("192.168.1.34"), "private", "home LAN")
	h.eq(Upnp.classify("10.0.0.2"), "private", "10/8")
	h.eq(Upnp.classify("100.72.1.9"), "cgnat", "carrier-grade NAT 100.64/10")
	h.eq(Upnp.classify(""), "", "no address")
	h.eq(Upnp.classify("fe80::1"), "", "not IPv4")
	var ok := Upnp.result_for(true, true, true, "85.60.12.7", 24680)
	h.ok(ok.ok and ok.code == "85.60.12.7:24680", "mapped + public → Internet code")
	h.eq(Upnp.result_for(false, false, false, "", 24680).why, "no_router", "no UPnP router")
	h.eq(Upnp.result_for(true, true, false, "", 24680).why, "refused", "router refused the mapping")
	h.eq(Upnp.result_for(true, true, true, "100.80.0.1", 24680).why, "cgnat", "CGNAT")
	h.eq(Upnp.result_for(true, true, true, "", 24680).why, "no_ip", "no external address")
	for why in ["no_router", "refused", "cgnat", "no_ip"]:
		var m := Upnp.message({"ok": false, "why": why, "port": 24680})
		h.ok(m.find("Tailscale") >= 0, "advice mentions Tailscale (%s)" % why)
	h.ok(Upnp.message(ok).begins_with("Puerto abierto"), "success line")


func _pump(cs: Array, cond: Callable, max_ms: int = 4000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_ms:
		for c in cs:
			c.poll()
		if cond.call():
			return true
		OS.delay_msec(5)
	return false


func _coop(w, nm: String):
	_worlds.append(w)
	var c = Coop.new(w)
	c.name = nm
	_coops.append(c)
	return c


func version_tests(h) -> void:
	var v := Boot.read_builtin_version()
	h.eq(Protocol.hello("Ana").v, v, "hello carries the game version")
	h.eq(Protocol.welcome("c", "H", Vector3.ZERO, [], {}, []).v, v, "welcome carries the game version")
	var ch = _coop(World.new(), "Anfitrión")
	var port := 0
	for i in 20:
		if ch.host_room(Net.DEFAULT_PORT + 71 + i, "127.0.0.1", "127.0.0.1") == OK:
			port = Net.DEFAULT_PORT + 71 + i
			break
	h.ok(port != 0, "host listening")
	if port == 0:
		return
	var code := "127.0.0.1:%d" % port
	# an older game (no version in its hello) is refused with a clear message
	var old = _coop(World.new(), "Viejo")
	old.version_sent = "0.0.9"
	old.join_room(code)
	h.ok(_pump([ch, old], func(): return old.role() == "solo" and old.net_msg.find("versión") >= 0, 6000), "other version: refused with a message")
	h.eq(old.net_msg, Protocol.version_mismatch(v, "0.0.9"), "message names both versions")
	h.ok(ch.remotes.is_empty(), "the refused player never joined the host's list")
	h.ok(ch.w.msgs.any(func(s): return String(s).begins_with("Un jugador con otra versión")), "host is told")
	# same version still joins
	var ok = _coop(World.new(), "Igual")
	ok.join_room(code)
	h.ok(_pump([ch, ok], func(): return ok.welcomed), "same version: welcomed")
	# client side: a welcome from a host of another version
	var lone = _coop(World.new(), "Cliente")
	lone.net.role = "client"
	lone._on_msg({"t": "welcome", "code": "x", "host": {"name": "H", "pos": [0, 0, 0]}, "players": [], "world": {}, "loot": []}, "host")
	h.ok(not lone.welcomed and lone.net_msg.find("0.1.6 o anterior") >= 0, "old host (no v): client leaves with a message")


func ui_tests(h) -> void:
	var M = load("res://scripts/game/main_menu.gd")
	h.ok(M != null, "menu script")
	var src := FileAccess.get_file_as_string("res://scripts/game/main_menu.gd")
	h.ok(src.find("PARA AMIGOS LEJOS (INTERNET)") >= 0 and src.find("func show_internet") >= 0, "room card has the Internet code row")
