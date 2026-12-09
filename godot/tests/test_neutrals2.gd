## Razas neutrales, parte 2: arma envainada y cabeceo, robo y esclavos como ofensas, reputación por jugador (cooperativo).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Neutrals := preload("res://scripts/sim/neutrals.gd")
const CalmPose := preload("res://scripts/game/calm_pose.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const Dip := preload("res://scripts/sim/diplomacy.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 30.0
var spot := Vector2.ZERO


class FakeCoop:
	extends RefCounted
	var sent: Array = []
	var remotes := {}

	func role() -> String:
		return "host"

	func my_id() -> String:
		return "host"

	func send(m: Dictionary) -> void:
		sent.append(m)

	func send_to(to: String, m: Dictionary) -> void:
		sent.append({"to": to, "m": m})

	func plist_remotes() -> Array:
		var a: Array = []
		for r in remotes.values():
			a.append({"id": r.id, "pos": r.pos, "alive": true, "local": false})
		return a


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
	_flags(h)
	_visual(h)
	_theft(h)
	_slaves(h)
	_coop(h)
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


func _targets_me(w, o: Dictionary) -> bool:
	Neutrals.ctx = o
	var n: int = w.plist().size()
	Neutrals.ctx = null
	return n > 0


func _flags(h) -> void:
	var w = _world(spot.x, spot.y)
	var elf: Dictionary = _mob(w, "elfo_gue", spot.x + 5.0, spot.y)
	var far_: Dictionary = _mob(w, "elfo_gue", spot.x + 60.0, spot.y)
	_step(w, 40)
	h.ok((int(elf.af) & Neutrals.AF_CALM) != 0, "el elfo tranquilo lleva el bit de arma envainada")
	h.ok((int(elf.af) & Neutrals.AF_NOD) != 0, "y cabecea al pasar cerca")
	h.ok((int(far_.af) & Neutrals.AF_NOD) == 0, "el lejano no cabecea")
	Combat.hurt(w, elf, 4.0, "", 0.0, 0.0, 0.0, null)
	Neutrals.flags(w)
	h.ok((int(elf.af) & Neutrals.AF_CALM) == 0, "al golpearlo se acaba la calma: arma fuera")
	h.ok((int(far_.af) & Neutrals.AF_CALM) != 0, "los lejanos siguen tranquilos")
	var gob: Dictionary = _mob(w, "gob_gue", spot.x - 5.0, spot.y)
	_step(w, 40)
	h.ok((int(gob.af) & Neutrals.AF_CALM) == 0, "un goblin nunca está «tranquilo»")


func _visual(h) -> void:
	# enano guerrero (hacha en la mano) y cuerpo de primitivas (enano explorador): la pasan a la cadera y la recuperan
	for kind in ["enano_gue", "enano_esc"]:
		var w = _world(spot.x, spot.y)
		var o: Dictionary = _mob(w, kind, spot.x + 5.0, spot.y)
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(kind)
		o.af = Neutrals.AF_CALM
		v.anim(o, 0.0, 0.0, DT)
		v.anim(o, 0.0, 0.0, DT)
		var st: Dictionary = v.get_meta("calm_st", {})
		h.ok(st.get("wn") is Node3D, "%s: se encontró el arma" % kind)
		h.ok(CalmPose.sheathed(v), "%s: tranquilo, el arma va a la cadera" % kind)
		o.af = 0
		v.anim(o, 0.0, 0.0, DT)
		h.ok(not CalmPose.sheathed(v), "%s: al enfadarse la saca" % kind)
		o.af = Neutrals.AF_CALM | Neutrals.AF_NOD
		for i in 10:
			v.anim(o, 0.0, 0.0, DT)
		h.ok(float(v.get_meta("calm_st").nod) > 0.0, "%s: el cabeceo avanza" % kind)
		v.queue_free()
	# elfo: la espada se queda en la vaina y, al enfadarse, sale con el clip draw
	var w2 = _world(spot.x, spot.y)
	var e: Dictionary = _mob(w2, "elfo_gue", spot.x + 5.0, spot.y)
	var ve = CreatureVisual.new()
	h.tree.root.add_child(ve)
	ve.setup("elfo_gue")
	e.af = Neutrals.AF_CALM
	ve.anim(e, 0.0, 0.0, DT)
	h.ok(ve.has_meta("elf_glb") and String(ve.get_meta("elf_glb").cur) != "guard", "elfo tranquilo: sin guardia")
	e.af = 0
	ve.anim(e, 0.0, 0.0, DT)
	h.eq(String(ve.get_meta("elf_glb").cur), "draw", "al enfadarse el elfo desenvaina (clip draw)")
	ve.queue_free()
	# caballero: cabecea
	var w3 = _world(spot.x, spot.y)
	var k: Dictionary = _mob(w3, "caballero_colina", spot.x + 5.0, spot.y)
	var vk = CreatureVisual.new()
	h.tree.root.add_child(vk)
	vk.setup("caballero_colina")
	k.af = Neutrals.AF_CALM | Neutrals.AF_NOD
	for i in 5:
		vk.anim(k, 0.0, 0.0, DT)
	h.ok(vk.has_meta("calm_st") and float(vk.get_meta("calm_st").nod) > 0.0, "el caballero cabecea")
	vk.queue_free()


func _theft(h) -> void:
	var w = _world(spot.x + 300.0, spot.y)
	w.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "elfo", "n": "Prueba", "alarm": 0.0, "i": 0})
	var guard: Dictionary = _mob(w, "elfo_gue", spot.x + 6.0, spot.y)
	var rw = load("res://scripts/sim/race_wars.gd")
	h.eq(Neutrals.on_theft(w, spot.x + 400.0, spot.y, "me"), "", "un cofre fuera de sus tierras no cuenta")
	var rep0: float = Neutrals.rep(w, "me", "elfo")
	h.eq(Neutrals.on_theft(w, spot.x, spot.y, "me"), "warn", "robar a la vista: primero un aviso")
	h.ok((rw.st(w).says as Array).any(func(x): return String(x.n).begins_with("¡Eh, tú!")), "el aviso se grita")
	h.ok(not _targets_me(w, guard), "tras el aviso aún no te atacan")
	h.ok(Neutrals.rep(w, "me", "elfo") < rep0, "baja un poco la fama")
	h.eq(Neutrals.on_theft(w, spot.x, spot.y, "me"), "anger", "robar otra vez: se enfadan")
	h.ok(_targets_me(w, guard), "y te atacan")
	h.ok((rw.st(w).says as Array).any(func(x): return String(x.n).begins_with("¡Ladrones!")), "gritan «¡Ladrones!»")
	var w2 = _world(spot.x + 300.0, spot.y)
	w2.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "enano", "n": "Prueba", "alarm": 0.0, "i": 0})
	h.eq(Neutrals.on_theft(w2, spot.x, spot.y, "me"), "unseen", "sin testigos solo pierdes un poco de fama")
	# el aviso caduca: pasado THEFT_T vuelve a ser aviso
	var w3 = _world(spot.x + 300.0, spot.y)
	w3.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "elfo", "n": "Prueba", "alarm": 0.0, "i": 0})
	_mob(w3, "elfo_gue", spot.x + 6.0, spot.y)
	Neutrals.on_theft(w3, spot.x, spot.y, "me")
	w3.T += Neutrals.THEFT_T + 5.0
	h.eq(Neutrals.on_theft(w3, spot.x, spot.y, "me"), "warn", "pasado el tiempo, otra vez aviso")


func _slaves(h) -> void:
	var w = _world(spot.x + 300.0, spot.y)
	w.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "enano", "n": "Prueba", "alarm": 0.0, "i": 0})
	var guard: Dictionary = _mob(w, "enano_gue", spot.x + 6.0, spot.y)
	var sl: Dictionary = _mob(w, "elfo_gue", spot.x + 2.0, spot.y)
	sl.bond = "esclavo"
	sl.bond_race = "elfo"
	sl.camp = 0
	var elf0: float = Neutrals.rep(w, "me", "elfo")
	var dw0: float = Neutrals.rep(w, "me", "enano")
	var cap = load("res://scripts/sim/captive_econ.gd")
	h.ok(cap.free_slave(w, sl), "liberas al esclavo")
	h.ok(Neutrals.rep(w, "me", "elfo") > elf0, "los elfos (la raza liberada) lo agradecen")
	h.ok(Neutrals.rep(w, "me", "enano") < dw0, "los enanos (los captores) se enfadan")
	h.ok(not _targets_me(w, guard), "primero solo un aviso")
	h.ok((load("res://scripts/sim/race_wars.gd").st(w).says as Array).any(func(x): return String(x.n).begins_with("¡Ese esclavo")), "gritan el aviso")
	var sl2: Dictionary = _mob(w, "elfo_gue", spot.x + 2.0, spot.y)
	sl2.bond = "esclavo"
	sl2.bond_race = "elfo"
	sl2.camp = 0
	cap.free_slave(w, sl2)
	h.ok(_targets_me(w, guard), "al liberar a otro, los captores atacan")
	# captores no neutrales: solo baja la fama, sin enfado de grupo
	var w2 = _world(spot.x + 300.0, spot.y)
	w2.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "orco", "n": "Prueba", "alarm": 0.0, "i": 0})
	var s3: Dictionary = _mob(w2, "enano_gue", spot.x + 2.0, spot.y)
	s3.bond = "esclavo"
	s3.bond_race = "enano"
	s3.camp = 0
	var o0: float = Neutrals.rep(w2, "me", "orco")
	cap.free_slave(w2, s3)
	h.ok(Neutrals.rep(w2, "me", "orco") < o0, "los orcos también te odian más")


func _coop(h) -> void:
	var w = _world(spot.x, spot.y)
	var fc := FakeCoop.new()
	fc.remotes["p2"] = {"id": "p2", "pos": Vector3(spot.x + 3.0, 0, spot.y)}
	w.set_meta("coop", fc)
	var me0: float = Neutrals.rep(w, "me", "elfo")
	Neutrals.add_rep(w, "p2", "elfo", -30.0)
	h.eq(Neutrals.rep(w, "me", "elfo"), me0, "la reputación del compañero no toca la tuya")
	h.eq(Neutrals.rep(w, "p2", "elfo"), -30.0, "la del compañero es suya")
	# recuperación por jugador
	for i in 3:
		w.T += 20.0
		Neutrals.tick(w, 20.0)
	h.ok(Neutrals.rep(w, "p2", "elfo") > -30.0, "se recupera sola")
	# a cada uno lo suyo: el invitado recibe solo sus tres números
	fc.sent.clear()
	Neutrals.add_rep(w, "p2", "elfo", -5.0)
	w.T += 5.0
	Neutrals.sync(w)
	h.eq(fc.sent.size(), 1, "un mensaje para el compañero")
	if fc.sent.size() == 1:
		h.eq(String(fc.sent[0].to), "p2", "dirigido a él")
		var arr: Array = fc.sent[0].m.r
		h.ok(arr.size() == 3 and int(arr[1]) < 0, "con sus tres reputaciones (colina, elfo, enano); la de elfos es negativa")
	fc.sent.clear()
	w.T += 5.0
	Neutrals.sync(w)
	h.eq(fc.sent.size(), 0, "sin cambios no se repite")
	# la instantánea de diplomacia no lleva la reputación del anfitrión
	var snap: Dictionary = Dip.snapshot(w)
	h.ok(not (snap.rel as Dictionary).keys().any(func(k): return String(k).contains(Dip.PLAYER)), "el snapshot no filtra la fama del anfitrión")
	# guardado del anfitrión
	var sv: Dictionary = Neutrals.save_data(w)
	var w2 = _world(spot.x, spot.y)
	Neutrals.load_data(w2, sv)
	h.eq(Neutrals.rep(w2, "p2", "elfo"), Neutrals.rep(w, "p2", "elfo"), "la reputación de los compañeros se guarda y se carga")
	Neutrals.load_data(w2, {"prep": {"x": {"elfo": "mal", "colina": 1e30}, "y": 5}})
	h.ok(Neutrals.rep(w2, "x", "elfo") == 0.0 and Neutrals.rep(w2, "x", "colina") <= 100.0, "datos corruptos del guardado: se ignoran o se acotan")
	# red: validación del invitado (nrep) y del anfitrión (nthf)
	var g = _world(spot.x, spot.y)
	Neutrals.on_msg(g, {"t": "nrep", "r": [10, "x", 5]}, "host", false)
	Neutrals.on_msg(g, {"t": "nrep", "r": [1, 2]}, "host", false)
	Neutrals.on_msg(g, {"t": "nrep", "r": "mal"}, "host", false)
	h.eq(Neutrals.rep(g, "me", "elfo"), 0.0, "mensajes mal formados: no cambian nada")
	Neutrals.on_msg(g, {"t": "nrep", "r": [-20, -50, 9999]}, "host", false)
	h.ok(Neutrals.rep(g, "me", "colina") == -20.0 and Neutrals.rep(g, "me", "elfo") == -50.0 and Neutrals.rep(g, "me", "enano") == 100.0, "bien formado: se aplica y se acota a ±100")
	Neutrals.on_msg(g, {"t": "nrep", "r": [0, 0, 0]}, "host", true) # un invitado no acepta nrep como anfitrión
	h.eq(Neutrals.rep(g, "me", "elfo"), -50.0, "el anfitrión no procesa nrep")
	# robo de un invitado
	w.camps.append({"x": spot.x, "z": spot.y, "R": 20.0, "civ": "elfo", "n": "Prueba", "alarm": 0.0, "i": 0})
	var guard: Dictionary = _mob(w, "elfo_gue", spot.x + 4.0, spot.y)
	var rw = load("res://scripts/sim/race_wars.gd")
	Neutrals.on_msg(w, {"t": "nthf", "x": spot.x, "z": spot.y}, "ghost", true)
	Neutrals.on_msg(w, {"t": "nthf", "x": "a", "z": spot.y}, "p2", true)
	Neutrals.on_msg(w, {"t": "nthf", "x": spot.x + 500.0, "z": spot.y}, "p2", true)
	Neutrals.on_msg(w, {"t": "nthf", "x": INF, "z": 0}, "p2", true)
	h.ok(not (rw.st(w).says as Array).any(func(x): return String(x.n).begins_with("¡Eh, tú!")), "robos inválidos (desconocido, lejos, no finito): ignorados")
	var p2rep: float = Neutrals.rep(w, "p2", "elfo")
	Neutrals.on_msg(w, {"t": "nthf", "x": spot.x, "z": spot.y}, "p2", true)
	h.ok((rw.st(w).says as Array).any(func(x): return String(x.n).begins_with("¡Eh, tú!")), "robo válido de un invitado: aviso")
	h.ok(Neutrals.rep(w, "p2", "elfo") < p2rep, "paga el invitado")
	h.eq(Neutrals.rep(w, "me", "elfo"), me0, "y no el anfitrión")
	var q2 := {"id": "p2", "pos": Vector3(spot.x + 3.0, 0, spot.y), "alive": true}
	Neutrals.on_msg(w, {"t": "nthf", "x": spot.x, "z": spot.y}, "p2", true)
	h.ok(Neutrals.hostile_to(w, guard, q2), "el segundo robo enfada al grupo contra ese invitado")
	h.ok(not Neutrals.hostile_to(w, guard, {"id": "me", "pos": w.P.pos, "alive": true, "local": true}), "pero no contra el anfitrión")
