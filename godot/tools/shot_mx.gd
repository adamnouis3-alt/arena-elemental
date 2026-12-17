## Capturas del cuerpo solo-Mixamo en MODO JUGADOR (el mismo camino que el juego en vivo: _process → update_gait → animate).
## Uso: <godot> --path godot --script res://tools/shot_mx.gd -- <carpeta> <modo> [azimut] [distancia]
## Secuencias: runatk<0-5> (golpe trotando) · zigzag (carrera relajada cambiando de rumbo) · feint (tajo → finta a superior → estocada)
##   · after (golpe y luego andar: guardia unos segundos y vuelta al paso relajado). Hacen 24 capturas repartidas.
## Prefijo fist_ (sin arma: fist_atk0…fist_atk5, fist_strafe, fist_feint…). Prefijo crouch_ (agachado): crouch_idle, crouch_walk, crouch_back, crouch_left, crouch_right, crouch_atk2…
## Modos: idle · walk · run · back · left · right · atk<0-5> (quieto) · atkwalk<0-5> (andando) · two (dos manos, sigue con atk/walk…)
extends "res://tools/combat_viewer.gd"

var out_dir := "/tmp/shot_mx/"
var what := "idle"
var az := .55 # grados de la cámara respecto al frente del personaje (rad)
var dist := 3.0
var spf := 1.0 / 60.0
var cam_h := float(OS.get_environment("MX_CAMH")) if OS.has_environment("MX_CAMH") else 1.05

func _initialize() -> void:
	super._initialize()
	scripted = true
	var args := OS.get_cmdline_user_args()
	out_dir = args[0].rstrip("/") + "/"
	what = args[1]
	if args.size() > 2: az = float(args[2])
	if args.size() > 3: dist = float(args[3])
	DirAccess.make_dir_recursive_absolute(out_dir)
	target_root.hide()
	_run()

func _process(_dt: float) -> bool:
	var r := super._process(spf)
	if OS.has_environment("MX_FEET"): # pies en el mundo, para medir cuánto patina el pie apoyado
		var sk: Skeleton3D = hero.skeleton
		var out := "FT"
		for n in ["Foot.L", "Foot.R"]:
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
			out += " %.4f %.4f %.4f" % [p.x, p.y, p.z]
		print(out + " %.3f" % actor_velocity.length())
	target_root.hide()
	var h: float = hero.rotation.y
	var look := actor_at + Vector3(0, cam_h, 0)
	camera.position = look + Vector3(sin(h + az), .1, cos(h + az)) * dist
	camera.look_at(look)
	return r

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir + name_ + ".png")

## Guion por tiempo: [segundo, acción]. Acciones: Vector2 = mover (cámara), "jog"/"walk", número = golpe, "q" = cancelar.
var spin := 0.0
var spin_a := 0.0
func _sequence(w: String) -> void:
	var plan := []
	var total := 3.0
	if w.begins_with("runatk"):
		plan = [[0.0, "jog"], [0.0, Vector2(0, 1)], [1.2, int(w.substr(6))]]
		total = 2.6
	elif w == "zigzag":
		plan = [[0.0, "jog"], [0.0, Vector2(0, 1)], [1.0, Vector2(1, 0)], [1.8, Vector2(0, -1)], [2.6, Vector2(-1, 0)], [3.4, Vector2(0, 1)]]
		total = 4.2
	elif w == "feint":
		plan = [[0.0, Vector2.ZERO], [0.4, 0], [0.5, 2], [0.62, 4]]
		total = 2.0
	elif w == "strafe": # en guardia tras un golpe: adelante, derecha, atrás, izquierda, diagonal
		plan = [[0.0, Vector2.ZERO], [0.2, 0], [0.9, Vector2(0, 1)], [1.5, Vector2(1, 0)], [2.1, Vector2(0, -1)], [2.7, Vector2(-1, 0)], [3.3, Vector2(.7, .7)]]
		total = 3.9
	elif w == "ramp": # relajado: andar → trotar → esprintar → frenar
		plan = [[0.0, Vector2(0, 1)], [1.2, "jog"], [2.4, "sprint"], [3.8, Vector2.ZERO]]
		total = 4.8
	elif w.begins_with("circle"): # vueltas: el mando gira sin parar (en el sentido de las agujas y luego al revés)
		var gait := w.substr(6)
		plan = [[0.0, Vector2(0, 1)], [0.0, "jog" if gait == "run" else ("sprint" if gait == "sprint" else "walk")], [0.8, "spin+"], [3.6, "spin-"]]
		total = 6.0
	elif w == "after":
		plan = [[0.0, Vector2.ZERO], [0.3, 0], [1.2, Vector2(0, 1)], [3.0, Vector2(1, 0)]]
		total = 6.5
	await _frames(20)
	var steps := int(total / spf)
	var per := float(steps) / 24.0
	var next := 0.0
	var k := 0
	for f in steps:
		var t := f * spf
		while k < plan.size() and float(plan[k][0]) <= t:
			var a = plan[k][1]
			if a is Vector2: fake_move = a
			elif a is String and a == "jog": jogging = true
			elif a is String and a == "walk": jogging = false
			elif a is String and a == "sprint": sprint_forced = true
			elif a is String and a == "spin+": spin = 2.2
			elif a is String and a == "spin-": spin = -2.2
			elif a is String and a == "q": attack.t = attack.dur
			else: _attack_input(int(a))
			k += 1
		if spin != 0.0:
			spin_a += spin * spf
			fake_move = Vector2(sin(spin_a), cos(spin_a))
		await process_frame
		if OS.has_environment("MX_TRACE") and f % 3 == 0:
			var fightw := 0.0
			for tg in hero.loco_w:
				if not String(tg).begins_with("e_"): fightw += float(hero.loco_w[tg])
			print("TR t=%.2f spd=%.2f fight_k=%.2f fight_clips=%.2f turnw=%.2f rev=%s lean=%s" % [t, actor_velocity.length(), hero.fight_k, fightw, hero.turnw, hero.rev_on, lean])
		if float(f) >= next:
			await _shot("%s_%02d" % [what, int(next / per)])
			next += per

func _run() -> void:
	await _frames(4)
	_leave_movement()
	_set_capture(true)
	target_root.hide()
	panel.hide()
	live_hint.hide()
	yaw = PI # el personaje mira a +Z
	var w := what
	if w.begins_with("two"):
		hero.toggle_two_hand()
		w = w.substr(3) if w.length() > 3 else "idle"
	if w.begins_with("bow"): # arco: bowidle, bowwalk, bowrun, bowback, bowleft, bowright, bowaim (tensa, aguanta y suelta)
		hero.toggle_bow()
		w = w.substr(3) if w.length() > 3 else "idle"
	if w.begins_with("aim") and w != "aim" and w != "aimtrans" and w != "aimrel" and w != "aimfull": # aimwalk, aimrun, aimleft, aimright, aimback: tensado y moviéndose
		var mv := w.substr(3)
		await _frames(30)
		hero.bow_held = true
		fake_move = {"walk": Vector2(0, 1), "run": Vector2(0, 1), "back": Vector2(0, -1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}.get(mv, Vector2.ZERO)
		if mv == "run": jogging = true
		await _frames(40)
		for k in 8:
			await _shot("%s_%d" % [what, k])
			await _frames(6)
		quit()
		return
	if w == "aimfull": # tensión máxima: una sola captura (para comparar ajustes)
		await _frames(20)
		hero.bow_held = true
		if OS.has_environment("MX_POLE"):
			var pv := OS.get_environment("MX_POLE").split(",")
			hero.pole_r = Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
		if OS.has_environment("MX_RETRACT"): hero.retract = float(OS.get_environment("MX_RETRACT"))
		await _frames(90)
		await _shot(what)
		quit()
		return
	if w == "aimrel": # tensa, suelta y fotograma a fotograma lo que viene después (retroceso y vuelta a la postura normal)
		await _frames(30)
		hero.bow_held = true
		await _frames(100)
		hero.bow_release()
		for k in 16:
			await _shot("%s_%02d" % [what, k])
			await _frames(4)
		quit()
		return
	if w == "aimtrans": # de la postura normal a tensar, un fotograma cada 5 (a 60 fps)
		await _frames(30)
		hero.bow_held = true
		for k in 12:
			await _shot("%s_%02d" % [what, k])
			await _frames(9)
		quit()
		return
	if w == "aim":
		if OS.has_environment("MX_POLE"):
			var pv := OS.get_environment("MX_POLE").split(",")
			hero.pole_r = Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
		if OS.has_environment("MX_RETRACT"): hero.retract = float(OS.get_environment("MX_RETRACT"))
		if OS.has_environment("MX_PITCH"): hero.aim_pitch = float(OS.get_environment("MX_PITCH"))
		await _frames(30)
		hero.bow_held = true
		var ph := 0
		for f in 150:
			await process_frame
			if f == 110: hero.bow_release()
			if f % 10 == 0 and f < 150:
				await _shot("%s_%02d" % [what, ph])
				ph += 1
		quit()
		return
	if w.begins_with("fist"): # sin arma (puños)
		hero.toggle_unarmed()
		w = w.substr(5) if w.length() > 5 else "idle"
	if w.begins_with("crouch"):
		crouch_forced = true
		w = w.substr(7) if w.length() > 7 else "idle"
	if w.begins_with("run_") and w != "run": # crouch_run_<dir>: corriendo agachado
		sprint_forced = true
		w = w.substr(4)
	var moves := {"walk": Vector2(0, 1), "run": Vector2(0, 1), "back": Vector2(0, -1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	var n := 10
	var gap := 5
	if w == "idle" or moves.has(w):
		fake_move = moves.get(w, Vector2.ZERO)
		if w == "run": jogging = true
		await _frames(30)
		for k in n:
			await _shot("%s_%d" % [what, k])
			await _frames(gap)
	elif w.begins_with("runatk") or w in ["zigzag", "feint", "after", "strafe", "ramp", "circlewalk", "circlerun", "circlesprint"]:
		await _sequence(w)
	elif w.begins_with("mv"): # a dos manos: mvsl, mvhold, mvov, mvpk, mvq, mvsp, mvr, mvf (los botones de TWO_MOVES)
		await _frames(30)
		_two_attack(w.substr(2))
		if w == "mvhold": lmb_t = -1.0
		var stp := int(ceil(float(attack.dur) / spf)) + 20
		var prr := float(stp) / 12.0
		var nxx := 0.0
		var want_f: PackedStringArray = OS.get_environment("MX_SHOTS").split(",") if OS.has_environment("MX_SHOTS") else PackedStringArray()
		for f in stp:
			await process_frame
			if want_f.size() > 0:
				if str(f) in want_f: await _shot("%s_f%03d" % [what, f])
			elif float(f) >= nxx:
				await _shot("%s_%02d" % [what, int(nxx / prr)])
				nxx += prr
	elif w.begins_with("clip_"):
		if w.begins_with("clip_c_g"): hero.toggle_two_hand()
		await _frames(20)
		_attack_input(0)
		attack.ty = "x_" + w.substr(5)
		var st := int(ceil(float(attack.dur) / spf)) + 20
		var pr := float(st) / 12.0
		var nx := 0.0
		for f in st:
			await process_frame
			if float(f) >= nx:
				await _shot("%s_%02d" % [what, int(nx / pr)])
				nx += pr
	elif w.begins_with("atkwalk") or w.begins_with("atk"):
		var walking := w.begins_with("atkwalk")
		var idx := int(w.trim_prefix("atkwalk" if walking else "atk"))
		fake_move = Vector2(0, 1) if walking else Vector2.ZERO
		await _frames(30)
		_attack_input(idx)
		var steps := int(ceil(float(attack.dur) / spf)) + 20
		var per := float(steps) / 12.0
		var next := 0.0
		for f in steps:
			await process_frame
			if float(f) >= next:
				await _shot("%s_%02d" % [what, int(next / per)])
				next += per
	quit()
