## Sonda de movimiento (sin ventana): lleva al jugador por escenarios y apunta velocidad, aceleración, giro y salto.
## Uso: ./godot-check --script res://tests/probe_movimiento.gd
extends SceneTree

const World := preload("res://scripts/sim/world.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const DT := 1.0 / 60.0
var spot := Vector2.ZERO
var sdir := Vector2.ZERO


func _initialize() -> void:
	_find_flat()
	_scn("arranque a pie", func(w, i): w.input.fw = 1.0, 90)
	_scn("esprint", func(w, i): w.input.fw = 1.0; w.input.run = true, 150)
	_scn("parada desde esprint", func(w, i): w.input.fw = 1.0 if i < 120 else 0.0; w.input.run = true if i < 120 else false, 200)
	_scn("giro 90 en esprint", func(w, i): w.input.fw = 1.0; w.input.run = true; w.P.yaw = 0.0 if i < 120 else 1.5708, 180)
	_scn("inversion 180 en carrera", func(w, i): w.input.fw = 1.0 if i < 120 else -1.0; w.input.run = true, 220)
	_scn("salto", func(w, i):
		w.input.fw = 1.0; w.input.run = true
		if i == 100: w.jump_press(), 200)
	_scn("coyote: salto 0,1 s tras caer de un borde", func(w, i): w.input.fw = 0.0, 5)
	quit(0)


func _find_flat() -> void:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 17:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			spot = Vector2(x, z)
			sdir = Vector2(sin(a), cos(a))
			return


func _scn(name_: String, drv: Callable, n: int) -> void:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.yaw = atan2(sdir.x, sdir.y)
	P.adm.god = true
	print("== ", name_)
	var pv := Vector2.ZERO
	var pa := 0.0
	var pacc := 0.0
	var maxacc := 0.0
	var maxjerk := 0.0
	var maxturn := 0.0
	var peak_y := 0.0
	var y0: float = P.pos.y
	var ground_t := 0.0
	for i in n:
		drv.call(w, i)
		w.sim(DT)
		var v := Vector2(P.vel.x, P.vel.z)
		var acc := (v - pv).length() / DT
		var dv := absf(v.length() - pv.length()) / DT
		var turn := absf(wrapf(v.angle() - pa, -PI, PI)) / DT if v.length() > 1.0 and pv.length() > 1.0 else 0.0
		maxacc = maxf(maxacc, acc)
		maxjerk = maxf(maxjerk, absf(acc - pacc) / DT)
		maxturn = maxf(maxturn, turn)
		peak_y = maxf(peak_y, P.pos.y - y0)
		if i % 15 == 0:
			print("  t=%.2f hs=%.2f acc=%.1f turn=%.1f rad/s y=%.2f gnd=%s fr_t=%.2f st=%.0f" % [i * DT, P.hs, dv, turn, P.pos.y - y0, P.on_ground, P.fr_t, P.st])
		pv = v
		pa = v.angle()
		pacc = acc
	print("  max|dv|=%.1f m/s2 maxturn=%.1f rad/s peak_y=%.2f" % [maxacc, maxturn, peak_y])
