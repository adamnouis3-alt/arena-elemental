## Animación compartida de los humanoides jugables: un solo juego de clips (los del héroe, assets/anim/hero_clips.res,
## sobre el esqueleto humanoide del VRM) que se lleva por retargeting a cualquier otro esqueleto humanoide al pedirlo.
## Así el elfo salta, cae, aterriza, rueda y vuela con los mismos clips que el héroe, sin copiarlos en su GLB ni hornear
## otra versión: cada clip se convierte la primera vez que hace falta y queda en caché (static) para todos los elfos.
##
## Método (por hueso, en el espacio del esqueleto): giro global del héroe respecto a su reposo, D = G_h · R_h⁻¹, aplicado
## al reposo del destino alineado con el del héroe: G_d = M·D·M⁻¹ · A · R_d. A gira cada hueso del destino para que
## apunte como el del héroe en reposo (T frente a A, brazos más o menos abiertos); M pasa de los ejes del héroe a los del
## destino (arriba, izquierda). La cadera se desplaza en proporción a la altura de cada cadera. Los huesos que no están en
## el mapa (placas de armadura, giro del antebrazo, capa, pelo) quedan en su reposo respecto al padre.
extends RefCounted

const LIB := "res://assets/anim/hero_clips.res"
const VRM := "res://assets/heroe/heroe.vrm"
const FPS := 30.0
const PREFIX := "sh/" # biblioteca del AnimationPlayer de destino

## Hueso del héroe (perfil humanoide de Godot) -> hueso del elfo (elfo.glb y la hechicera, que comparten nombres).
const ELF := {
	"Hips": "Hips", "Spine": "Spine", "UpperChest": "Chest", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "Forearm.L", "LeftHand": "Hand.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "Forearm.R", "RightHand": "Hand.R",
	"LeftUpperLeg": "Thigh.L", "LeftLowerLeg": "Shin.L", "LeftFoot": "Foot.L", "LeftToes": "Toes.L",
	"RightUpperLeg": "Thigh.R", "RightLowerLeg": "Shin.R", "RightFoot": "Foot.R", "RightToes": "Toes.R",
	"LeftIndexProximal": "Index1.L", "LeftIndexIntermediate": "Index2.L", "LeftIndexDistal": "Index3.L",
	"LeftMiddleProximal": "Middle1.L", "LeftMiddleIntermediate": "Middle2.L", "LeftMiddleDistal": "Middle3.L",
	"LeftRingProximal": "Ring1.L", "LeftRingIntermediate": "Ring2.L", "LeftRingDistal": "Ring3.L",
	"LeftLittleProximal": "Pinky1.L", "LeftLittleIntermediate": "Pinky2.L", "LeftLittleDistal": "Pinky3.L",
	"LeftThumbMetacarpal": "Thumb1.L", "LeftThumbProximal": "Thumb2.L", "LeftThumbDistal": "Thumb3.L",
	"RightIndexProximal": "Index1.R", "RightIndexIntermediate": "Index2.R", "RightIndexDistal": "Index3.R",
	"RightMiddleProximal": "Middle1.R", "RightMiddleIntermediate": "Middle2.R", "RightMiddleDistal": "Middle3.R",
	"RightRingProximal": "Ring1.R", "RightRingIntermediate": "Ring2.R", "RightRingDistal": "Ring3.R",
	"RightLittleProximal": "Pinky1.R", "RightLittleIntermediate": "Pinky2.R", "RightLittleDistal": "Pinky3.R",
	"RightThumbMetacarpal": "Thumb1.R", "RightThumbProximal": "Thumb2.R", "RightThumbDistal": "Thumb3.R",
}
## Hueso que marca hacia dónde apunta cada uno en reposo (para alinear los reposos); sin entrada, no se alinea.
const AIM := {
	"Hips": "Spine", "Spine": "UpperChest", "UpperChest": "Neck", "Neck": "Head",
	"LeftShoulder": "LeftUpperArm", "LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand", "LeftHand": "LeftMiddleProximal",
	"RightShoulder": "RightUpperArm", "RightUpperArm": "RightLowerArm", "RightLowerArm": "RightHand", "RightHand": "RightMiddleProximal",
	"LeftUpperLeg": "LeftLowerLeg", "LeftLowerLeg": "LeftFoot", "LeftFoot": "LeftToes",
	"RightUpperLeg": "RightLowerLeg", "RightLowerLeg": "RightFoot", "RightFoot": "RightToes",
	"LeftIndexProximal": "LeftIndexIntermediate", "LeftIndexIntermediate": "LeftIndexDistal",
	"LeftMiddleProximal": "LeftMiddleIntermediate", "LeftMiddleIntermediate": "LeftMiddleDistal",
	"LeftRingProximal": "LeftRingIntermediate", "LeftRingIntermediate": "LeftRingDistal",
	"LeftLittleProximal": "LeftLittleIntermediate", "LeftLittleIntermediate": "LeftLittleDistal",
	"LeftThumbMetacarpal": "LeftThumbProximal", "LeftThumbProximal": "LeftThumbDistal",
	"RightIndexProximal": "RightIndexIntermediate", "RightIndexIntermediate": "RightIndexDistal",
	"RightMiddleProximal": "RightMiddleIntermediate", "RightMiddleIntermediate": "RightMiddleDistal",
	"RightRingProximal": "RightRingIntermediate", "RightRingIntermediate": "RightRingDistal",
	"RightLittleProximal": "RightLittleIntermediate", "RightLittleIntermediate": "RightLittleDistal",
	"RightThumbMetacarpal": "RightThumbProximal", "RightThumbProximal": "RightThumbDistal",
}
## Huesos cuyo giro se hereda del padre (sin hueso al que apuntar, el final de la cadena): misma alineación que él.
const AIM_FROM_PARENT := {"Head": "Neck", "LeftToes": "LeftFoot", "RightToes": "RightFoot",
	"LeftIndexDistal": "LeftIndexIntermediate", "LeftMiddleDistal": "LeftMiddleIntermediate", "LeftRingDistal": "LeftRingIntermediate",
	"LeftLittleDistal": "LeftLittleIntermediate", "LeftThumbDistal": "LeftThumbProximal",
	"RightIndexDistal": "RightIndexIntermediate", "RightMiddleDistal": "RightMiddleIntermediate", "RightRingDistal": "RightRingIntermediate",
	"RightLittleDistal": "RightLittleIntermediate", "RightThumbDistal": "RightThumbProximal"}

## Cadenas que no tienen pareja en el héroe y cuelgan: se doblan hacia abajo (en el espacio del modelo) en esta
## proporción, para que la capa y el pelo no se queden tiesos siguiendo el pecho al rodar, volar o agacharse.
const HANG := {"Cape": 0.55, "Hair": 0.3}
const HANG_MAX := 0.45 # rad
## Huesos auxiliares del elfo que sus propios clips mueven a partir de otro (medido en elfo.glb: el codo y la rodilla
## giran justo la mitad que antebrazo y espinilla y sostienen el volumen de la articulación; el giro del antebrazo
## se lleva parte del giro de la muñeca). Sin ellos, al doblarse mucho la articulación se pellizca.
## [hueso guía, proporción, solo el giro alrededor del eje del hueso guía]
const HELP := {"ElbowHelp.L": ["Forearm.L", 0.5, false], "ElbowHelp.R": ["Forearm.R", 0.5, false],
	"KneeHelp.L": ["Shin.L", 0.5, false], "KneeHelp.R": ["Shin.R", 0.5, false],
	"ForearmTwist.L": ["Hand.L", 0.5, true], "ForearmTwist.R": ["Hand.R", 0.5, true]}

static var _src := {} # reposo del héroe: nombre -> {i, parent, rest (Transform3D local), g (global)}
static var _order: Array = [] # huesos del héroe, padres antes que hijos
static var _cache := {} # clave de esqueleto + clip -> Animation convertida
static var _rigs := {} # clave de esqueleto -> datos del destino (alineaciones, M, escala)


static func lib() -> AnimationLibrary:
	return load(LIB) as AnimationLibrary if ResourceLoader.exists(LIB) else null


static func has(clip: String) -> bool:
	var l := lib()
	return l != null and l.has_animation(clip)


## Reposo del esqueleto del héroe (se lee una vez del VRM).
static func _hero_rest() -> bool:
	if not _src.is_empty():
		return true
	if not ResourceLoader.exists(VRM):
		return false
	var root: Node = (load(VRM) as PackedScene).instantiate()
	var sk: Skeleton3D = null
	for n in root.find_children("*", "Skeleton3D", true, false):
		sk = n
		break
	if sk == null:
		root.free()
		return false
	_read_rest(sk, _src)
	_order = _src.keys()
	_order.sort_custom(func(a, b): return int(_src[a].depth) < int(_src[b].depth))
	root.free()
	return true


static func _read_rest(sk: Skeleton3D, out: Dictionary) -> void:
	for i in sk.get_bone_count():
		var g := sk.get_bone_rest(i)
		var p := sk.get_bone_parent(i)
		var d := 0
		while p >= 0:
			g = sk.get_bone_rest(p) * g
			p = sk.get_bone_parent(p)
			d += 1
		out[sk.get_bone_name(i)] = {"i": i, "parent": sk.get_bone_name(sk.get_bone_parent(i)) if sk.get_bone_parent(i) >= 0 else "",
			"rest": sk.get_bone_rest(i), "g": g, "depth": d}


## Base de ejes de un esqueleto en reposo: x = hacia su izquierda, y = arriba, z = x × y.
static func _frame(rest: Dictionary, hips: String, head: String, l: String, r: String) -> Basis:
	var up: Vector3 = (rest[head].g.origin - rest[hips].g.origin).normalized()
	var left: Vector3 = (rest[l].g.origin - rest[r].g.origin)
	left = (left - up * left.dot(up)).normalized()
	return Basis(left, up, left.cross(up)).orthonormalized()


## Datos del esqueleto de destino (una vez por tipo de esqueleto).
static func _rig(sk: Skeleton3D, map: Dictionary) -> Dictionary:
	var key := "%s:%d" % [sk.get_bone_name(0), sk.get_bone_count()]
	if _rigs.has(key):
		return _rigs[key]
	var dst := {}
	_read_rest(sk, dst)
	var M := _frame(dst, map.Hips, map.Head, map.LeftUpperArm, map.RightUpperArm) * _frame(_src, "Hips", "Head", "LeftUpperArm", "RightUpperArm").inverse()
	var Mq := M.get_rotation_quaternion()
	var align := {}
	for hb in map:
		var db: String = map[hb]
		if not dst.has(db) or not _src.has(hb):
			continue
		var a := Quaternion.IDENTITY
		var to: String = AIM.get(hb, "")
		if to != "" and map.has(to) and dst.has(map[to]):
			var dh: Vector3 = Mq * (_src[to].g.origin - _src[hb].g.origin)
			var dd: Vector3 = dst[map[to]].g.origin - dst[db].g.origin
			if dh.length() > 1e-4 and dd.length() > 1e-4:
				a = Quaternion(dd.normalized(), dh.normalized())
		align[hb] = a
	for hb in AIM_FROM_PARENT: # el final de la cadena se alinea como su padre
		if align.has(hb) and align.has(AIM_FROM_PARENT[hb]):
			align[hb] = align[AIM_FROM_PARENT[hb]]
	var hh: float = _src.Hips.g.origin.y
	var dh2: float = (Mq.inverse() * dst[map.Hips].g.origin).y
	# huesos colgantes, padres antes que hijos, con el hijo al que apuntan
	var hang := []
	var names: Array = dst.keys()
	names.sort_custom(func(a, b): return int(dst[a].depth) < int(dst[b].depth))
	for b in names:
		for pre in HANG:
			if String(b).begins_with(pre):
				var child := ""
				for c in names:
					if dst[c].parent == b:
						child = c
						break
				var dir: Vector3 = (dst[child].g.origin - dst[b].g.origin) if child != "" else Vector3.ZERO
				if dir.length() > 1e-4:
					hang.append([b, dir.normalized(), float(HANG[pre])])
	var down: Vector3 = -(Mq * Vector3.UP)
	var r := {"dst": dst, "M": Mq, "align": align, "hip_k": dh2 / hh if absf(hh) > 1e-4 else 1.0, "key": key,
		"hang": hang, "down": down}
	_rigs[key] = r
	return r


## Nombre del clip compartido en el AnimationPlayer de destino (lo convierte y lo añade si aún no está); "" si no hay.
static func ensure(ap: AnimationPlayer, sk: Skeleton3D, clip: String, map := ELF) -> String:
	if ap == null or sk == null or not has(clip):
		return ""
	var nm := PREFIX + clip
	if ap.has_animation(nm):
		return nm
	if not _hero_rest():
		return ""
	var rig := _rig(sk, map)
	var ck: String = rig.key + "|" + clip
	if not _cache.has(ck):
		_cache[ck] = _convert(lib().get_animation(clip), rig, map, String(ap.get_node(ap.root_node).get_path_to(sk)))
	var al: AnimationLibrary
	if ap.has_animation_library("sh"):
		al = ap.get_animation_library("sh")
	else:
		al = AnimationLibrary.new()
		ap.add_animation_library("sh", al)
	al.add_animation(clip, _cache[ck])
	return nm


## Convierte un clip del héroe al esqueleto de destino, muestreado a FPS.
static func _convert(src: Animation, rig: Dictionary, map: Dictionary, skel_path: String) -> Animation:
	var dst: Dictionary = rig.dst
	var M: Quaternion = rig.M
	var Mi := M.inverse()
	var align: Dictionary = rig.align
	# pistas del original por hueso
	var rt := {}
	var pt := {}
	for t in src.get_track_count():
		var bn := String(src.track_get_path(t).get_concatenated_subnames())
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rt[bn] = t
		elif src.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pt[bn] = t
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = src.loop_mode
	var tr := {}
	for hb in map:
		if align.has(hb):
			var i := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(i, NodePath("%s:%s" % [skel_path, map[hb]]))
			tr[hb] = i
	for h in rig.hang:
		var i := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(i, NodePath("%s:%s" % [skel_path, h[0]]))
		tr["~" + String(h[0])] = i
	var helps := []
	for hb in HELP:
		var g: String = HELP[hb][0]
		if dst.has(hb) and dst.has(g) and dst[hb].parent == dst[g].parent:
			var i := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(i, NodePath("%s:%s" % [skel_path, hb]))
			helps.append([hb, g, float(HELP[hb][1]), bool(HELP[hb][2]), i])
	var hip_t := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hip_t, NodePath("%s:%s" % [skel_path, map.Hips]))
	var n := maxi(1, int(ceil(src.length * FPS)))
	var hip_rest_h: Vector3 = _src.Hips.g.origin
	var hip_parent: String = dst[map.Hips].parent
	for f in n + 1:
		var t := minf(f / FPS, src.length)
		# poses globales del héroe en este instante (solo giro; la cadera también posición)
		var gq := {}
		var hip_pos: Vector3 = hip_rest_h
		for hb in _order:
			var b: Dictionary = _src[hb]
			var lq: Quaternion = src.rotation_track_interpolate(rt[hb], t) if rt.has(hb) else b.rest.basis.get_rotation_quaternion()
			var pq: Quaternion = gq.get(b.parent, Quaternion.IDENTITY) if b.parent != "" else Quaternion.IDENTITY
			gq[hb] = pq * lq
			if hb == "Hips" and pt.has("Hips"):
				var lp: Vector3 = src.position_track_interpolate(pt.Hips, t)
				var pg: Transform3D = _src[b.parent].g if b.parent != "" else Transform3D()
				hip_pos = pg * lp
		# poses globales del destino
		var loc := {} # giro local de cada hueso del mapa en este instante
		var dg := {} # giros globales de los huesos fuera del mapa (memo de _dst_global)
		var dq := {}
		for hb in map:
			if not align.has(hb):
				continue
			var D: Quaternion = gq[hb] * _src[hb].g.basis.get_rotation_quaternion().inverse()
			dq[map[hb]] = (M * D * Mi) * align[hb] * dst[map[hb]].g.basis.get_rotation_quaternion()
		for hb in map:
			if not tr.has(hb):
				continue
			var db: String = map[hb]
			var pg_q := _dst_global(db, dst, dq, dg)
			var parent: String = dst[db].parent
			var ppq: Quaternion = _dst_global(parent, dst, dq, dg) if parent != "" else Quaternion.IDENTITY
			var lq := (ppq.inverse() * pg_q).normalized()
			loc[db] = lq
			out.rotation_track_insert_key(tr[hb], t, lq)
		for h in helps: # auxiliares: parte del giro del hueso guía (los dos cuelgan del mismo padre)
			var gr: Quaternion = dst[h[1]].rest.basis.get_rotation_quaternion()
			var D: Quaternion = loc.get(h[1], gr) * gr.inverse() # giro del guía respecto a su reposo, en el marco del padre
			if h[3]: # solo el giro alrededor del eje del guía (antebrazo -> mano)
				var ax: Vector3 = dst[h[1]].rest.origin.normalized()
				var pr: Vector3 = ax * Vector3(D.x, D.y, D.z).dot(ax)
				D = Quaternion(pr.x, pr.y, pr.z, D.w).normalized() if pr.length() > 1e-6 or absf(D.w) > 1e-6 else Quaternion.IDENTITY
			var hr: Quaternion = dst[h[0]].rest.basis.get_rotation_quaternion()
			out.rotation_track_insert_key(h[4], t, (Quaternion.IDENTITY.slerp(D, h[2]) * hr).normalized())
		# capa y pelo: su giro siguiendo al padre, doblado hacia abajo
		for h in rig.hang:
			var b: String = h[0]
			var parent: String = dst[b].parent
			var ppq: Quaternion = _dst_global(parent, dst, dq, dg) if parent != "" else Quaternion.IDENTITY
			var g: Quaternion = ppq * dst[b].rest.basis.get_rotation_quaternion()
			var now: Vector3 = (g * dst[b].g.basis.get_rotation_quaternion().inverse()) * h[1]
			var ax: Vector3 = now.cross(rig.down)
			if ax.length() > 1e-3: # como mucho HANG_MAX por hueso: boca abajo (voltereta) la capa no se estira hasta el suelo
				g = Quaternion(ax.normalized(), minf(now.angle_to(rig.down) * h[2], HANG_MAX)) * g
			dq[b] = g
			out.rotation_track_insert_key(tr["~" + b], t, (ppq.inverse() * g).normalized())
		# cadera: desplazamiento respecto al reposo, en los ejes y la escala del destino
		var dp: Vector3 = M * (hip_pos - hip_rest_h) * float(rig.hip_k)
		var hg: Vector3 = dst[map.Hips].g.origin + dp
		var ppos := Transform3D()
		if hip_parent != "":
			ppos = dst[hip_parent].g # el padre de la cadera (Root) no se anima
		out.position_track_insert_key(hip_t, t, ppos.affine_inverse() * hg)
	return out


## Giro global de un hueso del destino: el calculado si está en el mapa, si no el de su padre por su reposo local.
static func _dst_global(db: String, dst: Dictionary, dq: Dictionary, memo: Dictionary) -> Quaternion:
	if dq.has(db):
		return dq[db]
	if memo.has(db):
		return memo[db]
	var b: Dictionary = dst[db]
	var q: Quaternion = b.rest.basis.get_rotation_quaternion()
	if b.parent != "":
		q = _dst_global(b.parent, dst, dq, memo) * q
	memo[db] = q
	return q
