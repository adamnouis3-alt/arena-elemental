## Capturas de las poses del héroe (no es un test): quieto con el arma, quieto con el arma envainada, vuelo
## estacionario, lento y rápido, cada acrobacia de vuelo y el salto (subida, caída y aterrizaje), con la cámara del
## juego. Guarda la pantalla entera y un recorte alrededor del héroe (<nombre>_c.png). Uso (desde godot/):
##   Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1280x720 --script res://tools/shot_poses.gd -- out=C:/ruta [solo=a,b]
## Cada toma: [nombre, preparación, fotogramas de espera, ángulo de cámara respecto al héroe].
extends SceneTree

const HV := preload("res://scripts/game/hero_visual.gd")

var out := "user://shots_poses"
var solo: Array = []
var main: Node = null
var _step := 0
var _wait := 0
var _i := 0
var _shots: Array = []
var _hold := {} # entrada mantenida durante la toma

const TOMAS := [
	["idle_arma", 90], ["idle_envainada", 90], ["vuelo_quieto", 100], ["vuelo_lento", 100], ["vuelo_rapido", 110],
	["vuelo_giro", 70], ["vuelo_frena", 18], ["vuelo_tr_barrel", 0], ["vuelo_tr_drill", 0], ["vuelo_tr_flip", 0],
	["vuelo_tr_turn", 0], ["vuelo_tr_impulse", 0], ["salto_sube", 7], ["salto_cima", 22], ["salto_cae", 40],
	["aterriza", 0], ["idle_arma_frente", 90], ["idle_envainada_frente", 90], ["idle_arma_lado", 90],
	["aire_h", 0], ["aire_up", 0], ["aire_down", 0], ["aire_lunge", 0], ["aire_flip", 0], ["aire_spin", 0],
	["aire_combo", 0], ["aire_h_amago", 0], ["aire_h_fin", 0], ["aire_h_frente", 0],
	["corre_ninja_lado", 45], ["corre_ninja_lado2", 50], ["corre_ninja_3q", 45], ["corre_espada_lado", 45],
	["corre_espada_lado2", 50], ["corre_espada_3q", 45], ["corre_espada_atras", 45], ["esprint_ninja", 55],
	["esprint_espada", 55], ["corre_ninja_lado3", 54], ["corre_ninja_lado4", 58], ["corre_espada_lado3", 54], ["corre_espada_lado4", 58], ["menu_eq", 40], ["menu_bag", 30], ["menu_quest", 30], ["menu_map", 30], ["menu_eq_cmp", 40]]
## Ataques en vuelo: [tipo, fuerte, encadenado, combo previo (P.combo), momento: "golpe" / "amago" / "fin", ángulo]
const AIRE := {"aire_h": ["sl", false, false, 0, "golpe", 0.75], "aire_up": ["sl", false, false, 1, "golpe", 0.75],
	"aire_down": ["ov", false, false, 0, "golpe", 0.75], "aire_lunge": ["pk", false, false, 0, "golpe", 0.5],
	"aire_flip": ["sl", true, false, 1, "golpe", 0.5], "aire_spin": ["sl", true, false, 0, "golpe", 0.75],
	"aire_combo": ["sl", false, true, 1, "golpe", 0.75], "aire_h_amago": ["sl", false, false, 0, "amago", 0.75],
	"aire_h_fin": ["sl", false, false, 0, "fin", 0.75], "aire_h_frente": ["sl", false, false, 0, "golpe", 1.0]}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		if a.begins_with("solo="):
			solo = Array(a.substr(5).split(","))
	for t in TOMAS:
		if solo.is_empty() or solo.has(t[0]):
			_shots.append(t)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)


func _process(_dt: float) -> bool:
	if main != null and main.world != null and _step >= 2:
		var w = main.world
		w.P.mp = 100.0
		w.P.st = 100.0
		w.P.yaw += _spin
	if OS.get_cmdline_user_args().has("nohud") and main != null and main.get("ui") != null and main.ui != null:
		main.ui.hud.visible = false # imágenes limpias (noticias del menú)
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
				w.P.pitch = 0.05
				_step = 2
				_wait = 90
		2:
			_wait -= 1
			if _wait <= 0:
				if _i >= _shots.size():
					print("POSES: hecho")
					return true
				_step = 3 # _start puede cambiarlo (aterrizaje, acrobacia de vuelo)
				_start(String(_shots[_i][0]))
		3:
			_wait -= 1
			if _wait <= 0:
				_save(String(_shots[_i][0]))
				_i += 1
				_reset()
				_step = 2
				_wait = 50
		4: # aterrizaje: unos fotogramas después de tocar el suelo
			if main.world.P.on_ground:
				_wait -= 1
				if _wait <= -4:
					_wait = 0
					_step = 3
		5: # acrobacia de vuelo: tras un rato volando se lanza y se captura a mitad
			_wait -= 1
			if _wait <= 0:
				var P = main.world.P
				if P.get("ftrick") == null:
					print("POSES: sin acrobacias de vuelo en esta versión")
					_wait = 0
				else:
					load("res://scripts/sim/player_sim.gd").start_ftrick(main.world, _trick_name)
					_wait = 0
					_step = 6
					return false
				_step = 3
		7: # ataque en vuelo: espera al momento pedido por el propio tiempo del golpe
			var A = main.world.P.atk
			var cfg: Array = AIRE[_aire]
			if A == null:
				_wait -= 1
				if String(cfg[4]) != "fin" or _wait <= -12: # «fin»: ~0,2 s después de acabar, ya en vuelo
					_step = 3
					_wait = 0
			elif String(cfg[4]) == "amago" and float(A.t) >= float(A.wu) * 0.97:
				_step = 3
				_wait = 0
			elif String(cfg[4]) == "golpe" and float(A.t) >= float(A.wu) + float(A.rl) * 0.4:
				_step = 3
				_wait = 0
		8: # ataque en vuelo: vuela un rato quieto y lanza el golpe
			_wait -= 1
			if _wait <= 0:
				var w = main.world
				var cfg: Array = AIRE[_aire]
				var M = load("res://scripts/sim/melee.gd")
				w.P.yaw = w.P.face + PI * float(cfg[5])
				w.P.atk_cd = 0.0
				if bool(cfg[2]): # encadenado: lanza uno antes y encadena el siguiente
					w.P.combo = 0
					M.start(w, "sl", false)
					w.P.atk = null
				w.P.combo = int(cfg[3])
				M.start(w, String(cfg[0]), bool(cfg[1]), bool(cfg[2]))
				_step = 7
				_wait = 0
		6: # a mitad de la acrobacia (por su propio tiempo, no por fotogramas: capturando va a menos FPS)
			var P = main.world.P
			if String(P.ftrick) == "" or float(P.ftrick_t) >= float(P.ftrick_dur) * float(OS.get_environment("TRICK_AT") if OS.get_environment("TRICK_AT") != "" else "0.5"):
				_step = 3
	return false


func _save(nm: String) -> void:
	if OS.get_cmdline_user_args().has("debug"):
		var Pd = main.world.P
		print("DBG clip=", main.hero._clips.cur, " bank=", snappedf(main.hero._clips._bank, 0.01), " turn=", snappedf(main.hero._turn, 0.01), " w=", main.hero._clips.w, " ftrick=", Pd.ftrick, " t=", Pd.ftrick_t, "/", Pd.ftrick_dur, " st=", HV.state_of(Pd).get("ftrick"))
		var hmd = main.hero.model
		for wn in ["w_back", "w_hand", "w_hand_l", "s_back", "s_hand"]:
			var nd = hmd.get(wn)
			if nd != null:
				print("DBG arma ", wn, " visible=", nd.is_visible_in_tree(), " padre=", nd.get_parent().name, " pos=", nd.global_position - Pd.pos)
		print("DBG ", nm, " fly=", Pd.fly, " y=", snappedf(Pd.pos.y, 0.01), " g=", snappedf(main.world.ground_at(Pd.pos.x, Pd.pos.z, Pd.pos.y), 0.01), " vel=", Pd.vel, " hs=", Pd.hs)
	var img := root.get_texture().get_image()
	img.save_png(out.path_join("%s.png" % nm))
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var P = main.world.P
	if cam != null:
		var c := cam.unproject_position(P.pos + Vector3(0, 0.95, 0))
		var d := cam.global_position.distance_to(P.pos)
		var half := int(clampf(900.0 / maxf(d, 1.0), 120.0, 340.0))
		var r := Rect2i(int(c.x) - half, int(c.y) - half, half * 2, half * 2).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
		if r.size.x > 20 and r.size.y > 20:
			var cr := img.get_region(r)
			cr.resize(480, int(480.0 * r.size.y / r.size.x))
			cr.save_png(out.path_join("%s_c.png" % nm))
	print("POSES: ", nm)


## Teclas físicas mantenidas (main.gd _read_keys las lee cada fotograma): D vuela de lado, Espacio es el turbo.
func _keys(ks: Array, on: bool) -> void:
	for k in ks:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = on
		Input.parse_input_event(e)


func _reset() -> void:
	var w = main.world
	if main.ui.inv.visible:
		main.ui.close_panels()
	_keys([KEY_D, KEY_A, KEY_W, KEY_S, KEY_SPACE], false)
	_hold = {}
	_spin = 0.0
	for k in w.input:
		w.input[k] = false if w.input[k] is bool else 0.0
	if w.P.fly:
		load("res://scripts/sim/player_sim.gd").set_fly(w, false)
	w.P.remove_meta("sheathed")
	if w.P.get("ftrick") != null:
		w.P.ftrick = ""


func _fly_to(w, h: float) -> void:
	var P = w.P
	P.pos.y += h
	load("res://scripts/sim/player_sim.gd").set_fly(w, true)
	P.vel = Vector3.ZERO


## La cámara mira desde un lado del rumbo: strafe (st) para volar de lado respecto a ella.
func _start(k: String) -> void:
	var w = main.world
	var P = w.P
	_wait = int(_shots[_i][1])
	if AIRE.has(k):
		_fly_to(w, 8.0)
		_aire = k
		_wait = 70
		_step = 8
		return
	if k.begins_with("corre_") or k.begins_with("esprint_"): # carreras (hero_moves.py): ninja envainada, espadachín con la hoja
		if k.contains("ninja"):
			P.set_meta("sheathed", true)
		var ks: Array = [KEY_D]
		if k.ends_with("_3q"):
			ks = [KEY_S, KEY_D]
		elif k.ends_with("_atras"):
			ks = [KEY_W, KEY_A]
		if k.begins_with("esprint_"):
			ks.append(KEY_SPACE)
		_keys(ks, true)
		return
	if k.begins_with("menu_"): # menú de inventario abierto en una pestaña
		P.inv["espada"] = int(P.inv.get("espada", 0)) + 1
		P.inv["armcuero"] = int(P.inv.get("armcuero", 0)) + 1
		main.ui.open_inv()
		w.set_meta("iv_tab", k.substr(5).replace("_cmp", ""))
		if k.ends_with("_cmp"):
			main.ui.inv.sel = "espada"
			main.ui.inv.compare = true
		main.ui.inv.refresh_inv(w)
		return
	match k:
		"idle_arma_frente":
			P.yaw = P.face + PI
		"idle_envainada_frente":
			P.set_meta("sheathed", true)
			P.yaw = P.face + PI
		"idle_arma_lado":
			P.yaw = P.face + PI * 0.5
		"idle_arma":
			P.yaw = P.face + PI * 0.75 # de frente y un poco de lado
		"idle_envainada":
			P.set_meta("sheathed", true)
			P.yaw = P.face + PI * 0.75
		"vuelo_quieto":
			_fly_to(w, 6.0)
			P.yaw = P.face + PI * 0.7
		"vuelo_lento":
			_fly_to(w, 6.0)
			_keys([KEY_D], true)
		"vuelo_rapido":
			_fly_to(w, 6.0)
			_keys([KEY_D, KEY_W, KEY_SPACE], true)
		"vuelo_giro": # vuela hacia delante mientras la cámara gira: el rumbo cambia y el cuerpo se inclina
			_fly_to(w, 6.0)
			_keys([KEY_W], true)
			_spin = 0.035
			P.f_cd = 99.0
		"vuelo_frena":
			_fly_to(w, 6.0)
			P.vel = Vector3(sin(P.yaw - PI / 2), 0, cos(P.yaw - PI / 2)) * -20.0
		"aterriza":
			P.pos.y += 5.0
			P.vel = Vector3.ZERO
			P.on_ground = false
			_wait = 1
			_step = 4
		_:
			if k.begins_with("vuelo_tr_"):
				_fly_to(w, 8.0)
				_keys([KEY_D, KEY_SPACE], true)
				_wait = 60
				_trick_name = k.substr(9)
				_step = 5
				return
			if k.begins_with("salto"):
				P.yaw = P.face + PI * 0.5
				w.jump_press()


var _trick_name := ""
var _aire := ""
var _spin := 0.0 # rad/fotograma que gira la cámara (y con ella el rumbo) en la toma de giro


