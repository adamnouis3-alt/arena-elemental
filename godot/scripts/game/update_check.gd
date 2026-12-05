## Aviso de nueva versión (no está en mundo.html: la versión de navegador siempre es la última).
## Al abrir el juego pregunta a GitHub cuál es la última release ("godot-vX.Y.Z") y, si es más nueva que
## application/config/version, emite `update_available(version, url)`. La pantalla de inicio muestra
## entonces "Nueva versión disponible" con un botón que abre la página de descarga. No descarga nada
## por su cuenta ni envía datos del jugador: solo una petición GET pública.
extends Node

signal update_available(version: String, url: String) # no update pack for this engine: manual download
signal update_downloading(version: String)
signal update_ready(version: String) # pack downloaded to user://update: applied on the next start (boot.gd)

const API := "https://api.github.com/repos/adamnouis3-alt/arena-elemental/releases/latest"
const PAGE := "https://github.com/adamnouis3-alt/arena-elemental/releases/latest"
const TAG_PREFIX := "godot-v"

const PACK_PREFIX := "ArenaElemental-update-" # release asset: ArenaElemental-update-<engine x.y.z>.pck
const Boot := preload("res://scripts/boot/boot.gd")

var http: HTTPRequest
var dl: HTTPRequest
var auto_download := true
var _pending := {}


## Version of the running game: res://version.txt (a loaded update pack replaces it).
static func current_version() -> String:
	return Boot.read_builtin_version()


## The update pack asset for this engine in a release JSON, or {} (old releases have none).
static func pack_asset(release: Dictionary, engine: String) -> Dictionary:
	for a in release.get("assets", []):
		if a is Dictionary and String(a.get("name", "")) == PACK_PREFIX + engine + ".pck":
			return a
	return {}


## Menu reached: the running pack (if any) works, so clear boot.gd's crash guard.
static func mark_boot_ok() -> void:
	if FileAccess.file_exists(Boot.FLAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Boot.FLAG))


## A pack already downloaded for `version` (waiting for a restart)?
static func pack_ready_for(version: String) -> bool:
	var m := Boot.read_meta()
	return FileAccess.file_exists(Boot.PACK) and String(m.get("v", "")) == version and String(m.get("engine", "")) == Boot.engine_tag()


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
	var txt := body.get_string_from_utf8()
	var r := check_response(txt, current_version())
	if r.is_empty():
		return
	var a := pack_asset(JSON.parse_string(txt), Boot.engine_tag()) if auto_download else {}
	if a.is_empty():
		update_available.emit(r.version, r.url)
		return
	if pack_ready_for(r.version):
		update_ready.emit(r.version)
		return
	_download(r, String(a.get("browser_download_url", "")))


func _download(r: Dictionary, url: String) -> void:
	if url == "" or dl != null:
		update_available.emit(r.version, r.url)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Boot.DIR))
	_pending = r
	dl = HTTPRequest.new()
	dl.timeout = 600.0
	dl.download_file = Boot.PACK + ".part"
	add_child(dl)
	dl.request_completed.connect(_on_pack)
	if dl.request(url, PackedStringArray(["User-Agent: ArenaElemental-Godot"])) != OK:
		dl.queue_free()
		dl = null
		update_available.emit(r.version, r.url)
		return
	update_downloading.emit(r.version)


func _on_pack(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	dl.queue_free()
	dl = null
	var part := ProjectSettings.globalize_path(Boot.PACK + ".part")
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(Boot.PACK + ".part"):
		if FileAccess.file_exists(Boot.PACK + ".part"):
			DirAccess.remove_absolute(part)
		update_available.emit(_pending.version, _pending.url) # fall back to the manual download
		return
	install_pack(part, String(_pending.version))
	update_ready.emit(_pending.version)


## Moves a downloaded pack into place and records its version (used by boot.gd on the next start).
static func install_pack(part_abs: String, version: String) -> void:
	var dst := ProjectSettings.globalize_path(Boot.PACK)
	if FileAccess.file_exists(Boot.PACK):
		DirAccess.remove_absolute(dst)
	DirAccess.rename_absolute(part_abs, dst)
	var f := FileAccess.open(Boot.META, FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": version, "engine": Boot.engine_tag()}))
