## Enano guerrero con esqueleto, 14 clips en el sitio, barba con física (dwarf_beard.gd) y el hacha del juego en la mano
## (assets/dwarf_rig/dwarf.glb, ~/models/pipeline/night1/items/dwarf_warrior). El juego conserva el movimiento y las
## colisiones. Misma lógica de clips que orc_rig.gd, sin acarreo de cautivos (anda con su paso normal).
## Lo llevan todos los enanos (guerrero, explorador, arquero, chamán, escudero, rey, mercader y jinete). Sin el GLB,
## creature_visual.gd usa el enano de siempre.
extends RefCounted

const Beard := preload("res://scripts/game/dwarf_beard.gd")
const PATH := "res://assets/dwarf_rig/dwarf.glb"
const SHADER := "res://assets/dwarf_rig/dwarf_beard.gdshader"
const AXE := "res://assets/armas/hacha.glb"
const MODEL_SCALE := 1.28 # el modelo mide 1.35 m
# Velocidades a 1× en unidades del modelo (anim/clips.json).
const WALK_SPEED := 0.683
const JOG_SPEED := 1.71
const RUN_SPEED := 3.21
const TURN_SPEED := deg_to_rad(90.0)
const WINDUP_AT := 0.30 # carga del clip attack (hacha arriba); el tajo llega a 0.46
const GUARD_AT := 0.15
const SWINGS := ["attack", "attack2", "attack3"] # de arriba abajo, de lado, revés
const FIGHT_T := 4.0
const LOOPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard"]
const BEARD_FAR := 28.0 # más lejos la barba va quieta (la física cuesta)
const JAW_OPEN := 0.30 # rad con la boca del todo abierta
const TALK_T := 1.5 # s moviendo la boca cuando grita al verte
# Puño derecho en reposo, en coordenadas de Blender (anim/grip.json): centro, dirección del mango y del filo.
const GRIP_C := Vector3(-0.448, -0.0435, 0.534)
const GRIP_HAFT := Vector3(0.3187, -0.9458, -0.0617)
const GRIP_EDGE := Vector3(-0.4858, -0.1071, -0.8675)
const AXE_SCALE := 0.72
# La luz del juego oscurece el pelo: tono más claro que en el visor.
const BEARD_TINT := Color(0.98, 0.87, 0.76)
const BROW_TINT := Color(1.0, 0.92, 0.86)

static var _scene: PackedScene
static var off := false # permite comprobar la alternativa


static func available() -> bool:
	return not off and ResourceLoader.exists(PATH)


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
	model.name = "DwarfRigGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	for clip in LOOPS:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var hm_mesh := model.find_child("dwarf_helm", true, false) as MeshInstance3D
	if hm_mesh != null:
		hm_mesh.visible = false # lo decide el primer animate, según el id (helm_for)
	var sim: SpringBoneSimulator3D = Beard.setup(model, load(SHADER))
	for hair in model.find_children("dwarf_beard_*", "MeshInstance3D", true, false):
		var hm := (hair as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
		if hm != null:
			hm.set_shader_parameter("tint", BROW_TINT if String(hair.name).contains("brows") else BEARD_TINT)
	var mats: Array = cv.get("mats")
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if nm.contains("mouth") or nm.contains("eyeball") or nm.begins_with("dwarf_beard"):
			mi.set_meta("no_outline", true)
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue # el pelo lleva su propio shader
			var m := source.duplicate() as StandardMaterial3D # propio por enano: el destello no se contagia
			m.set_meta("toon", {"rim_k": 0.08, "spec_k": 0.3 if String(source.resource_name).contains("outfit") else 0.06})
			mi.set_surface_override_material(surface, m)
			mats.append(m)
	var axe := _attach_axe(skel)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("dwarf_glb", {"ap": ap, "sim": sim, "sword": axe, "cur": "idle", "dead": false, "action": 0.0,
		"hold": -1.0, "atk": INF, "hp": INF, "flash": 0.0, "yaw": INF, "turn": 0.0, "swing": 0, "tk": "", "fight": 0.0,
		"skel": skel, "jaw": skel.find_bone("Jaw"), "jawed": false, "talk": 0.0, "mouth": -1.0, "aws": 0, "helm": hm_mesh, "helmed": false,
		"tr": {}, "pend": -1.0, "pend_clip": "", "pend_from": 0.0, "swing_speed": 1.0, "nswing": 0, "hit_n": 0})
	return model


## Barbas (multiplican la textura) y ropa según el oficio: cada enano conserva la suya por su id.
const BEARDS := [Color(1, 1, 1), Color(1.18, 0.68, 0.44), Color(0.42, 0.38, 0.36), Color(1.28, 1.28, 1.3), Color(1.4, 1.2, 0.82)]
const OUTFIT := {"exp": Color(0.8, 1.05, 0.7), "arq": Color(0.72, 1.0, 0.66), "cha": Color(0.8, 0.66, 1.25),
	"rey": Color(1.35, 1.1, 0.62), "mer": Color(0.72, 0.86, 1.3)}


## Casco, barba y color de la ropa, una vez conocido el id.
static func style(cv: Node3D, s: Dictionary, id) -> void:
	var role := String(cv.get("civ_role"))
	var h := String(id).md5_text().left(6).hex_to_int()
	if s.helm != null: # el rey lleva corona y el chamán y el mercader van descubiertos; el escudero siempre con casco
		s.helm.visible = false if role in ["rey", "cha", "mer"] else (role == "esc" or String(cv.get("kind")) == "enano_jinete" or helm_for(id))
	var beard: Color = BEARDS[(h >> 3) % BEARDS.size()]
	if role == "rey" or role == "cha":
		beard = Color(1.5, 1.5, 1.52) # barba blanca
	var model: Node = s.skel.get_parent()
	for hair in cv.find_children("dwarf_beard_*", "MeshInstance3D", true, false):
		var hm := (hair as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
		if hm != null:
			hm.set_shader_parameter("tint", (BROW_TINT if String(hair.name).contains("brows") else BEARD_TINT) * beard)
	var outfit := cv.find_child("dwarf_outfit", true, false) as MeshInstance3D
	if outfit != null and OUTFIT.has(role):
		for i in outfit.mesh.get_surface_count():
			var m := outfit.get_surface_override_material(i) as StandardMaterial3D
			if m != null:
				m.albedo_color = OUTFIT[role]


## Mitad con el casco de cuernos y mitad sin él, según su id (puro: igual en el anfitrión y en los invitados).
static func helm_for(id) -> bool:
	return absi(str(id).hash()) % 2 == 0


static func _gd(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


static func _attach_axe(skel: Skeleton3D) -> Node3D:
	var bone := "Hand.R" if skel.find_bone("Hand.R") >= 0 else "Hand_R"
	if skel.find_bone(bone) < 0 or not ResourceLoader.exists(AXE):
		return null
	var hand := BoneAttachment3D.new()
	hand.name = "Hand_R"
	skel.add_child(hand)
	hand.bone_name = bone
	var axe := (load(AXE) as PackedScene).instantiate() as Node3D
	axe.name = "Sword"
	var y := _gd(GRIP_HAFT).normalized()
	var x := _gd(GRIP_EDGE).normalized()
	var z := x.cross(y).normalized()
	var at_rest := Transform3D(Basis(x, y, z) * Basis.from_scale(Vector3.ONE * AXE_SCALE), _gd(GRIP_C) + y * 0.06 * AXE_SCALE)
	axe.transform = skel.get_bone_global_rest(skel.find_bone(bone)).affine_inverse() * at_rest
	hand.add_child(axe)
	return axe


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


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float, af := 0) -> void:
	var s: Dictionary = cv.get_meta("dwarf_glb")
	var ap: AnimationPlayer = s.ap
	if not s.helmed and o.has("id"):
		s.helmed = true
		style(cv, s, o.id)
	if cv.is_inside_tree():
		var cam := cv.get_viewport().get_camera_3d()
		if cam != null:
			var near := cam.global_position.distance_squared_to(cv.global_position) < BEARD_FAR * BEARD_FAR
			if (s.sim as SpringBoneSimulator3D).active != near:
				(s.sim as SpringBoneSimulator3D).active = near
	if (s.tr as Dictionary).is_empty() and o.has("id"):
		s.tr = load("res://scripts/game/elf_rig.gd").traits(o.id) # cada enano pelea a su manera (ritmo, retardo, tajo preferido, reacción)
	var tr: Dictionary = s.tr if not (s.tr as Dictionary).is_empty() else load("res://scripts/game/elf_rig.gd").traits("?")
	var hp := float(o.get("hp", 1.0))
	var tk := String(o.get("tkv", "")) # víctima de un asesinato sigiloso / ejecución (takedowns.gd)
	if tk != "" and s.tk != tk:
		s.tk = tk
		s.dead = true
		_play(s, "stealth_victim" if tk == "sigilo" else "exec_victim", 0.08, 1.0, 0.0)
	elif hp <= 0.0 and not s.dead:
		die(cv)
	if s.dead:
		ap.advance(dt)
		_mouth(s, dt)
		return
	var aws := int(o.get("aws", 0)) # igual que sfx.gd: grita al pasar a combate
	if aws == 2 and int(s.aws) != 2 and not o.get("tame", false):
		s.talk = TALK_T
	s.aws = aws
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
	var hold := WINDUP_AT if (af & 2) else (GUARD_AT if (af & 1) else -1.0)
	if float(s.pend) >= 0.0:
		s.pend = float(s.pend) - dt
		if float(s.pend) < 0.0:
			_play(s, s.pend_clip, 0.08, float(s.swing_speed), float(s.pend_from))
			s.action = (ap.get_animation(s.cur).length - float(s.pend_from)) / maxf(0.1, float(s.swing_speed))
			s.hold = -1.0
	if swing:
		var n := int(s.nswing)
		s.nswing = n + 1
		var pick: int = (tr.order as Array)[n % 3]
		if float(tr.mix) > 0.0 and float(absi(("%s%d" % [o.get("id", ""), n]).hash()) % 997) / 997.0 < float(tr.mix):
			pick = absi(("%s_%d" % [o.get("id", ""), n]).hash()) % 3
		var clip: String = SWINGS[pick] if float(s.hold) < WINDUP_AT - 0.01 else "attack"
		var from := WINDUP_AT if clip == "attack" and float(s.hold) >= WINDUP_AT - 0.01 else 0.0
		s.swing = int(s.swing) + 1
		s.swing_speed = float(tr.tempo) * (1.0 + 0.1 * sin(float(n) * 2.3))
		s.pend_clip = clip
		s.pend_from = from
		s.pend = maxf(0.0001, float(tr.lag) if from == 0.0 and float(s.hold) < 0.0 else 0.0)
		s.action = float(tr.lag) + 0.2
		s.hold = -1.0
	elif hold == GUARD_AT:
		_play(s, "guard", 0.15, 1.0)
		s.hold = hold
		s.action = 0.0
	elif hold >= 0.0:
		# carga del duelo: el clip attack congelado en su punto
		_play(s, "attack", 0.12, 0.0, hold if s.cur != "attack" or absf(float(s.hold) - hold) > 0.01 else -1.0)
		if absf(ap.current_animation_position - hold) > 0.01:
			ap.seek(move_toward(ap.current_animation_position, hold, dt * 1.5), true)
		s.hold = hold
		s.action = 0.0
	elif hit:
		s.hit_n = int(s.hit_n) + 1
		var shrug := float(tr.tough) > 0.72 and absi(("%s%d" % [o.get("id", ""), int(s.hit_n)]).hash()) % 3 != 0
		if not shrug:
			_play(s, "hit", 0.06, 1.0 / float(tr.stagger), 0.0)
			s.action = ap.get_animation("hit").length * float(tr.stagger)
	elif float(s.action) <= 0.0:
		var sc := absf(cv.scale.x)
		var g := gait_for(sp, sc)
		if g != "idle":
			var base: float = {"walk": WALK_SPEED, "jog": JOG_SPEED, "run": RUN_SPEED}[g]
			_play(s, g, 0.22, sp / (maxf(0.01, sc) * MODEL_SCALE * base) * float(tr.gait))
		elif absf(float(s.turn)) > 0.35:
			_play(s, "turn_l" if float(s.turn) > 0.0 else "turn_r", 0.2, clampf(absf(float(s.turn)) / TURN_SPEED, 0.5, 2.0))
		elif float(o.get("angry", 0.0)) > 0.0 or float(s.fight) > 0.0:
			_play(s, "guard", 0.25, 1.0)
		else:
			_play(s, "idle", 0.25, 1.0)
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.yaw = yaw
	ap.advance(dt)
	if s.has("bow"):
		load("res://scripts/game/orc_bow.gd").pose(cv, o, dt)
	_mouth(s, dt)


## Boca: `mouth` (0..1) la fija quien tenga el volumen de la voz; si no, `talk` la mueve un rato al dar el grito.
static func _mouth(s: Dictionary, dt: float) -> void:
	var j: int = s.jaw
	if j < 0:
		return
	var open := float(s.mouth)
	if open < 0.0 and float(s.talk) > 0.0:
		s.talk = float(s.talk) - dt
		open = clampf(0.45 + 0.4 * sin(float(s.talk) * 23.0) + 0.2 * sin(float(s.talk) * 9.0), 0.0, 1.0)
	if open >= 0.0 or s.jawed:
		var sk: Skeleton3D = s.skel
		var rest := sk.get_bone_rest(j).basis.get_rotation_quaternion()
		var axis := sk.get_bone_global_rest(j).basis.orthonormalized().inverse() * Vector3.RIGHT # el eje de lado a lado, en el hueso
		sk.set_bone_pose_rotation(j, rest * Quaternion(axis.normalized(), maxf(0.0, open) * JAW_OPEN))
		s.jawed = open >= 0.0


static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("dwarf_glb")
	if s.dead and not at_end:
		return
	s.dead = true
	cv.rotation.x = 0.0
	cv.rotation.z = 0.0
	if String(s.tk) != "":
		return
	_play(s, "death", 0.0 if at_end else 0.12, 1.0, 0.0)
	if at_end:
		(s.ap as AnimationPlayer).seek((s.ap as AnimationPlayer).get_animation("death").length, true)
