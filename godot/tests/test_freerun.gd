## Free-running and the movement keys (freerun.gd, player_sim.gd, main.gd mapping): Space tap = jump / hold =
## sprint, Shift = crouch (hold or toggle, N alias) feeding the stealth state, auto vault / run-mantle / climb /
## gap leap / drop roll, mounted gallop on Space, flight and swimming on the new keys, never clipping into
## geometry, the co-op pose code and the poses. World.new() (no worldgen), spawning off, 60 Hz.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Freerun := preload("res://scripts/sim/freerun.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")
const Settings := preload("res://scripts/game/settings.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO
var sdir := Vector2(0, 1)


func run(h) -> void:
	_find_flat(h)
	_keys(h)
	_crouch(h)
	_vault(h)
	_mantle_climb(h)
	_leap_roll(h)
	_mounted(h)
	_fly_swim(h)
	_sprint_feel(h)
	_net_poses(h)
	h.finished = true


func _find_flat(h) -> void:
	for i in 600:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 61:
			var px := x + sin(a) * k * 1.0
			var pz := z + cos(a) * k * 1.0
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0:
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
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func g0() -> float:
	return Terrain.ground(spot.x, spot.y)


## Point `d` m ahead of the spot along sdir (`s` m to the side).
func ahead(d: float, s := 0.0) -> Vector2:
	return spot + sdir * d + Vector2(sdir.y, -sdir.x) * s


## A wall box `ht` tall, `th` thick, 30 m wide, `d` m ahead (built-wall style AABB: the path runs
## along an axis-aligned direction only approximately, so it is a square-ish box sized to cover the path).
func wall_box(w, d: float, ht: float, th: float) -> Dictionary:
	var c := ahead(d + th * 0.5)
	# AABB covering a th-thick slab across sdir: use the dominant axis of sdir
	var bx: Dictionary
	if absf(sdir.x) > absf(sdir.y):
		bx = {"x0": c.x - th * 0.5, "x1": c.x + th * 0.5, "z0": c.y - 15.0, "z1": c.y + 15.0}
	else:
		bx = {"x0": c.x - 15.0, "x1": c.x + 15.0, "z0": c.y - th * 0.5, "z1": c.y + th * 0.5}
	var gy: float = Terrain.ground(c.x, c.y)
	bx.y0 = gy - 0.3
	bx.y1 = gy + ht
	w.cols.boxes.append(bx)
	return bx


## A baked landmark floor (terrace) `ht` above the terrain, from `d0` to `d1` m ahead, 24 m wide.
func terrace(w, d0: float, d1: float, ht: float, lm := "test") -> float:
	var top := g0() + ht
	var pts := [ahead(d0, -12), ahead(d0, 12), ahead(d1, -12), ahead(d1, 12)]
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var o := spot
	var dd := sdir
	w.cols.surfs.append({"x0": lo.x, "x1": hi.x, "z0": lo.y, "z1": hi.y, "lm": lm,
		"h": func(x: float, z: float) -> float:
			var s := (Vector2(x, z) - o).dot(dd)
			var side := absf((Vector2(x, z) - o).dot(Vector2(dd.y, -dd.x)))
			return top if s >= d0 and s <= d1 and side <= 12.0 else -1e9})
	return top


## Every collider the body overlaps below its top (the same tolerance push_out leaves: 4 cm).
func clipping(w, p: Vector3) -> bool:
	return not Freerun.body_clear(w, p, 0.06)


## Sprints straight ahead for n frames; returns {kinds seen, clipped frames, min y, max hs after a move}.
func sprint(w, n: int, run := true) -> Dictionary:
	var P = w.P
	w.input.fw = 1.0
	w.input.run = run
	var kinds := {}
	var clip := 0
	var miny := INF
	var leap := false
	for i in n:
		step(w, 1)
		if P.mantle != null:
			kinds[String(P.mantle.get("k", "jump-mantle"))] = true
		if P.leap_t > 0:
			leap = true
		if clipping(w, P.pos):
			clip += 1
		miny = minf(miny, P.pos.y)
	w.input.fw = 0.0
	w.input.run = false
	return {"kinds": kinds, "clip": clip, "miny": miny, "leap": leap}


## True when the hero is on the spot's side of a thin wall box (its thin axis).
func near_side(w, bx: Dictionary) -> bool:
	if float(bx.x1) - float(bx.x0) < float(bx.z1) - float(bx.z0):
		var cx := (float(bx.x0) + float(bx.x1)) * 0.5
		return signf(w.P.pos.x - cx) == signf(spot.x - cx)
	var cz := (float(bx.z0) + float(bx.z1)) * 0.5
	return signf(w.P.pos.z - cz) == signf(spot.y - cz)


func along(w) -> float:
	return (Vector2(w.P.pos.x, w.P.pos.z) - spot).dot(sdir)


# ---------------------------------------------------------------- keys
func _keys(h) -> void:
	var w = fresh()
	var P = w.P
	Freerun.read_keys(w, true, false, false, false)
	h.ok(w.input.run and w.input.up and not w.input.down and not w.input.crouch, "Space held: sprint (input.run) and rise (input.up)")
	Freerun.read_keys(w, false, true, false, false)
	h.ok(not w.input.run and w.input.crouch and w.input.down, "Shift held: crouch, and descend in flight; no sprint")
	Freerun.read_keys(w, false, true, false, true)
	h.ok(not w.input.crouch, "Shift in toggle mode: the press toggles, the held key does not crouch")
	Freerun.read_keys(w, false, false, true, false)
	h.ok(w.input.down and not w.input.crouch, "Z: descend only")
	# tap = jump (on release)
	w.input.fw = 1.0
	Freerun.space_press(w, 1000)
	h.ok(P.on_ground and P.vel.y == 0.0, "Space down while moving: no jump yet (tap or hold?)")
	Freerun.space_release(w, 1000 + Freerun.TAP_MS - 60)
	h.near(P.vel.y, 7.8, 1e-6, "Space tap: jump 7.8")
	w.input.fw = 0.0
	h.ok(not P.on_ground, "tap: airborne")
	# airborne presses act at once: double jump, then take off
	Freerun.space_press(w, 1300)
	h.eq(P.jumps, 1, "second press in the air: double jump at once")
	Freerun.space_release(w, 1350)
	h.eq(P.jumps, 1, "its release does not jump again")
	P.eq.botas = "botas_lev" # volar necesita las botas o el hechizo (flight.gd)
	Freerun.space_press(w, 1600)
	h.ok(P.fly, "third press: fly")
	Freerun.space_release(w, 1650)
	Freerun.space_press(w, 3000)
	Freerun.space_release(w, 3050)
	Freerun.space_press(w, 3200)
	h.ok(not P.fly, "flying: double tap Space lets go")
	# standing still: Space jumps on the press (nothing to sprint, no release lag)
	w = fresh()
	P = w.P
	Freerun.space_press(w, 1000)
	h.near(P.vel.y, 7.8, 1e-6, "standing still: Space press jumps at once")
	Freerun.space_release(w, 1100)
	h.eq(P.jumps, 0, "... and its release does not double jump")
	# hold = sprint, release does not jump
	w = fresh()
	P = w.P
	w.input.fw = 1.0
	Freerun.space_press(w, 1000)
	Freerun.read_keys(w, true, false, false, false)
	step(w, 40)
	h.ok(P.hs > 9.5, "Space held + W: sprint (%.1f m/s)" % P.hs)
	Freerun.space_release(w, 1700)
	Freerun.read_keys(w, false, false, false, false)
	step(w, 1)
	h.ok(P.on_ground and P.vel.y <= 0.0, "releasing a held Space: no jump")
	# main.gd wiring (source): Space → Freerun press/release + held keys, Shift no longer runs, N alias
	var src := FileAccess.get_file_as_string("res://scripts/game/main.gd")
	h.ok(src.count("KEY_SPACE: Freerun.space_press(") == 2, "main.gd: Space press → Freerun.space_press (play and build mode)")
	h.ok(src.contains("Freerun.space_release(world"), "main.gd: Space release → Freerun.space_release")
	h.ok(src.contains("Freerun.read_keys(world, Input.is_physical_key_pressed(KEY_SPACE), Input.is_physical_key_pressed(KEY_SHIFT)"), "main.gd: held Space / Shift → read_keys")
	h.ok(not src.contains("input.run = Input.is_physical_key_pressed(KEY_SHIFT)"), "main.gd: Shift is not run any more")
	h.ok(src.contains("KEY_N: load(\"res://scripts/sim/player_sim.gd\").toggle_sneak(world)"), "main.gd: N still toggles the crouch")
	h.ok(src.contains("Freerun.crouch_press(world"), "main.gd: Shift press → crouch toggle mode")
	# menu key table and settings
	var keys: Dictionary = {}
	for kv in load("res://scripts/game/main_menu.gd").KEYS:
		keys[kv[0]] = kv[1]
	h.ok(keys.has("Mayús") and String(keys["Mayús"]).contains("Agacharse"), "key table: Mayús agacharse")
	h.ok(keys.has("Espacio") and String(keys["Espacio"]).contains("esprintar") and String(keys["Espacio"]).contains("galopar"), "key table: Espacio saltar / esprintar / galopar")
	h.ok(Settings.SCHEMA.has("crouch_toggle") and Settings.defaults().crouch_toggle == false, "Opciones: crouch_toggle (hold by default)")
	h.eq(Settings.sanitize({"crouch_toggle": true}).crouch_toggle, true, "crouch_toggle saved / loaded")


# ---------------------------------------------------------------- crouch / stealth
func _crouch(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.crouch = true
	w.input.fw = 1.0
	step(w, 90)
	h.ok(P.sneak, "Shift held: crouched (P.sneak)")
	h.near(P.hs, 5.4 * PlayerSim.SNEAK_SPD, 1e-3, "crouched walk: half speed")
	var q := {"local": true}
	h.near(NpcAI.stealth_mul(w, q), NpcAI.SNEAK_MUL, 1e-9, "crouched: npc_ai.gd sees the sneak (stealth_mul)")
	h.near(NpcAI.noise_r(w, q), NpcAI.NOISE.sneak, 1e-9, "crouched: npc_ai.gd hears the sneak (noise)")
	h.ok(bool(Protocol.st(P, "A", true).a & Protocol.F_SNEAK), "crouched: co-op sneak flag")
	w.input.crouch = false
	step(w, 1)
	h.ok(not P.sneak, "Shift released: stands up")
	step(w, 60)
	h.near(P.hs, 5.4, 1e-3, "walking again: 5.4")
	# toggle (N, or Shift in toggle mode)
	PlayerSim.toggle_sneak(w)
	step(w, 30)
	h.ok(P.sneak and P.sneak_lock, "N: crouch stays on without holding")
	Freerun.crouch_press(w, false)
	h.ok(P.sneak, "Shift press in hold mode: no toggle")
	Freerun.crouch_press(w, true)
	h.ok(not P.sneak, "Shift press in toggle mode: toggles off")
	Freerun.crouch_press(w, true)
	h.ok(P.sneak, "... and on")
	# sprint ends it; holding Shift crouches again after the sprint
	w.input.run = true
	step(w, 5)
	h.ok(not P.sneak and not P.sneak_lock, "sprinting ends the crouch")
	w.input.crouch = true
	step(w, 5)
	h.ok(not P.sneak, "sprint + Shift: sprint wins")
	w.input.run = false
	step(w, 2)
	h.ok(P.sneak, "sprint released, Shift still held: crouched")
	w.input.crouch = false
	w.input.fw = 0.0
	step(w, 2)
	# mounted / flying / swimming: no crouch
	P.mount = {"id": "m1", "kind": "lobo"}
	w.input.crouch = true
	step(w, 3)
	h.ok(not P.sneak, "mounted: Shift does not crouch")
	PlayerSim.toggle_sneak(w)
	h.ok(not P.sneak, "mounted: N does not crouch")
	P.mount = null
	w.input.crouch = false
	step(w, 1)
	# sneaky kill path: an unaware humanoid hit from behind (duel.gd) is unchanged; the pose is low
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.anim({"hs": 0.0, "ground": true, "v2": true}, 2.0)
	var stand_y: float = hm.body.position.y
	hm.anim({"hs": 0.0, "ground": true, "v2": true, "sneak": true}, 2.0)
	h.ok(hm.body.position.y < stand_y - 0.12 and hm.body.rotation.x > 0.4, "crouch pose: lower silhouette, leaning in")
	var ys := []
	for i in 30:
		hm.anim({"hs": 2.7, "ground": true, "v2": true, "sneak": true, "stride": i * 0.25}, 2.0 + i * DT)
		ys.append(hm.leg_l.rotation.x)
	h.ok(ys.max() - ys.min() > 0.6 and hm.body.position.y < 0.4, "crouch walk cycle: legs step while staying low")
	g.free()


# ---------------------------------------------------------------- vault
func _vault(h) -> void:
	# low built wall (1.0 m, 0.3 m thick)
	var w = fresh()
	var P = w.P
	var bx := wall_box(w, 6.0, 1.0, 0.3)
	var st0: float = P.st
	var r := sprint(w, 100)
	h.ok(r.kinds.has("vault"), "sprinting into a 1 m wall: vault")
	h.ok(along(w) > 6.3 + 0.38, "vault: ends past the wall (%.2f m)" % along(w))
	h.ok(P.on_ground and P.mantle == null, "vault: lands on the ground")
	h.eq(r.clip, 0, "vault: never inside the wall")
	# momentum: right after the vault the hero is still running
	w = fresh()
	P = w.P
	wall_box(w, 6.0, 1.0, 0.3)
	w.input.fw = 1.0
	w.input.run = true
	var after := -1.0
	var was := false
	var paid := false
	for i in 100:
		var stb: float = P.st
		step(w, 1)
		if P.mantle != null and not was:
			paid = P.st <= stb - Freerun.VAULT_ST + 1e-4
		if was and P.mantle == null and after < 0:
			after = P.hs
		was = P.mantle != null
	h.ok(after > 6.0, "vault keeps the run going (%.1f m/s out)" % after)
	h.ok(paid, "vault costs %d stamina" % int(Freerun.VAULT_ST))
	# walking into it: blocked, no vault
	w = fresh()
	P = w.P
	var wb := wall_box(w, 4.0, 1.0, 0.3)
	r = sprint(w, 120, false)
	h.ok(r.kinds.is_empty() and near_side(w, wb), "walking into a 1 m wall: blocked, no vault")
	# a rock with a height (worldgen rocks / ruin blocks): vaulted
	w = fresh()
	P = w.P
	var c := ahead(6.0)
	w.cols.add_col(c.x, c.y, 0.7, "rock", 0).h = 0.9
	r = sprint(w, 100)
	h.ok(r.kinds.has("vault") and along(w) > 6.8, "sprinting at a 0.9 m rock: vault over it")
	h.eq(r.clip, 0, "rock vault: never inside the rock")
	# a tree (no height): no move, pushed aside / blocked as before
	w = fresh()
	c = ahead(6.0)
	w.cols.add_col(c.x, c.y, 0.5, "tree", 0)
	r = sprint(w, 60)
	h.ok(r.kinds.is_empty(), "tree (no height): nothing to vault")
	h.eq(r.clip, 0, "tree: never inside it")
	# a tall thin rock pillar (2.5 m, circle: nothing to stand on): no vault, no climb
	w = fresh()
	c = ahead(6.0)
	w.cols.add_col(c.x, c.y, 0.6, null).h = 2.5
	r = sprint(w, 60)
	h.ok(r.kinds.is_empty(), "2.5 m pillar: no vault / climb (no top to stand on)")
	# no room behind the wall (a tall wall .5 m further on): no vault, and no clipping
	w = fresh()
	wb = wall_box(w, 6.0, 1.0, 0.3)
	wall_box(w, 6.8, 3.0, 0.3)
	r = sprint(w, 80)
	h.ok(not r.kinds.has("vault") and r.clip == 0 and near_side(w, wb), "blocked landing: no vault, never inside anything")
	# plan check: every waypoint of a vault is clear
	w = fresh()
	wall_box(w, 1.0, 1.1, 0.4)
	var plan: Dictionary = Freerun.plan_move(w, w.P.pos, sdir, 10.0)
	h.ok(plan.get("k", "") == "vault", "plan: 1.1 m wall ahead = vault")
	h.ok(Freerun.path_clear(w, plan.get("pts", [])), "plan: path clear of the wall")
	var over_ok := true
	for i in 101:
		var p: Vector3 = Freerun.path_at({"pts": plan.pts, "ts": plan.ts}, i / 100.0)
		over_ok = over_ok and not clipping(w, p)
	h.ok(over_ok, "plan: every point of the path is outside the wall")


# ---------------------------------------------------------------- run-mantle / climb
func _mantle_climb(h) -> void:
	# 1.4 m terrace: sprinting = mantle without a jump
	var w = fresh()
	var P = w.P
	var top := terrace(w, 6.0, 40.0, 1.4)
	var r := sprint(w, 90)
	h.ok(r.kinds.has("mantle"), "sprint into a 1.4 m ledge: run-mantle (no jump)")
	h.ok(absf(P.pos.y - top) < 0.05 and P.on_ground, "run-mantle: on top (%.2f vs %.2f)" % [P.pos.y, top])
	h.eq(r.clip, 0, "run-mantle: never inside the ledge")
	# 3 m terrace: climb
	w = fresh()
	P = w.P
	top = terrace(w, 6.0, 40.0, 3.0)
	var st_min := 1e9
	w.input.fw = 1.0
	w.input.run = true
	var climbed := false
	var clip := 0
	var paid := false
	for i in 150:
		var stb: float = P.st
		step(w, 1)
		if P.mantle != null and String(P.mantle.get("k", "")) == "climb":
			if not climbed:
				paid = P.st <= stb - Freerun.CLIMB_ST + 1e-4
			climbed = true
		if clipping(w, P.pos):
			clip += 1
	w.input.run = false
	w.input.fw = 0.0
	step(w, 30)
	h.ok(climbed, "sprint into a 3 m terrace: climb")
	h.ok(absf(P.pos.y - top) < 0.05 and P.on_ground, "climb: on top (%.2f vs %.2f)" % [P.pos.y, top])
	h.ok(paid, "climb costs %d stamina" % int(Freerun.CLIMB_ST))
	h.eq(clip, 0, "climb: never inside the terrace")
	# built wall, 3 m: climb onto its top
	w = fresh()
	P = w.P
	var bx := wall_box(w, 6.0, 3.0, 0.3)
	r = sprint(w, 130)
	h.ok(r.kinds.has("climb"), "sprint into a 3 m built wall: climb")
	h.eq(r.clip, 0, "wall climb: never inside the wall")
	# walk on: drop off the far side, rolling
	h.ok(P.pos.y > bx.y1 - 0.5 or along(w) > 6.3, "wall climb: over the top (y %.2f, top %.2f)" % [P.pos.y, bx.y1])
	# too tall (4.5 m): nothing
	w = fresh()
	P = w.P
	top = terrace(w, 6.0, 14.0, 4.5)
	r = sprint(w, 90)
	h.ok(r.kinds.is_empty() and P.pos.y < top - 3.0, "4.5 m face: no climb, stays below")
	h.eq(r.clip, 0, "4.5 m face: never inside")
	# no stamina: no climb
	w = fresh()
	P = w.P
	top = terrace(w, 4.0, 14.0, 3.0)
	w.input.fw = 1.0
	w.input.run = true
	var any := false
	for i in 90:
		P.st = minf(P.st, 8.0)
		step(w, 1)
		any = any or P.mantle != null
	h.ok(not any, "climb needs %d stamina" % int(Freerun.CLIMB_ST))
	# the jump mantle (test_mobility.gd) still works unchanged with a walk + jump
	w = fresh()
	P = w.P
	top = terrace(w, 1.5, 14.0, 1.4)
	w.input.fw = 1.0
	step(w, 60)
	w.jump_press(1000)
	var jm := false
	for i in 60:
		step(w, 1)
		jm = jm or (P.mantle != null and not P.mantle.has("k"))
	h.ok(jm and absf(P.pos.y - top) < 0.05, "walk + jump into a 1.4 m ledge: classic mantle still")


# ---------------------------------------------------------------- leap / drop roll
func _leap_roll(h) -> void:
	# two terraces 2.5 m up with a 3 m gap: sprinting off the first leaps onto the second
	var w = fresh()
	var P = w.P
	var top := terrace(w, -6.0, 8.0, 2.5, "a")
	terrace(w, 11.0, 24.0, 2.5, "b")
	P.pos.y = top
	step(w, 2)
	h.ok(absf(P.pos.y - top) < 0.05 and P.on_ground, "standing on the first terrace")
	var r := sprint(w, 120)
	h.ok(r.leap or w.events.any(func(e): return e.k == "leap"), "sprint off the edge over a 3 m gap: leap")
	h.ok(along(w) > 11.5 and absf(P.pos.y - top) < 0.05, "leap: lands on the far terrace (%.2f m, y %.2f)" % [along(w), P.pos.y - top])
	h.ok(r.miny > top - 1.0, "leap: never falls into the gap (lowest %.2f below the top)" % (top - r.miny))
	h.eq(r.clip, 0, "leap: never inside geometry")
	# too wide (12 m): no leap, fall with a drop roll
	w = fresh()
	P = w.P
	top = terrace(w, -6.0, 8.0, 3.0, "a")
	P.pos.y = top
	step(w, 2)
	w.input.fw = 1.0
	w.input.run = true
	var rolled := false
	var dipped := false
	var hs_roll := 0.0
	var leapt := false
	for i in 150:
		step(w, 1)
		leapt = leapt or P.leap_t > 0
		if P.fr_roll > 0 and not rolled:
			rolled = true
			hs_roll = P.hs
		dipped = dipped or P.land_t > 0
	w.input.run = false
	w.input.fw = 0.0
	h.ok(not leapt, "no far side within reach: no leap")
	h.ok(rolled and not dipped, "sprinting off a 3 m drop: roll on landing, no dip")
	h.ok(hs_roll > 6.0, "drop roll keeps the momentum (%.1f m/s)" % hs_roll)
	h.eq(P.hp, 100.0, "drop roll: no damage")
	# walking off the same drop: the landing dip, no roll
	w = fresh()
	P = w.P
	top = terrace(w, -6.0, 8.0, 3.0, "a")
	P.pos.y = top
	step(w, 2)
	w.input.fw = 1.0
	var rolled2 := false
	var dipped2 := false
	for i in 220:
		step(w, 1)
		rolled2 = rolled2 or P.fr_roll > 0
		dipped2 = dipped2 or P.land_t > 0
	h.ok(dipped2 and not rolled2, "walking off a 3 m drop: landing dip, no roll")
	# a hand-set hard landing while sprinting
	w = fresh()
	P = w.P
	P.pos.y += 2.0
	P.on_ground = false
	P.vel = Vector3(sdir.x * 10, -9.0, sdir.y * 10)
	w.input.fw = 1.0
	w.input.run = true
	for i in 40:
		step(w, 1)
		if P.on_ground:
			break
	h.ok(P.fr_roll > 0 and P.land_t == 0.0, "hard landing while sprinting: drop roll")
	var st := HeroVisual.state_of(P)
	h.ok(st.has("roll"), "drop roll: roll pose key")
	# no i-frames from a drop roll (only the C dodge has them)
	var hp0: float = P.hp
	PlayerSim.damage_player(w, 10, 0, 0)
	h.ok(P.hp < hp0, "drop roll: no dodge i-frames")


# ---------------------------------------------------------------- mounted
func _mounted(h) -> void:
	for kind in ["lobo", "caballo", "jabali_acorazado"]:
		var M: Dictionary = Ref.mount(kind)
		if M.is_empty():
			h.ok(false, "MOUNT.%s exists" % kind)
			continue
		var w = fresh()
		var P = w.P
		P.mount = {"id": "m1", "kind": kind}
		Freerun.read_keys(w, true, false, false, false)
		w.input.fw = 1.0
		step(w, 75)
		h.near(P.hs, float(M.run), 0.05, "%s: Space held gallops (MOUNT.run %s)" % [kind, str(M.run)])
		h.ok(P.mantle == null and P.leap_t == 0.0, "%s: no free-run moves mounted" % kind)
		Freerun.read_keys(w, false, true, false, false)
		P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
		step(w, 75)
		h.near(P.hs, float(M.spd), 0.05, "%s: Shift does not gallop (MOUNT.spd %s)" % [kind, str(M.spd)])
		h.ok(not P.sneak, "%s: no crouch mounted" % kind)
		Freerun.read_keys(w, false, false, false, false)
		w.input.fw = 0.0
		step(w, 30)
		Freerun.space_press(w, 5000)
		Freerun.space_release(w, 5080)
		h.near(P.vel.y, float(M.jump), 1e-6, "%s: Space tap jumps (MOUNT.jump)" % kind)


# ---------------------------------------------------------------- fly / swim
func _fly_swim(h) -> void:
	var w = fresh()
	var P = w.P
	P.eq.botas = "botas_lev" # volar necesita las botas o el hechizo (flight.gd)
	PlayerSim.set_fly(w, true)
	h.ok(P.fly, "flying")
	h.eq(w.last_msg(), "¡Vuelas! Espacio sube (avanzando: turbo) · Mayús o Z baja", "flight tip names the new keys")
	Freerun.read_keys(w, true, false, false, false)
	step(w, 400)
	h.near(P.vel.y, 9.6, 1e-3, "flying, Space held (hovering): rise")
	h.ok(P.hs < 0.1, "hovering: no turbo drift")
	Freerun.read_keys(w, false, true, false, false)
	P.mp = 100.0
	step(w, 240)
	h.near(P.vel.y, -9.6, 2e-3, "flying, Shift: descend")
	h.ok(P.fly and not P.sneak, "Shift in flight: no crouch")
	Freerun.read_keys(w, true, false, false, false)
	w.input.fw = 1.0
	P.mp = 100.0
	P.pos.y += 60.0
	step(w, 400)
	h.near(P.hs, 22.0, 1e-2, "flying forward with Space: turbo 22")
	w.input.fw = 0.0
	Freerun.read_keys(w, false, false, false, false)
	# swimming: Space rises
	var wp := Vector2.INF
	for i in 4000:
		var a := i * 0.37
		var rr := 40.0 + i * 0.07
		var x := sin(a) * rr
		var z := cos(a) * rr
		var good := true
		for k in 25:
			if Terrain.ground(x + (k % 5 - 2) * 3.0, z + (k / 5 - 2) * 3.0) > -2.0:
				good = false
				break
		if good:
			wp = Vector2(x, z)
			break
	h.ok(wp != Vector2.INF, "found deep water")
	if wp == Vector2.INF:
		return
	w = fresh()
	P = w.P
	P.pos = Vector3(wp.x, -1.0, wp.y)
	P.on_ground = false
	step(w, 60)
	h.ok(P.swim, "swimming")
	Freerun.read_keys(w, true, false, false, false)
	step(w, 1)
	h.ok(P.vel.y > 0, "swimming, Space held: rise")
	w.input.fw = 1.0
	step(w, 60)
	h.near(P.hs, 3.4, 1e-2, "swimming with Space: swim speed, no sprint")
	h.ok(P.mantle == null and P.leap_t == 0.0, "no free-run in water")
	Freerun.space_press(w, 9000)
	Freerun.space_release(w, 9050)
	h.ok(P.swim, "Space tap in water: still swimming")
	Freerun.read_keys(w, false, true, false, false)
	step(w, 3)
	h.ok(not P.sneak, "Shift in water: no crouch")


# ---------------------------------------------------------------- sprint feel
func _sprint_feel(h) -> void:
	var w = fresh()
	var P = w.P
	w.input.fw = 1.0
	w.input.run = true
	var RUN: float = preload("res://scripts/sim/player_sim.gd").RUN_SPD
	step(w, 120)
	h.near(P.hs, RUN, 1e-3, "sprint: %.1f m/s at first (player_sim.gd RUN_SPD)" % RUN)
	step(w, 150)
	h.near(P.hs, RUN * (1.0 + Freerun.FR_BONUS), 0.02, "held sprint builds momentum: %.1f m/s" % (RUN * (1.0 + Freerun.FR_BONUS)))
	h.ok(Freerun.cam_kick(P) > 3.0, "sprint: camera FOV kick")
	var st0: float = P.st
	step(w, 30)
	h.ok(P.st < st0, "sprint still drains stamina")
	# responsive start: from standing to > 8 m/s in a quarter second
	w = fresh()
	P = w.P
	w.input.fw = 1.0
	w.input.run = true
	step(w, 15)
	h.ok(P.hs > 8.0, "sprint start: %.1f m/s after .25 s" % P.hs)
	# momentum into turns: free-running turns at SPRINT_TURN
	step(w, 60)
	var a0 := Vector2(P.vel.x, P.vel.z).angle()
	w.input.fw = 0.0
	w.input.st = 1.0
	step(w, 1)
	var a1 := Vector2(P.vel.x, P.vel.z).angle()
	h.ok(absf(wrapf(a1 - a0, -PI, PI)) <= Freerun.SPRINT_TURN * DT + 1e-3, "free-running: wider turn (<= %.0f rad/s)" % Freerun.SPRINT_TURN)
	# sprint lean pose
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.anim({"hs": 6.0, "ground": true, "v2": true, "stride": 1.0}, 2.0)
	var run_lean: float = hm.body.rotation.x
	hm.anim({"hs": 11.2, "ground": true, "v2": true, "stride": 1.0, "sprint": true}, 2.0)
	h.ok(hm.body.rotation.x > run_lean + 0.08 and hm.body.rotation.x > 0.3, "sprint lean (%.2f vs run %.2f)" % [hm.body.rotation.x, run_lean])
	g.free()


# ---------------------------------------------------------------- co-op + poses
func _net_poses(h) -> void:
	var w = fresh()
	var P = w.P
	wall_box(w, 6.0, 1.0, 0.3)
	w.input.fw = 1.0
	w.input.run = true
	var msg := {}
	for i in 100:
		step(w, 1)
		if P.mantle != null and float(P.mantle.t) > 0.1:
			msg = Protocol.st(P, "Ana", false)
			break
	h.eq(int(msg.get("fr", 0)), Freerun.CODES.vault, "st message carries the vault (fr)")
	h.ok(float(msg.get("fk", -1.0)) > 0.0 and float(msg.get("fk", 2.0)) < 1.0, "st message: vault progress (fk)")
	h.ok(Protocol.unpack(Protocol.pack(msg)) == msg, "st with fr round-trips")
	var idle := Protocol.st(fresh().P, "Ana", false)
	h.ok(not idle.has("fr") and not idle.has("fk"), "no move: st unchanged (no fr / fk keys)")
	# the remote proxy (main.gd _sync_remotes dictionary) shows the pose
	var proxy := {"dead": 0.0, "hs": 0.0, "on_ground": false, "swim": false, "fly": false, "climb": false, "cast_t": 0.0,
		"draw_t": 0.0, "atk": null, "sneak": false, "mount": null, "el": 0, "hand": "arma", "eq": {"arma": "katana", "baculo": "aprendiz"},
		"grd": false, "kick_t": 0.0, "stun": 0.0, "fr": Freerun.CODES.vault, "fk": 0.35}
	var src := FileAccess.get_file_as_string("res://scripts/game/main.gd")
	var i0 := src.find("var proxy := {")
	var body := src.substr(i0, src.find("v.position = r.pos", i0) - i0)
	for key in ["\"grd\"", "\"kick_t\"", "\"stun\"", "\"fr\"", "\"fk\"", "\"sneak\""]:
		h.ok(body.contains(key), "main.gd remote proxy has %s (state_of reads it)" % key)
	var st := HeroVisual.state_of(proxy)
	h.ok(st.get("fr", "") == "vault" and absf(float(st.get("mantle", 0)) - 0.35) < 1e-6, "remote proxy: vault pose keys")
	proxy.fr = Freerun.CODES.climb
	h.eq(String(HeroVisual.state_of(proxy).get("fr", "")), "climb", "remote proxy: climb pose keys")
	proxy.fr = Freerun.CODES.leap
	h.ok(HeroVisual.state_of(proxy).get("leap", false), "remote proxy: leap pose")
	proxy.fr = Freerun.CODES.roll
	h.ok(HeroVisual.state_of(proxy).has("roll"), "remote proxy: roll pose")
	h.near(Freerun.remote_k({"fr": 1, "fk": 0.2, "fk_at": Time.get_ticks_msec()}), 0.2, 0.05, "remote progress starts from the last message")
	# poses
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "mantle": 0.35, "fr": "vault"}, 2.0)
	h.ok(absf(hm.body.rotation.z) > 0.2 and hm.leg_l.rotation.x < -0.9, "vault pose: body tips sideways, legs tucked")
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "mantle": 0.4, "fr": "climb"}, 2.0)
	h.ok(hm.arm_l.rotation.x < -2.2 and hm.arm_r.rotation.x < -2.2, "climb pose: arms reaching up the wall")
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "mantle": 1.0, "fr": "climb"}, 2.0)
	h.ok(hm.arm_l.rotation.x > -1.0, "climb pose: ends standing")
	hm.anim({"hs": 10.0, "ground": false, "v2": true, "leap": true, "vy": 5.0}, 2.0)
	h.ok(hm.leg_l.rotation.x < -1.0 and hm.leg_r.rotation.x > 0.5, "leap pose: long split stride")
	hm.anim({"hs": 0.0, "ground": false, "v2": true, "vy": 5.0}, 2.0)
	h.ok(hm.leg_r.rotation.x < 0.5, "plain jump keeps the jump arc pose")
	g.free()
	# local hero: state_of carries the move
	w = fresh()
	P = w.P
	P.mantle = {"t": 0.1, "dur": 0.4, "a": P.pos, "b": P.pos, "k": "vault", "pts": [P.pos, P.pos], "ts": [0.0, 1.0], "v": Vector3.ZERO}
	st = HeroVisual.state_of(P)
	h.ok(st.get("fr", "") == "vault" and absf(float(st.mantle) - 0.25) < 1e-6, "state_of: vault + progress")
