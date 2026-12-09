## Colina, elfos y enanos son neutrales con el jugador: no atacan sin motivo y se enfadan solo por una causa.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Neutrals := preload("res://scripts/sim/neutrals.gd")
const Dip := preload("res://scripts/sim/diplomacy.gd")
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
	_passing(h)
	_hit(h)
	_fade(h)
	_trespass(h)
	_goblin(h)
	_sight(h)
	h.finished = true


func _world(px: float, pz: float):
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(px, Terrain.ground(px, pz), pz)
	return w


func _mob(w, kind: String, x: float, z: float) -> Dictionary:
	return Mobs.mk_mob(w, kind, x, z, null, {"lvl": 1, "rar": 0})


func _step(w, n: int) -> void:
	for i in n:
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)
		Neutrals.tick(w, DT)


## ¿Ve el jugador la criatura o como objetivo? (el filtro de plist con ctx)
func _targets_me(w, o: Dictionary) -> bool:
	Neutrals.ctx = o
	var n: int = w.plist().size()
	Neutrals.ctx = null
	return n > 0


func _passing(h) -> void:
	for kind in ["elfo_gue", "enano_gue", "soldado_colina"]:
		var w = _world(spot.x, spot.y)
		var o: Dictionary = _mob(w, kind, spot.x + 6.0, spot.y)
		h.ok(not _targets_me(w, o), "%s no te elige objetivo" % kind)
		var hp0: float = w.P.hp
		_step(w, 150)
		h.eq(float(w.P.hp), hp0, "%s pasa a tu lado sin herirte" % kind)
		h.ok(float(o.angry) <= 0.0 and int(o.get("aws", 0)) < 2 and String(o.get("retaliate", "")) == "", "%s sin enfado ni marcador de alerta" % kind)


func _hit(h) -> void:
	var w = _world(spot.x, spot.y)
	var elf: Dictionary = _mob(w, "elfo_gue", spot.x + 3.0, spot.y)
	var ally: Dictionary = _mob(w, "elfo_exp", spot.x + 10.0, spot.y)
	var far_: Dictionary = _mob(w, "elfo_gue", spot.x + 200.0, spot.y)
	var other: Dictionary = _mob(w, "enano_gue", spot.x + 6.0, spot.y)
	var rep0: float = Dip.rel(w, Dip.PLAYER, "elfo")
	Combat.hurt(w, elf, 4.0, "", 0.0, 0.0, 0.0, null)
	h.ok(_targets_me(w, elf), "el elfo golpeado te elige objetivo")
	h.ok(_targets_me(w, ally), "su grupo cercano también")
	h.ok(not _targets_me(w, far_), "los elfos lejanos no se enteran")
	h.ok(not _targets_me(w, other), "los enanos tampoco")
	h.ok(Dip.rel(w, Dip.PLAYER, "elfo") < rep0, "baja la reputación con los elfos")
	_step(w, 60)
	h.ok(float(ally.angry) > 0.0 and int(ally.aws) >= 2, "el aliado muestra el marcador de alerta")
	h.eq(String(elf.get("retaliate", "")), "me", "el golpeado responde contra ti")
	var rw = load("res://scripts/sim/race_wars.gd")
	var said := false
	for x in rw.st(w).says:
		if String(x.id) == String(elf.id) and String(x.n).begins_with("¡Nos atacan"):
			said = true
	h.ok(said, "el elfo grita al volverse hostil")


func _fade(h) -> void:
	var w = _world(spot.x, spot.y)
	var elf: Dictionary = _mob(w, "elfo_gue", spot.x + 3.0, spot.y)
	Combat.hurt(w, elf, 4.0, "", 0.0, 0.0, 0.0, null)
	h.ok(_targets_me(w, elf), "enfadado tras el golpe")
	w.P.pos = Vector3(spot.x + 150.0, w.P.pos.y, spot.y) # te alejas
	for i in 3:
		w.T += 15.0
		Neutrals.tick(w, 1.0)
	h.ok(not _targets_me(w, elf), "el enfado se acorta al alejarte sin volver a golpear")
	var rep: float = Dip.rel(w, Dip.PLAYER, "elfo")
	for i in 10:
		w.T += 20.0
		Neutrals.tick(w, 20.0)
	h.ok(Dip.rel(w, Dip.PLAYER, "elfo") > rep, "la reputación se recupera con el tiempo")
	# un enfado seguido (sin alejarte) caduca a los ANGER_T s
	var w2 = _world(spot.x, spot.y)
	var e2: Dictionary = _mob(w2, "enano_gue", spot.x + 3.0, spot.y)
	Combat.hurt(w2, e2, 4.0, "", 0.0, 0.0, 0.0, null)
	w2.T += Neutrals.ANGER_T + 5.0
	Neutrals.tick(w2, 1.0)
	h.ok(not _targets_me(w2, e2), "pasado el tiempo vuelven a ser neutrales")


func _trespass(h) -> void:
	var w = _world(spot.x, spot.y)
	w.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "elfo", "n": "Prueba", "alarm": 0.0, "i": 0})
	var guard: Dictionary = _mob(w, "elfo_gue", spot.x + 8.0, spot.y)
	var rw = load("res://scripts/sim/race_wars.gd")
	_step(w, 20)
	var warned := false
	for x in rw.st(w).says:
		if String(x.n).begins_with("¡Fuera de nuestras murallas"):
			warned = true
	h.ok(warned, "dentro de las murallas te avisan")
	h.ok(not _targets_me(w, guard), "tras el aviso aún no te atacan")
	w.T += Neutrals.WARN_T + 1.0
	_step(w, 20)
	h.ok(_targets_me(w, guard), "si no sales, se vuelven hostiles")
	# si sales a tiempo no pasa nada
	var w2 = _world(spot.x, spot.y)
	w2.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "enano", "n": "Prueba", "alarm": 0.0, "i": 0})
	var g2: Dictionary = _mob(w2, "enano_gue", spot.x + 8.0, spot.y)
	_step(w2, 20)
	w2.P.pos = Vector3(spot.x + 90.0, w2.P.pos.y, spot.y)
	w2.T += Neutrals.WARN_T + 1.0
	_step(w2, 20)
	h.ok(not _targets_me(w2, g2), "si sales a tiempo, sigue la paz")


func _goblin(h) -> void:
	var w = _world(spot.x, spot.y)
	var g: Dictionary = _mob(w, "gob_gue", spot.x + 5.0, spot.y)
	h.ok(_targets_me(w, g), "el goblin sí te elige objetivo")
	var o: Dictionary = _mob(w, "orco", spot.x - 5.0, spot.y)
	h.ok(_targets_me(w, o), "el orco también")
	var e: Dictionary = _mob(w, "elfo_oscuro_gue" if Ref_has("elfo_oscuro_gue") else "delfo_gue", spot.x, spot.y + 5.0)
	h.ok(_targets_me(w, e), "el elfo oscuro también")
	var hp0: float = w.P.hp
	_step(w, 240)
	h.ok(float(w.P.hp) < hp0 or int(g.get("aws", 0)) >= 2 or float(g.angry) > 0.0, "el goblin te ataca o te da la alarma")


func Ref_has(k: String) -> bool:
	return load("res://scripts/data/ref_data.gd").mob(k).size() > 0


func _sight(h) -> void:
	var w = _world(spot.x, spot.y)
	var d = Dip
	d.add(w, d.PLAYER, "enano", -50.0)
	var e: Dictionary = _mob(w, "enano_gue", spot.x + 10.0, spot.y)
	_step(w, 20)
	h.ok(not _targets_me(w, e), "con mala fama primero gritan")
	var rw = load("res://scripts/sim/race_wars.gd")
	var shouted := false
	for x in rw.st(w).says:
		if String(x.n).begins_with("¡Ese es el criminal"):
			shouted = true
	h.ok(shouted, "te reciben con un grito")
	w.T += Neutrals.SIGHT_T + 1.0
	_step(w, 20)
	h.ok(_targets_me(w, e), "y luego atacan a la vista")
