## Kinds added for the Oathless port (not in the reference; user request), installed by ref_data.gd after
## everything else so they sit at the END of KINDS (the network index; never reorder):
##   - humans of the Salón de la Colina (town_folk.gd; models by scripts/game/oath_skins.gd):
##     aldeano_colina, aldeana_colina, herrero_colina (peaceful townsfolk) and guardia_colina (the guard at
##     the gate and in the hall: peaceful unless attacked);
##   - caballo: wild horse that grazes in herds on the grassland, flees, can be tamed and ridden (the
##     fastest mount; scripts/sim/horses.gd, model scripts/game/oath_horse.gd).
extends RefCounted

const ORDER := ["aldeano_colina", "aldeana_colina", "herrero_colina", "guardia_colina", "caballo"]

const MOB := {
	"aldeano_colina": {"n": "Aldeano de la colina", "hp": 60, "col": "#6a8a3a", "cy": 1.0, "r": 0.5, "spd": 4.5,
		"dmg": 0, "cd": 2, "xp": 0, "human": "folk"},
	"aldeana_colina": {"n": "Aldeana de la colina", "hp": 60, "col": "#8a6a3a", "cy": 1.0, "r": 0.5, "spd": 4.5,
		"dmg": 0, "cd": 2, "xp": 0, "human": "folk"},
	"herrero_colina": {"n": "Herrero de la colina", "hp": 80, "col": "#7a5a3a", "cy": 1.0, "r": 0.55, "spd": 4.5,
		"dmg": 0, "cd": 2, "xp": 0, "human": "folk"},
	"guardia_colina": {"n": "Guardia de la colina", "hp": 240, "col": "#3a7a3a", "cy": 1.0, "r": 0.6, "spd": 6.2,
		"dmg": 18, "cd": 1.3, "xp": 90, "human": "gue",
		"drops": [["hierro", 1, 2, 0.4], ["moneda", 4, 10, 0.8], ["pocion", 1, 1, 0.25]]},
	"caballo": {"n": "Caballo", "hp": 90, "col": "#8a5a32", "cy": 1.1, "r": 1.0, "spd": 12.0, "dmg": 6, "cd": 1.5,
		"loot": "carne", "ln": 2, "loot2": "cuero", "n2": 3, "xp": 25},
}
## caballo: tamed with berries (easier than the others: no need to wear it down, see pets.gd)
const TAME := {"caballo": {"food": ["bayas"], "n": 3, "d": "3 bayas", "hp": 220, "dmg": 10}}
## más lento que antes (petición del usuario: 18 / 28 corría demasiado): W trota, Espacio galopa; seat / back
## fit oath_horse.gd's saddle
## salto: 7.4 con gravedad 22 (freerun.gd) = 1.24 m de pico, el del salto de valla de horse_full.glb (antes 11 = 2.75 m: flotaba sobre la sombra)
const MOUNT := {"caballo": {"spd": 6, "run": 15, "jump": 7.4, "seat": 1.0, "back": 0.05}}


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
