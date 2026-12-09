## Doma de fauna (sin jefes ni razas). Se instala al final y no altera KINDS ni la generación.
extends RefCounted

const ANIMALS := {
	"lobo": [1, ["carne", "asado"], 1, 140, true], "jabali": [2, ["bayas"], 3, 200, true],
	"ciervo": [1, ["bayas"], 4, 120, true], "oso": [3, ["asado", "carne"], 3, 320, true],
	"arana": [4, ["carne", "asado"], 4, 240, true], "escorpion": [4, ["carne", "asado"], 4, 280, true],
	"caballo": [1, ["bayas"], 3, 220, true], "jabali_acorazado": [3, ["bayas", "carne", "asado"], 3, 460, true],
	"corcel_sombrio": [4, ["bayas", "carne", "asado"], 3, 380, true], "lobo_corrupto": [4, ["carne", "asado"], 3, 300, true],
	"wyvern_gris": [5, ["carne", "asado"], 3, 700, true],
}
const MOUNTS := {
	"arana": {"spd": 12, "run": 18, "jump": 6, "seat": 1.15},
	"escorpion": {"spd": 11, "run": 17, "jump": 5, "seat": 1.15},
	"lobo_corrupto": {"spd": 14, "run": 21, "jump": 9, "seat": 1.55},
}


static func install(t: Dictionary) -> void:
	for k in ANIMALS:
		if not t.MOB.has(k) or t.MOB[k].has("boss") or t.MOB[k].has("civ"):
			continue
		var a: Array = ANIMALS[k]
		if not t.TAME.has(k):
			t.TAME[k] = {"difficulty": a[0], "food": a[1], "n": a[2], "d": "%d alimentos" % a[2], "hp": a[3], "dmg": float(t.MOB[k].get("dmg", 8))}
		if a[4] and not t.MOUNT.has(k):
			if MOUNTS.has(k):
				t.MOUNT[k] = MOUNTS[k].duplicate(true)
			elif float(t.MOB[k].get("r", 0.0)) >= 0.8:
				t.MOUNT[k] = {"spd": 11, "run": 16, "jump": 6, "seat": maxf(0.9, float(t.MOB[k].get("cy", 1.0)))}
		if t.TAME.has(k):
			t.TAME[k]["difficulty"] = int(a[0])
