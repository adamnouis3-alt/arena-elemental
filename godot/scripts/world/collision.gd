## Port of "colisiones: círculos (rejilla), cajas y superficies construidas" (mundo.html ~454-466).
## Circles live in an 8 m grid; boxes and surfaces come from player buildings.
## Pure data, no nodes: headless-testable.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const GRID := 8.0

var grid: Dictionary = {} # "gx,gz" -> Array[Dictionary{x,z,r,t,i,nb,off}]
var boxes: Array = [] # {x0,x1,z0,z1,y0,y1}
var surfs: Array = [] # {x0,x1,z0,z1,h: Callable(x,z)->float}
## Underground regions (dungeons.gd, not in the reference): inside the box and between y0..y1 the terrain and the
## surface circles do not count; floor / push / blocked come from the region's callables.
var caves: Array = [] # {x0,x1,z0,z1,y0,y1,floor: Callable(x,z),push: Callable(x,z,r),blocked: Callable(x,z,r)}


func cave_at(x: float, z: float, y: float):
	for c in caves:
		if x >= c.x0 and x <= c.x1 and z >= c.z0 and z <= c.z1 and y < c.y1 and y > c.y0:
			return c
	return null


static func _key(gx: int, gz: int) -> String:
	return str(gx) + "," + str(gz)


func add_col(x: float, z: float, r: float, t = null, i: int = -1, nb: bool = false) -> Dictionary:
	var o := {"x": x, "z": z, "r": r, "t": t, "i": i, "nb": nb, "off": false}
	var k := _key(int(floorf(x / GRID)), int(floorf(z / GRID)))
	if not grid.has(k):
		grid[k] = []
	grid[k].append(o)
	return o


func near_cols(x: float, z: float) -> Array:
	var out: Array = []
	var gx := int(floorf(x / GRID))
	var gz := int(floorf(z / GRID))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var a = grid.get(_key(gx + i, gz + j))
			if a:
				out.append_array(a)
	return out


## pushOut(p,r): p is a Dictionary {x,z} or a Vector3 (returned modified).
func push_out_xz(px: float, pz: float, r: float, y: float = INF) -> Vector2:
	if y != INF and not caves.is_empty():
		var cv = cave_at(px, pz, y)
		if cv != null:
			return cv.push.call(px, pz, r)
	for o in near_cols(px, pz):
		if o.off or o.nb:
			continue
		var dx: float = px - o.x
		var dz: float = pz - o.z
		var d := JS.hypot(dx, dz)
		var m: float = o.r + r
		if d < m and d > 1e-4:
			px = o.x + dx / d * m
			pz = o.z + dz / d * m
	return Vector2(px, pz)


func blocked(x: float, z: float, r: float, y: float = INF) -> bool:
	if y != INF and not caves.is_empty():
		var cv = cave_at(x, z, y)
		if cv != null:
			return cv.blocked.call(x, z, r)
	for o in near_cols(x, z):
		if not o.off and not o.nb and JS.hypot(x - o.x, z - o.z) < o.r + r:
			return true
	return false


func push_boxes_xz(px: float, pz: float, r: float, y: float, h: float) -> Vector2:
	for b in boxes:
		if y >= b.y1 - 0.05 or y + h <= b.y0:
			continue
		var cx := JS.clampf_js(px, b.x0, b.x1)
		var cz := JS.clampf_js(pz, b.z0, b.z1)
		var dx := px - cx
		var dz := pz - cz
		var d := JS.hypot(dx, dz)
		if d >= r:
			continue
		if d > 1e-4:
			px = cx + dx / d * r
			pz = cz + dz / d * r
		else:
			var l: float = px - b.x0
			var rr: float = b.x1 - px
			var f: float = pz - b.z0
			var bk: float = b.z1 - pz
			var m := minf(minf(l, rr), minf(f, bk))
			if m == l:
				px = b.x0 - r
			elif m == rr:
				px = b.x1 + r
			elif m == f:
				pz = b.z0 - r
			else:
				pz = b.z1 + r
	return Vector2(px, pz)


func surf_at(x: float, z: float, y: float) -> float:
	var best := -1e9
	for s in surfs:
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1:
			continue
		var t: float = s.h.call(x, z)
		if t <= y + 0.6 and t > best:
			best = t
	for b in boxes:
		if x < b.x0 or x > b.x1 or z < b.z0 or z > b.z1:
			continue
		if b.y1 <= y + 0.6 and b.y1 > best:
			best = b.y1
	return best


## One-way ledge: true when a baked landmark floor at (x,z) rises more than STEP_UP above feet y
## (walking into a terrace face or a building's raised floor). Dropping down is always allowed, and a
## jump that lifts y high enough gets onto the ledge. The keep interior (lm "keep") has stacked floors,
## so inside its footprint no ledge applies (its rails and walls are real circles/boxes).
const STEP_UP := 0.6
func ledge_blocked(x: float, z: float, y: float) -> bool:
	if not caves.is_empty() and cave_at(x, z, y) != null:
		return false
	var top := -1e9
	for s in surfs:
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1 or not s.has("lm"):
			continue
		if String(s.lm) == "keep":
			return false
		top = maxf(top, float(s.h.call(x, z)))
	return top > y + STEP_UP and top > Terrain.ground(x, z) + STEP_UP


## Top of the baked landmark floor at (x,z) (the one ledge_blocked() measures), -1e9 when there is none
## (or inside the keep). Used by player_sim.gd's mantle (climbing onto a ledge up to 1.6 m).
func ledge_top(x: float, z: float) -> float:
	var top := -1e9
	for s in surfs:
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1 or not s.has("lm"):
			continue
		if String(s.lm) == "keep":
			return -1e9
		top = maxf(top, float(s.h.call(x, z)))
	return top


func ground_at(x: float, z: float, y: float) -> float:
	if not caves.is_empty():
		var cv = cave_at(x, z, y)
		if cv != null:
			return cv.floor.call(x, z)
	return maxf(Terrain.ground(x, z), surf_at(x, z, y))
