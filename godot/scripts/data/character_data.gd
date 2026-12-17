## Personajes jugables y datos del futuro creador de personajes (solo datos y validación: nada se dibuja aquí).
##
## · Plantel (`roster`): los personajes que se pueden elegir hoy. Salen de ElfSkin.SKINS (héroe y el elfo con sus
##   tres armaduras), así que la elección sigue guardándose en user://aspecto.cfg con ElfSkin.set_choice y F6, el
##   selector de Opciones y la pantalla «Personajes» van siempre a la par.
## · Creador (`OPTIONS`, `blank`, `validate`): razas, géneros, rostro, peinado y color de pelo, ojos, piel,
##   complexión y ropa inicial. Aún no hay editor: la estructura está lista para él y para varias ranuras.
## · Ranuras (`SLOTS`, `load_slots`, `save_slot`): user://personajes.cfg, un JSON validado por ranura. Cada personaje
##   creado guardará ahí su apariencia; el progreso del mundo sigue en mundo-save-v2.json (no cambia).
## Nada de esto toca estadísticas, mecánicas ni el cooperativo: hoy solo cambia el aspecto local.
extends RefCounted

const ElfSkin := preload("res://scripts/game/elf_skin.gd")

const CFG := "user://personajes.cfg"
const SLOTS := 4 # ranuras de personajes creados
const VERSION := 1

## Lo que el plantel añade a cada aspecto de ElfSkin (nombre y clave vienen de allí): raza, título, texto y color.
## `rig`: con qué cuerpo se dibuja (hero_model.gd o elf_skin.gd) y qué juego de animaciones usa (anim_set.gd).
const PRESETS := {
	"": {"race": "humano", "title": "Viajero de la Colina", "accent": Color("#c8463e"), "rig": "hero",
		"desc": "Un aventurero de las tierras bajas, ágil y sin ataduras. Corre como un ninja y pelea con lo que encuentre."},
	"negro": {"race": "elfo", "title": "Centinela del Crepúsculo", "accent": Color("#8f7bd6"), "rig": "elf",
		"desc": "Guerrero elfo de armadura de plata ennegrecida. Vigila las lindes del bosque cuando cae la noche."},
	"oro": {"race": "elfo", "title": "Guardián del Bosque Dorado", "accent": Color("#d4b77d"), "rig": "elf",
		"desc": "Guerrero elfo de verde y oro, heredero de los antiguos guardianes. Elegante y letal con la espada de cisne."},
	"plata": {"race": "elfo", "title": "Espada de Plata", "accent": Color("#9fc6d8"), "rig": "elf",
		"desc": "Guerrero elfo de verde y plata. Rápido, sereno y fiel a su juramento."},
	"elfa": {"race": "elfo", "title": "Guardiana de las Hojas", "accent": Color("#c9b36a"), "rig": "elf",
		"desc": "Guerrera elfa de plata con hojas doradas y espada élfica. Ligera, certera y silenciosa como el bosque."},
}

## Opciones del creador. Cada lista es de [clave, nombre visible]; la primera es la de por defecto.
## `races`: `rig` indica qué cuerpo existe ya ("" = aún sin modelo: el creador la mostrará bloqueada).
const RACES := [
	{"k": "humano", "n": "Humano", "rig": "hero"},
	{"k": "elfo", "n": "Elfo", "rig": "elf"},
	{"k": "elfo_oscuro", "n": "Elfo oscuro", "rig": ""},
	{"k": "enano", "n": "Enano", "rig": ""},
	{"k": "orco", "n": "Orco", "rig": ""},
]
const OPTIONS := {
	"gender": [["m", "Masculino"], ["f", "Femenino"]],
	"face": [["f0", "Sereno"], ["f1", "Decidido"], ["f2", "Afilado"], ["f3", "Juvenil"], ["f4", "Curtido"]],
	"hair": [["corto", "Corto"], ["largo", "Largo"], ["coleta", "Coleta alta"], ["trenza", "Trenza"],
		["punta", "En punta"], ["rapado", "Rapado"]],
	"hair_col": [["#d9d9e0", "Plata"], ["#e6c77a", "Rubio"], ["#1d1a22", "Negro"], ["#6b3f26", "Castaño"],
		["#b4532a", "Cobre"], ["#5d4bb0", "Violeta"]],
	"eyes": [["#6fb7ff", "Azul"], ["#6ad08a", "Verde"], ["#c48a3c", "Ámbar"], ["#b04dff", "Violeta"], ["#d63a3a", "Carmesí"]],
	"skin": [["#f3d7c0", "Clara"], ["#e2b896", "Dorada"], ["#c08a64", "Morena"], ["#8a5a3e", "Oscura"], ["#cfd6e8", "Pálida"]],
	"build": [["esbelto", "Esbelto"], ["atletico", "Atlético"], ["robusto", "Robusto"]],
	"outfit": [["viajero", "Ropa de viajero"], ["cuero", "Armadura de cuero"], ["tunica", "Túnica arcana"]],
}


## Plantel de hoy, en el orden de ElfSkin.SKINS: [{id, skin, name, race, race_name, title, desc, accent, rig, locked}].
## `locked` = falta el modelo del elfo (export sin assets): esas tarjetas se ven pero no se eligen.
static func roster() -> Array:
	var out := []
	for k in ElfSkin.SKINS:
		var p: Dictionary = PRESETS.get(k, PRESETS[""])
		out.append({"id": "preset:" + String(k), "skin": String(k), "name": String(ElfSkin.NAMES[k]),
			"race": p.race, "race_name": race_name(p.race), "title": p.title, "desc": p.desc, "accent": p.accent,
			"rig": p.rig, "locked": String(k) != "" and not ElfSkin.available()})
	return out


## Índice en roster() del personaje elegido ahora (ElfSkin.choice()).
static func selected_index() -> int:
	return maxi(0, ElfSkin.SKINS.find(ElfSkin.choice()))


## Elige un personaje del plantel (lo guarda en user://aspecto.cfg salvo persist = false). Devuelve si cambió algo.
static func select(entry: Dictionary, persist := true) -> bool:
	if bool(entry.get("locked", false)):
		return false
	var s := String(entry.get("skin", ""))
	if not ElfSkin.SKINS.has(s):
		return false
	ElfSkin.set_choice(s, persist)
	return true


static func race_name(k: String) -> String:
	for r in RACES:
		if r.k == k:
			return r.n
	return "Desconocida"


## Personaje nuevo con todo por defecto (lo que el creador rellenará).
static func blank(nm := "") -> Dictionary:
	var d := {"v": VERSION, "name": nm, "race": RACES[0].k, "lvl": 1, "created": 0}
	for k in OPTIONS:
		d[k] = OPTIONS[k][0][0]
	return d


## Limpia un personaje leído de disco o de la red: claves conocidas, valores de las listas, nombre corto.
static func validate(src) -> Dictionary:
	var d := blank()
	if not (src is Dictionary):
		return d
	var nm = src.get("name", "")
	d.name = (String(nm) if nm is String else "").strip_edges().left(14)
	var rc = src.get("race", "")
	for r in RACES:
		if rc is String and r.k == rc:
			d.race = rc
	for k in OPTIONS:
		var v = src.get(k)
		for o in OPTIONS[k]:
			if v is String and o[0] == v:
				d[k] = v
	var lv = src.get("lvl", 1)
	d.lvl = clampi(int(lv) if (lv is int or lv is float) else 1, 1, 200)
	var c = src.get("created", 0)
	d.created = int(c) if (c is int or c is float) else 0
	return d


## ¿Tiene ya cuerpo esta raza? (las demás se ven bloqueadas en el creador)
static func race_ready(k: String) -> bool:
	for r in RACES:
		if r.k == k:
			return String(r.rig) != ""
	return false


## Ranuras: Array de SLOTS elementos, cada uno null (vacía) o un personaje validado.
static func load_slots(path := CFG) -> Array:
	var out := []
	out.resize(SLOTS)
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return out
	for i in SLOTS:
		var raw = c.get_value("ranuras", "r%d" % i, "")
		if raw is String and raw != "":
			var j = JSON.parse_string(raw)
			if j is Dictionary:
				out[i] = validate(j)
	return out


static func save_slot(i: int, d, path := CFG) -> bool:
	if i < 0 or i >= SLOTS:
		return false
	var c := ConfigFile.new()
	c.load(path)
	c.set_value("ranuras", "r%d" % i, JSON.stringify(validate(d)) if d is Dictionary else "")
	return c.save(path) == OK


## Primera ranura libre (-1 si están todas ocupadas).
static func free_slot(slots: Array) -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1
