## Jinete espectral con modelo propio (assets/shadow_rider/rider.glb, ~/models/pipeline/night1/items/spectral_rider):
## 18 clips en el sitio (acecho, olfateo, chillido, mandoble, muerte y a caballo), capa con física de huesos, sombra
## maciza por dentro, aura negra y el mandoble del juego ennegrecido. Al morir el manto se desploma vacío, se deshace en
## sombra y la espada cae sola. La simulación (shadow_riders.gd, duel_ai.gd) sigue mandando; esto solo dibuja.
## Sin el GLB, creature_visual.gd usa el jinete de siempre. El Heraldo conserva su modelo.
extends RefCounted

const SR := preload("res://scripts/sim/shadow_riders.gd")
const DIR := "res://assets/shadow_rider/"
const PATH := DIR + "rider.glb"
const SWORD := "res://assets/armas/mandoble.glb"
const MODEL_SCALE := 1.0 # mide 1,86 m
# Velocidades a 1× en unidades del modelo.
const WALK_SPEED := 0.75
const JOG_SPEED := 1.6
const RUN_SPEED := 3.4
const TURN_SPEED := deg_to_rad(90.0)
const LOOPS := ["idle", "walk", "jog", "run", "guard", "turn_l", "turn_r", "ride", "ride_gallop"]
const WINDUP_AT := 0.95 # carga del clip attack (hoja arriba); el tajo llega a 1,17
const RIDE_WINDUP_AT := 0.35 # ídem en ride_slash; el tajo llega a 0,52
## golpe sin carga previa: [clip, desde dónde] para que el impacto llegue enseguida
const SWINGS := [["attack", 0.93], ["attack2", 0.70], ["attack3", 0.76]]
const FIGHT_T := 4.0
const SEARCH_EVERY := Vector2(9.0, 20.0) # s quieto antes de olfatear
const HIP_SEAT := 0.88 # altura de la cadera sobre sus pies, menos lo que se hunde en la silla
const NEAR := 32.0 # más lejos: capa quieta y sin aura
# La luz del juego (cielo azul) lo deja en silueta y lo azulea: más claro y templado que en el visor.
const LIFT := 3.6
const TINT := Vector3(1.07, 1.0, 0.87)
const DISSOLVE_AT := 1.85
const DISSOLVE_T := 1.8
const DROP_AT := 1.75
const CHAINS := 5
# Puño derecho en reposo, en coordenadas de Blender (grip.json de rider_clips.py): centro, mango y filo.
const GRIP_C := Vector3(-0.418, -0.0163, 0.901)
const GRIP_HAFT := Vector3(0.0181, -0.9989, 0.0437)
const GRIP_EDGE := Vector3(-0.0225, -0.0441, -0.9988)
const SWORD_SCALE := Vector3(1.15, 0.92, 2.0) # hoja más ancha y gruesa
## [hueso, extremo a, extremo b, radio] en coordenadas de Blender: choques de la capa
const COLLIDERS := [["Hips", [0.09, 0.03, 0.96], [-0.09, 0.03, 0.96], 0.16], ["Chest", [0.0, 0.04, 1.05], [0.0, 0.04, 1.40], 0.19],
	["Thigh.L", [0.087, 0.02, 0.95], [0.116, 0.02, 0.56], 0.12], ["Thigh.R", [-0.087, 0.02, 0.95], [-0.116, 0.02, 0.56], 0.12],
	["Shin.L", [0.116, 0.03, 0.54], [0.144, 0.05, 0.10], 0.10], ["Shin.R", [-0.116, 0.03, 0.54], [-0.144, 0.05, 0.10], 0.10]]
## sombra por dentro: lo que se ve por las roturas es negro, no el fondo
const CORE := [["Chest", [0.0, 0.07, 1.20], [0.0, 0.07, 1.38], 0.125], ["Spine", [0.0, 0.07, 1.05], [0.0, 0.07, 1.22], 0.115],
	["Hips", [0.0, 0.07, 0.86], [0.0, 0.06, 1.04], 0.125], ["Thigh.L", [0.09, 0.03, 0.92], [0.115, 0.03, 0.58], 0.062],
	["Thigh.R", [-0.09, 0.03, 0.92], [-0.115, 0.03, 0.58], 0.062], ["Shin.L", [0.12, 0.04, 0.52], [0.14, 0.055, 0.16], 0.042],
	["Shin.R", [-0.12, 0.04, 0.52], [-0.14, 0.055, 0.16], 0.042]]

static var _scene: PackedScene
static var _mats: Array = [] # [cuerpo, jirones, guanteletes] de muestra
static var _steel: StandardMaterial3D
static var _black: StandardMaterial3D
static var _smoke_mesh := {}
static var off := false # permite comprobar la alternativa


static func available() -> bool:
	return not off and ResourceLoader.exists(PATH)


static func _templates() -> void:
	if not _mats.is_empty():
		return
	var body := ShaderMaterial.new()
	body.shader = load(DIR + "rider.gdshader")
	body.set_shader_parameter("albedo_tex", load(DIR + "rider_albedo.jpg"))
	body.set_shader_parameter("normal_tex", load(DIR + "rider_normal.png"))
	body.set_shader_parameter("orm_tex", load(DIR + "rider_orm.jpg"))
	var rags := ShaderMaterial.new()
	rags.shader = load(DIR + "rider_rags.gdshader")
	rags.set_shader_parameter("strips", load(DIR + "rags.png"))
	var hands := body.duplicate() as ShaderMaterial
	hands.set_shader_parameter("albedo_tex", load(DIR + "hand_albedo.png"))
	hands.set_shader_parameter("normal_tex", load(DIR + "hand_normal.png"))
	hands.set_shader_parameter("orm_tex", load(DIR + "hand_orm.png"))
	for m in [body, hands]:
		m.set_shader_parameter("lift", LIFT)
		m.set_shader_parameter("tint", TINT)
	rags.set_shader_parameter("lift", LIFT * 0.75)
	rags.set_shader_parameter("tint", TINT)
	_mats = [body, rags, hands]
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.16, 0.14, 0.12))
	ramp.add_point(0.52, Color(0.42, 0.39, 0.35))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.40, 0.22, 0.11))
	tex.color_ramp = ramp
	_steel = StandardMaterial3D.new()
	_steel.albedo_texture = tex
	_steel.metallic = 0.4
	_steel.roughness = 0.38
	_steel.uv1_triplanar = true
	_steel.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_black = StandardMaterial3D.new()
	_black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_black.albedo_color = Color.BLACK


static func _gd(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


static func bone(skel: Skeleton3D, n: String) -> int:
	var b := skel.find_bone(n)
	return b if b >= 0 else skel.find_bone(n.replace(".", "_"))


static func build(cv: Node3D) -> Node3D:
	if not available():
		return null
	if _scene == null:
		_scene = load(PATH)
	if _scene == null:
		return null
	var model := _scene.instantiate() as Node3D
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if ap == null or skel == null:
		model.free()
		return null
	_templates()
	model.name = "ShadowRiderGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	for clip in LOOPS:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var own: Array = [_mats[0].duplicate(), _mats[1].duplicate(), _mats[2].duplicate()] # propios: destello y deshacerse
	var mats: Array = cv.get("mats")
	mats.append_array(own)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		mi.material_override = own[1] if nm.begins_with("rider_rags") else (own[2] if nm.begins_with("rider_hands") else own[0])
		mi.set_meta("no_outline", true)
	var core := _shadow_core(skel)
	var sim := _cape(model, skel)
	var auras := [
		_aura(model, Vector3(0, 0.95, -0.14), Vector3(0.28, 0.60, 0.10), 55, 0.50, 0.36, 2.0),
		_aura(model, Vector3(0, 0.12, -0.04), Vector3(0.36, 0.06, 0.30), 30, 0.64, 0.45, 1.8),
		_aura(model, Vector3(0, 1.45, -0.06), Vector3(0.30, 0.12, 0.12), 18, 0.36, 0.30, 1.6)]
	var sword := _attach_sword(skel)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("wraith_glb", {"ap": ap, "sim": sim, "skel": skel, "sword": sword, "core": core, "auras": auras, "mats": own,
		"cur": "idle", "dead": false, "dead_t": 0.0, "action": 0.0, "hold": -1.0, "atk": INF, "hp": INF, "flash": 0.0,
		"yaw": INF, "turn": 0.0, "swing": 0, "fight": 0.0, "pose": 0, "still": randf_range(SEARCH_EVERY.x, SEARCH_EVERY.y),
		"near": true, "trail": 0.0, "t": randf() * 10.0, "dropped": false})
	return model


## El mayal del Heraldo (flail_chain.gd) en la mano de la espada, para que los tajos del rig lo balanceen.
static func add_flail(cv: Node3D) -> void:
	var sword: Node3D = cv.get_meta("wraith_glb").sword
	if sword == null:
		return
	sword.visible = false
	var W := Node3D.new()
	W.name = "Flail"
	W.transform = Transform3D(sword.transform.basis.orthonormalized(), sword.transform.origin)
	sword.get_parent().add_child(W)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#2a1c14")
	var haft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.03
	cyl.height = 0.55
	haft.mesh = cyl
	haft.material_override = wood
	haft.position.y = 0.12
	W.add_child(haft)
	load("res://scripts/game/flail_chain.gd").build(W, Vector3(0, 0.41, 0), {"links": 5, "len": 0.16, "head": 0.14, "glow": Color(0.9, 0.06, 0.08)})


static func _attach_sword(skel: Skeleton3D) -> Node3D:
	var b := bone(skel, "Hand.R")
	if b < 0 or not ResourceLoader.exists(SWORD):
		return null
	var hand := BoneAttachment3D.new()
	hand.name = "Hand_R"
	skel.add_child(hand)
	hand.bone_name = skel.get_bone_name(b)
	var sword := (load(SWORD) as PackedScene).instantiate() as Node3D
	sword.name = "Sword"
	for node in sword.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = _steel
		node.set_meta("no_toon", true)
	var y := _gd(GRIP_HAFT).normalized()
	var x := _gd(GRIP_EDGE).normalized()
	var z := x.cross(y).normalized()
	var at_rest := Transform3D(Basis(x, y, z) * Basis.from_scale(SWORD_SCALE), _gd(GRIP_C) + y * 0.058)
	sword.transform = skel.get_bone_global_rest(b).affine_inverse() * at_rest
	hand.add_child(sword)
	return sword


static func _shadow_core(skel: Skeleton3D) -> Array:
	var out: Array = []
	for c in CORE:
		var idx := bone(skel, c[0])
		if idx < 0:
			continue
		var inv := skel.get_bone_global_rest(idx).affine_inverse()
		var a: Vector3 = inv * _gd(Vector3(c[1][0], c[1][1], c[1][2]))
		var b: Vector3 = inv * _gd(Vector3(c[2][0], c[2][1], c[2][2]))
		var at := BoneAttachment3D.new()
		skel.add_child(at)
		at.bone_name = skel.get_bone_name(idx)
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = c[3]
		cm.height = a.distance_to(b) + 2.0 * float(c[3])
		cm.radial_segments = 8
		cm.rings = 3
		mi.mesh = cm
		mi.material_override = _black
		mi.set_meta("no_toon", true)
		mi.set_meta("no_outline", true)
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5)
		at.add_child(mi)
		out.append(mi)
	return out


## Capa: 5 cadenas de huesos. Referidas al modelo (si no, al correr sale recta como una bandera).
static func _cape(model: Node3D, skel: Skeleton3D) -> SpringBoneSimulator3D:
	var sim := SpringBoneSimulator3D.new()
	sim.name = "Cape"
	skel.add_child(sim)
	for c in COLLIDERS:
		var idx := bone(skel, c[0])
		if idx < 0:
			continue
		var inv := skel.get_bone_global_rest(idx).affine_inverse()
		var a: Vector3 = inv * _gd(Vector3(c[1][0], c[1][1], c[1][2]))
		var b: Vector3 = inv * _gd(Vector3(c[2][0], c[2][1], c[2][2]))
		var col := SpringBoneCollisionCapsule3D.new()
		col.radius = c[3]
		col.height = a.distance_to(b) + 2.0 * float(c[3])
		sim.add_child(col)
		col.bone_name = skel.get_bone_name(idx)
		col.position_offset = (a + b) * 0.5
		col.rotation_offset = Quaternion(Vector3.UP, (b - a).normalized())
	if bone(skel, "Cape0_1") < 0:
		return sim
	sim.set_setting_count(CHAINS)
	for i in CHAINS:
		var last := bone(skel, "Cape%d_4" % i)
		sim.set_root_bone_name(i, "Cape%d_1" % i)
		sim.set_end_bone_name(i, "Cape%d_4" % i)
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		sim.set_end_bone_length(i, skel.get_bone_rest(last).origin.length())
		sim.set_stiffness(i, 1.8)
		sim.set_drag(i, 0.55)
		sim.set_gravity(i, 1.4)
		sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		sim.set_center_node(i, sim.get_path_to(model))
		sim.set_radius(i, 0.03)
		sim.set_enable_all_child_collisions(i, true)
	return sim


## Aura de sombra: bocanadas negras que suben y se quedan atrás al moverse.
static func _aura(model: Node3D, at: Vector3, box: Vector3, amount: int, size: float, alpha: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.gravity = Vector3(0, 0.07, 0)
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.14
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.angle_min = -180.0
	p.angle_max = 180.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	var key := "%.2f_%.2f" % [size, alpha]
	if not _smoke_mesh.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(size, size)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = load(DIR + "smoke.png")
		m.albedo_color = Color(0.0, 0.0, 0.0, alpha)
		q.material = m
		_smoke_mesh[key] = q
	p.mesh = _smoke_mesh[key]
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_meta("no_toon", true)
	model.add_child(p)
	return p


## Clip de locomoción para una velocidad `sp` (m/s) y escala de criatura `sc` (puro, lo usan los tests).
static func gait_for(sp: float, sc: float) -> String:
	if sp <= 0.12:
		return "idle"
	var k := sp / maxf(0.01, sc * MODEL_SCALE)
	if k >= (JOG_SPEED + RUN_SPEED) * 0.5:
		return "run"
	if k >= (WALK_SPEED + JOG_SPEED) * 0.5:
		return "jog"
	return "walk"


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or from >= 0.0:
		ap.play(clip, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = clip
	ap.speed_scale = speed


## La capa cae y, al avanzar, se va hacia atrás (más cuanto más corre, con aleteo).
static func _trail(s: Dictionary, v: float) -> void:
	var sim: SpringBoneSimulator3D = s.sim
	var t: float = s.t
	var back := minf(0.75, v * 0.20) * (1.0 + 0.18 * sin(t * 6.9))
	for i in sim.get_setting_count():
		sim.set_gravity_direction(i, Vector3(0.05 * sin(t * 3.3 + i), -1.0, -back * (1.0 + 0.12 * sin(t * 9.3 + i * 1.7))).normalized())


static func _set_near(s: Dictionary, near: bool) -> void:
	if s.near == near:
		return
	s.near = near
	(s.sim as SpringBoneSimulator3D).active = near
	for p in s.auras:
		(p as CPUParticles3D).emitting = near
		(p as CPUParticles3D).visible = near


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float, af := 0) -> void:
	var s: Dictionary = cv.get_meta("wraith_glb")
	var ap: AnimationPlayer = s.ap
	s.t = float(s.t) + dt
	if cv.is_inside_tree():
		var cam := cv.get_viewport().get_camera_3d()
		if cam != null:
			_set_near(s, cam.global_position.distance_squared_to(cv.global_position) < NEAR * NEAR)
	var hp := float(o.get("hp", 1.0))
	if hp <= 0.0 and not s.dead:
		die(cv)
	if s.dead:
		ap.advance(dt)
		_dissolve(cv, s, dt)
		return
	var seated := String(o.get("srd", "")) != ""
	var pose := int(o.get("pose", 0))
	var new_pose: bool = pose != int(s.pose)
	s.pose = pose
	var atk := float(o.get("atk", 0.0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var swing: bool = (s.atk != INF and atk > float(s.atk) + 0.2) or (float(s.hold) >= 0.0 and (af & 3) == 0)
	var yaw := cv.rotation.y
	var turn := wrapf(yaw - float(s.yaw), -PI, PI) / dt if s.yaw != INF and dt > 0.0 else 0.0
	s.turn = lerpf(float(s.turn), turn, minf(1.0, dt * 8.0))
	s.action = maxf(0.0, float(s.action) - dt)
	s.fight = maxf(0.0, float(s.fight) - dt)
	if swing or hit or (af & 3) != 0:
		s.fight = FIGHT_T
	if seated:
		_ride(s, o, af, pose, new_pose, swing, dt)
	else:
		_foot(cv, s, o, sp, af, pose, new_pose, swing, hit, dt)
		s.trail = lerpf(float(s.trail), sp, minf(1.0, dt * 5.0))
	_trail(s, float(s.trail))
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.yaw = yaw
	ap.advance(dt)


static func _ride(s: Dictionary, o: Dictionary, af: int, pose: int, new_pose: bool, swing: bool, dt: float) -> void:
	var ap: AnimationPlayer = s.ap
	var gal := float(s.get("gal", 0.0))
	if not String(s.cur).begins_with("ride"):
		s.action = 0.0 # acaba de montar: fuera lo que estuviera haciendo a pie
	if pose == SR.POSE_SHRIEK:
		if new_pose:
			_play(s, "ride_screech", 0.15, 1.0, 0.0)
			s.action = ap.get_animation("ride_screech").length
		s.hold = -1.0
	elif new_pose and pose in [SR.POSE_FLAIL, SR.POSE_SWEEP, SR.POSE_SLAM]: # el mayal del Heraldo
		_play(s, "ride_slash", 0.1, 0.8, 0.0)
		s.action = ap.get_animation("ride_slash").length / 0.8
		s.hold = -1.0
	elif pose == SR.POSE_SWORD and (af & 2): # hoja en alto mientras carga
		_play(s, "ride_slash", 0.12, 0.0, RIDE_WINDUP_AT if s.cur != "ride_slash" else -1.0)
		if absf(ap.current_animation_position - RIDE_WINDUP_AT) > 0.01:
			ap.seek(move_toward(ap.current_animation_position, RIDE_WINDUP_AT, dt * 2.0), true)
		s.hold = RIDE_WINDUP_AT
		s.action = 0.0
	elif swing or float(s.hold) >= 0.0:
		_play(s, "ride_slash", 0.06, 1.0, RIDE_WINDUP_AT)
		s.action = ap.get_animation("ride_slash").length - RIDE_WINDUP_AT
		s.hold = -1.0
	elif float(s.action) <= 0.0:
		_play(s, "ride_gallop" if gal > 0.4 else "ride", 0.25, 1.0)


static func _foot(cv: Node3D, s: Dictionary, o: Dictionary, sp: float, af: int, pose: int, new_pose: bool, swing: bool, hit: bool, dt: float) -> void:
	var ap: AnimationPlayer = s.ap
	var hold := WINDUP_AT if (af & 2) else (0.0 if (af & 1) else -1.0)
	if pose == SR.POSE_SHRIEK and new_pose:
		_play(s, "screech", 0.15, 1.0, 0.45)
		s.action = ap.get_animation("screech").length - 0.45
		s.hold = -1.0
	elif new_pose and pose in [SR.POSE_FLAIL, SR.POSE_SWEEP, SR.POSE_SLAM]: # el mayal del Heraldo: molinete, barrido y golpe
		var clip: String = {SR.POSE_FLAIL: "attack3", SR.POSE_SWEEP: "attack2"}.get(pose, "attack")
		_play(s, clip, 0.12, 0.7, 0.0)
		s.action = ap.get_animation(clip).length / 0.7
		s.hold = -1.0
	elif swing:
		var charged: bool = float(s.hold) >= WINDUP_AT - 0.01
		var w: Array = ["attack", WINDUP_AT] if charged else SWINGS[int(s.swing) % SWINGS.size()]
		s.swing = int(s.swing) + 1
		_play(s, w[0], 0.1, 1.0, w[1])
		s.action = ap.get_animation(w[0]).length - float(w[1])
		s.hold = -1.0
	elif hold == 0.0:
		_play(s, "guard", 0.15, 1.0)
		s.hold = hold
		s.action = 0.0
	elif hold > 0.0: # carga del duelo: el clip attack sube y se queda temblando arriba
		_play(s, "attack", 0.15, 0.0, 0.55 if s.cur != "attack" else -1.0)
		if absf(ap.current_animation_position - hold) > 0.01:
			ap.seek(move_toward(ap.current_animation_position, hold, dt * 1.6), true)
		s.hold = hold
		s.action = 0.0
	elif hit:
		_play(s, "hit", 0.08, 1.0, 0.0)
		s.action = ap.get_animation("hit").length
	else:
		var sc := absf(cv.scale.x)
		var g := gait_for(sp, sc)
		if g != "idle" and (float(s.action) <= 0.0 or s.cur == "search"):
			s.action = 0.0
			var base: float = {"walk": WALK_SPEED, "jog": JOG_SPEED, "run": RUN_SPEED}[g]
			_play(s, g, 0.3, clampf(sp / (maxf(0.01, sc) * MODEL_SCALE * base), 0.5, 2.2))
		elif float(s.action) <= 0.0:
			if absf(float(s.turn)) > 0.35:
				_play(s, "turn_l" if float(s.turn) > 0.0 else "turn_r", 0.25, clampf(absf(float(s.turn)) / TURN_SPEED, 0.5, 2.0))
			elif float(o.get("angry", 0.0)) > 0.0 or float(s.fight) > 0.0:
				_play(s, "guard", 0.3, 1.0)
			else:
				_play(s, "idle", 0.35, 1.0)
				s.still = float(s.still) - dt
				if float(s.still) <= 0.0: # de vez en cuando se inclina y olfatea
					s.still = randf_range(SEARCH_EVERY.x, SEARCH_EVERY.y)
					_play(s, "search", 0.4, 1.0, 0.0)
					s.action = ap.get_animation("search").length


## creature_visual.gd, después de la pose: montado va pegado a la silla del corcel (nodo "Seat" de su modelo).
static func after_anim(v: Node3D, o: Dictionary, dt: float) -> void:
	var s: Dictionary = v.get_meta("wraith_glb")
	if String(o.get("srd", "")) == "" or s.dead:
		if s.get("saddled", false): # se bajó o cayó del wyvern: fuera la inclinación que le dio la silla
			s.saddled = false
			v.rotation.x = 0.0
			v.rotation.z = 0.0
		return
	s.saddled = true
	var par := v.get_parent()
	var vis = par.get("visuals") if par != null else null
	var sv = (vis as Dictionary).get(String(o.srd)) if vis is Dictionary else null
	var sp := 0.0
	if sv is Node3D and (sv as Node3D).is_inside_tree() and v.is_inside_tree():
		var sex: Dictionary = (sv as Node3D).get_meta("mm_extra", {})
		var seat = sex.get("seat")
		if seat is Node3D:
			var ob: Basis = (seat as Node3D).global_transform.basis.orthonormalized()
			var sc := v.scale
			v.global_transform = Transform3D(ob * Basis.from_scale(sc), (seat as Node3D).global_position - ob.y * HIP_SEAT * sc.y)
		sp = float((sv as Node3D).get_meta("steed_sp", 0.0))
	s.gal = lerpf(float(s.get("gal", 0.0)), clampf((sp - 8.0) / 8.0, 0.0, 1.0), minf(1.0, dt * 6.0))
	s.trail = lerpf(float(s.trail), sp * 0.4, minf(1.0, dt * 5.0))


static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("wraith_glb")
	if s.dead and not at_end:
		return
	s.dead = true
	cv.rotation.x = 0.0
	cv.rotation.z = 0.0
	_set_near(s, true)
	_play(s, "death", 0.0 if at_end else 0.12, 1.0, 0.0)
	if at_end:
		var ap: AnimationPlayer = s.ap
		ap.seek(ap.get_animation("death").length, true)


## El manto vacío se deshace, sale la sombra de golpe y la espada cae al suelo.
static func _dissolve(cv: Node3D, s: Dictionary, dt: float) -> void:
	s.dead_t = float(s.dead_t) + dt
	var t: float = s.dead_t
	var gone := clampf((t - DISSOLVE_AT) / DISSOLVE_T, 0.0, 1.0)
	for m in s.mats:
		(m as ShaderMaterial).set_shader_parameter("dissolve", gone)
	if t >= DROP_AT and not s.dropped:
		s.dropped = true
		for mi in s.core:
			(mi as MeshInstance3D).visible = false
		for p in s.auras:
			(p as CPUParticles3D).emitting = false
		_drop_sword(cv, s)
		var model := (s.skel as Skeleton3D).get_parent() as Node3D
		var burst := _aura(cv, Vector3(0, 0.45, 0.0), Vector3(0.30, 0.20, 0.30), 60, 0.62, 0.55, 2.2)
		burst.preprocess = 0.0
		burst.one_shot = true
		burst.explosiveness = 0.75
		burst.initial_velocity_min = 0.3
		burst.initial_velocity_max = 1.3
		burst.spread = 40.0
		burst.gravity = Vector3(0, 0.25, 0)
		burst.visible = model.visible
		burst.restart()


static func _drop_sword(cv: Node3D, s: Dictionary) -> void:
	var sword: Node3D = s.sword
	if sword == null or not is_instance_valid(sword) or not cv.is_inside_tree():
		return
	var from := sword.global_transform
	sword.get_parent().remove_child(sword)
	cv.add_child(sword)
	sword.global_transform = from
	var local := sword.transform
	var flat := Vector3(local.basis.y.x, 0.0, local.basis.y.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	var side := flat.cross(Vector3.UP).normalized()
	var rest := Transform3D(Basis(side, flat, side.cross(flat)) * Basis.from_scale(SWORD_SCALE), Vector3(local.origin.x, 0.04, local.origin.z))
	sword.create_tween().tween_property(sword, "transform", rest, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
