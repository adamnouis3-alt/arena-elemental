## Salas guardadas (no está en mundo.html). Lista de {name, addr} en user://salas.json: las que el jugador
## guarda a mano y las que se añaden solas al unirse con éxito (la última arriba). Máximo 12.
extends RefCounted

const PATH := "user://salas.json"
const MAX := 12

var path := PATH
var list: Array = []


static func norm_addr(addr: String) -> String:
	var a := addr.strip_edges()
	if a != "" and not a.contains(":"):
		a += ":24680"
	return a


func load_list() -> void:
	list = []
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Array):
		return
	for it in d:
		if it is Dictionary and String(it.get("addr", "")) != "":
			list.append({"name": String(it.get("name", "")).substr(0, 32), "addr": String(it.addr).substr(0, 64)})
	while list.size() > MAX:
		list.pop_back()


func save_list() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(list))
	return true


## Adds or moves to the top. An empty name keeps the old one (or uses the address).
func add(addr: String, name: String = "") -> void:
	var a := norm_addr(addr)
	if a == "":
		return
	var old_name := ""
	for i in range(list.size() - 1, -1, -1):
		if list[i].addr == a:
			old_name = list[i].name
			list.remove_at(i)
	var n := name.strip_edges()
	if n == "":
		n = old_name if old_name != "" else a
	list.push_front({"name": n.substr(0, 32), "addr": a})
	while list.size() > MAX:
		list.pop_back()


func remove(addr: String) -> void:
	var a := norm_addr(addr)
	for i in range(list.size() - 1, -1, -1):
		if list[i].addr == a:
			list.remove_at(i)
