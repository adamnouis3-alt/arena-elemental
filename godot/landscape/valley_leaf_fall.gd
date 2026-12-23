extends Node3D
## Physical leaf instances shared by locally visible deciduous crowns.
const Land := preload("res://landscape/valley_data.gd")
const Assets := preload("res://landscape/ecology_assets.gd")
const Wind := preload("res://landscape/foliage_wind.gd")
const LIMIT := 32
const GALE_LIMIT := 220 # con «viento fuerte» se arrancan muchas más
const STEP := 1. / 60.
const NEAR := 25.
const FAR := 38.
const FLOOR_OFFSET := .014
const REST_MIN := 2.8
const REST_MAX := 10.0
const REST_FADE := 1.1
enum Phase { HELD, AIR, REST }

class Leaf:
	var phase: Phase = Phase.HELD
	var source: Dictionary
	var point_index := 0
	var anchor := Vector3.ZERO
	var axis := Vector3.RIGHT
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var spin := 0.
	var yaw := 0.
	var flutter := 0.
	var age := 0.
	var held_for := .5
	var size := 1.
	var color := Color.WHITE
	var basis := Basis.IDENTITY
	var alpha := 1.

var cells: Dictionary = {}
var leaves: Array[Leaf] = []
var rng := RandomNumberGenerator.new()
var wind: Wind
var render: MultiMeshInstance3D
var multimesh: MultiMesh
var candidates: Array[Dictionary] = []
var spawn_delay := .03
var timer := 0.
var search_due := 0.
var gale := 0. # 0 brisa .. 1 «viento fuerte» (foliage_wind.gd blow, lo pone valley_weather.gd)

func install(sources: Array[Dictionary], flow: Wind, finish: Material) -> void:
	name = "HojasDeCopa"
	rng.seed = 618315
	wind = flow
	for row in sources:
		var pose: Transform3D = row.pose
		var cell := cell_at(pose.origin)
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(row)
	var geometry := Assets.mesh_surface()
	Assets.oval_leaf(geometry,Vector3.ZERO,Vector3.RIGHT,.15,Color("#ae854c"))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = Assets.finish(geometry)
	multimesh.instance_count = GALE_LIMIT
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-60.,-52.,-60.),Vector3(120.,104.,120.))
	render = MultiMeshInstance3D.new()
	render.name = "LoteUnico"
	render.multimesh = multimesh
	var mat := finish.duplicate() as StandardMaterial3D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	mat.roughness = .96
	render.material_override = mat
	render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(render)

func cell_at(v: Vector3) -> Vector2i:
	return Vector2i(floori(v.x/NEAR),floori(v.z/NEAR))

func search(eye: Vector3) -> void:
	candidates.clear()
	var center := cell_at(eye)
	for z in range(-1,2):
		for x in range(-1,2):
			for row: Dictionary in cells.get(center+Vector2i(x,z),[]):
				var t: Transform3D = row.pose
				if eye.distance_squared_to(t.origin) < NEAR*NEAR:
					candidates.append(row)
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var left: Transform3D = a.pose
		var right: Transform3D = b.pose
		return eye.distance_squared_to(left.origin)<eye.distance_squared_to(right.origin)
	)

func limit() -> int:
	return LIMIT + int((GALE_LIMIT-LIMIT)*gale)

func attach(row: Dictionary, point: int) -> Leaf:
	if leaves.size()>=limit(): return null
	for previous in leaves:
		if previous.phase==Phase.HELD and is_same(previous.source,row) and previous.point_index==point: return null
	var l := Leaf.new()
	var pose: Transform3D = row.pose
	l.source = row
	l.point_index = point
	l.anchor = pose * row.points[point]
	l.axis = (pose.basis * row.axes[point]).normalized()
	l.pos = l.anchor
	l.basis = leaf_basis(l.axis)
	l.flutter = rng.randf_range(0.,TAU)
	l.yaw = rng.randf_range(0.,TAU)
	l.spin = rng.randf_range(-4.2,4.2)
	l.held_for = rng.randf_range(.44,.82)*(1.-.8*gale)
	l.size = rng.randf_range(.69,1.31)
	l.color = Color(.68,.66,.48).lerp(Color(1.0,.88,.70),rng.randf())
	leaves.append(l)
	return l

func leaf_basis(axis: Vector3) -> Basis:
	var z := axis.cross(Vector3.UP).normalized()
	return Basis(axis,z.cross(axis),z)

func floor_basis(p: Vector3,l: Leaf) -> Basis:
	var d := .035
	var facing := Vector3(cos(l.yaw),0.,sin(l.yaw))
	var normal := Vector3(Land.raw(p.x-d,p.z)-Land.raw(p.x+d,p.z),2.*d,
			Land.raw(p.x,p.z-d)-Land.raw(p.x,p.z+d)).normalized()
	var along := (facing-normal*facing.dot(normal)).normalized()
	return Basis(along,normal,along.cross(normal))

func simulate(l: Leaf, dt: float, air: Vector2, in_view: bool) -> bool:
	l.age += dt
	match l.phase:
		Phase.HELD:
			var oscillation := sin(l.age*10.+l.flutter)*.13*air.length()
			l.basis = leaf_basis(l.axis.rotated(Vector3.UP,oscillation))
			if l.age>=l.held_for:
				l.phase=Phase.AIR
				l.age=0.
				l.vel=Vector3(air.x*.22,-.035,air.y*.22)
		Phase.AIR:
			var crosswind := air.orthogonal()
			var flutter := sin(l.age*9.+l.flutter)
			var flow := air + crosswind*flutter*.36
			var speed_y := absf(l.vel.y)
			var drag := (1.7+.66*absf(flutter))*speed_y*speed_y
			l.vel += Vector3((flow.x-l.vel.x)*2.1,-9.6+drag,(flow.y-l.vel.z)*2.1)*dt
			var next := l.pos+l.vel*dt
			var floor_y := Land.raw(next.x,next.z)+FLOOR_OFFSET
			if next.y<=floor_y:
				if l.vel.y<0.:
					# Intercept the segment rather than letting an airborne leaf tunnel through the slope.
					var above := l.pos
					var below := next
					for i in range(6):
						var mid := above.lerp(below,.5)
						if mid.y > Land.raw(mid.x,mid.z)+FLOOR_OFFSET: above=mid
						else: below=mid
					next=below
					floor_y=Land.raw(next.x,next.z)+FLOOR_OFFSET
				l.pos=Vector3(next.x,floor_y,next.z)
				l.basis=floor_basis(l.pos,l)
				l.vel=Vector3.ZERO
				l.age=0.
				l.phase=Phase.REST
			else:
				l.pos=next
				var tilt := sin(l.age*12.+l.flutter)*.70
				l.basis=Basis.from_euler(Vector3(tilt,l.yaw+l.age*l.spin,flutter*.77))
		Phase.REST:
			# Never fade on impact; an off-camera or aged leaf expires after a genuine rest.
			if l.age>=REST_MIN and not in_view: return false
			l.alpha=1.-smoothstep(REST_MAX-REST_FADE,REST_MAX,l.age)
			return l.age<REST_MAX
	return true

func advance(dt: float, eye: Vector3, air: Vector2, cam: Camera3D = null) -> void:
	search_due-=dt
	if search_due<=0.:
		search_due=.28
		search(eye)
	spawn_delay-=dt
	if spawn_delay<=0. and not candidates.is_empty() and leaves.size()<limit():
		spawn_delay=rng.randf_range(.23,.44)*lerpf(1.,.06,gale)
		var primary := mini(4+int(20.*gale),candidates.size())
		var source := candidates[rng.randi_range(0,primary-1)]
		attach(source,rng.randi_range(0,source.points.size()-1))
	for i in range(leaves.size()-1,-1,-1):
		var l := leaves[i]
		var at_world := to_global(l.pos)
		var near := eye.distance_squared_to(l.pos)<FAR*FAR
		if not near or not simulate(l,dt,air,cam==null or cam.is_position_in_frustum(at_world)):
			leaves.remove_at(i)

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var eye := to_local(cam.global_position)
	timer+=minf(dt,.10)
	gale = wind.blow
	var air := wind.direction*(1.+5.*gale)*(1.12+.55*sin(wind.clock*1.35)) if wind.enabled else Vector2.ZERO
	while timer>=STEP:
		advance(STEP,eye,air,cam)
		timer-=STEP
	present(eye)

func present(eye: Vector3) -> void:
	render.position=eye
	for i in range(leaves.size()):
		var l := leaves[i]
		multimesh.set_instance_transform(i,Transform3D(l.basis.scaled_local(Vector3.ONE*l.size),l.pos-eye))
		multimesh.set_instance_color(i,Color(l.color,l.alpha))
	multimesh.visible_instance_count=leaves.size()
