## Arranque con actualización automática (no está en mundo.html).
## Si update_check.gd descargó un paquete más nuevo (user://update/game.pck), se carga encima del juego
## incluido en el ejecutable (load_resource_pack con reemplazo) y luego se abre scenes/main.tscn.
## Protección: antes de cargar el paquete se deja la marca user://update/booting; el menú la borra al
## aparecer (update_check.gd mark_boot_ok). Si al arrancar la marca sigue ahí, el paquete anterior no
## llegó al menú: se descarta y se arranca la versión incluida.
## Este script no precarga otros scripts a propósito: lo que se cargue antes del paquete quedaría en
## caché con la versión vieja.
extends Node

const DIR := "user://update"
const PACK := "user://update/game.pck"
const META := "user://update/version.json"
const FLAG := "user://update/booting"
const MAIN := "res://scenes/main.tscn"

var decision := ""


static func parse(v: String) -> Array:
	var t := v.strip_edges().trim_prefix("godot-v").trim_prefix("v")
	var p := t.split(".")
	if p.size() < 2 or p.size() > 3:
		return []
	var out := []
	for s in p:
		if not s.is_valid_int():
			return []
		out.append(int(s))
	while out.size() < 3:
		out.append(0)
	return out


static func newer(a: String, b: String) -> bool:
	var x := parse(a)
	var y := parse(b)
	if x.is_empty() or y.is_empty():
		return false
	for i in 3:
		if x[i] != y[i]:
			return x[i] > y[i]
	return false


static func engine_tag() -> String:
	var e := Engine.get_version_info()
	return "%d.%d.%d" % [e.major, e.minor, e.patch]


## "load" (use the downloaded pack), "discard" (delete it), or "none"
static func decide(pack_exists: bool, meta: Dictionary, builtin: String, flag_exists: bool, engine: String) -> String:
	if not pack_exists:
		return "none"
	if flag_exists:
		return "discard" # last start with this pack never reached the menu
	if String(meta.get("engine", "")) != engine:
		return "discard" # pack built for another engine version
	if not newer(String(meta.get("v", "")), builtin):
		return "discard" # the installed game is already as new (manual download)
	return "load"


static func read_builtin_version() -> String:
	if FileAccess.file_exists("res://version.txt"):
		return FileAccess.get_file_as_string("res://version.txt").strip_edges()
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


static func read_meta() -> Dictionary:
	if not FileAccess.file_exists(META):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(META))
	return d if d is Dictionary else {}


static func discard() -> void:
	for f in [PACK, META, FLAG, PACK + ".part"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--valle"):
		decision="valle-local"
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	decision = decide(FileAccess.file_exists(PACK), read_meta(), read_builtin_version(), FileAccess.file_exists(FLAG), engine_tag())
	if decision == "load":
		var f := FileAccess.open(FLAG, FileAccess.WRITE)
		if f != null:
			f.store_string(str(Time.get_unix_time_from_system()))
			f = null
		if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(PACK), true):
			discard()
			decision = "discard"
	elif decision == "discard":
		discard()
	get_tree().change_scene_to_file.call_deferred(MAIN)
