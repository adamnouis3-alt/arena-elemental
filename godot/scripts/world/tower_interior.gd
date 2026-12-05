## Interior of the keep of the Torre Oscura (landmarks.gd), pure data: collision surfaces, circles and boxes
## (collision.gd) for a hall on the plinth, a spiral ramp along the walls up to two upper floors and the top
## floor (the "mirador", with the tower's chest), pillars and a throne. landmark_visual.gd draws the same
## geometry from these constants (tower_interior_visual in landmark_visual.gd).
##
## Local frame: origin at the keep's centre on the hall floor, metres, +z = the keep's front (its door, the
## courtyard stair), x to the right when looking out of the door; local angle a = atan2(x, z) (0 = door).
## The keep's outer walls are the glTF shell (landmarks.gd wall circles from the bake; the door is the deep
## recess of the front face, cut out of the model and of the bake). Inside:
##  * hall floor = the plinth (baked surface); floors LV[1], LV[2] = discs r < R_RAIL + .4; top LV[3] =
##    whole floor except the ramp's last quarter turn (its stairwell);
##  * ramp: band R_RAIL..R_OUT, three turns starting at the back (a = A0) at the hall, TURN m per turn;
##    each turn is its own surface (collision.gd keeps the highest surface under the feet + .6);
##  * rail: circles on r = R_RAIL with a landing gap at the back (every level) and a gap at the door
##    (hall level; boxes close it on floors 1 and 2); a low box keeps hall walkers from under the ramp's
##    first metres; a box closes the door column above DOOR_H (ramp turns pass over the door).
## The keep's front faces one of the four axes (landmarks.gd snaps the rotation), so boxes are axis-aligned.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const TURN := 8.7
const LV := [0.0, 8.7, 17.4, 26.1]
const A0 := PI # ramp start (back)
const R_RAIL := 8.2
const R_OUT := 12.4
const R_WALL := 11.7 # apothem of the drawn inner walls (octagon); the glTF shell is ~12.5 m out
const RAIL_R := 0.35
const GAP_BACK := 0.21 # half angle of the landing gap (rad)
const GAP_FRONT := 0.24
const DOOR_HALF := 3.8 # half width of the door column (the glTF recess, cut)
const DOOR_H := 4.6 # head of the door; the column is closed above it
const TOP_H := 34.0 # ceiling of the drawn interior
const STAIRWELL := 0.72 # fraction of the last turn left open in the top floor
const PILLARS := [Vector2(3.6, 3.6), Vector2(-3.6, 3.6), Vector2(3.6, -3.6), Vector2(-3.6, -3.6)]
const PILLAR_R := 0.6
const THRONE := Vector2(0.0, -5.4)
const CHEST := Vector2(0.0, 3.0) # on the top floor
const CHEST_I := 9001 # P.chest key of the tower's chest (worldgen chests are 0..n)
const INSIDE_R := 12.9 # octagon apothem used by inside()


## Builds the interior of tower record L (needs L.x/z/y/s/rot); returns the record kept in L.interior.
static func add(w, L: Dictionary) -> Dictionary:
	var Lm = load("res://scripts/world/landmarks.gd")
	var kc: Vector2 = Lm.to_world(L, Lm.KEEP_C.x, Lm.KEEP_C.y)
	var I := {"x": kc.x, "z": kc.y, "y0": Lm.world_y(L, Lm.KEEP_FLOOR), "rot": float(L.rot), "cols": [], "boxes": [], "surfs": []}
	var y0: float = I.y0
	var bb := Rect2(kc.x - R_OUT - 1, kc.y - R_OUT - 1, (R_OUT + 1) * 2, (R_OUT + 1) * 2)
	var surf := func(f: Callable) -> void:
		var s := {"x0": bb.position.x, "x1": bb.end.x, "z0": bb.position.y, "z1": bb.end.y, "h": f, "lm": "keep"}
		w.cols.surfs.append(s)
		I.surfs.append(s)
	for k in 3:
		surf.call(func(x: float, z: float) -> float: return ramp_h(I, k, x, z))
	for k in [1, 2, 3]:
		surf.call(func(x: float, z: float) -> float: return floor_h(I, k, x, z))
	# rail
	var n := int(ceil(TAU * R_RAIL / 0.6))
	for i in n:
		var a := i * TAU / n
		if absf(wrapf(a - A0, -PI, PI)) < GAP_BACK or absf(wrapf(a, -PI, PI)) < GAP_FRONT:
			continue
		var p := to_world(I, sin(a) * R_RAIL, cos(a) * R_RAIL)
		I.cols.append(w.cols.add_col(p.x, p.y, RAIL_R, null, -1, false))
	for q in PILLARS:
		var p := to_world(I, q.x, q.y)
		I.cols.append(w.cols.add_col(p.x, p.y, PILLAR_R, null, -1, false))
	var tp := to_world(I, THRONE.x, THRONE.y)
	I.cols.append(w.cols.add_col(tp.x, tp.y, 1.0, null, -1, false))
	# boxes: door column above the door, rail gap at the door on floors 1-2, low barrier under the ramp
	_box(w, I, Rect2(-DOOR_HALF, R_OUT - 2.0, DOOR_HALF * 2, 3.2), y0 + DOOR_H, y0 + TOP_H - 4.0)
	for k in [1, 2]:
		_box(w, I, Rect2(-1.9, R_RAIL - 0.5, 3.8, 1.0), y0 + float(LV[k]) - 0.3, y0 + float(LV[k]) + 1.1)
	_box(w, I, Rect2(-R_OUT, -2.8, R_OUT - R_RAIL + 0.3, 1.5), y0 - 0.5, y0 + 1.55)
	# the chest on the top floor (interact.gd chests: i, x, z, y, rot)
	var cp := to_world(I, CHEST.x, CHEST.y)
	var ch := {"i": CHEST_I, "x": cp.x, "z": cp.y, "y": y0 + float(LV[3]), "rot": float(L.rot) + PI, "tower": true}
	w.chests.append(ch)
	I.chest = ch
	return I


## Axis-aligned box from a local rect (rotations are quarter turns).
static func _box(w, I: Dictionary, r: Rect2, ylo: float, yhi: float) -> void:
	var a := to_world(I, r.position.x, r.position.y)
	var b := to_world(I, r.end.x, r.end.y)
	var bx := {"x0": minf(a.x, b.x), "x1": maxf(a.x, b.x), "z0": minf(a.y, b.y), "z1": maxf(a.y, b.y), "y0": ylo, "y1": yhi, "lm": "keep"}
	w.cols.boxes.append(bx)
	I.boxes.append(bx)


static func to_world(I: Dictionary, lx: float, lz: float) -> Vector2:
	var c := cos(float(I.rot))
	var s := sin(float(I.rot))
	return Vector2(float(I.x) + lx * c + lz * s, float(I.z) - lx * s + lz * c)


static func to_local(I: Dictionary, x: float, z: float) -> Vector2:
	var c := cos(float(I.rot))
	var s := sin(float(I.rot))
	var dx := x - float(I.x)
	var dz := z - float(I.z)
	return Vector2(dx * c - dz * s, dx * s + dz * c)


## Fraction (0..1) of a ramp turn at local angle a.
static func turn_t(a: float) -> float:
	return fposmod(a - A0, TAU) / TAU


## World y of ramp turn k at x,z, or -1e9 off the band.
static func ramp_h(I: Dictionary, k: int, x: float, z: float) -> float:
	var l := to_local(I, x, z)
	var r := l.length()
	if r < R_RAIL - 0.3 or r > R_OUT:
		return -1e9
	return float(I.y0) + (k + turn_t(atan2(l.x, l.y))) * TURN


## World y of floor k (1, 2: discs; 3: top floor without its stairwell), or -1e9.
static func floor_h(I: Dictionary, k: int, x: float, z: float) -> float:
	var l := to_local(I, x, z)
	var r := l.length()
	if k < 3:
		return float(I.y0) + float(LV[k]) if r < R_RAIL + 0.4 else -1e9
	if r > R_OUT:
		return -1e9
	if r > R_RAIL + 0.4 and turn_t(atan2(l.x, l.y)) > STAIRWELL:
		return -1e9
	return float(I.y0) + float(LV[3])


## True when a world position is inside the keep (between the hall floor and the ceiling).
static func inside(I: Dictionary, p: Vector3) -> bool:
	if I.is_empty():
		return false
	var l := to_local(I, p.x, p.z)
	var ax := absf(l.x)
	var az := absf(l.y)
	if maxf(maxf(ax, az), (ax + az) * 0.70710678) > INSIDE_R:
		return false
	return p.y > float(I.y0) - 1.5 and p.y < float(I.y0) + TOP_H
