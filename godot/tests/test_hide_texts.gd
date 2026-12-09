## Sin «Mostrar nombres y diálogos» no hay texto flotante sobre los personajes; `say` y las voces siguen funcionando.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Overlay := preload("res://scripts/game/mob_overlay.gd")
const RWV := preload("res://scripts/game/race_wars_visual.gd")
const Settings := preload("res://scripts/game/settings.gd")
const FxRoot := preload("res://scripts/game/fx_root.gd")
const DT := 1.0 / 30.0


func _vis_labels(n: Node) -> int:
	var c := 0
	for ch in n.get_children():
		if ch is Label3D and ch.visible and not ch.is_queued_for_deletion() and String(ch.text) != "!" and String(ch.text) != "?" and String(ch.text) != "Zzz":
			c += 1
		c += _vis_labels(ch)
	return c


func _all_labels(n: Node) -> int:
	var c := 0
	for ch in n.get_children():
		c += (1 if ch is Label3D else 0) + _all_labels(ch)
	return c


func run(h) -> void:
	h.ok(Settings.SCHEMA.has("show_texts") and Settings.SCHEMA.show_texts[1] == false, "la opción existe y viene apagada")
	Settings.show_texts = false
	var w = World.new()
	w.spawning = false
	var o: Dictionary = Mobs.mk_mob(w, "orco", w.P.pos.x + 4.0, w.P.pos.z, null, {"lvl": 5})
	var pet: Dictionary = Mobs.mk_mob(w, "lobo", w.P.pos.x + 3.0, w.P.pos.z, null, {"lvl": 5})
	pet.tame = true
	# nombre y nivel / etiqueta de mascota
	var ov = Overlay.new()
	ov.setup(o)
	ov.update(o, w.P.pos)
	h.eq(_vis_labels(ov), 0, "sin la opción no hay nombre ni nivel sobre la criatura")
	var ov2 = Overlay.new()
	ov2.setup(pet)
	ov2.update(pet, w.P.pos, "Tu lobo")
	h.eq(_vis_labels(ov2), 0, "ni la etiqueta de la mascota")
	# diálogos
	var rwv = RWV.new(null)
	RW.say(w, o, "Marchad, gusanos.")
	h.ok((RW.st(w).says as Array).any(func(x): return String(x.id) == String(o.id)), "say sigue guardando el dato")
	rwv._bubbles(w)
	h.eq(_vis_labels(rwv), 0, "sin la opción no hay bocadillo")
	# las voces siguen sonando desde el dato
	var got: Array = []
	var n = Sfx.new()
	n.sink = func(snd, _p, _o): got.append(snd)
	n.load_samples()
	n.update(w, DT, [])
	h.ok(got.has("voz_orco_line_00"), "la voz se oye aunque el texto esté oculto (%s)" % str(got))
	# con la opción, vuelven
	Settings.show_texts = true
	ov.update(o, w.P.pos)
	rwv._bubbles(w)
	h.ok(_vis_labels(ov) >= 1, "con la opción aparecen nombre y nivel")
	h.eq(_vis_labels(rwv), 1, "y el bocadillo")
	Settings.show_texts = false
	rwv._bubbles(w)
	h.eq(_vis_labels(rwv), 0, "al apagarla desaparecen")
	# textos de combate: daño, curación, palabras, estados...
	var fx = FxRoot.new()
	fx.setup(null)
	var p := Vector3(0, 1, 0)
	for ev in [{"n": 12.0, "e": "fuego"}, {"n": "¡Crítico!", "e": ""}, {"n": "Bloqueo", "e": ""}, {"n": "Esquiva", "e": ""}, {"n": "Inmune", "e": ""}, {"n": "Envenenado", "e": ""}, {"n": "+ piedra", "e": ""}, {"n": "¡Domado!", "e": ""}]:
		fx._floater(p, ev.n, ev.e)
	h.eq(_vis_labels(fx), 0, "sin la opción no hay cifras ni palabras de combate flotando")
	fx._floater(p, "!", "")
	h.eq(_all_labels(fx), 1, "pero el marcador de alerta «!» se queda")
	Settings.show_texts = true
	fx._floater(p, 12.0, "fuego")
	fx._floater(p, "¡Crítico!", "")
	h.ok(_all_labels(fx) >= 3, "con la opción vuelven las cifras y las palabras")
	Settings.show_texts = false
	fx.free()
	ov.free()
	ov2.free()
	rwv.free()
	h.finished = true
