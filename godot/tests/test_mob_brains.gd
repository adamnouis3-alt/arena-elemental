## IA de araña, escorpión y Dragón Negro: retirada, flanqueo, telaraña y elección de objetivo.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Roles := preload("res://scripts/sim/creature_roles.gd")
const Fly := preload("res://scripts/sim/flyers.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Shadow := preload("res://scripts/sim/shadow_riders.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


func run(h) -> void:
	_spider_retreat(h)
	_group_flank(h)
	_web_slow(h)
	_scorpion_flank(h)
	_dragon_threat(h)
	_dragon_landing(h)
	h.finished = true


func _spider_retreat(h) -> void:
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(0, Terrain.ground(0, 0), 0)
	var o: Dictionary = Mobs.mk_mob(w, "arana", 6, 0, "spider_retreat", {"lvl": 1, "rar": 0})
	w.bushes.append({"x": 11.0, "z": 0.0, "h": 1.0, "removed": false})
	var a := {"tid": "me", "cx": 6.0, "cz": 0.0, "c": false, "st": "retreat"}
	var r: Array = Roles._spider_retreat(w, o, a, 1.0 / 60.0)
	h.ok(r[0] > 0.0, "araña herida avanza hacia la cobertura")
	h.ok((o.pos.x - w.P.pos.x) * r[0] > 0.0, "araña herida se aleja del objetivo")


func _group_flank(h) -> void:
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(0, Terrain.ground(0, 0), 0)
	var a: Dictionary = Mobs.mk_mob(w, "arana", -4, 0, "spider_a", {"lvl": 1, "rar": 0})
	var b: Dictionary = Mobs.mk_mob(w, "arana", 4, 0, "spider_b", {"lvl": 1, "rar": 0})
	a.role = "ambusher"
	b.role = "ambusher"
	a.amb = {"st": "hide", "t": 0.0, "tid": "", "c": false}
	b.amb = {"st": "hide", "t": 0.0, "tid": "", "c": false}
	Roles._start_pounce(w, a, a.amb, w.plist()[0])
	Roles._start_pounce(w, b, b.amb, w.plist()[0])
	h.ok(absf(float(a.amb.slot) - float(b.amb.slot)) > 1.0, "arañas del grupo reciben lados distintos")


func _web_slow(h) -> void:
	var w = World.new()
	Roles._web_slow(w, w.plist()[0])
	h.near(float(w.P.get_meta("fear_spd", 1.0)), 0.55, 0.001, "la telaraña ralentiza al jugador")
	for i in 180:
		Shadow.fear_tick(w, 1.0 / 60.0)
	h.near(float(w.P.get_meta("fear_spd", 1.0)), 1.0, 0.001, "la telaraña deja de ralentizar al agotarse")


func _scorpion_flank(h) -> void:
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(0, Terrain.ground(0, 0), 0)
	w.P.yaw = 0.0 # el objetivo mira siempre hacia +z
	var o: Dictionary = Mobs.mk_mob(w, "escorpion", 0, 8, "scorpion_flank", {"lvl": 1, "rar": 0})
	for i in 600:
		var r: Array = Roles._scorpion(w, o, 1.0 / 60.0)
		o.pos.x += float(r[0]) * DT * float(r[2])
		o.pos.z += float(r[1]) * DT * float(r[2])
	h.ok(o.pos.z < -3.0, "escorpión rodea al objetivo y llega a su espalda (z %.1f, x %.1f)" % [o.pos.z, o.pos.x])


func _dragon_threat(h) -> void:
	var w = World.new()
	w.P.pos = Vector3(3, 0, 0) # más cerca de la guarida, pero no le ha hecho daño
	var cn = Coop.new(w)
	var remote: Dictionary = cn.add_remote("atacante", "Atacante")
	remote.pos = Vector3(18, 0, 0)
	var boss := {"id": "dragon", "pos": Vector3.ZERO, "threat": {"atacante": {"d": 30.0, "t": w.T}}}
	var target: Array = Mobs.boss_target(w, boss, {"x": 0.0, "z": 0.0})
	h.eq(String(target[0].id), "atacante", "el dragón prioriza a quien más daño le hizo")
	cn.shutdown()


func _dragon_landing(h) -> void:
	var w = World.new()
	var target := {"pos": Vector3(240, Terrain.ground(240, 0), 0)}
	var p: Array = Fly._landing_spot(w, target, 1.0, 0.0)
	h.ok(p.is_empty() or Terrain.slope_at(float(p[0]), float(p[1])) <= Fly.DRG_LAND_SLOPE,
		"el dragón elige suelo llano o no aterriza")


const DT := 1.0 / 60.0
