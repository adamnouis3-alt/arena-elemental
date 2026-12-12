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
	expect(game.get_node_or_null("PaisajePlantaUno")!=null,"real landscape node")
	expect(Terrain.valley and Terrain.half_z()==700.0 and Terrain.half_x()==800.0,"map bounds")
	expect(is_equal_approx(Terrain.ground(-16.,270.),Land.raw(-16.,270.)-4.35),"same ground as the mesh")
	var W=game.world
	expect(W.trees.size()>=12,"near pines are native gatherable trees")
	var tr:Dictionary=W.trees[0]
	Interact.deplete(W,"tree",0)
	game.valley_renderer.sync_gatherables(W)
	var entry:Dictionary=game.valley_renderer.gather_trees[Vector2(tr.x,tr.z)]
	expect(tr.removed and tr.col.off and entry.removed and not entry.slots.is_empty(),"felled tree removed in the sim and tracked by its visual slots")
	Interact.set_res(W,"tree",0,true)
	game.valley_renderer.sync_gatherables(W)
	expect(not tr.removed and not tr.col.off,"native tree regrowth")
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
	W.P.pos=Vector3(0.,Terrain.ground(0.,-610.),-610.)
	Runner.update_player(W,1./60.,W.T)
	expect(W.P.pos.z< -600.,"native movement can reach north beyond the old map")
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
