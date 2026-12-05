## Partidas abiertas en la red de casa (no está en mundo.html: allí las salas son códigos de PeerJS).
## El anfitrión anuncia su sala cada segundo por difusión UDP (puerto 24681); la pantalla de inicio
## escucha en ese puerto y lista las salas vistas en los últimos 4 s. La dirección para unirse es la del
## remitente del paquete (la IP real del anfitrión en la red), más el puerto de juego que anuncia.
## Solo funciona en la misma red local; por Internet se usan las salas guardadas (saved_rooms.gd).
extends Node

const PORT := 24681
const MAGIC := "arena-elemental"
const EVERY := 1.0
const TTL_MS := 4000

var announce_info: Callable # host: () -> {name, port, n, max, v}; empty Callable = not announcing
var announce_to := "255.255.255.255"
var announce_port := PORT
var _tx: PacketPeerUDP
var _rx: PacketPeerUDP
var _t := 0.0
var found := {} # "ip:port" -> {name, ip, port, n, max, v, seen}
var listening := false


static func pack(info: Dictionary) -> PackedByteArray:
	var d := info.duplicate()
	d["g"] = MAGIC
	return JSON.stringify(d).to_utf8_buffer()


## Returns the room from one packet, or {} if it is not ours / malformed.
static func unpack(bytes: PackedByteArray, from_ip: String) -> Dictionary:
	if bytes.size() > 512:
		return {}
	var d = JSON.parse_string(bytes.get_string_from_utf8())
	if not (d is Dictionary) or d.get("g") != MAGIC:
		return {}
	var port := int(d.get("port", 0))
	if port <= 0 or port > 65535 or from_ip == "":
		return {}
	return {
		"name": String(d.get("name", "Mundo")).substr(0, 32),
		"ip": from_ip,
		"port": port,
		"n": clampi(int(d.get("n", 1)), 0, 99),
		"max": clampi(int(d.get("max", 4)), 1, 99),
		"v": String(d.get("v", "")).substr(0, 16),
	}


func start_listening() -> bool:
	if listening:
		return true
	_rx = PacketPeerUDP.new()
	if _rx.bind(PORT) != OK:
		_rx = null
		return false
	listening = true
	return true


func stop_listening() -> void:
	if _rx != null:
		_rx.close()
	_rx = null
	listening = false
	found.clear()


func start_announcing(info: Callable) -> void:
	announce_info = info
	if _tx == null:
		_tx = PacketPeerUDP.new()
		_tx.set_broadcast_enabled(true)
	_t = 0.0


func stop_announcing() -> void:
	announce_info = Callable()
	if _tx != null:
		_tx.close()
	_tx = null


## Rooms seen recently, newest name order.
func rooms() -> Array:
	var now := Time.get_ticks_msec()
	var out := []
	for k in found.keys():
		if now - int(found[k].seen) > TTL_MS:
			found.erase(k)
		else:
			out.append(found[k])
	out.sort_custom(func(a, b): return String(a.name) < String(b.name))
	return out


func poll(dt: float) -> void:
	if _rx != null:
		while _rx.get_available_packet_count() > 0:
			var b := _rx.get_packet()
			var r := unpack(b, _rx.get_packet_ip())
			if not r.is_empty():
				r["seen"] = Time.get_ticks_msec()
				found["%s:%d" % [r.ip, r.port]] = r
	if _tx != null and announce_info.is_valid():
		_t -= dt
		if _t <= 0.0:
			_t = EVERY
			var info: Dictionary = announce_info.call()
			if not info.is_empty():
				_tx.set_dest_address(announce_to, announce_port)
				_tx.put_packet(pack(info))


func _process(dt: float) -> void:
	poll(dt)


func _exit_tree() -> void:
	stop_listening()
	stop_announcing()
