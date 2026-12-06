## Caballería enana sobre jabalíes de guerra (petición del usuario, no está en la referencia), instalada por
## ref_data.gd al FINAL de la cadena, así que sus tipos quedan al FINAL de KINDS (índice de red; nunca reordenar):
##   - jabali_acorazado: jabalí de guerra con barda de placas. Montura de los jinetes enanos; si su jinete cae
##     (muerto o noqueado) se puede domar a cualquier vida y montar con H (Espacio mantenido: carga). Más lento que el
##     caballo a toda velocidad pero mucho más duro (TAME.hp). Lógica: scripts/sim/boar_riders.gd; modelo:
##     scripts/game/boar_visual.gd.
##   - enano_jinete: el jinete enano (rol gue de la raza enana: moral, cuernos y duelo de npc_ai.gd cuando
##     lucha a pie). `look` = el cuerpo procedural que usa (creature_visual.gd).
## Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const ORDER := ["jabali_acorazado", "enano_jinete"]

const MOB := {
	"jabali_acorazado": {"n": "Jabalí acorazado", "hp": 300, "col": "#6a4a36", "cy": 1.0, "r": 1.15, "mount_sc": 0.77, "spd": 8.5,
		"dmg": 22, "cd": 1.4, "loot": "carne", "ln": 3, "loot2": "cuero", "n2": 3, "xp": 90,
		"drops": [["hierro", 1, 3, 0.6]]},
	"enano_jinete": {"n": "Jinete enano", "hp": 140, "col": "#c89a6a", "cy": 0.72, "r": 0.7, "spd": 5.4,
		"dmg": 15, "cd": 1.3, "xp": 75, "gob": "gue", "civ": "enano", "oc": "#6ac8ff", "sc": 1, "look": "enano_gue",
		"drops": [["hierro", 1, 3, 0.6], ["moneda", 3, 8, 0.8]]},
}
## sin jinete se doma con comida (a cualquier vida, ver pets.gd); domado aguanta casi el doble que un oso
const TAME := {"jabali_acorazado": {"food": ["bayas", "carne", "asado"], "n": 3, "d": "3 bayas o carne", "hp": 460, "dmg": 24}}
## más lento que el caballo (18 / 28) y que el ciervo al galope; seat/back: silla de boar_visual.gd (montado a mount_sc × 1,3 = 1, como el salvaje); spread/thigh: piernas del jugador
const MOUNT := {"jabali_acorazado": {"spd": 13, "run": 21, "jump": 7, "seat": 1.22, "back": 0.28, "spread": 0.85, "thigh": -0.45}}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
	if t.has("TAME"):
		for k in TAME:
			if not t.TAME.has(k):
				t.TAME[k] = TAME[k].duplicate(true)
	if t.has("MOUNT"):
		for k in MOUNT:
			if not t.MOUNT.has(k):
				t.MOUNT[k] = MOUNT[k].duplicate(true)
