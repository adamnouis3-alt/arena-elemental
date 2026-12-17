extends Node3D
## Jabalí de ambiente del borde seco del pinar. Coordenadas en metros de juego.
const Land := preload("res://landscape/valley_data.gd")
const MODEL := "res://assets/fauna_valle/boar-rigged-v2.glb"
const BASE_FLAG := "--jabali-ambiental-base"
const HABITAT_NAME := &"JabaliDelPinar"
const CENTER := Vector2(-204.,132.)
const VIEWPOINT := Vector2(-204.,138.)
const RADII := Vector2(2.50,1.70)
const SHOW_DISTANCE := 33.
const HIDE_DISTANCE := 42.
const STRIDE := .52
const WALK_CYCLE := 1.20
const WALK_SPEED := STRIDE / WALK_CYCLE
const STANCE := .72
const IDLE_TIME := 3.6
const RAMP_TIME := 1.35
# Cubre el centro de apoyo adyacente más lejano al parar o arrancar.
const SETTLE_TIME := .80
const LEGS := [
	[&"fore_shoulder.L", &"fore_elbow.L", &"fore_wrist.L", &"fore_toe.L"],
	[&"hind_hip.R", &"hind_stifle.R", &"hind_hock.R", &"hind_toe.R"],
	[&"fore_shoulder.R", &"fore_elbow.R", &"fore_wrist.R", &"fore_toe.R"],
	[&"hind_hip.L", &"hind_stifle.L", &"hind_hock.L", &"hind_toe.L"],
]


var _curve := Curve3D.new()
var _site: Vector3
var _half_length: float
var _moving_time: float
var _walk_time: float
var _time := 1.8
var _idle_clock := 0.
var _loading := false
var _failed := false
var _model: Node3D
var _animator: AnimationPlayer
var _skeleton: Skeleton3D
var _meshes: Array[Node]
var _shadow := false
var _chains: Array[PackedInt32Array] = []
var _neutral_hooves: Array[Transform3D] = []
var _contacts: Array[Array] = []
var _idle_positions := PackedVector3Array()
var _idle_rotations: Array[Quaternion] = []


static func install(game: Node3D) -> Node3D:
	if OS.get_cmdline_user_args().has(BASE_FLAG):
		return null
	var current := game.get_node_or_null(NodePath(HABITAT_NAME)) as Node3D
	if current != null:
		return current
	if not Land.init_grid() or not ResourceLoader.exists(MODEL, "PackedScene"):
		push_warning("Jabalí ambiental: falta el relieve o la importación de " + MODEL)
		return null
	var animal := new()
	animal._build_route()
	if not animal._clear_route(game.world.cols):
		animal.free()
		push_warning("Jabalí ambiental: el claro ya no admite el recorrido.")
		return null
	animal.name = HABITAT_NAME
	animal.hide()
	game.add_child(animal)
	return animal


func update_view(player: Vector3, camera: Vector3, enabled: bool, delta: float) -> void:
	if not enabled:
		hide()
		return
	var distance_sq := player.distance_squared_to(_site)
	if distance_sq > HIDE_DISTANCE * HIDE_DISTANCE:
		hide()
		return
	if _model == null:
		_request_model()
		# El animal aparece de pie en el claro al acercarse desde la senda.
		if not _loading or distance_sq > SHOW_DISTANCE * SHOW_DISTANCE:
			return
		var status := ResourceLoader.load_threaded_get_status(MODEL)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_loading = false
		_failed = status != ResourceLoader.THREAD_LOAD_LOADED or not _install_model(
			ResourceLoader.load_threaded_get(MODEL) as PackedScene)
		if _failed:
			push_warning("Jabalí ambiental: el GLB no contiene el rig y las pistas previstos.")
			return
	if not visible and distance_sq > SHOW_DISTANCE * SHOW_DISTANCE:
		return
	_apply_pose()
	show()
	var shadow_range := 28. if _shadow else 24.
	var shadow := camera.distance_squared_to(global_position) < shadow_range * shadow_range
	if shadow != _shadow:
		_shadow = shadow
		for mesh: MeshInstance3D in _meshes:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var step := clampf(delta,0.,.10)
	_time = fposmod(_time + step, 2. * (IDLE_TIME + _walk_time))
	_idle_clock = fposmod(_idle_clock + step, _animator.get_animation(&"Idle").length)


func _request_model() -> void:
	if _loading or _failed:
		return
	_loading = ResourceLoader.load_threaded_request(MODEL, "PackedScene") == OK
	_failed = not _loading
	if _failed:
		push_warning("Jabalí ambiental: no se pudo cargar " + MODEL)


func _install_model(scene: PackedScene) -> bool:
	if scene == null:
		return false
	var imported := scene.instantiate()
	var animator := imported.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := imported.find_child("Skeleton3D", true, false) as Skeleton3D
	if not imported is Node3D or animator == null or skeleton == null or 			not animator.has_animation(&"Idle") or not animator.has_animation(&"Walk") or 			not is_equal_approx(animator.get_animation(&"Walk").length, WALK_CYCLE):
		imported.free()
		return false
	for names: Array in LEGS:
		var chain := PackedInt32Array()
		for bone_name: StringName in names:
			var index := skeleton.find_bone(bone_name)
			if index < 0:
				imported.free()
				return false
			chain.append(index)
		_chains.append(chain)
	_model = imported
	_animator = animator
	_skeleton = skeleton
	_animator.autoplay = &""
	_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_meshes = _model.find_children("*","MeshInstance3D",true,false)
	for mesh: MeshInstance3D in _meshes:
		mesh.set_meta("no_toon",true)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_model)
	_sample(&"Idle",0.)
	_idle_positions.resize(_skeleton.get_bone_count())
	_idle_rotations.resize(_skeleton.get_bone_count())
	for chain: PackedInt32Array in _chains:
		var toe := _skeleton.get_bone_global_pose(chain[3])
		toe.origin.y = _skeleton.get_bone_global_rest(chain[3]).origin.y + .001
		_neutral_hooves.append(toe)
	_build_contacts()
	return true


func _build_route() -> void:
	_curve.bake_interval = .035
	for i in 5:
		var axis := Vector2.from_angle(PI * .5 + i * PI * .5)
		var p := CENTER + RADII * axis
		var handle := RADII * -axis.orthogonal() * .55228475
		_curve.add_point(Vector3(p.x,0.,p.y), Vector3(-handle.x,0.,-handle.y), Vector3(handle.x,0.,handle.y))
	_half_length = _curve.get_baked_length() * .5
	_moving_time = _half_length / WALK_SPEED + RAMP_TIME
	_walk_time = _moving_time + 2. * SETTLE_TIME
	_site = Vector3(CENTER.x,Land.ground(CENTER.x,CENTER.y),CENTER.y)


func _clear_route(cols) -> bool:
	for distance in range(ceili(_curve.get_baked_length() / .25)):
		var pose := _route_pose(distance * .25)
		var p := pose.origin
		if p.y < 2. or pose.basis.y.y < .976 or Land.raw(p.x,p.z,1) > .22 or Land.raw(p.x,p.z,2) > .20:
			return false
		var xz := Vector2(p.x,p.z)
		if cols.blocked(p.x,p.z,1.,p.y,1.25) or cols.push_boxes_xz(p.x,p.z,1.,p.y,1.25).distance_squared_to(xz) > .000001:
			return false
	return true


func _route_pose(distance: float) -> Transform3D:
	var length := _curve.get_baked_length()
	var p := _curve.sample_baked(fposmod(distance,length), true)
	var before := _curve.sample_baked(fposmod(distance-.12,length), true)
	var after := _curve.sample_baked(fposmod(distance+.12,length), true)
	var along := (after-before).normalized()
	var up := Vector3(
		Land.ground(p.x-.46,p.z)-Land.ground(p.x+.46,p.z), .92,
		Land.ground(p.x,p.z-.46)-Land.ground(p.x,p.z+.46)).normalized()
	var right := up.cross(along).normalized()
	return Transform3D(Basis(right,up,right.cross(up)),Vector3(p.x,Land.ground(p.x,p.z),p.z))


func _walk_distance(time: float) -> float:
	var t := clampf(time - SETTLE_TIME,0.,_moving_time)
	if t < RAMP_TIME:
		return _ramp_distance(t)
	if t > _moving_time - RAMP_TIME:
		return _half_length - _ramp_distance(_moving_time - t)
	return WALK_SPEED * (t - .5 * RAMP_TIME)


func _ramp_distance(time: float) -> float:
	# Integral de smoothstep para igualar la velocidad de la raíz y la transición.
	var u := time / RAMP_TIME
	return WALK_SPEED * RAMP_TIME * u * u * u * (1. - .5 * u)


func _build_contacts() -> void:
	for half in 2:
		for leg in LEGS.size():
			var contacts: Array[Transform3D] = []
			for cycle in range(-1, ceili(_walk_time / WALK_CYCLE) + 2):
				var middle := (cycle + leg * .25 + STANCE * .5) * WALK_CYCLE
				var frame := _route_pose(half * _half_length + _walk_distance(middle))
				var hoof := frame * _neutral_hooves[leg]
				hoof.origin.y = Land.ground(hoof.origin.x,hoof.origin.z) + _neutral_hooves[leg].origin.y
				contacts.append(hoof)
			_contacts.append(contacts)


func _sample(clip: StringName, time: float) -> void:
	_skeleton.reset_bone_poses()
	_animator.play(clip,0.)
	_animator.seek(time,true)


func _apply_pose() -> void:
	var section := IDLE_TIME + _walk_time
	var half := mini(1, floori(_time / section))
	var t := maxf(0.,_time - half * section - IDLE_TIME)
	var elapsed := clampf(t - SETTLE_TIME,0.,_moving_time)
	var weight := smoothstep(0.,RAMP_TIME,minf(elapsed,_moving_time-elapsed))
	var cycle := t / WALK_CYCLE
	global_transform = _route_pose(half * _half_length + _walk_distance(t))
	if weight < 1.:
		_sample(&"Idle",_idle_clock)
	if weight > 0.:
		if weight < 1.:
			for b in _idle_positions.size():
				_idle_positions[b] = _skeleton.get_bone_pose_position(b)
				_idle_rotations[b] = _skeleton.get_bone_pose_rotation(b)
		_sample(&"Walk",fposmod(t,WALK_CYCLE))
		if weight < 1.:
			for b in _idle_positions.size():
				_skeleton.set_bone_pose_position(b,_idle_positions[b].lerp(_skeleton.get_bone_pose_position(b),weight))
				_skeleton.set_bone_pose_rotation(b,_idle_rotations[b].slerp(_skeleton.get_bone_pose_rotation(b),weight))
	var to_rig := _skeleton.global_transform.affine_inverse()
	for leg in LEGS.size():
		_place_hoof(half,leg,cycle,weight,to_rig)


func _place_hoof(half: int, leg: int, cycle: float, weight: float, to_rig: Transform3D) -> void:
	var phase := cycle - leg * .25
	var support := floori(phase)
	var contacts := _contacts[half * LEGS.size() + leg]
	var target: Transform3D = contacts[support + 1]
	var chain := _chains[leg]
	var original := _skeleton.get_bone_global_pose(chain[3])
	var neutral := _neutral_hooves[leg]
	var swing := clampf((phase - support - STANCE) / (1. - STANCE),0.,1.)
	if swing > 0.:
		var next: Transform3D = contacts[support + 2]
		var u := swing * swing * swing * (10. + swing * (-15. + 6. * swing))
		var reach := minf(1.15,target.origin.distance_to(next.origin) / STRIDE)
		target = target.interpolate_with(next,u)
		var lifted := maxf(0., original.origin.y - neutral.origin.y + .001)
		target.origin.y = Land.ground(target.origin.x,target.origin.z) + neutral.origin.y + lifted * reach
		# Conserva la flexión y el pequeño desplazamiento lateral del casco en vuelo.
		var lateral := original.origin.x - neutral.origin.x
		target.origin += target.basis * neutral.basis.inverse().x * lateral * reach
		if weight > 0.:
			target.basis *= Basis(Quaternion.IDENTITY.slerp((neutral.basis.inverse() * original.basis).get_rotation_quaternion(), minf(1.,reach)))
	_solve_leg(chain, original, to_rig * target)


func _solve_leg(chain: PackedInt32Array, toe: Transform3D, target: Transform3D) -> void:
	var upper := _skeleton.get_bone_global_pose(chain[0])
	var lower := _skeleton.get_bone_global_pose(chain[1])
	var ankle := _skeleton.get_bone_global_pose(chain[2])
	var shin := ankle.origin - lower.origin
	var thigh := lower.origin - upper.origin
	var ankle_offset := toe.basis.inverse() * (ankle.origin - toe.origin)
	var ray := target.origin + target.basis * ankle_offset - upper.origin
	var axis := ray.normalized()
	var span := clampf(ray.length(),absf(thigh.length()-shin.length())+.0005,thigh.length()+shin.length()-.0005)
	var along := (span * span + thigh.length_squared() - shin.length_squared()) / (2. * span)
	var old_axis := (ankle.origin - upper.origin).normalized()
	var bend := Quaternion(old_axis,axis) * (thigh - old_axis * thigh.dot(old_axis)).normalized()
	var knee := upper.origin + axis * along + bend * sqrt(maxf(0.,thigh.length_squared() - along * along))
	var wrist := upper.origin + axis * span
	target.origin = wrist - target.basis * ankle_offset
	# Cada articulación gira a partir de su base animada y conserva su longitud.
	_skeleton.set_bone_global_pose(chain[0],Transform3D(Basis(Quaternion(thigh.normalized(),upper.origin.direction_to(knee))) * upper.basis,upper.origin))
	_skeleton.set_bone_global_pose(chain[1],Transform3D(Basis(Quaternion(shin.normalized(),knee.direction_to(wrist))) * lower.basis,knee))
	_skeleton.set_bone_global_pose(chain[2],Transform3D(Basis(Quaternion(ankle.origin.direction_to(toe.origin),wrist.direction_to(target.origin))) * ankle.basis,wrist))
	_skeleton.set_bone_global_pose(chain[3],target)
