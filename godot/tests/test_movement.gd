## Player movement / survival parity: updatePlayer (mundo.html 1939-1996), jumpPress/setFly/dash (1798-1814),
## damagePlayer/die/respawn (1793-1796). Every expected number is taken from those reference lines.
## Driven through world.sim(dt) at 60 Hz with World.new() (no worldgen, no collision circles), spawning off.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO # flat dry pradera point
var sdir := Vector2(0, 1) # direction along which the ground stays flat for 40 m


func run(h) -> void:
	_find_flat(h)
	_walk_run(h)
	_jump(h)
	_double_jump_and_fly(h)
	_flight(h)
	_swim(h)
	_climb(h)
	_dash(h)
	_survival(h)
	_death_respawn(h)
	_damage(h)
	_facing(h)
	_bounds(h)
	h.finished = true


# ---------------------------------------------------------------- helpers
func _find_flat(h) -> void:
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
	h.ok(false, "found a flat spot")


func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	PlayerSim._last_space = -1e9
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.yaw = atan2(sdir.x, sdir.y) # wishDir forward = (sin yaw, cos yaw) = sdir
	P.vis_rot = P.yaw # already facing it: no turn-first slowdown
	return w


## Para volar hacen falta las botas de levitación o el hechizo (flight.gd): las pruebas de vuelo las llevan puestas.
func fresh_fly() -> Object:
	var w = fresh()
	w.P.eq.botas = "botas_lev"
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func _ground_under(w) -> float:
	return Terrain.ground(w.P.pos.x, w.P.pos.z)


# ---------------------------------------------------------------- walk / run / stamina
func _walk_run(h) -> void:
	# walk: speed (wantRun?RUN_SPD:WALK_SPD)*spdMul()*atk factor, lerp k=min(1,dt*10) on ground
	var w = fresh()
	var P = w.P
	w.input.fw = 1.0
	step(w, 1)
	h.near(P.hs, PlayerSim.WALK_SPD * DT * 10, 1e-5, "walk: first frame vel = lerp(0,WALK_SPD,dt*10)")
	step(w, 119)
	h.near(P.hs, PlayerSim.WALK_SPD, 1e-4, "walk speed")
	h.near(Vector2(P.vel.x, P.vel.z).normalized().dot(sdir), 1.0, 1e-6, "walk follows wishDir (sin yaw, cos yaw)")
	h.eq(P.st, 100.0, "walking does not use stamina")
	h.ok(P.on_ground and not P.climb and not P.swim, "walking on flat ground: onGround, no climb/swim")
	# survival drain at rest exertion 1: food 100/720 per s, water 100/540 per s (2 s)
	h.near(P.food, 100.0 - 2.0 * 100.0 / 720.0, 1e-6, "food drain 100/720 per s")
	h.near(P.water, 100.0 - 2.0 * 100.0 / 540.0, 1e-6, "water drain 100/540 per s")

	# run: speed 10, stamina -16/s, exertion x1.5
	w = fresh()
	P = w.P
	w.input.fw = 1.0
	w.input.run = true
	step(w, 120)
	h.near(P.hs, PlayerSim.RUN_SPD, 1e-4, "run speed (player_sim.gd RUN_SPD)")
	h.near(P.st, 100.0 - 16.0 * 2.0, 1e-6, "run stamina drain 16/s")
	h.near(P.food, 100.0 - 2.0 * 100.0 / 720.0 * 1.5, 1e-6, "running food drain x1.5")
	h.near(P.water, 100.0 - 2.0 * 100.0 / 540.0 * 1.5, 1e-6, "running water drain x1.5")
	# stop running: regen +22/s on ground
	w.input.run = false
	w.input.fw = 0.0
	var st0: float = P.st
	step(w, 60)
	h.near(P.st, st0 + 22.0, 1e-6, "stamina regen 22/s on ground")
	# st<=2 -> cannot run (P.st>2), walk speed instead
	w = fresh()
	P = w.P
	P.st = 2.0
	w.input.fw = 1.0
	w.input.run = true
	step(w, 1)
	h.near(P.st, 2.0 + 22.0 * DT, 1e-5, "st=2: wantRun false, stamina regenerates")
	h.near(P.hs, PlayerSim.WALK_SPD * DT * 10, 1e-5, "st=2: walk speed target, not the sprint")
	# P.run (auto-run toggle) counts as shift
	w = fresh()
	P = w.P
	P.run = true
	w.input.fw = 1.0
	step(w, 120)
	h.near(P.hs, PlayerSim.RUN_SPD, 1e-4, "P.run acts as Shift")
	# boots: spdMul 1.15 (mundo.html 719)
	w = fresh()
	P = w.P
	P.eq.botas = "botas"
	w.input.fw = 1.0
	step(w, 120)
	h.near(P.hs, PlayerSim.WALK_SPD * 1.15, 1e-4, "boots: walk x1.15")
	w.input.run = true
	step(w, 120)
	h.near(P.hs, PlayerSim.RUN_SPD * 1.15, 1e-4, "boots: run speed x1.15")
	# attacking slows: mandoble/hacha .4, other weapons .75
	for pair in [["mandoble", 0.4], ["hacha", 0.4], ["katana", 0.75]]:
		w = fresh()
		P = w.P
		P.atk = {"w": pair[0], "id": pair[0], "t": 0.0, "dur": 1000.0, "p": 0.0, "hits": [], "big": false, "side": 1, "q": 0}
		w.input.fw = 1.0
		step(w, 120)
		h.near(P.hs, PlayerSim.WALK_SPD * float(pair[1]), 1e-4, "walking while attacking with %s x%s" % [pair[0], str(pair[1])])
	# airborne stamina regen 10/s (in a fall, no stamina use)
	w = fresh()
	P = w.P
	P.st = 50.0
	P.pos.y += 30.0
	P.on_ground = false
	step(w, 30)
	h.ok(not P.on_ground, "still falling")
	h.near(P.st, 50.0 + 10.0 * 0.5, 1e-6, "stamina regen 10/s in the air")


# ---------------------------------------------------------------- jump
func _jump(h) -> void:
	var w = fresh()
	var P = w.P
	var g0: float = P.pos.y
	w.jump_press(1000)
	h.near(P.vel.y, 7.8, 1e-6, "jump: vel.y = 7.8")
	h.eq(P.on_ground, false, "jump: leaves the ground")
	h.eq(P.jumps, 0, "jump: jumps reset to 0")
	var top := 0.0
	var frames := 0
	for f in 120:
		step(w, 1)
		frames += 1
		top = maxf(top, P.pos.y - g0)
		if P.on_ground:
			break
	# gravity 22: apex v^2/2g = 7.8^2/44 = 1.3827 (semi-implicit Euler at 60 Hz is ~.065 lower)
	h.near(top, 7.8 * 7.8 / 44.0, 0.08, "jump apex 7.8^2/(2*22)")
	h.ok(frames >= 40 and frames <= 46, "jump air time ~2*7.8/22 s (%d frames)" % frames)
	h.eq(P.vel.y, 0.0, "landing zeroes vel.y")
	# coyote time .12 s after walking off a ledge
	w = fresh()
	P = w.P
	P.pos.y += 1.0
	step(w, 1)
	h.eq(P.on_ground, false, "ledge: no longer on ground")
	h.near(P.coyote, 0.12 - DT, 1e-5, "coyote = .12 when leaving ground with vel.y<=0")
	w.jump_press(1000)
	h.near(P.vel.y, 7.8, 1e-6, "coyote jump = full 7.8 jump")
	w = fresh()
	P = w.P
	P.pos.y += 3.0
	step(w, 9)
	h.eq(P.coyote, 0.0, "coyote expired after .12 s")
	w.jump_press(1000)
	h.near(P.vel.y, 7.4, 1e-6, "after coyote: air press = double jump 7.4")


# ---------------------------------------------------------------- double jump, triple-space fly, setFly refusals
func _double_jump_and_fly(h) -> void:
	var w = fresh_fly()
	var P = w.P
	w.jump_press(1000)
	step(w, 10)
	w.jump_press(1500)
	h.near(P.vel.y, 7.4, 1e-6, "double jump vel.y 7.4")
	h.eq(P.jumps, 1, "double jump sets jumps=1")
	h.eq(P.st, 90.0, "double jump costs 10 stamina")
	h.ok(w.events.any(func(e): return e.k == "doublejump"), "double jump fx event")
	step(w, 5)
	w.jump_press(2000)
	h.eq(P.fly, true, "third Space press: fly")
	h.eq(P.jumps, 2, "setFly: jumps=2")
	h.ok(P.vel.y >= 5.0, "setFly: vel.y >= 5")
	h.eq(P.fly_tip, true, "flyTip set")
	h.eq(w.last_msg(), "¡Vuelas! Espacio sube · Mayús: turbo · Z baja", "first flight tip message")
	# second flight in the same session: no tip again
	PlayerSim.set_fly(w, false)
	var nm: int = w.msgs.size()
	PlayerSim.set_fly(w, true)
	h.eq(w.msgs.size(), nm, "flight tip shown only once")
	# double jump needs st>=10, otherwise the air press goes straight to flight
	w = fresh_fly()
	P = w.P
	P.st = 9.0
	w.jump_press(1000)
	step(w, 5)
	P.st = 9.0
	w.jump_press(1500)
	h.eq(P.fly, true, "st<10: air press starts flying (no double jump)")
	# flight needs 8 mana
	w = fresh_fly()
	P = w.P
	P.mp = 7.9
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, false, "mp<8: no flight")
	h.eq(w.last_msg(), "Necesitas maná para volar", "mp<8 message")
	P.mp = 8.0
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, true, "mp=8: flight allowed")
	# dead: setFly ignored; swim: setFly ignored
	w = fresh_fly()
	w.P.dead = 2.0
	PlayerSim.set_fly(w, true)
	h.eq(w.P.fly, false, "dead: setFly ignored")


# ---------------------------------------------------------------- flight
func _flight(h) -> void:
	var w = fresh_fly()
	var P = w.P
	P.pos.y += 100.0
	PlayerSim.set_fly(w, true)
	P.vel = Vector3.ZERO
	step(w, 60)
	h.near(P.mp, 100.0 - 4.0, 1e-6, "flight mana drain 4/s, no regen while flying")
	h.near(P.food, 100.0 - 100.0 / 720.0 * 1.5, 1e-6, "flying food drain x1.5")
	h.near(P.water, 100.0 - 100.0 / 540.0 * 1.5, 1e-6, "flying water drain x1.5")
	# horizontal cruise 12 (pitch .18 -> pt 0), k=min(1,dt*3)
	w.input.fw = 1.0
	P.mp = 100.0
	step(w, 400)
	h.near(P.hs, 12.0, 1e-3, "flight speed 12")
	h.near(P.vel.y, 0.0, 1e-3, "level flight at pitch .18")
	# boost (Shift and mp>1): 22, mana 9/s
	w.input.run = true
	P.yaw += PI # fly back over the checked ground
	P.mp = 100.0
	step(w, 400)
	h.near(P.hs, 22.0, 1e-3, "flight boost 22")
	var mp0: float = P.mp
	step(w, 60)
	h.near(P.mp, mp0 - 9.0, 1e-6, "boost mana drain 9/s")
	# bonus.fly: x.6 drain
	w.input.run = false
	P.bonus.fly = 1
	mp0 = P.mp
	step(w, 60)
	h.near(P.mp, mp0 - 4.0 * 0.6, 1e-6, "bonus.fly: drain x.6")
	P.bonus.fly = 0
	# Space up / Z down: vy=+-1 -> vel.y -> +-1*12*.8
	w.input.fw = 0.0
	w.input.up = true
	P.mp = 100.0
	step(w, 400)
	h.near(P.vel.y, 9.6, 1e-3, "Space while flying: climb 12*.8")
	w.input.up = false
	w.input.down = true
	P.mp = 100.0
	step(w, 400)
	h.near(P.vel.y, -9.6, 1e-3, "Z while flying: descend 12*.8")
	w.input.down = false
	# height cap 190
	P.pos.y = 189.9
	P.vel.y = 9.6
	w.input.up = true
	step(w, 30)
	h.eq(P.pos.y, 190.0, "altitude capped at 190")
	w.input.up = false
	# out of mana
	P.mp = 0.01
	step(w, 1)
	h.eq(P.fly, false, "mana 0: stop flying")
	# mp clamps to 0, then the same frame's on-foot regen (if(!P.fly)P.mp+=11*dt, mundo.html 1987) applies
	h.near(P.mp, 11.0 * DT, 1e-9, "mana clamped to 0 then regen 11*dt in the same frame")
	h.eq(w.last_msg(), "Sin maná: dejas de volar", "out of mana message")
	# double-tap Space (<320 ms) while flying stops the flight; slower taps keep it
	w = fresh_fly()
	P = w.P
	P.pos.y += 20.0
	PlayerSim.set_fly(w, true)
	w.jump_press(5000)
	w.jump_press(5400)
	h.eq(P.fly, true, "Space taps 400 ms apart: keep flying")
	w.jump_press(5600)
	h.eq(P.fly, false, "Space double-tap < 320 ms: stop flying")
	# landing while flying: pos.y<=g, no Space, vel.y<=.5 -> walk
	w = fresh_fly()
	P = w.P
	PlayerSim.set_fly(w, true)
	P.pos.y = Terrain.ground(P.pos.x, P.pos.z) + 0.05
	P.vel = Vector3(0, -3, 0)
	step(w, 2)
	h.eq(P.fly, false, "flight ends on touching ground")
	h.eq(P.on_ground, true, "landed: onGround")
	h.eq(P.jumps, 0, "landed: jumps reset")
	# mana regen 11/s on foot, x2 with elixir
	w = fresh_fly()
	P = w.P
	P.mp = 50.0
	step(w, 60)
	h.near(P.mp, 61.0, 1e-6, "mana regen 11/s")
	P.elix_t = 10.0
	step(w, 60)
	h.near(P.mp, 83.0, 1e-6, "elixir doubles mana regen")


# ---------------------------------------------------------------- swim
func _find_water() -> Vector2:
	for i in 4000:
		var a := i * 0.37
		var r := 40.0 + i * 0.07
		var x := sin(a) * r
		var z := cos(a) * r
		var good := true
		for k in 25:
			var px := x + (k % 5 - 2) * 3.0
			var pz := z + (k / 5 - 2) * 3.0
			if Terrain.ground(px, pz) > -2.0:
				good = false
				break
		if good:
			return Vector2(x, z)
	return Vector2.INF


func _swim(h) -> void:
	var wp := _find_water()
	h.ok(wp != Vector2.INF, "found deep water")
	if wp == Vector2.INF:
		return
	var w = fresh()
	var P = w.P
	P.pos = Vector3(wp.x, -1.0, wp.y)
	P.on_ground = false
	step(w, 1)
	h.eq(P.swim, true, "swim when ground<-.9 and y<-.6")
	h.eq(P.on_ground, false, "swimming: never onGround")
	step(w, 300)
	h.near(P.pos.y, -0.75, 0.01, "float at water line y=-.75")
	# swim speed 3.4, no running in water (no stamina drain)
	w.input.fw = 1.0
	w.input.run = true
	step(w, 60)
	h.near(P.hs, 3.4, 1e-3, "swim speed 3.4")
	h.eq(P.st, 100.0, "no running (stamina) in water")
	w.input.fw = 0.0
	w.input.run = false
	# Space: swim up at 3
	w.input.up = true
	step(w, 1)
	h.ok(P.vel.y > 0, "Space in water: rise")
	w.input.up = false
	P.pos.y = -1.0
	P.vel = Vector3.ZERO
	step(w, 1)
	# jumpPress/dash/setFly do nothing in water
	var vy: float = P.vel.y
	w.jump_press(9000)
	h.eq(P.vel.y, vy, "jump does nothing while swimming")
	var st0: float = P.st
	w.dash()
	h.eq(P.st, st0, "dash refused while swimming")
	h.eq(P.dash_cd, 0.0, "dash refused: no cooldown")
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, false, "cannot take off from water")
	# no breath meter / drowning in the reference: 30 s swimming keeps full hp
	step(w, 1800)
	h.eq(P.hp, 100.0, "no drowning damage after 30 s in water")
	# a mount cannot swim
	w = fresh()
	P = w.P
	P.pos = Vector3(wp.x, -1.0, wp.y)
	P.on_ground = false
	P.mount = {"id": "nope", "kind": "lobo"}
	step(w, 1)
	h.eq(P.mount, null, "swimming dismounts")
	h.ok(w.msgs.has("Tu montura no nada"), "dismount message 'Tu montura no nada'")


# ---------------------------------------------------------------- climb
func _climb(h) -> void:
	# a point where moving .6 m along some direction meets slopeAt>1.15 and higher ground
	var found := false
	var cp := Vector2.ZERO
	var cd := Vector2.ZERO
	for i in 6000:
		var a := i * 0.61
		var r := 60.0 + i * 0.04
		var x := sin(a) * r
		var z := cos(a) * r
		var g0 := Terrain.ground(x, z)
		if g0 < 1.0:
			continue
		for k in 16:
			var b := k * TAU / 16.0
			var nx := x + sin(b) * 0.6
			var nz := z + cos(b) * 0.6
			var g1 := Terrain.ground(nx, nz)
			if Terrain.slope_at(nx, nz) > 1.3 and g1 > g0 + 0.3:
				found = true
				cp = Vector2(x, z)
				cd = Vector2(sin(b), cos(b))
				break
		if found:
			break
	h.ok(found, "found a climbable slope")
	if not found:
		return
	var w = fresh()
	var P = w.P
	P.pos = Vector3(cp.x, Terrain.ground(cp.x, cp.y), cp.y)
	P.yaw = atan2(cd.x, cd.y)
	w.input.fw = 1.0
	step(w, 1)
	h.eq(P.climb, true, "steep slope (slopeAt>1.15, higher ground ahead): climb")
	h.near(P.st, 100.0 - 14.0 * DT, 1e-5, "climbing costs 14 stamina/s, no regen")
	h.near(P.hs, 2.6 * DT * 10, 1e-5, "climb speed 2.6 (lerp k=dt*10)")
	h.ok(P.vel.y >= 0, "climbing: vel.y >= 0")
	# no stamina: blocked
	w = fresh()
	P = w.P
	P.pos = Vector3(cp.x, Terrain.ground(cp.x, cp.y), cp.y)
	P.yaw = atan2(cd.x, cd.y)
	P.st = 1.0
	w.input.fw = 1.0
	step(w, 1)
	h.eq(P.climb, false, "st<=1: cannot climb")
	h.near(P.hs, 0.0, 1e-5, "st<=1: speed 0 against the slope")
	# mounted: blocked
	w = fresh()
	P = w.P
	P.pos = Vector3(cp.x, Terrain.ground(cp.x, cp.y), cp.y)
	P.yaw = atan2(cd.x, cd.y)
	P.mount = {"id": "nope", "kind": "lobo"}
	w.input.fw = 1.0
	step(w, 1)
	h.eq(P.climb, false, "mounted: cannot climb")
	h.near(P.hs, 0.0, 1e-5, "mounted: speed 0 against the slope")


# ---------------------------------------------------------------- dash
func _dash(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.fw = 1.0
	w.dash()
	h.near(JS.hypot(P.vel.x, P.vel.z), 22.0, 1e-5, "dash: speed 22")
	h.near(Vector2(P.vel.x, P.vel.z).normalized().dot(sdir), 1.0, 1e-6, "dash along wishDir")
	h.eq(P.dash_t, 0.2, "dashT .2")
	h.eq(P.dash_cd, 0.7, "dashCd .7")
	h.eq(P.st, 82.0, "dash costs 18 stamina")
	h.near(P.face, atan2(sdir.x, sdir.y), 1e-5, "dash turns the hero")
	h.ok(w.events.any(func(e): return e.k == "dash"), "dash fx event")
	w.dash()
	h.eq(P.st, 82.0, "dash on cooldown refused")
	step(w, 1)
	P.hs = JS.hypot(P.vel.x, P.vel.z)
	h.near(P.hs, 22.0, 1e-5, "during dashT the velocity is not lerped")
	h.eq(P.st, 82.0, "no stamina regen during dashT")
	# invulnerable during dashT
	var hp0: float = P.hp
	PlayerSim.damage_player(w, 30)
	h.eq(P.hp, hp0, "damagePlayer ignored while dashing")
	step(w, 40)
	h.ok(P.dash_cd > 0, "cooldown still running after 41 frames")
	step(w, 2)
	h.eq(P.dash_cd, 0.0, "cooldown over after .7 s")
	var st1: float = P.st
	w.dash()
	h.near(P.st, st1 - 18.0, 1e-5, "dash allowed again after cooldown")
	# no input: dash where the hero faces
	w = fresh()
	P = w.P
	P.face = 1.0
	w.dash()
	h.near(P.vel.x, sin(1.0) * 22.0, 1e-5, "no input: dash along P.face (x)")
	h.near(P.vel.z, cos(1.0) * 22.0, 1e-5, "no input: dash along P.face (z)")
	# stamina < 18 refused
	w = fresh()
	P = w.P
	P.st = 17.9
	w.dash()
	h.eq(P.dash_t, 0.0, "st<18: no dash")
	# airborne (not flying): vel.y >= 1.5 ; gravity 8 during dashT
	w = fresh()
	P = w.P
	P.pos.y += 20.0
	P.on_ground = false
	P.vel = Vector3(0, -6, 0)
	w.dash()
	h.eq(P.vel.y, 1.5, "air dash: vel.y = max(vel.y,1.5)")
	step(w, 1)
	h.near(P.vel.y, 1.5 - 8.0 * DT, 1e-5, "gravity 8 during dashT")
	# flying: 30
	w = fresh_fly()
	P = w.P
	P.pos.y += 20.0
	PlayerSim.set_fly(w, true)
	w.dash()
	h.near(JS.hypot(P.vel.x, P.vel.z), 30.0, 1e-5, "flying dash: speed 30")


# ---------------------------------------------------------------- survival
func _survival(h) -> void:
	var w = fresh()
	var P = w.P
	P.food = 0.0
	step(w, 60)
	h.near(P.hp, 100.0 - 1.5, 1e-6, "starving: -1.5 hp/s")
	w = fresh()
	P = w.P
	P.water = 0.0
	P.hp = 80.0
	step(w, 60)
	h.near(P.hp, 80.0 - 1.5, 1e-6, "thirst: -1.5 hp/s")
	h.eq(P.water, 0.0, "water clamps at 0")
	w = fresh()
	P = w.P
	P.hp = 50.0
	P.food = 20.0
	step(w, 60)
	h.eq(P.hp, 50.0, "food<=25: no hp regen")
	w = fresh()
	P = w.P
	P.hp = 50.0
	step(w, 60)
	h.near(P.hp, 51.5, 1e-6, "fed: hp regen 1.5/s")
	P.hp = 99.5
	step(w, 60)
	h.eq(P.hp, 100.0, "hp regen capped at MHP")
	# fire warmth: within 4.5 -> 4 hp/s
	w = fresh()
	P = w.P
	P.hp = 50.0
	w.fires.append({"x": P.pos.x + 4.4, "y": P.pos.y, "z": P.pos.z})
	step(w, 60)
	h.near(P.hp, 54.0, 1e-6, "next to a fire (<4.5): hp regen 4/s")
	w = fresh()
	P = w.P
	P.hp = 50.0
	w.fires.append({"x": P.pos.x + 4.6, "y": P.pos.y, "z": P.pos.z})
	step(w, 60)
	h.near(P.hp, 51.5, 1e-6, "fire at 4.6: no warmth")
	# la referencia no tenía daño por caída; ahora sí (player_sim.gd fall_damage, desde 15 m/s)
	w = fresh()
	P = w.P
	P.hp = 60.0
	P.food = 20.0
	P.pos.y += 60.0
	P.on_ground = false
	var landed := false
	for f in 600:
		step(w, 1)
		if P.on_ground:
			landed = true
			break
	h.ok(landed, "fell 60 m and landed")
	h.ok(P.hp < 60.0, "60 m de caída hacen daño (%s)" % P.hp)


# ---------------------------------------------------------------- death / respawn
func _death_respawn(h) -> void:
	var w = fresh()
	var P = w.P
	P.food = 0.0
	P.hp = 0.01
	P.fly = true
	P.mp = 50.0
	step(w, 1)
	h.eq(P.dead, 4.0, "die: dead=4")
	h.eq(P.hp, 0.0, "die: hp 0")
	h.eq(P.fly, false, "die: stop flying")
	h.eq(w.last_msg(), "Has caído…", "death message")
	step(w, 230)
	h.ok(P.dead > 0, "still dead before 4 s")
	step(w, 15)
	h.eq(P.dead, 0.0, "respawned after 4 s")
	h.eq(P.pos.x, 0.0, "sanctuary respawn x=0")
	h.eq(P.pos.z, 8.0, "sanctuary respawn z=8")
	h.near(P.pos.y, w.ground_at(0, 8, Terrain.PLAZA_Y + 1), 0.05, "sanctuary respawn on ground")
	h.ok(P.hp >= 70.0 and P.hp < 70.5, "respawn hp = round(MHP*.7) = 70 (+regen after)")
	h.ok(P.food >= 39.0, "respawn food = max(food,40)")
	h.eq(w.msgs.has("Despiertas en el santuario"), true, "sanctuary respawn message")
	# bonfire respawn (P.spawn within .6 of a fire)
	w = fresh()
	P = w.P
	var fx: float = spot.x + sdir.x * 10
	var fz: float = spot.y + sdir.y * 10
	var fy := Terrain.ground(fx, fz)
	w.fires.append({"x": fx, "y": fy, "z": fz})
	P.spawn = [fx + 0.3, fy, fz]
	P.hp = 0.0
	PlayerSim.die(w)
	P.dead = DT * 0.5
	P.mp = 3.0
	step(w, 1)
	h.near(P.pos.x, fx + 1.6, 1e-4, "bonfire respawn x = f.x+1.6")
	h.near(P.pos.z, fz + 1.2, 1e-4, "bonfire respawn z = f.z+1.2")
	h.eq(P.hp, 70.0, "respawn hp 70")
	h.eq(P.mp, 100.0, "respawn mp = MMP")
	h.eq(w.last_msg(), "Despiertas junto a tu hoguera", "bonfire respawn message")


# ---------------------------------------------------------------- damagePlayer
func _damage(h) -> void:
	var w = fresh()
	var P = w.P
	PlayerSim.damage_player(w, 20, 1, 0)
	h.eq(P.hp, 80.0, "damage 20 without armour")
	h.eq(P.hurt_t, 0.6, "hurtT .6")
	h.eq(P.vel.y, 2.5, "hit pops the player up 2.5")
	h.eq(P.vel.x, 1.0, "knockback added to vel")
	h.eq(P.on_ground, false, "hit: leaves the ground")
	P.eq.armadura = "armcuero"
	PlayerSim.damage_player(w, 20)
	h.near(P.hp, 80.0 - 20 * 0.85, 1e-5, "leather armour -15 %")
	P.eq.armadura = "armhierro"
	PlayerSim.damage_player(w, 20)
	h.near(P.hp, 80.0 - 17.0 - 14.0, 1e-5, "iron armour -30 %")
	P.adm.god = true
	PlayerSim.damage_player(w, 50)
	h.near(P.hp, 49.0, 1e-5, "god mode: no damage")


# ---------------------------------------------------------------- facing (3p velocity / 1p yaw)
func _facing(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.st = 1.0 # strafe right
	step(w, 30)
	var exp3: float = atan2(-cos(P.yaw), sin(P.yaw)) # wishDir for st=1: (-cos a, sin a)
	h.near(JS.wrap_a(P.face - exp3), 0.0, 1e-6, "3rd person: face the velocity")
	w = fresh()
	P = w.P
	P.cam = "1p"
	w.input.st = 1.0
	step(w, 30)
	h.near(P.face, P.yaw, 1e-5, "1st person: face = yaw (mundo.html 1990)")


# ---------------------------------------------------------------- world bounds
func _bounds(h) -> void:
	var w = fresh()
	var P = w.P
	P.pos = Vector3(400, 50, -400)
	step(w, 1)
	h.eq(P.pos.x, Terrain.HALF - 10, "x clamped to HALF-10")
	h.eq(P.pos.z, -Terrain.HALF + 10, "z clamped to -HALF+10")
