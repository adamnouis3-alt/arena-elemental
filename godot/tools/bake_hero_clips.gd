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
## [pack, source clip, our name, mirrored?]. Sword clips are mirrored: the pack swings with the right hand and
## our hero holds the weapon in the VRM's left hand (hero_vrm.gd: arm_r drives LeftUpperArm).
const CLIPS := [
	["ual1", "Idle_Loop", "idle"], ["ual1", "Walk_Loop", "walk"], ["ual1", "Jog_Fwd_Loop", "jog"],
	["ual1", "Sprint_Loop", "sprint"], ["ual1", "Jump_Start", "jump_start"], ["ual1", "Jump_Loop", "jump_loop"],
	["ual1", "Jump_Land", "jump_land"], ["ual1", "Roll", "roll"], ["ual1", "Crouch_Idle_Loop", "crouch_idle"],
	["ual1", "Crouch_Fwd_Loop", "crouch_walk"], ["ual1", "Sword_Idle", "sword_idle", true], ["ual1", "Sword_Attack", "sword_attack", true],
	["ual1", "Hit_Chest", "hit"], ["ual1", "Death01", "death"], ["ual1", "Swim_Fwd_Loop", "swim"], ["ual1", "Swim_Idle_Loop", "swim_idle"],
	["ual1", "Punch_Cross", "punch"],
	["ual2", "ClimbUp_1m_RM", "climb_up"], ["ual2", "NinjaJump_Start", "leap_start"], ["ual2", "NinjaJump_Idle_Loop", "leap_air"],
	["ual2", "NinjaJump_Land", "leap_land"], ["ual2", "Slide_Start", "slide_start"], ["ual2", "Slide_Loop", "slide"],
	["ual2", "Slide_Exit", "slide_exit"], ["ual2", "Sword_Regular_A", "sword_a", true], ["ual2", "Sword_Regular_B", "sword_b", true],
	["ual2", "Sword_Regular_A_Rec", "sword_a_rec", true], ["ual2", "Sword_Regular_B_Rec", "sword_b_rec", true],
	["ual2", "Sword_Regular_C", "sword_c", true], ["ual2", "Sword_Regular_Combo", "sword_combo", true], ["ual2", "Melee_Hook", "hook"],
	["ual2", "Melee_Hook_Rec", "hook_rec"], ["ual2", "Sword_Dash_RM", "sword_dash", true], ["ual2", "Sword_Block", "sword_block", true],
	["ual2", "Hit_Knockback", "knockback"],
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
			var a := _bake(ap, sk, map, ref, C, src_nm, c.size() > 3 and bool(c[3]))
			lib.add_animation(String(c[2]), a)
			print("baked ", c[2], " ", snappedf(a.length, 0.01), " s, ", a.get_track_count(), " tracks")
		sc.queue_free()
	if only.is_empty() or only.has("extra"):
		_extras(lib)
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


func _bake(ap: AnimationPlayer, sk: Skeleton3D, map: Dictionary, ref: Dictionary, C: Basis, nm: String, mirror := false) -> Animation:
	var src_anim := ap.get_animation(nm)
	var a := Animation.new()
	a.length = src_anim.length
	a.loop_mode = Animation.LOOP_LINEAR if (nm.ends_with("_Loop") or src_anim.loop_mode != Animation.LOOP_NONE) else Animation.LOOP_NONE
	var s_of := {} # target bone index -> source bone index
	for k in map:
		var si := sk.find_bone(k)
		var ti := tgt.find_bone(map[k])
		if mirror: # the source's right side drives our left side, reflected (M D M) below
			ti = tgt.find_bone(_swap_lr(String(map[k])))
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
	var M := _mirror_basis()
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
				if mirror:
					D = M * D * M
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
		if mirror:
			dlt = M * dlt
		var p0 := tgt.get_bone_parent(t_hips)
		var local_off := ((t_rest[p0] as Transform3D).basis.inverse() * dlt) if p0 >= 0 else dlt
		a.position_track_insert_key(pos_tr, t, tgt.get_bone_rest(t_hips).origin + local_off)
	return a


static func _swap_lr(b: String) -> String:
	if b.begins_with("Left"):
		return "Right" + b.substr(4)
	if b.begins_with("Right"):
		return "Left" + b.substr(5)
	return b


## The character's frame in the target's model space: [lateral (to its left), up, forward].
func _t_frame() -> Basis:
	var tp := func(b: String) -> Vector3: return (t_rest[tgt.find_bone(b)] as Transform3D).origin
	return _frame(tp.call("Hips"), tp.call("Head"), tp.call("LeftUpperLeg"), tp.call("RightUpperLeg"))


## Reflection across the character's mid plane (I - 2 l lᵀ): M D M mirrors a rotation left ↔ right.
func _mirror_basis() -> Basis:
	var l := _t_frame().x
	return Basis(Vector3(1, 0, 0) - 2.0 * l * l.x, Vector3(0, 1, 0) - 2.0 * l * l.y, Vector3(0, 0, 1) - 2.0 * l * l.z)



# ============================================================ authored and composed clips
const BL := 0.08 # s blend between composed segments
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]
const R_ARM := ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand", "RightThumb", "RightIndex", "RightMiddle",
	"RightRing", "RightLittle"]
## limb bone -> the child its direction points at
const LIMB := {"LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand", "RightUpperArm": "RightLowerArm",
	"RightLowerArm": "RightHand", "LeftUpperLeg": "LeftLowerLeg", "LeftLowerLeg": "LeftFoot", "RightUpperLeg": "RightLowerLeg",
	"RightLowerLeg": "RightFoot", "LeftFoot": "LeftToes", "RightFoot": "RightToes"}


func _extras(lib: AnimationLibrary) -> void:
	lib.add_animation("climb_wall", _climb_wall(lib))
	print("authored climb_wall")
	# stealth kill (takedowns.gd TK_DUR 1.05 s, the blow at TK_KILL .5): crouched, the free hand grabs (hook), the
	# blade hand stabs down (sword_b, its fastest frame at .27 s lands at .525 s), the grabbing arm holds on
	lib.add_animation("tk_sigilo", _compose(lib, 1.05, [["crouch_idle", 0.0, 0.1, 0.0, 0.1], ["hook", 0.0, 0.27, 0.1, 0.3],
		["sword_b", 0.045, 0.53, 0.3, 0.785], ["sword_b_rec", 0.0, 0.4, 0.785, 1.05]],
		[[R_ARM, "hook", 0.27, 0.28, 0.95]]))
	# execution (EX_DUR 1.25 s, the blow at EX_KILL .55 = .69 s): sword_c's spinning cut, its fastest frame at .67 s
	lib.add_animation("tk_ejec", _compose(lib, 1.25, [["sword_c", 0.0, 1.23, 0.0, 1.25]], []))
	# Chivalry-style swings (hero_clips.gd SWING: windup / release / recovery marks in clip seconds)
	lib.add_animation("atk_sl_a", _compose(lib, 1.4, [["sword_a", 0.0, 0.43, 0.0, 0.43], ["sword_a_rec", 0.0, 0.97, 0.43, 1.4]], []))
	lib.add_animation("atk_sl_b", _compose(lib, 1.56, [["sword_b", 0.0, 0.53, 0.0, 0.53], ["sword_b_rec", 0.0, 1.03, 0.53, 1.56]], []))
	print("composed tk_sigilo, tk_ejec, atk_sl_a, atk_sl_b")


func _order() -> Array:
	var order: Array = []
	var stack: Array = Array(tgt.get_parentless_bones())
	while not stack.is_empty():
		var bi: int = stack.pop_back()
		order.append(bi)
		stack.append_array(Array(tgt.get_bone_children(bi)))
	return order


## Local rotation of bone `bn` in clip `a` at time t (rest if the clip has no track for it).
func _q(a: Animation, bn: String, t: float) -> Quaternion:
	var tr := a.find_track(NodePath("GeneralSkeleton:" + bn), Animation.TYPE_ROTATION_3D)
	if tr < 0:
		return tgt.get_bone_rest(tgt.find_bone(bn)).basis.get_rotation_quaternion()
	return a.rotation_track_interpolate(tr, t)


func _hp(a: Animation, t: float) -> Vector3:
	var tr := a.find_track(NodePath("GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	return a.position_track_interpolate(tr, t) if tr >= 0 else tgt.get_bone_rest(tgt.find_bone("Hips")).origin


## A new clip of `length` s from pieces of baked clips: segs [clip, from s, to s, out from s, out to s] (a short
## blend from the previous piece's last pose), holds [bone names / prefixes, clip, at s, out from, out to] pin
## those bones to one frame (eased in and out).
func _compose(lib: AnimationLibrary, length: float, segs: Array, holds: Array) -> Animation:
	var out := Animation.new()
	out.length = length
	var bones: Array = []
	for i in tgt.get_bone_count():
		var bn := tgt.get_bone_name(i)
		if (lib.get_animation("idle") as Animation).find_track(NodePath("GeneralSkeleton:" + bn), Animation.TYPE_ROTATION_3D) >= 0:
			bones.append(bn)
	var rt := {}
	for bn in bones:
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("GeneralSkeleton:" + bn))
		rt[bn] = tr
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, NodePath("GeneralSkeleton:Hips"))
	var n := int(round(length * FPS))
	for f in n + 1:
		var t := minf(length, f / FPS)
		var si := 0
		for i in segs.size():
			if t >= float(segs[i][3]) - 0.0001:
				si = i
		var sg: Array = segs[si]
		var a: Animation = lib.get_animation(sg[0])
		var u := clampf((t - float(sg[3])) / maxf(0.001, float(sg[4]) - float(sg[3])), 0.0, 1.0)
		var ct := lerpf(float(sg[1]), float(sg[2]), u)
		var pa: Animation = null
		var pct := 0.0
		var mix := 1.0
		if si > 0 and t - float(sg[3]) < BL:
			pa = lib.get_animation(segs[si - 1][0])
			pct = float(segs[si - 1][2])
			mix = smoothstep(0.0, 1.0, (t - float(sg[3])) / BL)
		for bn in bones:
			var q := _q(a, bn, ct)
			if pa != null:
				q = _q(pa, bn, pct).slerp(q, mix)
			for h in holds:
				var hit := false
				for pre in h[0]:
					if String(bn).begins_with(pre):
						hit = true
				if hit and t >= float(h[3]) and t <= float(h[4]):
					var e := minf(smoothstep(float(h[3]), float(h[3]) + BL, t), 1.0 - smoothstep(float(h[4]) - BL, float(h[4]), t))
					q = q.slerp(_q(lib.get_animation(h[1]), bn, float(h[2])), e)
			out.rotation_track_insert_key(rt[bn], t, q.normalized())
		var hp := _hp(a, ct)
		if pa != null:
			hp = _hp(pa, pct).lerp(hp, mix)
		out.position_track_insert_key(pt, t, hp)
	return out


## Global pose (index -> Basis) from limb directions and body rotations, in the character's frame (x its left,
## y up, z forward). P: {"dirs": {limb bone: Vector3}, "rot": {bone: Vector3 euler}}; unlisted bones keep their
## parent's turn.
func _pose(P: Dictionary) -> Dictionary:
	var F := _t_frame().orthonormalized()
	var Fi := F.inverse()
	var Dg := {}
	var g := {}
	for ti in _order():
		var bn := tgt.get_bone_name(ti)
		var p := tgt.get_bone_parent(ti)
		var D: Basis = (Dg[p] as Basis) if p >= 0 else Basis.IDENTITY
		if P.rot.has(bn):
			D = F * Basis.from_euler(P.rot[bn]) * Fi * D
		if P.dirs.has(bn):
			var c := tgt.find_bone(LIMB[bn])
			var d0: Vector3 = D * ((t_rest[c] as Transform3D).origin - (t_rest[ti] as Transform3D).origin).normalized()
			var d1: Vector3 = (F * (P.dirs[bn] as Vector3)).normalized()
			var ax := d0.cross(d1)
			if ax.length() > 0.0001:
				D = Basis(ax.normalized(), d0.angle_to(d1)) * D
		Dg[ti] = D
		g[ti] = (D * (t_rest[ti] as Transform3D).basis).orthonormalized()
	return g


func _mirror_pose(P: Dictionary) -> Dictionary:
	var o := {"dirs": {}, "rot": {}, "hip": Vector3(-(P.hip as Vector3).x, (P.hip as Vector3).y, (P.hip as Vector3).z)}
	for k in P.dirs:
		var v: Vector3 = P.dirs[k]
		o.dirs[_swap_lr(k)] = Vector3(-v.x, v.y, v.z)
	for k in P.rot:
		var e: Vector3 = P.rot[k]
		o.rot[_swap_lr(k)] = Vector3(e.x, -e.y, -e.z)
	return o


## Hand over hand up a wall (the free-run tall climb and steep slopes, hero_clips.gd): no climbing clip in the
## CC0 packs, so authored here. Key A: left hand high, right knee up; key B its mirror; 1 s loop. Fingers grip
## (climb_up's hang frame).
func _climb_wall(lib: AnimationLibrary) -> Animation:
	var A := {"hip": Vector3(0.0, 0.0, -0.06), "dirs": {
			"LeftUpperArm": Vector3(0.28, 0.92, 0.28), "LeftLowerArm": Vector3(0.05, 0.9, 0.45),
			"RightUpperArm": Vector3(-0.6, -0.3, 0.72), "RightLowerArm": Vector3(0.2, 0.8, 0.6),
			"LeftUpperLeg": Vector3(0.12, -0.96, 0.25), "LeftLowerLeg": Vector3(0.04, -0.93, 0.36), "LeftFoot": Vector3(0.0, -0.4, 0.92),
			"RightUpperLeg": Vector3(-0.5, -0.12, 0.86), "RightLowerLeg": Vector3(-0.06, -0.97, 0.22), "RightFoot": Vector3(0.0, -0.3, 0.95)},
		"rot": {"Hips": Vector3(0.18, 0.12, 0.05), "Spine": Vector3(0.05, 0.0, 0.0), "Chest": Vector3(0.0, -0.08, 0.0),
			"Head": Vector3(-0.38, 0.1, 0.0)}}
	var B := _mirror_pose(A)
	var grip: Animation = lib.get_animation("climb_up")
	var out := Animation.new()
	out.length = 1.0
	out.loop_mode = Animation.LOOP_LINEAR
	var gA := _pose(A)
	var gB := _pose(B)
	var keys := [[0.0, gA, A.hip], [0.5, gB, B.hip], [1.0, gA, A.hip]]
	var t_hips := tgt.find_bone("Hips")
	var p0 := tgt.get_bone_parent(t_hips)
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, NodePath("GeneralSkeleton:Hips"))
	var F := _t_frame().orthonormalized()
	for ti in _order():
		var bn := tgt.get_bone_name(ti)
		if (lib.get_animation("idle") as Animation).find_track(NodePath("GeneralSkeleton:" + bn), Animation.TYPE_ROTATION_3D) < 0:
			continue
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("GeneralSkeleton:" + bn))
		var fing := false
		for fn in FINGERS:
			if bn.contains(fn):
				fing = true
		for k in keys:
			var q: Quaternion
			if fing:
				q = _q(grip, bn, 0.12)
			else:
				var g: Dictionary = k[1]
				var p := tgt.get_bone_parent(ti)
				var pb: Basis = (g[p] as Basis) if p >= 0 else Basis.IDENTITY
				q = (pb.inverse() * (g[ti] as Basis)).orthonormalized().get_rotation_quaternion()
			out.rotation_track_insert_key(tr, float(k[0]), q)
	for k in keys:
		var off: Vector3 = F * (k[2] as Vector3) * t_hip_h
		var local_off: Vector3 = ((t_rest[p0] as Transform3D).basis.inverse() * off) if p0 >= 0 else off
		out.position_track_insert_key(pt, float(k[0]), tgt.get_bone_rest(t_hips).origin + local_off)
	# mid-swap the body pulls up a little (the hands change grip)
	for t in [0.25, 0.75]:
		var off2: Vector3 = F * Vector3(0, 0.03, -0.04) * t_hip_h
		var lo2: Vector3 = ((t_rest[p0] as Transform3D).basis.inverse() * off2) if p0 >= 0 else off2
		out.position_track_insert_key(pt, t, tgt.get_bone_rest(t_hips).origin + lo2)
	return out
