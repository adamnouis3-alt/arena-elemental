## Soldados del Salón de la Colina. Se añaden al final de KINDS para preservar los índices de red.
extends RefCounted

const ORDER := ["soldado_colina", "arquero_colina"]
const MOB := {
	"soldado_colina": {"n": "Soldado de la colina", "hp": 180, "col": "#547b42", "cy": 1.0, "r": 0.58, "spd": 6.0,
		"dmg": 15, "cd": 1.35, "xp": 75, "human": "gue", "drops": [["hierro", 1, 2, 0.3], ["moneda", 2, 6, 0.6]]},
	"arquero_colina": {"n": "Arquero de la colina", "hp": 125, "col": "#9b7545", "cy": 1.0, "r": 0.55, "spd": 5.6,
		"dmg": 12, "cd": 2.0, "xp": 80, "human": "arq", "drops": [["flechas", 1, 4, 0.45], ["moneda", 2, 6, 0.6]]},
}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
