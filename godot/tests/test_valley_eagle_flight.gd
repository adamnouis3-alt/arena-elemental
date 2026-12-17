extends SceneTree
# Normal main scene; the same renderer bridge and real player position drive the bird.
const Flight:=preload("res://landscape/valley_eagle_flight.gd")
const Shelter:=preload("res://landscape/valley_trail_shelter.gd")
const Land:=preload("res://landscape/valley_data.gd")
const FEET:=.002
const DT:=1./60.
var fails:=0
var checks:=0

func _initialize()->void:
	call_deferred("_test")

func _test()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	game.finish_world(true)
	game.set_process(false)
	var valley:Node3D=game.valley_renderer
	valley.set_process(false)
	var shelter:=valley.get_node_or_null(NodePath(Shelter.ROOT_NAME)) as Node3D
	var world=game.world
	_check(shelter!=null and shelter.has_meta("eagle"),"normal scene owns the existing eagle perch")
	if shelter==null or not shelter.has_meta("eagle"):
		_done(game)
		return
	var ground_bird:=shelter.get_node("PerchaDeLaUmbria/AguilaRealPosada") as Node3D
	var flight:=shelter.get_meta("bird_flight",null) as Flight if shelter.has_meta("bird_flight") else null
	if OS.get_cmdline_user_args().has(Flight.BASE_FLAG):
		_check(flight==null and ground_bird.visible,"rollback preserves perched eagle and no controller")
		_done(game)
		return
	_check(flight!=null and flight in valley.bird_flights,"actual renderer bridge owns flight")
	if flight==null:
		_done(game)
		return
	var origin:=flight.camera_target()
	var min_ground:=INF
	var envelope:=INF
	var clear:=true
	var roof:AABB=shelter.get_meta("bounds")
	var max_step:=0.
	var old:=origin
	for i in range(1,501):
		var t:=float(i)*Flight.DURATION/500.
		var q:=flight.route_point(t)
		var is_near:=t<1. or t>Flight.DURATION-1.
		var local:=shelter.to_local(q)
		var margin:=.65 if is_near else 1.15
		var distance:=q.y-maxf(0.,Land.ground(q.x,q.z))
		var roof_safe:=not roof.grow(margin).has_point(local)
		min_ground=minf(min_ground,distance)
		envelope=minf(envelope,q.y-1.10-maxf(0.,Land.ground(q.x,q.z)))
		var collision:bool=world.cols.blocked(q.x,q.z,.23,q.y-.56,.92) if not is_near else false
		clear=clear and roof_safe and not collision
		max_step=maxf(max_step,old.distance_to(q))
		old=q
	print("EAGLE_ROUTE ground_center_min=",min_ground," wing_margin_min=",envelope," max_delta_m=",max_step," roof_and_colliders=",clear)
	_check(flight.route_point(Flight.DURATION).distance_to(origin)<.0002 and min_ground>1.8 and max_step<.90,"continuous route returns to exact perch and clears terrain")
	_check(clear and envelope>.74,"real roof / collision / deployed wing clearance")
	var forward:=shelter.get_meta("eagle").camera as Vector3
	world.playing=false
	world.P.pos=forward-Vector3.UP*1.67
	for i in 150:valley._advance_bird_flights(DT)
	_check(flight.phase<0. and ground_bird.visible,"menu state cannot trigger flight")
	game.ui.start_game()
	world.playing=true
	world.P.pos=origin+Vector3(32.,-2.,0.)
	for i in 150:valley._advance_bird_flights(DT)
	_check(flight.phase<0. and flight.rig==null,"far player does not trigger or allocate the rig")
	world.P.pos=forward-Vector3.UP*1.67
	for i in 66:valley._advance_bird_flights(DT)
	_check(flight.phase<0. and ground_bird.visible,"normal approach holds visible perched pose")
	for i in 44:valley._advance_bird_flights(DT)
	_check(flight.phase>0. and not ground_bird.visible and flight.visible,"real approach triggers exactly one moving eagle")
	if flight.rig==null:
		_done(game)
		return
	var sk:=flight.rig
	_check(sk.get_bone_count()==7 and flight.feather_mesh.skin!=null and flight.feather_mesh.skin.get_bind_count()==7,"both wings have shoulder, elbow and wrist skin binds")
	_check(_body_morph_valid(ground_bird,flight),"preserved parked mesh, positive ankle tuck and restrained rear-feather compression")
	var motion:=0.
	var tucked:=false
	var extended:=false
	var prior:=sk.get_bone_pose_rotation(1)
	var gliding:=false
	var bank_max:=0.
	var reach:=0.
	for i in 1540:
		valley._advance_bird_flights(DT)
		if flight.phase<0.:break
		var r:=sk.get_bone_pose_rotation(1)
		if flight.phase<3.:motion+=prior.angle_to(r)
		prior=r
		if flight.phase>6. and flight.phase<8.:
			gliding=gliding or flight.feather_mesh.visible
			tucked=tucked or (flight.body_morphs.size()==2 and flight.body_morphs[0].get_blend_shape_value(0)>.995)
		if flight.phase>24.5 and flight.body_morphs.size()==2:
			extended=extended or flight.body_morphs[0].get_blend_shape_value(0)<.005
		bank_max=maxf(bank_max,absf(flight.global_basis.x.y))
		reach=maxf(reach,flight.camera_target().distance_to(origin))
	print("EAGLE_KINEMATICS stroke_rad=",motion," bank_sin=",bank_max," reach=",reach)
	_check(motion>8. and gliding and bank_max>.12 and reach>50.,"repeated wing strokes, spread glide and real bank on a >50 m course")
	_check(tucked and extended,"talons visibly tuck in cruise and restore before contact")
	_check(flight.phase<0. and ground_bird.visible and flight.landed_count==1 and flight.camera_target().distance_to(origin)<.0001,"returns to live perch without leaving a duplicate")
	for i in 150:valley._advance_bird_flights(DT)
	_check(flight.launched_count==1,"one flyby per approach, no immediate repeated launch")
	world.P.pos=origin+Vector3(24.,-2.,0.)
	valley._advance_bird_flights(DT)
	world.P.pos=forward-Vector3.UP*1.67
	for i in 110:valley._advance_bird_flights(DT)
	_check(flight.launched_count==2,"leaving and returning rearms the encounter")
	_done(game)

func _body_morph_valid(ground_bird:Node3D,flight:Flight)->bool:
	if flight.body_morphs.size()!=2:return false
	for m:MeshInstance3D in ground_bird.find_children("*","MeshInstance3D",true,false):
		if (m.mesh as ArrayMesh).get_blend_shape_count()!=0:return false
	var ankle:=0.
	var wing:=0.
	for m in flight.body_morphs:
		var mesh:=m.mesh as ArrayMesh
		if mesh==null or mesh.get_blend_shape_count()!=1:return false
		for i in mesh.get_surface_count():
			var base:PackedVector3Array=mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var change:PackedVector3Array=mesh.surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_VERTEX]
			if base.size()!=change.size():return false
			for j in base.size():
				var drop:=(change[j]-base[j]).rotated(Vector3.RIGHT,.96)
				if String(m.name).to_lower().contains("garras"):
					if base[j].y<.025 and base[j].z>.085:ankle=maxf(ankle,drop.y)
				elif base[j].z<-.41:
					wing=maxf(wing,-drop.y)
	print("EAGLE_BODY_MORPH ankle_lift_m=",ankle," tucked_feather_profile_m=",wing)
	return ankle>.12 and wing>.10

func _done(game:Node3D)->void:
	print("EAGLE_FLIGHT_RESULT checks=",checks," failed=",fails)
	game.queue_free()
	await process_frame
	quit(1 if fails>0 else 0)

func _check(ok:bool,label:String)->void:
	print("EAGLE_FLIGHT ","OK " if ok else "FAIL ",label)
	checks+=1
	if not ok:fails+=1
