## Medida (sin ventana): cuántos metros por segundo de clip recorre el pie apoyado de cada clip de locomoción del
## héroe, ya retargeteado al VRM y a su escala de juego (hero_vrm.gd HEIGHT / VRM_H). Con eso se calibran las
## velocidades de hero_clips.gd (WALK_V, JOG_V, RUN_D, STEP_PHASE) para que el pie no resbale.
##   <godot> --headless --path . --script res://tests/probe_stride.gd
extends SceneTree

const HC := preload("res://scripts/game/hero_clips.gd")
const HV := preload("res://scripts/game/hero_vrm.gd")


func _initialize() -> void:
	var root3 = (load(HV.PATH) as PackedScene).instantiate()
	root.add_child(root3)
	var sk: Skeleton3D = root3.find_child("GeneralSkeleton", true, false)
	var sc := HV.HEIGHT / HV.VRM_H
	for nm in ["walk", "jog", "sprint", "crouch_walk"] + HC.RUN_PAIRS.keys() + HC.RUN_PAIRS.values():
		if not HC.lib().has_animation(nm):
			continue
		var a: Animation = HC.lib().get_animation(nm)
		var tr := HC._tr(nm)
		var n := 240
		var hist := {"LeftFoot": [], "RightFoot": []}
		var hips := []
		for i in n + 1:
			var t := a.length * i / n
			for e in tr:
				var bi := sk.find_bone(String(e[1]))
				if bi < 0:
					continue
				if e[2]:
					sk.set_bone_pose_position(bi, a.position_track_interpolate(e[0], t))
				else:
					sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(e[0], t))
			sk.force_update_all_bone_transforms()
			for f in hist:
				hist[f].append(_glob(sk, sk.find_bone(f)).origin * sc)
			hips.append(_glob(sk, sk.find_bone("Hips")).origin * sc)
		# pie apoyado: el 12 % de muestras más bajas de cada pie; velocidad hacia atrás (eje z del VRM) en m/s de clip
		var vs := []
		for f in hist:
			var ys := []
			for p in hist[f]:
				ys.append(p.y)
			ys.sort()
			var lim: float = ys[int(ys.size() * 0.12)]
			for i in n:
				var p0: Vector3 = hist[f][i]
				var p1: Vector3 = hist[f][i + 1]
				if p0.y <= lim and p1.y <= lim:
					vs.append(Vector2(p1.x - p0.x, p1.z - p0.z).length() / (a.length / n))
		var hh := _glob(sk, sk.find_bone("Head")).origin - _glob(sk, sk.find_bone("Hips")).origin
		print("  ", nm, " inclinación del tronco (cadera→cabeza) al final: %.0f°" % rad_to_deg(Vector2(hh.z, hh.y).angle_to(Vector2(0, 1))))
		var lf: Array = hist["LeftFoot"]
		print("  ", nm, " pie izq. t0=", lf[0], " t/2=", lf[n / 2], " pistas=", tr.size())
		# fase del paso: instante (0..1 del ciclo) en que el pie izquierdo va más adelantado respecto a la cadera
		var best := -INF
		var bi_ := 0
		for i in n:
			var dz: float = hist["LeftFoot"][i].z - hips[i].z
			if dz > best:
				best = dz
				bi_ = i
		print("FASE %-24s pie izq. adelantado en %.3f" % [nm, float(bi_) / n])
		vs.sort()
		var med: float = vs[vs.size() / 2] if vs.size() > 0 else 0.0
		print("ZANCADA %-24s %.2f m/s de clip con el pie apoyado (mediana de %d), %.2f m por ciclo, ciclo %.3f s" % [nm, med, vs.size(), med * a.length, a.length])
	for rc in HC.RUN_PAIRS:
		_blend_slip(sk, sc, rc)
	quit(0)


## Carrera (y su esprint) mezclada como en el juego (hero_clips.gd update) a varias velocidades: el pie en el mundo = pie en
## el clip + lo que avanza el cuerpo. Se mira la velocidad del pie en el punto más bajo de cada apoyo.
func _blend_slip(sk: Skeleton3D, sc: float, rc: String) -> void:
	var a: Animation = HC.lib().get_animation(rc)
	var fa: Animation = HC.lib().get_animation(HC.RUN_PAIRS[rc])
	var fi := HC._track_map(HC.RUN_PAIRS[rc])
	for hs in [4.5, 5.5, 7.0, 8.5, 10.0, 11.5, 12.5, 15.0]:
		var nm := HC.run_mix(hs, rc)
		var rate := HC.run_rate(hs, rc) # s de clip por s
		var n := 600
		var cyc_s := a.length / rate # s por ciclo
		var dt := cyc_s / n
		var hist := {"LeftFoot": [], "RightFoot": []}
		var hips := []
		for i in n + 2:
			var ta := fposmod(i * dt * rate, a.length)
			var fta := ta / a.length * fa.length
			for e in HC._tr(rc):
				var bi := sk.find_bone(String(e[1]))
				if bi < 0:
					continue
				var fk: int = fi.get(String(e[1]) + ("@p" if e[2] else "@r"), -1)
				if e[2]:
					var p0: Vector3 = a.position_track_interpolate(e[0], ta)
					if fk >= 0:
						p0 = p0.lerp(fa.position_track_interpolate(fk, fta), nm)
					sk.set_bone_pose_position(bi, p0)
				else:
					var q: Quaternion = a.rotation_track_interpolate(e[0], ta)
					if fk >= 0:
						q = q.slerp(fa.rotation_track_interpolate(fk, fta), nm)
					sk.set_bone_pose_rotation(bi, q)
			for f in hist:
				hist[f].append(_glob(sk, sk.find_bone(f)).origin * sc)
			hips.append(_glob(sk, sk.find_bone("Hips")).origin * sc)
		var worst := 0.0
		var s := ""
		for f in hist:
			var h: Array = hist[f]
			var lo := INF
			var li := 0
			for i in range(1, n + 1):
				if h[i].y < lo:
					lo = h[i].y
					li = i
			# velocidad en el mundo en el punto más bajo: dz del pie en el clip + hs (el cuerpo avanza por +z)
			var vz: float = (h[li + 1].z - h[li - 1].z) / (2.0 * dt)
			var vx: float = (h[li + 1].x - h[li - 1].x) / (2.0 * dt)
			var v := Vector2(vx, vz + hs).length()
			worst = maxf(worst, v)
			s += " %s %.2f" % [f.left(4), v]
		print("MEZCLA %-11s hs %5.1f  esprint %.2f  pie plantado:%s m/s" % [rc, hs, nm, s])


## Pose global de un hueso multiplicando las poses locales hasta la raíz (sin esperar al proceso del esqueleto).
func _glob(sk: Skeleton3D, bi: int) -> Transform3D:
	var t := sk.get_bone_pose(bi)
	var p := sk.get_bone_parent(bi)
	while p >= 0:
		t = sk.get_bone_pose(p) * t
		p = sk.get_bone_parent(p)
	return t
