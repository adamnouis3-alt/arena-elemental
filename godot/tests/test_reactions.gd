## Reacción al daño: razas que se reconocen, grupos que responden, animales que se defienden o huyen.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Wildlife := preload("res://scripts/sim/wildlife.gd")
const Retaliation := preload("res://scripts/sim/retaliation.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 30.0
var spot := Vector2.ZERO


func run(h) -> void:
	for i in 2000:
		var a := i * 0.43
		var r := 80.0 + i * 0.3
		var x := sin(a) * r
		var z := cos(a) * r
		if Terrain.biome(x, z) == "pradera" and Terrain.slope_at(x, z) < 0.18 and Terrain.ground(x, z) > 1.0:
			spot = Vector2(x, z)
			break
	h.ok(spot != Vector2.ZERO, "hay una pradera llana para las pruebas")
	if spot == Vector2.ZERO:
		h.finished = true
		return
	_retaliation(h)
	_deer(h)
	_factions(h)
	h.finished = true


func _world():
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(spot.x + 300.0, Terrain.ground(spot.x + 300.0, spot.y), spot.y)
	return w


func _mob(w, kind: String, x: float, z: float) -> Dictionary:
	return Mobs.mk_mob(w, kind, x, z, null, {"lvl": 1, "rar": 0})


func _step(w, n: int) -> void:
	for i in n:
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)


func _retaliation(h) -> void:
	var w = _world()
	var elf: Dictionary = _mob(w, "elfo_gue", spot.x, spot.y)
	var ally: Dictionary = _mob(w, "elfo_exp", spot.x + 5.0, spot.y)
	var wolf: Dictionary = _mob(w, "lobo", spot.x + 3.0, spot.y)
	Combat.hurt(w, elf, 4.0, "", 0.0, 0.0, 0.0, wolf)
	h.eq(String(elf.get("retaliate", "")), String(wolf.id), "el elfo se vuelve al lobo que lo hirió")
	h.eq(String(ally.get("retaliate", "")), String(wolf.id), "su aliado cercano se suma")
	var steer: Array = Retaliation.steer(w, elf, DT)
	h.ok(steer.size() == 4 and steer[3] == wolf, "la respuesta empieza en el siguiente paso de IA")
	var hp0: float = float(wolf.hp)
	_step(w, 45)
	var final_steer: Array = Retaliation.steer(w, elf, DT)
	h.ok(final_steer.size() == 4 or wolf.gone or float(wolf.dead) > 0.0, "el elfo persigue al lobo mientras siga vivo")
	h.ok(float(wolf.hp) < hp0, "el elfo llega y contraataca al lobo (%.1f → %.1f, distancia %.1f)" % [hp0, float(wolf.hp), elf.pos.distance_to(wolf.pos)])
	var pet: Dictionary = _mob(w, "lobo", spot.x + 12.0, spot.y)
	pet.tame = true
	pet.pord = {"o": "pas"}
	load("res://scripts/sim/pets.gd").pet_hurt(w, pet, 2.0, wolf)
	h.eq(String(pet.get("retaliate", "")), "", "una mascota en orden pasivo no contraataca")


func _deer(h) -> void:
	var w = _world()
	var herd: Array = Wildlife.spawn_herd(w, spot.x, spot.y, 3, {"lvl": 1, "rar": 0})
	var deer: Dictionary = herd[0]
	var orc: Dictionary = _mob(w, "orco_gue", spot.x + 3.0, spot.y)
	Combat.hurt(w, deer, 3.0, "", 0.0, 0.0, 0.0, orc)
	h.ok(float(deer.get("flee_t", 0.0)) > 0.0, "el ciervo huye al recibir el golpe")
	for mate in herd:
		if mate != deer:
			h.ok(float(mate.get("flee_t", 0.0)) > 0.0, "la manada huye con el ciervo herido")
	var d0 := Vector2(deer.pos.x - orc.pos.x, deer.pos.z - orc.pos.z).length()
	_step(w, 30)
	h.ok(Vector2(deer.pos.x - orc.pos.x, deer.pos.z - orc.pos.z).length() > d0 + 1.0, "se aleja del orco")


func _factions(h) -> void:
	var RW = load("res://scripts/sim/race_wars.gd")
	h.ok(RW.hostile("elfo", "orco") and RW.hostile("gob", "enano"), "las razas enemigas se reconocen")
	h.ok(not RW.hostile("elfo", "elfo") and not RW.hostile("elfo", "enano") and not RW.hostile("gob", "delfo"), "grupos de la misma raza y aliados no entran en guerra")
