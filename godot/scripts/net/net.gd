## Co-op transport (replaces the reference's PeerJS `net` object, mundo.html 2143-2150 + hostRoom/joinRoom
## 2219-2236). Decision recorded in MIGRATION.md: Godot ENetMultiplayerPeer, host-authoritative, star topology
## (clients only talk to the host; the host relays, like the reference's `bcast(m,from)`).
##
## - Room code = "host IP:port" (default port 24680) instead of a 5-letter PeerJS id.
## - Max 4 players (host + 3): the 4th client gets {t:'full'} and is dropped after 400 ms, as in hostRoom.
## - Messages are Dictionaries (protocol.gd) sent with SceneMultiplayer.send_bytes: reliable on channel 0,
##   `st`/`ents` unreliable-ordered on channel 1. No RPCs and no node paths, so two instances can live in one
##   process (tests): each Net owns its own SceneMultiplayer and is polled with poll().
## - Peer ids are strings like the reference: the host is "host", a client is "p<ENet id>".
## When the node is inside the tree it polls itself every frame; otherwise call poll().
extends Node

const Protocol := preload("res://scripts/net/protocol.gd")
const Upnp := preload("res://scripts/net/upnp_port.gd")

const DEFAULT_PORT := 24680
const MAX_CLIENTS := 3 # net.conns.size>=3 → full (mundo.html hostRoom)
const JOIN_TIMEOUT_MS := 12000 # setTimeout(...,12000) in joinRoom
const KICK_MS := 400
const CH_RELIABLE := 0
const CH_STATE := 1
## Online play: ENet drops a silent peer after PEER_TIMEOUT_MAX ms (default 30 s: a crashed host or a dropped
## Wi-Fi went unnoticed for half a minute). A client that connected but got no welcome gives up after
## WELCOME_TIMEOUT_MS. No packet from the other end for STALL_MS → `stalled()` (HUD "conexión inestable").
const PEER_TIMEOUT_MIN := 5000
const PEER_TIMEOUT_MAX := 10000
const WELCOME_TIMEOUT_MS := 10000
const STALL_MS := 2500
const BYE_MS := 60

signal received(m: Dictionary, from: String)
signal peer_joined(id: String) # host: a client connection opened (before its hello)
signal peer_left(id: String) # host: a client connection closed
signal connected # client: connection to the host is open (send hello now)
signal closed # client: the host connection closed after being open
signal failed(reason: String) # client: could not connect (Spanish text for #netmsg)

var role := "solo" # 'solo' | 'host' | 'client' (net.role)
var code := "" # "ip:port"
var mp: SceneMultiplayer
var peer: ENetMultiplayerPeer
var conns := {} # host: "p<id>" -> ENet peer id
var _kick := {} # ENet peer id -> deadline (ms)
var _join_deadline := 0
var _joining := false
var _pending := "" # "closed" | "failed": handled after mp.poll() returns (never tear down inside its callbacks)
var _ip := "" # client: the address being joined (for the failure hint)
var _port := 0
var _welcome_deadline := 0 # client: connected, waiting for the host's welcome (0 = not waiting)
var last_rx_ms := 0 # last packet from the other end (client: the host; host: any client)
## Test / debugging aid: delays every outgoing message by sim_lag_ms ± sim_jitter_ms and drops that share of
## the unreliable ones (st, ents), to try the game on a bad Internet link on one PC. 0 = off (default).
var sim_lag_ms := 0
var sim_jitter_ms := 0
var sim_loss := 0.0
var _sim_q: Array = [] # [due_ms, bytes, pid, mode, channel]
var _rng := RandomNumberGenerator.new()


func _process(_dt: float) -> void:
	poll()


## "ip:port" | "ip" | "[v6]:port" | "v6" | "name.example:port" → [ip, port]; [] if unusable.
## joinRoom: code.length<4 → 'Escribe el código de la sala.' A pasted line such as "Sala creada: 85.1.2.3:24680
## · compártelo" also works: the first word that looks like an address is used.
static func parse_address(s: String) -> Array:
	s = s.strip_edges()
	if s.contains(" ") or s.contains("\t"):
		var pick := ""
		for word in s.replace("\t", " ").split(" ", false):
			var wd := String(word).strip_edges().trim_suffix(",").trim_suffix(";").trim_suffix("·").trim_suffix(".")
			if (wd.contains(".") or wd.contains(":")) and _has_digit(wd) and wd.length() >= 3:
				pick = wd
				break
		s = pick
	if s.length() < 3:
		return []
	var ip := s
	var port := DEFAULT_PORT
	if s.begins_with("["): # [v6]:port
		var j := s.find("]")
		if j < 2:
			return []
		ip = s.substr(1, j - 1)
		var rest := s.substr(j + 1)
		if rest != "":
			if not rest.begins_with(":") or not rest.substr(1).is_valid_int():
				return []
			port = int(rest.substr(1))
	elif s.count(":") == 1:
		var i := s.rfind(":")
		ip = s.substr(0, i)
		var ps := s.substr(i + 1)
		if not ps.is_valid_int():
			return []
		port = int(ps)
	if port <= 0 or port > 65535 or ip == "":
		return []
	if ip.contains(":"):
		if not ip.is_valid_ip_address():
			return []
	elif not _hostname_ok(ip):
		return []
	if ip.length() < 4 and not ip.contains(":"):
		return []
	return [ip, port]


static func _has_digit(s: String) -> bool:
	for ch in s:
		if ch >= "0" and ch <= "9":
			return true
	return false


## Letters, digits, dots and dashes (an IPv4 address or a DNS name such as a dynamic-DNS host).
static func _hostname_ok(s: String) -> bool:
	for ch in s:
		if not ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "." or ch == "-"):
			return false
	return true


## The room code for an address: "ip:port", IPv6 in brackets "[v6]:port".
static func format_code(ip: String, port: int) -> String:
	return ("[%s]:%d" if ip.contains(":") else "%s:%d") % [ip, port]


## Spanish reason when nobody answered at `ip`: the likely cause depends on the kind of address.
static func no_answer_reason(ip: String, port: int) -> String:
	var head := "El anfitrión no responde."
	if ip.begins_with("127.") or ip == "::1" or ip == "localhost":
		return head + " No hay ninguna sala abierta en este PC (puerto %d)." % port
	match Upnp.classify(ip):
		"private":
			return head + " Ese código (%s) es de su red de casa: solo sirve en la misma wifi. Desde otra casa usad el código de Internet o Tailscale." % ip
		"cgnat":
			return head + " Si es una IP de Tailscale (100.x), comprobad que los dos tengáis Tailscale encendido y que la sala siga abierta."
	if ip.contains(":"):
		return head + " Con IPv6 los dos necesitáis IPv6 y el cortafuegos del anfitrión debe dejar pasar el puerto UDP %d. Si no, usad Tailscale." % port
	return head + " Comprueba que la sala siga abierta y que su router tenga abierto el puerto UDP %d (UPnP o a mano). Si no se puede, usad Tailscale." % port


func _new_mp() -> void:
	mp = SceneMultiplayer.new()
	mp.server_relay = false # star topology: the host relays game messages itself
	mp.root_path = NodePath("/root") # required by SceneMultiplayer; only send_bytes is used (no RPC/sync)
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected)
	mp.connection_failed.connect(_on_failed)
	mp.server_disconnected.connect(_on_server_disconnected)
	mp.peer_packet.connect(_on_packet)


## hostRoom(): returns OK or the ENet error (port in use…). `bind_ip` "*" = all interfaces.
func host(port: int = DEFAULT_PORT, bind_ip: String = "*", advertised_ip: String = "") -> Error:
	leave()
	peer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	var err := peer.create_server(port, MAX_CLIENTS + 1, 2) # +1 so the 4th can be told 'full'
	if err != OK:
		peer = null
		return err
	_new_mp()
	mp.multiplayer_peer = peer
	role = "host"
	code = format_code(advertised_ip if advertised_ip != "" else _guess_ip(), port)
	last_rx_ms = Time.get_ticks_msec()
	return OK


## joinRoom(): starts connecting; `connected` or `failed` follows from poll().
func join(address: String) -> Error:
	var a := parse_address(address)
	if a.is_empty():
		failed.emit("Escribe el código de la sala.")
		return ERR_INVALID_PARAMETER
	leave()
	var ip: String = a[0]
	if not ip.is_valid_ip_address(): # a DNS name (dynamic DNS): resolve it here for a clear error
		var r := IP.resolve_hostname(ip, IP.TYPE_ANY)
		if r == "":
			failed.emit("No se encuentra la dirección «%s». Revisa el código." % ip)
			return ERR_CANT_RESOLVE
		ip = r
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, a[1], 2)
	if err != OK:
		peer = null
		failed.emit("Error de conexión: %s" % error_string(err))
		return err
	_new_mp()
	mp.multiplayer_peer = peer
	code = format_code(a[0], a[1])
	_ip = a[0]
	_port = a[1]
	_joining = true
	_join_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	return OK


## Closes the connection/room without emitting `closed` (the caller is the one leaving).
func leave() -> void:
	if peer != null:
		# tell the other ends now (ENet would otherwise only notice by timeout)
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_flush_sim()
			for pid in _kick.keys():
				var kp := peer.get_peer(pid)
				if kp != null:
					kp.peer_disconnect_now()
			if mp != null and role == "host" and not conns.is_empty():
				_say_bye()
			else:
				var ids: Array = [1] if role == "client" else conns.values()
				for pid in ids:
					var pp := peer.get_peer(pid)
					if pp != null:
						pp.peer_disconnect_now()
		peer.close()
	if mp != null:
		mp.multiplayer_peer = null
	mp = null
	peer = null
	role = "solo"
	conns.clear()
	_kick.clear()
	_joining = false
	_pending = ""
	_welcome_deadline = 0
	_sim_q.clear()


## Host closing the room: "bye" to every client, so they can tell a closed room from a lost connection. No
## disconnect command follows: Godot's ENet peer clears packets it has not handed over yet when it sees a
## disconnect, and the bye would be lost whenever both arrive in one poll. The client leaves on the bye itself
## (_on_packet); the host services ENet for BYE_MS (acknowledgements), then closes.
func _say_bye() -> void:
	var pids: Array = conns.values()
	for pid in pids:
		mp.send_bytes(Protocol.pack(Protocol.bye()), pid, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CH_RELIABLE)
	mp.multiplayer_peer = null
	if peer.host != null:
		peer.host.flush()
	var t_end := Time.get_ticks_msec() + BYE_MS
	while Time.get_ticks_msec() < t_end:
		peer.poll() # acknowledgements / a resend on a lossy link
		OS.delay_msec(4)
	for pid in pids: # close() would send an abrupt disconnect: drop them silently instead (they leave on the bye)
		var gp := peer.get_peer(pid)
		if gp != null:
			gp.reset()


## Host: drops a client after KICK_MS (so a message sent just before, e.g. `deny`, still arrives).
func kick(id: String) -> void:
	if role != "host" or not conns.has(id):
		return
	var pid: int = conns[id]
	conns.erase(id)
	_kick[pid] = Time.get_ticks_msec() + KICK_MS


func poll() -> void:
	if mp == null:
		return
	mp.poll()
	if _pending != "":
		var what := _pending
		_pending = ""
		var why := no_answer_reason(_ip, _port) if _ip != "" else "No se pudo conectar. Revisa el código."
		leave()
		if what == "closed":
			closed.emit()
		else:
			failed.emit(why)
		return
	var now := Time.get_ticks_msec()
	_flush_sim(now)
	for pid in _kick.keys():
		if now >= _kick[pid]:
			_kick.erase(pid)
			if peer != null:
				peer.disconnect_peer(pid)
	if _joining and now > _join_deadline:
		_joining = false
		var why := no_answer_reason(_ip, _port)
		leave()
		failed.emit(why)
	elif _welcome_deadline > 0 and now > _welcome_deadline:
		_welcome_deadline = 0
		leave()
		failed.emit("El anfitrión aceptó la conexión pero no contestó. ¿Es una sala de Arena Elemental? Volved a probar.")


## Client: the host's welcome arrived (coop.gd), stop the handshake timer.
func handshake_done() -> void:
	_welcome_deadline = 0


## True when the other end has been silent for STALL_MS (the host sends 10 snapshots a second).
func stalled() -> bool:
	return role != "solo" and peer != null and (role == "client" or not conns.is_empty()) \
		and Time.get_ticks_msec() - last_rx_ms > STALL_MS


func my_id() -> String:
	if role == "client" and mp != null:
		return "p%d" % mp.get_unique_id()
	return "host"


## The other ends this peer talks to: host → its clients, client → ["host"].
func peer_ids() -> Array:
	if role == "host":
		return conns.keys()
	if role == "client":
		return ["host"]
	return []


## Round-trip time in ms reported by ENet for a peer id ("host" or "p<n>"), -1 if unknown.
func ping_ms(id: String) -> int:
	if peer == null:
		return -1
	var pid := 1 if id == "host" else int(conns.get(id, 0))
	if pid == 0:
		return -1
	var pp := peer.get_peer(pid)
	if pp == null:
		return -1
	return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _raw(m: Dictionary, pid: int) -> void:
	if mp == null or peer == null:
		return
	var un := Protocol.is_unreliable(m)
	var mode := MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED if un else MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var ch := CH_STATE if un else CH_RELIABLE
	if sim_lag_ms > 0 or sim_jitter_ms > 0 or sim_loss > 0.0:
		if un and _rng.randf() < sim_loss:
			return
		var due := Time.get_ticks_msec() + sim_lag_ms + (_rng.randi_range(0, sim_jitter_ms) if sim_jitter_ms > 0 else 0)
		if not un and not _sim_q.is_empty(): # reliable stays in order (only st/ents may overtake each other)
			due = maxi(due, int(_sim_q[-1][0]))
		_sim_q.append([due, Protocol.pack(m), pid, mode, ch])
		return
	mp.send_bytes(Protocol.pack(m), pid, mode, ch)


## Sends the simulated-lag messages that are due (all of them when `now` is -1).
func _flush_sim(now: int = -1) -> void:
	if _sim_q.is_empty() or mp == null:
		return
	var keep: Array = []
	var live := mp.get_peers()
	for q in _sim_q:
		if now < 0 or int(q[0]) <= now:
			if live.has(int(q[2])): # the peer may have left while the message waited
				mp.send_bytes(q[1], q[2], q[3], q[4])
		else:
			keep.append(q)
	_sim_q = keep


## function bcast(m,except)
func broadcast(m: Dictionary, except: String = "") -> void:
	if role != "host":
		return
	for id in conns:
		if id != except:
			_raw(m, conns[id])


## function send(m): host → everyone, client → host
func send(m: Dictionary) -> void:
	if role == "host":
		broadcast(m)
	elif role == "client":
		_raw(m, 1)


## function sendTo(id,m)
func send_to(id: String, m: Dictionary) -> void:
	if role == "host" and conns.has(id):
		_raw(m, conns[id])
	elif role == "client" and id == "host":
		_raw(m, 1)


func _guess_ip() -> String:
	return pick_ip(IP.get_local_interfaces())


## Picks the address to show in the room code from IP.get_local_interfaces() entries
## ({name, addresses}). Skips virtual interfaces (Docker's 172.17.0.1 was shown before, unreachable for
## friends), then prefers a home LAN address (192.168/10/172.16-31), then Tailscale/ZeroTier, then any.
const VIRTUAL_IF := ["lo", "docker", "br-", "veth", "virbr", "vmnet", "vboxnet", "cni", "flannel", "podman"]
static func pick_ip(ifaces: Array) -> String:
	var best := ""
	var best_rank := 99
	for it in ifaces:
		var nm := String(it.get("name", "")).to_lower()
		var virtual := false
		for v in VIRTUAL_IF:
			if nm.begins_with(v):
				virtual = true
		if virtual:
			continue
		for a in it.get("addresses", []):
			var ip := String(a)
			if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
				continue
			var p := ip.split(".")
			var o1 := int(p[0])
			var o2 := int(p[1])
			var rank := 3
			if ip.begins_with("192.168.") or o1 == 10 or (o1 == 172 and o2 >= 16 and o2 <= 31):
				rank = 0
			elif (o1 == 100 and o2 >= 64 and o2 <= 127) or nm.begins_with("tailscale") or nm.begins_with("zt"):
				rank = 1
			if rank < best_rank:
				best_rank = rank
				best = ip
	return best if best != "" else "127.0.0.1"


## A global IPv6 address of this PC (2000::/3, not a temporary-looking virtual interface) or "". Many ISPs that
## share one IPv4 between customers (CGNAT: UPnP cannot help) give every home a public IPv6.
static func pick_ipv6(ifaces: Array) -> String:
	for it in ifaces:
		var nm := String(it.get("name", "")).to_lower()
		var virtual := false
		for v in VIRTUAL_IF:
			if nm.begins_with(v):
				virtual = true
		if virtual:
			continue
		for a in it.get("addresses", []):
			var ip := String(a).to_lower()
			if ip.contains(":") and not ip.contains("%") and (ip.begins_with("2") or ip.begins_with("3")) and ip.is_valid_ip_address():
				return ip
	return ""


func global_ipv6() -> String:
	return pick_ipv6(IP.get_local_interfaces())


# ---------------- SceneMultiplayer callbacks ----------------
func _on_peer_connected(pid: int) -> void:
	if role != "host":
		return
	if conns.size() >= MAX_CLIENTS:
		mp.send_bytes(Protocol.pack(Protocol.full()), pid, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CH_RELIABLE)
		_kick[pid] = Time.get_ticks_msec() + KICK_MS
		return
	var id := "p%d" % pid
	conns[id] = pid
	_set_timeouts(pid)
	peer_joined.emit(id)


func _on_peer_disconnected(pid: int) -> void:
	if role != "host":
		return
	_kick.erase(pid)
	var id := "p%d" % pid
	if not conns.has(id):
		return
	conns.erase(id)
	peer_left.emit(id)


func _on_connected() -> void:
	_joining = false
	role = "client"
	_set_timeouts(1)
	last_rx_ms = Time.get_ticks_msec()
	_welcome_deadline = Time.get_ticks_msec() + WELCOME_TIMEOUT_MS
	connected.emit()


func _set_timeouts(pid: int) -> void:
	var pp := peer.get_peer(pid) if peer != null else null
	if pp != null:
		pp.set_timeout(32, PEER_TIMEOUT_MIN, PEER_TIMEOUT_MAX)


func _on_failed() -> void:
	_joining = false
	_pending = "failed"


func _on_server_disconnected() -> void:
	_pending = "closed" if role == "client" else "failed"


func _on_packet(pid: int, bytes: PackedByteArray) -> void:
	last_rx_ms = Time.get_ticks_msec()
	var m := Protocol.unpack(bytes)
	if m.is_empty():
		return
	if role == "client" and m.t == "bye": # the host closed the room (_say_bye): leave after this poll
		_pending = "closed"
	var from := "host"
	if role == "host":
		from = "p%d" % pid
		if not conns.has(from):
			return # a kicked (room full) peer
	received.emit(m, from)
