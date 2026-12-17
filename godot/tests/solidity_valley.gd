extends SceneTree

const Runner := preload("res://scripts/sim/player_sim.gd")
const Freerun := preload("res://scripts/sim/freerun.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const Trail := preload("res://landscape/trail_plan.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const STEP := 1./60.

var failures := 0

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var game := preload("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.finish_world(true)
	var w = game.world
	if OS.get_cmdline_user_args().has("--solidez-base"):
		check(game.valley_solidity == null and w.cols.boxes.is_empty() and w.trees.size() == 1,
			"el modo de comparación conserva los recursos anteriores")
	else:
		w.playing = true
		w.ui_open = false
		var solids = game.valley_solidity
		check(solids.far_trunks > 0 and solids.rock_counts.pedrera >= 6 and solids.rock_counts.orilla > 0,
			"se registran troncos lejanos, pedrera y parte de la orilla real")
		_trees(game,w)
		_rocks(w)
		_routes(w)
		_stones(solids,w)
	game.queue_free()
	await process_frame
	quit(failures)


func check(ok: bool, message: String) -> void:
	if ok:
		print("SOLIDEZ_OK ",message)
	else:
		failures += 1
		push_error("SOLIDEZ_FALLO "+message)


func _place(w, point: Vector2, forward: Vector2) -> void:
	w.P.pos = Vector3(point.x,w.ground(point.x,point.y),point.y)
	w.P.yaw = atan2(forward.x,forward.y)
	w.P.vel = Vector3.ZERO
	w.P.hs = 0.
	w.P.on_ground = true
	w.P.swim = false
	w.P.mantle = null
	w.P.st = 100.
	w.input.run = false
	w.input.fw = 1.


func _step(w) -> void:
	w.T += STEP
	Runner.update_player(w,STEP,w.T)


func _trees(game, w) -> void:
	var entry: Dictionary = w.trees[0]
	var tree := Vector2(entry.x,entry.z)
	var approach := Vector2.LEFT
	_place(w,tree-approach*2.,approach)
	for i in range(45): _step(w)
	check(Vector2(w.P.pos.x,w.P.pos.z).distance_to(tree) > float(entry.col.r)+.28,
		"el jugador a pie se detiene contra la corteza")
	check(w.cols.blocked(tree.x,tree.y,.2,entry.h) and not w.cols.blocked(tree.x,tree.y,.2,entry.col.y1+.05)
		and not w.cols.blocked(tree.x+entry.col.r+.12,tree.y,.05,entry.h),
		"tronco de altura finita y raíces exteriores libres")
	Interact.deplete(w,"tree",0)
	game.valley_renderer.sync_gatherables(w)
	game.valley_renderer.force_tree_lod(true)
	check(entry.removed and not game.valley_renderer.tree_mid.visible and not w.cols.blocked(tree.x,tree.y,.38,entry.h),
		"la tala retira el tronco en ambos LOD y abre el paso")
	w.set_meta("res_clock",float(Interact.RESP.tree)+1.)
	Interact.res_tick(w)
	game.valley_renderer.sync_gatherables(w)
	check(not entry.removed and game.valley_renderer.tree_mid.visible and w.cols.blocked(tree.x,tree.y,.38,entry.h),
		"el rebrote nativo restaura la misma colisión")
	var far_positions := {}
	var far_count := 0
	for cell in w.cols.grid.values():
		for col in cell:
			if col.t == &"pino_lejano" and w.cols.blocked(col.x,col.z,.38,col.g):
				far_count += 1
				far_positions[Vector2(col.x,col.z).snapped(Vector2(.1,.1))] = true
	check(far_count == game.valley_solidity.far_trunks and far_count > 0 and far_positions.size() == far_count,
		"cada tronco lejano instanciado tiene colisión")


func _rocks(w) -> void:
	var target := Vector2.INF
	var start := Vector2.INF
	var chosen := {}
	for box in w.cols.boxes:
		if not box.get("roca_valle",false): continue
		var p := Vector2((box.x0+box.x1)*.5,(box.z0+box.z1)*.5)
		for dir: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var edge: float = (box.x1-box.x0)*.5+.90
			var foot := p-dir*edge
			var y: float = w.ground(foot.x,foot.y)
			var rise: float = box.y1-y
			if rise < .68 or rise > Freerun.CLIMB_MAX: continue
			var plan := Freerun.plan_move(w,Vector3(foot.x,y,foot.y),dir,8.)
			if plan.get("k","") not in ["mantle","climb"] or not is_equal_approx(plan.top,box.y1): continue
			target = p
			start = foot
			chosen = box
			break
		if not chosen.is_empty(): break
	check(not chosen.is_empty(),"roca real con un apoyo alcanzable por freerun")
	if chosen.is_empty(): return
	var dir := (target-start).normalized()
	_place(w,start,dir)
	for i in range(45): _step(w)
	var position := Vector2(w.P.pos.x,w.P.pos.z)
	check((target-position).dot(dir) > (chosen.x1-chosen.x0)*.5+.29 and w.P.pos.y < chosen.y1-.12,
		"el jugador andando no atraviesa el flanco")
	_place(w,start,dir)
	w.input.run = true
	var climbed := false
	for i in range(110):
		_step(w)
		if w.P.pos.x > chosen.x0 and w.P.pos.x < chosen.x1 and w.P.pos.z > chosen.z0 and w.P.pos.z < chosen.z1:
			if w.P.on_ground and is_equal_approx(w.P.pos.y,chosen.y1):
				climbed = true
				break
	check(climbed,"el sprint nativo trepa y apoya al jugador en la roca")
	var above: Vector2 = w.cols.push_boxes_xz(target.x,target.y,.38,chosen.y1+.10,1.8)
	check(above.is_equal_approx(target),"la roca deja libre el espacio sobre la cima")


func _routes(w) -> void:
	_place(w,Vector2(26.,337.),Vector2.UP)
	var crossed_water := false
	for i in range(1200):
		_step(w)
		crossed_water = crossed_water or w.ground(w.P.pos.x,w.P.pos.z) < 0.
	check(crossed_water and w.P.pos.z < 265.,"el jugador cruza el vado sin barreras nuevas")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	var route: Array[Vector2] = []
	for lane in ["hub","west","west_link","upper"]:
		for row: Array in layout.lanes[lane]:
			var q := Vector2(row[0],row[1])
			if route.is_empty() or q.distance_to(route.back()) >= 8.: route.append(q)
			if lane == "upper" and q.x > -77.: break
	route.append(Trail.OVERLOOK)
	_place(w,route[0],(route[1]-route[0]).normalized())
	check(_follow(w,route,2.05,false),"el sendero completo llega al Mirador del Pinar")
	var pool_y: float = w.get_meta("valley_water")._pool_y
	_place(w,Ravine.ROUTE[0],(Ravine.ROUTE[1]-Ravine.ROUTE[0]).normalized())
	var there := _follow(w,Ravine.ROUTE,.38,true)
	var back: Array = Ravine.ROUTE.duplicate()
	back.reverse()
	check(there and w.P.pos.y > pool_y+.65 and _follow(w,back,.38,true),
		"el ramal del barranco se recorre seco, de ida y vuelta")


func _follow(w, route: Array, tolerance: float, dry: bool) -> bool:
	for target: Vector2 in route:
		var reached := false
		for tick in range(850):
			var d := target-Vector2(w.P.pos.x,w.P.pos.z)
			if d.length() < tolerance:
				reached = true
				break
			w.P.yaw = atan2(d.x,d.y)
			_step(w)
			if dry and (w.P.swim or w.P.slide or not w.P.on_ground): return false
		if not reached:
			print("SOLIDEZ_RUTA atascada hacia ",target," desde ",w.P.pos)
			return false
	return true


func _stones(solids, w) -> void:
	var batch = solids.pebbles
	check(batch.stones.size() >= 6 and batch.stones.size() <= 21 and batch.multimesh.instance_count == batch.stones.size(),
		"las piedras jugables son un grupo acotado de instancias")
	if batch.stones.is_empty(): return
	var stone = batch.stones[0]
	var origin: Vector3 = stone.pos
	var rotation: Basis = stone.rotation
	var results: Array[Transform3D] = []
	for repeat in range(2):
		stone.pos = origin
		stone.rotation = rotation
		stone.velocity = Vector3.ZERO
		stone.grounded = true
		stone.moving = false
		batch.time_left = 0.
		_place(w,stone.home-Vector2.RIGHT*.93,Vector2.RIGHT)
		w.input.fw = 0.
		w.P.kick_cd = 0.
		w.P.kick_t = 0.
		Duel.kick(w)
		var air := false
		var bounced := false
		var kick_seen := false
		for tick in range(300):
			var previous: Vector3 = w.P.pos
			var falling: bool = stone.velocity.y < -1.
			w.events.clear()
			_step(w)
			for ev in w.events:
				kick_seen = kick_seen or ev.k == "kick"
			solids.tick(w,STEP,previous)
			air = air or stone.pos.y > w.ground(stone.pos.x,stone.pos.z)+.25
			bounced = bounced or (falling and stone.velocity.y > .1)
		var result := Transform3D(stone.rotation,stone.pos)
		if DisplayServer.get_name() != "headless":
			check(batch.multimesh.get_instance_transform(0).is_equal_approx(result),"la instancia dibujada sigue la física")
		check(kick_seen and air and bounced and stone.pos.distance_to(origin) > .45
			and not stone.rotation.is_equal_approx(rotation),"la patada nativa desplaza, gira y hace rebotar la instancia")
		check(not stone.moving and stone.velocity == Vector3.ZERO and stone.grounded
			and stone.pos.distance_to(origin) <= batch.REACH+.1,"la piedra se asienta dentro de su radio")
		results.append(result)
	check(results[0].is_equal_approx(results[1]),"la misma patada y los mismos pasos dan el mismo resultado")
	var resting: Vector3 = stone.pos
	_place(w,Vector2(resting.x-.75,resting.z),Vector2.RIGHT)
	for tick in range(75):
		var previous: Vector3 = w.P.pos
		w.events.clear()
		_step(w)
		solids.tick(w,STEP,previous)
	check(stone.pos.distance_to(resting) > .12,"el pie al caminar también empuja la piedra")
