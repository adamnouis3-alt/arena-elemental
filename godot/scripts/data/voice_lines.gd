## Frases con voz: el texto exacto de la viñeta (race_wars.gd say) -> clip en assets/audio/sfx/<raza>/<clip>.ogg.
## El sonido se llama voz_<raza>_<clip> (samples.gd lo carga, sfx.gd lo toca al aparecer la viñeta). Voz generada
## con ~/models/pipeline/voices.
extends RefCounted

const TEXT := {
	"orco": {"Marchad, gusanos.": "line_00",
		"Hoy correrá sangre goblin.": "line_01",
		"¡Por el caudillo!": "line_02",
		"Mi hacha tiene hambre.": "line_03",
		"Esos enanos se esconden bajo tierra como topos.": "line_04",
		"No os separéis. Los elfos disparan desde los árboles.": "line_05",
		"Al que se quede atrás, me lo como.": "line_06",
		"Cuando caiga la fortaleza, el botín será nuestro.": "line_07",
		"¡Retirada!": "line_08",
		"Mi lobo huele sangre.": "line_09",
		"Los lobos no han comido hoy.": "line_10",
		"Los goblins no montan. Se caen.": "line_11",
		"¡Carne fresca!": "cry_0",
		"¡Aplastadlos!": "cry_1",
		"¡Tu cabeza será mi trofeo!": "cry_2",
		"¡A por él!": "cry_3"},
	"enano": {"¡Por la piedra y el martillo!": "line_00",
		"Esta tierra es blanda, no me fío.": "line_01",
		"Echo de menos mi forja.": "line_02",
		"Barbas al viento, muchachos.": "line_03",
		"Si veis elfos oscuros, cerrad filas.": "line_04",
		"Una cerveza al volver, ¿eh?": "line_05",
		"Cavamos hondo y golpeamos fuerte.": "line_06",
		"En mi clan nadie retrocede.": "line_07",
		"¿Cuánto oro dices que había?": "line_08",
		"Las montañas guardan memoria.": "line_09",
		"Me duelen las rodillas, no el brazo.": "line_10",
		"Un buen filo no se presta. Ni a un primo.": "line_11",
		"Mi abuelo decía: primero el escudo, luego la jarra.": "line_12",
		"Huelo a orco. O es tu bota.": "line_13",
		"¡Cerrad filas!": "line_14",
		"¡Retirada!": "line_15",
		"¡Al yunque con ellos!": "cry_3",
		"¡Por mis ancestros!": "cry_4",
		"¡Que no quede ni uno!": "cry_5"},
}


static func sound(race: String, text: String) -> String:
	var clip := String((TEXT.get(race, {}) as Dictionary).get(text, ""))
	return "" if clip == "" else "voz_%s_%s" % [race, clip]


## sonido -> [ruta], para samples.gd
static func files() -> Dictionary:
	var out := {}
	for race in TEXT:
		for text in TEXT[race]:
			out[sound(race, text)] = ["res://assets/audio/sfx/%s/%s.ogg" % [race, TEXT[race][text]]]
	return out
