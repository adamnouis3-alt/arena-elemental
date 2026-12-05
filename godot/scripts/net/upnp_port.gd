## Opens the room's UDP port on the host's home router with UPnP (not in the reference; user request: friends far
## away could not join a room without Tailscale or router settings). Godot's built-in UPNP class asks the router
## (Internet Gateway Device) to forward `port` to this PC and returns the router's public address, so the host
## gets an Internet code "public_ip:port" to paste to friends.
##
## open(port) runs discovery + mapping on a Thread (discover() blocks ~2 s) and emits `done(result)` on the main
## thread: {ok: bool, code: "ip:port" or "", ip, port, why: "" | "no_router" | "refused" | "no_ip" | "cgnat"}.
## close() removes the mapping (on leaving the room and when the node leaves the tree). A router without UPnP,
## a carrier-grade NAT (public address 100.64/10 or private) or a mapping refusal → ok false and a reason that
## message(result) turns into Spanish advice (Tailscale / open the port by hand).
extends Node

signal done(result: Dictionary)

const DESC := "Arena Elemental"
const DISCOVER_MS := 2000

var _thread: Thread
var _upnp: UPNP
var _port := 0
var mapped := false
var last := {}


## "" (not an IPv4 address), "private", "cgnat" or "public".
static func classify(ip: String) -> String:
	var p := ip.strip_edges().split(".")
	if p.size() != 4:
		return ""
	for x in p:
		if not x.is_valid_int() or int(x) < 0 or int(x) > 255:
			return ""
	var a := int(p[0])
	var b := int(p[1])
	if a == 10 or a == 127 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) or (a == 169 and b == 254) or a == 0:
		return "private"
	if a == 100 and b >= 64 and b <= 127:
		return "cgnat"
	return "public"


## Result dictionary from the router's answers (pure, used by the thread and by tests).
static func result_for(discover_ok: bool, gateway_ok: bool, map_ok: bool, ext_ip: String, port: int) -> Dictionary:
	var r := {"ok": false, "code": "", "ip": ext_ip, "port": port, "why": ""}
	if not discover_ok or not gateway_ok:
		r.why = "no_router"
	elif not map_ok:
		r.why = "refused"
	else:
		match classify(ext_ip):
			"public":
				r.ok = true
				r.code = "%s:%d" % [ext_ip, port]
			"":
				r.why = "no_ip"
			_:
				r.why = "cgnat"
	return r


## Spanish line for the menu.
static func message(r: Dictionary) -> String:
	if r.get("ok", false):
		return "Puerto abierto en tu router: tus amigos de fuera pueden unirse con este código."
	match String(r.get("why", "")):
		"no_router":
			return "Tu router no permite abrir el puerto solo (UPnP desactivado). Activa UPnP en el router o usad Tailscale."
		"refused":
			return "El router no dejó abrir el puerto. Ábrelo a mano (UDP %d) o usad Tailscale." % int(r.get("port", 0))
		"cgnat":
			return "Tu compañía de Internet comparte tu IP (CGNAT): no se puede abrir el puerto. Usad Tailscale."
	return "No se pudo averiguar tu dirección de Internet. Usad Tailscale o abre el puerto a mano."


func open(port: int) -> void:
	if _thread != null:
		return
	_port = port
	_thread = Thread.new()
	_thread.start(_work.bind(port))


func busy() -> bool:
	return _thread != null


func _work(port: int) -> void:
	var u := UPNP.new()
	var disc := u.discover(DISCOVER_MS, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS
	var gw := u.get_gateway()
	var gw_ok := disc and gw != null and gw.is_valid_gateway()
	var map_ok := false
	var ext := ""
	if gw_ok:
		map_ok = u.add_port_mapping(port, port, DESC, "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
		ext = u.query_external_address()
	_finish.call_deferred(u if map_ok else null, result_for(disc, gw_ok, map_ok, ext, port))


func _finish(u: UPNP, r: Dictionary) -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_upnp = u
	mapped = u != null
	last = r
	done.emit(r)


## Removes the port mapping (blocking call kept short: the router answers in a few ms).
func close() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if mapped and _upnp != null:
		_upnp.delete_port_mapping(_port, "UDP")
	mapped = false
	_upnp = null
	last = {}


func _exit_tree() -> void:
	close()
