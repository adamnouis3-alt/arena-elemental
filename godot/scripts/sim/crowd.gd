## Choque de cuerpos (petición del usuario, no está en la referencia): las criaturas ya no se atraviesan
## entre sí ni atraviesan al jugador o a los PNJ. Separación suave por radios en una rejilla espacial
## (solo se comparan vecinos de celdas contiguas): el más pesado (masa ~ radio²) se mueve menos; nunca se
## empuja más de MAX_PUSH por paso. A los jugadores no se les mueve (su posición la lleva su propio
## equipo): son obstáculos fijos para las criaturas. Solo el anfitrión (wildlife.gd tick).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Coop := preload("res://scripts/net/coop.gd")

const CELL := 4.0 # m (radio máximo de un no-jefe ~2 m)
const SOFT := 0.9 # × suma de radios: se tocan un poco antes de empujarse
const K := 0.5 # fracción del solape que se corrige por paso (suave)
const MAX_PUSH := 0.35 # m por paso como mucho
const PLAYER_R := 0.45
const BOSS_MASS := 50.0 # × masa: a un jefe no lo mueve nadie


static func _skip(o: Dictionary) -> bool:
	return o.gone or o.dead or o.ridden or String(o.get("cap", "")) != "" or o.get("perch") != null or o.kind == "golem" \
		or o.has("dg") or o.has("pinning") or o.has("pinned") or float(o.get("y", 0.0)) > 1.0


static func tick(w, dt: float) -> void:
	if not Coop.auth(w):
		return
	var grid := {}
	var bodies: Array = []
	for o in w.ents:
		if _skip(o):
			continue
		bodies.append(o)
		var k := Vector2i(floori(o.pos.x / CELL), floori(o.pos.z / CELL))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(o)
	var push := {}
	for a in bodies:
		var ca := Vector2i(floori(a.pos.x / CELL), floori(a.pos.z / CELL))
		var ra: float = float(a.r) * SOFT
		var ma: float = float(a.r) * float(a.r) * (BOSS_MASS if a.boss else 1.0)
		for i in range(-1, 2):
			for j in range(-1, 2):
				for b in grid.get(ca + Vector2i(i, j), []):
					if b == a or String(b.id) <= String(a.id): # cada pareja una vez
						continue
					var dx: float = b.pos.x - a.pos.x
					var dz: float = b.pos.z - a.pos.z
					var rr: float = ra + float(b.r) * SOFT
					if absf(dx) > rr or absf(dz) > rr or absf(float(b.pos.y) - float(a.pos.y)) > 2.5:
						continue
					var d := JS.hypot(dx, dz)
					if d >= rr:
						continue
					if d < 0.001: # encima justo: separar en una dirección estable
						var ang := float(hash(String(a.id) + String(b.id)) % 628) / 100.0
						dx = sin(ang)
						dz = cos(ang)
						d = 0.001
					var ov := (rr - d) * K
					var mb: float = float(b.r) * float(b.r) * (BOSS_MASS if b.boss else 1.0)
					var nx := dx / maxf(d, 0.001) if d > 0.001 else dx
					var nz := dz / maxf(d, 0.001) if d > 0.001 else dz
					_add(push, a, -nx * ov * mb / (ma + mb), -nz * ov * mb / (ma + mb))
					_add(push, b, nx * ov * ma / (ma + mb), nz * ov * ma / (ma + mb))
	# los jugadores: obstáculos fijos
	for q in w.plist():
		if not q.alive:
			continue
		var cq := Vector2i(floori(q.pos.x / CELL), floori(q.pos.z / CELL))
		for i in range(-1, 2):
			for j in range(-1, 2):
				for b in grid.get(cq + Vector2i(i, j), []):
					if b.tame:
						continue
					var dx: float = b.pos.x - q.pos.x
					var dz: float = b.pos.z - q.pos.z
					var rr: float = PLAYER_R + float(b.r) * SOFT
					var d := JS.hypot(dx, dz)
					if d >= rr or absf(float(b.pos.y) - float(q.pos.y)) > 2.0:
						continue
					if d < 0.001:
						dx = sin(float(b.rot_y))
						dz = cos(float(b.rot_y))
						d = 1.0
						_add(push, b, -dx * (rr - 0.001) * K, -dz * (rr - 0.001) * K)
						continue
					_add(push, b, dx / d * (rr - d) * K * 2.0, dz / d * (rr - d) * K * 2.0)
	for id in push:
		var p: Array = push[id]
		var o: Dictionary = p[0]
		var v := Vector2(float(p[1]), float(p[2])).limit_length(MAX_PUSH)
		var nx: float = o.pos.x + v.x
		var nz: float = o.pos.z + v.y
		if w.cols != null:
			var p2: Vector2 = w.cols.push_out_xz(nx, nz, float(o.r) * 0.7)
			nx = p2.x
			nz = p2.y
		var feet: float = float(o.pos.y) - float(o.get("y", 0.0))
		var g0: float = w.ground_at(o.pos.x, o.pos.z, feet)
		var g1: float = w.ground_at(nx, nz, feet)
		if g1 < g0 - 1.2: # no empujar por un cortado
			continue
		o.pos = Vector3(nx, float(o.pos.y) + g1 - g0, nz)


static func _add(push: Dictionary, o: Dictionary, x: float, z: float) -> void:
	var p = push.get(o.id)
	if p == null:
		push[o.id] = [o, x, z]
	else:
		p[1] = float(p[1]) + x
		p[2] = float(p[2]) + z
