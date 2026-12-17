extends SceneTree
const Mark:=preload("res://landscape/valley_west_wayfinding.gd")
const L:=preload("res://landscape/valley_data.gd")
const Hero:=preload("res://scripts/sim/player_state.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
const Save:=preload("res://scripts/sim/save_game.gd")
var bad:=0

func _initialize()->void:
	call_deferred("_test")
func _test()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var world=game.world
	var valley:Node3D=game.valley_renderer
	_check(valley!=null and not FileAccess.file_exists(Save.PATH),"entrada real de Planta 1, sin tocar partidas")
	var before:=_total_cols(world)
	var sign_node:=Mark.install(valley,world)
	if not Mark.enabled():
		_check(sign_node==null and _total_cols(world)==before,"A/B sin umbral, reduce solo el añadido")
		quit(1 if bad>0 else 0)
		return
	_check(sign_node!=null,"emplazamiento nativo encontrado")
	if sign_node==null:
		quit(1)
		return
	var found:Dictionary=sign_node.get_meta("rastro")
	var anchor:Vector2=found.point
	var gaze:Vector3=found.aim
	var gaze_from:Vector3=found.camera
	var footing:=sign_node.global_position.y-L.ground(anchor.x,anchor.y)
	var path:=Mark.route()
	var ground_gap:=_sight_margin(world,gaze_from,gaze)
	var along:Vector2=found.along
	var reading_axis:=Vector3(-along.y,0.,along.x)
	var normalized_sight:=(gaze-gaze_from).normalized()
	var facing:=absf(normalized_sight.dot(reading_axis))
	_check(footing<-.024 and footing>-.026 and float(found.margin)>1.6 and found.obstacle_gap>=2.5
		and L.raw(anchor.x,anchor.y,1)<.029 and found.forest>.14,
		"poste anclado, fuera del sendero y dentro del borde forestal real")
	_check(ground_gap>.06 and facing>.42,"placa visible y legible desde la aproximación")
	var labels:=0
	var meshes:=0
	for child:Node in sign_node.get_children():
		if child is Label3D:
			labels+=int(child.text==Mark.TITLE and child.visibility_range_end<=38.)
		if child is MeshInstance3D:
			meshes+=int(child.mesh.get_surface_count()==1 and child.cast_shadow==0 and child.visibility_range_end==Mark.RANGE)
	_check(labels==2 and meshes==1 and found.triangles<120 and sign_node==Mark.install(valley,world),
		"un lote de madera, texto en dos caras, sin otros marcadores ni sombras")
	_check(_total_cols(world)==before,"no introduce colisiones nuevas")
	var stop:=_walk(world,path)
	_check(stop.passed and not stop.wet and stop.min_ground>3.,"cruce en simulación nativa del sendero oeste")
	print("OESTE_QA location=",found," buried=",footing," LOS=",ground_gap," facing=",facing," approach=",stop)
	quit(1 if bad>0 else 0)

func _walk(world,path:PackedVector2Array)->Dictionary:
	world.P=Hero.new()
	var start:=path[Mark.START_INDEX]
	world.P.pos=Vector3(start.x,L.ground(start.x,start.y)+.08,start.y)
	world.input.fw=1.
	world.input.st=0.
	var wet:=false
	var floor_y:=INF
	var frames:=0
	var max_error:=0.
	var reached:=0
	for i in range(Mark.START_INDEX+1,Mark.END_INDEX+1):
		var goal:=path[i]
		var error:=INF
		for j in 470:
			var p:=Vector2(world.P.pos.x,world.P.pos.z)
			error=p.distance_to(goal)
			if error<.68: break
			var diff:=goal-p
			world.P.yaw=atan2(diff.x,diff.y)
			Runner.update_player(world,1./60.,world.T)
			world.events.clear()
			floor_y=minf(floor_y,L.ground(p.x,p.y))
			wet=wet or world.P.swim
			frames+=1
		max_error=maxf(max_error,error)
		if error>.72: break
		reached+=1
	return {"passed":reached==Mark.END_INDEX-Mark.START_INDEX,"wet":wet,"min_ground":floor_y,
		"pose":world.P.pos,"max_error":max_error,"frames":frames,"points":reached}

func _sight_margin(world, eye:Vector3,aim:Vector3)->float:
	var low:=INF
	for i in range(1,38):
		var q:=eye.lerp(aim,float(i)/38.)
		low=minf(low,q.y-L.ground(q.x,q.z))
		for col:Dictionary in world.cols.near_cols(q.x,q.z):
			if col.off: continue
			if q.y<=float(col.get("y1",-INF)) and q.y>=float(col.get("y0",INF)):
				low=minf(low,Vector2(q.x,q.z).distance_to(Vector2(col.x,col.z))-float(col.r))
	return low

func _total_cols(world)->int:
	var count:=0
	for cell:Array in world.cols.grid.values(): count+=cell.size()
	return count

func _check(ok:bool,message:String)->void:
	print("OESTE_CHECK ","OK " if ok else "FALLO ",message)
	if not ok: bad+=1
