## Objetos de las mazmorras (petición del usuario, no están en la referencia): el botín único de cada jefe
## (scripts/world/dungeons.gd THEMES.drop) y el mapa del tesoro. ref_data.gd llama a install(t) una vez,
## después de leer el JSON, sin tocar data/reference_tables.json. "rar": rareza mostrada (inventory_ops.gd
## rar(): 3 = Legendario); "d": descripción (ui_inv.gd); "ak": reducción de daño de una armadura
## (player_state.gd armor_k).
extends RefCounted

const ITEMS := {
	"baculo_eco": {"n": "Báculo del Eco", "c": "#6ae8d8", "rar": 3,
		"d": "Trofeo del Gran Oso del Eco (Cueva del Eco). Sus hechizos resuenan: +50 % de daño mágico y −15 % de maná."},
	"hacha_capataz": {"n": "Hacha del Capataz", "c": "#ff8a2a", "rar": 3,
		"d": "Trofeo del Capataz de Hierro (Mina Abandonada). Hoja al rojo vivo que quema a lo que toca."},
	"colmillo_reina": {"n": "Colmillo de la Reina", "c": "#8aff5a", "rar": 3,
		"d": "Trofeo de la Reina Araña (Guarida de la Araña). Daga rapidísima con veneno en el filo."},
	"hoja_olvido": {"n": "Hoja del Olvido", "c": "#9ad8ff", "rar": 3,
		"d": "Trofeo del Rey Olvidado (Cripta de los Olvidados). Espada helada que ralentiza a sus víctimas."},
	"coraza_ceniza": {"n": "Coraza de Ceniza", "c": "#c8643a", "rar": 3,
		"d": "Trofeo del Escorpión de Ceniza (Catacumbas de Ceniza). Placas de quitina endurecida: −40 % de daño recibido."},
	"mapa_tesoro": {"n": "Mapa del tesoro", "c": "#e8d49a", "rar": 2,
		"d": "Un pergamino viejo con una cruz. Léelo para marcar en la brújula dónde está enterrado el tesoro y cava allí (E)."},
}

const EQUIP := {
	"baculo_eco": {"s": "baculo", "d": "Magia · +50 % de daño y −15 % de maná"},
	"hacha_capataz": {"s": "arma", "d": "48 de daño · Barrido de fuego · potente: torbellino"},
	"colmillo_reina": {"s": "arma", "d": "24 de daño · Puñaladas veloces envenenadas"},
	"hoja_olvido": {"s": "arma", "d": "56 de daño · Tajo helado · potente: giro de 360°"},
	"coraza_ceniza": {"s": "armadura", "d": "−40 % de daño recibido", "ak": 0.4},
}

const WPN := {
	"hacha_capataz": {"t": "hacha", "dmg": 48, "reach": 2.9, "cd": 0.75, "st": 10, "glow": "#ff8a2a", "el": "fuego"},
	"colmillo_reina": {"t": "daga", "dmg": 24, "reach": 2.3, "cd": 0.28, "st": 4, "glow": "#8aff5a"},
	"hoja_olvido": {"t": "espada", "dmg": 56, "reach": 3.1, "cd": 0.5, "st": 8, "glow": "#9ad8ff", "el": "hielo"},
}

const STF := {
	"baculo_eco": {"mul": 1.5, "cost": 0.85, "glow": "#6ae8d8"},
}

const USE := {
	"mapa_tesoro": {"b": "Leer", "m": "Lees el mapa del tesoro", "f": ""},
}


static func install(t: Dictionary) -> void:
	for k in ITEMS:
		if t.has("ITEMS") and not t.ITEMS.has(k):
			t.ITEMS[k] = ITEMS[k].duplicate(true)
	for pair in [["EQUIP", EQUIP], ["WPN", WPN], ["STF", STF], ["USE", USE]]:
		if not t.has(pair[0]):
			continue
		var dst: Dictionary = t[pair[0]]
		var src: Dictionary = pair[1]
		for k in src:
			if not dst.has(k):
				dst[k] = src[k].duplicate(true)
	if t.has("LABEL"):
		t.LABEL["dng"] = "Usar"
