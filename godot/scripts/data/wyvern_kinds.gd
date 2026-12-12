## Wyvern gris (petición del usuario, no está en la referencia): la bestia nueva con silla de guerra. Instalada por
## ref_data.gd al FINAL de la cadena, así que queda al FINAL de KINDS (índice de red; nunca reordenar). No aparece sola
## ni ataca si no la hieren: /spawn wyvern_gris o F8. Modelo: scripts/game/storm_wyvern_rig.gd.
## Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const ORDER := ["wyvern_gris"]

const MOB := {
	"wyvern_gris": {"n": "Wyvern gris", "hp": 700, "col": "#6b7686", "cy": 1.8, "r": 1.8, "spd": 5.0,
		"dmg": 30, "cd": 1.8, "loot": "carne", "ln": 4, "loot2": "cuero", "n2": 4, "xp": 320,
		"drops": [["moneda", 6, 18, 0.7]], "mount_sc": 0.55},
}


## Se doma con carne (3), sin herirla, y se monta: en el suelo corre; con Espacio despega y vuela (wyvern_ride.gd).
## Montada se dibuja a mount_sc 0,55 (× 1,3); la silla está sobre los hombros: seat sube al jinete y back (negativo) lo adelanta.
const TAME := {"wyvern_gris": {"food": ["carne", "asado"], "n": 3, "d": "3 carnes", "hp": 700, "dmg": 30}}
const MOUNT := {"wyvern_gris": {"spd": 13, "run": 22, "jump": 12, "seat": 1.05, "back": -1.75}}


static func install(t: Dictionary) -> void:
	for k in ORDER:
		if not t.MOB.has(k):
			t.MOB[k] = MOB[k].duplicate(true)
		if not t.KINDS.has(k):
			t.KINDS.append(k)
	for pair in [["TAME", TAME], ["MOUNT", MOUNT]]:
		if t.has(pair[0]):
			for k in pair[1]:
				if not t[pair[0]].has(k):
					t[pair[0]][k] = pair[1][k].duplicate(true)
