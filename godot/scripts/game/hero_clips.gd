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
const OFF_KEYS := ["cast", "ride", "fly", "dead"]
## Chivalry-style longsword, both hands on the hilt (clips keyed in tools/bake_hero_clips.gd _chiv). A swing
## clip runs guard → windup → strike → follow-through → guard; melee.gd's windup / release / recovery are mapped
## onto [0, W_END] / [W_END, R_END] / [R_END, 1] of it. Slashes alternate sides (P.atk.side); a heavy is the
## slash, slower (its windup is longer). Spears, daggers, axes and fists keep the procedural swing.
const SWING := {"sl+": "c_sl_a", "sl-": "c_sl_b", "ov": "c_ov", "pk": "c_pk"}
const W_END := 0.38
const R_END := 0.56
const BLADES := ["espada", "katana", "elfica", "mandoble"]
## Sword look in use (user choice 2026-12-07: back to the free-pack one-handed clips). "pack": Quaternius' UAL
## sword clips (one hand, the swing and the sword guard; parries and the drawn stance stay procedural);
## "chiv": the two-handed longsword keyed above (stance, parry, feint).
const STYLE := "pack"
## pack clips: [clip, end of the windup, end of the release, where the recovery stops] in clip seconds
const SWING_PACK := {"sl+": ["atk_sl_a", 0.22, 0.36, 1.0], "sl-": ["atk_sl_b", 0.22, 0.36, 1.05],
	"ov": ["sword_attack", 0.33, 0.5, 1.15], "pk": ["sword_dash", 0.26, 0.42, 1.0], "big": ["sword_c", 0.58, 0.78, 1.4]}
const BLADES_PACK := ["espada", "katana", "elfica", "daga"]
const GUARD_AT := 0.32 # sword_block (1.23 s): the blade up across the body
const CLIMB_UP_FROM := 0.6 # free-run tall climb: hand over hand until here, then climb_up over the top
## bones the sword clips drive while the legs run (upper-body layer)
const LOWER := ["Hips", "Root", "UpperLeg", "LowerLeg", "Foot", "Toes"]
## Duel footwork (Chiv2 controls: guarding or swinging, the hero faces the camera and steps any way). Clips of
## the legs and hips only (tools/bake_hero_clips.gd _footwork); the arms keep the sword clip or the procedural
## pose of any weapon. m/s each clip covers at rate 1, and the fastest step speed that still uses them.
const FW_V := {"fw_fwd": 1.5, "fw_back": 1.3, "fw_side_l": 1.1, "fw_side_r": 1.1}
const FW_MAX := 6.5

static var _lib: AnimationLibrary = null
static var _tracks := {} # clip -> Array[[track, bone name, is_position]]

var cur := ""
var cur_t := 0.0
var prev := ""
var prev_t := 0.0
var fade := 1.0
var w := 0.0 # layer weight
var ucur := "" # upper-body sword clip while moving
var u_t := 0.0
var uw := 0.0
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
	if s.has("tkd"): # stealth kill / execution (takedowns.gd), by its progress
		return ["tk_sigilo" if String(s.tkd) == "sigilo" else "tk_ejec", 1.0, clampf(float(s.get("tkp", 0.0)), 0.0, 1.0)]
	if float(s.get("kick", -1.0)) >= 0.0 or bool(s.get("stun", false)):
		return ["", 1.0, -1.0]
	var c := combat(s)
	if String(c[0]) != "" and _planted(s):
		return c
	var fw := footwork(s)
	if String(fw[0]) != "":
		return fw
	if s.get("atk") is Dictionary or _on(s.get("guard")) or _on(s.get("blk")) or _on(s.get("pry")):
		if String(c[0]) == "":
			return ["", 1.0, -1.0] # other weapons: the procedural swing / guard
	var fr := String(s.get("fr", "")) if s.get("fr") != null else ""
	if fr == "vault":
		return ["", 1.0, -1.0]
	if fr == "climb":
		var k := clampf(float(s.get("mantle", 0.0)) if s.get("mantle") != null else 0.0, 0.0, 1.0)
		if k < CLIMB_UP_FROM:
			return ["climb_wall", 1.7, -1.0]
		return ["climb_up", 1.0, lerpf(0.25, 1.0, (k - CLIMB_UP_FROM) / (1.0 - CLIMB_UP_FROM))]
	if bool(s.get("climb", false)): # steep slope (player_sim.gd P.climb)
		return ["climb_wall", 1.2, -1.0]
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


## Duel footwork clip for a guard / swing on the move: forward, back or a sidestep by the way the hero moves
## relative to its facing (s.mv = [forward, to its left] m/s, hero_visual.gd), or no clip.
static func footwork(s: Dictionary) -> Array:
	if not (s.get("atk") is Dictionary or _on(s.get("guard")) or _on(s.get("blk")) or _on(s.get("pry"))):
		return ["", 1.0, -1.0]
	if not bool(s.get("ground", true)) or bool(s.get("sneak", false)) or not _overlay_ok(s) or s.get("mv") == null:
		return ["", 1.0, -1.0]
	var hs := float(s.get("hs", 0.0))
	if hs < 0.6 or hs > FW_MAX:
		return ["", 1.0, -1.0]
	var mv: Vector2 = s.mv
	var nm := "fw_fwd"
	if absf(mv.y) > absf(mv.x) * 1.2: # mostly sideways
		nm = "fw_side_l" if mv.y > 0.0 else "fw_side_r"
	elif mv.x < 0.0:
		nm = "fw_back"
	return [nm, clampf(hs / float(FW_V[nm]), 0.6, 2.4), -1.0]


## Standing (the whole body takes the sword clip) or moving (only the upper body, over the legs' clip).
static func _planted(s: Dictionary) -> bool:
	return bool(s.get("ground", true)) and float(s.get("hs", 0.0)) < 0.6 and not bool(s.get("swim", false)) \
		and not bool(s.get("climb", false)) and not s.has("mantle") and not s.has("roll")


## The upper-body sword layer is for walking, running, jumping and riding, not while climbing, swimming,
## rolling, sliding, a takedown, casting, flying or dead.
static func _overlay_ok(s: Dictionary) -> bool:
	for k in ["cast", "fly", "dead", "climb", "swim", "slide"]:
		if _on(s.get(k)):
			return false
	if s.has("tkd") or s.has("roll") or (s.has("mantle") and s.get("mantle") != null):
		return false
	var fr = s.get("fr")
	return fr == null or String(fr) == ""


## The longsword clip for the fighting state, or no clip: swing, parry knock-back, raised guard, feint (back to
## guard), the ready stance with the blade drawn.
static func combat(s: Dictionary) -> Array:
	var gw = s.get("gw") # weapon type in hand, hero_visual.gd
	var A = s.get("atk")
	if A is Dictionary:
		return swing(A)
	if gw == null or not _blades().has(String(gw)):
		return ["", 1.0, -1.0]
	if STYLE == "pack":
		if _on(s.get("guard")) and not _on(s.get("pry")) and not _on(s.get("blk")):
			return ["sword_block", 1.0, GUARD_AT / _len("sword_block")]
		return ["", 1.0, -1.0]
	for k in ["pry", "blk"]: # 1 → 0 (hero_visual.gd PRY_T / BLK_T)
		if _on(s.get(k)):
			return ["c_parry", 1.0, clampf(1.0 - float(s.get(k)), 0.0, 1.0)]
	if _on(s.get("guard")):
		return ["c_block", 1.0, -1.0]
	if float(s.get("feint", -1.0)) >= 0.0 or _on(s.get("drawn")):
		return ["c_guard", 1.0, -1.0]
	return ["", 1.0, -1.0]


static func _blades() -> Array:
	return BLADES_PACK if STYLE == "pack" else BLADES


## [clip, 1, progress] for a swing P.atk (melee.gd), or no clip for weapons the clips do not fit.
static func swing(A: Dictionary) -> Array:
	if not A.has("wu") or not _blades().has(String(A.get("w", ""))):
		return ["", 1.0, -1.0]
	var ty := String(A.get("ty", "sl"))
	var key := ty if ty != "sl" else ("sl+" if float(A.get("side", 1)) >= 0 else "sl-")
	var S: Array
	if STYLE == "pack":
		S = SWING_PACK.get("big" if bool(A.get("big", false)) else key, SWING_PACK["sl+"])
	else:
		S = [SWING.get(key, SWING["sl+"]), W_END, R_END, 1.0]
	var t := float(A.t)
	var wu := maxf(0.001, float(A.wu))
	var rl := maxf(0.001, float(A.rl))
	var rc := maxf(0.001, float(A.rc))
	var ct: float
	if t < wu:
		ct = float(S[1]) * t / wu
	elif t < wu + rl:
		ct = lerpf(float(S[1]), float(S[2]), (t - wu) / rl)
	else:
		ct = lerpf(float(S[2]), float(S[3]), clampf((t - wu - rl) / rc, 0.0, 1.0))
	return [S[0], 1.0, ct / _len(String(S[0]))]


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
	var up := combat(s) if String(p[0]) != String(combat(s)[0]) and _overlay_ok(s) else ["", 1.0, -1.0]
	if bool(hm.get("first_person")):
		p = ["", 1.0, -1.0]
		up = p
	_upper_state(up, dt)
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
	if cur == "" and uw <= 0.001:
		_restore_weapons(hm)
		return
	if cur == "":
		var hands0 := _weapon_hands(hm, sk)
		_apply_upper(sk)
		_follow_hands(sk, hands0, uw)
		return
	if float(p[2]) >= 0.0 and want == cur:
		cur_t = float(p[2]) * _len(cur)
	else:
		cur_t += dt * float(p[1])
	fade = minf(1.0, fade + dt / FADE)
	if w <= 0.001 and uw <= 0.001:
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
	_apply_upper(sk)
	_follow_hands(sk, hands, maxf(w, uw)) # the weapon follows the hand as much as any clip drives it


func _upper_state(up: Array, dt: float) -> void:
	var want := String(up[0])
	uw = move_toward(uw, 1.0 if want != "" else 0.0, dt * LAYER_IN)
	if want != "" and want != ucur:
		ucur = want
		u_t = 0.0
	if ucur == "":
		return
	if float(up[2]) >= 0.0 and want == ucur:
		u_t = float(up[2]) * _len(ucur)
	else:
		u_t += dt * float(up[1])
	if uw <= 0.001 and want == "":
		ucur = ""


## The upper-body sword clip over whatever the legs do (spine, chest, neck, head, arms, hands).
func _apply_upper(sk: Skeleton3D) -> void:
	if ucur == "" or uw <= 0.001 or not lib().has_animation(ucur):
		return
	var a: Animation = lib().get_animation(ucur)
	var ta := _time(a, u_t)
	for tr in _tr(ucur):
		if tr[2]:
			continue
		var bn: String = tr[1]
		var low := false
		for l in LOWER:
			if bn.contains(l):
				low = true
		var bi: int = _bi.get(bn, -1)
		if low or bi < 0:
			continue
		sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi).slerp(a.rotation_track_interpolate(tr[0], ta), uw))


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


## [[weapon node, hand bone index, grip in hand space]] for the weapons in hand. The arm pivots are mirrored on
## the VRM (hero_vrm.gd: arm_r drives LeftUpperArm). The grip is fixed to the hand bone (grip()), so a clip's
## sword sits in the fist the way the clip was made for, whatever the procedural arm was doing.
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
		var g := grip(sk, String(pr[1]))
		if _blade_sign(wn) < 0.0: # this model's blade runs down its -y: turn it about the fingers axis
			g = g * Transform3D(Basis(Vector3(0, 0, 1), PI), Vector3.ZERO)
		out.append([wn, int(_bi[pr[1]]), g])
	return out


## +1 when the weapon model's blade runs along its +y (hero_model.gd w_mesh), -1 when along -y (some imported
## models): from the extent of its meshes, cached per node.
var _bsign := {}
func _blade_sign(wn: Node3D) -> float:
	if _bsign.has(wn):
		return _bsign[wn]
	var lo := 0.0
	var hi := 0.0
	var inv := wn.global_transform.affine_inverse()
	for mi in wn.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	var sg := -1.0 if -lo > hi else 1.0
	if _bsign.size() > 16:
		_bsign.clear()
	_bsign[wn] = sg
	return sg


## Weapon grip in the hand bone's space (cached per skeleton and hand): the handle across the palm a little
## short of the knuckles, the blade (weapon +y, hero_model.gd w_mesh) out of the thumb side, its edge facing
## where the fingers point.
var _grip := {}
func grip(sk: Skeleton3D, hand: String) -> Transform3D:
	if _grip.has(hand):
		return _grip[hand]
	var side := "Left" if hand.begins_with("Left") else "Right"
	var hi: int = _bi[hand]
	var inv := sk.get_bone_global_rest(hi).affine_inverse()
	var at := func(b: String) -> Vector3:
		return (inv * sk.get_bone_global_rest(int(_bi.get(side + b, hi)))).origin
	var mid: Vector3 = at.call("MiddleProximal")
	var f := mid.normalized() # along the fingers
	var blade: Vector3 = at.call("IndexProximal") - at.call("LittleProximal")
	blade = (blade - f * blade.dot(f)).normalized()
	var palm := blade.cross(f).normalized() # one of the palm normals: the one pointing away from the back of the hand
	var thumb: Vector3 = at.call("ThumbProximal")
	if palm.dot(thumb - mid * 0.5) < 0.0:
		palm = -palm
	var x := blade.cross(f).normalized() # right-handed (x × y = z), so it turns into a rotation
	var g := Transform3D(Basis(x, blade, f), mid * 0.62 + palm * mid.length() * 0.45)
	_grip[hand] = g
	return g


func _follow_hands(sk: Skeleton3D, hands: Array, k: float) -> void:
	for h in hands:
		var wn: Node3D = h[0]
		var hand_g: Transform3D = sk.global_transform * _bone_g(sk, h[1])
		var full: Transform3D = hand_g * (h[2] as Transform3D)
		var proc: Transform3D = wn.global_transform
		var sc := proc.basis.get_scale()
		# rotations as quaternions (the arm pivots can carry scale): a Basis slerp needs normalized bases
		var q := proc.basis.get_rotation_quaternion().slerp(full.basis.get_rotation_quaternion(), k)
		var b := Basis(q).scaled(sc)
		wn.global_transform = Transform3D(b, proc.origin.lerp(full.origin, k))


func _restore_weapons(_hm) -> void:
	for wn in _w0:
		if is_instance_valid(wn):
			(wn as Node3D).position = _w0[wn]
			(wn as Node3D).rotation = Vector3((wn as Node3D).rotation.x, 0.0, 0.0)
	_w0.clear()


## A bone's pose in skeleton space from the local poses just written (get_bone_global_pose can still hold the
## previous frame's until the skeleton updates).
static func _bone_g(sk: Skeleton3D, bi: int) -> Transform3D:
	var x := sk.get_bone_pose(bi)
	var p := sk.get_bone_parent(bi)
	while p >= 0:
		x = sk.get_bone_pose(p) * x
		p = sk.get_bone_parent(p)
	return x
