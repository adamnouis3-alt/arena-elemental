## Capturas del movimiento anime del héroe (no es un test): Anime Dash a mitad, cada acrobacia aérea a mitad de
## giro y la caída libre, con la cámara del juego. Uso (desde godot/):
##   Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1280x720 --script res://tools/shot_moves.gd -- out=C:/ruta
extends SceneTree

var out := "user://shots_moves"
var main: Node = null
var _step := 0
var _wait := 0
var _i := 0
const SHOTS := ["dash", "giro_lateral", "voltereta", "giro360", "combate", "estela", "caida"]
const DASH_FRAMES := 9 # 0,15 s: en plena zancada y con imágenes residuales detrás


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)


func _process(_dt: float) -> bool:
	match _step:
		0:
			if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
				_step = 1
				_wait = 60
		1:
			_wait -= 1
			if _wait <= 0:
				if main.ui.start.visible:
					main.ui.start_game()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				var w = main.world
				w.P.adm.god = true
				w.P.adm.noai = true
				load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
				w.P.yaw = 0.6 # la cámara ve al héroe de lado y un poco por detrás
				w.P.pitch = 0.05
				_step = 2
				_wait = 90
		2:
			_wait -= 1
			if _wait <= 0:
				if _i >= SHOTS.size():
					print("SHOTS: hecho")
					return true
				_start(String(SHOTS[_i]))
				_step = 3
		3:
			_wait -= 1
			if _wait <= 0:
				var p := out.path_join("%s.png" % SHOTS[_i])
				root.get_texture().get_image().save_png(p)
				print("SHOTS: ", p)
				_i += 1
				_step = 2
				_wait = 40
	return false


func _start(k: String) -> void:
	var w = main.world
	var P = w.P
	P.st = 100.0
	P.dash_cd = 0.0
	var fwd := Vector3(sin(P.yaw + 1.2), 0, cos(P.yaw + 1.2)) # de lado respecto a la cámara
	match k:
		"dash":
			P.face = atan2(fwd.x, fwd.z)
			w.input.fw = 0.0
			w.dash()
			_wait = DASH_FRAMES
		"caida":
			P.pos.y += 40.0
			P.on_ground = false
			P.vel = Vector3.ZERO
			P.air_t = 0.0
			_wait = 70
		_:
			P.on_ground = true
			P.vel = fwd * 11.0
			P.vel.y = 7.8
			P.on_ground = false
			P.face = atan2(fwd.x, fwd.z)
			P.trick = k
			P.trick_t = 0.0
			P.trick_dur = 0.6
			_wait = 17 # mitad del giro
