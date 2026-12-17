extends RefCounted
## Superficies transitables de Planta 1, indexadas a partir de las mallas dibujadas.

const Tributary := preload("res://landscape/valley_tributary.gd")
const Lake := preload("res://landscape/valley_lake.gd")
const NO_SURFACE := INF
const SWIM_DEPTH := .9
const WAKE_INTERVAL := .23
const COLUMN_WIDTH := 4.

var _columns: Dictionary = {}
var _pool: PackedVector2Array
var _pool_bounds := Rect2()
var _pool_y := NO_SURFACE
var _pool_flow := Vector2.ZERO
var _wake_distance := 0.
var _lake: Lake.Surface

func _init(river: MeshInstance3D, pool: MeshInstance3D, impact: Vector2, lake: MeshInstance3D=null) -> void:
	if lake!=null: _lake=Lake.Surface.new(lake)
	var river_faces: PackedVector3Array = river.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0,river_faces.size(),3):
		var a := _xz(river_faces[i])
		var b := _xz(river_faces[i+1])
		var c := _xz(river_faces[i+2])
		var first := _column(minf(a.x,minf(b.x,c.x)))
		var last := _column(maxf(a.x,maxf(b.x,c.x)))
		for column in range(first,last+1):
			if not _columns.has(column): _columns[column] = []
			_columns[column].append(a)
			_columns[column].append(b)
			_columns[column].append(c)
	if pool != null:
		var pool_faces: PackedVector3Array = pool.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_pool_y = pool.to_global(pool_faces[0]).y
		_pool_bounds = Rect2(_xz(pool_faces[0]),Vector2.ZERO)
		for vertex in pool_faces:
			var pt := _xz(vertex)
			_pool.append(pt)
			_pool_bounds = _pool_bounds.expand(pt)
		# Del pie de la cascada hacia la muesca del rebosadero.
		_pool_flow = (Vector2(-29.93,-313.18)-impact).normalized()*.38

func surface_at(pt: Vector2, ground: float) -> float:
	if _pool_y-ground > SWIM_DEPTH and _pool_bounds.has_point(pt) and _contains(_pool, pt):
		return _pool_y
	# El umbral de natación deja intactos los dos vados tallados en el río.
	if ground < -SWIM_DEPTH and _columns.has(_column(pt.x)) and _contains(_columns[_column(pt.x)], pt):
		return 0.
	var stream:=Tributary.surface_at(pt,ground)
	if _lake!=null and stream==NO_SURFACE: return _lake.height_at(pt,ground)
	return stream

func current(pt: Vector2, surface: float, depth: float) -> Vector2:
	if _lake!=null and _lake.height_at(pt,surface-depth)!=NO_SURFACE: return Vector2.ZERO
	if surface>0. and Tributary.surface_at(pt,surface-depth)!=NO_SURFACE:
		return Tributary.current_at(pt,depth)
	# Corriente suave hacia el este que sigue la tangente del cauce de Pinewater.
	var x := pt.x
	var dz := .189*cos(x*.009)-.192*sin(x*.016)+.145*cos(x*.058)+.1722*cos(x*.123)
	var flow := Vector2(1.,dz).normalized()*.72 if surface == 0. else _pool_flow
	return flow*smoothstep(SWIM_DEPTH,2.,depth)

func contact(w, from: Vector3, to: Vector3, vel: Vector3, ground: float, from_surface: float, swimming: bool) -> Vector3:
	var pt := _xz(to)
	var surface := surface_at(pt, ground)
	if surface == NO_SURFACE or to.y >= surface:
		_wake_distance = 0.
		return vel
	var step := pt-_xz(from)
	var speed := Vector2(vel.x,vel.z).length()
	# La lámina del afluente baja poco a poco; no genera una entrada nueva cada paso.
	var same_surface:=from_surface!=NO_SURFACE and absf(from_surface-surface)<.18
	if not same_surface or from.y >= from_surface:
		var strength := clampf(.27+maxf(-vel.y,0.)*.075+speed*.055,.28,1.)
		var entry := pt
		if same_surface:
			var before:=from.y-from_surface
			var after:=to.y-surface
			entry = _xz(from.lerp(to,clampf(inverse_lerp(before,after,0.),0.,1.)))
		w.fx({"k":"water_entry","p":Vector3(entry.x,surface,entry.y),"f":strength})
		_wake_distance = 0.
		var drag := smoothstep(SWIM_DEPTH,2.2,surface-ground)
		vel.x *= 1.-.28*drag
		vel.z *= 1.-.28*drag
		if vel.y < 0.: vel.y *= 1.-.52*drag
	elif swimming and speed > .95 and step.length_squared() > .000001:
		# Espacia las crestas por distancia para que no se amontonen al rozar una orilla.
		_wake_distance += step.length()
		if _wake_distance >= clampf(speed*WAKE_INTERVAL,.32,.85):
			var dir := step.normalized()
			w.fx({"k":"water_wake","p":Vector3(pt.x,surface,pt.y),"dir":dir,"f":clampf(speed/4.,.25,1.)})
			_wake_distance = 0.
	return vel

static func connected_pool(raw: PackedFloat32Array, center: Vector2) -> PackedVector2Array:
	var faces := PackedVector2Array()
	for i in range(0,raw.size(),2):
		faces.append(Vector2(raw[i],raw[i+1]))
	var by_edge := {}
	var neighbors: Array[Array] = []
	var seed := -1
	for i in range(0,faces.size(),3):
		var id := i/3
		neighbors.append([])
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		if seed == -1 and _inside(center,a,b,c): seed = id
		for edge: Vector4i in [_edge(a,b),_edge(b,c),_edge(c,a)]:
			if by_edge.has(edge):
				var other: int = by_edge[edge]
				neighbors[id].append(other)
				neighbors[other].append(id)
			else:
				by_edge[edge] = id
	assert(seed >= 0,"El centro de la poza debe pertenecer a su malla.")
	var pending: Array[int] = [seed]
	var seen := {seed:true}
	var connected := PackedVector2Array()
	var cursor := 0
	while cursor < pending.size():
		var id := pending[cursor]
		cursor += 1
		connected.append_array(faces.slice(id*3,id*3+3))
		for neighbor: int in neighbors[id]:
			if not seen.has(neighbor):
				seen[neighbor] = true
				pending.append(neighbor)
	return connected

static func _edge(a: Vector2, b: Vector2) -> Vector4i:
	# Redondea a 1 mm para emparejar aristas recortadas por la misma rejilla.
	var p := Vector2i((a*1000.).round())
	var q := Vector2i((b*1000.).round())
	if p.x > q.x or (p.x == q.x and p.y > q.y): return Vector4i(q.x,q.y,p.x,p.y)
	return Vector4i(p.x,p.y,q.x,q.y)

static func _contains(faces: Variant, pt: Vector2) -> bool:
	for i in range(0,faces.size(),3):
		if _inside(pt,faces[i],faces[i+1],faces[i+2]): return true
	return false

static func _inside(pt: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	if absf((b-a).cross(c-a)) < .000001: return false
	var u := (b-a).cross(pt-a)
	var v := (c-b).cross(pt-b)
	var w := (a-c).cross(pt-c)
	return minf(u,minf(v,w)) >= -.00001 or maxf(u,maxf(v,w)) <= .00001

static func _column(x: float) -> int:
	return floori(x/COLUMN_WIDTH)

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)
