## Pasa clips de la Universal Animation Library de Quaternius (CC0, assets/anim/ual/) al esqueleto de 19 huesos
## de orcos y goblins (-- models=..., nació para los elfos de IA, ya borrados) y los guarda en <modelo>_clips.res (AnimationLibrary,
## pistas "<ruta al Skeleton3D>:<hueso>": rotación de cada hueso mapeado + posición de la pelvis). No lo usa el juego.
##   <godot> --headless --path . --script res://tools/bake_elf_clips.gd -- models=res://assets/orc/orco.gltf,...
## Igual que tools/bake_hero_clips.gd (cambio de rotación GLOBAL de cada hueso respecto a la pose de referencia
## A_TPose, llevado al espacio del destino con C), más un ajuste de reposo: el elfo descansa en pose A y la fuente en
## T, así que cada hueso de brazo/pierna gira primero su dirección de reposo hasta la de la fuente (Q) y después
## aplica el cambio. Un clip por modelo: cada uno tiene su propio reposo (build_elf.py ajusta las articulaciones).
extends SceneTree

const MODELS := [] # sin models= no hace nada (los elfos de IA ya no existen)
const FPS := 30.0

## hueso de la fuente -> hueso del elfo (pack 1: rigify, pack 2: estilo UE)
const MAP1 := {"DEF-hips": "Pelvis", "DEF-spine.003": "Chest", "DEF-neck": "Neck", "DEF-head": "Head",
	"DEF-upper_arm.L": "UpperArm.L", "DEF-forearm.L": "Forearm.L", "DEF-hand.L": "Hand.L",
	"DEF-upper_arm.R": "UpperArm.R", "DEF-forearm.R": "Forearm.R", "DEF-hand.R": "Hand.R",
	"DEF-thigh.L": "Thigh.L", "DEF-shin.L": "Shin.L", "DEF-foot.L": "Foot.L",
	"DEF-thigh.R": "Thigh.R", "DEF-shin.R": "Shin.R", "DEF-foot.R": "Foot.R"}
const MAP2 := {"pelvis": "Pelvis", "spine_03": "Chest", "neck_01": "Neck", "Head": "Head",
	"upperarm_l": "UpperArm.L", "lowerarm_l": "Forearm.L", "hand_l": "Hand.L",
	"upperarm_r": "UpperArm.R", "lowerarm_r": "Forearm.R", "hand_r": "Hand.R",
	"thigh_l": "Thigh.L", "calf_l": "Shin.L", "foot_l": "Foot.L",
	"thigh_r": "Thigh.R", "calf_r": "Shin.R", "foot_r": "Foot.R"}
## hueso del elfo -> hijo hacia el que apunta (para el ajuste de reposo)
const LIMB := {"UpperArm.L": "Forearm.L", "Forearm.L": "Hand.L", "UpperArm.R": "Forearm.R", "Forearm.R": "Hand.R",
	"Thigh.L": "Shin.L", "Shin.L": "Foot.L", "Thigh.R": "Shin.R", "Shin.R": "Foot.R"}

## [pack, clip de la fuente, nombre en la biblioteca]
const CLIPS := [
	["ual1", "Idle", "idle"], ["ual1", "Walk", "walk"], ["ual1", "Jog_Fwd", "jog"], ["ual1", "Sprint", "sprint"],
	["ual1", "Sword_Idle", "sword_idle"], ["ual1", "Sword_Attack", "sword_attack"], ["ual1", "Hit_Chest", "hit"],
	["ual1", "Hit_Head", "hit_head"], ["ual1", "Death01", "death"], ["ual1", "Idle_Talking", "talk"],
	["ual1", "Spell_Simple_Shoot", "cast"], ["ual1", "Roll", "roll"],
	["ual2", "Sword_Regular_A", "sword_a"], ["ual2", "Sword_Regular_B", "sword_b"], ["ual2", "Sword_Regular_C", "sword_c"],
	["ual2", "Sword_Block", "block"], ["ual2", "Hit_Knockback", "knockback"], ["ual2", "Idle_FoldArms", "fold"],
	["ual2", "Idle_No", "look"],
]

var tgt: Skeleton3D
var t_rest := {}
var t_hip_h := 1.0
var skel_path := ""


func _initialize() -> void:
	var srcs := {}
	for key in ["ual1", "ual2"]:
		var sc := (load("res://assets/anim/ual/%s.glb" % key) as PackedScene).instantiate()
		root.add_child(sc)
		srcs[key] = sc
	var paths: Array = []
	for mdl in MODELS:
		paths.append(String(mdl))
	for a in OS.get_cmdline_user_args(): # -- models=res://a.gltf,res://b.glb (orcos y goblins)
		if a.begins_with("models="):
			paths = Array(a.substr(7).split(","))
	for mp in paths:
		if not ResourceLoader.exists(mp):
			print("MISSING model ", mp)
			continue
		var m := (load(mp) as PackedScene).instantiate()
		root.add_child(m)
		tgt = m.find_child("Skeleton3D", true, false)
		var ap0: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
		skel_path = String(ap0.get_node(ap0.root_node).get_path_to(tgt))
		t_rest.clear()
		for i in tgt.get_bone_count():
			t_rest[i] = tgt.get_bone_global_rest(i)
		t_hip_h = (t_rest[tgt.find_bone("Pelvis")] as Transform3D).origin.y
		var lib := AnimationLibrary.new()
		for key in srcs:
			var sk: Skeleton3D = srcs[key].find_children("*", "Skeleton3D", true, false)[0]
			var ap: AnimationPlayer = srcs[key].find_children("*", "AnimationPlayer", true, false)[0]
			var map: Dictionary = MAP1 if key == "ual1" else MAP2
			var ref := _sample(ap, sk, "A_TPose", 0.0)
			var C := _align(sk, ref, map)
			var Q := _rest_fix(sk, ref, map, C)
			for c in CLIPS:
				if c[0] != key:
					continue
				if not ap.has_animation(String(c[1])):
					print("MISSING ", c[1])
					continue
				lib.add_animation(String(c[2]), _bake(ap, sk, map, ref, C, Q, String(c[1])))
		var out: String = String(mp).get_basename() + "_clips.res"
		print("saved ", out, " err ", ResourceSaver.save(lib, out), " clips ", lib.get_animation_list().size())
		m.free()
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
			Animation.TYPE_SCALE_3D:
				x.basis = Basis(x.basis.get_rotation_quaternion()).scaled(a.scale_track_interpolate(tr, t))
		loc[bi] = x
	var out := {}
	var stack: Array = Array(sk.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		var p := sk.get_bone_parent(bi)
		out[bi] = ((out[p] as Transform3D) * (loc[bi] as Transform3D)) if p >= 0 else (loc[bi] as Transform3D)
		stack.append_array(Array(sk.get_bone_children(bi)))
	return out


func _align(sk: Skeleton3D, ref: Dictionary, map: Dictionary) -> Basis:
	var sp := func(b: String) -> Vector3: return (ref[sk.find_bone(map.find_key(b))] as Transform3D).origin
	var tp := func(b: String) -> Vector3: return (t_rest[tgt.find_bone(b)] as Transform3D).origin
	var As := _frame(sp.call("Pelvis"), sp.call("Head"), sp.call("Thigh.L"), sp.call("Thigh.R"))
	var At := _frame(tp.call("Pelvis"), tp.call("Head"), tp.call("Thigh.L"), tp.call("Thigh.R"))
	return At * As.inverse()


func _frame(hips: Vector3, head: Vector3, l: Vector3, r: Vector3) -> Basis:
	var up := (head - hips).normalized()
	var lat := l - r
	lat = (lat - up * lat.dot(up)).normalized()
	return Basis(lat, up, lat.cross(up).normalized())


## Por hueso del elfo: giro global que lleva su dirección de reposo (pose A) a la de la fuente en A_TPose.
func _rest_fix(sk: Skeleton3D, ref: Dictionary, map: Dictionary, C: Basis) -> Dictionary:
	var Q := {}
	for b in LIMB:
		var ti := tgt.find_bone(b)
		var tc := tgt.find_bone(LIMB[b])
		var si := sk.find_bone(map.find_key(b))
		var sc := sk.find_bone(map.find_key(LIMB[b]))
		var dt := ((t_rest[tc] as Transform3D).origin - (t_rest[ti] as Transform3D).origin).normalized()
		var ds := (C * ((ref[sc] as Transform3D).origin - (ref[si] as Transform3D).origin)).normalized()
		Q[ti] = Basis(Quaternion(dt, ds)) if dt.dot(ds) > -0.999 else Basis.IDENTITY
	# manos y pies giran con su antebrazo / espinilla (si no, la muñeca se dobla lo que se giró el brazo)
	for kv in [["Hand.L", "Forearm.L"], ["Hand.R", "Forearm.R"], ["Foot.L", "Shin.L"], ["Foot.R", "Shin.R"]]:
		Q[tgt.find_bone(kv[0])] = Q[tgt.find_bone(kv[1])]
	return Q


func _bake(ap: AnimationPlayer, sk: Skeleton3D, map: Dictionary, ref: Dictionary, C: Basis, Q: Dictionary, nm: String) -> Animation:
	var src := ap.get_animation(nm)
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = src.loop_mode
	var s_of := {}
	for k in map:
		var si := sk.find_bone(k)
		var ti := tgt.find_bone(map[k])
		if si >= 0 and ti >= 0:
			s_of[ti] = si
	var s_root := sk.find_bone("root")
	var s_hips := sk.find_bone(map.find_key("Pelvis"))
	var s_hip_h: float = (ref[s_hips] as Transform3D).origin.y - ((ref[s_root] as Transform3D).origin.y if s_root >= 0 else 0.0)
	var t_hips := tgt.find_bone("Pelvis")
	var rot_tr := {}
	for ti in s_of:
		var tr := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(tr, NodePath(skel_path + ":" + tgt.get_bone_name(ti)))
		rot_tr[ti] = tr
	var pos_tr := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pos_tr, NodePath(skel_path + ":Pelvis"))
	var Ci := C.inverse()
	var order: Array = []
	var stack: Array = Array(tgt.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		order.append(bi)
		stack.append_array(Array(tgt.get_bone_children(bi)))
	var n := maxi(1, int(round(src.length * FPS)))
	for f in n + 1:
		var t := minf(src.length, f / FPS)
		var cur := _sample(ap, sk, nm, t)
		var g := {}
		for ti in order:
			var D: Basis
			if s_of.has(ti):
				var si: int = s_of[ti]
				D = C * ((cur[si] as Transform3D).basis * (ref[si] as Transform3D).basis.inverse()) * Ci
				if Q.has(ti):
					D = D * (Q[ti] as Basis)
			else: # sin fuente (Root, pelo, faldón): sigue a su padre
				var p := tgt.get_bone_parent(ti)
				D = (g[p] * (t_rest[p] as Transform3D).basis.inverse()) if p >= 0 else Basis.IDENTITY
			g[ti] = (D * (t_rest[ti] as Transform3D).basis).orthonormalized()
		for ti in rot_tr:
			var p := tgt.get_bone_parent(ti)
			var pb: Basis = (g[p] as Basis) if p >= 0 else Basis.IDENTITY
			a.rotation_track_insert_key(rot_tr[ti], t, (pb.inverse() * (g[ti] as Basis)).orthonormalized().get_rotation_quaternion())
		var hp: Vector3 = (cur[s_hips] as Transform3D).origin - ((cur[s_root] as Transform3D).origin if s_root >= 0 else Vector3.ZERO)
		var hr: Vector3 = (ref[s_hips] as Transform3D).origin - ((ref[s_root] as Transform3D).origin if s_root >= 0 else Vector3.ZERO)
		var dlt := C * (hp - hr) * (t_hip_h / maxf(0.01, s_hip_h))
		var p0 := tgt.get_bone_parent(t_hips)
		var local_off := ((t_rest[p0] as Transform3D).basis.inverse() * dlt) if p0 >= 0 else dlt
		a.position_track_insert_key(pos_tr, t, tgt.get_bone_rest(t_hips).origin + local_off)
	return a
