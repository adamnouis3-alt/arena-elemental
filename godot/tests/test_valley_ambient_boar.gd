extends SceneTree
## Ejecutar con --valle. --jabali-verificar-hook exige el montaje desde main.
const Boar := preload("res://landscape/valley_ambient_boar.gd")
const Land := preload("res://landscape/valley_data.gd")
const Forest := preload("res://landscape/forest_plan.gd")
const Hero := preload("res://scripts/sim/player_state.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const APPROACH := [Vector2(-183.,145.),Vector2(-193.,142.),Vector2(-201.,140.),Boar.VIEWPOINT]
const FPS := 60.

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not Land.requested():
		push_error("Usa --valle para probar el hábitat.")
		quit(2)
		return
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	game.finish_world(true)
	game.set_process(false)
	var args := OS.get_cmdline_user_args()
	var hooked := game.get_node_or_null(NodePath(Boar.HABITAT_NAME)) as Boar
	var world = game.world
	var entities: Array = world.ents.duplicate()
	if args.has(Boar.BASE_FLAG):
		_check(hooked == null and Boar.install(game) == null, "rollback sin nodo ni aparición")
	else:
		var require_hook := args.has("--jabali-verificar-hook")
		if require_hook:
			_check(hooked != null, "hook de inicio de Planta 1")
		var boar := Boar.install(game) as Boar
		_check(boar != null, "se instala en un recorrido transitable")
		if boar != null:
			await _check_encounter(game, boar)
			if require_hook and boar._model != null:
				_check_view_hook(game,boar)
			if args.has("--jabali-capturas") and boar._model != null:
				await _capture(game,boar)
	_check(world.ents == entities, "identidad y cantidad de animales de simulación intactas")
	game.queue_free()
	await process_frame
	print("JABALI_QA fallos=", _failures.size())
	quit(1 if not _failures.is_empty() else 0)


func _check_encounter(game: Node3D, boar: Boar) -> void:
	var world = game.world
	_check(Boar.install(game) == boar, "un solo ejemplar con instalación repetida")
	_check(boar._model == null and not boar.visible, "montaje inicial sin cargar mallas")
	boar.update_view(world.P.pos,world.P.pos,true,1.)
	_check(boar._model == null and not boar._loading, "sin carga en el vado")
	_check(Forest.cover(Boar.CENTER) > .55 and Land.raw(Boar.VIEWPOINT.x,Boar.VIEWPOINT.y,1) > .40, "borde boscoso cercano al sendero principal")
	var herd := INF
	var hazard := INF
	for e: Dictionary in world.ents:
		var at: Vector3 = e.pos
		var distance := Boar.CENTER.distance_to(Vector2(at.x,at.z)) - Boar.RADII.x
		if e.kind in ["lobo","oso"]:
			hazard = minf(hazard,distance)
		if e.kind in ["ciervo","caballo"]:
			herd = minf(herd,distance)
	_check(herd > 53. and hazard > 70., "separación de rebaños y depredadores")
	_check(_approach(world), "llegada a pie por el sendero con los controles reales")

	var viewer := _point(Boar.VIEWPOINT,.03)
	var eye := viewer + Vector3.UP * 1.67
	for attempt in 240:
		boar.update_view(viewer,eye,true,0.)
		if boar.visible:
			break
		await process_frame
	_check(boar.visible and boar._model != null, "el rig nativo aparece al acercarse")
	if boar._model == null:
		return
	_check(boar._meshes.size() == 3 and boar._skeleton.get_bone_count() == 30, "tres mallas y treinta huesos importados")
	_check(boar.find_children("*","CollisionObject3D",true,false).is_empty(), "sin cuerpos, áreas de combate ni colisiones físicas")
	var triangles := 0
	for mesh: MeshInstance3D in boar._meshes:
		_check(mesh.skin != null and mesh.skin.get_bind_count() == 30 and mesh.has_meta("no_toon"),
			"piel del GLB, sombreado del valle y exención del contorno")
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as StandardMaterial3D
			_check(material != null and material.albedo_texture != null and mesh.material_override == null,
				"material estándar y textura originales")
			var arrays := mesh.mesh.surface_get_arrays(i)
			@warning_ignore("integer_division")
			triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
	_check(triangles == 24548, "geometría exacta de la entrega")
	var body := boar._model.find_child("BoarBody",true,false) as MeshInstance3D
	var body_bounds := body.get_aabb()
	var coat := body.get_active_material(0) as StandardMaterial3D
	_check(boar._model.scale.is_equal_approx(Vector3.ONE) and
		absf(body_bounds.size.y-1.18) < .02 and absf(body_bounds.size.z-1.72) < .02, "escala 1:1 de 1.18 × 1.72 m")
	_check(coat.normal_enabled and coat.normal_texture != null and not coat.vertex_color_use_as_albedo,
		"relieve importado y color de la textura sin doble multiplicación")
	_check(game.sun.light_energy > 0. and game.sun.shadow_enabled and
		body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and
		boar.find_children("*","Light3D",true,false).is_empty(),"luz y sombras del valle compartidas")
	_measure_motion(world,boar,body,eye)
	print("JABALI_SITIO rebaño_m=",herd," depredador_m=",hazard," mirador=",viewer)
	var time := boar._time
	var far := viewer + Vector3(80.,0.,0.)
	boar.update_view(far,far,true,1.)
	_check(not boar.visible and boar._time == time, "oculto y sin evaluar animación fuera de alcance")
	var margin := boar._site + Vector3(36.,0.,0.)
	boar.update_view(margin,margin,true,1.)
	_check(not boar.visible and boar._time == time, "histéresis en el regreso")
	boar.update_view(viewer,eye,true,0.)
	_check(boar.visible, "vuelve a activarse al acercarse")
	boar.update_view(margin,margin,true,0.)
	_check(boar.visible and body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "histéresis visible y sin sombra lejana")
	boar.update_view(viewer,eye,false,1.)
	_check(not boar.visible and boar._time == time, "desactivado en menús e interiores")


func _check_view_hook(game: Node3D, boar: Boar) -> void:
	game.ui.start_game()
	game.world.P.pos = _point(Boar.VIEWPOINT,.03)
	var time := boar._time
	game._process(1. / FPS)
	_check(boar.visible and boar._time > time,"el bucle real actualiza el encuentro")
	game.ui.started = false
	game._process(1. / FPS)
	_check(not boar.visible,"el bucle real lo oculta en el menú")


func _capture(game: Node3D, boar: Boar) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false,"las capturas necesitan un renderizador con pantalla")
		return
	game.hud.hide()
	game.hero.hide()
	var viewer := _point(Boar.VIEWPOINT,.03)
	boar._time = 1.8
	for shot in 2:
		game._apply_valley_light(shot)
		if shot == 1:
			boar._time = Boar.IDLE_TIME + Boar.SETTLE_TIME + boar._moving_time * .24
		var camera := viewer + Vector3.UP * 1.67
		if shot == 1:
			camera = _point(Vector2(-202.,135.),1.42)
		boar.update_view(viewer,camera,true,0.)
		game.cam.look_at_from_position(camera,boar.position+Vector3.UP*.67)
		game.cam.far = 1500.
		game.cam.fov = 60.
		game.valley_renderer.update_tree_lod()
		for frame in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "user://jabali-planta-uno-%d.png" % shot
		_check(root.get_texture().get_image().save_png(path) == OK,ProjectSettings.globalize_path(path))


func _measure_motion(world, boar: Boar, body: MeshInstance3D, eye: Vector3) -> void:
	var samples := _sole_vertices(body)
	var bones := PackedInt32Array()
	for bind in body.skin.get_bind_count():
		bones.append(boar._skeleton.find_bone(body.skin.get_bind_name(bind)))
	var anchors := [null,null,null,null]
	var previous_feet := [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
	var previous_position := Vector3.ZERO
	var previous_forward := Vector3.ZERO
	var step_length_error := 0.
	var yaw_step := 0.
	var foot_step := 0.
	var walked := 0.
	var stance_drift := 0.
	var sole_low := INF
	var support_high := -INF
	var swing_high := 0.
	var minimum_support := 4
	var poses_visible := 0
	var max_grade := 0.
	var minimum_ground := INF
	var facing := 1.
	var authored_walk := true
	var authored_idle := true
	var idle_travel := 0.
	var breathing := Vector2(INF, -INF)
	var pelvis := boar._skeleton.find_bone(&"pelvis")
	var section := boar._walk_time + Boar.IDLE_TIME
	var dt := 1. / FPS
	for frame in range(ceili(2. * section * FPS) + 1):
		boar._time = fposmod(frame * dt,2. * section)
		boar._idle_clock = fposmod(frame * dt,3.)
		boar._apply_pose()
		var time := maxf(0.,fposmod(boar._time,section)-Boar.IDLE_TIME)
		var ramp := time - Boar.SETTLE_TIME
		var xf := boar.global_transform
		var p := xf.origin
		var forward := xf.basis.z
		minimum_ground = minf(minimum_ground,p.y)
		max_grade = maxf(max_grade,Vector2(xf.basis.y.x,xf.basis.y.z).length() / xf.basis.y.y)
		if frame > 0:
			var move := Vector3(p.x-previous_position.x,0.,p.z-previous_position.z)
			walked += move.length()
			yaw_step = maxf(yaw_step,rad_to_deg(previous_forward.angle_to(forward)))
			if ramp > Boar.RAMP_TIME+.05 and ramp < boar._moving_time-Boar.RAMP_TIME-.05:
				step_length_error = maxf(step_length_error,absf(move.length()/dt-Boar.WALK_SPEED))
				facing = minf(facing,move.normalized().dot(Vector3(forward.x,0.,forward.z).normalized()))
				authored_walk = authored_walk and boar._animator.current_animation == &"Walk" and +					absf(boar._animator.current_animation_position-fposmod(time,Boar.WALK_CYCLE)) < .0001
			if time == 0.:
				idle_travel += move.length()
		if time == 0.:
			authored_idle = authored_idle and boar._animator.current_animation == &"Idle"
			var y := boar._skeleton.get_bone_global_pose(pelvis).origin.y
			breathing = Vector2(minf(breathing.x,y),maxf(breathing.y,y))
		if frame % 30 == 0 and _line_of_sight(world,eye,p+Vector3.UP*.69):
			poses_visible += 1
		previous_position = p
		previous_forward = forward
		var skinning: Array[Transform3D] = []
		for bind in bones.size():
			skinning.append(boar._skeleton.global_transform * boar._skeleton.get_bone_global_pose(bones[bind]) * body.skin.get_bind_pose(bind))
		var planted := 0
		for leg in samples.size():
			var phase := fposmod(time / Boar.WALK_CYCLE - leg * .25,1.)
			var support := time == 0. or phase < Boar.STANCE
			var lowest := INF
			var center := Vector3.ZERO
			for sample: Array in samples[leg]:
				var point := Vector3.ZERO
				for w in 4:
					if sample[2][w] > .000001:
						point += (skinning[sample[1][w]] * sample[0]) * sample[2][w]
				center += point
				lowest = minf(lowest,point.y-Land.ground(point.x,point.z))
			center /= samples[leg].size()
			if frame > 0:
				foot_step = maxf(foot_step,center.distance_to(previous_feet[leg]))
			previous_feet[leg] = center
			sole_low = minf(sole_low,lowest)
			if support:
				planted += 1
				support_high = maxf(support_high,lowest)
				if anchors[leg] == null:
					anchors[leg] = center
				stance_drift = maxf(stance_drift,center.distance_to(anchors[leg]))
			else:
				anchors[leg] = null
				swing_high = maxf(swing_high,lowest)
		minimum_support = mini(minimum_support,planted)
	print("JABALI_MARCHA metros=",walked," error_mps=",step_length_error," rumbo_dot=",facing,
		" giro_grados_frame=",yaw_step," paso_casco_m=",foot_step," pendiente=",max_grade,
		" suelo_min_m=",minimum_ground," deriva_m=",stance_drift," penetración_m=",sole_low,
		" apoyo_máx_m=",support_high," despegue_m=",swing_high," apoyos_mín=",minimum_support,
		" vistas_despejadas=",poses_visible)
	_check(authored_walk and walked > 12. and step_length_error < .015 and facing > .992,
		"Walk nativo a 1× con ruta métrica y +Z alineado a 0.433 m/s")
	_check(authored_idle and idle_travel < .002 and breathing.y-breathing.x > .004,
		"Idle nativo con respiración y raíz quieta en las dos paradas")
	_check(yaw_step < 1. and foot_step < .060, "giro y transiciones sin saltos")
	_check(max_grade > .06 and max_grade < .20 and minimum_ground > 10., "prueba en pendiente suave y seca")
	_check(stance_drift < .014 and sole_low > -.009 and support_high < .013 and
		swing_high > .060 and minimum_support >= 2, "pisada fijada, holgura y transferencia de peso")
	_check(poses_visible >= floori(section * 3.4), "visión desde la senda durante la mayor parte del ciclo")


func _sole_vertices(body: MeshInstance3D) -> Array:
	var groups := [[],[],[],[]]
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for i in vertices.size():
			var p := vertices[i]
			if p.y > .005:
				continue
			var leg := (0 if p.z > 0. else 3) if p.x > 0. else (2 if p.z > 0. else 1)
			groups[leg].append([p,binds.slice(i*4,i*4+4),weights.slice(i*4,i*4+4)])
	for group: Array in groups:
		_check(group.size() >= 3,"muestras de la suela en las cuatro patas")
	return groups


func _line_of_sight(world, eye: Vector3, target: Vector3) -> bool:
	for i in range(1,38):
		var p := eye.lerp(target,i / 38.)
		if p.y < Land.ground(p.x,p.z)+.04 or world.cols.blocked(p.x,p.z,.06,p.y,.10):
			return false
	return true


func _approach(world) -> bool:
	world.P = Hero.new()
	world.P.pos = _point(APPROACH[0],.04)
	world.input = {"fw":1.,"st":0.,"run":false,"up":false,"down":false,
		"crouch":false,"guard":false,"use":false,"atk":false}
	for target: Vector2 in APPROACH.slice(1):
		var reached := false
		for tick in 600:
			var at := Vector2(world.P.pos.x,world.P.pos.z)
			var heading := target-at
			if heading.length() < .34:
				reached = true
				break
			world.P.yaw = atan2(heading.x,heading.y)
			Runner.update_player(world,1. / FPS,world.T)
			world.events.clear()
			if world.P.fly or world.P.swim or world.P.climb or world.P.mantle != null:
				return false
		if not reached:
			return false
	return world.P.on_ground


func _point(p: Vector2, padding: float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+padding,p.y)


func _check(ok: bool, message: String) -> void:
	print("JABALI_QA ", "OK " if ok else "FALLO ",message)
	if not ok:
		_failures.append(message)
