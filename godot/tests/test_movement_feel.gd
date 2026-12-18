## Movement feel (user report: "speed so slow … character blocks or stops and doesn't respond").
## A 200 m walk and a 200 m sprint over the generated world with its props (rocks, ruins, trees, settlements,
## landmarks), driven through world.sim(dt) at 60 Hz like the keyboard does (w.input). Asserts:
##  - no stall longer than 0.2 s while the stick is held and nothing real is ahead (a collider at body height,
##    a landmark ledge, a cliff steeper than the climb rule, deep water); a blocked player steers away, as a
##    player would;
##  - on clear, gentle ground the measured speed (displacement, not P.hs) stays in the walk / sprint band;
##  - running out of sprint stamina walks you until Freerun.FR_REST (no sprint on/off flicker at 2 stamina);
##  - walking across a slide patch does not shoot you sideways (the slide's stick input used to accumulate);
##  - an exhausted climber rests instead of stuttering between 0 and the climb speed;
##  - sliding into something downhill rests you on it with normal control (it used to pin you at SLIDE_MAX);
##  - an angled run into a pillar flows along it (a graze used to crawl) and a head-on press does not leave
##    you sprinting in place, so a 90° turn answers; a 180° stick change keeps the sprint instead of skidding to 0.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Freerun := preload("res://scripts/sim/freerun.gd")

const DT := 1.0 / 60.0
const LEG := 25.0 # metres per leg, 8 legs per gait
const WALK := preload("res://scripts/sim/player_sim.gd").WALK_SPD
const SPRINT := preload("res://scripts/sim/player_sim.gd").RUN_SPD


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	w.day_t = 0.3
	w.P.adm.god = true
	var legs := _legs(w)
	h.ok(legs.size() >= 8, "found %d legs through rocks / ruins / trees" % legs.size())
	_route(h, w, legs, false)
	_route(h, w, legs, true)
	_winded(h)
	_slide_across(h)
	_climb_rest(h)
	_wall_flow(h)
	_reverse(h)
	h.finished = true


## Leg starts: 12 m before a prop (rock, ruin pillar / block, tree), aimed 0.45 m off its centre so the body
## grazes it (dead centre into a round obstacle is a real block), on dry land away from the settlements.
func _legs(w) -> Array:
	var out: Array = []
	var props: Array = []
	for q in w.rocks:
		if q.col != null:
			props.append(q.col)
	for t in w.trees:
		if t.get("col") != null:
			props.append(t.col)
	for o in w.cols.near_cols(-126.0, 8.0): # a ruin field (worldgen.gd pillars / fallen blocks)
		props.append(o)
	var k := 0
	for o in props:
		k += 1
		if k % 7 != 0 and out.size() < 16:
			continue
		var c := Vector2(float(o.x), float(o.z))
		if c.length() < 50.0 or c.length() > 260.0:
			continue
		var near_camp := false
		for cp in w.camps:
			if Vector2(float(cp.x) - c.x, float(cp.z) - c.y).length() < 60.0:
				near_camp = true
		if near_camp:
			continue
		var a := float(k) * 2.39996
		var d := Vector2(sin(a), cos(a))
		var s: Vector2 = c - d * 12.0 + Vector2(d.y, -d.x) * (float(o.r) * 0.3 + 0.45)
		var dry := true
		for j in 9:
			var p: Vector2 = s + d * (j * LEG / 8.0)
			var gp := Terrain.ground(p.x, p.y)
			if gp < 0.0 or Terrain.slope_at(p.x, p.y) > 0.9 or w.cols.ledge_blocked(p.x, p.y, gp): # not under a landmark floor
				dry = false
		if not dry or w.cols.blocked(s.x, s.y, 0.5, Terrain.ground(s.x, s.y)):
			continue
		out.append([s, d])
		if out.size() >= 8:
			break
	return out


## Something real right ahead along d: a collider at body height, a ledge, a cliff, deep water.
func _blocked_ahead(w, p: Vector3, d: Vector2) -> bool:
	for j in [0.45, 0.8]:
		var q: Vector2 = Vector2(p.x, p.z) + d * j
		if w.cols.blocked(q.x, q.y, 0.38, p.y + 0.05) or w.cols.ledge_blocked(q.x, q.y, p.y):
			return true
		var gq := Terrain.ground(q.x, q.y)
		if Terrain.slope_at(q.x, q.y) > 1.15 and gq > p.y - 0.1:
			return true
		if gq < -0.9:
			return true
	return false


func _route(h, w, legs: Array, sprint: bool) -> void:
	var P = w.P
	var name := "sprint" if sprint else "walk"
	var lo := (SPRINT * 0.88) if sprint else (WALK * 0.92)
	var hi := (SPRINT * (1.0 + Freerun.FR_BONUS) * 1.08) if sprint else (WALK * 1.08)
	var total := 0.0
	var worst_stall := 0
	var stall_at := Vector3.ZERO
	var band := 0
	var clear := 0
	var steers := 0
	var low_at := Vector3.ZERO
	for L in legs:
		var s: Vector2 = L[0]
		var d: Vector2 = L[1]
		P.pos = Vector3(s.x, w.ground_at(s.x, s.y, Terrain.ground(s.x, s.y) + 1.0), s.y)
		P.vel = Vector3.ZERO
		P.on_ground = true
		P.mantle = null
		P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		w.input.run = sprint
		w.input.up = sprint
		var walked := 0.0
		var stall := 0
		var blocked_t := 0
		var since := 0 # frames since the leg start / last steer (acceleration)
		var prev: Vector3 = P.pos
		for f in (600 if sprint else 1800): # walking (1,15 m/s) takes ~22 s per 25 m leg
			if sprint:
				P.st = P.mst() # the stamina budget is _winded's business
			w.sim(DT)
			since += 1
			var mv: Vector3 = P.pos - prev
			prev = P.pos
			var hd := Vector2(mv.x, mv.z).length()
			walked += hd
			var dir := Vector2(sin(P.yaw), cos(P.yaw))
			var busy: bool = P.mantle != null or not P.on_ground or P.slide or P.climb or P.leap_t > 0 or P.fr_roll > 0
			var blk := _blocked_ahead(w, P.pos, dir)
			blocked_t = blocked_t + 1 if blk else 0
			if blocked_t > 30: # a player would steer round it
				P.yaw += 1.1
				blocked_t = 0
				since = 0
				steers += 1
			if not blk and not busy and since > 12 and mv.length() / DT < 1.0:
				stall += 1
				if stall > worst_stall:
					worst_stall = stall
					stall_at = P.pos
			else:
				stall = 0
			if not blk and not busy and since > 30 and Terrain.slope_at(P.pos.x, P.pos.z) < 0.5:
				var v := hd / DT
				clear += 1
				if v >= lo and v <= hi:
					band += 1
				else:
					low_at = Vector3(v, P.pos.x, P.pos.z)
			if walked >= LEG:
				break
		total += walked
	w.input.fw = 0.0
	w.input.run = false
	w.input.up = false
	h.ok(total >= 195.0, "%s: covered %.0f m over the route (8 legs x %.0f m)" % [name, total, LEG])
	h.ok(worst_stall <= 12, "%s: no stall over 0.2 s with a clear path (worst %d frames at %s)" % [name, worst_stall, stall_at])
	var frac := float(band) / maxf(1.0, float(clear))
	h.ok(clear > (300 if sprint else 600) and frac >= 0.9, "%s: speed in %.1f..%.1f m/s on %.0f%% of %d clear frames (last off-band %s)" % [name, lo, hi, frac * 100.0, clear, low_at])
	h.ok(steers <= 16, "%s: %d steers round real obstacles" % [name, steers])


func _flat() -> Array:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 40:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0:
				good = false
		if good:
			return [Vector2(x, z), Vector2(sin(a), cos(a))]
	return []


func _fresh(p: Vector2, d: Vector2) -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	PlayerSim._last_space = -1e9
	w.P.pos = Vector3(p.x, Terrain.ground(p.x, p.y), p.y)
	w.P.yaw = atan2(d.x, d.y)
	return w


func _winded(h) -> void:
	var f := _flat()
	h.ok(not f.is_empty(), "found a 100 m flat run")
	if f.is_empty():
		return
	var w = _fresh(f[0], f[1])
	var P = w.P
	w.input.fw = 1.0
	w.input.run = true
	w.input.up = true
	var flips := 0
	var fast := false
	var first_out := -1
	var back := -1
	for i in 900: # 15 s held
		w.sim(DT)
		var now: bool = P.hs > 7.5
		if now != fast and i > 30:
			flips += 1
			if not now and first_out < 0:
				first_out = i
			elif now and first_out >= 0 and back < 0:
				back = i
		fast = now
	h.ok(first_out > 0, "sprint runs out of stamina (frame %d)" % first_out)
	h.ok(back < 0 or back - first_out >= 50, "out of breath: walks %.2f s before sprinting again" % [(back - first_out) / 60.0])
	h.ok(flips <= 6, "no sprint on/off flicker: %d changes in 15 s" % flips)


func _slide_across(h) -> void:
	var sp := Vector2.ZERO
	var found := false
	for i in 20000:
		var a := i * 0.61
		var r := 60.0 + i * 0.012
		var x := sin(a) * r
		var z := cos(a) * r
		if Terrain.ground(x, z) < 3.0:
			continue
		var ok := Terrain.slope_at(x, z) > PlayerSim.SLIDE_SLOPE + 0.2
		for k in 8:
			var b := k * TAU / 8.0
			ok = ok and Terrain.slope_at(x + sin(b) * 1.5, z + cos(b) * 1.5) > PlayerSim.SLIDE_SLOPE + 0.05
		if ok:
			found = true
			sp = Vector2(x, z)
			break
	h.ok(found, "found a slide patch")
	if not found:
		return
	var e := 0.5
	var down := -Vector2(Terrain.ground(sp.x + e, sp.y) - Terrain.ground(sp.x - e, sp.y), Terrain.ground(sp.x, sp.y + e) - Terrain.ground(sp.x, sp.y - e)).normalized()
	var across := Vector2(down.y, -down.x)
	var w = _fresh(sp, across)
	var P = w.P
	w.input.fw = 1.0
	var y0: float = P.pos.y
	var worst := 0.0
	var slid := false
	for i in 45:
		w.sim(DT)
		slid = slid or P.slide
		var hv := Vector2(P.vel.x, P.vel.z)
		worst = maxf(worst, absf(hv.dot(across)))
	h.ok(slid, "walking across a slope > %.1f: sliding" % PlayerSim.SLIDE_SLOPE)
	h.ok(worst <= WALK * 0.6 + 0.3, "sliding: the stick steers across at most %.1f m/s (was up to %.0f): %.2f" % [WALK * 0.6, PlayerSim.SLIDE_MAX, worst])
	h.ok(P.pos.y < y0 - 0.3, "and gravity still takes you down (%.2f m)" % (y0 - P.pos.y))
	# a post just downhill: slide onto it, then walk off along the slope
	w = _fresh(sp, down)
	P = w.P
	var post: Vector2 = sp + down * 1.6
	w.cols.add_col_h(post.x, post.y, 0.5, 3.0)
	w.input.fw = 1.0
	for i in 60:
		w.sim(DT)
	var against: bool = Vector2(P.pos.x - post.x, P.pos.z - post.y).length() < 0.5 + 0.38 + 0.1
	h.ok(against, "slid onto the post below")
	h.ok(not P.slide, "braced on it: not sliding (normal control)")
	P.yaw = atan2(across.x, across.y)
	var p0: Vector3 = P.pos
	for i in 60:
		w.sim(DT)
	var moved := Vector2(P.pos.x - p0.x, P.pos.z - p0.z).dot(across)
	h.ok(moved > WALK * 0.6, "walks off along the slope: %.2f m in 1 s" % moved)


func _climb_rest(h) -> void:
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
			if Terrain.slope_at(nx, nz) > 1.3 and Terrain.ground(nx, nz) > g0 + 0.3:
				found = true
				cp = Vector2(x, z)
				cd = Vector2(sin(b), cos(b))
				break
		if found:
			break
	h.ok(found, "found a climbable slope")
	if not found:
		return
	var w = _fresh(cp, cd)
	var P = w.P
	P.st = 0.5
	w.input.fw = 1.0
	var flips := 0
	for i in 70:
		w.sim(DT)
		if P.climb:
			flips += 1
	h.ok(flips == 0, "exhausted climber rests (no climb / stop stutter): %d climbing frames in 1.2 s" % flips)
	h.ok(P.st >= 20.0, "resting at the foot of the climb regains stamina (%.0f)" % P.st)
	for i in 30:
		w.sim(DT)
	h.ok(P.climb, "rested to %.0f: climbing again" % Freerun.FR_REST)


## An angled run into a pillar used to crawl along it (the into-wall velocity was kept and the step was
## shaved). Head-on, that same velocity left you sprinting in place, so a 90° turn had to drag it around.
func _wall_flow(h) -> void:
	var f := _flat()
	h.ok(not f.is_empty(), "wall flow: flat ground")
	if f.is_empty():
		return
	var d: Vector2 = f[1]
	var n := d.normalized()
	var side := Vector2(-n.y, n.x)
	var w = _fresh(f[0], f[1])
	var P = w.P
	var pillar: Vector2 = f[0] + n * 3.2 + side * 0.55
	w.cols.add_col_h(pillar.x, pillar.y, 0.8, 3.0)
	w.input.fw = 1.0
	w.input.run = true
	var travelled := 0.0
	var slow := 0
	var prev: Vector3 = P.pos
	for i in 90:
		P.st = P.mst()
		w.sim(DT)
		var step := Vector2(P.pos.x - prev.x, P.pos.z - prev.z)
		prev = P.pos
		travelled += step.length()
		# the along-wall part of the stick, not a full sprint: a crawl is under 2 m/s
		if i > 25 and step.length() / DT < 2.0:
			slow += 1
	h.ok(travelled > 6.0, "angled pillar: flowed %.1f m in 1.5 s (not stuck)" % travelled)
	h.ok(slow <= 8, "angled pillar: no crawl (%d frames under 2 m/s)" % slow)
	w = _fresh(f[0], f[1])
	P = w.P
	pillar = f[0] + n * 2.2
	w.cols.add_col_h(pillar.x, pillar.y, 0.8, 3.0)
	w.input.fw = 1.0
	w.input.run = true
	for i in 50:
		P.st = P.mst()
		w.sim(DT)
	h.ok(P.hs < 2.5, "head-on pillar: not running in place (hs %.1f)" % P.hs)
	P.yaw += PI * 0.5
	var p0: Vector3 = P.pos
	for i in 30:
		P.st = P.mst()
		w.sim(DT)
	var moved := Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	h.ok(moved > 2.0, "head-on pillar: turning 90° moves you (%.2f m in 0.5 s)" % moved)


## A 180° stick change while sprinting used to lerp the velocity through 0 (a stall, then a restart).
func _reverse(h) -> void:
	var f := _flat()
	h.ok(not f.is_empty(), "reverse: flat ground")
	if f.is_empty():
		return
	var w = _fresh(f[0], f[1])
	var P = w.P
	w.input.fw = 1.0
	w.input.run = true
	for i in 40:
		P.st = P.mst()
		w.sim(DT)
	h.ok(P.hs > PlayerSim.RUN_SPD * 0.9, "reverse: up to speed first (%.1f)" % P.hs)
	w.input.fw = -1.0
	var low: float = P.hs
	for i in 36:
		P.st = P.mst()
		w.sim(DT)
		low = minf(low, P.hs)
	h.ok(low > PlayerSim.RUN_SPD * 0.4, "180° turn slows into the turn but keeps going (lowest %.1f)" % low)

