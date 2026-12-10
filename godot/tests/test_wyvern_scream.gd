## El chillido del wyvern asusta y debilita (scripts/sim/wyvern_scream.gd).
extends RefCounted

const Scream := preload("res://scripts/sim/wyvern_scream.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const World := preload("res://scripts/sim/world.gd")


func run(h) -> void:
	var w = World.new()
	w.playing = true
	w.spawning = false
	w.ents.clear()
	var p: Vector3 = w.P.pos
	var wy: Dictionary = Mobs.mk_mob(w, "wyvern_gris", p.x + 5, p.z)
	var near: Dictionary = Mobs.mk_mob(w, "lobo", p.x + 10, p.z)
	var far: Dictionary = Mobs.mk_mob(w, "lobo", p.x + 200, p.z)
	var dm := float(near.dm)
	Scream.scream(w, wy)
	h.ok(float(w.P.get_meta("scr_weak", 0.0)) > 0.0, "el jugador cercano queda débil")
	h.ok(float(w.P.get_meta("fear_spd", 1.0)) < 1.0, "y va más lento")
	h.ok(float(near.get("scr_fear", 0.0)) > 0.0, "la criatura cercana se asusta")
	h.ok(Scream.flee_dir(near).x > 0.0, "huye alejándose del chillido")
	h.ok(float(near.dm) < dm, "y pega menos")
	h.eq(float(far.get("scr_fear", 0.0)), 0.0, "la lejana no se entera")
	h.eq(float(wy.get("scr_fear", 0.0)), 0.0, "el wyvern no se asusta de sí mismo")
	h.eq(Scream.dmg_k(w, "me"), Scream.WEAK_K, "tus golpes pegan menos")
	h.eq(Scream.dmg_k(w, near), 1.0, "los golpes entre criaturas no se descuentan dos veces")
	Scream.scream(w, wy)
	h.ok(absf(float(near.dm) - dm * Scream.WEAK_K) < 0.001, "dos chillidos no acumulan")
	wy.dead = true
	for i in 90:
		Scream.tick(w, 0.1)
	h.ok(absf(float(near.dm) - dm) < 0.001, "recupera su daño")
	h.eq(Scream.dmg_k(w, "me"), 1.0, "y tú el tuyo")
	var pet: Dictionary = Mobs.mk_mob(w, "wyvern_gris", p.x + 3, p.z)
	pet.tame = true
	Scream.scream(w, pet)
	h.eq(float(w.P.get_meta("scr_weak", 0.0)), 0.0, "tu mascota no te asusta")
	h.finished = true
