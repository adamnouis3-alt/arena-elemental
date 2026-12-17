## Reference data tables (MOB, TAME, MOUNT, WPN, ITEMS, RARS, ATK, RECIPES, PIECES, QUESTS...).
## Source: data/reference_tables.json, written by tools/extract_reference.mjs which evaluates the
## table literals VERBATIM from reference/mundo.html. Do not hand-edit the JSON; re-run the tool.
## EXCEPTIONS (hand-added, not produced by extract_reference.mjs — re-running it drops them):
##   - MOB orco / orco_jefe + KINDS[17..18] (Godot-only orc warbands, scripts/sim/orcs.gd);
##   - civilisations from the WIP site/mundo_razas_wip.html: the 24 MOB `<race>_<role>` entries appended at
##     the END of KINDS (network index), CIV, ITEMS.moneda and the 'moneda' drops of the gob_* kinds.
##     Re-add them with `node tools/extract_civs.mjs <mundo_razas_wip.html> --tables` (evaluates the WIP).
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
		# Dragón Negro (petición del usuario, no está en la referencia): segundo jefe volador con su propia
		# guarida (scripts/world/dragon_lair.gd). Se añade al FINAL de KINDS (índice de red).
		if not _t.MOB.has("dragon_negro"):
			_t.MOB["dragon_negro"] = {"n": "Dragón Negro", "hp": 2800, "col": "#ff2a3a", "cy": 1.8, "r": 2.8, "spd": 11,
				"dmg": 34, "cd": 2, "xp": 1200, "lvl": 12, "boss": 1, "trophy": "nucleo"}
			_t.KINDS.append("dragon_negro")
		# Oathless port (petición del usuario): humanos del Salón de la Colina y el caballo, al FINAL de KINDS
		load("res://scripts/data/oath_kinds.gd").install(_t)
		# mazmorras (petición del usuario): botín único de los jefes y el mapa del tesoro (dungeon_data.gd)
		load("res://scripts/data/dungeon_data.gd").install(_t)
		# armas a distancia (petición del usuario): Arco, Flechas y arrojadizas (projectiles.gd)
		load("res://scripts/data/ranged_data.gd").install(_t)
		# fauna (petición del usuario): oso más grande, wyvern más ligero, Dragón Negro enorme (wild_kinds.gd)
		load("res://scripts/data/wild_kinds.gd").install(_t)
		# equipo élfico (petición del usuario): espadas élficas y armadura de hojas de plata (elf_gear.gd)
		load("res://scripts/sim/elf_gear.gd").install(_t)
		# jinetes enanos (petición del usuario): Jabalí acorazado y Jinete enano al FINAL de KINDS (boar_kinds.gd)
		load("res://scripts/data/boar_kinds.gd").install(_t)
		# jinetes de la sombra (petición del usuario): corcel, jinete y heraldo al FINAL de KINDS (shadow_kinds.gd)
		load("res://scripts/data/shadow_kinds.gd").install(_t)
		# jinetes de lobo (petición del usuario): Lobo corrupto al FINAL de KINDS (wolf_kinds.gd)
		load("res://scripts/data/wolf_kinds.gd").install(_t)
		# Wyvern gris (petición del usuario), también al FINAL de KINDS (wyvern_kinds.gd)
		load("res://scripts/data/wyvern_kinds.gd").install(_t)
		# Zorro de nueve colas (petición del usuario), también al FINAL de KINDS (fox_kinds.gd)
		load("res://scripts/data/fox_kinds.gd").install(_t)
		# Caballero de la colina (petición del usuario), también al FINAL de KINDS (knight_kinds.gd)
		load("res://scripts/data/knight_kinds.gd").install(_t)
		# Ejército humano del Salón de la Colina: soldados y arqueros, tras todos los índices de red existentes.
		load("res://scripts/data/men_kinds.gd").install(_t)
		load("res://scripts/data/animal_taming.gd").install(_t)
		load("res://scripts/data/husbandry_data.gd").install(_t) # cubo, cuerda y leche (ganado del valle)
		load("res://scripts/data/weapon_tiers.gd").install(_t) # armas por rareza (Normal … Mítico)
		load("res://scripts/sim/flight.gd").install(_t) # Botas de levitación y Hechizo de vuelo (volar ya no es libre)
		load("res://scripts/sim/grimoire.gd").install(_t) # tomos de hechizos, núcleos de elemento y báculos por rareza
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


## CIV[race] (CIV.gob for goblins): the/da articles, lead name, orb/magic colours, role → kind map `k`.
static func civ(race: String) -> Dictionary:
	var c: Dictionary = tables().get("CIV", {})
	return c.get(race if race != "" else "gob", c.get("gob", {}))


## Race of a kind ("orco", "elfo", "delfo", "enano") or "" for goblins / wild creatures.
static func civ_of(kind: String) -> String:
	return String(mob(kind).get("civ", ""))
