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

const DEFAULT_PORT := 24680
const MAX_CLIENTS := 3 # net.conns.size>=3 → full (mundo.html hostRoom)
const JOIN_TIMEOUT_MS := 12000 # setTimeout(...,12000) in joinRoom
const KICK_MS := 400
const CH_RELIABLE := 0
const CH_STATE := 1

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


func _process(_dt: float) -> void:
	poll()


## "ip:port" | "ip" → [ip, port]; [] if unusable. joinRoom: code.length<4 → 'Escribe el código de la sala.'
static func parse_address(s: String) -> Array:
	s = s.strip_edges()
	if s.length() < 4:
		return []
	var ip := s
	var port := DEFAULT_PORT
	var i := s.rfind(":")
	if i > 0 and s.count(":") == 1:
		ip = s.substr(0, i)
		var ps := s.substr(i + 1)
		if not ps.is_valid_int():
			return []
		port = int(ps)
	if port <= 0 or port > 65535 or ip == "":
		return []
	return [ip, port]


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
	code = "%s:%d" % [advertised_ip if advertised_ip != "" else _guess_ip(), port]
	return OK


## joinRoom(): starts connecting; `connected` or `failed` follows from poll().
func join(address: String) -> Error:
	var a := parse_address(address)
	if a.is_empty():
		failed.emit("Escribe el código de la sala.")
		return ERR_INVALID_PARAMETER
	leave()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(a[0], a[1], 2)
	if err != OK:
		peer = null
		failed.emit("Error de conexión: %s" % error_string(err))
		return err
	_new_mp()
	mp.multiplayer_peer = peer
	code = "%s:%d" % [a[0], a[1]]
	_joining = true
	_join_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	return OK


## Closes the connection/room without emitting `closed` (the caller is the one leaving).
func leave() -> void:
	if peer != null:
		# tell the other ends now (ENet would otherwise only notice by timeout)
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			var ids: Array = [1] if role == "client" else conns.values() + _kick.keys()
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
		leave()
		if what == "closed":
			closed.emit()
		else:
			failed.emit("No se pudo conectar. Revisa el código.")
		return
	var now := Time.get_ticks_msec()
	for pid in _kick.keys():
		if now >= _kick[pid]:
			_kick.erase(pid)
			if peer != null:
				peer.disconnect_peer(pid)
	if _joining and now > _join_deadline:
		_joining = false
		leave()
		failed.emit("No se pudo conectar. Revisa el código.")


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
	mp.send_bytes(Protocol.pack(m), pid,
		MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED if un else MultiplayerPeer.TRANSFER_MODE_RELIABLE,
		CH_STATE if un else CH_RELIABLE)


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
	connected.emit()


func _on_failed() -> void:
	_joining = false
	_pending = "failed"


func _on_server_disconnected() -> void:
	_pending = "closed" if role == "client" else "failed"


func _on_packet(pid: int, bytes: PackedByteArray) -> void:
	var m := Protocol.unpack(bytes)
	if m.is_empty():
		return
	var from := "host"
	if role == "host":
		from = "p%d" % pid
		if not conns.has(from):
			return # a kicked (room full) peer
	received.emit(m, from)
