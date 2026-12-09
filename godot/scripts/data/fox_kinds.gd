## Zorro de nueve colas (petición del usuario, no está en la referencia): guardián del santuario. Instalado por
## ref_data.gd al FINAL de la cadena, así que queda al FINAL de KINDS (índice de red; nunca reordenar).
## IA: scripts/sim/fox_guardian.gd. Modelo: scripts/game/fox_rig.gd. Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const ORDER := ["zorro_nueve_colas"]

const MOB := {
	"zorro_nueve_colas": {"n": "Zorro de nueve colas", "hp": 1600, "col": "#ff3a55", "cy": 1.4, "r": 1.3, "spd": 5.0,
		"dmg": 22, "cd": 1.4, "xp": 800, "lvl": 10, "boss": 1, "trophy": "nucleo"},
}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
