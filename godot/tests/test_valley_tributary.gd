extends SceneTree
const Tributary:=preload("res://landscape/valley_tributary.gd")
const Land:=preload("res://landscape/valley_data.gd")
const TerrainFilter:=preload("res://landscape/terrain_filter.gd")
const Datum:=4.35
const Hero:=preload("res://scripts/sim/player_state.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
const Motion:=preload("res://landscape/water_motion.gd")
var failures:=0
var xs:PackedFloat32Array
var zs:PackedFloat32Array
var grid:PackedFloat32Array

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var start:=Time.get_ticks_msec()
	var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	xs=PackedFloat32Array(layout.x)
	zs=PackedFloat32Array(layout.z)
	var original:=FileAccess.get_file_as_bytes("res://landscape/data/terrain-poza.bin").to_float32_array()
	var baseline:=TerrainFilter.apply(xs,zs,original,layout,Datum)
	grid=Tributary.sculpt(xs,zs,baseline,Datum)
	var changes:=0
	var max_cut:=0.
	var roads_safe:=true
	var nonlocal_safe:=true
	for j in zs.size():
		for i in xs.size():
			var k:=(j*xs.size()+i)*4
			if grid[k]==baseline[k] and grid[k+2]==baseline[k+2] and grid[k+3]==baseline[k+3]: continue
			changes+=1
			max_cut=maxf(max_cut,baseline[k]-grid[k])
			roads_safe=roads_safe and baseline[k+1]<=.024
			nonlocal_safe=nonlocal_safe and Tributary.REACH.has_point(Vector2(xs[i],zs[j]))
	check(changes>=100 and roads_safe and nonlocal_safe,"carved the eastern reach without editing roads or outside terrain")
	check(max_cut<7.,"bank cuts remain under 7 m")
	var mesh:=Tributary.build_surface(xs,zs,grid,Datum)
	check(mesh!=null,"render surface generated natively")
	if mesh==null:
		quit(1)
		return
	var vertices:=mesh.get_faces()
	var highest_gap:=0.
	var max_spread:=0.
	var perimeter:Dictionary={}
	var representatives:Dictionary={}
	var highest_route_y:=0.
	for i in range(0,vertices.size(),3):
		var face_mid:Vector3=(vertices[i]+vertices[i+1]+vertices[i+2])/3.
		highest_gap=maxf(highest_gap,_height(Vector2(face_mid.x,face_mid.z))-face_mid.y)
		for j in 3:
			var v:=vertices[i+j]
			var other:=vertices[i+((j+1)%3)]
			var key:=_edge(v,other)
			perimeter[key]=int(perimeter.get(key,0))+1
			representatives[key]=(v+other)*.5
			var p:=Vector2(v.x,v.z)
			max_spread=maxf(max_spread,Tributary.profile(p).z)
			highest_route_y=maxf(highest_route_y,v.y-Datum)
			highest_gap=maxf(highest_gap,_height(p)-v.y)
	var shoreline_segments:=0
	var largest_hanging_edge:=0.
	var shore_in_water:=0
	for key in perimeter:
		if int(perimeter[key])!=1: continue
		var v:Vector3=representatives[key]
		var p2:=Vector2(v.x,v.z)
		var q2:=Tributary.profile(p2)
		if q2.x<.07: continue # última lámina superpuesta con el río principal
		if q2.z>Tributary._width(q2,p2)*1.31+.30: continue
		shoreline_segments+=1
		var hang:=v.y-_height(p2)
		largest_hanging_edge=maxf(largest_hanging_edge,hang)
		if hang>.11:
			shore_in_water+=1
	print("TRIBUTARY SHORE edges=",shoreline_segments," max_gap=",largest_hanging_edge," over_11cm=",shore_in_water)
	check(shoreline_segments>250 and largest_hanging_edge<.060,"shore perimeter meets the terrain within 6 cm outside the confluence")
	check(highest_gap<.065,"water never skips above a dry bank or cuts across an uncooked bed")
	check(max_spread<13. and highest_route_y>3.0,"channel stays narrow and water starts well above the main river")
	var dry_chain:=0
	var submerged_chain:=0
	var q:=Tributary.sections()
	var route_length:=0.
	for i in q.size():
		var p:=Vector2(q[i].x,q[i].y)
		var land:=_height(p)-Datum
		var depth:=q[i].z-land
		if i>0: route_length+=p.distance_to(Vector2(q[i-1].x,q[i-1].y))
		if depth<.06: dry_chain+=1
		if Tributary.surface_at(p,land)!=INF: submerged_chain+=1
	check(dry_chain==0,"continuous wet centerline from spring to river")
	check(submerged_chain>25,"most of the channel uses same-water native query")
	var p:=Vector2(605.,334.)
	var surface:=Tributary.surface_at(p,_height(p)-Datum)
	var flow:=Tributary.current_at(p,surface-(_height(p)-Datum))
	check(is_finite(surface) and surface>0. and flow.y<-.15,"middle reach has an above-datum swimming surface and downhill current")
	check(Tributary.surface_at(Vector2(102.,385.),-200.)==INF,"old meadow is outside water query")
	check(absf(q[-1].z)<.001 and route_length>125.,"mouth matches main river datum")
	print("TRIBUTARY QA reaches_m=",snappedf(route_length,.1)," altered=",changes," cut=",snappedf(max_cut,.01),
		" triangles=",vertices.size()/3," edge_error=",snappedf(highest_gap,.001)," swimming_sections=",submerged_chain,
		"/",q.size()," elapsed_ms=",Time.get_ticks_msec()-start)
	if DisplayServer.get_name()=="headless":
		await _native()
	elif OS.get_cmdline_user_args().has("--foto-afluente"):
		await _photos()
	quit(1 if failures>0 else 0)

func _native() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var w=game.world
	check(game.valley_renderer.tributary_mesh!=null and w.has_meta("valley_water"),"new surface installed through normal game initialization")
	if game.valley_renderer.tributary_mesh==null or not w.has_meta("valley_water"):
		return
	var water:Motion=w.get_meta("valley_water")
	var pt:=Vector2(605.,334.)
	var land:=Land.ground(pt.x,pt.y)
	var surface:=water.surface_at(pt,land)
	var orig_mesh:MeshInstance3D=game.valley_renderer.river_mesh
	var points:=PackedVector2Array()
	for v in orig_mesh.mesh.get_faces():
		points.append(Vector2(v.x,v.z))
	var mouth:=Vector2(Tributary.CONTROL[-1].x,Tributary.CONTROL[-1].y)
	check(Motion._contains(points,mouth),"tributary mouth overlaps the original river mesh")
	if not is_finite(surface):
		check(false,"the game exposes the new sloping water to the player")
		return
	w.P=Hero.new()
	w.P.pos=Vector3(pt.x,surface+1.35,pt.y)
	w.input.fw=0.
	w.input.st=0.
	w.input.run=false
	var entries:=0
	var drift:=0.
	for i in 145:
		Runner.update_player(w,1./60.,w.T)
		for event:Dictionary in w.events:
			if event.k=="water_entry": entries+=1
		w.events.clear()
	var p2:=Vector2(w.P.pos.x,w.P.pos.z)
	drift=pt.y-p2.y
	var floated:=water.surface_at(p2,Land.ground(p2.x,p2.y))
	print("TRIBUTARY NATIVE PLAYER ",{"swim":w.P.swim,"pos":w.P.pos,"drift":drift,"surf":floated,"vel":w.P.vel,"bed":Land.ground(p2.x,p2.y),"entries":entries})
	check(entries==1,"one splash when entering sloped water, no repeated entry drag")
	check(w.P.swim and is_finite(floated) and absf(w.P.pos.y-floated+.76)<.08 and drift>.30,
		"native player swims at the changing water level and drifts downstream")
	game.queue_free()
	await process_frame

func _photos() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game.hero.hide()
	game.hud.hide()
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game._apply_valley_light(1)
	await _view(game,"Afluente-de-la-Umbria",Vector2(611.1,354.1),Vector2(605.4,333.4),.61)
	await _view(game,"Confluencia-oriental",Vector2(676.,292.5),Vector2(681.,273.5),1.25)
	await _view(game,"Manantial-oriental",Vector2(609.7,384.3),Vector2(603.,366.),.85)

func _view(game:Node3D,label:String,from:Vector2,target:Vector2,height:float) -> void:
	var level:=Tributary.profile(from).x
	var eye:=Vector3(from.x,maxf(Land.ground(from.x,from.y)+height,level+.70),from.y)
	var aim:=Vector3(target.x,Tributary.profile(target).x+.25,target.y)
	game.cam.look_at_from_position(eye,aim)
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	if game.valley_renderer.meadow_grass!=null:
		game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 45:
		game._sync_creatures(.017)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("AFLUENTE_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func _edge(a:Vector3,b:Vector3) -> Vector4i:
	var p:=Vector2i(roundi(a.x*100.),roundi(a.z*100.))
	var q:=Vector2i(roundi(b.x*100.),roundi(b.z*100.))
	if p.x<q.x or (p.x==q.x and p.y<q.y): return Vector4i(p.x,p.y,q.x,q.y)
	return Vector4i(q.x,q.y,p.x,p.y)

func _height(p:Vector2) -> float:
	var i:=Land.lower_index(xs,p.x)
	var j:=Land.lower_index(zs,p.y)
	var x:=inverse_lerp(xs[i],xs[i+1],p.x)
	var z:=inverse_lerp(zs[j],zs[j+1],p.y)
	var s:=xs.size()*4
	var index:=(j*xs.size()+i)*4
	if x+z<=1.:
		return grid[index]*(1.-x-z)+grid[index+4]*x+grid[index+s]*z
	return grid[index+4]*(1.-z)+grid[index+s]*(1.-x)+grid[index+s+4]*(x+z-1.)

func check(ok:bool,label:String) -> void:
	print("TRIBUTARY QA ","OK " if ok else "FAIL ",label)
	if not ok: failures+=1
