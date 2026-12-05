## Reference data tables (MOB, TAME, MOUNT, WPN, ITEMS, RARS, ATK, RECIPES, PIECES, QUESTS...).
## Source: data/reference_tables.json, written by tools/extract_reference.mjs which evaluates the
## table literals VERBATIM from reference/mundo.html. Do not hand-edit the JSON; re-run the tool.
extends RefCounted

const PATH := "res://data/reference_tables.json"

static var _t: Dictionary = {}


static func tables() -> Dictionary:
	if _t.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f == null:
			push_error("ref_data: cannot open " + PATH)
			return {}
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("ref_data: bad JSON in " + PATH)
			return {}
		_t = parsed
		# añadidos posteriores a la referencia (moneda, comercio): civ_data.gd, sin tocar el JSON generado
		load("res://scripts/data/civ_data.gd").install(_t)
	return _t


static func t(name: String):
	return tables().get(name)


static func mob(kind: String) -> Dictionary:
	return tables().MOB.get(kind, {})


static func tame(kind: String) -> Dictionary:
	return tables().TAME.get(kind, {})


static func mount(kind: String) -> Dictionary:
	return tables().MOUNT.get(kind, {})


static func wpn(id: String) -> Dictionary:
	return tables().WPN.get(id, {})


static func item_name(id: String) -> String:
	return tables().ITEMS.get(id, {}).get("n", id)
