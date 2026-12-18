## Plantas (pisos) del mundo: una torre de mundos apilados, con un gólem titán abajo del todo que los sostiene.
## Cada planta es un mapa entero con su semilla, su terreno (terrain.gd lo elige con Terrain.planta) y su
## partida guardada. En el centro de cada una, sobre el círculo de runas del santuario, hay un gólem de
## piedra que no se mueve: con [E] te lleva a la planta siguiente (o, en la última, de vuelta a la 1).
## Al viajar se guarda la planta de la que sales, el jugador (nivel, inventario, equipo…) pasa a la partida de
## la otra y la escena se vuelve a cargar con la planta nueva (main.gd).
## Lo del mundo (construcciones, cofres, mazmorras, guerras…) se queda en la partida de cada planta.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

## n: nombre que ve el jugador · seed: semilla del mundo · lvl: niveles que suman sus criaturas (mobs.gd zone_lvl)
const LIST := {
	1: {"n": "Planta 1 · Tierras del Santuario", "seed": 20261204, "lvl": 0},
	2: {"n": "Planta 2 · Isla de los Cuatro Clanes", "seed": 20270202, "lvl": 20},
}
const TOP := 2
const CUR_PATH := "user://planta-actual.txt"
const SAVE_1 := "user://mundo-save-v2.json" # la de siempre: la planta 1 no cambia de archivo
## Gólem del portal: centro del círculo de runas del santuario (world_props.gd), en todas las plantas
const GOLEM := Vector2(0, 0)
## En la planta 1 el centro es el monumento de la plaza de inicio (town.gd MON_R): el gólem queda al norte, en la plaza.
const GOLEM_P1 := Vector2(0, -24)


static func golem_at(p: int = -1) -> Vector2:
	var q := cur() if p < 0 else p
	if q == 1 and valley_on() and VALLEY_GATE.enabled():
		return VALLEY_GATE.SITE
	return GOLEM_P1 if q == 1 else GOLEM


const VALLEY_GATE := preload("res://landscape/valley_portal.gd") # La Puerta del Valle (planta 1 con el valle)
## ¿La planta 1 es el Valle de la Puerta? Dentro de la planta 1 lo dice Terrain.valley; desde otra planta (para saber
## dónde llegar) se repite la regla de main.gd _valley_default.
static func valley_on() -> bool:
	if Terrain.planta == 1:
		return Terrain.valley
	var a := OS.get_cmdline_user_args()
	if a.has("--sin-valle"):
		return false
	return DisplayServer.get_name() != "headless" or a.has("--valle") or a.has("--entrar-valle") or a.has("--captura-valle")


const GOLEM_R := 1.7 # colisión
const USE_R := 5.0 # distancia para usarlo
## Lo que viaja contigo de una planta a otra (el resto es del mundo de cada planta)
const CARRY := ["inv", "hp", "mp", "food", "water", "dayT", "lvl", "xp", "pets", "bonus", "eq", "q", "hand", "kit", "fus", "sk", "at", "cls", "spl", "nuc", "rec"]

## Planta a la que se llega al recargar la escena tras usar el gólem (main.gd la lee y salta el menú)
static var arriving := 0


static func valid(p) -> bool:
	return (typeof(p) == TYPE_INT or typeof(p) == TYPE_FLOAT) and LIST.has(int(p))


static func cur() -> int:
	return Terrain.planta


static func info(p: int = -1) -> Dictionary:
	return LIST.get(cur() if p < 0 else p, LIST[1])


static func seed_of(p: int) -> int:
	return int(info(p).seed)


static func name_of(p: int = -1) -> String:
	return String(info(p).n)


static func save_path(p: int = -1) -> String:
	var q := cur() if p < 0 else p
	return SAVE_1 if q == 1 else "user://mundo-save-v2-planta%d.json" % q


## Planta de una partida a partir de su archivo (save_path al revés).
static func _to_planta(path: String) -> int:
	for q in LIST:
		if save_path(int(q)) == path:
			return int(q)
	return 1


## A dónde lleva el gólem desde la planta p: la siguiente; desde la última, la 1.
static func next_of(p: int) -> int:
	return p + 1 if p < TOP else 1


## Planta guardada al cerrar el juego (1 si no hay o no es válida).
static func read_current() -> int:
	if not FileAccess.file_exists(CUR_PATH):
		return 1
	var s := FileAccess.get_file_as_string(CUR_PATH).strip_edges()
	return int(s) if s.is_valid_int() and LIST.has(int(s)) else 1


static func write_current(p: int) -> void:
	var f := FileAccess.open(CUR_PATH, FileAccess.WRITE)
	if f:
		f.store_string(str(p))


## Fija la planta antes de generar nada (terreno, mundo). Sin efecto si no existe.
static func set_current(p: int) -> void:
	if LIST.has(p):
		Terrain.planta = p


## Coloca el gólem del portal (colisión) en el mundo ya generado. Sin tiradas de w.rnd.
static func place(w) -> void:
	var gp := golem_at()
	var y := Terrain.ground(gp.x, gp.y)
	if cur() == 1 and Terrain.valley: # La Puerta: choques de pilares y menhires y suelo del estrado
		if not VALLEY_GATE.enabled(): return # --sin-puerta: el valle sin portal, como antes
		VALLEY_GATE.place(w)
		y = VALLEY_GATE.base_y() + VALLEY_GATE.DAIS_TOP
	else:
		w.cols.add_col_h(gp.x, gp.y, GOLEM_R, 6.5)
	w.set_meta("portal_golem", {"x": gp.x, "z": gp.y, "y": y, "to": next_of(cur())})


static func golem(w) -> Dictionary:
	return w.get_meta("portal_golem", {}) if w != null else {}


static func near_golem(w) -> bool:
	var G := golem(w)
	if G.is_empty():
		return false
	var P = w.P
	return JS.hypot(P.pos.x - float(G.x), P.pos.z - float(G.z)) < USE_R and absf(P.pos.y - float(G.y)) < 4.0 and P.dead <= 0


static func prompt(w) -> String:
	if not near_golem(w):
		return ""
	var to := next_of(cur())
	var verb := "Subir" if to > cur() else "Bajar"
	return "[E] Teletransporte: %s a la %s" % [verb.to_lower(), name_of(to)]


## [E] junto al gólem: pide el viaje (main.gd lo hace al final del frame). true si lo ha pedido.
static func use(w) -> bool:
	if not near_golem(w):
		return false
	if w.P.mount != null:
		w.msg("Bájate de tu montura para usar el portal")
		return true
	var Coop = load("res://scripts/net/coop.gd")
	if Coop.is_online(w):
		w.msg("En una sala cooperativa todavía no se puede cambiar de planta")
		return true
	var to := next_of(cur())
	w.set_meta("travel_to", to)
	w.msg(("La Puerta se abre… " if cur() == 1 and Terrain.valley else "El gólem despierta… ") + name_of(to))
	w.fx({"k": "burst", "p": w.P.pos + Vector3(0, 1, 0), "c": "#9ad8ff"})
	return true


## Lleva al jugador de una partida a otra: copia los campos de CARRY desde `from` (lo que acaba de guardar
## la planta de salida) a la partida de la planta de llegada, sin tocar su mundo. Devuelve el diccionario
## escrito. Al llegar, la posición es la del gólem de esa planta.
static func carry(from: Dictionary, to_path: String) -> Dictionary:
	var dst = null
	if FileAccess.file_exists(to_path):
		dst = JSON.parse_string(FileAccess.get_file_as_string(to_path))
	if typeof(dst) != TYPE_DICTIONARY:
		dst = {}
	for k in CARRY:
		if from.has(k):
			dst[k] = from[k]
	var gp := golem_at(_to_planta(to_path))
	var ahead := Vector2(0, 8)
	if _to_planta(to_path) == 1 and valley_on() and VALLEY_GATE.enabled(): # delante de La Puerta, fuera del estrado (SaveGame ajusta la altura)
		ahead = Vector2(sin(VALLEY_GATE.YAW), cos(VALLEY_GATE.YAW)) * (VALLEY_GATE.DAIS_R + 2.5)
	dst.pos = [gp.x + ahead.x, Terrain.PLAZA_Y, gp.y + ahead.y]
	var f := FileAccess.open(to_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(dst))
		f.close()
	return dst
