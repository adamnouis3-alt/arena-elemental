## Armas a distancia (petición del usuario, portado de su juego Oathless; no está en la referencia):
## el Arco (arma del espacio «arma», dispara Flechas) y las armas arrojadizas apilables (Jabalina, Hacha
## arrojadiza, Cuchillo arrojadizo). ref_data.gd llama a install(t) una vez tras leer el JSON, como
## civ_data.gd / oath_kinds.gd: añade ITEMS, WPN.arco (golpe cuerpo a cuerpo de un arco: flojo), EQUIP,
## ATK/WDESC del tipo "arco" y las RECIPES al final (el índice de las recetas de la referencia no cambia).
## La lógica de vuelo, impacto, clavado y recogida está en scripts/sim/projectiles.gd.
extends RefCounted

const ITEMS := {
	"arco": {"n": "Arco", "c": "#b07a3a"},
	"flechas": {"n": "Flechas", "c": "#c8a878"},
	"jabalina": {"n": "Jabalina", "c": "#b8a888"},
	"hacha_arrojadiza": {"n": "Hacha arrojadiza", "c": "#a8a0a0"},
	"cuchillo_arrojadizo": {"n": "Cuchillo arrojadizo", "c": "#c8ccd6"},
}
## el arco en la mano golpea como un palo (si no tienes flechas o el enemigo se te echa encima)
const WPN := {"arco": {"t": "arco", "dmg": 6, "reach": 2.0, "cd": 0.5, "st": 3}}
const DESC_BOW := "Mantén el clic para tensar y suelta para disparar · usa flechas"
const EQUIP := {"arco": {"s": "arma", "d": "Arco · " + DESC_BOW}}
## "n": unidades que da la receta (crafting.gd)
const RECIPES := [
	{"k": "arco", "d": "Arco · " + DESC_BOW, "need": {"madera": 4, "cuero": 1, "seda": 1}},
	{"k": "flechas", "n": 10, "d": "10 flechas para el arco (con punta de piedra)", "need": {"madera": 2, "piedra": 1}},
	{"k": "jabalina", "n": 3, "st": "forja", "d": "3 jabalinas · se lanzan con U · vuelan de punta", "need": {"madera": 3, "hierro": 1}},
	{"k": "hacha_arrojadiza", "n": 2, "st": "forja", "d": "2 hachas arrojadizas · se lanzan con U · giran y muerden", "need": {"madera": 1, "hierro": 2}},
	{"k": "cuchillo_arrojadizo", "n": 4, "st": "forja", "d": "4 cuchillos arrojadizos · se lanzan con U · rápidos", "need": {"hierro": 2, "cuero": 1}},
]
## descripciones del inventario (ITEMS[k].d)
const IDESC := {
	"flechas": "Munición del arco. A veces puedes recuperarlas de donde se clavan.",
	"jabalina": "Lanza ligera para arrojar (tecla U). Vuela de punta y se clava.",
	"hacha_arrojadiza": "Hacha corta que gira en el aire y muerde al caer (tecla U).",
	"cuchillo_arrojadizo": "Cuchillo equilibrado para lanzar (tecla U): rápido y certero.",
}


static func install(t: Dictionary) -> void:
	if t.has("ITEMS"):
		for k in ITEMS:
			if not t.ITEMS.has(k):
				t.ITEMS[k] = ITEMS[k].duplicate()
				if IDESC.has(k):
					t.ITEMS[k]["d"] = IDESC[k] # descripción del inventario (ui_inv.gd lee ITEMS[k].d)
	if t.has("WPN"):
		for k in WPN:
			if not t.WPN.has(k):
				t.WPN[k] = WPN[k].duplicate()
	if t.has("EQUIP"):
		for k in EQUIP:
			if not t.EQUIP.has(k):
				t.EQUIP[k] = EQUIP[k].duplicate()
	if t.has("ATK") and not t.ATK.has("arco") and t.ATK.has("puno"):
		t.ATK["arco"] = (t.ATK.puno as Array).duplicate(true)
	if t.has("WDESC") and not t.WDESC.has("arco"):
		t.WDESC["arco"] = DESC_BOW
	if t.has("RECIPES"):
		for r in RECIPES:
			var have := false
			for q in t.RECIPES:
				if q.k == r.k:
					have = true
					break
			if not have:
				t.RECIPES.append(r.duplicate(true))
