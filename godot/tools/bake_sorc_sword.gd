## Igual que bake_lab_ual.gd pero con el esqueleto de la hechicera (elf_sorc): deja assets/anim/sorc_sword.res con los mismos golpes sw_* del elfo.
## Laboratorio de esgrima: pasa clips de la Universal Animation Library (Quaternius, CC0, assets/anim/ual/) al esqueleto
## del elfo con el mismo retarget que bake_elf_gait.gd y los deja FUERA del repo, junto a los de Mixamo, para combat_elf.gd.
##   <godot> --headless --path . --script res://tools/bake_lab_ual.gd
extends "res://tools/bake_elf_gait.gd"

## ual2.glb lleva los nombres del maniquí de Unreal
const MAP2 := {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "neck_01": "Neck", "Head": "Head",
	"clavicle_l": "Shoulder.L", "upperarm_l": "UpperArm.L", "lowerarm_l": "Forearm.L", "hand_l": "Hand.L",
	"clavicle_r": "Shoulder.R", "upperarm_r": "UpperArm.R", "lowerarm_r": "Forearm.R", "hand_r": "Hand.R",
	"thigh_l": "Thigh.L", "calf_l": "Shin.L", "foot_l": "Foot.L", "ball_l": "Toes.L",
	"thigh_r": "Thigh.R", "calf_r": "Shin.R", "foot_r": "Foot.R", "ball_r": "Toes.R"}
const SORC := "res://assets/elf_sorc/sorceress.glb"
const LAB_OUT := "res://assets/anim/sorc_sword_lab.res"
const OUT2 := "res://assets/anim/sorc_sword.res"
const PICK := {"w_att": "sw_slash", "w_sl_b": "sw_slash_b", "w_c4": "sw_over", "w_h2f": "sw_thrust", "w_h5": "sw_heavy", "w_block": "sw_block"}
## [archivo, clip de la fuente, nombre en el laboratorio]
## (Melee_Hook, OverhandThrow y Sword_Dash_RM de ual2 se probaron y no valen: el gancho se dobla 40° hacia delante, el
## segundo es un lanzamiento y el tercero corre con la espada atrás, no es una estocada)
const LAB := [["ual1", "Punch_Enter", "u_enter"], ["ual1", "Punch_Jab", "u_jab"], ["ual1", "Punch_Cross", "u_cross"],
	["ual1", "Crouch_Fwd_Loop", "k_fwd"], ["ual1", "Crouch_Idle_Loop", "u_cidle"],
	["ual1", "Sword_Attack", "w_att"], ["ual1", "Sword_Attack_RM", "w_attrm"], ["ual1", "Sword_Idle", "w_idle"],
	["ual2", "Sword_Regular_A", "w_a"], ["ual2", "Sword_Regular_B", "w_b"], ["ual2", "Sword_Regular_C", "w_c"], ["ual2", "Sword_Regular_Combo", "w_combo"], ["ual2", "Sword_Block", "w_block"],
	["ual2", "Sword_Regular_A_Rec", "w_a_rec"], ["ual2", "Sword_Regular_B_Rec", "w_b_rec"], ["ual2", "Sword_Dash_RM", "w_dash"], ["ual2s", "Sword_Heavy_Combo", "w_heavy"], ["ual2", "Melee_Hook", "w_hook"], ["ual2", "Melee_Hook_Rec", "w_hook_rec"]]

func _initialize() -> void:
	var elf := (load(SORC) as PackedScene).instantiate()
	root.add_child(elf)
	tgt = elf.find_children("*", "Skeleton3D", true, false)[0]
	for i in tgt.get_bone_count():
		t_rest[i] = tgt.get_bone_global_rest(i)
	var lib := AnimationLibrary.new()
	for file in ["ual1", "ual2", "ual2s"]:
		map = MAP if file == "ual1" else MAP2
		var sc := (load("res://assets/anim/ual/%s.glb" % file) as PackedScene).instantiate()
		root.add_child(sc)
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
		var ref := _sample(ap, sk, "A_TPose", 0.0)
		var C := _align(sk, ref)
		var cal := _calibrate(sk, ref, C)
		for c in LAB:
			if c[0] != file:
				continue
			var nm := String(c[1]) if ap.has_animation(String(c[1])) else String(c[1]).trim_suffix("_Loop") # Godot quita "_Loop" al importar
			var a := _bake(ap, sk, ref, C, cal, nm)
			_measure(a)
			if not String(c[1]).ends_with("_Loop"):
				a.loop_mode = Animation.LOOP_NONE
			lib.add_animation(String(c[2]), a)
			print("%s (%s): %.2f s, cadera -%.3f" % [c[2], c[1], a.length, a.get_meta("ground")])
		sc.free()
	for pr in [["w_a", "w_a_rec", "w_sl_a"], ["w_b", "w_b_rec", "w_sl_b"], ["w_hook", "w_hook_rec", "w_hook2"]]: # golpe + recuperación, como atk_sl_a del héroe
		lib.add_animation(pr[2], _cat(lib.get_animation(pr[0]), lib.get_animation(pr[1])))
	# los combos cortados en golpes sueltos (tiempos medidos por la velocidad de la punta, tools/ual_hits)
	for sl in [["w_combo", 0.0, 0.7, "w_c1"], ["w_combo", 0.5, 1.05, "w_c2"], ["w_combo", 0.8, 1.55, "w_c3"], ["w_combo", 1.3, 2.6, "w_c4"],
			["w_heavy", 0.0, 0.9, "w_h1"], ["w_heavy", 0.62, 1.1, "w_h2"], ["w_heavy", 0.85, 1.85, "w_h3"], ["w_heavy", 1.55, 2.3, "w_h4"], ["w_heavy", 1.9, 3.1, "w_h5"]]:
		lib.add_animation(sl[3], _slice(lib.get_animation(sl[0]), sl[1], sl[2]))
	lib.add_animation("w_h2f", _unyaw(lib.get_animation("w_h2"), float(OS.get_environment("H2F")) if OS.has_environment("H2F") else 1.0))
	lib.add_animation("w_heavy4", _slice(lib.get_animation("w_heavy"), 0.15, 3.35)) # los cuatro golpes pesados sin la cola quieta
	var out := AnimationLibrary.new()
	for k in PICK:
		var c := lib.get_animation(k).duplicate() as Animation
		c.loop_mode = Animation.LOOP_NONE
		out.add_animation(PICK[k], c)
	print("guardado ", OUT2, " err ", ResourceSaver.save(out, OUT2))
	quit()

func _key(r: Animation, t: int, src: Animation, i: int, j: int, off: float) -> void:
	var tm := src.track_get_key_time(i, j) + off
	match src.track_get_type(i):
		Animation.TYPE_ROTATION_3D:
			r.rotation_track_insert_key(t, tm, src.track_get_key_value(i, j))
		Animation.TYPE_POSITION_3D:
			r.position_track_insert_key(t, tm, src.track_get_key_value(i, j))
		_:
			r.track_insert_key(t, tm, src.track_get_key_value(i, j))

func _cat(a: Animation, b: Animation) -> Animation:
	var r := Animation.new()
	r.length = a.length + b.length
	r.loop_mode = Animation.LOOP_NONE
	for k in a.get_meta_list():
		r.set_meta(k, a.get_meta(k))
	for i in a.get_track_count():
		var t := r.add_track(a.track_get_type(i))
		r.track_set_path(t, a.track_get_path(i))
		for j in a.track_get_key_count(i):
			_key(r, t, a, i, j, 0.0)
		for m in b.get_track_count():
			if b.track_get_path(m) == a.track_get_path(i) and b.track_get_type(m) == a.track_get_type(i):
				for j in b.track_get_key_count(m):
					_key(r, t, b, m, j, a.length)
	return r

## Recorta un clip a [t0, t1] (con valores interpolados en los bordes).
func _slice(a: Animation, t0: float, t1: float) -> Animation:
	var r := Animation.new()
	r.length = t1 - t0
	r.loop_mode = Animation.LOOP_NONE
	for k in a.get_meta_list():
		r.set_meta(k, a.get_meta(k))
	for i in a.get_track_count():
		var ty := a.track_get_type(i)
		var t := r.add_track(ty)
		r.track_set_path(t, a.track_get_path(i))
		var times: Array = [t0]
		for j in a.track_get_key_count(i):
			var tm := a.track_get_key_time(i, j)
			if tm > t0 + 1e-4 and tm < t1 - 1e-4:
				times.append(tm)
		times.append(t1)
		for tm in times:
			if ty == Animation.TYPE_ROTATION_3D:
				r.rotation_track_insert_key(t, float(tm) - t0, a.rotation_track_interpolate(i, float(tm)))
			elif ty == Animation.TYPE_POSITION_3D:
				r.position_track_insert_key(t, float(tm) - t0, a.position_track_interpolate(i, float(tm)))
	return r

## Quita (en la fracción f) el giro de la cadera sobre el eje vertical: la estocada del clip se clava hacia un lado y así sale al frente.
func _unyaw(src: Animation, f: float) -> Animation:
	var an := src.duplicate() as Animation
	var yaws := {}
	for i in an.get_track_count():
		if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and String(an.track_get_path(i)).get_slice(":", 1) == "Hips":
			for k in an.track_get_key_count(i):
				var q: Quaternion = an.track_get_key_value(i, k)
				var b := Basis(q)
				var yaw := atan2(b.z.x, b.z.z)
				yaws[k] = yaw
				an.track_set_key_value(i, k, Quaternion(Vector3.UP, -f * yaw) * q)
	for i in an.get_track_count():
		if an.track_get_type(i) == Animation.TYPE_POSITION_3D and String(an.track_get_path(i)).get_slice(":", 1) == "Hips":
			for k in an.track_get_key_count(i):
				var v: Vector3 = an.track_get_key_value(i, k)
				var kk := mini(k, yaws.size() - 1)
				an.track_set_key_value(i, k, Quaternion(Vector3.UP, -f * float(yaws[kk])) * v)
	return an
