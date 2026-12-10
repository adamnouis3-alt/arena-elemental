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
## [pack, source clip, our name, mirrored?]. Nothing mirrored since 2026-12-07: the hero is right-handed like the
## pack (hero_clips.gd puts the weapon in the VRM's RightHand; hero_vrm.gd's procedural arm_r still drives the left).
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
	["ual2", "Sword_Regular_A_Rec", "sword_a_rec"], ["ual2", "Sword_Regular_B_Rec", "sword_b_rec"],
	["ual2", "Sword_Regular_C", "sword_c"], ["ual2", "Sword_Regular_Combo", "sword_combo"], ["ual2", "Melee_Hook", "hook"],
	["ual2", "Melee_Hook_Rec", "hook_rec"], ["ual2", "Sword_Dash_RM", "sword_dash"], ["ual2", "Sword_Block", "sword_block"],
	["ual2", "Hit_Knockback", "knockback"],
	["ual1", "Punch_Jab", "jab"], ["ual1", "Hit_Head", "hit_head"], ["ual1", "Spell_Simple_Shoot", "spell_shoot"],
	["ual2", "OverhandThrow", "throw"],
	# vuelo anime y acrobacias de vuelo, hechos en Blender sobre el mismo esqueleto (tools/blender/hero_moves.py)
	["anime", "Fly_Hover_Loop", "fly_hover"], ["anime", "Fly_Cruise_Loop", "fly_cruise"], ["anime", "Fly_Fast_Loop", "fly_fast"],
	["anime", "Fly_Takeoff", "fly_takeoff"], ["anime", "Fly_Brake", "fly_brake"], ["anime", "Fly_Land", "fly_land"],
	["anime", "FT_Barrel", "ft_barrel"], ["anime", "FT_Drill", "ft_drill"], ["anime", "FT_Flip", "ft_flip"],
	["anime", "FT_Turn", "ft_turn"], ["anime", "FT_Impulse", "ft_impulse"],
	# quieto sin arma, guardia con katana y combate en vuelo (tools/blender/hero_moves.py)
	["anime", "Idle_Relaxed_Loop", "idle_relaxed"], ["anime", "Armed_Stance_Loop", "armed_idle"],
	["anime", "Air_Slash_H", "air_slash_h"], ["anime", "Air_Slash_Up", "air_slash_up"],
	["anime", "Air_Slash_Down", "air_slash_down"], ["anime", "Air_Spin360", "air_spin360"],
	["anime", "Air_Lunge", "air_lunge"], ["anime", "Air_Heavy_Flip", "air_heavy_flip"], ["anime", "Air_Combo3", "air_combo3"],
	# carreras de guerrero (Skyrim + SAO), carrera y esprint de cada estilo: sin arma, katana y espada (hero_moves.py)
	["anime", "Run_Warrior_Loop", "run_warrior"], ["anime", "Run_Warrior_Fast_Loop", "run_warrior_fast"],
	["anime", "Run_Katana_Loop", "run_katana"], ["anime", "Run_Katana_Fast_Loop", "run_katana_fast"],
	["anime", "Run_Sword_Loop", "run_sword"], ["anime", "Run_Sword_Fast_Loop", "run_sword_fast"],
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
	if not only.is_empty() and FileAccess.file_exists(OUT): # partial bake: keep the other clips
		var old: AnimationLibrary = ResourceLoader.load(OUT, "", ResourceLoader.CACHE_MODE_IGNORE)
		if old != null:
			for nm in old.get_animation_list():
				lib.add_animation(nm, old.get_animation(nm))
	var srcs := {"ual1": ["res://assets/anim/ual/ual1.glb", MAP1], "ual2": ["res://assets/anim/ual/ual2.glb", MAP2],
		"anime": ["res://assets/anim/anime/hero_moves.glb", MAP1]}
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
const L_ARM := ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftThumb", "LeftIndex", "LeftMiddle",
	"LeftRing", "LeftLittle"] # the free hand grabs (the pack's hook is left-handed)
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
		[[L_ARM, "hook", 0.27, 0.28, 0.95]]))
	# execution (EX_DUR 1.25 s, the blow at EX_KILL .55 = .69 s): sword_c's spinning cut, its fastest frame at .67 s
	lib.add_animation("tk_ejec", _compose(lib, 1.25, [["sword_c", 0.0, 1.23, 0.0, 1.25]], []))
	# Chivalry-style swings (hero_clips.gd SWING: windup / release / recovery marks in clip seconds)
	lib.add_animation("atk_sl_a", _compose(lib, 1.4, [["sword_a", 0.0, 0.43, 0.0, 0.43], ["sword_a_rec", 0.0, 0.97, 0.43, 1.4]], []))
	lib.add_animation("atk_sl_b", _compose(lib, 1.56, [["sword_b", 0.0, 0.53, 0.0, 0.53], ["sword_b_rec", 0.0, 1.03, 0.53, 1.56]], []))
	# fists: the hook with its recovery (the strike at .2-.27 s), like the sword swings
	lib.add_animation("atk_hook", _compose(lib, 1.07, [["hook", 0.0, 0.47, 0.0, 0.47], ["hook_rec", 0.0, 0.6, 0.47, 1.07]], []))
	print("composed tk_sigilo, tk_ejec, atk_sl_a, atk_sl_b, atk_hook")
	_footwork(lib) # (_chiv / _weapon_sets: the left-handed keyed sets, retired 2026-12-07 for the pack clips)
	lib.add_animation("mount_on", _mount_on(lib))
	print("authored mount_on")
	lib.add_animation("kick", _kick(lib))
	print("authored kick")
	# armed_idle ya no se teclea aquí: es Armed_Stance_Loop de Blender (paquete "anime"). _armed_idle queda como
	# alternativa si se quisiera la guardia anterior a dos manos.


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


## Global pose (index -> Basis) in the character's frame (x its left, y up, z forward). P keys:
##   rot  {bone: euler}: a turn of that bone (and everything below it), e.g. the chest twisting into a swing
##   dirs {limb bone: Vector3}: where that limb segment points
##   ik   {"Left" | "Right": [hand (from the shoulder, in arm lengths), elbow pole, blade dir or null, fingers dir]}:
##        two-bone arm to the hand target; with a blade direction the hand turns so the weapon (fixed grip,
##        hero_clips.gd grip) points that way
## Unlisted bones keep their parent's turn.
func _pose(P: Dictionary) -> Dictionary:
	var F := _t_frame().orthonormalized()
	var Fi := F.inverse()
	var Dg := {}
	var g := {}
	var pos := {}
	var ik: Dictionary = P.get("ik", {})
	var dirs: Dictionary = P.get("dirs", {}).duplicate()
	var hands := {}
	for ti in _order():
		var bn := tgt.get_bone_name(ti)
		var p := tgt.get_bone_parent(ti)
		var D: Basis = (Dg[p] as Basis) if p >= 0 else Basis.IDENTITY
		if p >= 0:
			pos[ti] = (pos[p] as Vector3) + (Dg[p] as Basis) * ((t_rest[ti] as Transform3D).origin - (t_rest[p] as Transform3D).origin)
		else:
			pos[ti] = (t_rest[ti] as Transform3D).origin
		if bn == "Hips" and P.has("hip"):
			pos[ti] = (pos[ti] as Vector3) + F * (P.hip as Vector3) * t_hip_h
		if P.get("rot", {}).has(bn):
			D = F * Basis.from_euler(P.rot[bn]) * Fi * D
		var side := "Left" if bn.begins_with("Left") else "Right"
		if bn.ends_with("UpperArm") and ik.has(side):
			var spec: Array = ik[side]
			var lo := tgt.find_bone(side + "LowerArm")
			var ha := tgt.find_bone(side + "Hand")
			var L1 := ((t_rest[lo] as Transform3D).origin - (t_rest[ti] as Transform3D).origin).length()
			var L2 := ((t_rest[ha] as Transform3D).origin - (t_rest[lo] as Transform3D).origin).length()
			var S: Vector3 = pos[ti]
			var T: Vector3 = (spec[0] as Vector3) if spec.size() > 4 and spec[4] == "abs" else S + F * (spec[0] as Vector3) * (L1 + L2)
			var d := clampf(S.distance_to(T), absf(L1 - L2) + 0.001, (L1 + L2) * 0.985)
			var u := (T - S).normalized()
			T = S + u * d
			var aa := (L1 * L1 - L2 * L2 + d * d) / (2.0 * d)
			var hh := sqrt(maxf(0.0, L1 * L1 - aa * aa))
			var pole: Vector3 = F * (spec[1] as Vector3)
			pole = (pole - u * pole.dot(u)).normalized()
			var E := S + u * aa + pole * hh
			dirs[bn] = Fi * (E - S).normalized()
			dirs[side + "LowerArm"] = Fi * (T - E).normalized()
			if spec[2] != null:
				hands[side + "Hand"] = [F * (spec[2] as Vector3), F * (spec[3] as Vector3)]
		if dirs.has(bn):
			var c := tgt.find_bone(LIMB[bn])
			var d0: Vector3 = D * ((t_rest[c] as Transform3D).origin - (t_rest[ti] as Transform3D).origin).normalized()
			var d1: Vector3 = (F * (dirs[bn] as Vector3)).normalized()
			var ax := d0.cross(d1)
			if ax.length() > 0.0001:
				D = Basis(ax.normalized(), d0.angle_to(d1)) * D
		if hands.has(bn):
			var bl: Vector3 = (hands[bn][0] as Vector3).normalized()
			var fg: Vector3 = hands[bn][1]
			fg = (fg - bl * fg.dot(bl)).normalized()
			var Wb := Basis(bl.cross(fg).normalized(), bl, fg) # weapon: +y the blade, +z the edge (grip below)
			var HG := Wb * _grip_basis(bn).inverse()
			D = HG * (t_rest[ti] as Transform3D).basis.orthonormalized().inverse()
		Dg[ti] = D
		g[ti] = (D * (t_rest[ti] as Transform3D).basis).orthonormalized()
	_last_pos = pos
	return g


var _last_pos := {}


## Two hands on the hilt: the pose, then the off hand's wrist put where its fist closes on the handle just
## below the weapon hand (same blade and edge directions), and the pose again.
func _pose2(P: Dictionary) -> Dictionary:
	var wh: Array = P.ik.Left
	if not P.get("two", false) or wh[2] == null:
		return _pose(P)
	var g := _pose(P)
	var F := _t_frame().orthonormalized()
	var hl := tgt.find_bone("LeftHand")
	var bl: Vector3 = (F * (wh[2] as Vector3)).normalized()
	var fg: Vector3 = F * (wh[3] as Vector3)
	fg = (fg - bl * fg.dot(bl)).normalized()
	var Wb := Basis(bl.cross(fg).normalized(), bl, fg)
	var grip_l: Vector3 = (_last_pos[hl] as Vector3) + (g[hl] as Basis) * _grip_origin("LeftHand")
	var grip_r := grip_l - bl * float(P.get("gap", 0.085)) # one fist lower on the handle (a spear: further down the haft)
	var HGr := Wb * _grip_basis("RightHand").inverse()
	var wrist_r := grip_r - HGr * _grip_origin("RightHand")
	var P2 := P.duplicate(true)
	P2.ik.Right = [wrist_r, P.ik.Right[1], wh[2], wh[3], "abs"]
	return _pose(P2)


## Where the handle sits in the hand bone's space (hero_clips.gd grip origin).
func _grip_origin(hand: String) -> Vector3:
	var side := "Left" if hand.begins_with("Left") else "Right"
	var hi := tgt.find_bone(hand)
	var inv := (t_rest[hi] as Transform3D).affine_inverse()
	var at := func(b: String) -> Vector3: return (inv * (t_rest[tgt.find_bone(side + b)] as Transform3D)).origin
	var mid: Vector3 = at.call("MiddleProximal")
	var f := mid.normalized()
	var blade: Vector3 = at.call("IndexProximal") - at.call("LittleProximal")
	blade = (blade - f * blade.dot(f)).normalized()
	var palm := blade.cross(f).normalized()
	if palm.dot((at.call("ThumbProximal") as Vector3) - mid * 0.5) < 0.0:
		palm = -palm
	return mid * 0.62 + palm * mid.length() * 0.45


## The weapon grip's basis in the hand bone's space: the same as hero_clips.gd grip().
func _grip_basis(hand: String) -> Basis:
	var side := "Left" if hand.begins_with("Left") else "Right"
	var hi := tgt.find_bone(hand)
	var inv := (t_rest[hi] as Transform3D).affine_inverse()
	var at := func(b: String) -> Vector3: return (inv * (t_rest[tgt.find_bone(side + b)] as Transform3D)).origin
	var mid: Vector3 = at.call("MiddleProximal")
	var f := mid.normalized()
	var blade: Vector3 = at.call("IndexProximal") - at.call("LittleProximal")
	blade = (blade - f * blade.dot(f)).normalized()
	return Basis(blade.cross(f).normalized(), blade, f)


## A clip from key poses [[t, P], ...] (P as _pose, plus "hip": offset in hip heights). Weapon-hand fingers
## close on the grip (sword_idle), the other hand's relax (idle).
func _keyed(lib: AnimationLibrary, length: float, loop: bool, keys: Array) -> Animation:
	var out := Animation.new()
	out.length = length
	out.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var gs := []
	for k in keys:
		gs.append(_pose2(k[1]))
	var F := _t_frame().orthonormalized()
	var t_hips := tgt.find_bone("Hips")
	var p0 := tgt.get_bone_parent(t_hips)
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, NodePath("GeneralSkeleton:Hips"))
	var grip: Animation = lib.get_animation("sword_idle")
	var relax: Animation = lib.get_animation("idle")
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
		for i in keys.size():
			var q: Quaternion
			if fing:
				if bn.begins_with("Right"):
					q = _q(grip, bn, 0.5) # the weapon hand (sword_idle's closed fist)
				elif keys[0][1].get("two", false):
					q = _q(lib.get_animation("climb_up"), bn, 0.12) # closed on the handle too
				else:
					q = _q(relax, bn, 0.5)
			else:
				var g: Dictionary = gs[i]
				var p := tgt.get_bone_parent(ti)
				var pb: Basis = (g[p] as Basis) if p >= 0 else Basis.IDENTITY
				q = (pb.inverse() * (g[ti] as Basis)).orthonormalized().get_rotation_quaternion()
			out.rotation_track_insert_key(tr, float(keys[i][0]), q)
	for k in keys:
		var off: Vector3 = F * (k[1].get("hip", Vector3.ZERO) as Vector3) * t_hip_h
		var local_off: Vector3 = ((t_rest[p0] as Transform3D).basis.inverse() * off) if p0 >= 0 else off
		out.position_track_insert_key(pt, float(k[0]), tgt.get_bone_rest(t_hips).origin + local_off)
	return out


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


# ============================================================ Chivalry-style sword (keyed by hand)
## One-handed blade in the VRM's left hand (x+ = the weapon side), the right foot forward. Every swing clip is
## 1 s: guard 0 → windup W_END → mid-swing → follow-through R_END → back to guard at 1. hero_clips.gd maps
## melee.gd's windup / release / recovery onto [0, W_END] / [W_END, R_END] / [R_END, 1].
const W_END := 0.38
const R_END := 0.56

const LEGS := {"RightUpperLeg": Vector3(-0.1, -0.92, 0.38), "RightLowerLeg": Vector3(-0.05, -0.99, -0.06),
	"RightFoot": Vector3(-0.1, -0.3, 0.95), "LeftUpperLeg": Vector3(0.17, -0.95, -0.26),
	"LeftLowerLeg": Vector3(0.14, -0.94, -0.3), "LeftFoot": Vector3(0.3, -0.4, 0.87)}
const LUNGE := {"RightUpperLeg": Vector3(-0.1, -0.82, 0.56), "RightLowerLeg": Vector3(-0.05, -0.99, 0.08),
	"RightFoot": Vector3(-0.1, -0.2, 0.97), "LeftUpperLeg": Vector3(0.17, -0.9, -0.4),
	"LeftLowerLeg": Vector3(0.14, -0.92, -0.36), "LeftFoot": Vector3(0.3, -0.5, 0.8)}


## Body turn spread over hips, spine and chest; the head keeps looking ahead. yaw > 0 turns the chest towards
## the weapon side, pitch > 0 bends forward.
static func _tw(yaw: float, pitch: float = 0.0, hip_yaw: float = -0.3) -> Dictionary:
	var rest := yaw - hip_yaw
	return {"Hips": Vector3(pitch * 0.3, hip_yaw, 0.0), "Spine": Vector3(pitch * 0.3, rest * 0.35, 0.0),
		"Chest": Vector3(pitch * 0.3, rest * 0.35, 0.0), "UpperChest": Vector3(pitch * 0.1, rest * 0.3, 0.0),
		"Head": Vector3(-pitch * 0.7, -yaw * 0.85, 0.0)}


## A pose: body turn, weapon hand [target, elbow pole, blade, fingers], off hand [target, pole], legs, hips.
static func _cp(tw: Dictionary, wh: Array, oh: Array, legs: Dictionary = LEGS, hip := Vector3(0, -0.06, 0)) -> Dictionary:
	return {"rot": tw, "dirs": legs, "hip": hip, "two": true,
		"ik": {"Left": wh, "Right": [oh[0], oh[1], null, null]}}


func _chiv(lib: AnimationLibrary) -> void:
	var OFF := [Vector3(-0.2, -0.62, 0.3), Vector3(-1, -0.4, -0.3)]
	var guard := _cp(_tw(0.0), [Vector3(-0.3, -0.42, 0.62), Vector3(0.7, -1, -0.1), Vector3(-0.25, 0.72, 0.62), Vector3(-0.6, 0.2, 0.75)], OFF)
	var guard_b := _cp(_tw(0.04, 0.03), [Vector3(-0.3, -0.45, 0.6), Vector3(0.7, -1, -0.1), Vector3(-0.22, 0.7, 0.66), Vector3(-0.6, 0.2, 0.75)],
		OFF, LEGS, Vector3(0, -0.07, 0))
	lib.add_animation("c_guard", _keyed(lib, 2.0, true, [[0.0, guard], [1.0, guard_b], [2.0, guard]]))
	# slash from the weapon side: cocked over the shoulder, a flat cut across, through to the far hip
	var a_w := _cp(_tw(0.8, -0.05), [Vector3(0.45, 0.28, -0.22), Vector3(0.9, -0.5, 0.0), Vector3(0.3, 0.6, -0.75), Vector3(0, 0.3, 1)],
		[Vector3(-0.45, -0.15, 0.6), Vector3(-1, -0.6, 0)], LEGS, Vector3(0, -0.06, -0.04))
	var a_m := _cp(_tw(0.0, 0.1), [Vector3(-0.05, -0.08, 0.95), Vector3(0.4, -1, 0), Vector3(-0.95, 0.12, 0.3), Vector3(0.25, 0, 1)],
		[Vector3(-0.35, -0.4, 0.35), Vector3(-1, -0.6, 0)], LUNGE, Vector3(0, -0.09, 0.06))
	var a_f := _cp(_tw(-0.8, 0.15), [Vector3(-0.85, -0.25, 0.35), Vector3(0.2, -1, 0.2), Vector3(-0.55, -0.18, -0.8), Vector3(-0.8, 0, 0.5)],
		[Vector3(-0.3, -0.65, -0.2), Vector3(-1, -0.3, -0.3)], LUNGE, Vector3(0, -0.09, 0.08))
	lib.add_animation("c_sl_a", _keyed(lib, 1.0, false, [[0.0, guard], [W_END, a_w], [0.47, a_m], [R_END, a_f], [1.0, guard]]))
	# backhand slash: cocked over the far shoulder, across to the weapon side
	var b_w := _cp(_tw(-0.75, -0.05), [Vector3(-0.6, 0.2, -0.05), Vector3(0.5, -0.8, 0.4), Vector3(-0.45, 0.55, -0.7), Vector3(0, 0.3, 1)],
		[Vector3(-0.5, -0.5, -0.05), Vector3(-1, -0.4, 0)], LEGS, Vector3(0, -0.06, -0.04))
	var b_m := _cp(_tw(0.0, 0.1), [Vector3(0.08, -0.08, 0.95), Vector3(0.8, -0.7, 0), Vector3(0.95, 0.12, 0.3), Vector3(-0.25, 0, 1)],
		[Vector3(-0.45, -0.3, 0.45), Vector3(-1, -0.6, 0)], LUNGE, Vector3(0, -0.09, 0.06))
	var b_f := _cp(_tw(0.75, 0.15), [Vector3(0.65, -0.3, 0.35), Vector3(1, -0.4, 0), Vector3(0.6, -0.15, -0.75), Vector3(0.8, 0, 0.5)],
		[Vector3(-0.5, -0.3, 0.5), Vector3(-1, -0.6, 0)], LUNGE, Vector3(0, -0.09, 0.08))
	lib.add_animation("c_sl_b", _keyed(lib, 1.0, false, [[0.0, guard], [W_END, b_w], [0.47, b_m], [R_END, b_f], [1.0, guard]]))
	# overhead: raised behind the head, leaning back, then down through the target with the body
	var o_w := _cp(_tw(0.25, -0.3), [Vector3(0.15, 0.78, -0.08), Vector3(0.8, 0.1, -0.5), Vector3(-0.1, 0.2, -0.97), Vector3(0, 1, 0.2)],
		[Vector3(-0.4, -0.1, 0.55), Vector3(-1, -0.6, 0)], LEGS, Vector3(0, -0.05, -0.05))
	var o_m := _cp(_tw(0.05, 0.15), [Vector3(0.0, 0.5, 0.75), Vector3(0.6, -0.6, 0), Vector3(0.0, 0.8, 0.6), Vector3(0, 0.6, -0.8)],
		[Vector3(-0.4, -0.35, 0.3), Vector3(-1, -0.6, 0)], LUNGE, Vector3(0, -0.08, 0.05))
	var o_f := _cp(_tw(-0.1, 0.5), [Vector3(-0.1, -0.55, 0.78), Vector3(0.6, -1, 0), Vector3(-0.05, -0.6, 0.8), Vector3(0, -0.8, -0.6)],
		[Vector3(-0.35, -0.7, 0.0), Vector3(-1, -0.3, -0.3)], LUNGE, Vector3(0, -0.12, 0.08))
	lib.add_animation("c_ov", _keyed(lib, 1.0, false, [[0.0, guard], [W_END, o_w], [0.47, o_m], [R_END, o_f], [1.0, guard]]))
	# stab: drawn back to the hip, then a long lunge with the arm straight
	var p_w := _cp(_tw(0.55, 0.0), [Vector3(0.3, -0.55, -0.32), Vector3(0.7, -0.7, -0.3), Vector3(-0.08, 0.08, 1.0), Vector3(-1, 0, 0)],
		[Vector3(-0.45, -0.15, 0.6), Vector3(-1, -0.6, 0)], LEGS, Vector3(0, -0.06, -0.06))
	var p_m := _cp(_tw(-0.25, 0.2), [Vector3(-0.08, -0.15, 1.05), Vector3(0.6, -1, 0), Vector3(-0.02, 0.04, 1.0), Vector3(-1, 0, 0)],
		[Vector3(-0.35, -0.5, -0.2), Vector3(-1, -0.4, 0)], LUNGE, Vector3(0, -0.11, 0.12))
	lib.add_animation("c_pk", _keyed(lib, 1.0, false, [[0.0, guard], [W_END, p_w], [0.47, p_m], [R_END, p_m], [1.0, guard]]))
	# block / parry: the blade across the front, tip up to the off side; the parry knocks it up and back
	var blk := _cp(_tw(0.15, -0.05), [Vector3(-0.18, -0.05, 0.62), Vector3(0.8, -0.8, 0), Vector3(-0.82, 0.52, 0.22), Vector3(0, 0.3, 1)],
		[Vector3(-0.3, -0.5, 0.35), Vector3(-1, -0.5, 0)])
	var knock := _cp(_tw(0.3, -0.15), [Vector3(0.0, 0.12, 0.45), Vector3(0.8, -0.6, 0), Vector3(-0.7, 0.68, 0.1), Vector3(0, 0.3, 1)],
		[Vector3(-0.35, -0.45, 0.25), Vector3(-1, -0.5, 0)], LEGS, Vector3(0, -0.05, -0.05))
	lib.add_animation("c_block", _keyed(lib, 1.0, true, [[0.0, blk], [1.0, blk]]))
	lib.add_animation("c_parry", _keyed(lib, 0.5, false, [[0.0, blk], [0.1, knock], [0.5, blk]]))
	print("keyed c_guard, c_sl_a, c_sl_b, c_ov, c_pk, c_block, c_parry")


# ============================================================ duel footwork (legs and hips only)
## Chiv2-style footwork while guarding or swinging (hero_clips.gd footwork): the hero faces the camera and steps
## forward, back or sideways. The CC0 packs have no strafe or backpedal clips, so: fw_fwd is the walk's legs,
## fw_back the walk run backwards, fw_side_l a keyed step-together shuffle to the character's left and fw_side_r
## the same run backwards (a step-together reversed moves the other way). Only hip and leg tracks: the upper
## body keeps the sword clip or the procedural arms of any weapon.
const FW_LOWER := ["Hips", "UpperLeg", "LowerLeg", "Foot", "Toes"]
const FW_DROP := 0.04 # hips lowered (in hip heights): knees bent in the guard


func _fw_bone(bn: String) -> bool:
	for l in FW_LOWER:
		if bn.contains(l):
			return true
	return false


## Lower-body copy of `src` (optionally played backwards), the hips lowered by FW_DROP.
func _fw_from(src: Animation, reverse: bool, lower_hips := true) -> Animation:
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = Animation.LOOP_LINEAR
	var F := _t_frame().orthonormalized()
	var t_hips := tgt.find_bone("Hips")
	var p0 := tgt.get_bone_parent(t_hips)
	var off: Vector3 = F * Vector3(0, -FW_DROP, 0) * t_hip_h
	var drop: Vector3 = ((t_rest[p0] as Transform3D).basis.inverse() * off) if p0 >= 0 else off
	if not lower_hips:
		drop = Vector3.ZERO
	var n := int(round(src.length * FPS))
	for i in src.get_track_count():
		var path := src.track_get_path(i)
		var bn := String(path).get_slice(":", 1)
		if not _fw_bone(bn):
			continue
		var ty := src.track_get_type(i)
		if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
			continue
		var tr := out.add_track(ty)
		out.track_set_path(tr, path)
		for f in n + 1:
			var t := minf(src.length, f / FPS)
			var ts := src.length - t if reverse else t
			if ty == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(tr, t, src.rotation_track_interpolate(i, ts))
			else:
				out.position_track_insert_key(tr, t, src.position_track_interpolate(i, ts) + drop)
	return out


func _footwork(lib: AnimationLibrary) -> void:
	var walk: Animation = lib.get_animation("walk")
	lib.add_animation("fw_fwd", _fw_from(walk, false))
	lib.add_animation("fw_back", _fw_from(walk, true))
	# step-together to the character's left (x+ = its left), right foot a little forward (the duel stance):
	# stance → left foot lifts and reaches out → wide → right foot lifts and comes in → stance
	var hip := Vector3(0, -FW_DROP, 0)
	var NO_IK := {"Left": [Vector3(0, -1, 0), Vector3(0, 0, -1), null, null]} # arms are dropped below
	var stance := {"ik": NO_IK, "hip": hip, "rot": {"Hips": Vector3(0.05, 0, 0)}, "dirs": {
		"LeftUpperLeg": Vector3(0.14, -0.98, -0.1), "LeftLowerLeg": Vector3(0.1, -0.97, -0.2), "LeftFoot": Vector3(0.25, -0.45, 0.86),
		"RightUpperLeg": Vector3(-0.12, -0.97, 0.18), "RightLowerLeg": Vector3(-0.08, -0.99, -0.08), "RightFoot": Vector3(-0.1, -0.4, 0.91)}}
	var reach := {"ik": NO_IK, "hip": hip + Vector3(-0.03, 0.01, 0), "rot": {"Hips": Vector3(0.05, 0, -0.04)}, "dirs": {
		"LeftUpperLeg": Vector3(0.5, -0.76, 0.3), "LeftLowerLeg": Vector3(0.16, -0.84, -0.52), "LeftFoot": Vector3(0.25, -0.3, 0.92),
		"RightUpperLeg": Vector3(-0.05, -0.99, 0.12), "RightLowerLeg": Vector3(-0.04, -0.99, -0.06), "RightFoot": Vector3(-0.1, -0.4, 0.91)}}
	var wide := {"ik": NO_IK, "hip": hip + Vector3(0.04, -0.03, 0), "rot": {"Hips": Vector3(0.05, 0, 0.02)}, "dirs": {
		"LeftUpperLeg": Vector3(0.36, -0.92, -0.08), "LeftLowerLeg": Vector3(0.2, -0.96, -0.18), "LeftFoot": Vector3(0.25, -0.45, 0.86),
		"RightUpperLeg": Vector3(-0.32, -0.92, 0.16), "RightLowerLeg": Vector3(-0.2, -0.97, -0.06), "RightFoot": Vector3(-0.15, -0.4, 0.9)}}
	var gather := {"ik": NO_IK, "hip": hip + Vector3(0.05, 0.01, 0), "rot": {"Hips": Vector3(0.05, 0, 0.04)}, "dirs": {
		"LeftUpperLeg": Vector3(0.06, -0.99, -0.08), "LeftLowerLeg": Vector3(0.05, -0.98, -0.16), "LeftFoot": Vector3(0.25, -0.45, 0.86),
		"RightUpperLeg": Vector3(-0.1, -0.8, 0.58), "RightLowerLeg": Vector3(-0.05, -0.84, -0.54), "RightFoot": Vector3(-0.1, -0.3, 0.95)}}
	var side := _keyed(lib, 0.7, true, [[0.0, stance], [0.175, reach], [0.35, wide], [0.525, gather], [0.7, stance]])
	var lower := Animation.new() # legs and hips only
	lower.length = side.length
	lower.loop_mode = Animation.LOOP_LINEAR
	for i in side.get_track_count():
		var path := side.track_get_path(i)
		if not _fw_bone(String(path).get_slice(":", 1)):
			continue
		var ty := side.track_get_type(i)
		var tr := lower.add_track(ty)
		lower.track_set_path(tr, path)
		for k in side.track_get_key_count(i):
			lower.track_insert_key(tr, side.track_get_key_time(i, k), side.track_get_key_value(i, k))
	lib.add_animation("fw_side_l", lower)
	lib.add_animation("fw_side_r", _fw_from(lower, true, false))
	print("authored fw_fwd, fw_back, fw_side_l, fw_side_r")


# ============================================================ getting on a mount
## pets.gd mount_tick: the rider stands at the left stirrup facing the flank (the mount's head to the rider's
## left), is lifted by `seat` and turned to face forward as the climb goes on. Keyed by progress 0..1 (1 s): hands
## to the saddle and left foot in the stirrup, push up on the left leg, the right leg swings back, high and over,
## then sits astride. Dismounting plays it backwards (hero_clips.gd).
func _mount_on(lib: AnimationLibrary) -> Animation:
	var hands := func(y: float, z: float) -> Dictionary:
		return {"Left": [Vector3(0.22, y, z), Vector3(0.4, -1, 0), null, null],
			"Right": [Vector3(-0.22, y, z), Vector3(-0.4, -1, 0), null, null]}
	var reach := {"hip": Vector3(0, -0.02, 0), "rot": {"Spine": Vector3(0.12, 0, 0), "Chest": Vector3(0.08, 0, 0)},
		"ik": hands.call(0.12, 0.85), "dirs": {
		"LeftUpperLeg": Vector3(0.1, -0.35, 0.93), "LeftLowerLeg": Vector3(0.05, -0.98, -0.15), "LeftFoot": Vector3(0.05, -0.3, 0.95),
		"RightUpperLeg": Vector3(-0.08, -0.99, 0.0), "RightLowerLeg": Vector3(-0.05, -0.99, -0.05), "RightFoot": Vector3(-0.1, -0.4, 0.91)}}
	var push := {"hip": Vector3(0, 0.02, 0.05), "rot": {"Spine": Vector3(0.3, 0, 0), "Chest": Vector3(0.15, 0, 0), "Head": Vector3(-0.3, 0, 0)},
		"ik": hands.call(-0.35, 0.7), "dirs": {
		"LeftUpperLeg": Vector3(0.08, -0.7, 0.7), "LeftLowerLeg": Vector3(0.03, -0.9, -0.42), "LeftFoot": Vector3(0.05, -0.3, 0.95),
		"RightUpperLeg": Vector3(-0.06, -0.97, -0.22), "RightLowerLeg": Vector3(-0.04, -0.95, -0.3), "RightFoot": Vector3(-0.05, -0.7, 0.7)}}
	var swing := {"hip": Vector3(0, 0.0, 0.06), "rot": {"Hips": Vector3(0.35, 0.25, 0), "Spine": Vector3(0.35, 0.1, 0), "Head": Vector3(-0.5, 0, 0)},
		"ik": hands.call(-0.6, 0.6), "dirs": {
		"LeftUpperLeg": Vector3(0.06, -0.85, 0.5), "LeftLowerLeg": Vector3(0.02, -0.92, -0.38), "LeftFoot": Vector3(0.05, -0.3, 0.95),
		"RightUpperLeg": Vector3(-0.55, 0.15, -0.82), "RightLowerLeg": Vector3(-0.55, 0.0, -0.83), "RightFoot": Vector3(-0.3, 0.7, -0.6)}}
	var over := {"hip": Vector3(0, -0.02, 0.04), "rot": {"Hips": Vector3(0.2, 0.15, 0), "Spine": Vector3(0.2, 0.05, 0), "Head": Vector3(-0.3, 0, 0)},
		"ik": hands.call(-0.6, 0.55), "dirs": {
		"LeftUpperLeg": Vector3(0.3, -0.6, 0.75), "LeftLowerLeg": Vector3(0.12, -0.96, -0.2), "LeftFoot": Vector3(0.1, -0.35, 0.93),
		"RightUpperLeg": Vector3(-0.85, -0.05, 0.52), "RightLowerLeg": Vector3(-0.55, -0.75, 0.35), "RightFoot": Vector3(-0.2, -0.3, 0.93)}}
	var seated := {"hip": Vector3(0, -0.04, 0), "rot": {"Spine": Vector3(0.08, 0, 0)},
		"ik": hands.call(-0.55, 0.55), "dirs": {
		"LeftUpperLeg": Vector3(0.45, -0.4, 0.8), "LeftLowerLeg": Vector3(0.22, -0.96, 0.1), "LeftFoot": Vector3(0.1, -0.35, 0.93),
		"RightUpperLeg": Vector3(-0.45, -0.4, 0.8), "RightLowerLeg": Vector3(-0.22, -0.96, 0.1), "RightFoot": Vector3(-0.1, -0.35, 0.93)}}
	return _keyed(lib, 1.0, false, [[0.0, reach], [0.3, push], [0.55, swing], [0.75, over], [1.0, seated]])


## Front push kick (duel.gd KICK_DUR .7 s, the foot lands at KICK_HIT_T .3 s = .43): the knee chambers high, the
## leg drives out heel first with the body leaning back over the standing leg, snaps back and plants. The free arm
## swings out for balance, the weapon arm stays up in front (a blade guard layers over it in hero_clips.gd).
func _kick(lib: AnimationLibrary) -> Animation:
	var arms := func(back: float) -> Dictionary:
		return {"Left": [Vector3(0.6, -0.45 + back * 0.3, 0.35 - back * 0.4), Vector3(0.3, -1, -0.3), null, null],
			"Right": [Vector3(-0.18, -0.4 + back * 0.15, 0.78), Vector3(-0.5, -1, 0), null, null]}
	var stand_l := {"LeftUpperLeg": Vector3(0.1, -0.98, 0.12), "LeftLowerLeg": Vector3(0.05, -0.98, -0.12),
		"LeftFoot": Vector3(0.12, -0.35, 0.93)}
	var stance := {"hip": Vector3(0, -0.03, 0), "rot": {"Spine": Vector3(0.05, 0, 0)}, "ik": arms.call(0.0), "dirs": {
		"LeftUpperLeg": Vector3(0.12, -0.97, 0.18), "LeftLowerLeg": Vector3(0.06, -0.98, -0.1), "LeftFoot": Vector3(0.12, -0.35, 0.93),
		"RightUpperLeg": Vector3(-0.1, -0.97, -0.15), "RightLowerLeg": Vector3(-0.05, -0.97, -0.2), "RightFoot": Vector3(-0.1, -0.4, 0.91)}}
	var chamber := {"hip": Vector3(0, -0.04, -0.02), "rot": {"Spine": Vector3(-0.12, 0, 0), "Chest": Vector3(-0.05, 0, 0)},
		"ik": arms.call(0.6), "dirs": stand_l.merged({
		"RightUpperLeg": Vector3(-0.06, -0.15, 0.99), "RightLowerLeg": Vector3(-0.03, -0.95, 0.28), "RightFoot": Vector3(-0.05, -0.2, 0.98)})}
	var extend := {"hip": Vector3(0, -0.05, -0.07), "rot": {"Spine": Vector3(-0.32, 0, 0), "Chest": Vector3(-0.12, 0, 0), "Head": Vector3(0.3, 0, 0)},
		"ik": arms.call(1.0), "dirs": stand_l.merged({
		"RightUpperLeg": Vector3(-0.05, 0.05, 0.99), "RightLowerLeg": Vector3(-0.04, 0.12, 0.99), "RightFoot": Vector3(-0.03, 0.75, 0.66)})}
	var recoil := {"hip": Vector3(0, -0.04, -0.03), "rot": {"Spine": Vector3(-0.15, 0, 0)}, "ik": arms.call(0.5), "dirs": stand_l.merged({
		"RightUpperLeg": Vector3(-0.06, -0.35, 0.94), "RightLowerLeg": Vector3(-0.03, -0.97, 0.2), "RightFoot": Vector3(-0.05, -0.3, 0.95)})}
	return _keyed(lib, 0.7, false, [[0.0, stance], [0.16, chamber], [0.3, extend], [0.42, extend], [0.56, recoil], [0.7, stance]])


## Quieto con el arma en la mano (hero_clips.gd combat, en lugar de sword_idle, que deja el brazo atrás y la hoja
## baja): guardia relajada de protagonista de anime. Pie derecho delante, cadera algo girada, la mano del arma
## delante del vientre con la hoja hacia delante y arriba (la punta a la altura del pecho), la otra mano suelta junto
## al costado (con katana o mandoble hero_clips.gd la lleva al mango). Respira y pasa el peso de un pie a otro (3 s).
func _armed_idle(lib: AnimationLibrary) -> Animation:
	var legs := {"RightUpperLeg": Vector3(-0.13, -0.96, 0.2), "RightLowerLeg": Vector3(-0.07, -0.99, 0.04),
		"RightFoot": Vector3(-0.2, -0.35, 0.9), "LeftUpperLeg": Vector3(0.15, -0.96, -0.16),
		"LeftLowerLeg": Vector3(0.11, -0.98, -0.1), "LeftFoot": Vector3(0.42, -0.35, 0.83)}
	var pose := func(br: float, sh: float) -> Dictionary:
		return {"hip": Vector3(0.02 * sh, -0.035 - 0.008 * br, 0.0),
			"rot": {"Hips": Vector3(0.0, 0.28, 0.02 * sh), "Spine": Vector3(0.05 - 0.02 * br, -0.06, 0.0),
				"Chest": Vector3(0.02 - 0.03 * br, -0.1, 0.0), "Neck": Vector3(0.0, -0.06, 0.0), "Head": Vector3(0.06, -0.08, 0.0)},
			"dirs": legs,
			"ik": {"Right": [Vector3(0.12, -0.52 + 0.02 * br, 0.55), Vector3(-0.7, -1.0, 0.0), Vector3(0.18, 0.5, 0.85),
					Vector3(0.0, -0.85, 0.5)],
				"Left": [Vector3(0.2, -0.82, 0.32), Vector3(0.6, -1.0, -0.4), null, null]}}
	return _keyed(lib, 3.0, true, [[0.0, pose.call(0.0, -1.0)], [0.75, pose.call(1.0, 0.0)], [1.5, pose.call(0.0, 1.0)],
		[2.25, pose.call(1.0, 0.0)], [3.0, pose.call(0.0, -1.0)]])


# ============================================================ a keyed set per weapon (hero_clips.gd SETS)
## Same layout as _chiv (1 s swings: guard 0 → windup W_END → mid .47 → follow-through R_END → guard 1), but each
## weapon moves its own way. A pose: [yaw, pitch, weapon hand, blade, edge, lunge, off hand].
const LOW_LEGS := {"RightUpperLeg": Vector3(-0.14, -0.86, 0.48), "RightLowerLeg": Vector3(-0.06, -0.97, -0.2),
	"RightFoot": Vector3(-0.1, -0.3, 0.95), "LeftUpperLeg": Vector3(0.22, -0.9, -0.36),
	"LeftLowerLeg": Vector3(0.16, -0.9, -0.4), "LeftFoot": Vector3(0.35, -0.4, 0.85)}

func _wp(q: Array, two: bool, gap: float, crouch: float) -> Dictionary:
	var lunge := bool(q[5])
	var legs: Dictionary = LUNGE if lunge else (LOW_LEGS if crouch > 0.0 else LEGS)
	var hip := Vector3(0, -0.06 - crouch - (0.04 if lunge else 0.0), 0.1 if lunge else -0.03)
	var oh: Array = q[6] if q.size() > 6 else [Vector3(-0.38, -0.3, 0.5), Vector3(-1, -0.6, 0)]
	var P := _cp(_tw(float(q[0]), float(q[1])), [q[2], Vector3(0.7, -1, -0.1), q[3], q[4]], oh, legs, hip)
	P.two = two
	P.gap = gap
	return P


func _wset(lib: AnimationLibrary, pre: String, d: Dictionary, two: bool, gap: float, crouch := 0.0) -> void:
	var g := _wp(d.guard, two, gap, crouch)
	var gb: Array = (d.guard as Array).duplicate()
	gb[1] = float(gb[1]) + 0.04
	gb[2] = (gb[2] as Vector3) + Vector3(0, -0.03, 0)
	lib.add_animation(pre + "guard", _keyed(lib, 2.0, true, [[0.0, g], [1.0, _wp(gb, two, gap, crouch + 0.01)], [2.0, g]]))
	for nm in ["sl_a", "sl_b", "ov", "pk"]:
		var k: Array = d[nm]
		lib.add_animation(pre + nm, _keyed(lib, 1.0, false, [[0.0, g], [W_END, _wp(k[0], two, gap, crouch)],
			[0.47, _wp(k[1], two, gap, crouch)], [R_END, _wp(k[2], two, gap, crouch)], [1.0, g]]))
	var blk := _wp(d.block, two, gap, crouch)
	var kn: Array = (d.block as Array).duplicate()
	kn[1] = float(kn[1]) - 0.15
	kn[2] = (kn[2] as Vector3) + Vector3(0.12, 0.15, -0.15)
	lib.add_animation(pre + "block", _keyed(lib, 1.0, true, [[0.0, blk], [1.0, blk]]))
	lib.add_animation(pre + "parry", _keyed(lib, 0.5, false, [[0.0, blk], [0.1, _wp(kn, two, gap, crouch)], [0.5, blk]]))
	print("keyed ", pre, "guard / sl_a / sl_b / ov / pk / block / parry")


func _weapon_sets(lib: AnimationLibrary) -> void:
	var V := func(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)
	# spear: both hands wide on the haft (rear hand at the hip), the point always on the line; reach is the weapon
	_wset(lib, "s_", {
		"guard": [0.4, 0.05, V.call(-0.08, -0.42, 0.62), V.call(-0.05, 0.22, 0.97), V.call(0, 1, 0), false],
		"sl_a": [[0.75, -0.05, V.call(0.35, -0.25, 0.42), V.call(0.9, 0.25, -0.3), V.call(0, 1, 0), false],
			[0.0, 0.1, V.call(0.0, -0.28, 0.82), V.call(0.0, 0.1, 1.0), V.call(0, 1, 0), true],
			[-0.65, 0.12, V.call(-0.4, -0.35, 0.58), V.call(-0.92, 0.0, 0.35), V.call(0, 1, 0), true]],
		"sl_b": [[-0.6, -0.05, V.call(-0.42, -0.25, 0.42), V.call(-0.88, 0.25, -0.3), V.call(0, 1, 0), false],
			[0.0, 0.1, V.call(0.02, -0.28, 0.82), V.call(0.0, 0.1, 1.0), V.call(0, 1, 0), true],
			[0.6, 0.12, V.call(0.42, -0.35, 0.55), V.call(0.92, 0.0, 0.35), V.call(0, 1, 0), true]],
		"ov": [[0.25, -0.3, V.call(0.1, 0.62, 0.2), V.call(0.0, 0.62, -0.78), V.call(0, 0, -1), false],
			[0.05, 0.12, V.call(0.0, 0.3, 0.8), V.call(0.0, 0.42, 0.9), V.call(0, 1, 0), true],
			[0.0, 0.4, V.call(0.0, -0.4, 0.8), V.call(0.0, -0.5, 0.86), V.call(0, 1, 0), true]],
		"pk": [[0.65, 0.0, V.call(0.05, -0.5, 0.2), V.call(0.0, 0.15, 1.0), V.call(0, 1, 0), false],
			[-0.1, 0.22, V.call(-0.05, -0.25, 1.02), V.call(0.0, 0.05, 1.0), V.call(0, 1, 0), true],
			[-0.1, 0.22, V.call(-0.05, -0.25, 1.0), V.call(0.0, 0.05, 1.0), V.call(0, 1, 0), true]],
		"block": [0.15, -0.05, V.call(-0.18, 0.3, 0.5), V.call(-1.0, 0.15, 0.1), V.call(0, 1, 0), false],
	}, true, 0.42)
	# katana: two hands, a high guard by the weapon-side shoulder; diagonal cuts through, a straight cut, a thrust
	_wset(lib, "k_", {
		"guard": [0.3, 0.0, V.call(0.22, 0.02, 0.38), V.call(0.12, 0.95, -0.2), V.call(-0.6, 0.1, 0.8), false],
		"sl_a": [[0.75, -0.1, V.call(0.42, 0.45, 0.0), V.call(0.3, 0.6, -0.75), V.call(-0.5, 0.6, 0.6), false],
			[0.05, 0.12, V.call(0.0, 0.05, 0.9), V.call(-0.55, 0.35, 0.75), V.call(-0.5, -0.8, 0.1), true],
			[-0.65, 0.28, V.call(-0.48, -0.5, 0.48), V.call(-0.6, -0.6, -0.5), V.call(-0.3, -0.4, 0.8), true]],
		"sl_b": [[-0.6, -0.1, V.call(-0.45, 0.4, 0.05), V.call(-0.3, 0.6, -0.75), V.call(0.5, 0.6, 0.6), false],
			[0.0, 0.12, V.call(0.05, 0.05, 0.9), V.call(0.55, 0.35, 0.75), V.call(0.5, -0.8, 0.1), true],
			[0.6, 0.28, V.call(0.5, -0.5, 0.45), V.call(0.6, -0.6, -0.5), V.call(0.3, -0.4, 0.8), true]],
		"ov": [[0.1, -0.25, V.call(0.05, 0.85, 0.05), V.call(0.0, 0.3, -0.95), V.call(0, 1, 0.3), false],
			[0.05, 0.12, V.call(0.0, 0.45, 0.8), V.call(0.0, 0.7, 0.7), V.call(0, 0.7, -0.7), true],
			[0.0, 0.35, V.call(0.0, -0.25, 0.85), V.call(0.0, -0.3, 0.95), V.call(0, -1, -0.3), true]],
		"pk": [[0.35, 0.0, V.call(0.15, -0.25, 0.25), V.call(0.0, 0.15, 1.0), V.call(-1, 0, 0), false],
			[-0.1, 0.2, V.call(0.0, -0.05, 1.05), V.call(0.0, 0.05, 1.0), V.call(-1, 0, 0), true],
			[-0.1, 0.2, V.call(0.0, -0.05, 1.02), V.call(0.0, 0.05, 1.0), V.call(-1, 0, 0), true]],
		"block": [0.1, -0.1, V.call(0.25, 0.55, 0.4), V.call(-0.95, 0.2, 0.2), V.call(0, 1, 0), false],
	}, true, 0.085)
	# axe: one hand, heavy chops from high over the shoulder that bury the head and drag the body after them
	var AX_OFF := [V.call(-0.4, -0.2, 0.55), V.call(-1, -0.6, 0)]
	_wset(lib, "x_", {
		"guard": [0.3, 0.0, V.call(0.38, -0.12, 0.42), V.call(0.1, 0.92, 0.3), V.call(0, 0, 1), false, AX_OFF],
		"sl_a": [[0.85, -0.12, V.call(0.5, 0.45, -0.15), V.call(0.35, 0.55, -0.75), V.call(-0.6, 0.3, 0.2), false, AX_OFF],
			[0.05, 0.15, V.call(0.0, 0.05, 0.9), V.call(-0.7, 0.35, 0.6), V.call(-0.4, -0.6, 0.6), true],
			[-0.75, 0.35, V.call(-0.6, -0.45, 0.4), V.call(-0.6, -0.5, -0.6), V.call(0, -1, 0), true]],
		"sl_b": [[-0.75, -0.12, V.call(-0.55, 0.32, 0.1), V.call(-0.5, 0.5, -0.7), V.call(1, 0, 0), false, AX_OFF],
			[0.1, 0.15, V.call(0.1, 0.0, 0.9), V.call(0.8, 0.2, 0.55), V.call(0.5, 0, -0.8), true],
			[0.75, 0.3, V.call(0.65, -0.35, 0.3), V.call(0.6, -0.3, -0.7), V.call(0, -1, 0), true]],
		"ov": [[0.3, -0.4, V.call(0.2, 0.88, -0.1), V.call(0.1, 0.3, -0.95), V.call(0, 1, 0.2), false, AX_OFF],
			[0.05, 0.2, V.call(0.05, 0.5, 0.75), V.call(0.0, 0.75, 0.65), V.call(0, -0.65, 0.75), true],
			[0.0, 0.6, V.call(0.0, -0.55, 0.7), V.call(0.0, -0.6, 0.8), V.call(0, -0.8, -0.6), true]],
		"pk": [[0.45, 0.0, V.call(0.32, -0.3, 0.1), V.call(0.0, 0.95, 0.2), V.call(0, 0, 1), false, AX_OFF],
			[-0.2, 0.15, V.call(0.0, 0.02, 0.95), V.call(0.0, 0.9, 0.4), V.call(0, -0.4, 0.9), true],
			[-0.2, 0.15, V.call(0.0, 0.0, 0.92), V.call(0.0, 0.9, 0.4), V.call(0, -0.4, 0.9), true]],
		"block": [0.1, -0.05, V.call(0.25, 0.1, 0.55), V.call(-0.9, 0.4, 0.1), V.call(0, 0.3, 1), false,
			[V.call(-0.3, 0.2, 0.55), V.call(-1, -0.6, 0)]],
	}, false, 0.0)
	# dagger: a low crouch, the free hand up in front; short quick slashes close in, a stab down, a stab to the gut
	var DG_OFF := [V.call(-0.28, -0.05, 0.6), V.call(-1, -0.6, 0)]
	_wset(lib, "d_", {
		"guard": [0.3, 0.15, V.call(0.15, -0.35, 0.6), V.call(0.0, 0.5, 0.85), V.call(-1, 0, 0), false, DG_OFF],
		"sl_a": [[0.55, 0.1, V.call(0.55, -0.1, 0.3), V.call(0.6, 0.2, 0.75), V.call(-0.8, 0, 0.6), false, DG_OFF],
			[0.0, 0.2, V.call(0.0, -0.15, 0.95), V.call(-0.3, 0.1, 0.95), V.call(-0.95, 0, -0.3), true, DG_OFF],
			[-0.5, 0.25, V.call(-0.45, -0.3, 0.6), V.call(-0.9, 0.0, 0.3), V.call(-0.3, 0, -0.95), true, DG_OFF]],
		"sl_b": [[-0.45, 0.1, V.call(-0.35, -0.05, 0.45), V.call(-0.7, 0.2, 0.6), V.call(0.65, 0, 0.75), false, DG_OFF],
			[0.05, 0.2, V.call(0.05, -0.15, 0.95), V.call(0.3, 0.1, 0.95), V.call(0.95, 0, -0.3), true, DG_OFF],
			[0.5, 0.25, V.call(0.55, -0.3, 0.45), V.call(0.9, 0.0, 0.3), V.call(0.3, 0, -0.95), true, DG_OFF]],
		"ov": [[0.25, -0.15, V.call(0.2, 0.7, 0.1), V.call(0.0, 0.3, 0.95), V.call(0, 1, -0.3), false, DG_OFF],
			[0.05, 0.25, V.call(0.0, 0.2, 0.85), V.call(0.0, -0.5, 0.85), V.call(0, 0.85, 0.5), true, DG_OFF],
			[0.0, 0.45, V.call(0.0, -0.45, 0.65), V.call(0.0, -0.85, 0.5), V.call(0, 0.5, 0.85), true, DG_OFF]],
		"pk": [[0.5, 0.1, V.call(0.3, -0.6, 0.0), V.call(0.0, 0.2, 1.0), V.call(-1, 0, 0), false, DG_OFF],
			[-0.2, 0.3, V.call(0.0, -0.35, 1.05), V.call(0.0, 0.15, 1.0), V.call(-1, 0, 0), true, DG_OFF],
			[-0.2, 0.3, V.call(0.0, -0.35, 1.02), V.call(0.0, 0.15, 1.0), V.call(-1, 0, 0), true, DG_OFF]],
		"block": [0.1, 0.1, V.call(0.1, 0.05, 0.55), V.call(-0.4, 0.9, 0.1), V.call(0, 0, 1), false, DG_OFF],
	}, false, 0.0, 0.06)
