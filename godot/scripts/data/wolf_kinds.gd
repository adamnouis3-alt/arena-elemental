## Lobo corrupto (petición del usuario, no está en la referencia): la montura de los jinetes orcos.
## Instalado por ref_data.gd al FINAL de la cadena, así que queda al FINAL de KINDS (índice de red; nunca
## reordenar). El jinete es el "orco" de siempre: no hace falta un tipo nuevo.
## Lógica: scripts/sim/wolf_riders.gd; modelo: scripts/game/corrupted_wolf_rig.gd.
## Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const ORDER := ["lobo_corrupto"]

const MOB := {
	"lobo_corrupto": {"n": "Lobo corrupto", "hp": 220, "col": "#7a1c18", "cy": 1.1, "r": 1.1, "spd": 9.0,
		"dmg": 18, "cd": 1.2, "loot": "carne", "ln": 2, "loot2": "cuero", "n2": 2, "xp": 95,
		"drops": [["moneda", 2, 6, 0.5]]},
}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
