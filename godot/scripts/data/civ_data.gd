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
	"gob_rey": [15, 25, 1.0], "orco": [2, 6, 0.75], "orco_jefe": [20, 35, 1.0]}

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


static func install(t: Dictionary) -> void:
	if t.has("ITEMS") and not t.ITEMS.has("moneda"):
		t.ITEMS["moneda"] = COIN.duplicate()
	if t.has("LABEL"):
		t.LABEL["mer"] = "Comerciar"
