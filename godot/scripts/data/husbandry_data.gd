## Objetos de ganadería (petición del usuario): cubo, cuerda y cubo de leche. Los usa
## landscape/valley_livestock.gd (domar con bayas, ordeñar con cubo, atar con cuerda).
## ref_data.gd llama a install(t) una vez; no toca data/reference_tables.json.
extends RefCounted

const ITEMS := {
	"cubo": {"n": "Cubo", "c": "#b98a52",
		"d": "Cubo de madera. Con él ordeñas vacas, cabras y ovejas domadas (E)."},
	"cuerda": {"n": "Cuerda", "c": "#d8c08a",
		"d": "Cuerda de cuero trenzado. Átala al cuello de un animal domado y llévalo contigo (H)."},
	"cubo_leche": {"n": "Cubo de leche", "c": "#f4f1e6",
		"d": "Leche fresca. Bébela: quita hambre y sed y cura un poco. Recuperas el cubo."},
}
const USE := {
	"cubo_leche": {"b": "Beber", "m": "Bebes la leche fresca", "f": ""},
}
const RECIPES := [
	{"d": "Para ordeñar a los animales domados", "k": "cubo", "need": {"madera": 4}},
	{"d": "Para atar y llevar a los animales domados", "k": "cuerda", "need": {"cuero": 2}},
]
const VAL := {"cubo": 6, "cuerda": 5, "cubo_leche": 12}


static func install(t: Dictionary) -> void:
	for k in ITEMS:
		if t.has("ITEMS") and not t.ITEMS.has(k):
			t.ITEMS[k] = ITEMS[k].duplicate(true)
	if t.has("USE"):
		for k in USE:
			if not t.USE.has(k):
				t.USE[k] = USE[k].duplicate(true)
	if t.has("RECIPES"):
		for r in RECIPES:
			var have := false
			for q in t.RECIPES:
				if q.k == r.k:
					have = true
			if not have:
				t.RECIPES.append(r.duplicate(true))
