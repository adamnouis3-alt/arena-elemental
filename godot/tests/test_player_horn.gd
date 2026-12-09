## Cuerno del jugador (player_horn.gd, tecla 9): sonido de la raza, enfriamiento, mascotas que vuelven,
## enemigos débiles que huyen y validación del mensaje de un invitado.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Horn := preload("res://scripts/sim/player_horn.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


func new_world() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.day_t = 0.3
	var x := 60.0
	var z := 0.0
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)
	w.P.adm.god = true
	w.P.lvl = 20
	return w


func horns(w) -> Array:
	return w.events.filter(func(e): return String(e.get("k", "")) == "horn")


func foe(w, kind: String, dx: float, lvl: int, angry := true) -> Dictionary:
	var o: Dictionary = Mobs.mk_mob(w, kind, w.P.pos.x + dx, w.P.pos.z, null, {"lvl": lvl, "rar": 0})
	o.lvl = lvl
	o.angry = 30.0 if angry else 0.0
	return o


func run(h) -> void:
	var w = new_world()
	h.eq(Horn.fac_for(true), "elfo", "con el elfo suena el cuerno de plata")
	h.eq(Horn.fac_for(false), "colina", "con el héroe suena el cuerno de los hombres")
	h.ok(Horn.blow(w, "elfo"), "se toca el cuerno")
	var e: Array = horns(w)
	h.eq(e.size(), 1, "un sonido de cuerno")
	h.eq(String(e[0].get("fac", "")) if e.size() else "", "elfo", "el cuerno es el de la raza elegida")
	h.ok(not Horn.blow(w, "elfo"), "enfriamiento: no se puede tocar otra vez enseguida")
	h.eq(horns(w).size(), 1, "sin segundo sonido durante el enfriamiento")
	w.T += Horn.CD + 0.1
	h.ok(Horn.blow(w, "colina"), "pasado el enfriamiento se vuelve a tocar")

	# mascotas: vuelven contigo
	w = new_world()
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", w.P.pos.x + 3, w.P.pos.z, null, {"lvl": 1, "rar": 0})
	Pets.tame_ent(w, wolf, "host")
	Pets.add_pet(w, wolf.id, wolf.kind)
	load("res://scripts/sim/pet_orders.gd").order_all(w, "esp")
	Horn.blow(w, "colina")
	h.eq(String(wolf.pord.o), "ven", "la mascota vuelve contigo al oír el cuerno")

	# enemigos: solo huyen los débiles que pelean cerca; jefes de grupo, fuertes, tranquilos y lejanos no
	w = new_world()
	var weak := foe(w, "gob_gue", 6.0, 5)
	var strong := foe(w, "gob_gue", -6.0, 25)
	var calm := foe(w, "gob_gue", 0.0, 5, false)
	var lead := foe(w, "gob_rey", 8.0, 5)
	var far := foe(w, "gob_gue", Horn.SCARE_R + 10.0, 5)
	Horn.blow(w, "colina")
	h.ok(float(weak.get("flee", 0.0)) > 0.0, "un goblin débil y enfadado huye")
	h.ok(float(strong.get("flee", 0.0)) <= 0.0, "uno más fuerte que tú no huye")
	h.ok(float(calm.get("flee", 0.0)) <= 0.0, "uno que no pelea no huye")
	h.ok(float(lead.get("flee", 0.0)) <= 0.0, "el rey no huye")
	h.ok(float(far.get("flee", 0.0)) <= 0.0, "uno lejos no lo oye")

	# mensaje de un invitado: se valida
	w = new_world()
	Horn.apply(w, {"t": "phorn", "x": 1e9, "z": -1e9, "y": 0.0, "lvl": 99999, "fac": "dragon"})
	e = horns(w)
	h.eq(e.size(), 1, "el anfitrión toca el cuerno del invitado")
	if e.size():
		h.eq(String(e[0].fac), "colina", "raza desconocida: cuerno de los hombres")
		h.ok(absf(float(e[0].x)) <= 5000.0 and absf(float(e[0].z)) <= 5000.0, "posición acotada")
	h.finished = true
