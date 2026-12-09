## Caballero de la colina (petición del usuario: meter el caballero humano nuevo). Capitán de la guardia del Salón de la
## Colina: hace guardia en la puerta del salón como los guardias (town_folk.gd, puesto KNIGHT_POST) y solo pelea si
## le atacan. Modelo: scripts/game/knight_rig.gd. Se añade al FINAL de KINDS (índice de red; nunca reordenar).
extends RefCounted

const ORDER := ["caballero_colina"]

const MOB := {
	"caballero_colina": {"n": "Caballero de la colina", "hp": 420, "col": "#a82828", "cy": 1.0, "r": 0.6, "spd": 6.4,
		"dmg": 26, "cd": 1.2, "xp": 160, "human": "gue",
		"drops": [["hierro", 2, 3, 0.6], ["moneda", 10, 24, 1.0], ["pocion", 1, 2, 0.4]]},
}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
