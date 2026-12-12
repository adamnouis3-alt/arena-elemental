## Ejércitos humanos, columnas con roles y tribus que vuelven a por su fortaleza.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const SG := preload("res://scripts/sim/siege.gd")
const Fm := preload("res://scripts/sim/formations.gd")

var w


func run(h) -> void:
	w = World.new(World.WORLD_SEED, true)
	w.set_meta("flyers_off", true)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	_human_army(h)
	_scattered_tribe(h)
	h.finished = true


func _human_army(h) -> void:
	h.eq(RW.holdings(w, "colina"), 1, "el Salón cuenta como base de los hombres")
	h.eq(RW.kind_for("colina", "cap"), "caballero_colina", "el caballero es el capitán")
	h.eq(RW.kind_for("colina", "arq"), "arquero_colina", "la hueste tiene arqueros propios")
	var r = RW.launch_raid(w, "colina")
	h.ok(r != null, "los hombres reúnen una hueste y salen del Salón")
	if r == null:
		return
	h.eq(String(r.st), "muster", "la reunión antecede a la marcha")
	h.eq(int(r.fr), -1, "la hueste parte de la ciudad humana")
	h.ok(String(w.last_msg()).find("reúnen una hueste") >= 0, "se anuncia la reunión de la hueste")
	w.P.pos = Vector3(float(r.x), w.ground_at(float(r.x), float(r.z), 200.0), float(r.z))
	w.spawning = true
	RW._raid_tick(w, RW.st(w), r, 0.1)
	w.spawning = false
	var men: Array = RW.members(w, String(r.id))
	h.ok(bool(r.phys), "la columna aparece formada al reunirse cerca del jugador")
	h.ok(men.size() > RW.patrol_size(w, "colina"), "el ejército supera a una patrulla (%d frente a %d)" % [men.size(), RW.patrol_size(w, "colina")])
	var captain := false
	var archer := false
	for o in men:
		captain = captain or (String(o.kind) == "caballero_colina" and String(o.sgr) == "cap")
		archer = archer or (String(o.kind) == "arquero_colina" and String(o.sgr) == "arc")
	h.ok(captain, "el capitán cabalga a la cabeza")
	h.ok(archer, "los arqueros tienen su puesto en la columna")
	var op: Dictionary = SG.st(w).ops[String(r.id)]
	h.ok(Fm.slots(op.F).size() == men.size(), "la formación asigna un puesto a cada combatiente")
	var hold: Array = RW.march(w, men[0], 1.0)
	h.eq(Vector2(float(hold[0]), float(hold[1])).length(), 0.0, "la columna espera reunida antes de partir")
	var d0 := Vector2(float(r.x), float(r.z)).distance_to(r.pts[2])
	RW._disband(w, r) # desde lejos, el mismo ejército continúa en modo abstracto
	RW._raid_tick(w, RW.st(w), r, RW.MUSTER_T + 1.0)
	h.eq(String(r.st), "march", "la hueste sale tras reunirse")
	var d1 := Vector2(float(r.x), float(r.z)).distance_to(Vector2(float(r.pts[2].x), float(r.pts[2].y)))
	h.ok(d1 < d0, "la hueste marcha hacia el campamento enemigo")


func _scattered_tribe(h) -> void:
	var s := RW.st(w)
	var home := int(s.home.elfo)
	RW.set_owner(w, home, "orco", "raid")
	RW._tribes_tick(w, s, 30.0)
	h.ok(s.tribes.has("elfo"), "perder la base convierte a los supervivientes en tribu")
	if not s.tribes.has("elfo"):
		return
	var t: Dictionary = s.tribes.elfo
	h.ok(Vector2(float(t.x), float(t.z)).distance_to(Vector2(float(w.camps[home].x), float(w.camps[home].z))) > 10.0, "el campamento de la tribu se desplaza")
	t.age = RW.REBUILD_T + 1.0
	t.strength = 10.0
	t.retry = 0.0
	RW._tribes_tick(w, s, 0.1)
	var retake = null
	for r in s.raids:
		if bool(r.get("retake", false)) and String(r.race) == "elfo":
			retake = r
	h.ok(retake != null, "la tribu reúne fuerza y prepara la reconquista")
	if retake != null:
		h.eq(int(retake.to), home, "la ofensiva vuelve a la fortaleza perdida")
		h.eq(String(retake.st), "muster", "la tribu se reúne antes de partir")
		RW._raid_tick(w, s, retake, RW.MUSTER_T + 1.0)
		h.eq(String(retake.st), "march", "la reconquista sale en marcha")
		RW.set_owner(w, home, "elfo", "rebuild")
		h.eq(RW.owner(w, home), "elfo", "la base vuelve a su raza cuando ganan")
		h.ok(not s.tribes.has("elfo"), "al recuperar su base la tribu vuelve a ser guarnición")
