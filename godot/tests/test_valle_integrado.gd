extends SceneTree
const Terrain:=preload("res://scripts/world/terrain.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Interact:=preload("res://scripts/sim/interact.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
const Ravine:=preload("res://landscape/ravine_plan.gd")
const RavineAudio:=preload("res://landscape/ravine_audio.gd")
var bad:=0

func expect(ok:bool,what:String) -> void:
	if not ok:
		bad+=1
		push_error("VALLEY_TEST: "+what)
	else: print("VALLEY_TEST_PASS ",what)

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	await process_frame
	game.ui.start_game()
	expect(game.load_progress() > .99,"normal menu can finish loading")
	expect(game.world.generated and game.ui.started,"native game started")
	expect(game.hud==game.ui.hud and game.hud.skin!=null and game.hud.skin.visible,"finished native HUD active")
	expect(is_equal_approx(game.hud.skin.cell,10.0),"HUD minimap uses full scale")
	var roof_surfaces:Array=game.world.cols.surfs
	var valid_roofs:=roof_surfaces.size()<=2 and roof_surfaces.all(func(s): return s.get("bear_cave_roof",false) or s.get("puerta",false))
	expect(valid_roofs and game.world.village==null,"no legacy invisible structures; only the cave roof and La Puerta's dais may add a surface")
	var population: Dictionary=game.world.get_meta("poblacion_valle",{})
	var base_fauna:=OS.get_cmdline_user_args().has("--fauna-valle-base")
	var expanded_fauna:=not base_fauna and not OS.get_cmdline_user_args().has("--fauna-ampliada-base")
	var expected_actors:=8 if base_fauna else (26+int(population.get("adicionales",0)) if expanded_fauna else 17)
	expect(game.world.ents.size()==expected_actors,"real creatures in the sim")
	expect(not expanded_fauna or (int(population.get("ciervos",0))==6 and int(population.get("caballos_orientales",0))==3),"six native deer and three further horses in distinct habitats")
	expect(base_fauna or (int(population.get("lobos",0))==4 and int(population.get("caballos",0))==4 and int(population.get("osos",0))==1),"native populations by habitat")
	if not OS.get_cmdline_user_args().has("--valle-mina-prototipo"):
		expect(game.world.cols.caves.is_empty() and not game.world.has_meta("dungeons") and game.get_node_or_null("DungeonVisual")==null,"no old mine or teleport cave in the normal game")
	if not OS.get_cmdline_user_args().has("--cueva-oso-base"):
		expect(game.get_node_or_null("CuevaDelOso")!=null,"one sculpted bear den")
	if not OS.get_cmdline_user_args().has("--afluente-base"):
		expect(game.valley_renderer.tributary_mesh!=null,"one added tributary rendered")
	var encounter_id: String=game.world.get_meta("trail_pack")
	expect(game.world.packs.has(encounter_id) and game.world.packs[encounter_id].ids.size()==3,"native wolf pack of three")
	var loners:Array=game.world.ents.filter(func(entry): return entry.get("trail_intro",false))
	var bears:Array=game.world.ents.filter(func(entry): return entry.get("trail_bear",false))
	expect(loners.size()==1 and int(loners[0].lvl)==1,"one low-level introduction wolf")
	expect(bears.size()==1 and int(bears[0].lvl)==4,"bear encounter remains optional")
	expect(game.get_node_or_null("PaisajePlantaUno")!=null,"real landscape node")
	var trail=game.valley_renderer.trail_dressing
	expect(trail!=null and int(trail.prop_counts.get("logs",0))>0 and int(trail.prop_counts.get("stones",0))>0,"new game meshes installed")
	expect(float(trail.cascade_reports.drop_m)>15.0 and float(trail.cascade_reports.gap_m)<.11,"cascade follows real terrain")
	expect(Land.plunge_pool and int(trail.plunge_reports.faces)>=40,"clipped plunge pool is enabled")
	expect(int(trail.plunge_reports.spray)==58 and int(trail.plunge_reports.mist)==28,"localized, bounded impact effect")
	expect(Land.ground(-34.,-324.)+Land.WATER_LEVEL<float(trail.plunge_reports.level)-.8,"real depth below the plunge pool")

	expect(Terrain.valley and Terrain.half_z()==700.0 and Terrain.half_x()==800.0,"map bounds")
	expect(is_equal_approx(Terrain.ground(-16.,270.),Land.raw(-16.,270.)-4.35),"same ground as the mesh")
	var W=game.world
	expect(W.trees.size()==1,"only the sculpted Pinewater tree is planted and gatherable")
	var tr:Dictionary=W.trees[0]
	Interact.deplete(W,"tree",0)
	game.valley_renderer.sync_gatherables(W)
	var entry:Dictionary=game.valley_renderer.gather_trees[Vector2(tr.x,tr.z)]
	expect(tr.removed and tr.col.off and entry.removed and not game.valley_renderer.tuned_canopy.visible,"felled tree hides its real canopy and disables collision")
	game.valley_renderer.force_tree_lod(true)
	expect(not game.valley_renderer.tree_mid.visible,"moving across the LOD boundary cannot resurrect a felled tree")
	Interact.set_res(W,"tree",0,true)
	game.valley_renderer.sync_gatherables(W)
	expect(not tr.removed and not tr.col.off and game.valley_renderer.tuned_canopy.visible,"native tree regrowth restores the sculpted canopy")
	W.P.pos=Vector3(26.,Terrain.ground(26.,337.)+.08,337.)
	W.P.yaw=PI
	W.playing=true
	W.ui_open=false
	var start:Vector3=W.P.pos
	var immersed:=false
	for i in range(1200):
		W.input.fw=1.
		Runner.update_player(W,1./60.,W.T)
		if Terrain.ground(W.P.pos.x,W.P.pos.z)<0.: immersed=true
	expect(start.z-W.P.pos.z>75.,"native movement advances across the new bounds")
	expect(immersed and W.P.pos.z<265.,"player actually crosses the ford")
	# Follow the walkable tread beyond the ford through a normal walk and several sprints.
	var reached:=0
	var waypoints:Array[Vector2]=[Vector2(22,227),Vector2(10,205),Vector2(-35,162),Vector2(-82,157),Vector2(-134,152),Vector2(-184,146),Vector2(-219,139),Vector2(-270,97),Vector2(-304,83)]
	for j in range(waypoints.size()):
		var dest:=waypoints[j]
		for tick in range(1120):
			var from:=Vector2(W.P.pos.x,W.P.pos.z)
			if from.distance_to(dest)<1.9:
				reached+=1
				break
			var toward:=dest-from
			W.P.yaw=atan2(toward.x,toward.y)
			W.input.fw=1.
			W.input.run=j%3==2
			Runner.update_player(W,1./60.,W.T)
	expect(reached==waypoints.size(),"real player walks and sprints from ford along dressed west trail")
	W.input.run=false

	W.P.pos=Vector3(0.,Terrain.ground(0.,-610.),-610.)
	Runner.update_player(W,1./60.,W.T)
	expect(W.P.pos.z< -600.,"native movement can reach north beyond the old map")
	# Validate the complete route using the approved centerlines and actual movement.
	var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	var route:Array[Vector2]=[]
	for k in ["hub","west","west_link","upper"]:
		var raw:Array=layout.lanes[k]
		for row:Array in raw:
			var q:=Vector2(row[0],row[1])
			if route.is_empty() or route.back().distance_to(q)>=8.0: route.append(q)
			if k=="upper" and q.x> -77.: break
	var lookout:=preload("res://landscape/trail_plan.gd").OVERLOOK
	route.append(lookout)
	# Start at the low south end of this exact centerline. The entirely new route never teleports.
	var access:=route.front() as Vector2
	W.P.pos=Vector3(access.x,Terrain.ground(access.x,access.y)+.08,access.y)
	W.P.vel=Vector3.ZERO
	var steps:=0
	var stalled:=Vector2.INF
	var checked_spur:=false
	for index in range(1,route.size()):
		var target:=route[index]
		if not _walk_waypoint(W,target,index%6==2):
			stalled=target
			break
		steps+=1
		if Land.ravine_polished() and not checked_spur and target.distance_to(Ravine.ROUTE[0])<6.:
			checked_spur=true
			_check_ravine(game)
	expect(steps==route.size()-1,"whole western route on foot: %s/%s; stall %s at %s" % [steps,route.size()-1,stalled,W.P.pos])
	expect(Vector2(W.P.pos.x,W.P.pos.z).distance_to(lookout)<2.2,"walkable lookout reached from the upper trail")
	expect(checked_spur==Land.ravine_polished(),"junction reached from the original western trail")
	var ev:=InputEventKey.new()
	ev.pressed=true
	ev.physical_keycode=KEY_F9
	for desired in [2,0,1]:
		game._input(ev)
		expect(game.valley_mode==desired and game.env.volumetric_fog_enabled==(desired==2),"sky preset "+str(desired))
		var expected_sky: Sky = game.valley_sky.sky_day if desired==0 else game.valley_sky.sky_gold
		expect(game.env.sky==expected_sky,"Pinewater sky preserved in preset "+str(desired))
	expect(game.sun.directional_shadow_blend_splits and is_equal_approx(game.sun.shadow_normal_bias,.70),"blended sun cascades and close shadow contact")
	expect(game.env.ssao_enabled and is_equal_approx(game.env.ssao_radius,1.18),"local contact shadows stay enabled")
	expect(game.valley_sky.sky_day.sky_material is PanoramaSkyMaterial,"day uses the original HDR panorama material")
	var gold: ShaderMaterial = game.valley_sky.sky_gold.sky_material
	expect(gold.shader == preload("res://landscape/golden_sky.gdshader") and game.env.sky == game.valley_sky.sky_gold and game.fx.sky == null,"golden uses Pinewater's shader without generated clouds")
	game.queue_free()
	await process_frame
	quit(bad)


func _check_ravine(game) -> void:
	var w=game.world
	var pool=game.valley_renderer.trail_dressing.get_node("PozaDelBarranco")
	var water:float=pool.stats.level-Land.WATER_LEVEL
	var length:=0.
	var clearance:=INF
	var peak_slope:=0.
	var passable:=true
	for i in range(1,Ravine.ROUTE.size()):
		var a:Vector2=Ravine.ROUTE[i-1]
		var b:Vector2=Ravine.ROUTE[i]
		var span:=a.distance_to(b)
		length+=span
		var steps:=ceili(span*4.)
		var side:=(b-a).normalized().orthogonal()
		for j in range(steps+1):
			for width in [-.8,0.,.8]:
				var p:Vector2=a.lerp(b,float(j)/steps)+side*width
				var y:=Terrain.ground(p.x,p.y)
				clearance=minf(clearance,y-water)
				peak_slope=maxf(peak_slope,Terrain.slope_at(p.x,p.y))
				passable=passable and not w.cols.blocked(p.x,p.y,.44,y)
	expect(passable and clearance>.65 and peak_slope<=Runner.SLIDE_SLOPE,
		"ravine tread %.1f m, slope %.3f, dry clearance %.2f m, collision clearance %s" % [length,peak_slope,clearance,passable])

	var there:=_walk_spur(w,Ravine.ROUTE)
	var end:Vector3=w.P.pos
	var dry:bool=w.P.on_ground and end.y>water+1. and Vector2(end.x,end.z).distance_to(Ravine.OVERLOOK)<.5
	var backwards:=Ravine.ROUTE.duplicate()
	backwards.reverse()
	var back:=_walk_spur(w,backwards)
	expect(there.x==Ravine.ROUTE.size() and dry,
		"native player walks continuously from junction to dry overlook, %s/%s waypoints, %s ticks" % [there.x,Ravine.ROUTE.size(),there.y])
	expect(back.x==backwards.size() and there.z+back.z==0,
		"native player walks back, %s/%s waypoints, %s ticks, %s slide/climb/air/swim ticks both ways" % [back.x,backwards.size(),back.y,there.z+back.z])

	var dressing:Node3D=pool.get_node("OrillasDelBarranco")
	expect(dressing.get_child_count()>=30 and dressing.find_children("*","CollisionObject3D",true,false).is_empty(),
		"%s rock and plant meshes with no collision bodies" % dressing.get_child_count())
	var sound:AudioStreamPlayer3D=pool.get_node("RumorDeCascada")
	expect(pool.find_children("*","AudioStreamPlayer3D",true,false).size()==1
		and sound.bus==&"Ambiente" and sound.attenuation_model==AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		and sound.volume_db==-17. and sound.max_db==-17. and sound.unit_size==11. and sound.max_distance==58.,
		"single spatial waterfall, Ambiente, -17 dB, 11 m reference, 58 m cutoff")
	var listener:=sound.global_position+Vector3(28.,0.,0.)
	sound.update_listener(listener)
	var clip:=sound.stream as AudioStreamWAV
	expect(sound.playing and not clip.stereo and clip.mix_rate==24000
		and clip.loop_mode==AudioStreamWAV.LOOP_FORWARD and clip.loop_begin==0 and clip.loop_end==192000,
		"approach starts an 8 s mono PCM loop")
	expect(clip.data==RavineAudio.make_loop().data and absi(clip.data.decode_s16(0)-clip.data.decode_s16(clip.data.size()-2))<8000,
		"deterministic PCM, wrap sample step below 8000/32768")
	sound.update_listener(sound.global_position+Vector3(59.,0.,0.))
	expect(not sound.playing,"leaving the range stops playback")
	var ambient:=AudioServer.get_bus_index(sound.bus)
	var settings:Dictionary=game.ui.settings.duplicate()
	game.ui.settings.vol_ambient=0.
	game.ui.apply_settings()
	var ambient_muted:=AudioServer.is_bus_mute(ambient)
	game.ui.settings.vol_ambient=.25
	game.ui.settings.volume=0.
	game.ui.apply_settings()
	expect(ambient_muted and not AudioServer.is_bus_mute(ambient)
		and is_equal_approx(AudioServer.get_bus_volume_db(ambient),linear_to_db(.25)) and AudioServer.is_bus_mute(0),
		"native options control ambient gain, ambient mute and master mute")
	game.ui.settings=settings
	game.ui.apply_settings()


func _walk_spur(w, points:Array) -> Vector3i:
	var reached:=0
	var ticks:=0
	var unstable:=0
	w.input.run=false
	for target:Vector2 in points:
		var arrived:=false
		for i in range(650):
			var d:=target-Vector2(w.P.pos.x,w.P.pos.z)
			if d.length()<.38:
				arrived=true
				break
			w.input.fw=1.
			w.P.yaw=atan2(d.x,d.y)
			Runner.update_player(w,1./60.,w.T)
			ticks+=1
			unstable+=int(w.P.slide or w.P.climb or w.P.swim or not w.P.on_ground)
		if not arrived: break
		reached+=1
	return Vector3i(reached,ticks,unstable)


func _walk_waypoint(w, target:Vector2, run:bool) -> bool:
	for i in range(850):
		var d:=target-Vector2(w.P.pos.x,w.P.pos.z)
		if d.length()<2.1: return true
		w.input.fw=1.
		w.input.run=run and d.length()>8.
		w.P.yaw=atan2(d.x,d.y)
		Runner.update_player(w,1./60.,w.T)
	return false
