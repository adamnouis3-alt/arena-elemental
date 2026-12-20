extends RefCounted

const ASSETS := "res://assets/aurora_horse_playtest/"
const OPPONENT := "aurora_duel_soldier"
const WEAPON := "hoja_guardiana"
const Mobs := preload("res://scripts/sim/mobs.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const BladeHeel := Vector3(0., -.126, 0.)
const BladeTip := Vector3(0., -.874, 0.)
# Start, windup apex and end of the live blade window in the studio clips.
const MARKERS := {
	"c_sw_slash": Vector3(.00, .225, .470),
	"c_sw_slash_b": Vector3(.19, .490, .890),
	"c_sw_over": Vector3(.00, .155, .325),
	"c_sw_thrust": Vector3(.00, .115, .390),
	"c_sw_heavy": Vector3(.00, .39, .76),
}

var avatar: Node3D
var skeleton: Skeleton3D
var armored: Node3D
var world: RefCounted
var chest_bone: int
var spine_bone: int
var head_bone: int
var ready_arms: Array[PackedInt32Array] = []
var ready_pose: Dictionary = {}
var stance_time := 0.0
var stance_weight := 0.0
var gaze_yaw := 0.0
var sword: Node3D
var grip: Transform3D
var library: AnimationLibrary
var tracks := {}
var fingers := {}
var underlay := {}
var hand_chain: Array[int] = []
var hand_parent: int
var hand_bone: int
var start: Vector3
var spawn_yaw := -PI * .5
var defense_clip := ""
var defense_kind := ""
var defense_time := 0.0
var stagger_total := 0.0
var prev_stg := 0.0
var guard_weight := 0.0
var parry_weight := 0.0
var whiff_lock_weight := 0.0
var reeling := false


func install(game: Node3D) -> bool:
	avatar = game.planta_elf
	armored = game.armored_horse_playtest
	skeleton = armored.ar
	world = game.world
	spine_bone = skeleton.find_bone("Spine")
	chest_bone = skeleton.find_bone("Chest")
	head_bone = skeleton.find_bone("Head")
	for side in [".R", ".L"]:
		ready_arms.append(PackedInt32Array([
			skeleton.find_bone("UpperArm" + side),
			skeleton.find_bone("Forearm" + side),
			skeleton.find_bone("Hand" + side),
		]))
	library = load(ASSETS + "duel_clips.res") as AnimationLibrary
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "duel_grip.json"))
	hand_bone = skeleton.find_bone("Hand.R")
	var hips := skeleton.find_bone("Hips")
	if hand_bone < 0 or hips < 0 or library == null:
		return false
	hand_parent = hips
	var bone := hand_bone
	while bone != hips and bone >= 0:
		hand_chain.push_front(bone)
		bone = skeleton.get_bone_parent(bone)
	if bone != hips:
		return false
	for name in MARKERS.keys() + ["c_w_idle", "c_guard", "c_sw_block", "c_hit"]:
		var animation := library.get_animation(name)
		var upper := {}
		for track in animation.get_track_count():
			if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var path := animation.track_get_path(track)
			var id := skeleton.find_bone(String(path.get_subname(0)))
			var ancestor := id
			while ancestor >= 0 and ancestor != hips:
				ancestor = skeleton.get_bone_parent(ancestor)
			if id > hips and ancestor == hips and not String(path.get_subname(0)).begins_with("Thigh"):
				var limb := id
				while skeleton.get_bone_parent(limb) != hips:
					limb = skeleton.get_bone_parent(limb)
				if String(skeleton.get_bone_name(limb)) == "Spine":
					upper[id] = track
		tracks[name] = upper
	for name in config.angles:
		var id := skeleton.find_bone(name)
		if id >= 0:
			var q: Array = config.angles[name]
			fingers[id] = skeleton.get_bone_rest(id).basis.get_rotation_quaternion() * Quaternion(q[0], q[1], q[2], q[3]).normalized()
	var basis := Basis(vector(config.basis[0]), vector(config.basis[1]), vector(config.basis[2]))
	grip = Transform3D(basis.scaled(Vector3.ONE * float(config.scale)), vector(config.center))
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(ASSETS + "duel_sword.glb", state) != OK:
		return false
	sword = document.generate_scene(state)
	skeleton.add_child(sword)
	sword.hide()
	start = game.world.P.pos
	start.x -= 3.8 # the open stretch of the starter path, outside the porch camera collision
	start.y = game.world.ground_at(start.x, start.z, start.y + 1.)
	game.world.set_meta("aurora_blade_contact", contact)
	reset_round(game.world)
	return true


static func vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func reset_round(w) -> void:
	var old = w.find_ent(OPPONENT)
	if old != null:
		old.gone = true
		w.ents.erase(old)
	var p = w.P
	p.pos = start
	p.vel = Vector3.ZERO
	p.on_ground = true
	p.fly = false
	p.swim = false
	p.yaw = spawn_yaw
	p.face = spawn_yaw
	p.vis_rot = spawn_yaw
	p.turn_v = 0.0
	p.face_t = 0.0
	p.cam = "3p"
	p.hp = p.mhp()
	p.mp = p.mmp()
	p.st = p.mst()
	p.dead = 0.0
	p.roll_t = 0.0
	p.dash_t = 0.0
	p.cap = ""
	p.atk = null
	p.atk_cd = 0.0
	Duel.reset_player(p)
	p.grd_prev = false
	p.hand = "arma"
	p.eq.arma = WEAPON
	p.inv[WEAPON] = 1
	p.armed = true
	p.set_meta("sheathed", false)
	defense_clip = ""
	defense_kind = ""
	defense_time = 0.0
	stagger_total = 0.0
	prev_stg = 0.0
	guard_weight = 0.0
	parry_weight = 0.0
	whiff_lock_weight = 0.0
	stance_time = 0.0
	stance_weight = 0.0
	gaze_yaw = 0.0
	reeling = false
	var foe_pos := start + Vector3(sin(spawn_yaw), 0., cos(spawn_yaw)) * 4.3
	var foe := Mobs.mk_mob(w, "soldado_colina", foe_pos.x, foe_pos.z, OPPONENT, {"lvl": 4, "rar": 0})
	foe.face = spawn_yaw + PI
	foe.rot_y = foe.face
	foe.angry = 60.0
	foe["aurora_duel"] = true
	foe["nofl"] = 3600.0
	foe.stance = "agr"
	foe.dm = 11.0
	w.msg("Duelo de Aurora · clic: tajo · rueda ↑/↓: alto/estocada · derecho: guardia · F11: reiniciar")


func equipped(p) -> bool:
	return avatar.visible and p.cam == "3p" and p.mount == null and p.cap == "" and p.dead <= 0.0 and p.held_w() == WEAPON


func restore_base() -> void:
	for bone in underlay:
		skeleton.set_bone_pose_rotation(bone, underlay[bone])
	underlay.clear()


func read_events(events: Array) -> void:
	for event in events:
		if event.k == "hstop" and event.get("to") == "P":
			defense_kind = String(event.s)
			defense_clip = "c_hit" if defense_kind in ["hurt", "break"] else "c_sw_block"
			defense_time = 0.0


func pose(p, dt: float) -> void:
	sword.visible = equipped(p) and not bool(p.get_meta("sheathed", false))
	if not sword.visible:
		guard_weight = 0.0
		parry_weight = 0.0
		whiff_lock_weight = 0.0
		stance_weight = 0.0
		defense_clip = ""
		defense_kind = ""
		stagger_total = 0.0
		prev_stg = 0.0
		return
	var stg_now := float(p.stg)
	if stg_now > 0.0 and (not reeling or stg_now > prev_stg + 0.01 or defense_clip != "c_hit"):
		defense_clip = "c_hit"
		defense_kind = "hurt"
		defense_time = 0.0
		stagger_total = maxf(stg_now, 0.25)
	reeling = stg_now > 0.0
	prev_stg = stg_now
	var attack = p.atk
	var clip := "c_w_idle"
	var at := .20
	var other := ""
	var mix_weight := 1.0
	var in_parry: bool = bool(p.grd) and float(p.grd_t) <= Duel.parry_window(p)
	guard_weight = move_toward(guard_weight, 1.0 if p.grd else 0.0, dt * 19.0)
	parry_weight = move_toward(parry_weight, 1.0 if in_parry else 0.0, dt * 16.0)
	var whiff_locked: bool = (not bool(p.grd)) and float(p.grd_lock) > 0.0 and attack == null and stg_now <= 0.0
	whiff_lock_weight = move_toward(whiff_lock_weight, 1.0 if whiff_locked else 0.0, dt * 16.0)
	if attack != null and attack.has("wu") and attack.id == WEAPON:
		clip = attack_clip(attack)
		at = clip_phase(attack, float(attack.t), clip)
		mix_weight = attack_weight(attack, float(attack.t))
	elif not defense_clip.is_empty():
		defense_time += dt
		var hurt := defense_clip == "c_hit"
		if hurt and stg_now > 0.0:
			var frac := 1.0 - clampf(stg_now / maxf(stagger_total, 0.05), 0.0, 1.0)
			clip = "c_hit"
			at = lerpf(.12, .78, frac)
			mix_weight = clampf(stg_now / 0.06, 0.0, 1.0)
			other = "c_guard" if p.grd else "c_w_idle"
		else:
			var is_parry := defense_kind in ["parry", "perfect"]
			var duration := .30 if hurt else (.20 if is_parry else .26)
			clip = defense_clip
			at = lerpf(.08 if is_parry else .14, .88 if is_parry else .72, clampf(defense_time / duration, 0., 1.))
			mix_weight = 1.0 - smoothstep(.08 if is_parry else .12, duration, defense_time)
			other = "c_guard" if p.grd else "c_w_idle"
			if defense_time >= duration:
				defense_clip = ""
				defense_kind = ""
	elif guard_weight > .001:
		clip = "c_guard"
		at = .30
		other = "c_w_idle"
		mix_weight = guard_weight
	prepare_ready_pose(p, clip, dt)
	# Ready is also the starting pose for the existing strikes. The overlap
	# fades out during windup, before the blade becomes live.
	for bone in underlay:
		var ready: Quaternion = ready_pose[bone]
		if clip == "c_w_idle":
			continue
		if other == "c_guard":
			ready = animation_rotation(other, bone, .30, ready)
		var target := animation_rotation(clip, bone, at, ready)
		skeleton.set_bone_pose_rotation(bone, ready.slerp(target, mix_weight).normalized())
	var skin_in_body := avatar.global_transform.affine_inverse() * skeleton.global_transform
	var body_in_skin := skin_in_body.affine_inverse()
	var block_recoil := defense_clip == "c_sw_block" and mix_weight > .001
	if clip == "c_sw_thrust":
		var wrist_t := skeleton.get_bone_global_pose(hand_bone)
		wrist_t = body_in_skin * aim_blade(skin_in_body * wrist_t, Vector3(0., -.13, 1.), mix_weight)
		skeleton.set_bone_global_pose(hand_bone, wrist_t)
	elif attack == null and defense_clip != "c_hit" and (guard_weight > .001 or block_recoil):
		var g_w := maxf(guard_weight, mix_weight if block_recoil else 0.0)
		var is_parry_recoil := block_recoil and defense_kind in ["parry", "perfect"]
		var hand_r_goal := Vector3(.02, 1.38, .44).lerp(Vector3(-.08, 1.48, .54), parry_weight)
		var pole_r := Vector3(-.48, 1.05, -.05).lerp(Vector3(-.55, 1.18, .05), parry_weight)
		var blade_goal := Vector3(.58, .76, .28).lerp(Vector3(.32, .88, .42), parry_weight)
		if is_parry_recoil:
			hand_r_goal = hand_r_goal.lerp(Vector3(-.22, 1.52, .50), mix_weight)
			blade_goal = blade_goal.lerp(Vector3(-.42, .84, .36), mix_weight)
		elif block_recoil:
			hand_r_goal = hand_r_goal.lerp(Vector3(.08, 1.33, .36), mix_weight * .8)
			blade_goal = blade_goal.lerp(Vector3(.66, .70, .18), mix_weight * .8)
		skeleton.force_update_all_bone_transforms()
		var r_chain := ready_arms[0]
		var r_now := skeleton.get_bone_global_pose(r_chain[2]).origin
		armored.solve_limb_pose(r_chain[0], r_chain[1], r_chain[2], r_now.lerp(body_in_skin * hand_r_goal, g_w), body_in_skin * pole_r, true)
		var l_chain := ready_arms[1]
		var l_now := skeleton.get_bone_global_pose(l_chain[2]).origin
		armored.solve_limb_pose(l_chain[0], l_chain[1], l_chain[2], l_now.lerp(body_in_skin * Vector3(.24, 1.24, .36), g_w), body_in_skin * Vector3(.52, .92, -.15), true)
		skeleton.force_update_all_bone_transforms()
		var wrist_g := skeleton.get_bone_global_pose(hand_bone)
		wrist_g = body_in_skin * aim_blade(skin_in_body * wrist_g, blade_goal, g_w)
		skeleton.set_bone_global_pose(hand_bone, wrist_g)
	elif attack == null and defense_clip != "c_hit" and whiff_lock_weight > .001:
		rotate_ready_bone(chest_bone, body_in_skin, Vector3(.14, -.18, .08), whiff_lock_weight)
		skeleton.force_update_all_bone_transforms()
		var r_chain := ready_arms[0]
		var r_now := skeleton.get_bone_global_pose(r_chain[2]).origin
		armored.solve_limb_pose(r_chain[0], r_chain[1], r_chain[2], r_now.lerp(body_in_skin * Vector3(-.46, .84, .14), whiff_lock_weight), body_in_skin * Vector3(-.62, .88, -.25), true)
		var l_chain := ready_arms[1]
		var l_now := skeleton.get_bone_global_pose(l_chain[2]).origin
		armored.solve_limb_pose(l_chain[0], l_chain[1], l_chain[2], l_now.lerp(body_in_skin * Vector3(.38, .98, .18), whiff_lock_weight), body_in_skin * Vector3(.56, .82, -.28), true)
		skeleton.force_update_all_bone_transforms()
		var wrist_w := skeleton.get_bone_global_pose(hand_bone)
		wrist_w = body_in_skin * aim_blade(skin_in_body * wrist_w, Vector3(-.55, -.68, .48), whiff_lock_weight)
		skeleton.set_bone_global_pose(hand_bone, wrist_w)
	var wrist := skeleton.get_bone_global_pose(hand_bone)
	for bone in fingers:
		if not underlay.has(bone):
			underlay[bone] = skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, fingers[bone])
	sword.transform = wrist * grip


func prepare_ready_pose(p, clip: String, dt: float) -> void:
	var grounded: float = 1.0 if p.on_ground and not p.sneak else 0.0
	var still := grounded * (1.0 - smoothstep(.18, .90, float(p.hs)))
	stance_weight = move_toward(stance_weight, still, dt * 5.0)
	stance_time += dt

	ready_pose.clear()
	for bone in tracks["c_w_idle"].keys() + tracks[clip].keys():
		underlay[bone] = skeleton.get_bone_pose_rotation(bone)
	for bone in [spine_bone, chest_bone, head_bone]:
		underlay[bone] = skeleton.get_bone_pose_rotation(bone)
	for arm in ready_arms:
		for bone in arm:
			underlay[bone] = skeleton.get_bone_pose_rotation(bone)
	for bone in underlay:
		skeleton.set_bone_pose_rotation(bone, animation_rotation("c_w_idle", bone, .20, underlay[bone]))

	var skin_in_body := avatar.global_transform.affine_inverse() * skeleton.global_transform
	var body_in_skin := skin_in_body.affine_inverse()
	var breath := sin(stance_time * TAU / 3.25)
	var sway := sin(stance_time * TAU / 5.4)
	rotate_ready_bone(spine_bone, body_in_skin, Vector3(0., -.10 + .023 * sway, -.041 * sway), stance_weight)
	rotate_ready_bone(chest_bone, body_in_skin, Vector3(-.043 * breath, .037, .017 * sway), stance_weight)
	# Keep the neck above the pelvis in profile while preserving lateral sway.
	if stance_weight > .001:
		skeleton.force_update_all_bone_transforms()
		var pelvis := skin_in_body * skeleton.get_bone_global_pose(hand_parent).origin
		var spine := skin_in_body * skeleton.get_bone_global_pose(spine_bone).origin
		var chest_delta := skeleton.get_bone_global_pose(chest_bone) * skeleton.get_bone_global_rest(chest_bone).affine_inverse()
		var collar: PackedVector3Array = armored.am_collar_anchors(chest_delta)
		var neck := skin_in_body * collar[0]
		var upper := neck - spine
		var sagittal_length := maxf(.001, Vector2(upper.y, upper.z).length())
		var target_depth := pelvis.z - spine.z + .009 * breath
		var goal_pitch := asin(clampf(target_depth / sagittal_length, -.99, .99))
		var posture_pitch := goal_pitch - atan2(upper.z, upper.y)
		rotate_ready_bone(spine_bone, body_in_skin, Vector3(posture_pitch, 0., 0.), stance_weight)
		skeleton.force_update_all_bone_transforms()

	for i in ready_arms.size():
		var chain := ready_arms[i]
		var side := -1.0 if i == 0 else 1.0
		var hand_target := Vector3(side * (.32 if i == 0 else .28) + .031 * sway,
			(1.09 if i == 0 else 1.14) + .035 * breath, (.32 if i == 0 else .30) + .013 * sway * side)
		var elbow_pole := Vector3(side * .52, .78, -.30)
		var wrist := skeleton.get_bone_global_pose(chain[2])
		var target := wrist.origin.lerp(body_in_skin * hand_target, stance_weight)
		if stance_weight > .001:
			armored.solve_limb_pose(chain[0], chain[1], chain[2], target, body_in_skin * elbow_pole, true)
	var sword_hand := skin_in_body * skeleton.get_bone_global_pose(hand_bone)
	var low_guard := Vector3(-.29, .31 + .04 * breath, .94)
	skeleton.set_bone_global_pose(hand_bone, body_in_skin * aim_blade(sword_hand, low_guard, stance_weight))

	var wanted_yaw := 0.0
	var foe = world.find_ent(OPPONENT)
	if foe != null and not foe.gone and not foe.dead:
		var offset: Vector3 = avatar.to_local(foe.pos)
		if offset.z > .1:
			wanted_yaw = clampf(atan2(offset.x, offset.z), -.29, .29)
	gaze_yaw = lerpf(gaze_yaw, wanted_yaw, 1.0 - exp(-dt * 8.0))
	var head := skeleton.get_bone_global_pose(head_bone)
	var level := Basis.from_euler(Vector3(.080, gaze_yaw, .012 * sway))
	var rest := (skin_in_body.basis * skeleton.get_bone_global_rest(head_bone).basis).orthonormalized()
	var facing := (body_in_skin.basis * level * rest).orthonormalized()
	head.basis = head.basis.slerp(facing.scaled_local(head.basis.get_scale()), stance_weight)
	skeleton.set_bone_global_pose(head_bone, head)
	for bone in underlay:
		ready_pose[bone] = skeleton.get_bone_pose_rotation(bone)


func rotate_ready_bone(bone: int, body_in_skin: Transform3D, radians: Vector3, weight: float) -> void:
	var pose_now := skeleton.get_bone_global_pose(bone)
	var body_to_rig := body_in_skin.basis.orthonormalized()
	var rotation := body_to_rig * Basis.from_euler(radians * weight) * body_to_rig.inverse()
	pose_now.basis = rotation * pose_now.basis
	skeleton.set_bone_global_pose(bone, pose_now)


func aim_blade(wrist: Transform3D, goal: Vector3, weight: float) -> Transform3D:
	var forward := -((wrist * grip).basis.y).normalized()
	var focus := Quaternion.IDENTITY.slerp(Quaternion(forward, goal.normalized()), weight * .94)
	return Transform3D(Basis(focus) * wrist.basis, wrist.origin)


static func attack_clip(a: Dictionary) -> String:
	if a.big:
		return "c_sw_heavy"
	match a.ty:
		"ov": return "c_sw_over"
		"pk": return "c_sw_thrust"
	return "c_sw_slash" if a.side > 0 else "c_sw_slash_b"


static func clip_phase(a: Dictionary, t: float, clip: String) -> float:
	var marks: Vector3 = MARKERS[clip]
	var release_end := float(a.wu) + float(a.rl)
	if t <= float(a.wu):
		return lerpf(marks.x, marks.y, clampf(t / float(a.wu), 0., 1.))
	if t <= release_end:
		return lerpf(marks.y, marks.z, (t - float(a.wu)) / float(a.rl))
	return lerpf(marks.z, 1., clampf((t - release_end) / float(a.rc), 0., 1.))


static func attack_weight(a: Dictionary, t: float) -> float:
	var release_end := float(a.wu) + float(a.rl)
	var blend_start := release_end + float(a.rc) * 0.72
	return smoothstep(0., .095, t) * (1.0 - smoothstep(blend_start, float(a.dur), t))


func animation_rotation(clip: String, bone: int, phase: float, fallback: Quaternion) -> Quaternion:
	var track: int = tracks[clip].get(bone, -1)
	if track < 0:
		return fallback
	var animation := library.get_animation(clip)
	return animation.rotation_track_interpolate(track, phase * (animation.length - .0001))


func blade_transform(a: Dictionary, t: float, position_at: Vector3, yaw_at: float) -> Transform3D:
	var clip := attack_clip(a)
	var phase := clip_phase(a, t, clip)
	var frame := skeleton.get_bone_global_pose(hand_parent)
	for bone in hand_chain:
		var base: Quaternion = underlay.get(bone, skeleton.get_bone_pose_rotation(bone))
		var ready: Quaternion = ready_pose.get(bone, animation_rotation("c_w_idle", bone, .20, base))
		var torque := animation_rotation(clip, bone, phase, ready)
		var orientation := ready.slerp(torque, attack_weight(a, t)).normalized()
		var basis := Basis(orientation).scaled_local(skeleton.get_bone_pose_scale(bone))
		frame *= Transform3D(basis, skeleton.get_bone_pose_position(bone))
	var wrist := avatar.global_transform.affine_inverse() * skeleton.global_transform * frame
	if clip == "c_sw_thrust":
		wrist = aim_blade(wrist, Vector3(0., -.13, 1.), attack_weight(a, t))
	return Transform3D(Basis(Vector3.UP, yaw_at), position_at) * wrist * grip


## Empty id means the custom sword is active and this portion of its sweep missed.
## An empty dictionary lets attacks outside the duel use the ordinary rules.
func contact(w, a: Dictionary, previous_time: float) -> Dictionary:
	var p = w.P
	if a.id != WEAPON or not equipped(p):
		return {}
	var from_time := maxf(previous_time, float(a.wu))
	var to_time := minf(float(a.t), float(a.wu) + float(a.rl))
	var foe = w.find_ent(OPPONENT)
	if foe == null or foe.dead or foe.gone or from_time > to_time or a.hit:
		return {"id": ""}
	var center: Vector3 = foe.pos
	var height := float(foe.cy)
	var torso_low := center + Vector3.UP * height * .45
	var torso_high := center + Vector3.UP * height * 1.60
	var radius := float(foe.r) * 1.0
	if previous_time >= float(a.wu) and sword != null and sword.visible:
		var live := sword.global_transform
		var live_pts := Geometry3D.get_closest_points_between_segments(live * BladeHeel, live * BladeTip, torso_low, torso_high)
		if live_pts[0].distance_squared_to(live_pts[1]) <= radius * radius:
			return {"id": OPPONENT, "point": live_pts[0]}
	var count := maxi(1, ceili((to_time - from_time) / .006))
	var span := maxf(.0001, float(a.t) - previous_time)
	for sample in count + 1:
		var t := lerpf(from_time, to_time, float(sample) / count)
		var fraction := clampf((t - previous_time) / span, 0.0, 1.0)
		var pos: Vector3 = avatar.global_position.lerp(p.pos, fraction)
		var yaw := lerp_angle(avatar.global_rotation.y, p.vis_rot, fraction)
		var blade := blade_transform(a, t, pos, yaw)
		var points := Geometry3D.get_closest_points_between_segments(blade * BladeHeel, blade * BladeTip, torso_low, torso_high)
		if points[0].distance_squared_to(points[1]) <= radius * radius:
			return {"id": OPPONENT, "point": points[0]}
	return {"id": ""}
