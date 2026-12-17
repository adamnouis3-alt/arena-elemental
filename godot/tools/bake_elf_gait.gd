## Pasa los andares de captura de movimiento de la Universal Animation Library de Quaternius (CC0, assets/anim/ual/)
## al esqueleto del guerrero elfo (assets/elf_hero/elfo.glb) y los guarda en assets/anim/elf_gait.res
## (AnimationLibrary; pistas "Skeleton3D:<hueso>", rotación de los huesos del cuerpo y posición de Hips). No lo usa
## el juego: lo lee elf_run.gd al cargar el elfo.
##   <godot> --headless --path . --script res://tools/bake_elf_gait.gd
## Retarget como tools/bake_hero_clips.gd (cambio de rotación GLOBAL de cada hueso respecto a la pose de referencia
## A_TPose, llevado al espacio del elfo con C), pero el elfo descansa con los brazos caídos y la fuente en T: antes,
## cada hueso del elfo se gira para apuntar como en la T de la fuente (_calibrate) y el cambio se aplica sobre eso.
## Cada clip guarda en el meta "speed" los m/s que avanza a velocidad 1 sin patinar (medidos en el pie de apoyo) y en
## "lfront" la fase (0-1) con el pie izquierdo más adelantado.
extends SceneTree

const ELF := "res://assets/elf_hero/elfo.glb"
const OUT := "res://assets/anim/elf_gait.res"
const FPS := 60.0
const MAP := {"DEF-hips": "Hips", "DEF-spine.001": "Spine", "DEF-spine.002": "Chest", "DEF-neck": "Neck", "DEF-head": "Head",
	"DEF-shoulder.L": "Shoulder.L", "DEF-upper_arm.L": "UpperArm.L", "DEF-forearm.L": "Forearm.L", "DEF-hand.L": "Hand.L",
	"DEF-shoulder.R": "Shoulder.R", "DEF-upper_arm.R": "UpperArm.R", "DEF-forearm.R": "Forearm.R", "DEF-hand.R": "Hand.R",
	"DEF-thigh.L": "Thigh.L", "DEF-shin.L": "Shin.L", "DEF-foot.L": "Foot.L", "DEF-toe.L": "Toes.L",
	"DEF-thigh.R": "Thigh.R", "DEF-shin.R": "Shin.R", "DEF-foot.R": "Foot.R", "DEF-toe.R": "Toes.R"}
## hueso -> hijo hacia el que apunta (para calibrar la dirección)
const AIM := {"Spine": "Chest", "Chest": "Neck", "Neck": "Head", "Shoulder.L": "UpperArm.L", "UpperArm.L": "Forearm.L",
	"Forearm.L": "Hand.L", "Hand.L": "Middle1.L", "Shoulder.R": "UpperArm.R", "UpperArm.R": "Forearm.R", "Forearm.R": "Hand.R",
	"Hand.R": "Middle1.R", "Thigh.L": "Shin.L", "Shin.L": "Foot.L", "Foot.L": "Toes.L", "Thigh.R": "Shin.R", "Shin.R": "Foot.R",
	"Foot.R": "Toes.R"}
## [clip de la fuente, nombre aquí]
const CLIPS := [["Walk", "mc_walk"], ["Walk_Formal", "mc_walk_formal"], ["Jog_Fwd", "mc_jog"], ["Sprint", "mc_sprint"]]

var tgt: Skeleton3D
var map := MAP # nombres de la fuente -> elfo (bake_lab_ual.gd lo cambia para ual2.glb, con los nombres del maniquí)
var t_rest := {}


func _initialize() -> void:
	var elf := (load(ELF) as PackedScene).instantiate()
	root.add_child(elf)
	tgt = elf.find_children("*", "Skeleton3D", true, false)[0]
	for i in tgt.get_bone_count():
		t_rest[i] = tgt.get_bone_global_rest(i)
	var sc := (load("res://assets/anim/ual/ual1.glb") as PackedScene).instantiate()
	root.add_child(sc)
	var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
	var ref := _sample(ap, sk, "A_TPose", 0.0)
	var C := _align(sk, ref)
	var cal := _calibrate(sk, ref, C)
	var lib := AnimationLibrary.new()
	for c in CLIPS:
		var a := _bake(ap, sk, ref, C, cal, String(c[0]))
		_measure(a)
		lib.add_animation(String(c[1]), a)
		print("%s: %.2f s, %.2f m/s, toca en %.2f, delante en %.2f, cadera -%.3f" % [c[1], a.length, a.get_meta("speed"), a.get_meta("touch"), a.get_meta("lfront"), a.get_meta("ground")])
	var err := ResourceSaver.save(lib, OUT)
	print("guardado ", OUT, " err ", err)
	quit()


func _sample(ap: AnimationPlayer, sk: Skeleton3D, nm: String, t: float) -> Dictionary:
	var a: Animation = ap.get_animation(nm)
	var loc := {}
	for i in sk.get_bone_count():
		loc[i] = sk.get_bone_rest(i)
	for tr in a.get_track_count():
		var bi := sk.find_bone(String(a.track_get_path(tr)).get_slice(":", 1))
		if bi < 0:
			continue
		var x: Transform3D = loc[bi]
		match a.track_get_type(tr):
			Animation.TYPE_ROTATION_3D:
				x.basis = Basis(a.rotation_track_interpolate(tr, t)).scaled(x.basis.get_scale())
			Animation.TYPE_POSITION_3D:
				x.origin = a.position_track_interpolate(tr, t)
		loc[bi] = x
	var out := {}
	var stack: Array = Array(sk.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		var p := sk.get_bone_parent(bi)
		out[bi] = ((out[p] as Transform3D) * (loc[bi] as Transform3D)) if p >= 0 else (loc[bi] as Transform3D)
		stack.append_array(Array(sk.get_bone_children(bi)))
	return out


func _src(sk: Skeleton3D, ref: Dictionary, b: String) -> Vector3:
	return (ref[sk.find_bone(map.find_key(b))] as Transform3D).origin


func _tp(b: String) -> Vector3:
	return (t_rest[tgt.find_bone(b)] as Transform3D).origin


func _align(sk: Skeleton3D, ref: Dictionary) -> Basis:
	var As := _frame(_src(sk, ref, "Hips"), _src(sk, ref, "Head"), _src(sk, ref, "Thigh.L"), _src(sk, ref, "Thigh.R"))
	var At := _frame(_tp("Hips"), _tp("Head"), _tp("Thigh.L"), _tp("Thigh.R"))
	return At * As.inverse()


func _frame(hips: Vector3, head: Vector3, l: Vector3, r: Vector3) -> Basis:
	var up := (head - hips).normalized()
	var lat := l - r
	lat = (lat - up * lat.dot(up)).normalized()
	return Basis(lat, up, lat.cross(up).normalized())


## Base global de cada hueso del elfo girado para apuntar como el de la fuente en su T (los demás, con su padre).
func _calibrate(sk: Skeleton3D, ref: Dictionary, C: Basis) -> Dictionary:
	var out := {}
	for ti in _order():
		var nm := tgt.get_bone_name(ti)
		var p := tgt.get_bone_parent(ti)
		var pd: Basis = (out[p] as Basis) * (t_rest[p] as Transform3D).basis.inverse() if p >= 0 else Basis.IDENTITY
		var g: Basis = pd * (t_rest[ti] as Transform3D).basis # sigue al padre
		if AIM.has(nm) and map.find_key(nm) != null and map.find_key(AIM[nm]) != null:
			var want := C * (_src(sk, ref, AIM[nm]) - _src(sk, ref, nm))
			var have := pd * (_tp(AIM[nm]) - _tp(nm))
			if want.length() > 0.0001 and have.length() > 0.0001:
				var q := Quaternion(have.normalized(), want.normalized())
				g = Basis(q) * g
		out[ti] = g.orthonormalized()
	return out


func _order() -> Array:
	var order: Array = []
	var stack: Array = Array(tgt.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		order.append(bi)
		stack.append_array(Array(tgt.get_bone_children(bi)))
	return order


func _bake(ap: AnimationPlayer, sk: Skeleton3D, ref: Dictionary, C: Basis, cal: Dictionary, nm: String) -> Animation:
	var src := ap.get_animation(nm)
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = Animation.LOOP_LINEAR
	var s_of := {}
	for k in map:
		var si := sk.find_bone(k)
		var ti := tgt.find_bone(map[k])
		if si >= 0 and ti >= 0:
			s_of[ti] = si
	var s_root := sk.find_bone("root")
	var s_hips := sk.find_bone(map.find_key("Hips"))
	var s_hip_h: float = (ref[s_hips] as Transform3D).origin.y - (ref[s_root] as Transform3D).origin.y
	var t_hips := tgt.find_bone("Hips")
	var t_hip_h: float = (t_rest[t_hips] as Transform3D).origin.y
	var rot_tr := {}
	for ti in s_of:
		var tr := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(tr, NodePath("Skeleton3D:" + tgt.get_bone_name(ti)))
		rot_tr[ti] = tr
	var pos_tr := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pos_tr, NodePath("Skeleton3D:Hips"))
	var Ci := C.inverse()
	var order := _order()
	var n := maxi(1, int(round(src.length * FPS)))
	for f in n + 1:
		var t := minf(src.length, f / FPS)
		var cur := _sample(ap, sk, nm, t)
		var g := {}
		for ti in order:
			if s_of.has(ti):
				var si: int = s_of[ti]
				var D := C * ((cur[si] as Transform3D).basis * (ref[si] as Transform3D).basis.inverse()) * Ci
				g[ti] = (D * (cal[ti] as Basis)).orthonormalized()
			else:
				var p := tgt.get_bone_parent(ti)
				g[ti] = ((g[p] as Basis) * (t_rest[p] as Transform3D).basis.inverse() * (t_rest[ti] as Transform3D).basis).orthonormalized() if p >= 0 else (t_rest[ti] as Transform3D).basis
		for ti in rot_tr:
			var p := tgt.get_bone_parent(ti)
			var pb: Basis = (g[p] as Basis) if p >= 0 else Basis.IDENTITY
			a.rotation_track_insert_key(rot_tr[ti], t, (pb.inverse() * (g[ti] as Basis)).orthonormalized().get_rotation_quaternion())
		var hp: Vector3 = (cur[s_hips] as Transform3D).origin - (cur[s_root] as Transform3D).origin
		var hr: Vector3 = (ref[s_hips] as Transform3D).origin - (ref[s_root] as Transform3D).origin
		var dlt := C * (hp - hr) * (t_hip_h / maxf(0.01, s_hip_h))
		var p0 := tgt.get_bone_parent(t_hips)
		var local_off := ((t_rest[p0] as Transform3D).basis.inverse() * dlt) if p0 >= 0 else dlt
		a.position_track_insert_key(pos_tr, t, tgt.get_bone_rest(t_hips).origin + local_off)
	return a


## Pose del elfo en t con las pistas del clip (lo demás en reposo): {hueso: Transform3D global}.
func _pose(a: Animation, t: float) -> Dictionary:
	var loc := {}
	for i in tgt.get_bone_count():
		loc[i] = tgt.get_bone_rest(i)
	for tr in a.get_track_count():
		var bi := tgt.find_bone(String(a.track_get_path(tr).get_subname(0)))
		var x: Transform3D = loc[bi]
		if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
			x.basis = Basis(a.rotation_track_interpolate(tr, t))
		else:
			x.origin = a.position_track_interpolate(tr, t)
		loc[bi] = x
	var out := {}
	for bi in _order():
		var p := tgt.get_bone_parent(bi)
		out[bi] = ((out[p] as Transform3D) * (loc[bi] as Transform3D)) if p >= 0 else (loc[bi] as Transform3D)
	return out


## Baja la cadera hasta que el pie de apoyo toca el suelo (la fuente pisa ~5 cm por encima del elfo) y apunta en los
## metas "speed" (m/s sin patinar: lo que el pie izquierdo retrocede respecto a la cadera mientras está apoyado),
## "touch" (fase en que el pie izquierdo toca el suelo) y "lfront" (fase con el pie izquierdo más adelantado).
func _measure(a: Animation) -> void:
	var fl := tgt.find_bone("Foot.L")
	var fr := tgt.find_bone("Foot.R")
	var tl := tgt.find_bone("Toes.L")
	var tr_ := tgt.find_bone("Toes.R")
	var foot_y: float = (t_rest[fl] as Transform3D).origin.y
	var toe_y: float = (t_rest[tl] as Transform3D).origin.y
	var n := 120
	var poses := []
	var low := 1e9
	for i in n:
		var P := _pose(a, a.length * i / float(n))
		poses.append(P)
		for pr in [[fl, tl], [fr, tr_]]:
			low = minf(low, minf((P[pr[0]] as Transform3D).origin.y - foot_y, (P[pr[1]] as Transform3D).origin.y - toe_y))
	var hp := a.find_track(NodePath("Skeleton3D:Hips"), Animation.TYPE_POSITION_3D)
	for k in a.track_get_key_count(hp):
		a.track_set_key_value(hp, k, (a.track_get_key_value(hp, k) as Vector3) - Vector3(0, low, 0))
	# el pie izquierdo: apoyado mientras está a menos de 2,5 cm de su punto más bajo
	var ys := []
	var zs := []
	var miny := 1e9
	for P in poses:
		var o: Vector3 = (P[fl] as Transform3D).origin
		ys.append(o.y)
		zs.append(o.z)
		miny = minf(miny, o.y)
	var dist := 0.0
	var count := 0
	var touch := 0.0
	for i in n:
		var on: bool = float(ys[i]) < miny + 0.025
		var was: bool = float(ys[posmod(i - 1, n)]) < miny + 0.025
		if on and not was:
			touch = float(i) / n
		if on and float(ys[(i + 1) % n]) < miny + 0.025:
			dist += float(zs[i]) - float(zs[(i + 1) % n])
			count += 1
	var best := -1e9
	var lfront := 0.0
	for i in n:
		var d: float = float(zs[i]) - (poses[i][fr] as Transform3D).origin.z
		if d > best:
			best = d
			lfront = float(i) / n
	a.set_meta("speed", dist / maxf(0.001, count * a.length / n))
	a.set_meta("touch", touch)
	a.set_meta("lfront", lfront)
	a.set_meta("ground", low)
