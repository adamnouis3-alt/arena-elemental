## Perfiles de criatura (petición del usuario, no está en la referencia): una tabla de datos por especie que
## leen creature_roles.gd (papeles y emboscadas), afflictions.gd (derribo, inmovilización, sangrado,
## veneno, agarre) y wild_looks.gd (pelajes). Añadir una especie = añadir una entrada aquí.
##
##  roles: papel → peso. El papel sale al aparecer (spawn: w.r() del anfitrión; mk_mob suelto: "def").
##    "pack"        manada con alfa (wildlife.gd; solo lobos)
##    "solitary"    va solo; receloso: guarda las distancias y huye herido
##    "stalker"     acecha desde la maleza fuera de tu vista y se abalanza cuando te distraes
##    "ambusher"    espera escondido (matorral, árbol, enterrado, en grupo) y ataca por sorpresa al pasar
##    "territorial" defiende su sitio: avisa, carga si no te vas, no persigue lejos
##    "skittish"    presa: huye pronto, avisa a los suyos y salen en estampida
##  def: papel de un mk_mob sin papel (invocados, pruebas). hide: dónde se esconde al acechar ("bush",
##  "tree", "rock", "burrow" bajo la arena, "drop" colgado de un árbol, "group" en grupo entre matorrales).
##  pounce: distancia del salto. fx: efectos del ataque por sorpresa:
##    pin   [s, golpes de clic, mordisco ×daño cada BITE_T]  te tumba y te inmoviliza (forcejeo)
##    knock s                                               te tumba sin inmovilizar
##    grab  [s, golpes, altura]                             te agarra y te eleva (wyvern)
##    bleed [daño/s, s]   poison [daño/s, s]   back ×daño por la espalda
##  skins: [nombre, capa, marcas, dibujo]: colores que se pintan encima de la textura (alfa = cuánto la
##  cubren; 0 = la textura tal cual); dibujo 0 liso, 1 lomo, 2 rayas, 3 manchas, 4 vientre claro. size: el tamaño cambia con el nivel (y con él vida, daño y velocidad).
extends RefCounted

const PAT_PLAIN := 0
const PAT_SADDLE := 1
const PAT_STRIPES := 2
const PAT_SPOTS := 3
const PAT_BELLY := 4

const PROFILE := {
	"lobo": {
		"roles": {"pack": 0.6, "solitary": 0.25, "stalker": 0.15}, "def": "pack", "hide": "bush", "pounce": 9.0,
		"fx": {"pin": [3.5, 8, 0.6], "bleed": [2.5, 8.0]},
		"skins": [["gris", Color(0.6, 0.6, 0.62, 0.0), Color(0.22, 0.22, 0.24, 0.55), PAT_SADDLE], ["negro", Color(0.06, 0.06, 0.07, 0.82), Color(0.03, 0.03, 0.03, 0.85), PAT_PLAIN], ["blanco", Color(0.96, 0.96, 0.98, 0.55), Color(0.96, 0.96, 0.98, 0.55), PAT_PLAIN], ["rojizo", Color(0.56, 0.33, 0.2, 0.6), Color(0.92, 0.84, 0.72, 0.6), PAT_BELLY]],
		"size": true,
	},
	"oso": {
		"roles": {"territorial": 0.8, "ambusher": 0.2}, "def": "territorial", "hide": "bush", "pounce": 7.0,
		"fx": {"pin": [4.5, 10, 0.5], "bleed": [5.0, 10.0]},
		"skins": [["pardo", Color(0.36, 0.22, 0.12, 0.78), Color(0.2, 0.12, 0.06, 0.65), PAT_SADDLE], ["negro", Color(0.06, 0.05, 0.05, 0.85), Color(0.3, 0.2, 0.12, 0.6), PAT_BELLY], ["grizzly", Color(0.42, 0.3, 0.18, 0.75), Color(0.85, 0.78, 0.62, 0.6), PAT_SADDLE], ["pálido", Color(0.9, 0.86, 0.76, 0.45), Color(0.9, 0.86, 0.76, 0.45), PAT_PLAIN]],
		"size": true,
	},
	"ciervo": {
		"roles": {"skittish": 1.0}, "def": "skittish",
		"skins": [["rojizo", Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), PAT_PLAIN], ["pardo", Color(0.45, 0.36, 0.28, 0.5), Color(0.92, 0.88, 0.8, 0.6), PAT_BELLY], ["oscuro", Color(0.25, 0.18, 0.13, 0.6), Color(0.7, 0.6, 0.5, 0.5), PAT_BELLY], ["moteado", Color(0.6, 0.4, 0.22, 0.3), Color(0.98, 0.95, 0.9, 0.85), PAT_SPOTS]],
		"size": true,
	},
	"jabali": {
		"roles": {"territorial": 0.65, "ambusher": 0.35}, "def": "territorial", "hide": "bush", "pounce": 14.0, "charge": true,
		"fx": {"knock": 1.0, "bleed": [3.0, 4.0]},
		"skins": [["pardo", Color(0.4, 0.3, 0.2, 0.0), Color(0.18, 0.12, 0.08, 0.5), PAT_SADDLE], ["negro", Color(0.07, 0.06, 0.06, 0.78), Color(0.04, 0.04, 0.04, 0.8), PAT_PLAIN], ["rayado", Color(0.55, 0.42, 0.28, 0.45), Color(0.15, 0.1, 0.06, 0.7), PAT_STRIPES], ["gris", Color(0.45, 0.45, 0.45, 0.55), Color(0.2, 0.2, 0.2, 0.5), PAT_SADDLE]],
		"size": true,
	},
	"arana": {
		"roles": {"ambusher": 0.7, "solitary": 0.3}, "def": "ambusher", "hide": "drop", "pounce": 4.5,
		"fx": {"pin": [2.0, 6, 0.4], "poison": [3.0, 6.0]},
		"skins": [["negra", Color(0.05, 0.05, 0.06, 0.75), Color(0.75, 0.08, 0.06, 0.9), PAT_SPOTS], ["parda", Color(0.45, 0.32, 0.2, 0.65), Color(0.15, 0.1, 0.06, 0.7), PAT_STRIPES], ["roja", Color(0.7, 0.15, 0.1, 0.65), Color(0.05, 0.05, 0.05, 0.8), PAT_SPOTS], ["de cueva", Color(0.88, 0.86, 0.8, 0.6), Color(0.7, 0.68, 0.62, 0.6), PAT_PLAIN]],
		"size": true,
	},
	"escorpion": {
		"roles": {"ambusher": 0.6, "solitary": 0.4}, "def": "ambusher", "hide": "burrow", "pounce": 5.0,
		"fx": {"knock": 0.6, "poison": [4.0, 5.0]},
		"skins": [["arena", Color(0.85, 0.7, 0.45, 0.6), Color(0.5, 0.38, 0.22, 0.6), PAT_STRIPES], ["negro", Color(0.06, 0.06, 0.07, 0.75), Color(0.3, 0.22, 0.15, 0.4), PAT_PLAIN], ["rojo", Color(0.65, 0.18, 0.1, 0.65), Color(0.3, 0.08, 0.05, 0.7), PAT_STRIPES], ["verdoso", Color(0.35, 0.45, 0.25, 0.6), Color(0.15, 0.2, 0.1, 0.7), PAT_SPOTS]],
		"size": true,
	},
	"espectro": {
		"roles": {"solitary": 1.0}, "def": "solitary",
		"skins": [["violeta", Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), PAT_PLAIN], ["azulado", Color(0.4, 0.6, 1.0, 0.5), Color(0.4, 0.6, 1.0, 0.5), PAT_PLAIN], ["verdoso", Color(0.4, 1.0, 0.55, 0.5), Color(0.4, 1.0, 0.55, 0.5), PAT_PLAIN]],
		"size": true,
	},
	"wyvern": {
		"roles": {}, "def": "", "fx": {"grab": [1.8, 7, 5.0]},
	},
	"gob_exp": {
		"roles": {"ambusher": 0.5}, "def": "", "hide": "group", "pounce": 6.0, "fx": {"back": 2.0, "bleed": [2.0, 6.0]},
	},
	"orco_exp": {
		"roles": {"ambusher": 0.5}, "def": "", "hide": "group", "pounce": 6.0, "fx": {"back": 2.0, "bleed": [3.0, 6.0]},
	},
}

# ---- tamaño por nivel: los de nivel bajo, más pequeños; los de nivel alto (y los alfas), mucho mayores
const SIZE_MIN := 0.8 # nivel 1
const SIZE_MAX := 1.4 # nivel SIZE_LVL o más
const SIZE_LVL := 30
const SIZE_JITTER := 0.07 # ± por individuo


static func of(kind: String) -> Dictionary:
	return PROFILE.get(kind, {})


## Número estable en [0, 1) por individuo (mismo id → mismo valor en el anfitrión, los clientes y al cargar).
static func roll(id, salt: int) -> float:
	var h: int = (hash(str(id)) ^ (salt * 0x9E3779B1)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Factor de tamaño por nivel e individuo.
static func size_k(lvl: int, id) -> float:
	var k := clampf(float(lvl - 1) / float(SIZE_LVL - 1), 0.0, 1.0)
	return lerpf(SIZE_MIN, SIZE_MAX, k) * (1.0 + (roll(id, 71) * 2.0 - 1.0) * SIZE_JITTER)


## Pelaje del individuo: índice en skins (o -1 si la especie no tiene).
static func skin_index(kind: String, id) -> int:
	var s: Array = of(kind).get("skins", [])
	if s.is_empty():
		return -1
	return int(roll(id, 33) * s.size()) % s.size()


static func skin(kind: String, id) -> Array:
	var i := skin_index(kind, id)
	return [] if i < 0 else of(kind).skins[i]


## Papel por pesos con un número en [0, 1).
static func pick_role(kind: String, u: float) -> String:
	var roles: Dictionary = of(kind).get("roles", {})
	var acc := 0.0
	for r in roles:
		acc += float(roles[r])
		if u < acc:
			return r
	return String(of(kind).get("def", ""))
