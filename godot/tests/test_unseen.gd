## Opciones → «Los enemigos no me ven»: nadie te toma como objetivo; al quitarlo, vuelven a verte.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Settings := preload("res://scripts/game/settings.gd")


func run(h) -> void:
	var before: bool = World.unseen
	var w = World.new(World.WORLD_SEED, true)
	w.P.pos = Vector3(60.0, w.ground_at(60.0, 60.0, 40.0), 60.0)
	h.eq(Settings.defaults().get("unseen"), false, "apagado de fábrica")
	h.ok(Settings.sanitize({"unseen": true}).unseen, "la opción se conserva al cargar")
	var foes: Array = []
	for k in ["caballero_espectral", "orco", "lobo", "jinete_espectral"]:
		var o: Dictionary = Mobs.mk_mob(w, k, 63.0 + foes.size(), 62.0, null, {"rar": 0})
		o.angry = 30.0
		foes.append(o)
	World.unseen = false
	h.ok(foes.all(func(o): return Mobs.target_for(w, o)[0] != null), "sin la opción te toman como objetivo")
	World.unseen = true
	h.ok(foes.all(func(o): return Mobs.target_for(w, o)[0] == null), "con la opción ninguno te elige")
	var hp: float = w.P.hp
	w.playing = true
	for i in 240:
		w.sim(1.0 / 30.0)
	h.eq(float(w.P.hp), hp, "8 s rodeado sin recibir daño")
	h.ok(w.plist()[0].unseen, "sigue contando para que aparezcan criaturas")
	World.unseen = before
	h.finished = true
