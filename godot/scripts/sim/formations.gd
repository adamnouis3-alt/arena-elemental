## Battle formations for sieges (siege.gd; not in the reference; user request: "form ranks and formations with
## shields, spears, archers"). Pure data and maths: no nodes, no w.rnd, no world access, so tests can check
## slots, spacing and re-forming without a world.
##
## A formation F = {cx, cz (centre of the front rank), hd (facing, radians: forward = (sin hd, cos hd)),
## ranks: {role: [ids in slot order]}, n0 (men at the start), spd (current step, m/s)}.
## Rank layout (metres, in the formation frame: x right, y forward):
##   shd  shield wall, front rank (y 0), SPACING apart, centred
##   spr  spears, second rank (y −RANK), between and behind the shields: their reach goes over them
##   swd  swordsmen, third rank (y −2·RANK)
##   arc  archers, ARC_BACK behind the front, wider spacing (volleys over the ranks)
##   jav  skirmishers on the flanks: alternately left / right of the front rank, FLANK_GAP beyond its end
##   eng / mag / cap  engineers, battle mage, captain: behind the swordsmen
## Gaps close by themselves: slots are re-dealt from the living men in their old order every tick (a dead man's
## neighbours shift in), so a rank stays centred and evenly spaced. A column (march) is two abreast, COL_GAP
## between pairs, in rank order (shields first). rotate_towards() turns the facing at TURN rad/s; step() moves
## the centre towards a goal at the pace of the slowest man (nobody is left behind: "advance in step").
extends RefCounted

const SPACING := 1.5
const RANK := 1.5
const ARC_SPACING := 2.0
const ARC_BACK := 7.0
const FLANK_GAP := 3.0
const COL_GAP := 1.7
const COL_W := 1.4
const TURN := 0.9
const ORDER := ["shd", "spr", "swd", "cap", "eng", "mag", "arc", "jav"]
## rank depth (y, metres) of every role
const DEPTH := {"shd": 0.0, "spr": -RANK, "swd": -2.0 * RANK, "cap": -3.0 * RANK, "eng": -3.0 * RANK, "mag": -3.0 * RANK,
	"arc": -ARC_BACK, "jav": 0.0}


static func make(cx: float, cz: float, hd: float) -> Dictionary:
	return {"cx": cx, "cz": cz, "hd": hd, "ranks": {}, "n0": 0, "spd": 0.0}


## (right, forward) in the formation frame → world offset (x, z).
static func rot(rx: float, fw: float, hd: float) -> Vector2:
	return Vector2(sin(hd) * fw + cos(hd) * rx, cos(hd) * fw - sin(hd) * rx)


## Deals the men (Array of {id, r: role}) to the ranks; men already in a rank keep their relative order
## (old slot order first, then newcomers by id) so the line closes up instead of reshuffling.
static func deal(F: Dictionary, men: Array) -> void:
	var old: Dictionary = F.ranks
	var by := {}
	for m in men:
		var r := String(m.r)
		if not by.has(r):
			by[r] = []
		by[r].append(String(m.id))
	var ranks := {}
	for r in by:
		var prev: Array = old.get(r, [])
		var cur: Array = by[r]
		var out: Array = []
		for id in prev:
			if cur.has(id):
				out.append(id)
		var fresh: Array = []
		for id in cur:
			if not out.has(id):
				fresh.append(id)
		fresh.sort()
		out.append_array(fresh)
		ranks[r] = out
	F.ranks = ranks
	if int(F.n0) == 0:
		F.n0 = men.size()


static func count(F: Dictionary) -> int:
	var n := 0
	for r in F.ranks:
		n += (F.ranks[r] as Array).size()
	return n


## Local slot (right, forward) of the k-th man of a rank of n.
static func local_slot(role: String, k: int, n: int, front_n: int) -> Vector2:
	if role == "jav":
		var side := -1.0 if k % 2 == 0 else 1.0
		var half := float(maxi(front_n, 1) - 1) * SPACING * 0.5
		var j := k / 2
		return Vector2(side * (half + FLANK_GAP + float(j) * SPACING), -float(j) * RANK * 0.5)
	var sp := ARC_SPACING if role == "arc" else SPACING
	var x := (float(k) - float(n - 1) * 0.5) * sp
	return Vector2(x, float(DEPTH.get(role, -3.0 * RANK)))


## World slots of every man: {id: Vector2}.
static func slots(F: Dictionary) -> Dictionary:
	var out := {}
	var front_n: int = (F.ranks.get("shd", []) as Array).size()
	if front_n == 0:
		front_n = (F.ranks.get("spr", []) as Array).size()
	# captain, engineers and the mage share the fourth rank
	var back: Array = []
	for r in ["cap", "eng", "mag"]:
		back.append_array(F.ranks.get(r, []))
	for r in F.ranks:
		var ids: Array = F.ranks[r]
		if r == "cap" or r == "eng" or r == "mag":
			continue
		for k in ids.size():
			var l := local_slot(String(r), k, ids.size(), front_n)
			var o := rot(l.x, l.y, float(F.hd))
			out[ids[k]] = Vector2(float(F.cx) + o.x, float(F.cz) + o.y)
	for k in back.size():
		var l2 := local_slot("cap", k, back.size(), front_n)
		var o2 := rot(l2.x, l2.y, float(F.hd))
		out[back[k]] = Vector2(float(F.cx) + o2.x, float(F.cz) + o2.y)
	return out


## Column of march (two abreast) behind the head at (cx, cz) facing hd, in ORDER of roles.
static func column(F: Dictionary) -> Dictionary:
	var ids: Array = []
	for r in ORDER:
		ids.append_array(F.ranks.get(r, []))
	var out := {}
	for k in ids.size():
		var side := -0.5 if k % 2 == 0 else 0.5
		var o := rot(side * COL_W, -float(k / 2) * COL_GAP, float(F.hd))
		out[ids[k]] = Vector2(float(F.cx) + o.x, float(F.cz) + o.y)
	return out


## Turns the facing towards `want` at TURN rad/s (returns the remaining angle).
static func rotate_towards(F: Dictionary, want: float, dt: float) -> float:
	var d := wrapf(want - float(F.hd), -PI, PI)
	var st := clampf(d, -TURN * dt, TURN * dt)
	F.hd = float(F.hd) + st
	return absf(d - st)


## Moves the centre towards (gx, gz) at `spd` scaled by how far behind the worst man is (`lag`, metres from
## his slot): a man 3 m out of place halts the line. Returns the distance left.
static func step(F: Dictionary, gx: float, gz: float, spd: float, lag: float, dt: float) -> float:
	var v := Vector2(gx - float(F.cx), gz - float(F.cz))
	var d := v.length()
	var k := clampf(1.0 - (lag - 0.8) / 2.2, 0.0, 1.0)
	var s := minf(d, spd * k * dt)
	F.spd = s / dt if dt > 0 else 0.0
	if d > 1e-4:
		F.cx = float(F.cx) + v.x / d * s
		F.cz = float(F.cz) + v.y / d * s
	return d - s


## Front width (metres) of the shield rank.
static func width(F: Dictionary) -> float:
	var n: int = (F.ranks.get("shd", []) as Array).size()
	return float(maxi(n - 1, 0)) * SPACING


## Broken: few left of the start and outnumbered (or nearly wiped out).
static func broken(F: Dictionary, alive: int, enemies: int) -> bool:
	var n0 := maxi(int(F.n0), 1)
	if alive <= maxi(1, int(ceil(float(n0) * 0.2))):
		return true
	return alive <= int(ceil(float(n0) * 0.4)) and enemies > alive
