## Brechas, cautivos de guerra, trabajo y liberación (siege.gd / captive_econ.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const SG := preload("res://scripts/sim/siege.gd")
const CE := preload("res://scripts/sim/captive_econ.gd")
const Capture := preload("res://scripts/sim/capture.gd")

var spot := Vector2.INF


func run(h) -> void:
	spot = _flat()
	h.ok(spot != Vector2.INF, "encontró terreno llano")
	if spot != Vector2.INF:
		_breach(h)
		_capture(h)
		_free(h)
	h.finished = true


func _flat() -> Vector2:
	for i in 2000:
		var a := i * 0.37
		var r := 80.0 + i * 0.3
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 80 or absf(z) > Terrain.HALF - 80:
			continue
		if Terrain.biome(x, z) == "pradera" and Terrain.slope_at(x, z) < 0.2 and Terrain.ground(x, z) > 1.0:
			return Vector2(x, z)
	return Vector2.INF


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w._camps = null
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	return w


func _camp(w, x: float, z: float, race: String) -> Dictionary:
	var c := {"i": w.camps.size(), "civ": race, "n": "Fortaleza de prueba", "R": 18.0, "ga": 0.0, "alarm": 0.0,
		"pop": true, "gate": 0.0, "gcols": [], "lvl": 5, "x": x, "z": z, "h": Terrain.ground(x, z),
		"hall": {"x": x, "z": z}, "gate_pos": {"x": x + 18.0, "z": z}, "towers": []}
	w.camps.append(c)
	return c


func _mob(w, kind: String, x: float, z: float) -> Dictionary:
	return Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})


func _breach(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, "gob")
	var p := SG.seg_point(c, 3)
	var col = w.cols.add_col_h(p.x, p.y, 0.6, 3.0)
	var hp0 := SG.seg_hp(w, int(c.i), 3)
	SG.player_melee(w, Vector3(p.x - 1.0, Terrain.ground(p.x - 1.0, p.y), p.y), PI / 2.0, 4.0, 0.5, 35.0)
	h.ok(SG.seg_hp(w, int(c.i), 3) < hp0, "el jugador puede dañar la muralla a golpes")
	h.ok(SG.damage_seg(w, int(c.i), 3, 9999.0), "el muro cae al recibir daño suficiente")
	h.ok(SG.breached(w, int(c.i), 3), "el segmento cae y abre la brecha")
	h.ok(bool(col.off), "la brecha retira la colisión y deja pasar")


func _capture(h) -> void:
	var w = _world()
	var c := _camp(w, spot.x, spot.y, "orco")
	var carrier = _mob(w, "orco_gue", c.x + 2.0, c.z)
	carrier.camp = c.i
	_mob(w, "orco_gue", c.x + 2.0, c.z + 2.0)
	var victim = _mob(w, "gob_gue", c.x + 12.0, c.z)
	victim.hp = float(victim.max) * 0.1
	victim.angry = 5.0
	h.ok(CE.consider(w), "la banda captura al rival vencido tras la batalla")
	h.ok(Capture.rec_of(w, String(victim.id)) != null, "la batalla deja un cautivo")
	var home: Dictionary = Capture.home_for(w, carrier)
	var cell: Dictionary = Capture.cell_for(w, home)
	carrier.pos = Vector3(float(cell.x), float(cell.y), float(cell.z))
	Capture.tick(w, 0.05)
	h.eq(String(victim.get("bond", "")), "peon", "el cautivo trabaja en la base vencedora")
	h.eq(String(victim.get("cap", "")), "", "el trabajador sale de la celda")


func _free(h) -> void:
	var w = _world()
	var raider := _camp(w, spot.x, spot.y, "gob")
	var home := _camp(w, spot.x + 24.0, spot.y, "orco")
	var slave = _mob(w, "orco_gue", raider.x, raider.z)
	slave.bond = "esclavo"
	slave.bond_race = "orco"
	h.ok(CE.free_slave(w, slave), "el jugador libera al esclavo")
	h.eq(String(slave.bond), "returning", "el cautivo parte hacia su hogar")
	var steer: Array = CE.steer(w, slave, 0.05)
	h.ok(float(steer[0]) > 0.9 and absf(float(steer[1])) < 0.1, "corre hacia la fortaleza de los orcos")
	slave.pos = Vector3(home.x + 1.0, Terrain.ground(home.x + 1.0, home.z), home.z)
	CE.steer(w, slave, 0.05)
	h.eq(slave.get("bond", ""), "", "al llegar queda libre")
	h.eq(slave.get("camp", -1), home.i, "se incorpora a su fortaleza")
