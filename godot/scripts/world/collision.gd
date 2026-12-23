## Port of "colisiones: círculos (rejilla), cajas y superficies construidas" (mundo.html ~454-466).
## Circles live in an 8 m grid; boxes and surfaces come from player buildings.
## Pure data, no nodes: headless-testable.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const GRID := 8.0

var grid: Dictionary = {} # "gx,gz" -> Array[Dictionary{x,z,r,t,i,nb,off,g,y0[,y1]}]
var boxes: Array = [] # {x0,x1,z0,z1,y0,y1}
var surfs: Array = [] # {x0,x1,z0,z1,h: Callable(x,z)->float}
## Underground regions (dungeons.gd, not in the reference): inside the box and between y0..y1 the terrain and the
## surface circles do not count; floor / push / blocked come from the region's callables.
var caves: Array = [] # {x0,x1,z0,z1,y0,y1,floor: Callable(x,z),push: Callable(x,z,r),blocked: Callable(x,z,r)}
var ice_water = null # valle: superficies de agua (landscape/water_motion.gd), las pone main.gd
var ice_y := -INF # weather.gd: ríos y lagos helados se pueden pisar (superficie del hielo)


func cave_at(x: float, z: float, y: float):
	for c in caves:
		if x >= c.x0 and x <= c.x1 and z >= c.z0 and z <= c.z1 and y < c.y1 and y > c.y0:
			return c
	return null


static func _key(gx: int, gz: int) -> String:
	return str(gx) + "," + str(gz)


## Height spans (user report: "invisible walls in the sky"). Every circle is a finite pillar: it reaches from
## y0 (its base minus SINK, so sloped ground and a body's feet a little under the base still hit) up to its top
## y1. A body (feet y, height bh) only collides when [y, y + bh] overlaps [y0, y1], so flying over a camp, a
## palisade or the hill town is free while walking into them still collides.
## Top of a circle, in order: o.y1 (set_h / add_col_h: the obstacle's real height), else o.g + o.h (free-run
## height, freerun.gd: rocks, ruin pillars), else o.g + DEF_H. A circle without "g" (made by hand elsewhere)
## spans every height, as before. Pass y = INF (the default) to ignore heights (placement checks).
const BODY_H := 1.8 # a standing player
const SINK := 2.0
const DEF_H := 6.0


func add_col(x: float, z: float, r: float, t = null, i: int = -1, nb: bool = false) -> Dictionary:
	var g := Terrain.ground(x, z)
	var o := {"x": x, "z": z, "r": r, "t": t, "i": i, "nb": nb, "off": false, "g": g, "y0": g - SINK}
	var k := _key(int(floorf(x / GRID)), int(floorf(z / GRID)))
	if not grid.has(k):
		grid[k] = []
	grid[k].append(o)
	return o


## Gives circle o a real height: ht metres above `base` (default: the terrain under it). Returns o.
func set_h(o: Dictionary, ht: float, base: float = NAN) -> Dictionary:
	var b: float = float(o.get("g", Terrain.ground(float(o.x), float(o.z)))) if is_nan(base) else base
	o.g = b
	o.y0 = b - SINK
	o.y1 = b + ht
	return o


## add_col + set_h: a plain (untyped) circle ht metres tall standing on `base` (default: the terrain).
func add_col_h(x: float, z: float, r: float, ht: float, base: float = NAN, t = null, i: int = -1, nb: bool = false) -> Dictionary:
	return set_h(add_col(x, z, r, t, i, nb), ht, base)


## Sets the exact span y0..y1 (world y) of circle o (e.g. a breach rubble pile or a bridge pier). Returns o.
func set_span(o: Dictionary, y0: float, y1: float) -> Dictionary:
	o.g = y0 + SINK
	o.y0 = y0
	o.y1 = y1
	return o


static func col_base(o: Dictionary) -> float:
	return float(o.y0) if o.has("y0") else -INF


static func col_top(o: Dictionary) -> float:
	if o.has("y1"):
		return float(o.y1)
	if not o.has("g"):
		return INF
	return float(o.g) + (float(o.h) if o.has("h") else DEF_H)


## True when a body with feet at y and height bh overlaps circle o vertically (y = INF: always).
static func spans(o: Dictionary, y: float, bh: float = BODY_H) -> bool:
	if y == INF:
		return true
	return y < col_top(o) and y + bh > col_base(o)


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
## y = feet (INF: ignore heights), bh = body height: circles the body is above or under are skipped.
func push_out_xz(px: float, pz: float, r: float, y: float = INF, bh: float = BODY_H) -> Vector2:
	if y != INF and not caves.is_empty():
		var cv = cave_at(px, pz, y)
		if cv != null:
			return cv.push.call(px, pz, r)
	for o in near_cols(px, pz):
		if o.off or o.nb or (y != INF and not spans(o, y, bh)):
			continue
		var dx: float = px - o.x
		var dz: float = pz - o.z
		var d := JS.hypot(dx, dz)
		var m: float = o.r + r
		if d < m and d > 1e-4:
			px = o.x + dx / d * m
			pz = o.z + dz / d * m
	return Vector2(px, pz)


func blocked(x: float, z: float, r: float, y: float = INF, bh: float = BODY_H) -> bool:
	if y != INF and not caves.is_empty():
		var cv = cave_at(x, z, y)
		if cv != null:
			return cv.blocked.call(x, z, r)
	for o in near_cols(x, z):
		if not o.off and not o.nb and JS.hypot(x - o.x, z - o.z) < o.r + r and (y == INF or spans(o, y, bh)):
			return true
	return false


## Ciudades de la planta 2 (plantas/ciudades.gd): miles de cajas y suelos. No van en `boxes`/`surfs` (que se
## recorren enteras en cada consulta) sino en una rejilla de CGRID m; cada pieza se apunta en todas las celdas
## que toca, ensanchada CPAD m, así que basta mirar la celda del punto (cuerpos de radio <= CPAD).
const CGRID := 16.0
const CPAD := 1.0
var cboxes: Dictionary = {} # Vector2i -> Array[{x0,x1,z0,z1,y0,y1}]
var csurfs: Dictionary = {} # Vector2i -> Array[{x0,x1,z0,z1,h: Callable(x,z)->float}]


static func _cput(d: Dictionary, o: Dictionary) -> void:
	for gx in range(int(floorf((float(o.x0) - CPAD) / CGRID)), int(floorf((float(o.x1) + CPAD) / CGRID)) + 1):
		for gz in range(int(floorf((float(o.z0) - CPAD) / CGRID)), int(floorf((float(o.z1) + CPAD) / CGRID)) + 1):
			var k := Vector2i(gx, gz)
			if not d.has(k):
				d[k] = []
			d[k].append(o)


func add_city_box(b: Dictionary) -> void:
	_cput(cboxes, b)


func add_city_surf(s: Dictionary) -> void:
	_cput(csurfs, s)


## Las cajas de las construcciones más las de la ciudad en la celda de (x, z).
func _boxes_at(x: float, z: float) -> Array:
	if cboxes.is_empty():
		return boxes
	var c: Array = cboxes.get(Vector2i(int(floorf(x / CGRID)), int(floorf(z / CGRID))), [])
	return boxes if c.is_empty() else boxes + c


func _surfs_at(x: float, z: float) -> Array:
	if csurfs.is_empty():
		return surfs
	var c: Array = csurfs.get(Vector2i(int(floorf(x / CGRID)), int(floorf(z / CGRID))), [])
	return surfs if c.is_empty() else surfs + c


func push_boxes_xz(px: float, pz: float, r: float, y: float, h: float) -> Vector2:
	for b in _boxes_at(px, pz):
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
	for s in _surfs_at(x, z):
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1:
			continue
		var t: float = s.h.call(x, z)
		if t <= y + 0.6 and t > best:
			best = t
	for b in _boxes_at(x, z):
		if x < b.x0 or x > b.x1 or z < b.z0 or z > b.z1:
			continue
		if b.y1 <= y + 0.6 and b.y1 > best:
			best = b.y1
	return best


## One-way ledge: true when a baked landmark floor at (x,z) rises more than STEP_UP above feet y
## (walking into a terrace face or a building's raised floor). Dropping down is always allowed, and a
## jump that lifts y high enough gets onto the ledge.
const STEP_UP := 0.6
func ledge_blocked(x: float, z: float, y: float) -> bool:
	if not caves.is_empty() and cave_at(x, z, y) != null:
		return false
	var top := -1e9
	for s in surfs:
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1 or not s.has("lm"):
			continue
		top = maxf(top, float(s.h.call(x, z)))
	return top > y + STEP_UP and top > Terrain.ground(x, z) + STEP_UP


## Top of the baked landmark floor at (x,z) (the one ledge_blocked() measures), -1e9 when there is none. Used by player_sim.gd's mantle (climbing onto a ledge up to 1.6 m).
func ledge_top(x: float, z: float) -> float:
	var top := -1e9
	for s in surfs:
		if x < s.x0 or x > s.x1 or z < s.z0 or z > s.z1 or not s.has("lm"):
			continue
		top = maxf(top, float(s.h.call(x, z)))
	return top


func ground_at(x: float, z: float, y: float) -> float:
	if not caves.is_empty():
		var cv = cave_at(x, z, y)
		if cv != null:
			return cv.floor.call(x, z)
	var g := maxf(Terrain.ground(x, z), surf_at(x, z, y))
	return g if ice_y == -INF else maxf(g, ice_at(x, z, y))


## Superficie del hielo (weather.gd): el río está a 0; en el valle, el lago y el arroyo tienen su propio nivel.
func ice_at(x: float, z: float, y: float) -> float:
	if ice_y == -INF: return -INF
	if ice_water == null: return ice_y
	var g := Terrain.ground(x, z)
	var s: float = ice_water.surface_at(Vector2(x, z), minf(g, g - 0.85))
	return s + ice_y if s != INF and y > s - 1.0 else -INF # quien ya está debajo sigue nadando


## Física (no está en la referencia): los círculos con altura conocida (rocas, postes, fuentes, casas, set_h /
## add_col_h) tienen cima. Encima de ella se puede estar de pie: saltar a una roca o caer en un poste ya no te
## mete dentro ni te escupe a un lado. Los árboles, cactus y hogueras no (copa, pinchos y fuego).
## Solo cuenta la cima que está como mucho STEP_UP por encima de los pies (no te teletransporta arriba).
const NO_TOP := ["tree", "cactus", "fire", "bush"]
func top_at(x: float, z: float, y: float) -> float:
	var best := -1e9
	for o in near_cols(x, z):
		if o.off or o.nb or not o.has("g") or (o.t != null and NO_TOP.has(String(o.t))):
			continue
		if not o.has("y1") and not o.has("h"):
			continue
		var tp := col_top(o)
		if tp > y + STEP_UP or tp <= best:
			continue
		if JS.hypot(x - float(o.x), z - float(o.z)) <= float(o.r):
			best = tp
	return best


## Suelo para un cuerpo que anda: ground_at + las cimas de los círculos (top_at). Solo lo usan el jugador
## (player_sim.gd) y la física de objetos (physics_props.gd); el resto del juego sigue con ground_at.
func stand_at(x: float, z: float, y: float) -> float:
	var g := ground_at(x, z, y)
	if not caves.is_empty() and cave_at(x, z, y) != null:
		return g
	return maxf(g, top_at(x, z, y))
