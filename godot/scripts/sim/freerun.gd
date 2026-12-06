## Free-running and the movement keys (not in the reference; user request: "Mayús agacharse, Espacio correr").
##
## Keys (main.gd feeds them through read_keys / space_press / space_release / crouch_press):
##   Espacio  tap (< TAP_MS) = jump (fired on release; in the air, flying or swimming it fires on press, so the
##            double jump, the third press that takes off and the flying double tap keep their timing) ·
##            held = sprint (w.input.run: on foot free-run, mounted gallop / war-boar charge, flying turbo while
##            moving) and rise (w.input.up: hovering in flight, swimming).
##   Mayús    crouch / sneak (P.sneak, npc_ai.gd perception; held, or a toggle in Opciones → Controles) and
##            descend in flight (w.input.down, like Z).
##   N        toggles the crouch too (alias).
## Free-run (Space held, running into something; no extra key):
##   vault   over low obstacles (rise <= VAULT_MAX, at most VAULT_DEPTH thick): built boxes, ruin blocks, rocks
##   mantle  onto ledges up to MANTLE_MAX (landmark terraces, raised built floors) without a jump
##   climb   short scramble up taller faces (<= CLIMB_MAX): landmark terraces, built walls (onto their top)
##   leap    a drop just ahead with ground at about the same height further on: a long jump across the gap
##   roll    landing hard (falling faster than ROLL_VY) while sprinting or moving fast: roll out of it and keep
##           running instead of the landing dip
## Vault / mantle / climb are kinematic paths stored in P.mantle {t, dur, a, b, k, pts, ts, v}: waypoints that
## stay clear of the geometry (over an obstacle the feet are above its top), checked against every circle,
## box and landmark ledge before the move starts (never into a wall, never ending inside one).
## Momentum: a sprint held for FR_T0 s builds up to FR_BONUS more speed; sprinting turns a little wider.
## Not saved: P.sneak_lock, fr_t, leap_t, fr_roll and the Space state are transient (save_game.gd is untouched).
## Co-op: each player runs their own movement (like the reference); the current move travels in the `st`
## message as fr (CODES) + fk (0..1 progress) so remote players see the vault / climb / leap / roll poses.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const TAP_MS := 220.0 # Space released before this: a jump; held longer: sprint only
const R := 0.38 # body radius (player_sim.gd push_out / push_boxes)
const BODY_H := 1.6 # body height checked along a move path (tucked)
const VAULT_MAX := 1.3
const VAULT_DEPTH := 2.6
const MANTLE_MAX := 1.6 # player_sim.gd MANTLE_MAX (the jump mantle)
const CLIMB_MAX := 3.6
const REACH0 := 0.45 # how far ahead (m, + REACH_K per m/s) a sprint reacts to an obstacle
const REACH_K := 0.09
const MIN_HS := 2.5
const VAULT_ST := 4.0
const RUN_MANTLE_ST := 6.0
const CLIMB_ST := 12.0
const LEAP_ST := 6.0
const LEAP_DROP := 1.2 # ground this much lower right ahead = an edge
const LEAP_D0 := 2.0 # landing searched this far ahead (m)
const LEAP_D1 := 7.5
const LEAP_SPD := 11.5
const LEAP_VY_MIN := 4.5
const LEAP_VY_MAX := 8.5
const LEAP_HS := 6.5
const ROLL_VY := 8.0 # landing faster than this (m/s down, a fall of ~1.5 m) while sprinting: roll
const ROLL_HS := 6.0
const ROLL_T := 0.5 # player_sim.gd ROLL_T (same pose)
const FR_T0 := 2.5
const FR_BONUS := 0.12
const FR_REST := 30.0 # stamina back to this before an exhausted sprint starts again
const SPRINT_TURN := 8.0 # rad/s while free-running (player_sim.gd TURN_RATE 11 otherwise)
const GRAV := 22.0
const CODES := {"vault": 1, "climb": 2, "mantle": 3, "leap": 4, "roll": 5}
const NAMES := ["", "vault", "climb", "mantle", "leap", "roll"]


# ---------------------------------------------------------------- keys
## Held keys → w.input (main.gd _read_keys every frame; tests call it directly).
static func read_keys(w, space: bool, shift: bool, z: bool, toggle: bool) -> void:
	w.input.run = space
	w.input.up = space
	w.input.down = z or shift
	w.input["crouch"] = shift and not toggle


## Space pressed. Moving on the ground the jump waits for the release (a tap, not a sprint); standing still,
## airborne, flying or swimming it jumps at once.
static func space_press(w, now_ms: float) -> void:
	var P = w.P
	P.sp_down = now_ms
	P.sp_used = false
	if not w.playing or P.dead > 0:
		return
	if P.mantle != null:
		P.sp_used = true
		return
	var still: bool = absf(float(w.input.fw)) < 0.1 and absf(float(w.input.st)) < 0.1
	if P.fly or P.swim or (P.mount == null and not P.on_ground and P.coyote <= 0) or still:
		P.sp_used = true # standing still nothing waits for a sprint: jump at once (no release lag)
		w.jump_press(now_ms)


## Space released: a tap (shorter than TAP_MS, no free-run move in between) jumps.
static func space_release(w, now_ms: float) -> void:
	var P = w.P
	if P.sp_down < 0:
		return
	var held: float = now_ms - P.sp_down
	P.sp_down = -1.0
	if P.sp_used or held >= TAP_MS or P.mantle != null:
		return
	w.jump_press(now_ms)


## Shift pressed: in toggle mode (Opciones) it flips the crouch; in hold mode crouch_tick follows the key.
static func crouch_press(w, toggle: bool) -> void:
	if toggle:
		toggle_crouch(w)


static func can_crouch(P) -> bool:
	return P.dead <= 0 and not P.fly and not P.swim and P.mount == null and P.mantle == null \
		and String(P.cap) != "ko" and String(P.cap) != "drag"


## N (and Shift in toggle mode): crouch on / off (npc_ai.gd: much harder to see and hear).
static func toggle_crouch(w) -> void:
	var P = w.P
	if not can_crouch(P):
		P.sneak = false
		P.sneak_lock = false
		return
	P.sneak_lock = not P.sneak
	P.sneak = P.sneak_lock
	w.msg("Te agachas: sigilo" if P.sneak else "Dejas de agacharte")


## Every tick (player_sim.gd): held Shift crouches, letting go stands up unless the crouch is toggled on.
static func crouch_tick(w, ctl: bool) -> void:
	var P = w.P
	var held: bool = ctl and bool(w.input.get("crouch", false))
	if not can_crouch(P):
		P.sneak = false
		P.sneak_lock = false
	elif held:
		P.sneak = true
	elif P.crouch_prev and not P.sneak_lock:
		P.sneak = false
	P.crouch_prev = held


## Ends the crouch (running, swimming, riding, a dodge or a free-run move).
static func stand(P) -> void:
	P.sneak = false
	P.sneak_lock = false


# ---------------------------------------------------------------- sprint feel
## Speed multiplier of a sustained sprint (momentum): 1 for the first FR_T0 s, then up to 1 + FR_BONUS.
static func sprint_mul(P, dt: float, sprinting: bool) -> float:
	if sprinting and P.on_ground and P.hs > 6.0:
		P.fr_t += dt
	elif not sprinting or P.hs < 4.0:
		P.fr_t = 0.0
	return 1.0 + FR_BONUS * JS.smooth(FR_T0, FR_T0 + 1.0, P.fr_t)


## Out of breath: a sprint that runs the stamina down to 2 stops until it is back to FR_REST. Without this the
## stamina hovers at 2 (regen lifts it over, the sprint drains it) and the speed flickers between walk and run
## every frame. Returns the sprint wish to use this tick.
static func winded(P, want_run: bool, asking: bool) -> bool:
	if P.fr_tired:
		if P.st >= FR_REST:
			P.fr_tired = false
		else:
			return false
	if asking and not want_run and P.st <= 2.0:
		P.fr_tired = true
	return want_run


## Heading turn rate: a little wider while free-running (momentum carried into the turn).
static func turn_rate(P, base: float) -> float:
	return minf(base, SPRINT_TURN) if P.fr_t > 0.4 and P.mount == null else base


## Camera FOV kick while sprinting on foot (main.gd).
static func cam_kick(P) -> float:
	if P.mount != null or P.fly or P.swim:
		return 0.0
	return clampf((float(P.hs) - 7.5) * 1.6, 0.0, 6.0)


static func timers(P, dt: float) -> void:
	P.fr_roll = maxf(0.0, P.fr_roll - dt)
	P.leap_t = maxf(0.0, P.leap_t - dt)


# ---------------------------------------------------------------- vault / mantle / climb
## Sprinting into an obstacle: plans and starts a vault, run-mantle or climb. True when one started.
static func try_move(w, dx: float, dz: float) -> bool:
	var P = w.P
	if P.fly or P.swim or P.mount != null or P.dead > 0 or P.mantle != null or P.dash_t > 0 or P.atk != null \
			or P.grd or P.stun > 0 or P.vel.y < -7.0:
		return false
	var l := JS.hypot(dx, dz)
	if l < 0.1 or P.hs < MIN_HS:
		return false
	var d := Vector2(dx / l, dz / l)
	var hv := Vector2(P.vel.x, P.vel.z)
	if hv.length() > 0.5 and hv.normalized().dot(d) < 0.5: # moving roughly toward it, not sliding past
		return false
	var plan := plan_move(w, P.pos, d, P.hs)
	if plan.is_empty() or P.st < float(plan.st):
		return false
	start(w, plan, d)
	return true


## What a sprint at `hs` from `pos` along unit `d` would do: {} (nothing / blocked) or
## {k, pts, ts, dur, v, st, top}.
static func plan_move(w, pos: Vector3, d: Vector2, hs: float) -> Dictionary:
	if not w.cols.caves.is_empty() and w.cols.cave_at(pos.x, pos.z, pos.y) != null:
		return {} # dungeons: their walls are not boxes or ledges
	var y := pos.y
	var base: float = w.ground_at(pos.x, pos.z, y)
	var reach := REACH0 + hs * REACH_K
	var hit := first_hit(w, pos, d, reach)
	if hit.is_empty():
		return {}
	var top: float = hit.top
	var rise := top - y
	if rise < 0.05 or rise > CLIMB_MAX + 0.04 or top - base > CLIMB_MAX + 0.04:
		return {}
	if hit.t != "ledge" and rise <= VAULT_MAX + 0.02 and float(hit.tf) - float(hit.tn) - 2.0 * R <= VAULT_DEPTH:
		return _plan_vault(w, pos, d, hs, hit)
	if hit.t == "col":
		return {} # a tall rock or post: nothing to stand on
	return _plan_up(w, pos, d, hs, hit, "mantle" if rise <= MANTLE_MAX + 0.04 else "climb")


## Nearest thing a body moving from `pos` along `d` runs into within `reach`:
## {t: "ledge" | "box" | "col", tn, tf (distances of the body centre at first / last contact), top, o}.
## A circle without a height (tree, wall, house) is a hit with top INF (nothing to get over).
static func first_hit(w, pos: Vector3, d: Vector2, reach: float) -> Dictionary:
	var y := pos.y
	var best := {}
	var bt := INF
	# landmark ledges (the body centre crosses the edge: Collision.ledge_blocked); only the landmark floors
	# whose bounds touch the probe are sampled (this runs every frame of a sprint)
	var ex := reach + R
	var lo := Vector2(minf(pos.x, pos.x + d.x * ex), minf(pos.z, pos.z + d.y * ex))
	var hi := Vector2(maxf(pos.x, pos.x + d.x * ex), maxf(pos.z, pos.z + d.y * ex))
	var lms: Array = []
	for sf in w.cols.surfs:
		if sf.has("lm") and float(sf.x1) >= lo.x and float(sf.x0) <= hi.x and float(sf.z1) >= lo.y and float(sf.z0) <= hi.y:
			lms.append(sf)
	if not lms.is_empty():
		var s := 0.05
		while s <= ex:
			var px := pos.x + d.x * s
			var pz := pos.z + d.y * s
			if w.cols.ledge_blocked(px, pz, y):
				if s - R < bt:
					bt = s - R
					best = {"t": "ledge", "tn": s, "tf": s, "top": float(w.cols.ledge_top(px, pz)), "o": null}
				break
			s += 0.05
	for b in w.cols.boxes:
		if y >= float(b.y1) - 0.05 or y + 1.8 <= float(b.y0):
			continue
		var iv := _ray_box(pos.x, pos.z, d, float(b.x0) - R, float(b.x1) + R, float(b.z0) - R, float(b.z1) + R)
		if iv.x > reach or iv.y < iv.x or iv.y < 0.0 or iv.x < -0.1:
			continue
		if iv.x < bt:
			bt = iv.x
			best = {"t": "box", "tn": iv.x, "tf": iv.y, "top": float(b.y1), "o": b}
	for o in w.cols.near_cols(pos.x, pos.z):
		if o.off or o.nb or not w.cols.spans(o, y, BODY_H): # above / below the body: no hit (collision.gd heights)
			continue
		var rr: float = float(o.r) + R
		var ox: float = float(o.x) - pos.x
		var oz: float = float(o.z) - pos.z
		var proj := ox * d.x + oz * d.y
		var perp2 := ox * ox + oz * oz - proj * proj
		if perp2 >= rr * rr - 1e-4:
			continue
		var half := sqrt(rr * rr - perp2)
		var tn := proj - half
		var tf := proj + half
		if tf < 0.0 or tn > reach:
			continue
		if tn < bt:
			bt = tn
			var tp := Terrain.ground(float(o.x), float(o.z)) + float(o.h) if o.has("h") else INF
			best = {"t": "col", "tn": tn, "tf": tf, "top": tp, "o": o}
	return best


## Slab test of the ray (px,pz)+t·d against an AABB: Vector2(t_near, t_far), or (INF, -INF) when it misses.
static func _ray_box(px: float, pz: float, d: Vector2, x0: float, x1: float, z0: float, z1: float) -> Vector2:
	var tn := -INF
	var tf := INF
	for ax in 2:
		var o := px if ax == 0 else pz
		var dd := d.x if ax == 0 else d.y
		var lo := x0 if ax == 0 else z0
		var hi := x1 if ax == 0 else z1
		if absf(dd) < 1e-6:
			if o < lo or o > hi:
				return Vector2(INF, -INF)
			continue
		var t1 := (lo - o) / dd
		var t2 := (hi - o) / dd
		tn = maxf(tn, minf(t1, t2))
		tf = minf(tf, maxf(t1, t2))
	if tn > tf:
		return Vector2(INF, -INF)
	return Vector2(tn, tf)


static func _at(pos: Vector3, d: Vector2, s: float, y: float) -> Vector3:
	return Vector3(pos.x + d.x * s, y, pos.z + d.y * s)


## Vault: up to just above the top before the near face, across, down past the far face.
static func _plan_vault(w, pos: Vector3, d: Vector2, hs: float, hit: Dictionary) -> Dictionary:
	var top: float = hit.top
	var ytop := top + 0.12
	var s1 := maxf(0.0, float(hit.tn) - 0.03)
	var s2 := float(hit.tf) + 0.03
	var s3 := s2 + 0.3 + minf(0.6, hs * 0.05)
	var b := _at(pos, d, s3, 0.0)
	b.y = w.ground_at(b.x, b.z, ytop)
	if b.y > ytop - 0.05 or b.y < pos.y - 1.6:
		return {}
	var pts := [pos, _at(pos, d, s1, ytop), _at(pos, d, s2, ytop), b]
	if not path_clear(w, pts) or not stand_clear(w, b):
		return {}
	var v := maxf(hs, 6.5) * 0.95
	var segs := [(pts[1] - pts[0]).length() + 0.6 * (ytop - pos.y), (pts[2] - pts[1]).length(), (pts[3] - pts[2]).length()]
	var dur := maxf(0.3, (segs[0] + segs[1] + segs[2]) / v)
	return {"k": "vault", "pts": pts, "ts": _fractions(segs), "dur": dur, "st": VAULT_ST, "top": top,
		"v": Vector3(d.x, 0, d.y) * maxf(hs * 0.95, 6.5)}


## Mantle / climb: run to the face, rise along it, pull over onto the top.
static func _plan_up(w, pos: Vector3, d: Vector2, hs: float, hit: Dictionary, k: String) -> Dictionary:
	var top: float = hit.top
	var rise := top - pos.y
	var s0: float
	var b := Vector3.INF
	if hit.t == "ledge":
		s0 = maxf(0.0, float(hit.tn) - 0.08)
		var s := float(hit.tn) + 0.3
		while s <= float(hit.tn) + 1.3:
			var q := _at(pos, d, s, 0.0)
			q.y = w.ground_at(q.x, q.z, top + 0.1)
			if absf(q.y - top) <= 0.35 and not w.cols.ledge_blocked(q.x, q.z, q.y) and stand_clear(w, q):
				b = q
				break
			s += 0.1
	else:
		s0 = maxf(0.0, float(hit.tn) - 0.03)
		var sb := minf((float(hit.tn) + float(hit.tf)) * 0.5, float(hit.tn) + R + 0.45)
		var q := _at(pos, d, sb, top)
		if absf(w.ground_at(q.x, q.z, top) - top) < 0.05 and stand_clear(w, q):
			b = q
	if b == Vector3.INF:
		return {}
	var c := _at(pos, d, s0, pos.y)
	var ct := _at(pos, d, s0, maxf(top, b.y) + 0.06)
	var pts := [pos, c, ct, b]
	if not path_clear(w, pts):
		return {}
	var t0 := (c - pos).length() / maxf(hs, 4.0)
	var t1 := 0.24 + 0.08 * maxf(0.0, rise - 1.0) if k == "mantle" else 0.26 + 0.1 * rise
	var t2 := 0.16 if k == "mantle" else 0.22
	var dur := t0 + t1 + t2
	return {"k": k, "pts": pts, "ts": [0.0, t0 / dur, (t0 + t1) / dur, 1.0], "dur": dur, "top": top,
		"st": RUN_MANTLE_ST if k == "mantle" else CLIMB_ST,
		"v": Vector3(d.x, 0, d.y) * (minf(hs * 0.6, 5.5) if k == "mantle" else 2.0)}


## Cumulative 0..1 times of path segments from their lengths.
static func _fractions(segs: Array) -> Array:
	var tot := 0.0
	for s in segs:
		tot += maxf(0.01, float(s))
	var out := [0.0]
	var acc := 0.0
	for s in segs:
		acc += maxf(0.01, float(s))
		out.append(acc / tot)
	out[-1] = 1.0
	return out


## True when a body (radius R, BODY_H tall, feet at p.y) at `p` overlaps no circle, box or ledge above its feet.
static func body_clear(w, p: Vector3, slack := 0.04) -> bool:
	if w.cols.ledge_blocked(p.x, p.z, p.y):
		return false
	for o in w.cols.near_cols(p.x, p.z):
		if o.off or o.nb:
			continue
		if JS.hypot(p.x - float(o.x), p.z - float(o.z)) < float(o.r) + R - slack:
			var tp := Terrain.ground(float(o.x), float(o.z)) + float(o.h) if o.has("h") else INF
			if p.y < tp - 0.02 and p.y + BODY_H > w.cols.col_base(o):
				return false
	for b in w.cols.boxes:
		if p.y >= float(b.y1) - 0.05 or p.y + BODY_H <= float(b.y0):
			continue
		var cx := clampf(p.x, float(b.x0), float(b.x1))
		var cz := clampf(p.z, float(b.z0), float(b.z1))
		if JS.hypot(p.x - cx, p.z - cz) < R - slack:
			return false
	return true


## A spot to end a move on: clear and standing on its floor.
static func stand_clear(w, p: Vector3) -> bool:
	return body_clear(w, p) and absf(w.ground_at(p.x, p.z, p.y) - p.y) < 0.3


## Every 0.2 m along the path's segments (after its start) the body is clear.
static func path_clear(w, pts: Array) -> bool:
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var n := maxi(1, ceili(a.distance_to(b) / 0.2))
		for j in range(1, n + 1):
			if not body_clear(w, a.lerp(b, float(j) / n)):
				return false
	return true


static func start(w, plan: Dictionary, d: Vector2) -> void:
	var P = w.P
	var pts: Array = plan.pts
	P.mantle = {"t": 0.0, "dur": float(plan.dur), "a": pts[0], "b": pts[-1], "k": String(plan.k), "pts": pts,
		"ts": plan.ts, "v": plan.v}
	P.vel = Vector3.ZERO
	P.st -= float(plan.st)
	P.face = atan2(d.x, d.y)
	P.roll_t = 0
	P.fr_roll = 0
	P.slide = false
	P.sp_used = true
	stand(P)
	w.fx({"k": String(plan.k), "p": pts[-1]})


## Position along a move's path at progress k (0..1).
static func path_at(M: Dictionary, k: float) -> Vector3:
	var pts: Array = M.pts
	var ts: Array = M.ts
	for i in range(1, pts.size()):
		if k <= float(ts[i]) or i == pts.size() - 1:
			var t0 := float(ts[i - 1])
			var u := clampf((k - t0) / maxf(1e-6, float(ts[i]) - t0), 0.0, 1.0)
			return (pts[i - 1] as Vector3).lerp(pts[i], u)
	return pts[-1]


## A free-run move in progress (player_sim.gd, instead of its jump mantle tick).
static func move_tick(w, dt: float) -> void:
	var P = w.P
	var M: Dictionary = P.mantle
	M.t = float(M.t) + dt
	var k := clampf(float(M.t) / float(M.dur), 0.0, 1.0)
	P.pos = path_at(M, k)
	P.vel = Vector3.ZERO
	P.hs = 0.0
	P.on_ground = false
	P.vis_rot += JS.wrap_a(P.face - P.vis_rot) * minf(1, dt * 14.0)
	if k >= 1.0:
		P.pos = M.b
		P.on_ground = true
		P.jumps = 0
		P.coyote = 0
		P.vel = M.v
		P.hs = JS.hypot(P.vel.x, P.vel.z)
		P.mantle = null


# ---------------------------------------------------------------- leap / drop roll
## Sprinting at an edge with ground at about the same height further on: a long leap that reaches it.
static func try_leap(w, dx: float, dz: float) -> bool:
	var P = w.P
	if not P.on_ground or P.fly or P.swim or P.mount != null or P.mantle != null or P.slide or P.dash_t > 0 \
			or P.hs < LEAP_HS or P.st < LEAP_ST:
		return false
	var l := JS.hypot(dx, dz)
	if l < 0.1:
		return false
	var d := Vector2(dx / l, dz / l)
	if not w.cols.caves.is_empty() and w.cols.cave_at(P.pos.x, P.pos.z, P.pos.y) != null:
		return false
	var y: float = P.pos.y
	var e := _at(P.pos, d, 0.45 + P.hs * 0.04, y)
	if w.ground_at(e.x, e.z, y + 0.3) > y - LEAP_DROP or w.cols.ledge_blocked(e.x, e.z, y):
		return false
	var land := -1.0
	var ly := 0.0
	var s := LEAP_D0
	while s <= LEAP_D1:
		var q := _at(P.pos, d, s, 0.0)
		q.y = w.ground_at(q.x, q.z, y + 0.8)
		if q.y >= y - 1.0 and q.y <= y + 0.8:
			if stand_clear(w, q):
				land = s
				ly = q.y
			break
		s += 0.25
	if land < 0.0:
		return false
	var vh := maxf(LEAP_SPD, P.hs)
	var tt := (land + 0.4) / ((vh + 10.0) * 0.5) # air control pulls back toward the run speed
	var vy := (ly + 0.15 - y + 0.5 * GRAV * tt * tt) / tt
	if vy > LEAP_VY_MAX:
		return false
	vy = maxf(vy, LEAP_VY_MIN)
	P.vel = Vector3(d.x * vh, vy, d.y * vh)
	P.on_ground = false
	P.coyote = 0
	P.jumps = 0
	P.leap_t = tt + 0.25
	P.st -= LEAP_ST
	P.sp_used = true
	P.face = atan2(d.x, d.y)
	stand(P)
	w.fx({"k": "leap", "p": P.pos})
	return true


## Landing at `vel` (player_sim.gd): a hard landing while sprinting or moving fast rolls instead of dipping.
static func drop_roll(w, vel: Vector3, sprint: bool) -> bool:
	var P = w.P
	P.leap_t = 0.0
	if P.mount != null or P.fly or P.swim or vel.y > -ROLL_VY:
		return false
	var hsp := JS.hypot(vel.x, vel.z)
	if hsp < 2.0 or not (sprint or hsp > ROLL_HS):
		return false
	P.fr_roll = ROLL_T
	P.land_t = 0.0
	w.fx({"k": "droll", "p": P.pos})
	return true


# ---------------------------------------------------------------- co-op / poses
## [code, progress 0..1] of the move in progress (CODES; 0 = none), for the st message.
static func net_state(P) -> Array:
	if P.mantle != null:
		var k := clampf(float(P.mantle.t) / float(P.mantle.dur), 0.0, 1.0)
		return [int(CODES.get(String(P.mantle.get("k", "mantle")), 3)), k]
	if float(P.fr_roll) > 0.0 or float(P.roll_t) > 0.0:
		return [CODES.roll, 1.0 - maxf(float(P.fr_roll), float(P.roll_t)) / ROLL_T]
	if float(P.leap_t) > 0.0 and not P.on_ground:
		return [CODES.leap, 0.0]
	return [0, 0.0]


## Pose keys for HeroModel from a move code + progress (remote players' proxies, hero_visual.gd).
static func pose_keys(code: int, k: float, st: Dictionary) -> void:
	if code <= 0 or code >= NAMES.size():
		return
	var n: String = NAMES[code]
	if n == "roll":
		st.roll = clampf(k, 0.0, 1.0)
	elif n == "leap":
		st.leap = true
	else:
		st.mantle = clampf(k, 0.0, 1.0)
		st.fr = n


## A remote player's move progress now (coop.gd stores fr / fk / fk_at from each st): advanced from the last
## message at the move's typical pace, so the pose plays smoothly between the 12 Hz updates.
static func remote_k(r: Dictionary) -> float:
	var code := int(r.get("fr", 0))
	if code <= 0:
		return 0.0
	var dur := 0.5 if code == CODES.roll else (0.8 if code == CODES.climb else 0.4)
	var el := (Time.get_ticks_msec() - float(r.get("fk_at", 0.0))) / 1000.0
	return clampf(float(r.get("fk", 0.0)) + el / dur, 0.0, 1.0)
