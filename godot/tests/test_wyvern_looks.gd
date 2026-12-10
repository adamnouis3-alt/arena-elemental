## Wyvern gris: color estable por identificador, silla para el jinete y chillido grabado.
extends RefCounted

const StormRig := preload("res://scripts/game/storm_wyvern_rig.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Samples := preload("res://scripts/audio/samples.gd")


func run(h) -> void:
	h.eq(StormRig.coat_of(""), "", "sin identificador: el gris de siempre")
	h.eq(StormRig.coat_of("pet7"), StormRig.coat_of("pet7"), "mismo wyvern, mismo color")
	var seen := {}
	for i in 60:
		seen[StormRig.coat_of("w%d" % i)] = true
	h.eq(seen.size(), StormRig.COATS.size(), "salen todos los colores")
	for c in StormRig.COATS:
		if c != "":
			h.ok(ResourceLoader.exists(StormRig.COAT_DIR + c + ".jpg"), "textura " + c)
	var cv = CreatureVisual.new()
	cv.set_meta("coat_id", "w1")
	cv.setup("wyvern_gris")
	var seat = (cv.get_meta("mm_extra", {}) as Dictionary).get("seat")
	h.ok(seat is Node3D, "el wyvern tiene silla para el jinete")
	cv.free()
	for k in ["wyvern", "wyvern_gris"]:
		h.eq(String(Sfx.voice_for(k, "cry")[0]), "wyvern_screech", "grito de " + k)
	h.ok(JSON.stringify(Samples.new().get_script().get_script_constant_map()).contains("wyvern_screech_0.ogg"), "chillido grabado registrado")
	h.finished = true
