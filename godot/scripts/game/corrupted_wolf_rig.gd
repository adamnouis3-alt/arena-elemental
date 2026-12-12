## Lobo corrupto (assets/lobo_corrupto/lobo_corrupto.glb, ~/models/pipeline/wolfc): malla con esqueleto, músculos,
## mechones que se mueven y los mismos diez clips que el lobo (idle, walk, trot, run, turn_left/right, bite, hit,
## howl, death). Reutiliza la marcha y la muerte de wolf_rig.gd (meta "wolf_glb"); aquí solo se monta el modelo y
## la silla de los jinetes.
extends RefCounted

const WolfRig := preload("res://scripts/game/wolf_rig.gd")

const PATH := "res://assets/lobo_corrupto/lobo_corrupto.glb"
const MODEL_SCALE := 1.45 # montura: lomo a metro y medio
## Los clips avanzan 0.851× lo que los del lobo (clips.json) y el modelo es mayor: factor para que no patine
const SPEED_K := 1.2 / (1.45 * 0.851)
const SEAT := Vector3(0.0, 1.08, -0.05) # lomo, en unidades del modelo (mira a +Z)
const SEAT_BONE := "spine2"
const LIFT := 1.6

static var _scene: PackedScene


static func available() -> bool:
	return ResourceLoader.exists(PATH)


static func build(cv: Node3D) -> Node3D:
	if not available():
		return null
	if _scene == null:
		_scene = load(PATH)
	var m := _scene.instantiate() as Node3D
	m.name = "LoboCorruptoGLB"
	m.scale = Vector3.ONE * MODEL_SCALE
	var mats: Array = cv.get("mats")
	var own := {}
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var sm := mi.get_active_material(s) as StandardMaterial3D
			if sm == null:
				continue
			if not own.has(sm):
				var c := sm.duplicate() as StandardMaterial3D
				# el pelaje casi negro se empasta con el sombreado anime: se aclara un poco
				if not String(c.resource_name).begins_with("wolf_eye") and not String(c.resource_name) in ["wolf_bone", "wolf_claw"]:
					c.albedo_color = c.albedo_color * Color(LIFT, LIFT, LIFT)
				own[sm] = c
				# los materiales que brillan (ojos, llagas) se quedan fuera del destello de golpe, que apaga la emisión
				if not c.emission_enabled:
					mats.append(c)
			mi.set_surface_override_material(s, own[sm])
		mi.set_meta("no_outline", true) # los mechones no llevan contorno
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	if ap:
		ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL # animate() la avanza
		for nm in ["idle", "walk", "trot", "run", "turn_left", "turn_right"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		for nm in ["bite", "hit", "howl", "death"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_NONE
		ap.play("idle")
		ap.seek(randf() * 3.0, true)
	var sk := m.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk:
		_saddle(m, sk)
	cv.set_meta("skin", "")
	cv.set_meta("wolf_glb", {"ap": ap, "cur": "idle", "bite": 0.0, "hit": 0.0, "fl": 0.0, "atk": 0.0, "pose": 0,
		"yaw": INF, "turn": 0.0, "dead": false, "k": WolfKind})
	return m


const WolfKind := "lobo_corrupto"


static func animate(cv: Node3D, o: Dictionary, sp: float, t: float, dt: float) -> void:
	WolfRig.animate(cv, o, sp * SPEED_K, t, dt)


## Transformación de `n` respecto a `root` sin necesidad de estar en el árbol.
static func _to_root(n: Node3D, root: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != root:
		if p is Node3D:
			x = (p as Node3D).transform * x
		p = p.get_parent()
	return x


## Manta y silla de cuero sobre el lomo, pegadas al hueso de la columna; también marca dónde se sienta el jinete.
static func _saddle(m: Node3D, sk: Skeleton3D) -> void:
	var bi := sk.find_bone(SEAT_BONE)
	if bi < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "Silla"
	att.bone_name = SEAT_BONE
	sk.add_child(att)
	var rest := sk.get_bone_global_rest(bi)
	var inv := (_to_root(sk, m) * rest).affine_inverse() # del espacio del modelo al del hueso
	var cuero := StandardMaterial3D.new()
	cuero.albedo_color = Color(0.13, 0.075, 0.045)
	cuero.roughness = 0.85
	var manta := StandardMaterial3D.new()
	manta.albedo_color = Color(0.22, 0.03, 0.025)
	manta.roughness = 0.95
	var hierro := StandardMaterial3D.new()
	hierro.albedo_color = Color(0.18, 0.17, 0.16)
	hierro.metallic = 0.7
	hierro.roughness = 0.45
	var add := func(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.set_meta("no_outline", true)
		mi.transform = inv * Transform3D(Basis.from_euler(rot) * Basis.from_scale(sc), pos)
		att.add_child(mi)
	var caja := func(x: float, y: float, z: float) -> BoxMesh:
		var b := BoxMesh.new()
		b.size = Vector3(x, y, z)
		return b
	var top := SEAT.y
	var z := SEAT.z
	var cil := CylinderMesh.new()
	cil.top_radius = 0.1
	cil.bottom_radius = 0.1
	cil.height = 0.34
	cil.radial_segments = 14
	add.call(cil, cuero, Vector3(0, top - 0.075, z), Vector3(PI * 0.5, 0, 0), Vector3(1.75, 1.0, 0.8)) # asiento
	for s in [-1.0, 1.0]:
		add.call(caja.call(0.03, 0.30, 0.36), manta, Vector3(s * 0.215, top - 0.22, z), Vector3(0, 0, s * 0.33)) # faldones
		add.call(caja.call(0.022, 0.28, 0.045), cuero, Vector3(s * 0.285, top - 0.43, z + 0.03), Vector3(0, 0, s * 0.1)) # ación
		add.call(caja.call(0.07, 0.025, 0.09), hierro, Vector3(s * 0.30, top - 0.575, z + 0.04)) # estribo
	add.call(caja.call(0.2, 0.09, 0.05), cuero, Vector3(0, top + 0.005, z + 0.17), Vector3(-0.25, 0, 0)) # pomo
	add.call(caja.call(0.28, 0.11, 0.05), cuero, Vector3(0, top + 0.01, z - 0.17), Vector3(0.3, 0, 0)) # borrén
	m.set_meta("seat", {"sk": sk, "bone": bi, "point": _to_root(sk, m).affine_inverse() * SEAT})
