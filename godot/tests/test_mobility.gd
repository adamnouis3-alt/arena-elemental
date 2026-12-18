## Mobility (player_sim.gd, not in the reference): mantling onto landmark ledges up to 1.6 m, the C Anime Dash
## (no roll: speed profile, stamina, i-frames, walls and creatures stop it, aerial tricks), sliding down steep slopes, the landing dip and smoothed turning.
## Driven through world.sim(dt) at 60 Hz with World.new() (no worldgen), spawning off.
## Feel (hero_visual.gd / hero_model.gd v2 keys): distance-driven stride (planted feet), jump arc pose,
## guard raise / parry / block recoil, riposte stance, hit-stop lengths.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO
var sdir := Vector2(0, 1)


func run(h) -> void:
	_find_flat(h)
	_mantle(h)
	_anime_dash(h)
	_tricks(h)
	_slide(h)
	_landing(h)
	_turning(h)
	_gait(h)
	_poses(h)
	_hit_stop(h)
	_swings(h)
	h.finished = true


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
	P.yaw = atan2(sdir.x, sdir.y)
	P.vis_rot = P.yaw # already facing it: no turn-first slowdown
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


## A baked landmark floor (like a terrace) `ht` above the terrain, starting `d` m ahead along sdir.
var _tops: Array = []
func _ledge(w, d: float, ht: float) -> float:
	var c := spot + sdir * (d + 3.0)
	var hold := {"top": Terrain.ground(spot.x, spot.y) + ht}
	_tops.append(hold)
	w.cols.surfs.append({"x0": c.x - 3.0, "x1": c.x + 3.0, "z0": c.y - 3.0, "z1": c.y + 3.0,
		"h": func(_x, _z): return hold.top, "lm": "test"})
	return hold.top


## Re-levels the last ledge to exactly `ht` above the ground the player stands on.
func _relevel(w, ht: float) -> float:
	_tops[-1].top = w.ground_at(w.P.pos.x, w.P.pos.z, w.P.pos.y) + ht
	return _tops[-1].top


func _on_ledge(w, top: float) -> bool:
	return absf(w.P.pos.y - top) < 0.02 and w.P.on_ground and w.cols.ledge_top(w.P.pos.x, w.P.pos.z) > -1e8


# ---------------------------------------------------------------- mantle
func _mantle(h) -> void:
	# walking into a 1.4 m ledge is blocked (Collision.ledge_blocked); jumping into it pulls you up
	var w = fresh()
	var P = w.P
	var top := _ledge(w, 1.5, 1.4)
	w.input.fw = 1.0
	step(w, 90)
	h.ok(P.pos.y < top - 1.0 and P.mantle == null, "walking into a 1.4 m ledge: blocked, no mantle")
	w.jump_press(1000)
	var started := false
	var mid := false
	var paid := false
	for i in 90:
		var stb: float = P.st
		step(w, 1)
		if P.mantle != null:
			if not started:
				paid = P.st <= stb - PlayerSim.MANTLE_ST + 1e-4
			started = true
			if float(P.mantle.t) > 0.2 and float(P.mantle.t) < 0.3:
				mid = P.pos.y > P.mantle.a.y + 0.3 and P.pos.y < top
	h.ok(started, "jumping into a 1.4 m ledge starts a mantle")
	h.ok(mid, "mantle: the body rises along the edge midway")
	h.ok(_on_ledge(w, top), "mantle ends standing on the ledge (y %.2f vs %.2f)" % [P.pos.y, top])
	h.ok(paid, "mantle costs %d stamina" % int(PlayerSim.MANTLE_ST))
	h.ok(w.events.any(func(e): return e.k == "mantle"), "mantle fx event")
	# exactly at the limit (1.6 m): still climbable
	w = fresh()
	P = w.P
	top = _ledge(w, 1.0, 1.6)
	w.input.fw = 1.0
	step(w, 40)
	top = _relevel(w, 1.6)
	w.jump_press(1000)
	var m16 := false
	for i in 50:
		step(w, 1)
		m16 = m16 or P.mantle != null
	w.input.fw = 0.0
	step(w, 10)
	h.ok(m16, "1.6 m ledge: mantle started")
	h.ok(_on_ledge(w, top), "1.6 m ledge: mantled")
	# too high (1.9 m): never on top
	w = fresh()
	P = w.P
	top = _ledge(w, 1.0, 1.9)
	w.input.fw = 1.0
	step(w, 40)
	top = _relevel(w, 1.7)
	var any := false
	for j in 3:
		w.jump_press(1000 + j * 2000)
		for i in 60:
			step(w, 1)
			any = any or P.mantle != null
	h.ok(not any, "1.7 m ledge: no mantle")
	# no stamina: no mantle
	w = fresh()
	P = w.P
	top = _ledge(w, 1.0, 1.2)
	w.input.fw = 1.0
	step(w, 40)
	P.st = 3.0
	w.jump_press(1000)
	var any2 := false
	for i in 40:
		P.st = minf(P.st, 3.0)
		step(w, 1)
		any2 = any2 or P.mantle != null
	h.ok(not any2, "mantle needs %d stamina" % int(PlayerSim.MANTLE_ST))
	# not facing it (no input, just momentum-free jump next to it): no mantle
	w = fresh()
	P = w.P
	top = _ledge(w, 0.2, 1.2)
	w.jump_press(1000)
	var any3 := false
	for i in 50:
		step(w, 1)
		any3 = any3 or P.mantle != null
	h.ok(not any3, "jump without facing the ledge: no mantle")


# ---------------------------------------------------------------- Anime Dash (sustituye a la voltereta)
func _anime_dash(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.fw = 1.0
	var p0: Vector3 = P.pos
	w.dash()
	h.eq(P.st, 82.0, "dash (C) still costs 18 stamina")
	h.eq(P.adash_t, PlayerSim.DASH_T, "ground dash starts the anime dash")
	h.eq(P.roll_t, 0.0, "no dodge roll any more")
	step(w, 8) # .13 s: inside the dash
	var hp0: float = P.hp
	PlayerSim.damage_player(w, 30, 1, 0)
	h.eq(P.hp, hp0, "dash i-frames")
	h.ok(Vector2(P.vel.x, P.vel.z).length() > 20.0, "full speed mid-dash (%.1f m/s)" % Vector2(P.vel.x, P.vel.z).length())
	step(w, 8)
	var moved := Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	h.ok(moved > 3.4 and moved < 6.0, "dash carries the hero 3.4–6 m (%.2f)" % moved)
	h.ok(P.adash_t <= 0.0, "dash over after %.2f s" % PlayerSim.DASH_T)
	var hs := Vector2(P.vel.x, P.vel.z).length()
	h.ok(hs >= PlayerSim.WALK_SPD * 0.99 and hs < 13.0, "leaves the dash at movement speed, no stop (%.1f m/s)" % hs)
	PlayerSim.damage_player(w, 30, 1, 0)
	h.ok(P.hp < hp0, "after the dash: hits land again")
	# a thin post in the way: the dash never goes through it (sub-stepped collision)
	w = fresh()
	P = w.P
	w.input.fw = 1.0
	var post := Vector2(P.pos.x + sdir.x * 2.5, P.pos.z + sdir.y * 2.5)
	P.yaw = atan2(sdir.x, sdir.y)
	w.cols.add_col(post.x, post.y, 0.15)
	var s0 := Vector2(P.pos.x, P.pos.z)
	w.dash()
	w.input.fw = 0.0
	for i in 6:
		w.sim(1.0 / 20.0) # 20 FPS: 1.1 m per frame without sub-steps
	var along := (Vector2(P.pos.x, P.pos.z) - s0).dot(sdir)
	h.ok(along < 2.5, "dash at 20 FPS stops at a 15 cm post (%.2f m along, post at 2.5)" % along)
	# a creature in the way: the dash stops against it
	w = fresh()
	P = w.P
	P.adm.noai = true
	P.yaw = atan2(sdir.x, sdir.y)
	w.input.fw = 1.0
	var Mobs = load("res://scripts/sim/mobs.gd")
	var m = Mobs.mk_mob(w, "lobo", P.pos.x + sdir.x * 3.0, P.pos.z + sdir.y * 3.0)
	s0 = Vector2(P.pos.x, P.pos.z)
	w.dash()
	w.input.fw = 0.0
	step(w, 20)
	along = (Vector2(P.pos.x, P.pos.z) - s0).dot(sdir)
	h.ok(along < 3.0, "dash stops at a creature (%.2f m along, wolf at 3)" % along)
	h.ok(Vector2(P.pos.x - m.pos.x, P.pos.z - m.pos.z).length() >= float(m.get("r", 0.6)) + 0.3, "not inside the creature")
	# airborne dash: aerial impulse, still no roll
	w = fresh()
	P = w.P
	P.pos.y += 10.0
	P.on_ground = false
	w.dash()
	h.eq(P.roll_t, 0.0, "air dash: no roll")
	h.ok(P.adash_air, "air dash flagged for its pose")
	var st := HeroVisual.state_of(P)
	h.ok(st.has("adash") and float(st.adash) >= 0.0, "hero pose gets the dash progress")


# ---------------------------------------------------------------- aerial tricks
func _tricks(h) -> void:
	var w = fresh()
	var P = w.P
	var seen := {}
	var prev := ""
	var repeats := 0
	var clean := true
	for n in 60:
		P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y) # siempre desde el mismo sitio llano
		P.on_ground = true
		P.vel = Vector3(sdir.x * 11.0, 0, sdir.y * 11.0)
		P.chain_t = 1.0
		P.st = 100.0
		w.jump_press(n * 1000.0)
		if P.trick != "":
			h.ok(false, "a normal running jump does no trick (%s)" % P.trick)
		for i in 8: # subiendo: el doble salto (las acrobacias de salto son solo suyas)
			w.sim(DT)
		w.jump_press(n * 1000.0 + 150.0)
		if P.trick == "":
			continue
		seen[P.trick] = true
		if P.trick == prev:
			repeats += 1
		prev = P.trick
		var dur: float = P.trick_dur
		if seen.size() == 1 and repeats == 0 and prev == P.trick:
			h.ok(dur >= 0.35 and dur <= 0.95, "trick length fits the airtime (%.2f s)" % dur)
		var t := 0.0
		while not P.on_ground and t < 3.0:
			w.sim(DT)
			t += DT
			if P.on_ground and P.trick != "":
				clean = false
		if P.trick != "":
			clean = false
		if t < dur * 0.95:
			h.ok(false, "trick finishes before landing (air %.2f s, trick %.2f s)" % [t, dur])
	h.ok(seen.size() >= 3, "several different tricks appear (%s)" % [seen.keys()])
	h.eq(repeats, 0, "never the same trick twice in a row")
	h.ok(clean, "no trick is still playing on the ground")
	# a standing jump without a chain: never a trick
	w = fresh()
	P = w.P
	var any := false
	for n in 40:
		P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
		P.on_ground = true
		P.vel = Vector3.ZERO
		P.chain_t = 0.0
		w.jump_press(n * 1000.0)
		any = any or P.trick != ""
		while not P.on_ground:
			w.sim(DT)
	h.ok(not any, "standing jump: plain jump, no trick")
	_fly_tricks(h)


## Acrobacias de vuelo (player_sim.gd FTRICKS): salen volando rápido, distintas, nunca dos iguales seguidas, con
## pausa entre ellas, no mueven al jugador más que el vuelo normal y se acaban al dejar de volar.
func _fly_tricks(h) -> void:
	var w = fresh()
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y) + 30.0, spot.y)
	P.mp = 100.0
	P.eq.botas = "botas_lev" # volar pide botas de levitación o el hechizo (flight.gd)
	PlayerSim.set_fly(w, true)
	h.ok(P.fly and P.fly_t == 0.0 and P.ftrick == "", "takeoff: flying, the takeoff clock reset")
	var seen := {}
	var order: Array = []
	var starts: Array = []
	var t := 0.0
	var prev := ""
	var boost_hits := 0
	while t < 90.0:
		P.mp = 100.0
		P.pos.y = maxf(P.pos.y, Terrain.ground(P.pos.x, P.pos.z) + 30.0)
		w.input.fw = 1.0
		w.input.run = fmod(t, 6.0) > 3.0 # turbo a ratos: cada arranque puede dar un impulso o una voltereta
		w.sim(DT)
		t += DT
		if P.ftrick != "" and P.ftrick != prev:
			seen[P.ftrick] = true
			order.append(String(P.ftrick))
			starts.append(t)
			if String(P.ftrick) == "impulse" or String(P.ftrick) == "flip":
				boost_hits += 1
		prev = String(P.ftrick)
	h.ok(seen.size() >= 3, "flying: several different flight tricks (%s)" % [seen.keys()])
	h.ok(boost_hits > 0, "a boost start can throw an impulse or a flip")
	var rep := 0
	for i in range(1, order.size()):
		if order[i] == order[i - 1]:
			rep += 1
	h.eq(rep, 0, "never the same flight trick twice in a row")
	var gap := 99.0
	for i in range(1, starts.size()):
		gap = minf(gap, float(starts[i]) - float(starts[i - 1]))
	h.ok(gap >= PlayerSim.FTRICK_CD, "a pause between flight tricks (%.2f s)" % gap)
	h.ok(order.size() <= int(90.0 / PlayerSim.FTRICK_CD) + 1, "tricks are occasional (%d in 90 s)" % order.size())
	# el giro es solo del modelo: la velocidad del vuelo no cambia por empezar una acrobacia
	P.ftrick = ""
	P.f_cd = 0.0
	var v0: Vector3 = P.vel
	PlayerSim.start_ftrick(w, "barrel")
	w.sim(DT)
	h.ok(P.ftrick == "barrel" and P.vel.distance_to(v0) < 2.0, "a flight trick leaves the flight physics alone")
	PlayerSim.set_fly(w, false)
	w.sim(DT)
	h.eq(P.ftrick, "", "no flight trick once the flight ends")
	PlayerSim.start_ftrick(w, "barrel")
	h.eq(P.ftrick, "", "no flight trick on foot")


# ---------------------------------------------------------------- slide
func _slide(h) -> void:
	var found := false
	var sp := Vector2.ZERO
	for i in 20000:
		var a := i * 0.61
		var r := 60.0 + i * 0.012
		var x := sin(a) * r
		var z := cos(a) * r
		if Terrain.ground(x, z) < 3.0:
			continue
		var ok := Terrain.slope_at(x, z) > PlayerSim.SLIDE_SLOPE + 0.2
		for k in 8: # a steep patch around it
			var b := k * TAU / 8.0
			ok = ok and Terrain.slope_at(x + sin(b) * 0.8, z + cos(b) * 0.8) > PlayerSim.SLIDE_SLOPE + 0.05
		if ok:
			found = true
			sp = Vector2(x, z)
			break
	h.ok(found, "found a steep slope")
	if not found:
		return
	var w = fresh()
	var P = w.P
	P.pos = Vector3(sp.x, Terrain.ground(sp.x, sp.y), sp.y)
	var y0: float = P.pos.y
	step(w, 1)
	h.ok(P.slide, "standing on a slope > %.1f: sliding" % PlayerSim.SLIDE_SLOPE)
	step(w, 29)
	h.ok(P.pos.y < y0 - 0.4, "slid down %.2f m in .5 s" % (y0 - P.pos.y))
	h.ok(P.hs <= PlayerSim.SLIDE_MAX + 1e-3, "slide speed capped at %.0f" % PlayerSim.SLIDE_MAX)
	# flat ground: no slide
	w = fresh()
	step(w, 10)
	h.ok(not w.P.slide, "flat ground: no slide")


# ---------------------------------------------------------------- landing
func _landing(h) -> void:
	var w = fresh()
	var P = w.P
	P.pos.y += 4.0
	P.on_ground = false
	var landed := false
	for i in 120:
		step(w, 1)
		if P.on_ground:
			landed = true
			break
	h.ok(landed, "fell 4 m and landed")
	h.ok(P.land_t > 0.0 and P.land_k > 0.3, "hard landing: dip (land_t %.2f, k %.2f)" % [P.land_t, P.land_k])
	h.eq(P.hp, 100.0, "landing dip is visual: no damage")
	step(w, 30)
	h.eq(P.land_t, 0.0, "dip over after %.1f s" % PlayerSim.LAND_T)
	# a step down (.3 m): no dip
	w = fresh()
	P = w.P
	P.pos.y += 0.3
	P.on_ground = false
	step(w, 20)
	h.ok(P.on_ground and P.land_t == 0.0, "small drop: no dip")


# ---------------------------------------------------------------- turning
func _turning(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.fw = 1.0
	w.input.run = true
	step(w, 60)
	var a0 := Vector2(P.vel.x, P.vel.z).angle()
	w.input.fw = 0.0
	w.input.st = 1.0 # 90° to the side
	step(w, 1)
	var a1 := Vector2(P.vel.x, P.vel.z).angle()
	h.ok(absf(wrapf(a1 - a0, -PI, PI)) <= PlayerSim.TURN_RATE * DT + 1e-3, "running: heading turns at most TURN_RATE per frame")
	step(w, 40)
	var want := Vector2(-cos(P.yaw), sin(P.yaw)).angle()
	h.near(wrapf(Vector2(P.vel.x, P.vel.z).angle() - want, -PI, PI), 0.0, 1e-3, "running: heading reaches the input")
	h.near(P.hs, PlayerSim.RUN_SPD, 0.05, "turning keeps the run speed")


# ---------------------------------------------------------------- gait (no foot sliding)
## Mean horizontal speed (world) of the lower foot's sole while that leg is near vertical (mid-stance),
## for a hero moving at `hs` along +z, over 2 s at 60 Hz. `v2` off = the reference's fixed cadence.
func _slip(h, hs: float, v2: bool) -> float:
	var w = World.new()
	var hv = HeroVisual.new()
	h.tree.root.add_child(hv)
	var P = w.P
	P.vis_rot = 0.0
	P.hs = hs
	P.on_ground = true
	if not v2:
		P.set("roll_t", 0.0)
	var prev = null
	var sum := 0.0
	var n := 0
	var t := 2.0
	for i in 120:
		t += DT
		hv.position.z += hs * DT
		if v2:
			hv.anim(P, t, DT)
		else:
			hv.model.anim({"hs": hs, "ground": true}, t)
		var y0: float = (hv.legs[0].global_transform * Vector3(0, -0.44, 0)).y
		var y1: float = (hv.legs[1].global_transform * Vector3(0, -0.44, 0)).y
		var lo: Node3D = hv.legs[0] if y0 < y1 else hv.legs[1]
		var sole: Vector3 = lo.global_transform * Vector3(0, -0.44, 0)
		if prev != null and prev[0] == lo and absf(lo.rotation.x) < 0.25:
			sum += Vector2(sole.x - prev[1].x, sole.z - prev[1].z).length() / DT
			n += 1
		prev = [lo, sole]
	hv.queue_free()
	return sum / maxf(1, n)


func _gait(h) -> void:
	h.near(HeroModel.stride_amp(5.0), 0.7, 1e-9, "walk amplitude stays the reference's .7")
	h.ok(HeroModel.stride_amp(10.0) > 0.95 and HeroModel.stride_amp(1.0) < 0.6, "stride: short steps slow, long running stride")
	for hs in [2.0, 5.4, 10.0]:
		var r := HeroModel.stride_rate(hs)
		h.near(HeroModel.STRIDE_L * HeroModel.stride_amp(hs) * r, hs, 1e-6, "stride rate: planted foot moves at ground speed (%.1f m/s)" % hs)
		var s2 := _slip(h, hs, true)
		var s0 := _slip(h, hs, false)
		h.ok(s2 < 0.15 * hs and s2 < s0, "%.1f m/s: planted foot slips %.2f m/s (fixed cadence %.2f)" % [hs, s2, s0])


# ---------------------------------------------------------------- feel poses
func _poses(h) -> void:
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.set_gear("katana", null, "arma")
	# jump arc
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "vy": 7.0}, 2.0)
	var up_l: float = hm.leg_l.rotation.x
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "vy": -7.0}, 2.0)
	var dn_l: float = hm.leg_l.rotation.x
	h.ok(up_l < -1.1 and dn_l > -0.4, "jump arc: knee drives up rising (%.2f), legs reach down falling (%.2f)" % [up_l, dn_l])
	hm.anim({"hs": 0.0, "ground": false}, 2.0)
	h.near(hm.leg_l.rotation.x, -0.7, 1e-6, "no vy key: reference air pose")
	# guard: raised fast, higher in the parry window, settled after it
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 0.0}, 2.0)
	var a0: float = hm.arm_r.rotation.x
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 0.12}, 2.0)
	var a1: float = hm.arm_r.rotation.x
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 1.0}, 2.0)
	var a2: float = hm.arm_r.rotation.x
	h.ok(a0 > -0.2 and a1 < -1.35 and absf(a2 + 1.35) < 1e-6, "guard: rises from rest (%.2f), parry window higher (%.2f), then the block pose (%.2f)" % [a0, a1, a2])
	h.near(hm.arm_r.rotation.z, 0.75, 1e-6, "settled guard: blade across the body")
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 1.0, "blk": 1.0}, 2.0)
	h.ok(hm.arm_r.rotation.x > a2 + 0.2 and hm.body.rotation.x < 0.0, "block recoil: arms driven back, body rocks back")
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 0.2, "pry": 1.0}, 2.0)
	h.ok(hm.arm_r.rotation.z > 0.75 + 0.3, "parry: blade sweeps aside")
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "rip": 0.4}, 2.0)
	h.ok(hm.w_hand.visible and hm.body.rotation.x > 0.15, "riposte window: weapon out, leaning in")
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "kb": 1.0, "hurt": 0.5}, 2.0)
	h.ok(hm.body.rotation.x < -0.4, "knockback: thrown back")
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "stun": true}, 2.0)
	h.near(hm.body.position.y, 0.46, 1e-6, "stagger keeps the slumped height")
	g.free()
	# HeroVisual wiring from P
	var w = fresh()
	var P = w.P
	P.on_ground = false
	P.vel.y = 5.0
	h.near(float(HeroVisual.state_of(P).vy), 5.0, 1e-9, "state_of: vy in the air")
	P.on_ground = true
	P.grd = true
	P.grd_t = 0.1
	P.rip_t = 0.3
	var st := HeroVisual.state_of(P)
	h.ok(st.has("grd_t") and st.has("rip") and not st.has("vy"), "state_of: guard time and riposte window")
	var hv = HeroVisual.new()
	hv.feel([{"k": "block", "p": P.pos + Vector3(0, 1, 0.5)}], P)
	hv.anim(P, 2.0, DT)
	h.ok(hv._blk > 0.9, "feel: a block on the guard starts the recoil")
	for i in 20:
		hv.anim(P, 2.0, DT)
	h.eq(hv._blk, 0.0, "block recoil over in %.2f s" % HeroVisual.BLK_T)
	P.grd = false
	hv.feel([{"k": "block", "p": P.pos}], P)
	h.eq(hv._blk, 0.0, "no guard: an enemy block is not the hero's recoil")
	hv.free()


# ---------------------------------------------------------------- hit-stop
func _hit_stop(h) -> void:
	var P = fresh().P
	# only explicit hit-stop events naming the local player count (hero_visual.gd hit_stop_for)
	h.eq(HeroVisual.hit_stop_for([{"k": "slash", "big": false}, {"k": "floater", "n": 12, "e": ""}], P), 0.0, "a slash and a damage number nearby: no hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "gbreak", "p": P.pos}, {"k": "kick", "hit": true}], P), 0.0, "someone else's guard break / kick: none")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "by": "P", "s": "hit"}], P), HeroVisual.HS_HIT, "own blow connects: hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "by": "P", "s": "big"}], P), HeroVisual.HS_BIG, "own heavy blow: longer hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "by": "P", "s": "kick"}], P), HeroVisual.HS_KICK, "kick lands: hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "to": "P", "s": "break"}], P), HeroVisual.HS_BREAK, "own guard broken: hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "to": "P", "s": "perfect"}], P), HeroVisual.HS_PERFECT, "perfect parry: longest hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "to": "P", "s": "block"}], P), HeroVisual.HS_BLOCK, "block on the guard: short hit-stop")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "by": "m12", "to": "m13", "s": "hit"}], P), 0.0, "NPC vs NPC: none")
	h.eq(HeroVisual.hit_stop_for([{"k": "hstop", "by": "P", "s": "hit", "_net": true}], P), 0.0, "remote player's swing: none")
	# budget: at most 25 % of any second
	var hist: Array = []
	var tot := 0.0
	var t := 0.0
	while t < 1.0:
		tot += HeroVisual.hs_grant(hist, t, HeroVisual.HS_PERFECT)
		t += 0.05
	h.ok(tot <= HeroVisual.HS_BUDGET + 1e-6, "hit-stop capped at 25 %% of a second (%.3f s)" % tot)
	h.ok(HeroVisual.hs_grant(hist, 2.5, HeroVisual.HS_HIT) > 0.0, "budget refills after the window")
	h.ok(HeroVisual.HS_PERFECT <= 0.12 and HeroVisual.HS_SCALE < 0.1, "hit-stops stay short (<= .12 s)")


# ---------------------------------------------------------------- swings: twist range, hips lead, combo flow, cape
func _swings(h) -> void:
	h.eq(HeroModel.limit_twist(0.5), 0.5, "small twists untouched")
	h.ok(absf(HeroModel.limit_twist(2.9)) <= HeroModel.TWIST_LIM and absf(HeroModel.limit_twist(-3.4)) <= HeroModel.TWIST_LIM, "twist capped at %.0f deg" % rad_to_deg(HeroModel.TWIST_LIM))
	for ty in ["katana", "hacha", "espada", "daga", "lanza", "mandoble", "elfica", "puno"]:
		var hm = HeroModel.new()
		var g: Node3D = hm.build("#a01828")
		var worst := 0.0
		var leg_ok := true
		var cape_ok := true
		for side in [1, -1]:
			for i in 61:
				var A := {"w": ty, "p": i / 60.0, "big": false, "side": side}
				hm.anim({"hs": 0.0, "ground": true, "v2": true, "atk": A}, 2.0 + (i + (0 if side == 1 else 80)) / 60.0)
				worst = maxf(worst, absf(hm.body.rotation.y))
				leg_ok = leg_ok and absf(hm.body.rotation.y + hm.leg_l.rotation.y) <= HeroModel.HIP_SHARE * HeroModel.TWIST_LIM + 1e-6
				cape_ok = cape_ok and absf(hm.cape.rotation.y) <= 0.6 + 1e-6 and hm.cape.rotation.x <= 1.6
		h.ok(worst <= HeroModel.TWIST_LIM + 1e-6, "%s swing: torso twist <= %.0f deg (max %.0f)" % [ty, rad_to_deg(HeroModel.TWIST_LIM), rad_to_deg(worst)])
		h.ok(leg_ok, "%s swing: hips/legs turn at most %.0f deg (feet planted)" % [ty, rad_to_deg(HeroModel.HIP_SHARE * HeroModel.TWIST_LIM)])
		h.ok(cape_ok, "%s swing: cape stays behind (no sideways flare)" % ty)
		g.free()
	# without v2 the reference twist is kept (test_models checks the exact values)
	var hm2 = HeroModel.new()
	var g2: Node3D = hm2.build("#a01828")
	hm2.anim({"hs": 0.0, "ground": true, "atk": {"w": "katana", "p": 0.62, "big": false, "side": 1}}, 2.0)
	h.ok(hm2.body.rotation.y < -1.5, "no v2: reference katana twist")
	# whirlwind (big espada) still spins the whole body
	hm2.anim({"hs": 0.0, "ground": true, "v2": true, "atk": {"w": "espada", "p": 0.5, "big": true, "side": 1}}, 3.0)
	h.ok(absf(hm2.body.rotation.y) > 2.0, "whirlwind: full spin kept")
	g2.free()
	# combo flow: the frame after a hit ends does not snap to idle; it settles within the blend
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	var t := 2.0
	for i in 26:
		hm.anim({"hs": 0.0, "ground": true, "v2": true, "atk": {"w": "katana", "p": minf(1.0, i / 25.0), "big": false, "side": 1}}, t)
		t += DT
	var a_end: float = hm.arm_r.rotation.x
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "drawn": true}, t)
	t += DT
	var a1: float = hm.arm_r.rotation.x
	var idle := -0.08 + sin(t * 2.2) * 0.05
	h.ok(absf(a1 - a_end) < absf(idle - a_end) * 0.5, "combo: no snap to idle after a hit (%.2f -> %.2f, idle %.2f)" % [a_end, a1, idle])
	for i in 30:
		hm.anim({"hs": 0.0, "ground": true, "v2": true, "drawn": true}, t)
		t += DT
	h.near(hm.arm_r.rotation.x, -0.08 + sin((t - DT) * 2.2) * 0.05, 0.03, "combo blend settles to the idle pose")
	# next hit starts from where the last left off
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "atk": {"w": "katana", "p": 0.0, "big": false, "side": 1}}, t)
	var y0: float = hm.body.rotation.y
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "atk": {"w": "katana", "p": 0.25, "big": false, "side": -1}}, t + DT)
	h.ok(absf(hm.body.rotation.y - y0) < 0.4, "combo: the next swing blends in (twist step %.2f)" % absf(hm.body.rotation.y - y0))
	# cape: lags the turn, then settles back
	for i in 40:
		hm.anim({"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": 1.0}, t)
		t += DT
	var cy0: float = hm.cape.rotation.y
	hm.anim({"hs": 0.0, "ground": true, "v2": true}, t)
	t += DT
	h.ok(absf(hm.cape.rotation.y) > absf(cy0) + 0.005, "cape trails when the shoulders turn")
	for i in 90:
		hm.anim({"hs": 0.0, "ground": true, "v2": true}, t)
		t += DT
	h.ok(absf(hm.cape.rotation.y) < 0.01 and absf(hm.cape.rotation.x - (0.25 + sin((t - DT) * 9) * 0.08)) < 0.03, "cape settles")
	g.free()
