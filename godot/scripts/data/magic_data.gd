## Normas de la magia elemental (diseño del dueño del repositorio, no está en la referencia mundo.html):
## 8 elementos y, para cada uno, tres ataques y un escudo. Con 100 de maná base:
##   - bola (clic): instantánea, 10 de maná → 10 bolas;
##   - poderoso (clic derecho): se carga 3 s, 33 de maná → 3 usos;
##   - ulti (R): se carga 10 s, necesita 100 de maná y te deja a 0;
##   - escudo (F): se carga 2 s, 20 de maná.
## Mientras cargas andas a media velocidad; si te golpean se cancela y recuperas la mitad del maná.
## Sustituye a los 6 elementos de la referencia (agua, fuego, tierra, aire, rayo, hielo): agua desaparece y
## aire pasa a ser viento. Ref.t("KEYS") sigue intacto porque lo usan los gólems al generar el mundo.
extends RefCounted

## Orden de las teclas 1-8 (P.el es el índice en esta lista; viaja por red en el mensaje 'st').
const ELEMS := ["fuego", "rayo", "hielo", "veneno", "oscuridad", "viento", "tierra", "luz"]

## n: nombre · c: color · b/p/u/s: nombre de la bola, el poderoso, la ulti y el escudo
const EL := {
	"fuego": {"n": "Fuego", "c": "#ff6a2b", "b": "Bola de fuego", "p": "Dragón de fuego", "u": "Infierno", "s": "Escudo de llamas"},
	"rayo": {"n": "Rayo", "c": "#7ab4ff", "b": "Bola de rayo", "p": "Descarga del cielo", "u": "Tormenta eléctrica", "s": "Escudo arcano"},
	"hielo": {"n": "Hielo", "c": "#8ee8ff", "b": "Bola de hielo", "p": "Erupción de cristal", "u": "Ventisca eterna", "s": "Domo de escarcha"},
	"veneno": {"n": "Veneno", "c": "#7ad84a", "b": "Bola de veneno", "p": "Nube tóxica", "u": "Ciénaga pestilente", "s": "Escudo de naturaleza"},
	"oscuridad": {"n": "Oscuridad", "c": "#a060ff", "b": "Bola oscura", "p": "Agujero negro", "u": "Singularidad", "s": "Barrera de sombra"},
	"viento": {"n": "Viento", "c": "#d6efe9", "b": "Bola de viento", "p": "Tornado", "u": "Huracán", "s": "Escudo de viento"},
	"tierra": {"n": "Tierra", "c": "#c08a4a", "b": "Bola de roca", "p": "Pinchos de roca", "u": "Cataclismo", "s": "Muro de piedra"},
	"luz": {"n": "Luz", "c": "#ffd98a", "b": "Bola de luz", "p": "Pilar de luz", "u": "Juicio celestial", "s": "Escudo de luz"},
}

const BOLA := 0
const PODEROSO := 1
const ULTI := 2
const ESCUDO := 3
## Clave de cada tipo en P.cd (enfriamiento compartido por los 8 elementos)
const TIER_KEYS := ["bola", "poderoso", "ulti", "escudo"]
## mp: maná · carga: segundos que tarda en salir · cd: enfriamiento tras lanzarlo
const TIERS := [
	{"mp": 10, "carga": 0.0, "cd": 0.3},
	{"mp": 33, "carga": 3.0, "cd": 1.0},
	{"mp": 100, "carga": 10.0, "cd": 2.0},
	{"mp": 20, "carga": 2.0, "cd": 1.0},
]
## Velocidad al andar mientras cargas y parte del maná que se recupera si te interrumpen
const CHARGE_SPEED := 0.5
const CANCEL_REFUND := 0.5

## Bola: daño, radio de la explosión, velocidad
const BOLA_DMG := 20.0
const BOLA_R := 1.8
const BOLA_SPD := 34.0

## Ulti: alcance máximo del centro, radio, duración, cada cuánto hace daño, daño por golpe y explosión final
const ULTI_REACH := 35.0
const ULTI_R := 11.0
const ULTI_DUR := 6.0
const ULTI_TICK := 0.5
const ULTI_DMG := 14.0
const ULTI_END := 90.0

## Escudos: abs = daño que absorben, dur = segundos. Efecto propio de cada uno (spells.gd _shield_tick):
## llamas quema a quien se acerca · arcano disipa orbes mágicos y te devuelve maná · escarcha ralentiza ·
## naturaleza regenera vida · sombra te oculta de los enemigos · viento desvía orbes y flechas y empuja ·
## piedra absorbe más y no te empujan · luz repele y daña a los enemigos cercanos.
const SHIELD_DUR := 15.0
const SHIELD := {
	"fuego": {"abs": 80.0, "d": "Quema a los enemigos que se acercan"},
	"rayo": {"abs": 80.0, "d": "Disipa los orbes mágicos y te devuelve maná"},
	"hielo": {"abs": 90.0, "d": "Ralentiza a los enemigos cercanos"},
	"veneno": {"abs": 80.0, "d": "Te regenera la vida"},
	"oscuridad": {"abs": 70.0, "d": "Te oculta de los enemigos hasta que atacas"},
	"viento": {"abs": 70.0, "d": "Desvía orbes y flechas y empuja a los enemigos"},
	"tierra": {"abs": 140.0, "d": "Absorbe más daño y no te pueden empujar"},
	"luz": {"abs": 90.0, "d": "Repele y daña a los enemigos cercanos"},
}


static func elem(i: int) -> String:
	return ELEMS[posmod(i, ELEMS.size())]


static func color(e: String) -> String:
	if EL.has(e):
		return EL[e].c
	return {"oscuro": "#a060ff", "aire": "#d6efe9", "agua": "#3a9bff"}.get(e, "#ffffff")


## Nombre del hechizo de cada tipo (0 bola, 1 poderoso, 2 ulti, 3 escudo)
static func spell_name(e: String, tier: int) -> String:
	return String(EL[e]["bpus"[clampi(tier, 0, 3)]])
