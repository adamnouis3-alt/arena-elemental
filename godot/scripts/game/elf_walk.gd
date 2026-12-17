## Andar noble del elfo guerrero (elegido por el usuario): erguido, barbilla alta, brazos casi quietos y zancada
## tranquila. Se hace sobre el clip "walk" del GLB al cargarlo (el recurso lo comparten todos los elfos): reduce la
## amplitud de brazos y piernas alrededor de su postura media y endereza el tronco compensando la cabeza.
extends RefCounted

const SPEED := 0.75 # m/s a los que el clip noble (escala 1) avanza sin que patinen los pies
const GAIN := {"UpperArm": 0.4, "Forearm": 0.4, "Thigh": 0.7, "Shin": 0.7, "Foot": 0.7}
const LEAN := {"Spine": -2.4, "Chest": -1.6, "Head": 4.0} # grados hacia delante


static func noble(ap: AnimationPlayer, sk: Skeleton3D) -> void:
	if ap == null or sk == null or not ap.has_animation("walk"):
		return
	var anim := ap.get_animation("walk")
	if anim.has_meta("noble"):
		return
	# el andar original, guardado antes de rehacerlo: de él sale el andar del jugador (elf_joints.gd)
	ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation("walk_glb", anim.duplicate(true))
	anim.set_meta("noble", true)
	var l := sk.find_bone("UpperArm.L")
	var r := sk.find_bone("UpperArm.R")
	if l < 0 or r < 0:
		return
	var side := (sk.get_bone_global_rest(l).origin - sk.get_bone_global_rest(r).origin).normalized()
	for tr in anim.get_track_count():
		if anim.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
			continue
		var path := anim.track_get_path(tr)
		if path.get_subname_count() == 0:
			continue
		var bone := String(path.get_subname(0))
		var base := bone.get_slice(".", 0)
		var n := anim.track_get_key_count(tr)
		if n == 0:
			continue
		if GAIN.has(base):
			var mean: Quaternion = anim.track_get_key_value(tr, 0)
			for k in range(1, n):
				mean = mean.slerp(anim.track_get_key_value(tr, k), 1.0 / float(k + 1))
			for k in n:
				var q: Quaternion = anim.track_get_key_value(tr, k)
				anim.track_set_key_value(tr, k, mean.slerp(q, float(GAIN[base])).normalized())
		elif LEAN.has(bone):
			var b := sk.find_bone(bone)
			var p := sk.get_bone_parent(b) if b >= 0 else -1
			if p < 0:
				continue
			var pb := sk.get_bone_global_rest(p).basis.orthonormalized()
			var turn := (pb.inverse() * Basis(side, deg_to_rad(float(LEAN[bone]))) * pb).get_rotation_quaternion()
			for k in n:
				var q2: Quaternion = anim.track_get_key_value(tr, k)
				anim.track_set_key_value(tr, k, (turn * q2).normalized())
