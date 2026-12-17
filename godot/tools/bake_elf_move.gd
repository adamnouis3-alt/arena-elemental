## Pasa al esqueleto del guerrero elfo los clips de movimiento de la Universal Animation Library de Quaternius (CC0,
## assets/anim/ual/: ual1, ual2s) y los guarda en assets/anim/elf_move.res. Los carga elf_skin.gd (rodar, saltar, nadar,
## agacharse, golpes recibidos) y los enseña tools/elf_gallery.gd. Mismo retarget que bake_elf_gait.gd.
##   <godot> --headless --path . --script res://tools/bake_elf_move.gd
## La altura: los andares miden su propio pie de apoyo; el resto baja lo mismo que el Idle (si se midiera cada uno por
## su pie más bajo, el salto o el rodar quedarían hundidos en el suelo).
extends "res://tools/bake_lab_ual.gd"

const MOVE_OUT := "res://assets/anim/elf_move.res"
## [archivo, clip de la fuente, nombre aquí, en bucle, andar (mide el pie)]
const MOVE := [
	["ual1", "Idle_Loop", "mv_idle", true, false], ["ual1", "Sword_Idle", "mv_sword_idle", true, false],
	["ual1", "Walk_Loop", "mv_walk", true, true], ["ual1", "Walk_Formal_Loop", "mv_walk_formal", true, true],
	["ual1", "Jog_Fwd_Loop", "mv_jog", true, true], ["ual1", "Sprint_Loop", "mv_sprint", true, true],
	["ual2s", "Walk_Carry_Loop", "mv_walk_carry", true, true],
	["ual1", "Crouch_Idle_Loop", "mv_crouch_idle", true, false], ["ual1", "Crouch_Fwd_Loop", "mv_crouch_fwd", true, true],
	["ual1", "Roll", "mv_roll", false, false],
	["ual1", "Jump_Start", "mv_jump_start", false, false], ["ual1", "Jump_Loop", "mv_jump", true, false], ["ual1", "Jump_Land", "mv_jump_land", false, false],
	["ual2s", "NinjaJump_Start", "mv_ninja_start", false, false], ["ual2s", "NinjaJump_Idle_Loop", "mv_ninja_air", true, false], ["ual2s", "NinjaJump_Land", "mv_ninja_land", false, false],
	["ual2s", "Slide_Start", "mv_slide_start", false, false], ["ual2s", "Slide_Loop", "mv_slide", true, false], ["ual2s", "Slide_Exit", "mv_slide_exit", false, false],
	["ual2s", "ClimbUp_1m", "mv_climb", false, false],
	["ual1", "Swim_Idle_Loop", "mv_swim_idle", true, false], ["ual1", "Swim_Fwd_Loop", "mv_swim", true, false],
	["ual1", "Hit_Chest", "mv_hit_chest", false, false], ["ual1", "Hit_Head", "mv_hit_head", false, false], ["ual2s", "Hit_Knockback", "mv_knock", false, false],
	["ual2s", "Idle_Shield_Break", "mv_stagger", false, false], ["ual1", "Death01", "mv_death", false, false],
]

func _initialize() -> void:
	var elf := (load(ELF) as PackedScene).instantiate()
	root.add_child(elf)
	tgt = elf.find_children("*", "Skeleton3D", true, false)[0]
	for i in tgt.get_bone_count():
		t_rest[i] = tgt.get_bone_global_rest(i)
	var lib := AnimationLibrary.new()
	var idle_low := 0.0
	for file in ["ual1", "ual2s"]:
		map = MAP if file == "ual1" else MAP2
		var sc := (load("res://assets/anim/ual/%s.glb" % file) as PackedScene).instantiate()
		root.add_child(sc)
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
		var ref := _sample(ap, sk, "A_TPose", 0.0)
		var C := _align(sk, ref)
		var cal := _calibrate(sk, ref, C)
		for c in MOVE:
			if c[0] != file:
				continue
			var nm := String(c[1]) if ap.has_animation(String(c[1])) else String(c[1]).trim_suffix("_Loop") # Godot quita "_Loop" al importar
			if not ap.has_animation(nm):
				push_error("falta " + nm + " en " + file)
				continue
			var a := _bake(ap, sk, ref, C, cal, nm)
			if bool(c[4]) or String(c[2]) == "mv_idle":
				_measure(a)
				if String(c[2]) == "mv_idle":
					idle_low = float(a.get_meta("ground"))
			else:
				var hp := a.find_track(NodePath("Skeleton3D:Hips"), Animation.TYPE_POSITION_3D)
				for k in a.track_get_key_count(hp):
					a.track_set_key_value(hp, k, (a.track_get_key_value(hp, k) as Vector3) - Vector3(0, idle_low, 0))
				a.set_meta("ground", idle_low)
			a.loop_mode = Animation.LOOP_LINEAR if bool(c[3]) else Animation.LOOP_NONE
			lib.add_animation(String(c[2]), a)
			print("%s (%s): %.2f s, cadera -%.3f" % [c[2], nm, a.length, float(a.get_meta("ground"))])
		sc.free()
	print("guardado ", MOVE_OUT, " err ", ResourceSaver.save(lib, MOVE_OUT))
	quit()
