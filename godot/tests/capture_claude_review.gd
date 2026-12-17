extends SceneTree
## Capturas de revisión (arbustos, ganado y aves) con la partida en marcha.
## --rendering-method forward_plus --rendering-driver vulkan --resolution 1600x900
## --script res://tests/capture_claude_review.gd -- --valle [--tomas=arbustos,ganado,aves]
## Guarda JPG en res://_claude_review/capturas/.
const Land := preload("res://landscape/valley_data.gd")
const OUT := "res://_claude_review/capturas/"

class Walker extends "res://scripts/game/main.gd":
	var walk := false
	var goal := Vector2.ZERO
	var sneak := false
	func _read_keys() -> void:
		var p = world.P
		var heading := goal - Vector2(p.pos.x, p.pos.z)
		if walk and heading.length_squared() > .25:
			p.yaw = atan2(heading.x, heading.y)
		world.input = {
			"fw": 1.0 if walk and heading.length_squared() > .25 else 0.0,
			"st": 0.0, "run": false, "up": false, "down": false,
			"crouch": sneak, "guard": false, "use": false, "atk": false,
		}

var game
var cam: Camera3D
var shots := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	game = load("res://scenes/main.tscn").instantiate()
	game.set_script(Walker)
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.arrival_t = -1.
	game._apply_valley_light(0)
	game.hud.hide()
	cam = Camera3D.new()
	cam.far = 1500.
	cam.fov = 55.
	game.add_child(cam)
	var which := "arbustos,ganado,aves"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tomas="): which = a.substr(8)
	if "arbustos" in which: await bushes()
	if "ganado" in which: await livestock()
	if "aves" in which: await birds()
	print("CAPTURAS hechas=", shots)
	quit(0)

func put_player(p: Vector2) -> void:
	var P = game.world.P
	P.pos = Vector3(p.x, Land.ground(p.x, p.y) + .065, p.y)
	P.vel = Vector3.ZERO

func frames(n: int, from := Vector3.INF, at := Vector3.INF) -> void:
	for i in n:
		await process_frame
		if from != Vector3.INF:
			cam.look_at_from_position(from, at)
			cam.make_current()

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var p := ProjectSettings.globalize_path(OUT + name + ".jpg")
	root.get_texture().get_image().save_jpg(p, .92)
	shots += 1
	print("CAPTURA ", p)

func g3(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, Land.ground(p.x, p.y) + h, p.y)

# ---------------------------------------------------------------- arbustos
func bushes() -> void:
	var w = game.world
	var start := Vector2(7.5, 333.)
	var best := -1
	var bd := INF
	for i in w.bushes.size():
		var b: Dictionary = w.bushes[i]
		var d := Vector2(b.x, b.z).distance_to(start)
		# una mata con vecinas, en llano
		if d < bd and d > 12.:
			bd = d; best = i
	var b: Dictionary = w.bushes[best]
	var c := Vector2(b.x, b.z)
	print("CAPTURA arbusto=", best, " pos=", c, " escala=", b.s)
	put_player(c + Vector2(9., 9.))
	await frames(40, g3(c + Vector2(4.2, 3.4), 1.6), g3(c, .55))
	await shot("arbusto_cerca")
	await frames(10, g3(c + Vector2(14., 11.), 4.5), g3(c, .4))
	await shot("arbustos_grupo")
	# El jugador lo atraviesa: la mata se abre y se sacude.
	put_player(c + Vector2(-3.2, -.6))
	game.goal = c + Vector2(3.5, .7)
	game.walk = true
	await frames(26, g3(c + Vector2(1.5, 4.6), 1.5), g3(c, .6))
	await shot("arbusto_atravesado")
	await frames(14, g3(c + Vector2(1.5, 4.6), 1.5), g3(c, .6))
	await shot("arbusto_atravesado_2")
	game.walk = false
	# Agachado dentro de la mata: escondite.
	put_player(c)
	game.sneak = true
	await frames(30, g3(c + Vector2(3.5, 3.), 1.7), g3(c, .5))
	await shot("arbusto_escondite")
	game.sneak = false

# ---------------------------------------------------------------- ganado
func livestock() -> void:
	var herd = game.get("valley_livestock")
	if herd == null:
		print("CAPTURA ganado ausente")
		return
	for spot: Dictionary in herd.review_spots():
		put_player(spot.player)
		await frames(int(spot.get("wait", 60)), spot.cam, spot.at)
		if spot.has("walk"):
			game.goal = spot.walk
			game.walk = true
			await frames(int(spot.get("walk_frames", 90)), spot.cam, spot.at)
			game.walk = false
		await shot(spot.name)
		print("CAPTURA_ESTADO ", spot.name, " ", herd.herd_states())

# ---------------------------------------------------------------- aves
func birds() -> void:
	var flock = game.get("valley_birds")
	if flock == null:
		print("CAPTURA aves ausentes")
		return
	for spot: Dictionary in flock.review_spots():
		put_player(spot.player)
		if spot.has("walk"):
			game.goal = spot.walk
			game.walk = true
		await frames(int(spot.get("wait", 60)), Vector3.INF)
		var view: Array = flock.review_view(spot)
		await frames(3, view[0], view[1])
		game.walk = false
		await shot(spot.name)
		print("CAPTURA_ESTADO ", spot.name, " ", flock.flock_state())
