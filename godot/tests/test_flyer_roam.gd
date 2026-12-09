## Wyvern y Dragón Negro recorren el mapa, cazan PNJ armados y vuelven a descansar (flyer_roam.gd, petición del
## usuario). Sin jugador cerca: patrullan lejos de su guarida, vuelan (y > 0), no salen del mapa y no se quedan
## clavados; un orco puesto a su paso recibe daño (picado, pasada, aliento u orbes).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const DragonLair := preload("res://scripts/world/dragon_lair.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Roam := preload("res://scripts/sim/flyer_roam.gd")
const T := preload("res://scripts/world/terrain.gd")

const DT := 0.1


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	DragonLair.place(w)
	w.spawning = false
	w.playing = true
	w.P.adm.noai = false
	var fl: Array = []
	for o in w.ents:
		if o.kind == "wyvern" or o.kind == "dragon_negro":
			fl.append(o)
	h.eq(fl.size(), 2, "hay un wyvern y un dragón negro")
	if fl.size() != 2:
		h.finished = true
		return
	# el jugador, lejos de los dos
	w.P.pos = Vector3(-300.0, 0.0, -300.0)
	w.P.pos.y = w.ground_at(-300.0, -300.0, 100.0)
	w.P.adm.god = true
	var home: Dictionary = {}
	var far := {}
	var air := {}
	var maxy := {}
	for o in fl:
		home[o.id] = Vector2(o.home.x, o.home.z)
		far[o.id] = 0.0
		air[o.id] = 0.0
		maxy[o.id] = 0.0
	# 150 s de patrulla
	for step in 1500:
		w.sim(DT)
		for o in fl:
			var d: float = Vector2(o.pos.x, o.pos.z).distance_to(home[o.id])
			far[o.id] = maxf(far[o.id], d)
			maxy[o.id] = maxf(maxy[o.id], float(o.y))
			if float(o.y) > 3.0:
				air[o.id] += DT
			var lim: float = T.S / 2.0
			if absf(o.pos.x) > lim or absf(o.pos.z) > lim:
				h.ok(false, "%s salió del mapa" % o.kind)
	for o in fl:
		print("  roam ", o.kind, " far=", snappedf(far[o.id], 1), " air=", snappedf(air[o.id], 1), " maxy=", snappedf(maxy[o.id], 1), " st=", o.get("rm", {}).get("st", ""))
		h.ok(far[o.id] > 120.0, "%s se aleja de su guarida (máx %.0f m)" % [o.kind, far[o.id]])
		h.ok(air[o.id] > 30.0, "%s vuela un buen rato (%.0f s)" % [o.kind, air[o.id]])
		h.ok(maxy[o.id] > 10.0, "%s sube de verdad (%.0f m)" % [o.kind, maxy[o.id]])
		h.ok(o.hp > 0.0 and not o.dead, "%s sigue vivo" % o.kind)
	# presa: un orco justo debajo del wyvern
	var wy = fl[0] if fl[0].kind == "wyvern" else fl[1]
	var px: float = wy.pos.x + 26.0
	var pz: float = wy.pos.z
	var orc = Mobs.mk_mob(w, "orco", px, pz, "")
	h.ok(orc != null, "se crea el orco de prueba")
	if orc != null:
		orc.hp = 4000.0
		orc.max = 4000.0
		orc.tame = false
		var hp0: float = orc.hp
		var near := false
		for step in 900:
			w.sim(DT)
			if Roam.is_prey(w, orc) and Vector2(wy.pos.x - orc.pos.x, wy.pos.z - orc.pos.z).length() < 60.0:
				near = true
		h.ok(orc.hp < hp0, "el wyvern hiere a un PNJ armado (%.0f → %.0f)" % [hp0, orc.hp])
		h.ok(near or orc.hp < hp0, "el wyvern se acercó al PNJ")
	# el flyer no es presa de sí mismo ni de los pueblerinos
	for e in w.ents:
		if e.kind == "wyvern" or e.kind == "dragon_negro":
			h.ok(not Roam.is_prey(w, e), "%s no es presa" % e.kind)
	h.finished = true
