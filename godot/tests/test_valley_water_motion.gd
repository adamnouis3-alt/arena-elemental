extends SceneTree

const Land := preload("res://landscape/valley_data.gd")
const Player := preload("res://scripts/sim/player_state.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const Motion := preload("res://landscape/water_motion.gd")
const DT := 1./60.
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	await process_frame
	game.ui.start_game()
	var w = game.world
	expect(w.has_meta("valley_water"),"el juego instala el agua física en Planta 1")
	if not w.has_meta("valley_water"):
		quit(1)
		return
	var water: Motion = w.get_meta("valley_water")
	var pool: Node3D = game.valley_renderer.trail_dressing.get_node("PozaDelBarranco")
	var sheet: MeshInstance3D = pool.get_node("AguaHorizontal")
	var vertices: PackedVector3Array = sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var main_component := vertices.size() == 72*3
	for pt in vertices:
		main_component = main_component and pt.x < -25. and pt.z <= -313.25
	expect(main_component,"la malla conserva 72 caras conectadas y excluye los dos fragmentos")
	var authored := float(pool.stats.level)-Land.WATER_LEVEL
	var pit := Vector2(-34.,-324.)
	var bottom := Land.ground(pit.x,pit.y)
	var surface := water.surface_at(pit,bottom)
	expect(is_equal_approx(surface,authored) and surface-bottom > 2.,
		"el nivel de natación coincide con la malla y conserva la profundidad real")
	var fragment := Vector2(-20.31,-315.20)
	expect(water.surface_at(fragment,Land.ground(fragment.x,fragment.y)) == INF,
		"el triángulo aislado tampoco cuenta como agua física")

	start_at(w,pit,surface+1.3)
	var entry_speed := 0.
	var splash := 0
	var correct_height := true
	for i in range(160):
		var before: Vector3 = w.P.pos
		var vy: float = w.P.vel.y
		Runner.update_player(w,DT,w.T)
		for event: Dictionary in w.events:
			if event.k != "water_entry": continue
			splash += 1
			correct_height = correct_height and is_equal_approx(event.p.y,authored) and event.f >= .28 and event.f <= 1.
			if before.y >= surface and w.P.pos.y < surface:
				entry_speed = absf(w.P.vel.y)/absf(vy-22.*DT)
		w.events.clear()
	expect(splash == 1 and correct_height and entry_speed > 0. and entry_speed < .65,
		"una sola salpicadura al cruzar la lámina y frenado de caída")
	expect(w.P.swim and absf(w.P.pos.y-(surface-.76)) < .05 and absf(w.P.vel.y) < .15,
		"el jugador flota cerca de la superficie alta")
	expect(w.P.pos.z-pit.y > .4 and w.P.vel.z > .2 and Vector2(w.P.vel.x,w.P.vel.z).length() <= .39,
		"corriente local acotada hacia el rebosadero")
	w.input.fw = 1.
	w.P.yaw = PI*.5
	for i in range(60): Runner.update_player(w,DT,w.T)
	var wake: Array = w.events.filter(func(event): return event.k == "water_wake")
	var wake_aligned := wake.size() >= 2 and wake.size() <= 5
	for event in wake:
		wake_aligned = wake_aligned and event.dir.x > .8 and absf(event.p.y-authored) < .001
	expect(wake_aligned,"la natación genera una estela espaciada en la dirección de avance")

	var river := Vector2(60.,293.)
	start_at(w,river,-.76)
	for i in range(120): Runner.update_player(w,DT,w.T)
	expect(w.P.swim and w.P.pos.x-river.x > .65 and w.P.vel.x > .55
		and Vector2(w.P.vel.x,w.P.vel.z).length() <= .73 and absf(w.P.pos.y+.76) < .05,
		"la corriente acotada de Pinewater actúa en el cauce real a nivel cero")

	var dry_with := walk(w,Vector2(7.5,349.),70)
	var west_with := walk(w,Vector2(26.,337.),1200)
	var east_with := walk(w,Vector2(382.,328.),1250)
	w.remove_meta("valley_water")
	var dry_before := walk(w,Vector2(7.5,349.),70)
	var west_before := walk(w,Vector2(26.,337.),1200)
	var east_before := walk(w,Vector2(382.,328.),1250)
	w.set_meta("valley_water",water)
	expect(dry_with == dry_before and not dry_with.wet and not dry_with.effects,
		"el movimiento en tierra coincide exactamente con la simulación previa")
	expect(west_with == west_before and west_with.wet and not west_with.effects and west_with.pos.z < 265.,
		"el vado oeste se cruza con el mismo movimiento y sin empuje")
	expect(east_with == east_before and east_with.wet and not east_with.effects and east_with.pos.z < 263.,
		"el vado este se cruza con el mismo movimiento y sin empuje")

	start_at(w,Vector2(26.,337.))
	w.P.yaw = PI
	w.input.fw = 1.
	for i in range(1200): Runner.update_player(w,DT,w.T)
	var reached := 0
	for dest: Vector2 in [Vector2(22,227),Vector2(10,205),Vector2(-35,162),Vector2(-82,157),
			Vector2(-134,152),Vector2(-184,146),Vector2(-219,139),Vector2(-270,97),Vector2(-304,83)]:
		for i in range(1120):
			var dir := dest-Vector2(w.P.pos.x,w.P.pos.z)
			if dir.length() < 1.9:
				reached += 1
				break
			w.P.yaw = atan2(dir.x,dir.y)
			w.input.run = reached%3 == 2
			Runner.update_player(w,DT,w.T)
	expect(reached == 9,"se recorre la ruta oeste existente desde el vado")
	game.queue_free()
	await process_frame
	print("VALLEY_WATER_TOTAL ",passed," correctas, ",failed," fallidas")
	quit(int(failed > 0))

func start_at(w, pt: Vector2, y := INF) -> void:
	w.P = Player.new()
	w.P.pos = Vector3(pt.x,Land.ground(pt.x,pt.y)+.08 if y == INF else y,pt.y)
	w.input.fw = 0.
	w.input.st = 0.
	w.input.run = false
	w.events.clear()

func walk(w, start: Vector2, ticks: int) -> Dictionary:
	start_at(w,start)
	w.P.yaw = PI
	w.input.fw = 1.
	var wet := false
	var effects := false
	for i in range(ticks):
		Runner.update_player(w,DT,w.T)
		wet = wet or Land.ground(w.P.pos.x,w.P.pos.z) < 0.
		for event: Dictionary in w.events:
			effects = effects or event.k == "water_entry" or event.k == "water_wake"
		w.events.clear()
	return {"pos":w.P.pos,"vel":w.P.vel,"wet":wet,"effects":effects}

func expect(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("VALLEY_WATER_PASS ",label)
	else:
		failed += 1
		push_error("VALLEY_WATER_FAIL "+label)
