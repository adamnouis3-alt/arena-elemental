extends SceneTree

const Land := preload("res://landscape/valley_data.gd")
const Pine := preload("res://landscape/foliage_pine.gd")
const Flora := preload("res://landscape/foliage_placement.gd")
const Wind := preload("res://landscape/foliage_wind.gd")
const Ground := preload("res://landscape/foliage_ground.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const Trail := preload("res://landscape/trail_plan.gd")
const Interact := preload("res://scripts/sim/interact.gd")

var failures := 0
var passed := 0

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	await process_frame
	game.ui.start_game()
	var valley: Node3D = game.valley_renderer
	var flora: Flora = valley.get_node_or_null("VegetacionDelSendero")
	var base := OS.get_cmdline_user_args().has("--flora-base")
	check((flora==null)==base,"el modo base quita solo la nueva vegetación")
	check(game.world.trees.size()==1,"un único árbol recolectable")
	check(valley.trail_dressing!=null and game.ui.started,"sendero y partida nativa activos")
	var pine = valley.pines
	check(pine.close_crown.surface_get_array_index_len(0)==252000,"7.350 acículas y 1.050 ramillas sólidas")
	check(pine.mid_crown.surface_get_array_index_len(0)<pine.close_crown.surface_get_array_index_len(0)*.20,"copa lejana simplificada")
	if flora!=null:
		check(flora.trunks.size()==7,"siete pinos detallados nuevos")
		var forms := {}
		for stand: Dictionary in flora.stands:
			var meshes: Dictionary = pine.form_meshes(stand.form)
			var near_crown: Mesh = stand.near_crown.mesh
			var mid_crown: Mesh = stand.mid_crown.mesh
			forms[stand.form] = near_crown.get_aabb()
			check(near_crown==meshes.near_crown and mid_crown==meshes.mid_crown,"mallas de copa compartidas por forma")
			check(mid_crown.surface_get_array_index_len(0)<near_crown.surface_get_array_index_len(0)*.20,"presupuesto por forma")
			check_contact(stand.contact)
		if check(forms.size()==3,"tres siluetas de copa"):
			check(forms[Pine.Form.VIEJO].size.x>forms[Pine.Form.ORIGINAL].size.x*1.40,"copa vieja ensanchada")
			check(forms[Pine.Form.JOVEN].size.x<forms[Pine.Form.ORIGINAL].size.x*.85,"copa joven estrecha")
			check(forms[Pine.Form.JOVEN].get_center().x>forms[Pine.Form.ORIGINAL].get_center().x+.7,"copa joven inclinada")
		for pose: Transform3D in flora.trunks:
			var p := pose.origin
			var ground := Land.ground(p.x,p.z)
			var aligned := false
			for col: Dictionary in game.world.cols.near_cols(p.x,p.z):
				if is_equal_approx(col.x,p.x) and is_equal_approx(col.z,p.z):
					aligned = is_equal_approx(col.g,ground) and col.r<.5
			check(aligned and Land.raw(p.x,p.z,1)<.016,"colisión centrada al pie y fuera de la senda")
		check_understory(flora)
		check_live_wind(game,valley,flora)
		check_tree_lod(game,flora)

	var tree: Dictionary = game.world.trees[0]
	var contact: Node3D = valley.get_node("PieDelPino")
	check_contact(contact)
	Interact.deplete(game.world,"tree",0)
	valley.sync_gatherables(game.world)
	valley.force_tree_lod(true)
	check(tree.col.off and not valley.tuned_canopy.is_visible_in_tree() and not valley.tree_mid.visible and not contact.visible,"tala oculta los dos niveles, raíces y hojarasca")
	Interact.update(game.world,float(Interact.RESP["tree"])+1.)
	valley.sync_gatherables(game.world)
	check(not tree.col.off and valley.tree_mid.visible and contact.visible,"rebrote restituye copa, pie y colisión")
	if DisplayServer.get_name()!="headless":
		if flora!=null: await check_gpu_wind()
		await capture(game)
	print("FLOOR1_FLORA_QA aprobadas=",passed," fallos=",failures)
	quit(0 if failures==0 else 1)


func check_understory(flora: Flora) -> void:
	var shoulder_sites := [Vector2(-82,157),Vector2(-134,152),Vector2(-219,139),Vector2(-304,83)]
	var shoulder_counts := [0,0,0,0]
	var clear := true
	var grounded := true
	var scoped := true
	var meshes := {}
	var view_batches := [0,0,0,0]
	var view_triangles := [0,0,0,0]
	var plan := flora.plan_understory(flora.get_parent())
	for batch in flora.batches:
		var multimesh := batch.multimesh
		var kind: int = batch.get_meta("planta")
		var cell := Vector2i(floori(batch.position.x/Flora.SECTOR),floori(batch.position.z/Flora.SECTOR))
		var poses: Array[Transform3D] = plan[cell][kind]
		meshes[kind] = multimesh.mesh
		scoped = scoped and batch.visibility_range_end>0. and batch.visibility_range_end<=90.
		scoped = scoped and multimesh.custom_aabb.size.x<30. and multimesh.custom_aabb.size.z<30.
		scoped = scoped and poses.size()==multimesh.instance_count
		for site in range(shoulder_sites.size()):
			if Vector2(batch.position.x,batch.position.z).distance_to(shoulder_sites[site])<batch.visibility_range_end+8.:
				view_batches[site] += 1
				view_triangles[site] += poses.size()*multimesh.mesh.surface_get_array_len(0)/3
		for pose in poses:
			var p := flora.to_global(pose.origin)
			var xz := Vector2(p.x,p.z)
			grounded = grounded and absf(p.y-Land.ground(p.x,p.z)+.045)<.002
			clear = clear and Land.raw(p.x,p.z,1)<=.016 and xz.distance_to(Trail.PACK)>=32.
			clear = clear and xz.distance_to(Vector2(-34.,-324.))>=17.
			clear = clear and (absf(p.x-Land.START.x)>=7.5 or p.z<=251. or p.z>=343.)
			if Land.ravine_polished(): clear = clear and Ravine.distance_to_tread(xz)>=3.1
			for site in range(shoulder_sites.size()):
				if xz.distance_squared_to(shoulder_sites[site])<196.: shoulder_counts[site]+=1
	check(grounded and clear,"pies asentados y senda, vado, claro y poza libres")
	check(scoped and flora.batches.size()<580,"instancias reutilizadas con límites por sector y distancia")
	check(view_batches.max()<=100 and view_triangles.max()<=90000,"presupuesto local de sectores y triángulos")
	check(meshes.size()==5 and flora.plant_counts[Flora.Plant.JUNCO]>80,"cinco siluetas, juncos en la ribera")
	check(shoulder_counts.min()>=24,"densidad local en los cuatro tramos de senda: "+str(shoulder_counts))
	print("FLOOR1_FLORA_HOMBROS ",shoulder_counts," sectores=",view_batches," triangulos=",view_triangles)


func check_live_wind(game: Node3D, valley: Node3D, flora: Flora) -> void:
	var p = game.world.P
	var previous: Vector3 = p.pos
	p.pos = Vector3(-91.,Land.ground(-91.,160.),160.)
	p.on_ground = true
	valley._process(.02)
	var wind := flora.wind
	check(wind.enabled!=OS.get_cmdline_user_args().has("--flora-sin-viento"),"comparación de viento en la partida")
	var near := wind.pressure[0]
	check(Vector3(near.x,near.y,near.z).is_equal_approx(p.pos) and near.w==1.,"la huella sigue al jugador de la simulación")
	var heading := wind.direction
	p.on_ground = false
	valley._process(.14)
	check(wind.pressure[0].w==0. and wind.pressure[1].w>0. and wind.pressure[1].w<1.,"sin nueva huella en el aire, la anterior se recupera")
	valley._process(Wind.RECOVERY)
	check(wind.pressure_bounds==Vector4.ZERO and not heading.is_equal_approx(wind.direction),"recuperación completa y cambio de dirección")
	p.pos = previous
	p.on_ground = true


func check_tree_lod(game: Node3D, flora: Flora) -> void:
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.make_current()
	var stand: Dictionary = flora.stands[0]
	var center := flora.to_global(stand.center)
	camera.global_position = center + Vector3(0.,0.,30.)
	flora.update_lod()
	check(stand.close.visible and not stand.mid.visible,"copa y madera cercanas activas a 30 m")
	camera.global_position = center + Vector3(0.,0.,55.)
	flora.update_lod()
	check(stand.close.visible,"histéresis antes del cambio al alejarse")
	camera.global_position = center + Vector3(0.,0.,63.)
	flora.update_lod()
	check(not stand.close.visible and stand.mid.visible,"solo se dibuja la forma ligera a 63 m")
	camera.free()
	game.cam.make_current()


func check_gpu_wind() -> void:
	var panel := SubViewport.new()
	panel.size = Vector2i(640,160)
	panel.own_world_3d = true
	panel.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(panel)
	var world_env := WorldEnvironment.new()
	world_env.environment = Environment.new()
	world_env.environment.background_mode = Environment.BG_COLOR
	world_env.environment.background_color = Color.BLACK
	world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.environment.ambient_light_color = Color.WHITE
	panel.add_child(world_env)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.
	panel.add_child(camera)
	camera.position = Vector3(2.,.5,7.)
	camera.make_current()
	var wind := Wind.new()
	var material := wind.material(.98)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = Ground.grass()
	multimesh.instance_count = 2
	multimesh.set_instance_transform(0,Transform3D.IDENTITY)
	multimesh.set_instance_transform(1,Transform3D(Basis.IDENTITY,Vector3(4.,0.,0.)))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multimesh
	batch.material_override = material
	panel.add_child(batch)
	var left := Rect2i(89,40,142,86)
	var right := Rect2i(409,40,142,86)
	var feet := Rect2i(89,119,142,7)
	wind.enabled = false
	wind.advance(0.,Vector3.ZERO,false)
	var still := await rendered(panel)
	wind.advance(.04,Vector3(-.55,0.,0.),true)
	var pushed := await rendered(panel)
	var moved := pixels_changed(still,pushed,left)
	check(moved>40 and pixels_changed(still,pushed,right)==0,"la GPU dobla solo el manojo dentro de 1.35 m")
	check(pixels_changed(still,pushed,feet)<=2,"los pies de la hierba se quedan anclados")
	wind.advance(Wind.RECOVERY+.01,Vector3(-.55,0.,0.),false)
	var recovered := await rendered(panel)
	check(pixels_changed(still,recovered,left)==0,"la GPU vuelve a la silueta inicial tras desaparecer la huella")
	wind.enabled = true
	wind.advance(.0,Vector3.ZERO,false)
	var gust_a := await rendered(panel)
	wind.advance(1.8,Vector3.ZERO,false)
	var gust_b := await rendered(panel)
	check(pixels_changed(gust_a,gust_b,left)>25,"la ráfaga cambia la silueta con el tiempo")
	var west := gust_a.get_region(left)
	var east := gust_a.get_region(right)
	check(pixels_changed(west,east,Rect2i(Vector2i.ZERO,left.size))>22,"en el mismo instante la ráfaga difiere según la posición mundial")
	print("FLOOR1_FLORA_GPU pixeles_empuje=",moved)
	panel.queue_free()


func rendered(panel: SubViewport) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return panel.get_texture().get_image()


func pixels_changed(a: Image, b: Image, patch: Rect2i) -> int:
	var total := 0
	for y in range(patch.position.y,patch.end.y):
		for x in range(patch.position.x,patch.end.x):
			if absf(a.get_pixel(x,y).g-b.get_pixel(x,y).g)>.035: total+=1
	return total


func check_contact(contact: Node3D) -> void:
	var roots: MeshInstance3D = contact.get_node("Raices_encajadas")
	var mesh := roots.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = mesh[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var row := Pine.ROOT_SIDES*6
	var stride := row*Pine.ROOT_STEPS
	check(indices.size()==4*stride,"tres contrafuertes y una bifurcación")
	var fits := true
	for start in range(0,indices.size(),stride):
		var exposed := false
		for step in range(Pine.ROOT_STEPS):
			var i := start+step*row
			var center := indices[i+3*Pine.ROOT_SIDES]
			exposed = exposed or (ground_gap(roots,vertices[center])>.035 and normals[center].y>0.)
			for edge in [i,i+2,i+row-3,i+row-2]:
				fits = fits and ground_gap(roots,vertices[indices[edge]])<-.07
			if step==Pine.ROOT_STEPS-1:
				for j in range(row):
					fits = fits and ground_gap(roots,vertices[indices[i+j]])<-.07
		fits = fits and exposed
	check(fits,"flancos y puntas enterrados con crestas visibles")
	var litter: MeshInstance3D = contact.get_node("Hojarasca")
	var needles: PackedVector3Array = litter.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var follows_ground := not needles.is_empty()
	for point in needles:
		var gap := ground_gap(litter,point)
		follows_ground = follows_ground and gap>.005 and gap<.025
	check(follows_ground,"acículas a ras de las caras del suelo")


func ground_gap(geo: Node3D, vertex: Vector3) -> float:
	var point := geo.to_global(vertex)
	return point.y-Land.ground(point.x,point.z)


func check(ok: bool, label: String) -> bool:
	if ok: passed+=1
	else:
		failures+=1
		push_error(label)
	return ok


func capture(game: Node3D) -> void:
	var scout := Camera3D.new()
	game.add_child(scout)
	scout.far=1950.
	scout.fov=65.
	scout.make_current()
	game._apply_valley_light(0)
	var valley: Node3D = game.valley_renderer
	valley.set_process(false)
	if valley.flora!=null:
		valley.flora.wind.clock = 2.
		valley.flora.wind.history.clear()
		valley.flora.wind.advance(0.,Vector3.ZERO,false)
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var mature: Vector3 = game.valley_renderer.tree_origin
	var foot := Vector2(mature.x,mature.z)
	var views := [
		["Pinos-del-vado",Vector2(10,330),Vector2(-20,337),2.1,5.],
		["Senda-del-pinar",Vector2(-118,157),Vector2(-112,181),2.15,4.1],
		["Pie-del-pino",Vector2(-129,171),Vector2(-132,176),1.7,.60],
		["Pie-del-pino-recolectable",foot+Vector2(2.8,-2.6),foot,1.3,.38],
		["Pinar-y-claro",Vector2(-252,109),Vector2(-302,91),2.8,3.2],
		["Mirador-alto",Vector2(-71,-405),Vector2(-116,-372),2.4,2.],
	]
	var suffix := "-base" if OS.get_cmdline_user_args().has("--flora-base") else "-flora"
	if OS.get_cmdline_user_args().has("--flora-sin-viento"): suffix += "-sin-viento"
	for view in views:
		scout.look_at_from_position(at(view[1],view[3]),at(view[2],view[4]))
		valley.update_tree_lod()
		if valley.flora!=null: valley.flora.update_lod()
		for i in range(12): await process_frame
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("user://"+view[0]+suffix+".jpg")
		var image := root.get_texture().get_image()
		if image==null or image.is_empty():
			check(false,"sin imagen en "+view[0])
			continue
		var result := image.save_jpg(path,.94)
		check(result==OK,"no se pudo guardar "+view[0])
		print("FLOOR1_FLORA_CAPTURE ",result," ",path)


func at(p: Vector2, dy: float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+dy,p.y)
