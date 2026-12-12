extends SceneTree
const Terrain:=preload("res://scripts/world/terrain.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Interact:=preload("res://scripts/sim/interact.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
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
	expect(game.world.cols.surfs.is_empty() and game.world.village==null,"no legacy invisible structures")
	expect(game.world.ents.size()==8,"real creatures in the sim")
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
	for index in range(1,route.size()):
		var target:=route[index]
		if not _walk_waypoint(W,target,index%6==2):
			stalled=target
			break
		steps+=1
	expect(steps==route.size()-1,"whole western route on foot: %s/%s; stall %s at %s" % [steps,route.size()-1,stalled,W.P.pos])
	expect(Vector2(W.P.pos.x,W.P.pos.z).distance_to(lookout)<2.2,"walkable lookout reached from the upper trail")
	var ev:=InputEventKey.new()
	ev.pressed=true
	ev.physical_keycode=KEY_F9
	for desired in [2,0,1]:
		game._input(ev)
		expect(game.valley_mode==desired and game.env.volumetric_fog_enabled==(desired==2),"sky preset "+str(desired))
	expect(game.valley_sky.sky_day.sky_material is PanoramaSkyMaterial,"day uses the original HDR panorama material")
	var gold: ShaderMaterial = game.valley_sky.sky_gold.sky_material
	expect(gold.shader == preload("res://landscape/golden_sky.gdshader") and game.env.sky == game.valley_sky.sky_gold and game.fx.sky == null,"golden uses Pinewater's shader without generated clouds")
	game.queue_free()
	await process_frame
	quit(bad)


func _walk_waypoint(w, target:Vector2, run:bool) -> bool:
	for i in range(850):
		var d:=target-Vector2(w.P.pos.x,w.P.pos.z)
		if d.length()<2.1: return true
		w.input.fw=1.
		w.input.run=run and d.length()>8.
		w.P.yaw=atan2(d.x,d.y)
		Runner.update_player(w,1./60.,w.T)
	return false
