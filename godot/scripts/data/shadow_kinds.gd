## Jinetes de la Sombra (petición del usuario; no están en la referencia). Instalados por ref_data.gd al FINAL de
## la cadena, así que sus tipos quedan al FINAL de KINDS (índice de red; nunca reordenar):
##   - corcel_sombrio: el corcel de los jinetes. El caballo de oath_horse.gd más grande, ancho y oscuro, con ojos
##     rojos y barda rota. Suelto (su jinete cayó) se doma a cualquier vida y se monta con H.
##   - jinete_espectral: el jinete. Cuerpo del caballero espectral (`look`) con capa y armadura rotas; a pie lucha
##     con el duelo de duel_ai.gd (npc_fac / npc_role: facción "sombra", rol guerrero).
##   - heraldo_sombra: el jefe de los jinetes (rol "rey"): yelmo alto con puntas, espada larga y mayal de cadena.
## `faction: "sombra"` marca a los tres como una sola facción (npc_life.gd y otros sistemas los buscan así).
## Objetos: mayal_sombrio (arma del jugador, cadena simulada en la mano: scripts/game/flail_chain.gd) y
## yelmo_heraldo (armadura). Lógica: scripts/sim/shadow_riders.gd; modelos: scripts/game/shadow_rider_visual.gd.
## Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const ORDER := ["corcel_sombrio", "jinete_espectral", "heraldo_sombra"]
const FACTION := "sombra"

const MOB := {
	"corcel_sombrio": {"n": "Corcel sombrío", "hp": 360, "col": "#2a1a22", "cy": 1.25, "r": 1.15, "sc": 1.15, "mount_sc": 0.9,
		"spd": 12.0, "dmg": 18, "cd": 1.5, "loot": "cuero", "ln": 3, "loot2": "carne", "n2": 2, "xp": 90, "faction": "sombra",
		"drops": [["oscura", 1, 1, 0.25]]},
	"jinete_espectral": {"n": "Jinete espectral", "hp": 220, "col": "#20202a", "cy": 1.1, "r": 0.8, "sc": 1.05, "spd": 6.0,
		"dmg": 22, "cd": 1.4, "xp": 140, "look": "caballero_espectral", "faction": "sombra", "npc_fac": "sombra", "npc_role": "gue",
		"drops": [["oscura", 1, 1, 0.3], ["moneda", 3, 9, 0.7], ["hierro", 1, 2, 0.4]]},
	"heraldo_sombra": {"n": "Heraldo de la Sombra", "hp": 950, "col": "#3a0a10", "cy": 1.3, "r": 0.95, "sc": 1.3, "spd": 6.4,
		"dmg": 34, "cd": 1.6, "xp": 750, "look": "caballero_espectral", "faction": "sombra", "npc_fac": "sombra", "npc_role": "rey",
		"elite": 1, "drops": [["oscura", 2, 3, 1.0], ["oro", 2, 4, 0.8], ["moneda", 12, 25, 1.0]]},
}
## suelto se doma con bayas o carne a cualquier vida (pets.gd mira o.bfree)
const TAME := {"corcel_sombrio": {"food": ["bayas", "carne", "asado"], "n": 3, "d": "3 bayas o carne", "hp": 380, "dmg": 16}}
## un poco más lento que el caballo pero mucho más duro; seat: silla de shadow_rider_visual.gd a mount_sc × 1,3
const MOUNT := {"corcel_sombrio": {"spd": 17, "run": 26, "jump": 9, "seat": 1.04, "back": 0.05}}

const ITEMS := {
	"mayal_sombrio": {"n": "Mayal sombrío", "c": "#c0202a", "rar": 3,
		"d": "El mayal del Heraldo de la Sombra: una bola de hierro negro con púas al final de una cadena. Golpes lentos que la cadena lanza con fuerza; la bola arde con fuego oscuro."},
	"yelmo_heraldo": {"n": "Yelmo del Heraldo", "c": "#7a1a22", "rar": 3,
		"d": "El yelmo alto con puntas del Heraldo de la Sombra. Dentro solo hay oscuridad. Protege mucho y aleja el miedo de los alaridos."},
}
const WPN := {
	"mayal_sombrio": {"t": "espada", "dmg": 46, "reach": 3.2, "cd": 0.6, "st": 10, "glow": "#c0202a", "bigm": 1.8, "flail": 1},
}
const EQUIP := {
	"mayal_sombrio": {"s": "arma", "d": "46 de daño · cadena con bola de púas · potente: molinete"},
	"yelmo_heraldo": {"s": "armadura", "d": "−30 % de daño recibido · inmune al miedo de los jinetes", "ak": 0.3, "nofear": 1},
}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
	for pair in [["TAME", TAME], ["MOUNT", MOUNT], ["ITEMS", ITEMS], ["WPN", WPN], ["EQUIP", EQUIP]]:
		if not t.has(pair[0]):
			continue
		var dst: Dictionary = t[pair[0]]
		for k in pair[1]:
			if not dst.has(k):
				dst[k] = pair[1][k].duplicate(true)


## The three shadow kinds (one faction).
static func is_shadow(kind: String) -> bool:
	return ORDER.has(kind)
