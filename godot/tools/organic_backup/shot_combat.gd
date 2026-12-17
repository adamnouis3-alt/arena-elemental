## Capturas automáticas del laboratorio de espada: marchas (desnudo frente al elfo armado) y los seis tajos.
## Uso: <godot> --path godot --script res://tools/shot_combat.gd -- <carpeta de salida> [gaits|attacks|all]
extends "res://tools/organic_backup/combat_viewer.gd"

var out_dir := "/tmp/shot_combat/"
var what := "all"
var spf := 1.0 / 60.0

func _initialize() -> void:
	super._initialize()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0].rstrip("/") + "/"
	if args.size() > 1:
		what = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run()

var view_yaw := PI + .55
var view_pitch := .12
var view_dist := 3.4
var hand_cam := false
var hand_yaw := 0.6
var hand_dist := 1.5

func _process(_dt: float) -> bool:
	var r := super._process(spf) # paso fijo: capturas repetibles
	if hand_cam: # cámara pegada al hombro y la mano de la espada
		var sk: Skeleton3D = hero.skeleton
		var hand := sk.to_global(sk.get_bone_global_pose(sk.find_bone("Hand.R")).origin)
		var sh := sk.to_global(sk.get_bone_global_pose(sk.find_bone("UpperArm.R")).origin)
		var look := (hand + sh) * .5 + Vector3(0, .08, 0)
		var yw: float = hero.rotation.y + hand_yaw
		camera.position = look + Vector3(sin(yw) * .98, .22, cos(yw) * .98) * hand_dist
		camera.look_at(look)
	return r

func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir + name_ + ".png")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	await _frames(4)
	if what == "all" or what == "gaits":
		_open_movement()
		for g in 3:
			_select_preview_gait(g)
			for v in 2:
				yaw = [0.0, 1.0][v]
				pitch = .12
				distance = 5.2
				_select_preview_gait(g)
				await _frames(12)
				for k in 8:
					await _shot("gait%d_v%d_%d" % [g, v, k])
					await _frames(5 + g)
	if what == "unarmed":
		hero.unarmed = true
		_open_movement()
		for g in 3:
			_select_preview_gait(g)
			yaw = PI * .5
			pitch = .08
			distance = 3.8
			await _frames(16 + 3 * g)
			for k in 4:
				await _shot("un%d_%d" % [g, k])
				await _frames(4 + g)
	if what == "bow":
		_leave_movement()
		_set_capture(true)
		attack.t = attack.dur
		hero.toggle_bow()
		yaw = actor_heading - PI * .5 - .6
		pitch = .12
		distance = 3.2
		await _frames(30)
		await _shot("bow0")
		hero.bow_held = true
		for k in 4:
			await _frames(20)
			await _shot("bow%d" % (k + 1))
		hero.bow_release()
		await _frames(10)
		await _shot("bow5")
		await _frames(20)
		await _shot("bow6")
		print("arrows ", hero.arrows.size())
	if what == "shoulders":
		_open_movement()
		for f in [1.0, .5, 0.0]:
			hero.shoulder_k = f
			for g in 3:
				_select_preview_gait(g)
				yaw = PI * .5
				pitch = .08
				distance = 3.6
				await _frames(16 + 3 * g)
				await _shot("sh_%d_g%d" % [int(f * 10), g])
	if what == "foot" or what == "foot_free":
		_leave_movement()
		_set_capture(true)
		guard = true
		held = false
		attack.t = attack.dur
		for d in [["fw", Vector2(0, 1)], ["bk", Vector2(0, -1)], ["lf", Vector2(-1, 0)], ["rt", Vector2(1, 0)]]:
			fake_move = d[1]
			_reset_player()
			guard = what == "foot"
			yaw = 0.0
			pitch = .08
			distance = 2.9
			await _frames(30)
			for k in 6:
				await _shot("ft_%s_%d" % [d[0], k])
				var sk: Skeleton3D = hero.skeleton
				var fl: Vector3 = hero.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin))
				var fr: Vector3 = hero.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin))
				var hb: Transform3D = sk.get_bone_global_pose(sk.find_bone("Hips"))
				var dl: Vector3 = hb.affine_inverse() * sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin
				var dr: Vector3 = hb.affine_inverse() * sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin
				print("%s k%d  caderaX L-R=%.2f | L(x%.2f y%.2f z%.2f)  R(x%.2f y%.2f z%.2f) cw=%.2f mx=%.2f ok=%s" % [d[0], k, dl.x - dr.x, fl.x, fl.y, fl.z, fr.x, fr.y, fr.z, hero.combat_w, hero.mx_w, str(hero.mx_ok)])
				await _frames(7)
		fake_move = Vector2(-9, -9)
	if what == "trans":
		_leave_movement()
		_set_capture(true)
		held = false
		attack.t = attack.dur
		jogging = true
		fake_move = Vector2(0, 1)
		_reset_player()
		await _frames(60)
		guard = true
		fake_move = Vector2(1, 0)
		for k in 60:
			await _frames(1)
			var sk: Skeleton3D = hero.skeleton
			var hy: float = sk.get_bone_global_pose(sk.find_bone("Hips")).origin.y
			var lo := minf(sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin.y, sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin.y)
			if k % 4 == 0:
				print("t%02d hips %.3f lowfoot %.3f off %.3f mx %.2f cw %.2f fw %.2f" % [k, hy, lo, hero.ground_off, hero.mx_w, hero.combat_w, hero.foot_w])
		fake_move = Vector2(-9, -9)
	if what == "wrist":
		_leave_movement()
		_set_capture(false)
		var sk: Skeleton3D = hero.skeleton
		var hb := sk.find_bone("Hand.R")
		var fb := sk.find_bone("Forearm.R")
		for m in MOVES.size():
			_pick(m)
			held = true
			var worst := 0.0
			var line := ""
			for k in 21:
				attack.t = float(attack.dur) * k / 20.0
				await _frames(2)
				var q: Quaternion = sk.get_bone_pose_rotation(hb)
				var r: Quaternion = hero.base[hb].basis.get_rotation_quaternion()
				var d := rad_to_deg((r.inverse() * q).get_angle())
				var f := rad_to_deg((hero.base[fb].basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(fb)).get_angle())
				line += "%d/%d " % [int(d), int(f)]
			print("M%d hand/forearm deg: %s" % [m, line])
		quit()
	if what.begins_with("play"):
		_leave_movement()
		_set_capture(true)
		if what == "play2h": hero.toggle_two_hand()
		attack.t = attack.dur
		await _frames(20)
		yaw = actor_heading + PI * 1.5
		pitch = .15
		distance = 3.4
		_attack_input(int(OS.get_environment("MV")) if OS.get_environment("MV") != "" else 0)
		for k in 16:
			await _frames(4)
			await _shot("pl%02d" % k)
		quit()
	if what == "pops":
		_leave_movement()
		_set_capture(true)
		attack.t = attack.dur
		await _frames(20)
		var sk2: Skeleton3D = hero.skeleton
		var prev := []
		for mv in [0, 1, 2, 4]:
			_attack_input(mv)
			prev = []
			var worst := []
			for k in 90:
				await _frames(1)
				var cur := []
				var mx_ang := 0.0
				var mx_b := ""
				for i in sk2.get_bone_count():
					cur.append(sk2.get_bone_pose_rotation(i))
					if prev.size() > 0:
						var a := rad_to_deg(minf((prev[i] as Quaternion).angle_to(cur[i]), PI))
						if a > mx_ang and not sk2.get_bone_name(i).contains("1.") :
							mx_ang = a
							mx_b = sk2.get_bone_name(i)
				prev = cur
				if mx_ang > 12.0:
					worst.append("f%d %s %.0f°" % [k, mx_b, mx_ang])
			print("MV%d t_end %.2f pops: %s" % [mv, float(attack.t), "; ".join(worst)])
			await _frames(60)
		quit()
	if what == "hand":
		_open_movement()
		hand_cam = true
		for g in 3:
			for v in 2:
				hand_yaw = [0.7, PI * .5 + .2][v]
				hand_dist = 1.4
				_select_preview_gait(g)
				await _frames(12)
				for k in 6:
					await _shot("hg%d_v%d_%d" % [g, v, k])
					await _frames(6 + 2 * g)
		_leave_movement()
		_set_capture(false)
		hand_dist = 1.9
		for m in [0, 2, 4]:
			_pick(m)
			held = true
			for k in 6:
				attack.t = float(attack.dur) * [0.0, .2, .38, .5, .62, .85][k]
				hand_yaw = PI + .2
				await _frames(3)
				await _shot("ha%d_%d" % [m, k])
	if what.begins_with("attacks_"):
		var vs := what.split("_")
		view_yaw = float(vs[1])
		view_pitch = float(vs[2])
		view_dist = float(vs[3])
		what = "attacks"
	if what.begins_with("attacks2h"):
		hero.toggle_two_hand()
		what = "attacks"
	if what == "all" or what == "attacks":
		_leave_movement()
		_set_capture(false)
		for m in MOVES.size():
			_pick(m)
			held = true
			for k in 8:
				attack.t = float(attack.dur) * [0.0, .15, .3, .42, .52, .66, .82, 1.0][k]
				yaw = view_yaw
				pitch = view_pitch
				distance = view_dist
				await _frames(3)
				await _shot("atk%d_%d" % [m, k])
	quit()
