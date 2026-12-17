extends SceneTree
## Ejecutar con --script res://tests/test_valley_woodland_crow.gd -- --valle
const Crow := preload("res://landscape/valley_woodland_crow.gd")
const Land := preload("res://landscape/valley_data.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const Hero := preload("res://scripts/sim/player_state.gd")
const APPROACH := Vector2(-139.,151.)
const TURN := Vector2(-158.,150.5)
var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not Land.requested() or not ResourceLoader.exists(Crow.MODEL):
		push_error("Activa --valle e importa el GLB de la corneja.")
		quit(2)
		return
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	game.finish_world(true)
	var valley: Node3D = game.valley_renderer
	var world = game.world
	var vista := valley.get_node_or_null(NodePath(Crow.NAME)) as Node3D
	if OS.get_cmdline_user_args().has("--corneja-verificar-hook"):
		_check(vista != null and _colliders(world).size() == 1,"la escena instala la corneja y un solo tocón")
	if vista == null: vista = Crow.install(valley)
	Crow.register(valley,world)
	if vista == null:
		quit(1)
		return
	_check(Crow.install(valley) == vista and
		valley.find_children(String(Crow.NAME),"Node3D",true,false).size() == 1,"una sola percha tras reinstalar")
	var cols := _colliders(world)
	_check(cols.size() == 1 and world.cols.blocked(Crow.SITE.x,Crow.SITE.y,.35,
		Land.ground(Crow.SITE.x,Crow.SITE.y),1.8),"el núcleo del tocón es sólido sin duplicar colisiones")
	_check(not world.cols.blocked(Crow.SITE.x,Crow.SITE.y,.15,
		vista.global_position.y+Crow.PERCH_HEIGHT+.14,1.8),"paso libre por encima de la percha")

	var stump: MeshInstance3D = vista.get_node("ToconDePino")
	var bark := stump.get_active_material(0) as StandardMaterial3D
	_check(bark != null and bark.albedo_texture != null and bark.normal_enabled and
		bark.normal_texture != null and stump.get_active_material(1) is ShaderMaterial,
		"corteza con textura y testa de madera con vetas")
	var meshes := vista.get_node("CornejaPosada").find_children("*","MeshInstance3D",true,false)
	_check(meshes.size() == 3,"un cuerpo y dos ojos")
	var body: MeshInstance3D
	var ranges_ok := true
	for m: MeshInstance3D in meshes:
		if m.get_aabb().size.y > .30: body = m
		ranges_ok = ranges_ok and is_equal_approx(m.visibility_range_end,Crow.CROW_RANGE) 			and is_equal_approx(m.visibility_range_end_margin,Crow.CROW_MARGIN) and m.has_meta("no_toon")
	_check(ranges_ok and stump.visibility_range_end > Crow.CROW_RANGE,"la corneja se oculta antes que el tocón")
	if body != null:
		var material := body.get_active_material(0) as StandardMaterial3D
		_check(material != null and material.albedo_texture != null and material.normal_enabled and
			material.normal_texture != null and material.roughness > .5,"plumaje con albedo, relieve y rugosidad importados")
		_check(_toe_contact(stump,body),"los dedos de ambos pies tocan la malla de la testa")
	else:
		_check(false,"cuerpo importado")

	var roots := 0
	var embedded := true
	for v: Vector3 in stump.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.y > 0.: continue
		roots += 1
		var p := stump.to_global(v)
		embedded = embedded and p.y < Land.ground(p.x,p.z)-.025
	_check(roots > 0 and embedded,"la base de las raíces queda dentro del relieve")
	_check(Land.raw(Crow.SITE.x,Crow.SITE.y,1) < .04 and
		Land.raw(Crow.VIEWPOINT.x,Crow.VIEWPOINT.y,1) > .30,"tocón fuera del camino y mirador sobre la senda visible")

	game.set_process(false)
	world.P = Hero.new()
	world.P.pos = _point(APPROACH,.065)
	world.input = {"fw":1.,"st":0.,"run":false,"up":false,"down":false,
		"crouch":false,"guard":false,"use":false,"atk":false}
	var walked := _walk(world,TURN) and _walk(world,Crow.VIEWPOINT)
	_check(walked and world.P.on_ground,"llega andando por el sendero real al punto de observación")
	var target := vista.global_position+Vector3.UP*(Crow.PERCH_HEIGHT+.31)
	var eye := _point(Crow.VIEWPOINT,1.70)
	var clear := true
	for i in range(1,19):
		var p := eye.lerp(target,float(i)/20.)
		clear = clear and p.y > Land.ground(p.x,p.z) and not world.cols.blocked(p.x,p.z,.04,p.y,.08)
	_check(clear,"línea de visión por encima del terreno y las colisiones")
	if OS.get_cmdline_user_args().has("--corneja-verificar-mirada"):
		var animator := vista.get_meta("corneja_anim") as AnimationPlayer if vista.has_meta("corneja_anim") else null
		var expect := not OS.get_cmdline_user_args().has("--corneja-mirada-base")
		_check((animator != null) == expect,"opción de mirada conserva la versión inmóvil")
		if animator != null:
			var clip := animator.get_animation(Crow.GAZE)
			_check(clip != null and clip.loop_mode == Animation.LOOP_LINEAR and absf(clip.length-8.4)<.02,"mirada importada, cíclica y de 8.4 segundos")
			game.cam.global_position = eye
			valley._process(0.)
			_check(animator.active and animator.current_animation == Crow.GAZE,"activa la mirada en el punto de observación")
			game.cam.global_position = eye+Vector3(45.,0.,0.)
			valley._process(0.)
			_check(not animator.active,"la mirada no consume animación fuera del alcance")
	print("CORNEJA_QA mirador=", Crow.VIEWPOINT, " percha=",target, " fallos=",failures)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _toe_contact(stump: MeshInstance3D, body: MeshInstance3D) -> bool:
	var faces := stump.mesh.get_faces()
	var contacts := [0,0]
	var largest_gap := 0.
	for vertex: Vector3 in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.y > .0015: continue
		var p := stump.to_local(body.to_global(vertex))
		var cap := -INF
		for i in range(0,faces.size(),3):
			var hit = Geometry3D.segment_intersects_triangle(p+Vector3.UP*.3,p-Vector3.UP*.1,
				faces[i],faces[i+1],faces[i+2])
			if hit != null: cap = maxf(cap,hit.y)
		largest_gap = maxf(largest_gap,absf(p.y-cap))
		contacts[int(vertex.x > 0.)] += 1
	print("CORNEJA_DEDOS por_pie=", contacts, " separacion_m=",largest_gap)
	return contacts[0] > 10 and contacts[1] > 10 and largest_gap < .002


func _colliders(world) -> Array:
	var found := []
	for col: Dictionary in world.cols.near_cols(Crow.SITE.x,Crow.SITE.y):
		if col.t == Crow.TAG: found.append(col)
	return found


func _walk(world, end: Vector2) -> bool:
	var p = world.P
	for step in 550:
		var here := Vector2(p.pos.x,p.pos.z)
		var aim := end-here
		if aim.length() < .27: return true
		p.yaw = atan2(aim.x,aim.y)
		Runner.update_player(world,1./60.,world.T)
		world.events.clear()
		if p.fly or p.swim or p.climb or p.mantle != null or Land.raw(here.x,here.y,1) < .25:
			print("CORNEJA_PASEO poza o fuera del camino en ",here)
			return false
	print("CORNEJA_PASEO bloqueado en ", p.pos, " destino=",end)
	return false


func _point(p: Vector2, dy: float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+dy,p.y)


func _check(ok: bool, message: String) -> void:
	print("CORNEJA_QA ", "OK " if ok else "FALLO ", message)
	if not ok: failures += 1
