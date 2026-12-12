## Rescate de atascos (mobs.gd): una criatura que empuja contra un muro y no avanza gira hacia un lado para rodearlo, con
## intentos cada vez más largos, y una criatura quieta se salta la física pero sigue empujándose fuera de una hoguera.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Tactics := preload("res://scripts/sim/tactics.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	var spot := _flat(h)
	_wall_rescue(h, spot)
	_still_fire(h, spot)
	h.finished = true


## Un sitio llano de 40 m para colocar el muro y la criatura.
func _flat(h) -> Vector2:
	for i in 800:
		var a := i * 0.9
		var r := 60.0 + i * 0.22 # dentro de los límites del mundo
		var x := sin(a) * r
		var z := cos(a) * r
		var lo := 1e9
		var hi := -1e9
		for dx in [-22, 0, 22]:
			for dz in [-10, 0, 20]:
				var g := Terrain.ground(x + dx, z + dz)
				lo = minf(lo, g)
				hi = maxf(hi, g)
		if lo > 1.0 and hi - lo < 2.0:
			return Vector2(x, z)
	h.ok(false, "hay un sitio llano para la prueba")
	return Vector2(100, 100)


func _step(w, o: Dictionary, secs: float) -> void:
	for i in int(secs / DT):
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)


func _wall_rescue(h, s: Vector2) -> void:
	var w = World.new()
	w.spawning = false
	var gy := Terrain.ground(s.x, s.y)
	w.cols.boxes.append({"x0": s.x - 20.0, "x1": s.x + 20.0, "z0": s.y + 6.0, "z1": s.y + 8.0, "y0": gy - 1.0, "y1": gy + 3.5})
	var o: Dictionary = Mobs.mk_mob(w, "gob_gue", s.x, s.y, null, {"lvl": 1, "rar": 0})
	w.P.pos = Vector3(s.x + 200.0, gy, s.y) # el jugador lejos: no le interesa
	# responde a una llamada de ayuda al otro lado del muro, en línea recta (sin mapa de rutas: eso es otra prueba)
	var was := Tactics.enabled
	Tactics.enabled = false
	o.help = {"x": s.x, "z": s.y + 16.0}
	o.help_t = 30.0
	_step(w, o, 6.0)
	Tactics.enabled = was
	h.ok(int(o.get("blc", 0)) >= 1, "pegada a un muro, la criatura activa el rescate de atascos")
	h.ok(absf(o.pos.x - s.x) > 1.5, "el rescate la desplaza hacia un lado (x %.1f → %.1f)" % [s.x, o.pos.x])
	h.ok(o.pos.z < s.y + 6.0, "no atraviesa el muro")


func _still_fire(h, s: Vector2) -> void:
	var w = World.new()
	w.spawning = false
	w.fauna = false # camino genérico de persecución (la fauna usa su propia IA)
	var gy := Terrain.ground(s.x, s.y)
	var o: Dictionary = Mobs.mk_mob(w, "lobo", s.x, s.y, null, {"lvl": 1, "rar": 0})
	w.P.pos = Vector3(s.x + 90.0, gy, s.y)
	_step(w, o, 1.0) # se queda quieta
	var p0: Vector3 = o.pos
	w.fires.append({"x": s.x + 1.0, "z": s.y, "y": gy})
	_step(w, o, 0.2)
	var d := Vector2(o.pos.x - (s.x + 1.0), o.pos.z - s.y).length()
	h.ok(d > 4.9, "una criatura quieta sigue apartándose de una hoguera nueva (%.2f m)" % d)
	h.ok(p0 != o.pos, "…aunque se hubiera saltado la física")
