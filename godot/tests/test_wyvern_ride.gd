## Montar el wyvern gris: se doma con 3 carnes sin herirlo, se monta con H, en el suelo corre a MOUNT.spd y en el aire
## sube con Espacio, baja con Z y se queda quieto sin tocar nada (wyvern_ride.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const WR := preload("res://scripts/sim/wyvern_ride.gd")

const DT := 1.0 / 60.0


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func run(h) -> void:
	h.ok(not Ref.mount("wyvern_gris").is_empty() and not Ref.tame("wyvern_gris").is_empty(), "el wyvern gris tiene tablas de doma y montura")
	h.eq(Ref.tame("wyvern_gris").n, 3, "3 carnes")
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.mob_pace = 1.0
	w.day_t = 0.3
	var spot := Vector2(60, 0)
	for i in 400:
		var x := sin(i * 0.7) * (50.0 + i * 0.5)
		var z := cos(i * 0.7) * (50.0 + i * 0.5)
		if Terrain.ground(x, z) > 1.0 and Terrain.slope_at(x, z) < 0.2:
			spot = Vector2(x, z)
			break
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	var o: Dictionary = Mobs.mk_mob(w, "wyvern_gris", spot.x + 3.0, spot.y, null, {"lvl": 1, "rar": 0})
	P.inv["carne"] = 3
	# la doma es una tirada (pets.gd tame_chance): Doma 5, clase Domador y 2 niveles de ventaja → 100 %, sin azar
	P.sk = {"dom": 5}
	P.cls = "domador"
	P.lvl = 3
	P.yaw = -PI * 0.5 # hacia él
	step(w, 5)
	h.ok(Pets.find_tame_target(w) == o, "se puede domar sin herirlo")
	w.interact()
	h.ok(o.tame and P.inv.carne == 0, "domado con 3 carnes")
	# montado (sin la subida a pie, que prueba test_tame_ride.gd) y en el aire
	P.mount = {"id": o.id, "kind": "wyvern_gris"}
	o.ridden = true
	P.pos.y += 20.0
	P.on_ground = false
	var y0: float = P.pos.y
	w.input.up = true
	step(w, 90)
	h.ok(P.pos.y > y0 + 5.0, "Espacio sube (%.1f → %.1f)" % [y0, P.pos.y])
	w.input.up = false
	step(w, 60)
	var y1: float = P.pos.y
	step(w, 90)
	h.ok(absf(P.pos.y - y1) < 1.5, "sin tocar nada se queda en el aire (%.2f)" % (P.pos.y - y1))
	w.input.down = true
	step(w, 120)
	h.ok(P.pos.y < y1 - 5.0, "Z baja")
	w.input.down = false
	# al suelo: vuelve a andar y no vuela
	P.pos.y = Terrain.ground(P.pos.x, P.pos.z)
	P.on_ground = true
	step(w, 30)
	h.ok(P.on_ground and WR.riding(w), "en tierra sigue montado y no vuela")
	h.finished = true
