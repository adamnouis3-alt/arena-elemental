## Territorio, represalia y hambre del wyvern y del Dragón Negro (flyer_roam.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Roam := preload("res://scripts/sim/flyer_roam.gd")
const Coop := preload("res://scripts/net/coop.gd")
const RefData := preload("res://scripts/data/ref_data.gd")

const DT := 0.1


func run(h) -> void:
	_territory(h)
	_revenge(h)
	_hunger(h)
	h.finished = true


func _world():
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.P.dead = 100.0
	w.P.pos = Vector3(9000, 0, 9000)
	return w


func _territory(h) -> void:
	var w = _world()
	var fl := [Mobs.mk_mob(w, "wyvern", -220, -180, "territory_wyvern"), Mobs.mk_mob(w, "dragon_negro", 210, 170, "territory_dragon")]
	for o in fl:
		var home := Vector2(o.home.x, o.home.z)
		var far := 0.0
		for i in 6000: # diez minutos simulados en calma
			w.T += DT
			Mobs.update_boss(w, o, DT, w.T)
			far = maxf(far, Vector2(o.pos.x, o.pos.z).distance_to(home))
		h.ok(far <= float(Roam.HOME_R[o.kind]) + 0.2, "%s permanece en su territorio en diez minutos (%.1f m)" % [o.kind, far])


func _revenge(h) -> void:
	var w = _world()
	var cn = Coop.new(w)
	var remote: Dictionary = cn.add_remote("atacante", "Atacante")
	remote.pos = Vector3(190, 0, 120)
	var o: Dictionary = Mobs.mk_mob(w, "wyvern", 0, 0, "revenge_wyvern")
	o.threat = {"atacante": {"d": 40.0, "t": w.T}}
	var pick: Array = Roam.pick(w, o, o.home)
	h.eq(String(pick[0].id) if pick[0] != null else "", "atacante", "persigue al atacante aunque salga del alcance de visión")
	remote.pos = Vector3(500, 0, 0)
	pick = Roam.pick(w, o, o.home)
	h.eq(pick[0], null, "abandona cuando el atacante rebasa la correa territorial")
	cn.shutdown()
	var w2 = _world()
	var attacker: Dictionary = Mobs.mk_mob(w2, "orco_gue", 12, 0, "raider_orc", {"lvl": 1, "rar": 0})
	var ally: Dictionary = Mobs.mk_mob(w2, "orco_arq", 42, 0, "raider_ally", {"lvl": 1, "rar": 0})
	var d: Dictionary = Mobs.mk_mob(w2, "wyvern", 0, 0, "group_revenge")
	d.threat = {String(attacker.id): {"d": 20.0, "t": w2.T}}
	pick = Roam.pick(w2, d, d.home)
	h.eq(RefData.civ_of(String(pick[0].npc.kind)) if pick[0] != null and pick[0].has("npc") else "", "orco", "responde contra el grupo de la raza que lo hirió")


func _hunger(h) -> void:
	var w = _world()
	var o: Dictionary = Mobs.mk_mob(w, "dragon_negro", 0, 0, "hungry_dragon")
	var prey: Dictionary = Mobs.mk_mob(w, "ciervo", 1, 0, "prey_deer", {"lvl": 1, "rar": 0})
	var h0 := float(o.get("hunger", 0.35))
	Roam.hunger(w, o, 1.0, 1.0)
	h.ok(float(o.hunger) > h0, "el hambre sube con el tiempo")
	o.hstate = "hunt"
	h.near(Roam.leash(o), float(Roam.HOME_R[o.kind]) + Roam.HUNT_R, 0.001, "la caza solo amplía el territorio por su radio")
	o.hstate = ""
	var saw_strike := false
	var saw_eat := false
	for i in 300:
		w.T += 1.0
		Roam.hunger(w, o, 1.0, w.T)
		if String(o.get("hstate", "")) == "strike":
			saw_strike = true
		if String(o.get("hstate", "")) == "eat":
			saw_eat = true
			break
	h.ok(saw_strike, "al empezar la caza avisa con pose y marcador")
	h.ok(prey.gone and not w.carcasses.is_empty(), "caza un animal y deja una carroña visible")
	h.ok(saw_eat and int(o.pose) in [0, 2], "aterriza y come con mordiscos visibles")
	for i in 20:
		w.T += 1.0
		Roam.hunger(w, o, 1.0, w.T)
	h.near(float(o.hunger), 0.083, 0.001, "la comida baja el hambre")
