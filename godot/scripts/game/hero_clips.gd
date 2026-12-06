## Keyframed clips for the anime hero (assets/anim/hero_clips.res: Quaternius' Universal Animation Library,
## CC0, baked onto the VRM skeleton by tools/bake_hero_clips.gd). A layer on top of the procedural pose: after
## HeroModel.anim + HeroVrm.pose have posed the skeleton from the pivots, update() picks a clip for the hero's
## state (idle / walk / jog / sprint, crouch, jump, gap leap, roll, slide, mantle, swim), blends it in over
## the procedural pose (layer weight, and a short crossfade between clips) and writes the bones.
## Left procedural (layer weight goes to 0): attacks, guard, casting, kicks, stuns, feints, block / parry,
## vault / tall climb, takedowns, riding, flying, the first-person view and dead / knocked-out.
## The weapon hangs from the procedural arm pivot (hero_model.gd w_hand under arm_r); while a clip plays it is
## moved to follow the VRM hand bone, keeping its offset from the hand, and put back when the layer is off.
## Only on the anime style (HeroModel.vrm != null). Not saved, nothing in the sim depends on it.
extends RefCounted

const LIB := "res://assets/anim/hero_clips.res"
const FADE := 0.16 # s crossfade between clips
const LAYER_IN := 10.0 # layer weight rate (1/s)
const WALK_V := 1.5 # m/s the clips cover at speed 1 (by eye: foot plant on the ground)
const JOG_V := 4.2
const SPRINT_V := 8.0
const WALK_MAX := 2.8
const JOG_MAX := 8.6
## procedural states that keep the layer off
const OFF_KEYS := ["atk", "guard", "cast", "blk", "pry", "tkd", "ride", "fly", "dead"]

static var _lib: AnimationLibrary = null
static var _tracks := {} # clip -> Array[[track, bone name, is_position]]

var cur := ""
var cur_t := 0.0
var prev := ""
var prev_t := 0.0
var fade := 1.0
var w := 0.0 # layer weight
var _bi := {} # bone name -> index (this skeleton)
var _w0 := {} # weapon node -> original local position


static func lib() -> AnimationLibrary:
	if _lib == null and ResourceLoader.exists(LIB):
		_lib = load(LIB)
	return _lib


static func _tr(nm: String) -> Array:
	if not _tracks.has(nm):
		var a: Animation = lib().get_animation(nm)
		var out := []
		for i in a.get_track_count():
			var p := String(a.track_get_path(i))
			out.append([i, p.get_slice(":", 1), a.track_get_type(i) == Animation.TYPE_POSITION_3D])
		_tracks[nm] = out
	return _tracks[nm]


## [clip, playback rate, fixed progress or -1] for a hero state (hero_visual.gd state_of), clip "" = none.
static func pick(s: Dictionary) -> Array:
	for k in OFF_KEYS:
		if _on(s.get(k)):
			return ["", 1.0, -1.0]
	if float(s.get("kick", -1.0)) >= 0.0 or float(s.get("feint", -1.0)) >= 0.0 or bool(s.get("stun", false)):
		return ["", 1.0, -1.0]
	var fr := String(s.get("fr", "")) if s.get("fr") != null else ""
	if fr == "vault" or fr == "climb":
		return ["", 1.0, -1.0]
	if s.has("mantle") and s.get("mantle") != null:
		return ["climb_up", 1.0, clampf(float(s.mantle), 0.0, 1.0)]
	if s.has("roll"):
		return ["roll", 1.0, clampf(float(s.roll), 0.0, 1.0)]
	if bool(s.get("swim", false)):
		return ["swim" if float(s.get("hs", 0.0)) > 0.5 else "swim_idle", 1.0, -1.0]
	if bool(s.get("slide", false)):
		return ["slide", 1.0, -1.0]
	var hs := float(s.get("hs", 0.0))
	if not bool(s.get("ground", true)):
		if bool(s.get("leap", false)):
			return ["leap_air", 1.0, -1.0]
		var vy := float(s.get("vy", 0.0)) if s.get("vy") != null else 0.0
		return ["jump_start", 1.0, clampf(0.55 + 0.1 * vy / 8.0, 0.35, 0.65)] if vy > 1.5 else ["jump_loop", 1.0, -1.0]
	if bool(s.get("sneak", false)):
		return ["crouch_walk", clampf(hs / 1.2, 0.6, 2.2), -1.0] if hs > 0.3 else ["crouch_idle", 1.0, -1.0]
	if hs < 0.3:
		return ["idle", 1.0, -1.0]
	if hs < WALK_MAX:
		return ["walk", clampf(hs / WALK_V, 0.5, 2.0), -1.0]
	if hs < JOG_MAX:
		return ["jog", clampf(hs / JOG_V, 0.8, 1.9), -1.0]
	return ["sprint", clampf(hs / SPRINT_V, 1.0, 1.8), -1.0]


## After model.anim(st, t) (hero_visual.gd). `hm` is the HeroModel, `s` the state, dt the frame time.
func update(hm, s: Dictionary, dt: float) -> void:
	var vrm = hm.get("vrm")
	if vrm == null or vrm.sk == null or lib() == null:
		return
	var sk: Skeleton3D = vrm.sk
	if _bi.is_empty():
		for i in sk.get_bone_count():
			_bi[sk.get_bone_name(i)] = i
	var p := pick(s)
	if bool(hm.get("first_person")):
		p = ["", 1.0, -1.0]
	var want: String = p[0]
	w = move_toward(w, 1.0 if want != "" else 0.0, dt * LAYER_IN)
	if want != "" and want != cur:
		var loco := ["walk", "jog", "sprint", "crouch_walk"]
		var keep := loco.has(want) and loco.has(cur) # keep the step phase walk ↔ jog ↔ sprint
		var ph := fmod(cur_t, _len(cur)) / _len(cur) if keep and cur != "" else 0.0
		prev = cur
		prev_t = cur_t
		cur = want
		cur_t = ph * _len(want)
		fade = 0.0 if prev != "" else 1.0
	if cur == "":
		_restore_weapons(hm)
		return
	if float(p[2]) >= 0.0 and want == cur:
		cur_t = float(p[2]) * _len(cur)
	else:
		cur_t += dt * float(p[1])
	fade = minf(1.0, fade + dt / FADE)
	if w <= 0.001:
		_restore_weapons(hm)
		if want == "":
			cur = ""
		return
	# weapons: where they sit relative to the procedural hand, before the bones change
	var hands := _weapon_hands(hm, sk)
	var a: Animation = lib().get_animation(cur)
	var b: Animation = lib().get_animation(prev) if prev != "" and fade < 1.0 and lib().has_animation(prev) else null
	var ta := _time(a, cur_t)
	var tb := _time(b, prev_t) if b != null else 0.0
	for tr in _tr(cur):
		var bi: int = _bi.get(tr[1], -1)
		if bi < 0:
			continue
		if tr[2]:
			var pa: Vector3 = a.position_track_interpolate(tr[0], ta)
			if b != null:
				var tb_i := b.find_track(a.track_get_path(tr[0]), Animation.TYPE_POSITION_3D)
				if tb_i >= 0:
					pa = b.position_track_interpolate(tb_i, tb).lerp(pa, fade)
			sk.set_bone_pose_position(bi, sk.get_bone_pose_position(bi).lerp(pa, w))
		else:
			var qa: Quaternion = a.rotation_track_interpolate(tr[0], ta)
			if b != null:
				var tb_i := b.find_track(a.track_get_path(tr[0]), Animation.TYPE_ROTATION_3D)
				if tb_i >= 0:
					qa = b.rotation_track_interpolate(tb_i, tb).slerp(qa, fade)
			sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi).slerp(qa, w))
	_follow_hands(sk, hands)


## A state value that means "this is happening": not null / false / "" / a negative number / 0.
static func _on(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is String or v is StringName:
		return String(v) != ""
	if v is float or v is int:
		return float(v) > 0.0
	return true


static func _len(nm: String) -> float:
	if nm == "" or lib() == null or not lib().has_animation(nm):
		return 1.0
	return maxf(0.01, lib().get_animation(nm).length)


static func _time(a: Animation, t: float) -> float:
	if a == null:
		return 0.0
	if a.loop_mode != Animation.LOOP_NONE:
		return fposmod(t, a.length)
	return clampf(t, 0.0, a.length)


## [[weapon node, hand bone index, offset from the hand]] for the weapons in hand. The arm pivots are
## mirrored on the VRM (hero_vrm.gd: arm_r drives LeftUpperArm).
func _weapon_hands(hm, sk: Skeleton3D) -> Array:
	var out := []
	for pr in [["w_hand", "LeftHand"], ["w_hand_l", "RightHand"], ["s_hand", "RightHand"]]:
		var n = hm.get(pr[0])
		if n == null or not (n is Node3D) or not (n as Node3D).is_inside_tree() or not _bi.has(pr[1]):
			continue
		var wn := n as Node3D
		if not _w0.has(wn):
			_w0[wn] = wn.position
		# its procedural local transform: the fixed grip offset and the X tilt hero_model.gd sets every frame
		wn.position = _w0[wn]
		wn.rotation = Vector3(wn.rotation.x, 0.0, 0.0)
		var hb: int = _bi[pr[1]]
		var hand_g: Transform3D = sk.global_transform * sk.get_bone_global_pose(hb)
		out.append([wn, hb, hand_g.affine_inverse() * wn.global_transform])
	return out


func _follow_hands(sk: Skeleton3D, hands: Array) -> void:
	for h in hands:
		var wn: Node3D = h[0]
		var hand_g: Transform3D = sk.global_transform * sk.get_bone_global_pose(h[1])
		var full: Transform3D = hand_g * (h[2] as Transform3D)
		var proc: Transform3D = wn.global_transform
		wn.global_transform = Transform3D(proc.basis.slerp(full.basis, w), proc.origin.lerp(full.origin, w))


func _restore_weapons(_hm) -> void:
	for wn in _w0:
		if is_instance_valid(wn):
			(wn as Node3D).position = _w0[wn]
			(wn as Node3D).rotation = Vector3((wn as Node3D).rotation.x, 0.0, 0.0)
	_w0.clear()
