## Bakes Quaternius' Universal Animation Library clips (CC0, assets/anim/ual/) onto the anime hero's humanoid
## skeleton (assets/heroe/heroe.vrm, "GeneralSkeleton") and saves them as assets/anim/hero_clips.res
## (AnimationLibrary; tracks "GeneralSkeleton:<Bone>" rotation + Hips position). Not run by the game.
##   <godot> --headless --path . --script res://tools/bake_hero_clips.gd
## Retargeting: per frame every mapped source bone's GLOBAL rotation change from the source reference pose
## (clip A_TPose, frame 0) is carried over to the target's rest (VRoid rests in a T-pose) after aligning the two
## skeletons' axes (C: source space → target space, from hips→head and the leg / arm lateral axis). Bones the
## source does not have (UpperChest on pack 2, toes, eyes, hair, coat) inherit their parent's change, so their
## local pose stays at rest. Hips translation: relative to the source root bone (root motion stripped), scaled
## by the hip heights.
extends SceneTree

const VRM := "res://assets/heroe/heroe.vrm"
const OUT := "res://assets/anim/hero_clips.res"
const FPS := 30.0

const MAP1 := {"DEF-hips": "Hips", "DEF-spine.001": "Spine", "DEF-spine.002": "Chest", "DEF-spine.003": "UpperChest",
	"DEF-neck": "Neck", "DEF-head": "Head",
	"DEF-shoulder.L": "LeftShoulder", "DEF-upper_arm.L": "LeftUpperArm", "DEF-forearm.L": "LeftLowerArm", "DEF-hand.L": "LeftHand",
	"DEF-shoulder.R": "RightShoulder", "DEF-upper_arm.R": "RightUpperArm", "DEF-forearm.R": "RightLowerArm", "DEF-hand.R": "RightHand",
	"DEF-thigh.L": "LeftUpperLeg", "DEF-shin.L": "LeftLowerLeg", "DEF-foot.L": "LeftFoot", "DEF-toe.L": "LeftToes",
	"DEF-thigh.R": "RightUpperLeg", "DEF-shin.R": "RightLowerLeg", "DEF-foot.R": "RightFoot", "DEF-toe.R": "RightToes",
	"DEF-f_index.01.L": "LeftIndexProximal", "DEF-f_index.02.L": "LeftIndexIntermediate", "DEF-f_index.03.L": "LeftIndexDistal",
	"DEF-f_middle.01.L": "LeftMiddleProximal", "DEF-f_middle.02.L": "LeftMiddleIntermediate", "DEF-f_middle.03.L": "LeftMiddleDistal",
	"DEF-f_ring.01.L": "LeftRingProximal", "DEF-f_ring.02.L": "LeftRingIntermediate", "DEF-f_ring.03.L": "LeftRingDistal",
	"DEF-f_pinky.01.L": "LeftLittleProximal", "DEF-f_pinky.02.L": "LeftLittleIntermediate", "DEF-f_pinky.03.L": "LeftLittleDistal",
	"DEF-thumb.01.L": "LeftThumbMetacarpal", "DEF-thumb.02.L": "LeftThumbProximal", "DEF-thumb.03.L": "LeftThumbDistal",
	"DEF-f_index.01.R": "RightIndexProximal", "DEF-f_index.02.R": "RightIndexIntermediate", "DEF-f_index.03.R": "RightIndexDistal",
	"DEF-f_middle.01.R": "RightMiddleProximal", "DEF-f_middle.02.R": "RightMiddleIntermediate", "DEF-f_middle.03.R": "RightMiddleDistal",
	"DEF-f_ring.01.R": "RightRingProximal", "DEF-f_ring.02.R": "RightRingIntermediate", "DEF-f_ring.03.R": "RightRingDistal",
	"DEF-f_pinky.01.R": "RightLittleProximal", "DEF-f_pinky.02.R": "RightLittleIntermediate", "DEF-f_pinky.03.R": "RightLittleDistal",
	"DEF-thumb.01.R": "RightThumbMetacarpal", "DEF-thumb.02.R": "RightThumbProximal", "DEF-thumb.03.R": "RightThumbDistal"}

const MAP2 := {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest", "neck_01": "Neck", "Head": "Head",
	"clavicle_l": "LeftShoulder", "upperarm_l": "LeftUpperArm", "lowerarm_l": "LeftLowerArm", "hand_l": "LeftHand",
	"clavicle_r": "RightShoulder", "upperarm_r": "RightUpperArm", "lowerarm_r": "RightLowerArm", "hand_r": "RightHand",
	"thigh_l": "LeftUpperLeg", "calf_l": "LeftLowerLeg", "foot_l": "LeftFoot", "ball_l": "LeftToes",
	"thigh_r": "RightUpperLeg", "calf_r": "RightLowerLeg", "foot_r": "RightFoot", "ball_r": "RightToes",
	"index_01_l": "LeftIndexProximal", "index_02_l": "LeftIndexIntermediate", "index_03_l": "LeftIndexDistal",
	"middle_01_l": "LeftMiddleProximal", "middle_02_l": "LeftMiddleIntermediate", "middle_03_l": "LeftMiddleDistal",
	"ring_01_l": "LeftRingProximal", "ring_02_l": "LeftRingIntermediate", "ring_03_l": "LeftRingDistal",
	"pinky_01_l": "LeftLittleProximal", "pinky_02_l": "LeftLittleIntermediate", "pinky_03_l": "LeftLittleDistal",
	"thumb_01_l": "LeftThumbMetacarpal", "thumb_02_l": "LeftThumbProximal", "thumb_03_l": "LeftThumbDistal",
	"index_01_r": "RightIndexProximal", "index_02_r": "RightIndexIntermediate", "index_03_r": "RightIndexDistal",
	"middle_01_r": "RightMiddleProximal", "middle_02_r": "RightMiddleIntermediate", "middle_03_r": "RightMiddleDistal",
	"ring_01_r": "RightRingProximal", "ring_02_r": "RightRingIntermediate", "ring_03_r": "RightRingDistal",
	"pinky_01_r": "RightLittleProximal", "pinky_02_r": "RightLittleIntermediate", "pinky_03_r": "RightLittleDistal",
	"thumb_01_r": "RightThumbMetacarpal", "thumb_02_r": "RightThumbProximal", "thumb_03_r": "RightThumbDistal"}

## [source file, source clip, name in the library]
const CLIPS := [
	["ual1", "Idle_Loop", "idle"], ["ual1", "Walk_Loop", "walk"], ["ual1", "Jog_Fwd_Loop", "jog"],
	["ual1", "Sprint_Loop", "sprint"], ["ual1", "Jump_Start", "jump_start"], ["ual1", "Jump_Loop", "jump_loop"],
	["ual1", "Jump_Land", "jump_land"], ["ual1", "Roll", "roll"], ["ual1", "Crouch_Idle_Loop", "crouch_idle"],
	["ual1", "Crouch_Fwd_Loop", "crouch_walk"], ["ual1", "Sword_Idle", "sword_idle"], ["ual1", "Sword_Attack", "sword_attack"],
	["ual1", "Hit_Chest", "hit"], ["ual1", "Death01", "death"], ["ual1", "Swim_Fwd_Loop", "swim"], ["ual1", "Swim_Idle_Loop", "swim_idle"],
	["ual1", "Punch_Cross", "punch"],
	["ual2", "ClimbUp_1m_RM", "climb_up"], ["ual2", "NinjaJump_Start", "leap_start"], ["ual2", "NinjaJump_Idle_Loop", "leap_air"],
	["ual2", "NinjaJump_Land", "leap_land"], ["ual2", "Slide_Start", "slide_start"], ["ual2", "Slide_Loop", "slide"],
	["ual2", "Slide_Exit", "slide_exit"], ["ual2", "Sword_Regular_A", "sword_a"], ["ual2", "Sword_Regular_B", "sword_b"],
	["ual2", "Sword_Regular_C", "sword_c"], ["ual2", "Sword_Regular_Combo", "sword_combo"], ["ual2", "Melee_Hook", "hook"],
	["ual2", "Sword_Dash_RM", "sword_dash"], ["ual2", "Hit_Knockback", "knockback"],
]

var tgt: Skeleton3D
var t_rest := {} # bone index -> global rest Transform3D (target)
var t_hip_h := 1.0


func _initialize() -> void:
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = Array(a.substr(5).split(","))
	print("start")
	var vr := (load(VRM) as PackedScene).instantiate()
	root.add_child(vr)
	tgt = vr.find_child("GeneralSkeleton", true, false)
	for i in tgt.get_bone_count():
		t_rest[i] = tgt.get_bone_global_rest(i)
	t_hip_h = (t_rest[tgt.find_bone("Hips")] as Transform3D).origin.y
	var lib := AnimationLibrary.new()
	var srcs := {"ual1": ["res://assets/anim/ual/ual1.glb", MAP1], "ual2": ["res://assets/anim/ual/ual2.glb", MAP2]}
	for key in srcs:
		var sc := (load(srcs[key][0]) as PackedScene).instantiate()
		root.add_child(sc)
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
		var map: Dictionary = srcs[key][1]
		var ref := _sample(ap, sk, "A_TPose", 0.0)
		var C := _align(sk, ref, map)
		for c in CLIPS:
			if c[0] != key or (not only.is_empty() and not only.has(String(c[2]))):
				continue
			print("baking ", c[2], " ...")
			var src_nm := String(c[1])
			if not ap.has_animation(src_nm):
				src_nm = src_nm.trim_suffix("_Loop") # Godot's importer drops the _Loop suffix (and makes it loop)
			if not ap.has_animation(src_nm):
				print("MISSING ", c[1], " have: ", ap.get_animation_list())
				continue
			var a := _bake(ap, sk, map, ref, C, src_nm)
			lib.add_animation(String(c[2]), a)
			print("baked ", c[2], " ", snappedf(a.length, 0.01), " s, ", a.get_track_count(), " tracks")
		sc.queue_free()
	var err := ResourceSaver.save(lib, OUT)
	print("saved ", OUT, " err ", err, " clips ", lib.get_animation_list().size())
	quit()


## Global poses of every bone of `sk` at time t of clip `nm` ({index: Transform3D}), straight from the clip's
## tracks (local pose = track value or rest), composed parent-first.
func _sample(ap: AnimationPlayer, sk: Skeleton3D, nm: String, t: float) -> Dictionary:
	var a: Animation = ap.get_animation(nm)
	var loc := {}
	for i in sk.get_bone_count():
		loc[i] = sk.get_bone_rest(i)
	for tr in a.get_track_count():
		var bn := String(a.track_get_path(tr)).get_slice(":", 1)
		var bi := sk.find_bone(bn)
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


## Basis taking source-space directions into target space (both reference poses).
func _align(sk: Skeleton3D, ref: Dictionary, map: Dictionary) -> Basis:
	var inv := {}
	for k in map:
		inv[map[k]] = k
	var sp := func(b: String) -> Vector3: return (ref[sk.find_bone(inv[b])] as Transform3D).origin
	var tp := func(b: String) -> Vector3: return (t_rest[tgt.find_bone(b)] as Transform3D).origin
	var As := _frame(sp.call("Hips"), sp.call("Head"), sp.call("LeftUpperLeg"), sp.call("RightUpperLeg"))
	var At := _frame(tp.call("Hips"), tp.call("Head"), tp.call("LeftUpperLeg"), tp.call("RightUpperLeg"))
	return At * As.inverse()


func _frame(hips: Vector3, head: Vector3, l: Vector3, r: Vector3) -> Basis:
	var up := (head - hips).normalized()
	var lat := (l - r)
	lat = (lat - up * lat.dot(up)).normalized()
	var fw := lat.cross(up).normalized()
	return Basis(lat, up, fw)


func _bake(ap: AnimationPlayer, sk: Skeleton3D, map: Dictionary, ref: Dictionary, C: Basis, nm: String) -> Animation:
	var src_anim := ap.get_animation(nm)
	var a := Animation.new()
	a.length = src_anim.length
	a.loop_mode = Animation.LOOP_LINEAR if (nm.ends_with("_Loop") or src_anim.loop_mode != Animation.LOOP_NONE) else Animation.LOOP_NONE
	var s_of := {} # target bone index -> source bone index
	for k in map:
		var si := sk.find_bone(k)
		var ti := tgt.find_bone(map[k])
		if si >= 0 and ti >= 0:
			s_of[ti] = si
	var s_root := sk.find_bone("root")
	var s_hips := sk.find_bone(map.find_key("Hips"))
	var s_hip_h: float = (ref[s_hips] as Transform3D).origin.y - ((ref[s_root] as Transform3D).origin.y if s_root >= 0 else 0.0)
	var t_hips := tgt.find_bone("Hips")
	var rot_tr := {}
	for ti in s_of:
		var tr := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(tr, NodePath("GeneralSkeleton:" + tgt.get_bone_name(ti)))
		rot_tr[ti] = tr
	var pos_tr := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pos_tr, NodePath("GeneralSkeleton:Hips"))
	var Ci := C.inverse()
	var order: Array = [] # parents before children (the VRM lists its "Root" last)
	var stack: Array = Array(tgt.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		order.append(bi)
		stack.append_array(Array(tgt.get_bone_children(bi)))
	var n := maxi(1, int(round(src_anim.length * FPS)))
	for f in n + 1:
		var t := minf(src_anim.length, f / FPS)
		var cur := _sample(ap, sk, nm, t)
		# global delta per target bone (unmapped: the parent's)
		var g := {} # target index -> global Basis
		for ti in order:
			var D: Basis
			if s_of.has(ti):
				var si: int = s_of[ti]
				D = C * ((cur[si] as Transform3D).basis * (ref[si] as Transform3D).basis.inverse()) * Ci
			else:
				var p := tgt.get_bone_parent(ti)
				D = (g[p] * (t_rest[p] as Transform3D).basis.inverse()) if p >= 0 else Basis.IDENTITY
			g[ti] = (D * (t_rest[ti] as Transform3D).basis).orthonormalized()
		for ti in rot_tr:
			var p := tgt.get_bone_parent(ti)
			var pb: Basis = (g[p] as Basis) if p >= 0 else Basis.IDENTITY
			var q: Quaternion = (pb.inverse() * (g[ti] as Basis)).orthonormalized().get_rotation_quaternion()
			a.rotation_track_insert_key(rot_tr[ti], t, q)
		# hips: offset from the source root, in target space and scale
		var hp: Vector3 = (cur[s_hips] as Transform3D).origin - ((cur[s_root] as Transform3D).origin if s_root >= 0 else Vector3.ZERO)
		var hr: Vector3 = (ref[s_hips] as Transform3D).origin - ((ref[s_root] as Transform3D).origin if s_root >= 0 else Vector3.ZERO)
		var dlt := C * (hp - hr) * (t_hip_h / maxf(0.01, s_hip_h))
		var p0 := tgt.get_bone_parent(t_hips)
		var local_off := ((t_rest[p0] as Transform3D).basis.inverse() * dlt) if p0 >= 0 else dlt
		a.position_track_insert_key(pos_tr, t, tgt.get_bone_rest(t_hips).origin + local_off)
	return a
