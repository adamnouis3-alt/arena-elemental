## Vertical reach and sight against airborne targets (not in the reference; user report: "when I'm flying,
## enemies can hit me from the ground and can still see me"). Pure helpers, no state, no w.rnd draws; the
## host-side AIs call them (co-op stays host-authoritative: remote players are judged by their mirrored pos).
##  - vertical_ok(a, b): a melee blow / bite / grab from attacker a can land on target b (feet within the
##    attacker's vertical reach: UP m above its feet + its height over a man's, more for giants and flyers).
##  - aoe_ok(c, q): a ground slam / stomp / shock ring centred at c touches q (feet near c's height).
##  - airborne(w, q) / out_of_reach(a, q): q is in the air out of a's melee reach (tactics.gd hold, sieges).
##  - sight_dist(a, b): 3D distance with a "looking up" penalty (npc_ai.gd perception): a high, far flyer is
##    lost, one hovering close overhead is still seen (and shot by archers: ranged attacks are not gated).
## Dictionaries a / b / q are entities or targets with "pos" (Vector3, feet) and optionally "cy" (centre height),
## "kind" and "local" (the local player: w.P.fly).
extends RefCounted

const UP := 2.2 # reach above the attacker's feet for a man-sized body (cy <= .9)
const DOWN := 2.6 # reach below its feet (striking down off a ledge)
const GIANT_EXTRA := 1.5
const FLYER_EXTRA := 2.5
const DRAGON_EXTRA := 4.0
const GIANTS := ["alfa", "titan"] # and anything with cy >= 2
const FLYERS := ["wyvern"] # dragon_negro: DRAGON_EXTRA
const AOE_UP := 2.5 # a slam reaches this far above the ground it hits
const AOE_DOWN := 1.5
const AIR_H := 2.5 # feet this far above the ground under them: "in the air"
const LOOK_FREE := 0.3 # sin(elevation) before looking up costs (ground-level sight ranges stay exact)
const LOOK_UP := 1.6 # sight penalty: effective distance × (1 + LOOK_UP·sin(elevation)) for targets above


static func _pos(o) -> Vector3:
	if o is Vector3:
		return o
	return o.pos


## Reach above the attacker's feet: UP plus its height over a man's (2·cy - 1.8), more for giants and flyers.
static func up_reach(a) -> float:
	if a is Vector3:
		return UP
	var cy: float = float(a.get("cy", 0.9))
	var r := UP + maxf(0.0, cy * 2.0 - 1.8)
	var k := String(a.get("kind", ""))
	if k == "dragon_negro":
		r += DRAGON_EXTRA
	elif FLYERS.has(k):
		r += FLYER_EXTRA
	elif GIANTS.has(k) or cy >= 2.0:
		r += GIANT_EXTRA
	return r


## Target feet height minus attacker feet height.
static func dy(a, b) -> float:
	return _pos(b).y - _pos(a).y


## True when a melee blow / bite / grab of a can reach b vertically. `extra` widens the window (a leap).
static func vertical_ok(a, b, extra: float = 0.0) -> bool:
	var h := dy(a, b)
	return h <= up_reach(a) + extra and h >= -(DOWN + extra)


## True when a ground AoE (slam, stomp, shock ring) centred at c reaches q: its feet within AOE_DOWN below and
## AOE_UP above c.y (+ `up` for big slams).
static func aoe_ok(c: Vector3, q, up: float = 0.0) -> bool:
	var h: float = _pos(q).y - c.y
	return h <= AOE_UP + up and h >= -AOE_DOWN


## Height of q's feet above the ground / floor under it.
static func height_above(w, q) -> float:
	var p := _pos(q)
	return p.y - float(w.ground_at(p.x, p.z, p.y + 0.5))


## True when q is in the air: the local player flying (P.fly) or anything AIR_H m above the ground under it.
static func airborne(w, q) -> bool:
	if not (q is Vector3) and q.get("local", false) and w.P.fly:
		return true
	return height_above(w, q) > AIR_H


## True when q is airborne and out of a's melee reach (tactics.gd: hold / cover instead of chasing).
static func out_of_reach(w, a, q) -> bool:
	return airborne(w, q) and not vertical_ok(a, q)


## Perception distance from eye point a to target point b: the 3D distance, longer for a target above the
## eyes (craning to look up): × (1 + LOOK_UP · sin(elevation)).
static func sight_dist(a: Vector3, b: Vector3) -> float:
	var d := a.distance_to(b)
	if d < 0.01:
		return 0.0
	var up := maxf(0.0, (b.y - a.y) / d - LOOK_FREE) # up to ~17° above the eyes is level gaze (hillsides, a chest above a wolf's eyes)
	return d * (1.0 + LOOK_UP * up)
