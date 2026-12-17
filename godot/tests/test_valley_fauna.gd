extends SceneTree
const Land:=preload("res://landscape/valley_data.gd")
const Fauna:=preload("res://landscape/valley_fauna.gd")
const Mobs:=preload("res://scripts/sim/mobs.gd")
const Wildlife:=preload("res://scripts/sim/wildlife.gd")
const Dungeons:=preload("res://scripts/world/dungeons.gd")
var bad:=0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var w=game.world
	var r:Dictionary=w.get_meta("poblacion_valle",{})
	check(Dungeons.list(w).is_empty() and w.cols.caves.is_empty() and game.get_node_or_null("DungeonVisual")==null,"no hay cuevas ni mina en el arranque normal")
	var extras:=int(r.get("ciervos",0))+int(r.get("caballos_orientales",0))
	var more:=int(r.get("adicionales",0))
	check(w.ents.size()==17+extras+more and not w.spawning,"fauna de colocación fija, sin enemigos al azar")
	if not check(r.get("lobos")==4 and r.get("caballos")==4 and r.get("osos")==1,"cuatro lobos, cuatro caballos y un oso nuevos"):
		quit(1)
		return
	var before:=int(w.ents.size())
	check(Fauna.add(w)==r and w.ents.size()==before,"no aparecen duplicados")
	var added:Array=w.ents.filter(func(o): return o.has("fauna_valle"))
	var pack:Array=w.ents.filter(func(o): return o.get("pack","")==r.manada)
	var horses:Array=w.ents.filter(func(o): return o.get("herd","")==r.pradera)
	var old:Array=w.ents.filter(func(o): return o.get("herd","")=="valle_pradera")
	var bear:Dictionary=w.find_ent(r.oso)
	check(added.size()==9+extras+more and pack.size()==4 and horses.size()==4 and old.size()==3 and bear.kind=="oso","fauna nativa por manada y hábitat")
	var clear:=true
	var safe_spawn:=true
	for o:Dictionary in added:
		var p:Vector3=o.fauna_origin
		clear=clear and absf(p.y-Land.ground(p.x,p.z))<.2 and Land.raw(p.x,p.z,1)<.022
		clear=clear and not w.cols.blocked(p.x,p.z,float(o.r)*.7,p.y,1.8)
		if o.kind in ["lobo","oso"]:
			safe_spawn=safe_spawn and Vector2(p.x,p.z).distance_to(Land.START)>100.
	check(clear and safe_spawn,"nacen fuera de caminos, sin solapar troncos y lejos del inicio los depredadores")
	if Fauna.expanded():
		check(extras==9 and r.grupos.size()==3 and r.ciervos==6 and r.caballos_orientales==3,"tres grupos tranquilos en tres hábitats")
		var habitat:=true
		for group:Dictionary in r.grupos:
			var herd_id:=""
			for id in group.ids:
				var animal:Dictionary=w.find_ent(id)
				var p:Vector3=animal.pos
				if herd_id.is_empty(): herd_id=animal.herd
				habitat=habitat and animal.herd==herd_id and animal.kind in ["ciervo","caballo"]
				habitat=habitat and Fauna.free_of_hunters(w,Vector2(p.x,p.z),74.)
				if group.region.begins_with("Orilla") and Land.Lake.enabled():
					habitat=habitat and p.y>Land.Lake.LEVEL+.48 and Land.Lake.shape(Vector2(p.x,p.z))>1.21
		check(habitat,"mismo rebaño en cada hábitat, fuera de humedales y depredadores")
	game.cam.global_position=w.P.pos+Vector3.UP*2.
	for i in range(10): game._sync_creatures(.02)
	check(not game.visuals.has(bear.id) and not game.visuals.has(pack[0].id),"los modelos lejanos no se construyen desde el inicio")
	var natural:=not OS.get_cmdline_user_args().has("--fauna-estilo-base")
	var old_style=load("res://scripts/game/creature_visual.gd").new()
	preload("res://landscape/valley_fauna_look.gd").setup(old_style,"lobo",false)
	check(not old_style.has_meta("valley_natural_fauna") and not old_style.find_child("LoboGLB",true,false).find_child("wolf_fur",true,false).has_meta("no_toon"),"el mundo original conserva su acabado")
	old_style.free()
	var portrait_subjects:Array=[horses[0],pack[0],bear]
	if Fauna.expanded() and r.grupos.size()==3:
		var lake_deer:Dictionary=w.find_ent(r.grupos[0].ids[0])
		var east_horse:Dictionary=w.find_ent(r.grupos[2].ids[0])
		check(not game.visuals.has(east_horse.id),"Levante queda fuera del presupuesto visual al inicio")
		portrait_subjects.append(lake_deer)
	for animal:Dictionary in portrait_subjects:
		game.cam.position=animal.pos+Vector3(0.,2.,6.)
		for i in range(10): game._sync_creatures(.02)
		await process_frame
		await process_frame
		var visual:Node3D=game.visuals.get(animal.id)
		check(visual!=null and visual.has_meta("valley_natural_fauna")==natural,"acabado aislado de %s" % animal.kind)
		if visual==null: continue
		var geometry:=visual.find_children("*","MeshInstance3D",true,false)
		check(not geometry.is_empty() and (not natural or geometry.all(func(g): return g.has_meta("no_toon"))),"mallas de %s sin conversión anime" % animal.kind)
		if natural:
			var pbr:=false
			for mesh:MeshInstance3D in geometry:
				if mesh.mesh==null: continue
				for i in mesh.mesh.get_surface_count():
					var mat:=mesh.get_active_material(i)
					if mat is StandardMaterial3D: pbr = pbr or mat.albedo_texture!=null
					if mat is ShaderMaterial and mat.shader.resource_path.ends_with("horse_valley_hide.gdshader"):
						pbr = pbr or mat.get_shader_parameter("coats")!=null
			check(pbr,"material de piel texturizado %s" % animal.kind)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(0)
		await photo(game,[horses[0]],"Caballo-en-la-pradera",5.2,1.05)
		await photo(game,[pack[0]],"Lobo-del-bosque-occidental",4.1,.72)
		await photo(game,[bear],"Oso-en-la-ladera",6.2,1.15)
	var old_start:Vector3=old[0].pos
	w.ui_open=false
	w.playing=true
	w.P.pos=old_start+Vector3(6.,0.,9.)
	w.P.on_ground=true
	old[0].prev_d=Vector2(6.,9.).length()+.40 # 12 m/s de acercamiento, dentro del filtro del juego
	var previous:=old_start
	var peak_step:=0.
	var moved:=false
	for i in range(90):
		w.T+=1./30.
		Wildlife.tick(w,1./30.)
		Mobs.update_mobs(w,1./30.,w.T)
		var now:Vector3=old[0].pos
		moved=moved or now.distance_to(old_start)>.64
		peak_step=maxf(peak_step,now.distance_to(previous))
		previous=now
	print("FAUNA_MOVIMIENTO origen=",old_start," final=",previous," paso_max=",peak_step)
	check(moved and previous.z>320. and peak_step<3.,"los caballos se mueven más allá del borde del mapa antiguo sin saltar al límite")
	quit(1 if bad>0 else 0)

func photo(game:Node3D,animals:Array,filename:String,depth:float,aim_height:float) -> void:
	var group:=Vector3.ZERO
	for o in animals: group += o.pos
	group/=animals.size()
	var eye:=group+Vector3(0.,2.,depth)
	for i in range(16):
		var angle := float(animals[0].rot_y) + .58 + float(i)*TAU/16.
		var p := Vector2(group.x,group.z)+Vector2(sin(angle),cos(angle))*depth
		var candidate := Vector3(p.x,Land.ground(p.x,p.y)+1.85,p.y)
		var clear := true
		for j in range(1,11):
			var q := candidate.lerp(group+Vector3.UP*aim_height,float(j)/11.)
			if q.y<Land.ground(q.x,q.z)+.22 or game.world.cols.blocked(q.x,q.z,.23,q.y-.28,.65):
				clear=false
				break
		if clear:
			eye=candidate
			break
	game.cam.look_at_from_position(eye,group+Vector3.UP*aim_height)
	game.cam.fov=53.
	# Solo posa la fotografía, sin cambiar la cadencia ni la conducta del juego.
	if animals[0].kind=="caballo":
		var wob:=float(animals[0].get("wob",0.))
		for t in range(100):
			if sin(t*.023+wob*4.1)<.25 and sin(t*.21+wob*1.7)<-.5:
				game.world.T=float(t)
				break
		animals[0].mv=0.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	for i in range(26):
		game._sync_creatures(.016)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename_path:=ProjectSettings.globalize_path("user://"+filename+".jpg")
	print("FAUNA_FOTO ",root.get_texture().get_image().save_jpg(filename_path,.94)," ",filename_path)

func check(ok:bool,label:String) -> bool:
	print("FAUNA_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
	return ok
