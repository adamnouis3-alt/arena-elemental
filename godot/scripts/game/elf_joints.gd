## Más articulación sobre un clip de andar o correr que ya existe, sin cambiar por dónde pisa: cadera (giro, caída y vaivén
## de lado), hombros contra la cadera, brazos y codos con retraso, y cabeza que se mantiene mirando al frente.
## Se hornea en un clip nuevo. Los pies vuelven por IK exactamente a donde estaban.
extends RefCounted

const ST := preload("res://scripts/game/elf_stance.gd")
const N := 40
const Run := preload("res://scripts/game/elf_run.gd")
const WALK := 1.08 # m/s (espacio del modelo) a los que "walk_glb" avanza sin patinar a velocidad 1
## lo elegido por el usuario: cadera, hombros, brazos y cabeza, todo
const WALK_MC := {"mc": "mc_walk", "mlean": 0.0}
const WALK_ALL := {"tw": 6.0, "ctw": 6.0, "roll": 4.0, "sway": 0.02, "bob": 0.03, "armL": 20.0, "armR": 8.0, "elbow": 20.0, "nod": 3.0}
# la carrera: "holdR" deja la mano de la espada quieta junto a la cadera aunque giren los hombros
const RUN_ARMED := {"tw": 8.0, "ctw": 9.0, "roll": 5.0, "sway": 0.025, "bob": 0.035, "armL": 8.0, "elbow": 10.0, "nod": 5.0, "holdR": true}
const RUN_FREE := {"tw": 8.0, "ctw": 9.0, "roll": 5.0, "sway": 0.025, "bob": 0.035, "armL": 8.0, "armR": 8.0, "elbow": 10.0, "nod": 5.0}


## El andar ("stride") y las carreras ("sprint_all" con espada, "sprint_free_all" sin ella) del jugador; después de elf_walk.noble y elf_run.apply.
static func player(ap: AnimationPlayer, sk: Skeleton3D) -> void:
	if ap.has_animation("stride") or not ap.has_animation("walk_glb"):
		return
	var walk := ap.get_animation("walk_glb")
	walk.loop_mode = Animation.LOOP_LINEAR
	Run._fix_faulds(sk, walk)
	Run.drape(ap, sk, "walk_glb")
	# andar de captura (elf_run.gd mocap_walk); si falta el recurso, el del GLB con más articulación
	var mw := Run.mocap_walk(sk, ap, "walk_glb", WALK_MC, WALK)
	if mw != null:
		ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation("stride", mw)
		Run._fix_faulds(sk, mw)
		Run.drape(ap, sk, "stride")
	else:
		make(ap, sk, "walk_glb", "stride", WALK_ALL)
	make(ap, sk, "sprint_armed", "sprint_all", RUN_ARMED)
	make(ap, sk, "sprint_free", "sprint_free_all", RUN_FREE)


## `v`: tw / ctw giro de cadera y hombros (°), roll caída de cadera (°), sway vaivén de lado (m), bob bote (m),
## armL / armR braceo (°), elbow codo extra (°), nod cabeceo (°). Lo que falte es 0.
static func make(ap: AnimationPlayer, sk: Skeleton3D, src: String, dst: String, v: Dictionary) -> void:
	if not ap.has_animation(src) or ap.has_animation(dst):
		return
	var a := ap.get_animation(src)
	var side: Array = [] # +1 pie izquierdo delante, -1 derecho
	var lift: Array = [] # +1 pie izquierdo en el aire, -1 derecho
	var span: Array = []
	var held: Array = [] # mano de la espada respecto a la cadera
	var feet: Array = []
	var mz := 0.001
	var my := 0.001
	for i in N:
		_pose(sk, a, a.length * i / float(N))
		var l: Transform3D = ST._g(sk, "Foot.L")
		var r: Transform3D = ST._g(sk, "Foot.R")
		feet.append([l, r])
		if v.get("holdR", false):
			held.append(ST._g(sk, "Hips").affine_inverse() * ST._g(sk, "Hand.R"))
		side.append(l.origin.z - r.origin.z)
		lift.append(l.origin.y - r.origin.y)
		mz = maxf(mz, absf(l.origin.z - r.origin.z))
		my = maxf(my, absf(l.origin.y - r.origin.y))
	for i in N:
		side[i] = float(side[i]) / mz
		lift[i] = float(lift[i]) / my
		span.append(absf(side[i]))
	var bones := ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder.L", "Shoulder.R", "UpperArm.L", "UpperArm.R",
		"Forearm.L", "Forearm.R", "Pauldron.L", "Pauldron.R", "Thigh.L", "Shin.L", "Foot.L", "Thigh.R", "Shin.R", "Foot.R"]
	var rot := {} # hueso -> [N+1 rotaciones]
	var pos := {}
	for n in bones:
		if ST._b(sk, n) >= 0:
			rot[ST._b(sk, n)] = []
	for n in ["Hips", "Pauldron.L", "Pauldron.R"]:
		if ST._b(sk, n) >= 0:
			pos[ST._b(sk, n)] = []
	for k in N + 1:
		var i := k % N
		_pose(sk, a, a.length * i / float(N))
		var s: float = side[i]
		var late: float = side[posmod(i - 4, N)] # el antebrazo y la cabeza llegan después
		var up: float = lift[i]
		var tw := float(v.get("tw", 0.0))
		var roll := float(v.get("roll", 0.0))
		var hips := ST._b(sk, "Hips")
		var parent := sk.get_bone_parent(hips)
		var pg := ST._global(sk, parent) if parent >= 0 else Transform3D.IDENTITY
		var hp: Vector3 = ST._g(sk, "Hips").origin
		hp.x -= float(v.get("sway", 0.0)) * up # sobre el pie que carga
		hp.y += float(v.get("bob", 0.0)) * (0.5 - float(span[posmod(i - 2, N)]))
		sk.set_bone_pose_position(hips, pg.affine_inverse() * hp)
		_rot(sk, "Hips", Vector3.UP, -tw * s)
		_rot(sk, "Hips", Vector3.BACK, -roll * up)
		var ctw := float(v.get("ctw", 0.0))
		_rot(sk, "Spine", Vector3.BACK, roll * 0.7 * up) # el tronco compensa la cadera
		_rot(sk, "Chest", Vector3.UP, (tw + ctw) * late)
		_rot(sk, "Neck", Vector3.UP, -ctw * 0.5 * late)
		_rot(sk, "Head", Vector3.UP, -ctw * 0.5 * late)
		_rot(sk, "Head", Vector3.RIGHT, float(v.get("nod", 0.0)) * (float(span[posmod(i - 3, N)]) - 0.5))
		for sd in ["L", "R"]:
			var sg := 1.0 if sd == "L" else -1.0
			var amp := float(v.get("arm" + sd, 0.0))
			if amp != 0.0:
				_rot(sk, "Shoulder." + sd, Vector3.UP, amp * 0.2 * s)
				_rot(sk, "UpperArm." + sd, Vector3.RIGHT, amp * s * sg) # al revés que su pierna
				_rot(sk, "Forearm." + sd, Vector3.RIGHT, -float(v.get("elbow", 0.0)) * clampf(-late * sg, 0.0, 1.0) * signf(amp))
				if ST._b(sk, "Pauldron." + sd) >= 0:
					ST._pauldron(sk, sd)
		if not held.is_empty():
			var want: Transform3D = ST._g(sk, "Hips") * (held[i] as Transform3D)
			var elbow: Vector3 = ST._g(sk, "Forearm.R").origin - ST._g(sk, "UpperArm.R").origin.lerp(ST._g(sk, "Hand.R").origin, 0.5)
			ST._ik(sk, "UpperArm.R", "Forearm.R", "Hand.R", want.origin, elbow)
			ST._turn_arm(sk, "R", want.basis.orthonormalized())
			ST._pauldron(sk, "R")
		for j in 2:
			var sd: String = ["L", "R"][j]
			var f: Transform3D = feet[i][j]
			ST._ik(sk, "Thigh." + sd, "Shin." + sd, "Foot." + sd, f.origin, Vector3(0, 0, 1))
			ST._set_basis(sk, "Foot." + sd, f.basis.orthonormalized())
		for b in rot:
			rot[b].append(sk.get_bone_pose_rotation(b))
		for b in pos:
			pos[b].append(sk.get_bone_pose_position(b))
	var out := a.duplicate(true) as Animation
	out.loop_mode = Animation.LOOP_LINEAR
	var path := String(a.track_get_path(0).get_concatenated_names())
	_write(out, sk, path, rot, Animation.TYPE_ROTATION_3D, a.length)
	_write(out, sk, path, pos, Animation.TYPE_POSITION_3D, a.length)
	sk.reset_bone_poses()
	ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation(dst, out)


static func _pose(sk: Skeleton3D, a: Animation, t: float) -> void:
	sk.reset_bone_poses()
	ST._apply(sk, a, t)


static func _rot(sk: Skeleton3D, n: String, axis: Vector3, deg: float) -> void:
	if deg != 0.0 and ST._b(sk, n) >= 0:
		ST._set_basis(sk, n, Basis(axis, deg_to_rad(deg)) * ST._g(sk, n).basis)


static func _write(out: Animation, sk: Skeleton3D, path: String, keys: Dictionary, type: int, length: float) -> void:
	for b in keys:
		var np := NodePath(path + ":" + sk.get_bone_name(b))
		var tr := out.find_track(np, type)
		if tr < 0:
			tr = out.add_track(type)
			out.track_set_path(tr, np)
		while out.track_get_key_count(tr) > 0:
			out.track_remove_key(tr, 0)
		for k in keys[b].size():
			var t: float = length * k / N
			if type == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(tr, t, keys[b][k])
			else:
				out.position_track_insert_key(tr, t, keys[b][k])
