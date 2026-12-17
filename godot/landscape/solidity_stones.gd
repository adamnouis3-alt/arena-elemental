extends MultiMeshInstance3D
## Rodadura local de un grupo pequeño. El jugador sigue usando world.cols.

const Land := preload("res://landscape/valley_data.gd")
const Kit := preload("res://landscape/trail_kit.gd")
const STEP := 1./120.
const RADIUS := .16
const REACH := 5.
const CLUSTERS := [Vector2(8,334.8),Vector2(-35,162),Vector2(-134,152),Vector2(-219,139),
	Vector2(-117,-405),Vector2(-109,-294),Vector2(-47,-325)]

class Stone:
	var home: Vector2
	var pos: Vector3
	var velocity := Vector3.ZERO
	var rotation := Basis.IDENTITY
	var grounded := true
	var moving := false

var stones: Array[Stone] = []
var vertices: PackedVector3Array
var time_left := 0.

func install(world) -> void:
	name = "PiedrasRodantes"
	set_meta("no_toon",true)
	var mesh := Kit.shale(1)
	var bounds := mesh.get_aabb()
	var shape := Transform3D(Basis.from_scale(Vector3(.28,.36,.31)),Vector3.ZERO)
	shape.origin = -(shape.basis*bounds.get_center())
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var unique := {}
	for i in range(points.size()):
		points[i] = shape*points[i]
		unique[points[i]] = true
	vertices = PackedVector3Array(unique.keys())
	arrays[Mesh.ARRAY_VERTEX] = points
	var visual := ArrayMesh.new()
	visual.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .95
	mat.albedo_texture = preload("res://landscape/assets/cliff.jpg")
	mat.uv1_triplanar = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 18677
	for cluster: Vector2 in CLUSTERS:
		for i in range(3):
			var point := cluster+Vector2.from_angle(float(i)*2.1)*(.8+float(i)*.36)
			var g := Land.ground(point.x,point.y)
			if g < .28 or _gradient(point).length() > .46: continue
			if world.cols.blocked(point.x,point.y,RADIUS,g,.3): continue
			if world.cols.push_boxes_xz(point.x,point.y,RADIUS,g,.3).distance_to(point) > .001: continue
			var stone := Stone.new()
			stone.home = point
			stone.rotation = Basis(Vector3.UP,rng.randf()*TAU)
			stone.pos = Vector3(point.x,g+_support(stone),point.y)
			stones.append(stone)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = visual
	batch.instance_count = stones.size()
	multimesh = batch
	material_override = mat
	var area := AABB()
	for i in range(stones.size()):
		_draw(i,stones[i])
		var p := stones[i].pos
		area = AABB(p,Vector3.ZERO) if i == 0 else area.expand(p)
	multimesh.custom_aabb = area.grow(REACH+2.)


func tick(world, dt: float, previous: Vector3) -> void:
	if not world.playing: return
	var p = world.P
	var from := Vector2(previous.x,previous.z)
	var to := Vector2(p.pos.x,p.pos.z)
	var movement := to-from
	var walking: bool = p.on_ground and movement.length_squared() > .000025 and movement.length() <= 1.5*dt*22.
	var can_touch: bool = not (p.fly or p.swim or p.dead > 0. or p.mount != null)
	var kicking := false
	for event in world.events:
		if event.k == "kick" and not event.get("_net",false):
			kicking = true
	var aim := Vector2(sin(p.face),cos(p.face))
	if can_touch:
		for stone in stones:
			var center := Vector2(stone.pos.x,stone.pos.z)
			if absf(stone.pos.y-p.pos.y) > .48 or center.distance_squared_to(to) > 4.: continue
			var offset := center-to
			if kicking and offset.dot(aim) > .15 and offset.dot(aim) < 1.48 and absf(offset.cross(aim)) < .43:
				_impulse(stone,aim*4.4+offset.normalized(),2.75)
			elif walking:
				var contact := Geometry2D.get_closest_point_to_segment(center,from,to)
				var away := center-contact
				var direction := movement.normalized()
				if away.length_squared() < .48*.48 and (center-from).dot(direction) > 0.:
					var speed := clampf(movement.length()/dt*.48,1.0,3.8)
					_impulse(stone,(direction+away.normalized()*.32).normalized()*speed,.42+speed*.12)
	time_left += dt
	while time_left+1e-7 >= STEP:
		time_left -= STEP
		for i in range(stones.size()):
			var stone := stones[i]
			if not stone.moving: continue
			_step(world,stone)
			_draw(i,stone)


func _impulse(stone: Stone, horizontal: Vector2, lift: float) -> void:
	if Vector2(stone.velocity.x,stone.velocity.z).dot(horizontal.normalized()) > horizontal.length()*.64: return
	stone.moving = true
	if stone.grounded: stone.pos.y += .045
	stone.grounded = false
	stone.velocity = Vector3(horizontal.x,lift,horizontal.y)


func _step(world, stone: Stone) -> void:
	var at := Vector2(stone.pos.x,stone.pos.z)
	var speed := Vector2(stone.velocity.x,stone.velocity.z)
	if stone.grounded:
		var slope := _gradient(at)
		speed -= (slope*8.).limit_length(2.2)*STEP
		speed = speed.move_toward(Vector2.ZERO,(2.8+speed.length()*1.2)*STEP)
	else:
		stone.velocity.y -= 14.*STEP
	var next := at+speed*STEP
	var ground := Land.ground(next.x,next.y)
	var y := stone.pos.y+stone.velocity.y*STEP
	var wall: Vector2 = world.cols.push_out_xz(next.x,next.y,RADIUS,y-RADIUS,RADIUS*2.)
	wall = world.cols.push_boxes_xz(wall.x,wall.y,RADIUS,y-RADIUS,RADIUS*2.)
	var normal := wall-next
	if next.distance_squared_to(stone.home) > REACH*REACH or ground < .12 or ground > Land.ground(at.x,at.y)+.26:
		normal = at-next
	if normal.length_squared() > .0000001:
		# Se rebota hacia el lado libre conservando parte del movimiento tangencial.
		if speed.dot(normal) < 0.: speed = speed.bounce(normal.normalized())*.46
		next = at
	var travel := next-at
	if travel.length_squared() > .00000001:
		var axis := Vector3(travel.y,0.,-travel.x).normalized()
		stone.rotation = (Basis(axis,travel.length()/RADIUS*(1. if stone.grounded else .42))*stone.rotation).orthonormalized()
	var floor_y := Land.ground(next.x,next.y)+_support(stone)
	if y <= floor_y or stone.grounded:
		y = floor_y
		if not stone.grounded and stone.velocity.y < -1.1:
			stone.velocity.y *= -.37
			speed *= .80
		else:
			stone.velocity.y = 0.
			stone.grounded = true
	stone.pos = Vector3(next.x,y,next.y)
	stone.velocity.x = speed.x
	stone.velocity.z = speed.y
	if stone.grounded and speed.length_squared() < .035*.035:
		stone.velocity = Vector3.ZERO
		stone.moving = false


func _draw(index: int, stone: Stone) -> void:
	multimesh.set_instance_transform(index,Transform3D(stone.rotation,to_local(stone.pos)))


func _support(stone: Stone) -> float:
	var bottom := INF
	for vertex in vertices: bottom = minf(bottom,(stone.rotation*vertex).y)
	return -bottom


static func _gradient(p: Vector2) -> Vector2:
	return Vector2(Land.ground(p.x+.3,p.y)-Land.ground(p.x-.3,p.y),
		Land.ground(p.x,p.y+.3)-Land.ground(p.x,p.y-.3))/.6
