## Datos de civilizaciones y comercio que no están en data/reference_tables.json (vienen de la versión de
## navegador posterior: site/mundo.html, secciones «civilizaciones» y «comercio»). ref_data.gd llama a
## install(t) una vez, justo después de leer el JSON, para añadir lo que haga falta sin tocar ese archivo
## (lo genera tools/extract_reference.mjs). Sin dependencias: lo carga ref_data.gd.
extends RefCounted

## ITEMS.moneda (mundo.html 301)
const COIN := {"n": "Moneda de oro", "c": "#ffd24a"}

## Precios de compra (mundo.html VAL). Se vende al 40 %. Lo que no está aquí cuesta según su rareza.
const VAL := {"madera": 2, "piedra": 2, "bayas": 2, "carne": 4, "asado": 8, "cuero": 8, "hierro": 14, "oro": 30, "seda": 12,
	"quitina": 14, "cristal": 20, "chispa": 25, "veneno": 25, "fhielo": 25, "nrayo": 60, "oscura": 45, "pocion": 25, "elixir": 35,
	"granpocion": 70, "aprendiz": 40, "baston": 120, "cetro": 260, "katana": 60, "daga": 90, "espada": 110, "lanza": 100, "hacha": 130,
	"mandoble": 180, "armcuero": 70, "armhierro": 180, "botas": 120, "h_fuego": 150, "h_hielo": 150, "h_veneno": 150, "h_rayo": 180,
	"h_oscuro": 200}
## price=k=>VAL[k]||[6,20,60,180,400,550][min(5,rar(k))]
const PRICE_BY_RAR := [6, 20, 60, 180, 400, 550]

## Lo que vende cada puesto (mundo.html MST)
const MST := {
	"elfo": ["bayas", "madera", "pocion", "elixir", "seda", "botas", "aprendiz", "baston"],
	"orco": ["carne", "asado", "cuero", "quitina", "lanza", "hacha", "armcuero", "granpocion"],
	"enano": ["piedra", "hierro", "oro", "daga", "katana", "espada", "mandoble", "armhierro"],
	"delfo": ["cristal", "chispa", "veneno", "fhielo", "oscura", "nrayo", "cetro", "h_fuego", "h_hielo", "h_veneno", "h_rayo", "h_oscuro"],
}
const MNM := [{"elfo": "Ithrael", "orco": "Grokka", "enano": "Borgra", "delfo": "Zyreth"},
	{"elfo": "Sylwen", "orco": "Urzag", "enano": "Thrumbek", "delfo": "Nyssara"}]
const MTIT := {"elfo": "mercader élfico", "orco": "mercader orco", "enano": "herrero enano", "delfo": "mercader de las sombras"}
## colores de cada raza (puestos, estandartes)
const RC := {"elfo": "#2a8a4a", "orco": "#9a2a1a", "enano": "#2a4a9a", "delfo": "#6a2a9a"}
## [nombre, distancia mínima, distancia máxima]
const MARKETS := [["Bazar de los Cuatro Caminos", 95.0, 165.0], ["Mercado del Paso", 170.0, 255.0]]

## Monedas que sueltan las criaturas: [mín, máx, probabilidad] (mundo.html 1184: goblins 1-3 al 60 %, rey 15-25)
const COIN_DROPS := {"gob_gue": [1, 3, 0.6], "gob_exp": [1, 3, 0.6], "gob_arq": [1, 3, 0.6], "gob_cha": [1, 3, 0.6], "gob_esc": [1, 3, 0.6],
	"gob_rey": [15, 25, 1.0], "orco": [2, 6, 0.75], "orco_jefe": [20, 35, 1.0],
	"orco_gue": [2, 6, 0.75], "orco_exp": [2, 6, 0.75], "orco_arq": [2, 6, 0.75], "orco_cha": [2, 6, 0.75], "orco_esc": [2, 6, 0.75], "orco_rey": [30, 50, 1.0],
	"elfo_gue": [2, 6, 0.75], "elfo_exp": [2, 6, 0.75], "elfo_arq": [2, 6, 0.75], "elfo_cha": [2, 6, 0.75], "elfo_esc": [2, 6, 0.75], "elfo_rey": [30, 50, 1.0],
	"delfo_gue": [2, 6, 0.75], "delfo_exp": [2, 6, 0.75], "delfo_arq": [2, 6, 0.75], "delfo_cha": [2, 6, 0.75], "delfo_esc": [2, 6, 0.75], "delfo_rey": [30, 50, 1.0],
	"enano_gue": [2, 6, 0.75], "enano_exp": [2, 6, 0.75], "enano_arq": [2, 6, 0.75], "enano_cha": [2, 6, 0.75], "enano_esc": [2, 6, 0.75], "enano_rey": [30, 50, 1.0]}

## Territorios de las razas (mundo.html TS). sc = tipo de puntuación del sitio.
const TS := {
	"orco": {"n": "Fortaleza orca", "art": "la", "lvl": 32, "R": 25, "d0": 120.0, "d1": 275.0, "flat": 11.0, "sc": "des", "tn": "Túnel orco", "fc": "#ff7a3a"},
	"elfo": {"n": "Santuario élfico", "art": "el", "lvl": 40, "R": 24, "d0": 110.0, "d1": 270.0, "flat": 10.0, "sc": "forest", "tn": "Túnel élfico", "fc": "#9affe0"},
	"delfo": {"n": "Ciudadela oscura", "art": "la", "lvl": 58, "R": 25, "d0": 170.0, "d1": 285.0, "flat": 12.0, "sc": "snow", "tn": "Túnel oscuro", "fc": "#c080ff"},
	"enano": {"n": "Fortaleza enana", "art": "la", "lvl": 48, "R": 24, "d0": 110.0, "d1": 285.0, "flat": 16.0, "sc": "high", "tn": "Túnel enano", "fc": "#ffa040"},
}
const CIVS := ["orco", "elfo", "delfo", "enano"]
## paso de la muralla en radianes·R (para gastar los mismos números aleatorios que el navegador)
const WALL_STEP := {"orco": 1.0, "elfo": 2.0, "delfo": 1.25, "enano": 2.2}

## Razas (mundo.html CIV): multiplicadores sobre el goblin del mismo rol, nombres, botín y colores.
## Roles: gue guerrero, exp explorador, arq arquero, cha chamán o mago, esc escudero, rey líder.
const ROLES := ["gue", "exp", "arq", "cha", "esc", "rey"]
const RACE := {
	"orco": {"col": "#7a9a3a", "oc": "#ff5a1a", "hp": 1.6, "dmg": 1.35, "spd": 0.95, "xp": 1.5, "cy": 1.0, "r": 0.75,
		"n": {"gue": "Orco guerrero", "exp": "Orco rastreador", "arq": "Orco arquero", "cha": "Orco brujo", "esc": "Orco rompescudos", "rey": "Caudillo orco"},
		"drops": {"gue": [["hierro", 1, 3, 0.6], ["carne", 1, 2, 0.5]], "exp": [["cuero", 1, 2, 0.6], ["veneno", 1, 1, 0.12]], "arq": [["madera", 2, 3, 0.5], ["cuero", 1, 1, 0.4]],
			"cha": [["chispa", 1, 2, 0.5], ["cristal", 1, 2, 0.5]], "esc": [["hierro", 2, 4, 0.7], ["cuero", 1, 2, 0.4]], "rey": [["oro", 5, 8, 1], ["chispa", 3, 3, 1], ["hierro", 6, 8, 1], ["granpocion", 1, 2, 1]]}},
	"elfo": {"col": "#d8e8c0", "oc": "#7aff9a", "hp": 1.15, "dmg": 1.25, "spd": 1.15, "xp": 1.6, "cy": 1.0, "r": 0.6,
		"n": {"gue": "Elfo espadachín", "exp": "Elfo explorador", "arq": "Elfo arquero", "cha": "Druida élfico", "esc": "Guardián élfico", "rey": "Reina élfica"},
		"drops": {"gue": [["seda", 1, 2, 0.5], ["cristal", 1, 1, 0.3]], "exp": [["bayas", 2, 4, 0.6], ["veneno", 1, 1, 0.15]], "arq": [["madera", 2, 4, 0.6], ["seda", 1, 2, 0.4]],
			"cha": [["elixir", 1, 1, 0.4], ["cristal", 1, 2, 0.6]], "esc": [["seda", 2, 3, 0.5], ["madera", 2, 3, 0.5]], "rey": [["cristal", 6, 8, 1], ["elixir", 2, 3, 1], ["seda", 4, 6, 1], ["granpocion", 1, 2, 1]]}},
	"delfo": {"col": "#8a6aa8", "oc": "#b060ff", "hp": 1.3, "dmg": 1.55, "spd": 1.1, "xp": 1.9, "cy": 1.0, "r": 0.6,
		"n": {"gue": "Elfo oscuro espadachín", "exp": "Asesino de las sombras", "arq": "Ballestero oscuro", "cha": "Hechicera oscura", "esc": "Centinela oscuro", "rey": "Matriarca oscura"},
		"drops": {"gue": [["oscura", 1, 1, 0.35], ["hierro", 1, 2, 0.4]], "exp": [["veneno", 1, 2, 0.5], ["oscura", 1, 1, 0.25]], "arq": [["seda", 1, 2, 0.5], ["veneno", 1, 1, 0.3]],
			"cha": [["oscura", 1, 2, 0.6], ["cristal", 1, 2, 0.5]], "esc": [["hierro", 2, 3, 0.6], ["oscura", 1, 1, 0.3]], "rey": [["oscura", 4, 6, 1], ["nrayo", 1, 2, 1], ["oro", 5, 8, 1], ["granpocion", 1, 2, 1]]}},
	"enano": {"col": "#c89a6a", "oc": "#6ac8ff", "hp": 1.8, "dmg": 1.3, "spd": 0.82, "xp": 1.7, "cy": 0.72, "r": 0.7,
		"n": {"gue": "Enano guerrero", "exp": "Enano minero", "arq": "Enano ballestero", "cha": "Runista enano", "esc": "Enano rompemuros", "rey": "Rey enano"},
		"drops": {"gue": [["hierro", 2, 3, 0.6], ["piedra", 2, 3, 0.4]], "exp": [["oro", 1, 2, 0.4], ["hierro", 1, 3, 0.6]], "arq": [["madera", 2, 3, 0.5], ["hierro", 1, 2, 0.4]],
			"cha": [["cristal", 2, 3, 0.6], ["nrayo", 1, 1, 0.08]], "esc": [["hierro", 3, 5, 0.7], ["piedra", 3, 4, 0.5]], "rey": [["oro", 8, 12, 1], ["hierro", 8, 10, 1], ["cristal", 4, 6, 1], ["granpocion", 1, 2, 1]]}},
}
## Aspecto provisional (el aspecto definitivo llegará más adelante): el modelo goblin del rol, teñido con el
## color de la raza y escalado [ancho, alto].
const LOOK := {"orco": ["#5d7a3a", 1.3, 1.35], "elfo": ["#f0d4b4", 0.95, 1.45], "delfo": ["#5c4c6e", 0.95, 1.45], "enano": ["#c8906a", 1.35, 1.05]}


## Tipo de criatura de una raza y un rol: "orco_gue" … "enano_rey" ("gob_gue" … para los goblins).
static func kind_of(race: String, role: String) -> String:
	return ("gob_" if race == "" or race == "gob" else race + "_") + role


static func _js_round(v: float) -> int:
	return int(floor(v + 0.5))


## MOB[k] de las razas a partir del goblin del mismo rol (mundo.html 1186-1189). Se añaden al FINAL de KINDS
## (índice de red): después de los 17 de la referencia y de orco / orco_jefe.
static func _install_races(t: Dictionary) -> void:
	for race in CIVS:
		var R: Dictionary = RACE[race]
		for role in ROLES:
			var k := kind_of(race, role)
			if t.MOB.has(k):
				continue
			var b: Dictionary = t.MOB["gob_" + role]
			var ry: bool = role == "rey"
			var drops: Array = R.drops[role].duplicate(true)
			t.MOB[k] = {"n": R.n[role], "hp": _js_round(float(b.hp) * R.hp), "col": R.oc if role == "cha" else R.col, "cy": R.cy, "r": R.r,
				"spd": snappedf(float(b.spd) * R.spd, 0.01), "dmg": snappedf(float(b.dmg) * R.dmg, 0.1), "cd": b.cd, "xp": _js_round(float(b.xp) * R.xp),
				"gob": role, "civ": race, "oc": R.oc, "sc": 1.3 if ry else 1.0, "drops": drops}
			t.KINDS.append(k)

static func install(t: Dictionary) -> void:
	if t.has("ITEMS") and not t.ITEMS.has("moneda"):
		t.ITEMS["moneda"] = COIN.duplicate()
	if t.has("LABEL"):
		t.LABEL["mer"] = "Comerciar"
	if t.has("MOB") and t.has("KINDS"):
		_install_races(t)
