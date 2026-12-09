## Frases con voz: el texto exacto de la viñeta (race_wars.gd say) -> clip en assets/audio/sfx/<raza>/<clip>.ogg.
## El sonido se llama voz_<raza>_<clip> (samples.gd lo carga, sfx.gd lo toca al aparecer la viñeta). Voz generada
## con ElevenLabs (enanos, tres voces propias diseñadas: cada enano tiene siempre la suya; orco, voz "Gork"; hombres, voz "Arconte"; su rey, el caballero_colina, "Hernán Cortés"; elfos, voz "Ani"; elfos oscuros, voz propia diseñada en ElevenLabs).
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
		"¡A por él!": "cry_3",
		"¡Victoria!": "line_12",
		"Registrad los cuerpos.": "line_13",
		"¡Ja! Ni sudar me han hecho sudar.": "line_14"},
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
	"hombre": {"A tus órdenes.": "line_00",
		"La colina no olvida.": "line_01",
		"Detrás de ti.": "line_02",
		"Mantengo la guardia.": "line_03",
		"¡Por el Salón de la Colina!": "line_04",
		"¡Por la colina!": "line_05",
		"¡Victoria!": "line_06",
		"Registrad los cuerpos.": "line_07",
		"¡Ja! Ni sudar me han hecho sudar.": "line_08",
		"¡Retirada!": "line_09",
		"¡Te seguimos!": "line_10",
		"Esperamos aquí.": "line_11",
		"¡A por él!": "line_12",
		"Volvemos a la colina.": "line_13",
		"¡Cuenta conmigo!": "line_14",
		"¡De vuelta a tu servicio!": "line_15",
		"Buen acero. Gracias.": "line_16",
		"Con esto aguantaré más.": "line_17",
		"No puedo llegar hasta ahí.": "line_18",
		"Hecho.": "line_19",
		"¡Voy con vosotros!": "line_20",
		"¡Mantened la línea!": "line_21",
		"Escudos juntos.": "line_22",
		"¡Por los hombres!": "line_23",
		"¡Por los hombres! ¡Cargad!": "line_24",
		"¡Formad! ¡Escudos al frente!": "line_25",
		"¡Arqueros! ¡Soltad!": "line_26",
		"¡Al asalto! ¡Por la brecha!": "line_27",
		"¡A las murallas!": "line_28",
		"¡Orcos!": "line_29",
		"¡Goblins!": "line_30",
		"¡Elfos oscuros!": "line_31",
		"¡Elfos!": "line_32",
		"¡Enanos!": "line_33",
		"¡Enemigos!": "line_34"},
	"rey": {"¡Mantened la línea!": "line_00",
		"Escudos juntos.": "line_01",
		"¡Por los hombres!": "line_02",
		"¡Por los hombres! ¡Cargad!": "line_03",
		"¡Victoria!": "line_04",
		"Registrad los cuerpos.": "line_05",
		"¡Ja! Ni sudar me han hecho sudar.": "line_06",
		"¡Retirada!": "line_07",
		"¡Orcos!": "line_08",
		"¡Goblins!": "line_09",
		"¡Elfos!": "line_10",
		"¡Elfos oscuros!": "line_11",
		"¡Enanos!": "line_12",
		"¡Enemigos!": "line_13",
		"¡Por la colina!": "line_14",
		"A tus órdenes.": "line_15",
		"La colina no olvida.": "line_16",
		"Detrás de ti.": "line_17",
		"Mantengo la guardia.": "line_18",
		"¡Por el Salón de la Colina!": "line_19",
		"¡Formad! ¡Escudos al frente!": "line_20",
		"¡Arqueros! ¡Soltad!": "line_21",
		"¡Al asalto! ¡Por la brecha!": "line_22",
		"¡A las murallas!": "line_23"},
	"elfo": {"El bosque está inquieto.": "line_00",
		"Silencio. Escucha el viento.": "line_01",
		"Los orcos han vuelto a talar los robles del norte.": "line_02",
		"Mantened la formación.": "line_03",
		"Huele a humo de forja orca.": "line_04",
		"Las estrellas guían nuestros pasos.": "line_05",
		"Que nadie pise los brotes.": "line_06",
		"¡Por el bosque!": "line_07",
		"¡Victoria!": "line_08",
		"Registrad los cuerpos.": "line_09",
		"¡Ja! Ni sudar me han hecho sudar.": "line_10",
		"¡Retirada!": "line_11",
		"Orcos. Preparad las armas.": "line_12",
		"Goblins. Preparad las armas.": "line_13",
		"Elfos oscuros. Preparad las armas.": "line_14",
		"Hombres. Preparad las armas.": "line_15",
		"Enemigos. Preparad las armas.": "line_16",
		"¡Formad! ¡Escudos al frente!": "line_17",
		"¡Arqueros! ¡Soltad!": "line_18",
		"¡Al asalto! ¡Por la brecha!": "line_19",
		"¡A las murallas!": "line_20"},
	"delfo": {"La luz del día quema.": "line_00",
		"La Ciudadela exige tributo.": "line_01",
		"Los enanos cavan demasiado hondo.": "line_02",
		"Nadie nos verá llegar.": "line_03",
		"Sombras, cubridnos.": "line_04",
		"Que tiemblen los de la superficie.": "line_05",
		"¡Muerte desde la sombra!": "line_06",
		"Elfos… a por ellos.": "line_07",
		"Enanos… a por ellos.": "line_08",
		"La colina… a por ellos.": "line_09",
		"Hombres… a por ellos.": "line_10",
		"Enemigos… a por ellos.": "line_11",
		"¡Victoria!": "line_12",
		"Registrad los cuerpos.": "line_13",
		"¡Ja! Ni sudar me han hecho sudar.": "line_14",
		"¡Retirada!": "line_15",
		"¡Formad! ¡Escudos al frente!": "line_16",
		"¡Arqueros! ¡Soltad!": "line_17",
		"¡Al asalto! ¡Por la brecha!": "line_18",
		"¡A las murallas!": "line_19"},
	# susurros de los hombres tras una batalla (human_army.gd): texto en español, voz en inglés
	"susurro": {"Volverán.": "line_00"},
}

## Los hombres de la colina y la hueste comparten voz.
const ALIAS := {"colina": "hombre", "hueste": "hombre"}
## Razas con varias voces: carpetas de clips con las mismas frases.
const VARIANTS := {"enano": ["enano", "enano2", "enano3"]}


## who: id del que habla; decide cuál de las voces de su raza usa.
static func sound(race: String, text: String, who := "") -> String:
	race = String(ALIAS.get(race, race))
	if race == "hombre" and (TEXT.susurro as Dictionary).has(text):
		race = "susurro"
	var clip := String((TEXT.get(race, {}) as Dictionary).get(text, ""))
	if clip == "":
		return ""
	var sets: Array = VARIANTS.get(race, [race])
	return "voz_%s_%s" % [sets[0 if who == "" else absi(hash(who)) % sets.size()], clip]


## sonido -> [ruta], para samples.gd
static func files() -> Dictionary:
	var out := {}
	for race in TEXT:
		for dir in VARIANTS.get(race, [race]):
			for text in TEXT[race]:
				out["voz_%s_%s" % [dir, TEXT[race][text]]] = ["res://assets/audio/sfx/%s/%s.ogg" % [dir, TEXT[race][text]]]
	return out
