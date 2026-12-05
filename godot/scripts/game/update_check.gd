## Aviso de nueva versión (no está en mundo.html: la versión de navegador siempre es la última).
## Al abrir el juego pregunta a GitHub cuál es la última release ("godot-vX.Y.Z") y, si es más nueva que
## application/config/version, emite `update_available(version, url)`. La pantalla de inicio muestra
## entonces "Nueva versión disponible" con un botón que abre la página de descarga. No descarga nada
## por su cuenta ni envía datos del jugador: solo una petición GET pública.
extends Node

signal update_available(version: String, url: String)

const API := "https://api.github.com/repos/adamnouis3-alt/arena-elemental/releases/latest"
const PAGE := "https://github.com/adamnouis3-alt/arena-elemental/releases/latest"
const TAG_PREFIX := "godot-v"

var http: HTTPRequest


static func current_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## "godot-v0.1.3" / "v0.1.3" / "0.1.3" → [0, 1, 3]; anything else → []
static func parse(tag: String) -> Array:
	var t := tag.strip_edges()
	if t.begins_with(TAG_PREFIX):
		t = t.substr(TAG_PREFIX.length())
	elif t.begins_with("v"):
		t = t.substr(1)
	var parts := t.split(".")
	if parts.size() < 2 or parts.size() > 3:
		return []
	var out := []
	for p in parts:
		if not p.is_valid_int():
			return []
		out.append(int(p))
	while out.size() < 3:
		out.append(0)
	return out


## true if `latest` is a higher version than `current`
static func is_newer(latest: String, current: String) -> bool:
	var a := parse(latest)
	var b := parse(current)
	if a.is_empty() or b.is_empty():
		return false
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


## Reads the GitHub "latest release" JSON. Returns {version, url} when it is newer than `current`, else {}.
static func check_response(body: String, current: String) -> Dictionary:
	var d = JSON.parse_string(body)
	if not (d is Dictionary):
		return {}
	var tag := String(d.get("tag_name", ""))
	if not tag.begins_with(TAG_PREFIX) or bool(d.get("draft", false)) or bool(d.get("prerelease", false)):
		return {}
	if not is_newer(tag, current):
		return {}
	return {"version": tag.substr(TAG_PREFIX.length()), "url": String(d.get("html_url", PAGE))}


func start() -> void:
	if http != null:
		return
	http = HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_done)
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: ArenaElemental-Godot"])
	if http.request(API, headers) != OK:
		http.queue_free()


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return # sin conexión o límite de GitHub: no se avisa, el juego sigue igual
	var r := check_response(body.get_string_from_utf8(), current_version())
	if not r.is_empty():
		update_available.emit(r.version, r.url)
