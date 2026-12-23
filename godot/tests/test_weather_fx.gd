## Efectos del clima (weather_effects.gd): rayos que dañan, parten árboles y rompen madera; tornado que arrastra
## criaturas; frío, calor, arena, granizo y nieve sobre el jugador y las criaturas; elementos según el tiempo.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Wx := preload("res://scripts/sim/weather.gd")
const Fx := preload("res://scripts/sim/weather_effects.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Building := preload("res://scripts/sim/building.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(0, 3, 8)
	w.set_meta("wx_hazards", true)
	return w


func run(h) -> void:
	# sin la meta de peligros no pasa nada
	var w0 = World.new()
	var t0 := {"x": 40.0, "z": 40.0, "i": 0, "removed": false}
	w0.trees.append(t0)
	Fx.strike(w0, Vector3(40, 0, 40), 0.0)
	h.eq(t0.removed, false, "no hazards: lightning breaks nothing")
	h.near(Fx.elem_mul(w0, "fuego"), 1.0, 1e-9, "no hazards: elements unchanged")

	# ---- rayo ----
	var w = _world()
	var tr := {"x": 40.0, "z": 40.0, "i": 0, "removed": false}
	w.trees.append(tr)
	h.eq(Fx.strike_target(w, 45, 43), Vector2(40, 40), "lightning goes for the nearest tree")
	h.eq(Fx.strike_target(w, 80, 80), Vector2(80, 80), "no tree near: falls where it was")
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", 43, 40, null, {"lvl": 1, "rar": 0})
	var hp0: float = wolf.hp
	Building.add_piece(w, {"id": "p1", "type": "pared", "x": 40.0, "y": Terrain.ground(40, 40), "z": 39.0, "r": 0})
	Building.add_piece(w, {"id": "p2", "type": "muro", "x": 40.0, "y": Terrain.ground(40, 40), "z": 50.0, "r": 0})
	Building.add_piece(w, {"id": "p3", "type": "muro", "x": 41.0, "y": Terrain.ground(40, 40), "z": 40.0, "r": 0})
	var fires0: int = w.fire_patches.size()
	Fx.strike(w, Vector3(40, Terrain.ground(40, 40), 40), 0.0)
	h.ok(wolf.hp < hp0, "lightning hurts a creature nearby (%f → %f)" % [hp0, wolf.hp])
	h.eq(tr.removed, true, "lightning splits the tree")
	h.ok(w.fire_patches.size() > fires0, "the struck tree catches fire")
	h.eq(Building.pieces(w).has("p1"), false, "lightning breaks a wooden wall")
	h.eq(Building.pieces(w).has("p2"), true, "a stone wall 10 m away survives lightning")
	h.eq(Building.pieces(w).has("p3"), false, "a stone wall right where it falls is destroyed")
	# con diluvio el árbol no arde
	var w2 = _world()
	var tr2 := {"x": 60.0, "z": 60.0, "i": 0, "removed": false}
	w2.trees.append(tr2)
	Fx.strike(w2, Vector3(60, 0, 60), 1.0)
	h.eq(w2.fire_patches.size(), 0, "no fire under a downpour")

	# ---- tornado ----
	var wt = _world()
	Wx.force(wt, "tornado")
	var tor: Dictionary = Wx.state(wt).tor
	tor.x = 100.0
	tor.z = 100.0
	tor.a = 1.0
	var boar: Dictionary = Mobs.mk_mob(wt, "jabali", 110, 100, null, {"lvl": 1, "rar": 0})
	var tt := {"x": 103.0, "z": 100.0, "i": 0, "removed": false}
	wt.trees.append(tt)
	Fx.tornado_tick(wt, tor, 0.1)
	h.ok(absf(boar.kx) + absf(boar.kz) > 0.1, "tornado drags creatures")
	h.eq(tt.removed, true, "tornado uproots trees")

	# ---- jugador ----
	var wp = _world()
	wp.P.adm.god = false
	Wx.force(wp, "ventisca")
	Wx.state(wp).w = 1.0
	var hp1: float = wp.P.hp
	for i in 60 * 6:
		Wx.update(wp, DT)
	h.ok(wp.P.hp < hp1, "the cold hurts the player away from a fire (%f → %f)" % [hp1, wp.P.hp])
	h.ok(wp.P.spd_mul() < 0.9 * wp.P.get_meta("wx_spd", 1.0) / maxf(0.01, wp.P.get_meta("wx_spd", 1.0)) or float(wp.P.get_meta("wx_spd", 1.0)) < 0.8, "the blizzard slows the player")
	var cold_slow: Dictionary = Mobs.mk_mob(wp, "lobo", 20, 8, null, {"lvl": 1, "rar": 0})
	for i in 60 * 2:
		Wx.update(wp, DT)
	h.ok(float(cold_slow.slow) > 0.0, "the blizzard slows creatures")
	# calor: sed
	var wh = _world()
	Wx.force(wh, "calor")
	wh.day_t = 0.62
	wh.P.water = 80.0
	wh.P.adm.god = false
	var hh0: float = wh.P.hp
	for i in 60 * 6:
		Wx.update(wh, DT)
	h.ok(wh.P.water < 75.0, "extreme heat makes you thirsty (%f)" % wh.P.water)
	h.ok(wh.P.hp < hh0, "heat stroke: fatigue takes health (%f → %f)" % [hh0, wh.P.hp])
	# granizo: golpea a criaturas
	var wg = _world()
	Wx.force(wg, "granizo")
	var deer: Dictionary = Mobs.mk_mob(wg, "lobo", 15, 8, null, {"lvl": 1, "rar": 0})
	var dh0: float = deer.hp
	for i in 60 * 6:
		Wx.update(wg, DT)
	h.ok(deer.hp < dh0, "hail hurts creatures (%f → %f)" % [dh0, deer.hp])
	# elementos: bajo la lluvia el fuego pierde fuerza y el rayo gana
	var we = _world()
	Wx.force(we, "storm")
	Wx.update(we, DT)
	h.ok(Fx.elem_mul(we, "fuego") < 0.8, "rain weakens fire")
	h.ok(Fx.elem_mul(we, "rayo") > 1.1, "rain strengthens lightning")
	# modo dios: el clima no hace daño
	var wgd = _world()
	wgd.P.adm.god = true
	Wx.force(wgd, "ventisca")
	Wx.state(wgd).w = 1.0
	var hg: float = wgd.P.hp
	for i in 60 * 4:
		Wx.update(wgd, DT)
	h.near(wgd.P.hp, hg, 1e-9, "god mode: no weather damage")
	h.finished = true
