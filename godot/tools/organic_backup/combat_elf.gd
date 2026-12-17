## Poses de esgrima con espada en la mano derecha e IK de brazos y piernas.
extends Node3D

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const ElfRun := preload("res://scripts/game/elf_run.gd")
const ElfWalk := preload("res://scripts/game/elf_walk.gd")
const ElfJoints := preload("res://scripts/game/elf_joints.gd")
const ElfFeet := preload("res://scripts/game/elf_feet.gd")
const Stance := preload("res://scripts/game/elf_stance.gd")
var grip_frame := Transform3D.IDENTITY
var ready_sword := Transform3D.IDENTITY
var guard_swords: Array[Transform3D] = []
var guard_pose := Vector3.ZERO
const GUARD_POSES := [Vector3.ZERO, Vector3(.09, .012, -.018), Vector3(-.12, -.061, .031)]
var foot_bases := {}
var skeleton: Skeleton3D
var sword := Node3D.new()
var feet := {}
var base: Array[Transform3D] = []
var arm_reference := {}
var grip_error := 0.0

const GAITS := ["stride", "jog", "run", "sprint_all"]
const GAIT_PERIODS := [.73, .67, .57, .51]
const GAIT_BODY := ["Hips", "Spine", "Chest", "Neck", "Head", "UpperArm.L", "Forearm.L"]
# Fracción de apoyo, altura de paso y ancho entre los tobillos en cada régimen.
const GAIT_PROFILES := [Vector3(.62, .095, .25), Vector3(.31, .23, .20),
	Vector3(.23, .32, .19), Vector3(.17, .41, .18)]
# Cadencia, elevación del pie y duración del apoyo para las variantes del visor.
const GAIT_VARIANTS := [Vector3(1.0, 1.0, 0), Vector3(.84, .83, .06), Vector3(1.13, 1.16, -.045)]
var gait_variants := Vector3i.ZERO
var gait_clips: Array[Animation] = []
var gait_tracks: Array[Dictionary] = []
var gait_phase := 0.0
var gait_body_phase := 0.0
var gait_weight := 0.0
var gait_speed := 0.0
var gait_heading := 0.0
var gait_reverse := 1.0
var gait_travel := Vector3.BACK
var gait_stride := .95
var gait_dt := 0.0
var foot_plant := ElfFeet.new()
var lean_state := {}
var gait_lean := Vector2.ZERO
## Conductor: el esqueleto del elfo armado (mismos huesos, mismo reposo) reproduce sus clips reales y su pose se copia al desnudo.
var driver_ap: AnimationPlayer
var driver_skel: Skeleton3D
var driver_clip := ""
var clip_pairs: Array = [] # [hueso del desnudo, hueso del conductor, 0 resto del cuerpo | 1 pierna | 2 brazo de la espada]
## Cuánto del clip se copia en las clavículas: el clip las retrae para las hombreras del armado y echaría los hombros atrás.
var shoulder_k := .45
var jog_amp := 1.0 # amplitud de la zancada del trote (1 = la del clip): pasos más cortos y sutiles
## Máquina de estados: "mov" (los clips mandan: piernas, torso, brazos) y "cmb" (guardia o tajo: el IK manda en torso y brazo
## de la espada, y las piernas siguen el clip si te mueves). combat_w es el fundido suave entre los dos, sin saltos.
var state := "mov"
var combat_w := 0.0
var foot_w := 0.0 # cuánto manda el juego de pies de combate (pies al frente y sin cruzarse): en guardia y siempre que no manda el clip (de lado, de espaldas)
## Juego de pies en guardia: apoyo largo, pies casi a ras de suelo y base ancha (arrastrar los pies), con pasos más cortos y cadera baja.
const COMBAT_PROFILE := Vector3(.58, .09, .26)
const COMBAT_STRIDE := .75 # fracción de la zancada normal
const COMBAT_CROUCH := .04 # cuánto baja la cadera (m) al moverse en guardia
const COMBAT_FOOT_Z := .09 # el pie derecho (el de la espada) adelantado y el izquierdo atrasado, como en esgrima
const COMBAT_SPLIT_X := .07 # reparto delante/detrás de los pies según el sentido: lateral
const COMBAT_SPLIT_Z := .04 # y adelante/atrás
const COMBAT_MIN_SIDE := .09 # m: separación mínima de cada pie al eje del cuerpo
## Pasos de combate de Mixamo (horneados al esqueleto del elfo con bake_glb.py; no están en el repo por la licencia).
## Cada clip trae su .json (x = m/s hacia la izquierda, z = m/s hacia delante, style "1h" una mano / "2h" dos manos): se detectan solos.
const MX_DIR := "/home/yss/models/pipeline/mixamo_footwork/glb/"
const MX_BONES := ["Hips", "Thigh.L", "Shin.L", "Foot.L", "Toes.L", "Thigh.R", "Shin.R", "Foot.R", "Toes.R"]
const MX_HIPS_ROT := .55 # cuánto de la rotación de la cadera del clip se acepta (el resto lo pone la guardia)
var mx := {} # tag -> {anim, len, rot: {hueso: pista}, pos: pista de Hips, dir: Vector2, nat: m/s, run: bool, style: String}
var mx_ok := false
var mx_style := "1h" # "1h" una mano · "2h" dos manos (T cambia)
var mx_w := 0.0
var mx_phase := 0.0
var mx_dir := Vector2.ZERO
var mx_weights := {}
const COMBAT_IN := 7.0 # velocidad del fundido al entrar en combate (1/s)
const COMBAT_OUT := 3.0 # y al salir: más lento, para que el cuerpo no salte al acabar el tajo
const BODY_IN_COMBAT := .2 # cuánto clip del torso se conserva en combate
var arm_still := 1.0 # al trotar y correr el brazo de la espada solo sigue este tanto del clip (casi quieto)
var arm_clip := 0.0 # cuánto sigue el brazo de la espada al clip (si no, IK hacia la guardia o el tajo)
var flip_w := 0.0 # empuñadura invertida (hoja atrás) al trotar y correr, como el elfo armado
const CLIP_NATURAL := {"stride": ElfJoints.WALK, "jog": ElfRun.JOG, "run": ElfRun.RUN, "sprint_all": ElfRun.SPRINT}
const CLIP_RATE := {"stride": Vector2(.35, 2.3), "jog": Vector2(.6, 1.4), "run": Vector2(.75, 1.4), "sprint_all": Vector2(.7, 1.3)}

func build() -> void:
	var model = load("res://tools/combat_assets/elf_body.glb").instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	# Copia el primer fotograma de la guardia del modelo que usa el juego.
	var game_model := (load(ElfSkin.PATH) as PackedScene).instantiate() as Node3D
	game_model.hide()
	add_child(game_model)
	var game_skeleton := game_model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var game_player := game_model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	game_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	game_player.play("guard")
	game_player.seek(0.0, true)
	for i in skeleton.get_bone_count():
		var source := game_skeleton.find_bone(skeleton.get_bone_name(i))
		if source >= 0:
			skeleton.set_bone_pose(i, game_skeleton.get_bone_pose(source))
		base.append(skeleton.get_bone_pose(i))
	# Las mismas animaciones de articulación que muestra anim_viewer.gd.
	ElfWalk.noble(game_player, game_skeleton)
	ElfRun.apply(game_player, game_skeleton)
	ElfJoints.player(game_player, game_skeleton)
	_load_gait_tracks(game_player)
	driver_ap = game_player
	driver_skel = game_skeleton
	_make_clip_pairs()
	_load_mixamo()
	_load_attacks()
	for bone_name in ["UpperArm.R", "Forearm.R", "Hand.R", "ElbowHelp.R", "UpperArmTwist.R", "ForearmTwist.R"]:
		arm_reference[bone_name] = skeleton.get_bone_global_pose(skeleton.find_bone(bone_name))
	for side in ["L", "R"]:
		var foot := skeleton.get_bone_global_pose(skeleton.find_bone("Foot." + side))
		feet[side] = foot.origin
		foot_bases[side] = foot.basis
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("b99b87")
	skin.roughness = 0.8
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = skin
	# Marco calibrado del puño usado por la espada del juego.
	var axis := ElfSkin.GRIP_AXIS.normalized()
	var knuckle := (ElfSkin.GRIP_KNUCKLE - axis * ElfSkin.GRIP_KNUCKLE.dot(axis)).normalized()
	# Media vuelta sobre el mango para presentar el lado curvo de la hoja.
	var grip_basis := Basis(-knuckle, -axis.cross(knuckle), axis)
	grip_frame = Transform3D(grip_basis, ElfSkin.GRIP_C)
	ready_sword = skeleton.get_bone_global_pose(skeleton.find_bone("Hand.R")) * grip_frame
	# Mango al lado derecho, con la hoja elevada y adelantada para iniciar el ataque.
	var ready_axis := Vector3(-.32, .55, .77).normalized()
	var raise_blade := Basis(Quaternion(ready_sword.basis.z.normalized(), ready_axis))
	ready_sword.basis = (raise_blade * ready_sword.basis).orthonormalized()
	ready_sword.origin = Vector3(-.45, 1.21, .22)
	guard_swords = [ready_sword,
		Transform3D(Basis(Vector3.RIGHT, -.23) * ready_sword.basis, Vector3(-.39, 1.48, .18)),
		Transform3D(Basis(Vector3.RIGHT, .66) * ready_sword.basis, Vector3(-.43, 1.04, .29))]
	add_child(sword)
	elvish = load("res://assets/elf_hero/espada_cisne.glb").instantiate()
	sword.add_child(elvish)
	# Misma orientación y escala del arma usada por el elfo del juego.
	var alignment := Basis(Vector3(-0.9689, -0.0497, 0.1925), Vector3(0.1864, -0.5369, 0.8183), Vector3(0.0627, 0.8286, 0.5417)).orthonormalized() * 0.6
	var reference_point := Vector3(0.016, -0.001, -0.165)
	# Centro del tramo estrecho del mango, entre la guarda y el pomo, medido en la malla.
	var handle_center := alignment * reference_point + Vector3(-.004, -.003, -.063)
	elvish_base = Transform3D(alignment, -handle_center)
	elvish.transform = elvish_base
	for mesh in elvish.find_children("*", "GeometryInstance3D", true, false):
		var material = mesh.get_active_material(0)
		if material is BaseMaterial3D:
			material = material.duplicate()
			material.metallic = 0.55
			mesh.material_override = material

func _load_gait_tracks(player: AnimationPlayer) -> void:
	for name_ in GAITS:
		var clip := player.get_animation(name_)
		gait_clips.append(clip)
		var tracks := {}
		for track in clip.get_track_count():
			if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var path := clip.track_get_path(track)
			if path.get_subname_count() == 0:
				continue
			var bone_name := String(path.get_subname(0))
			if bone_name in GAIT_BODY:
				tracks[skeleton.find_bone(bone_name)] = track
		gait_tracks.append(tracks)

func _load_mixamo() -> void:
	var da := DirAccess.open(MX_DIR)
	if da == null:
		return
	for f in da.get_files():
		if not f.ends_with(".glb"):
			continue
		var tag := f.get_basename()
		var meta = JSON.parse_string(FileAccess.get_file_as_string(MX_DIR + tag + ".json"))
		if typeof(meta) != TYPE_DICTIONARY:
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(MX_DIR + f, st) != OK:
			continue
		var m := doc.generate_scene(st)
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		if not ap.has_animation(tag):
			m.free()
			continue
		var an := ap.get_animation(tag).duplicate() as Animation
		var d := {"anim": an, "len": an.length, "rot": {}, "pos": -1}
		for i in an.get_track_count():
			var b := String(an.track_get_path(i)).get_slice(":", 1)
			if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and b in MX_BONES:
				d.rot[b] = i
			elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and b == "Hips":
				d.pos = i
		var v := Vector2(float(meta.x), float(meta.z))
		d.dir = v.normalized()
		d.nat = maxf(v.length(), .3)
		d.run = d.nat > 2.5
		d.style = String(meta.style)
		mx[tag] = d
		m.free()
	mx_ok = mx.size() > 0

## ---- Arco: tecla B. Clic mantenido tensa, soltar dispara. La izquierda sujeta el arco, la derecha lleva la cuerda a la mejilla.
var bow_mode := false
var bow_draw := 0.0 # 0 en reposo · 1 tensado
var bow_held := false
var bow_node: Node3D
var bow_string: MeshInstance3D
var bow_arrow: Node3D
var arrows: Array = []
const BOW_GRIP := Vector3(.16, 1.36, .52)
const BOW_HALF := .58
const BOW_BEND := .13

func _tube(points: PackedVector3Array, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var rings: Array = []
	for i in points.size():
		var t := (points[min(i + 1, points.size() - 1)] - points[max(i - 1, 0)]).normalized()
		var u := t.cross(Vector3.RIGHT if absf(t.x) < .9 else Vector3.UP).normalized()
		var v := t.cross(u)
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(points[i] + (u * cos(a) + v * sin(a)) * r)
		rings.append(ring)
	for i in points.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			st.add_vertex(rings[i][k]); st.add_vertex(rings[i + 1][k]); st.add_vertex(rings[i][k2])
			st.add_vertex(rings[i][k2]); st.add_vertex(rings[i + 1][k]); st.add_vertex(rings[i + 1][k2])
	st.generate_normals()
	return st.commit()

func _make_bow() -> void:
	bow_node = Node3D.new()
	add_child(bow_node)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(.36, .22, .1)
	wood.roughness = .7
	var limb := PackedVector3Array()
	for i in 17:
		var u := float(i) / 16.0 * 2.0 - 1.0
		limb.append(Vector3(0, u * BOW_HALF, -BOW_BEND * u * u)) # los extremos se curvan hacia el arquero
	var bm := MeshInstance3D.new()
	bm.mesh = _tube(limb, .014)
	bm.material_override = wood
	bow_node.add_child(bm)
	var grip := MeshInstance3D.new()
	grip.mesh = _tube(PackedVector3Array([Vector3(0, -.07, 0), Vector3(0, .07, 0)]), .02)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(.12, .07, .04)
	grip.material_override = leather
	bow_node.add_child(grip)
	bow_string = MeshInstance3D.new()
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(.9, .88, .8)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bow_string.material_override = sm
	bow_node.add_child(bow_string)
	bow_arrow = Node3D.new()
	var shaft := MeshInstance3D.new()
	shaft.mesh = _tube(PackedVector3Array([Vector3(0, 0, -.35), Vector3(0, 0, .35)]), .006)
	shaft.material_override = wood
	bow_arrow.add_child(shaft)
	var tip := MeshInstance3D.new()
	tip.mesh = _tube(PackedVector3Array([Vector3(0, 0, .35), Vector3(0, 0, .42)]), .012)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(.6, .62, .66)
	steel.metallic = .8
	tip.material_override = steel
	bow_arrow.add_child(tip)
	bow_node.add_child(bow_arrow)
	bow_node.visible = false

func toggle_bow() -> void:
	bow_mode = not bow_mode
	if bow_mode and bow_node == null:
		_make_bow()
	if bow_node != null:
		bow_node.visible = bow_mode
	bow_held = false
	bow_draw = 0.0

func bow_release() -> void:
	if not bow_mode or not bow_held:
		return
	bow_held = false
	if bow_draw < .25:
		return
	var a := Node3D.new()
	for c in bow_arrow.get_children():
		a.add_child(c.duplicate())
	get_parent().add_child(a)
	a.global_transform = bow_arrow.global_transform
	a.set_meta("v", bow_arrow.global_transform.basis.z.normalized() * (14.0 + 26.0 * bow_draw))
	a.set_meta("age", 0.0)
	arrows.append(a)
	bow_draw = 0.0

func _process(dt: float) -> void:
	for a in arrows.duplicate():
		var v: Vector3 = a.get_meta("v") - Vector3(0, 9.0 * dt, 0)
		a.set_meta("v", v)
		a.global_position += v * dt
		if v.length() > .1:
			a.look_at(a.global_position + v, Vector3.UP)
		a.set_meta("age", float(a.get_meta("age")) + dt)
		if float(a.get_meta("age")) > 3.0 or a.global_position.y < 0.0:
			arrows.erase(a)
			if float(a.get_meta("age")) > 3.0 or a.global_position.y < -.2:
				a.queue_free()
			else:
				get_tree().create_timer(2.0).timeout.connect(a.queue_free)

func _bow_pose() -> void:
	if not bow_mode or bow_node == null:
		return
	sword.visible = false
	bow_draw = move_toward(bow_draw, 1.0 if bow_held else 0.0, gait_dt * (1.6 if bow_held else 6.0))
	var sh_l := skeleton.get_bone_global_pose(skeleton.find_bone("UpperArm.L")).origin
	var sh_r := skeleton.get_bone_global_pose(skeleton.find_bone("UpperArm.R")).origin
	var grip := BOW_GRIP + Vector3(0, -.03 * bow_draw, 0)
	# Torso algo de lado, como el arquero: el hombro del arco adelante.
	_turn("Chest", Vector3(0, .22 * bow_draw + .1, 0))
	_turn("Spine", Vector3(0, .12 * bow_draw, 0))
	bow_node.transform = Transform3D(Basis.IDENTITY, grip)
	var nock := grip + Vector3(0, 0, -.06 - .52 * bow_draw)
	var anchor_hand := nock + Vector3(-.0, 0, 0)
	_limb("UpperArm.L", "Forearm.L", "Hand.L", grip, sh_l + Vector3(.4, -.2, .05))
	_limb("UpperArm.R", "Forearm.R", "Hand.R", anchor_hand, sh_r + Vector3(-.3, -.35, -.2))
	var pts := PackedVector3Array([Vector3(0, BOW_HALF, -BOW_BEND), (bow_node.transform.affine_inverse() * nock), Vector3(0, -BOW_HALF, -BOW_BEND)])
	bow_string.mesh = _tube(pts, .003)
	bow_arrow.visible = bow_draw > .02 or bow_held
	bow_arrow.transform = Transform3D(Basis.IDENTITY, (bow_node.transform.affine_inverse() * nock) + Vector3(0, 0, .30))

const TWO_HAND_K := 1.5
func toggle_two_hand() -> void:
	two_hand = not two_hand
	var k := TWO_HAND_K if two_hand else 1.0
	elvish.transform = Transform3D(elvish_base.basis * k, elvish_base.origin * k)

## La mano izquierda agarra el pomo de la espada de dos manos.
func _left_grip() -> void:
	var target := sword.transform * Vector3(0, 0, -.15)
	var shoulder := skeleton.get_bone_global_pose(skeleton.find_bone("UpperArm.L")).origin
	_limb("UpperArm.L", "Forearm.L", "Hand.L", target, shoulder + Vector3(.25, -.45, .05))
	var hand := skeleton.find_bone("Hand.L")
	var parent := skeleton.get_bone_parent(hand)
	var want := Basis(Quaternion(skeleton.get_bone_global_pose(hand).basis.y.normalized(), sword.transform.basis.z.normalized())) * skeleton.get_bone_global_pose(hand).basis
	skeleton.set_bone_pose_rotation(hand, (skeleton.get_bone_global_pose(parent).basis.inverse() * want.orthonormalized()).get_rotation_quaternion())

func toggle_unarmed() -> void:
	unarmed = not unarmed

func toggle_mx_style() -> void:
	mx_style = "2h" if mx_style == "1h" else "1h"

## Pesos por clip: parecido de sentido con el movimiento, andar o correr según la velocidad, y el estilo elegido
## (si el estilo no tiene clip para ese sentido, vale el del otro).
func _mx_update(local_velocity: Vector3, speed: float, dt: float) -> void:
	if not mx_ok:
		return
	if speed > .08:
		mx_dir = mx_dir.lerp(Vector2(local_velocity.x, local_velocity.z).normalized(), 1.0 - exp(-14.0 * dt))
	var u := mx_dir.normalized() if mx_dir.length() > .01 else Vector2(0, 1)
	var run := smoothstep(1.7, 2.7, gait_speed)
	var want := {}
	var sum := 0.0
	for tag in mx:
		var d: Dictionary = mx[tag]
		var w := pow(maxf(0.0, (d.dir as Vector2).dot(u)), 1.6) * (run if d.run else 1.0 - run)
		if String(d.style) != mx_style:
			# el otro estilo solo entra si el actual no cubre ese sentido y velocidad
			var covered := false
			for t2 in mx:
				var e: Dictionary = mx[t2]
				if String(e.style) == mx_style and bool(e.run) == bool(d.run) and (e.dir as Vector2).dot(d.dir) > .7:
					covered = true
			w = 0.0 if covered else w * .999
		want[tag] = w
		sum += w
	if sum < .0001: # velocidad de correr sin clip de correr en ese sentido: vale el de andar
		for tag in mx:
			var d2: Dictionary = mx[tag]
			want[tag] = pow(maxf(0.0, (d2.dir as Vector2).dot(u)), 1.6) * (1.0 if not d2.run else 0.0)
			sum += want[tag]
	var rate := 0.0
	for k in want:
		want[k] = want[k] / maxf(sum, .0001)
		mx_weights[k] = move_toward(float(mx_weights.get(k, 0.0)), want[k], dt * 7.0)
		rate += float(mx_weights[k]) * float(mx[k].nat)
	mx_phase = fposmod(mx_phase + dt * clampf(speed / maxf(rate, .4), .4, 1.7) / 1.25, 1.0)

func _apply_mixamo(w: float) -> void:
	if w <= .001:
		return
	var total := 0.0
	for k in mx_weights:
		total += float(mx_weights[k])
	if total <= .001:
		return
	for b in MX_BONES:
		var bi := skeleton.find_bone(b)
		var q := Quaternion.IDENTITY
		var pos := Vector3.ZERO
		var acc := 0.0
		for k in mx:
			var wk: float = float(mx_weights.get(k, 0.0)) / total
			if wk <= .001:
				continue
			var d: Dictionary = mx[k]
			var t: float = mx_phase * float(d.len)
			if d.rot.has(b):
				var qk: Quaternion = (d.anim as Animation).rotation_track_interpolate(int(d.rot[b]), t)
				acc += wk
				q = qk if acc <= wk + .0001 else q.slerp(qk, wk / acc)
			if b == "Hips" and int(d.pos) >= 0:
				pos += (d.anim as Animation).position_track_interpolate(int(d.pos), t) * wk
		var ww := w * (MX_HIPS_ROT if b == "Hips" else 1.0)
		skeleton.set_bone_pose_rotation(bi, skeleton.get_bone_pose_rotation(bi).slerp(q, ww))
		if b == "Hips":
			skeleton.set_bone_pose_position(bi, skeleton.get_bone_pose_position(bi).lerp(pos, w))

## Qué huesos copia del conductor: piernas (1), brazo de la espada (2, sin dedos: siguen cerrados sobre el mango) y el resto (0).
func _make_clip_pairs() -> void:
	var sword_arm := skeleton.find_bone("Shoulder.R")
	var sword_hand := skeleton.find_bone("Hand.R")
	for i in skeleton.get_bone_count():
		var j := driver_skel.find_bone(skeleton.get_bone_name(i))
		if j < 0:
			continue
		var leg := false
		var arm_r := false
		var finger := false
		var a := i
		while a >= 0:
			if skeleton.get_bone_name(a).begins_with("Thigh."):
				leg = true
			if a == sword_arm:
				arm_r = true
			if a != i and a == sword_hand:
				finger = true
			a = skeleton.get_bone_parent(a)
		if finger:
			continue
		clip_pairs.append([i, j, 1 if leg else (2 if arm_r else 0)])

## Cuánto manda el clip real: hacia delante, todo; de lado o de espaldas sigue el IK antiguo.
func _clip_weight() -> float:
	if driver_ap == null:
		return 0.0
	return (1.0 - smoothstep(.3, .9, absf(gait_heading))) * smoothstep(-.2, .6, gait_reverse)

## Mismas reglas que elf_skin.gd: clip por velocidad de suelo y velocidad de reproducción proporcional.
func _drive_clip(speed: float, dt: float) -> void:
	if driver_ap == null or gait_weight < .001 or speed < .05:
		return
	var k := gait_speed / ElfSkin.SCALE
	var want := "stride" if k < ElfSkin.WALK_TO else ("jog" if k < ElfSkin.RUN_FROM else ("run" if k < ElfSkin.SPRINT_FROM else "sprint_all"))
	if want != driver_clip:
		driver_ap.play(want, .2)
		driver_clip = want
	var lim: Vector2 = CLIP_RATE[want]
	driver_ap.speed_scale = clampf(k / float(CLIP_NATURAL[want]), lim.x, lim.y)
	driver_ap.advance(dt)

func _apply_clip(w_legs: float, w_body: float) -> void:
	var hips := skeleton.find_bone("Hips")
	for pr in clip_pairs:
		var i: int = pr[0]
		var j: int = pr[1]
		if int(pr[2]) == 2:
			continue
		var w := w_legs if int(pr[2]) == 1 else w_body
		if skeleton.get_bone_name(i).begins_with("Shoulder."):
			w *= shoulder_k
		if w <= .001:
			continue
		var tq := driver_skel.get_bone_pose_rotation(j)
		if driver_clip == "jog" and int(pr[2]) == 1:
			tq = skeleton.get_bone_rest(i).basis.get_rotation_quaternion().slerp(tq, jog_amp)
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(tq, w))
		if i == hips:
			skeleton.set_bone_pose_position(i, skeleton.get_bone_pose_position(i).lerp(driver_skel.get_bone_pose_position(j), w))

## Mezcla el brazo derecho con el clip y agarra la espada a la mano, como hace el elfo armado.
func _blend_arm() -> void:
	if arm_clip <= .001 or driver_ap == null:
		return
	for pr in clip_pairs:
		if int(pr[2]) != 2:
			continue
		var i: int = pr[0]
		var wa := arm_clip * (shoulder_k if skeleton.get_bone_name(i).begins_with("Shoulder.") else 1.0)
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(driver_skel.get_bone_pose_rotation(int(pr[1])), wa))
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("Hand.R"))
	# La espada va siempre en la mano (así no se despega mientras el brazo pasa del IK al clip); la empuñadura se invierte con el clip.
	sword.transform = hand * Stance.flip(grip_frame, flip_w * smoothstep(0.0, .35, arm_clip))

## Pega el pie más bajo al suelo: los clips de Mixamo traen su propia altura de cadera y, al pasar de correr a guardia, el cuerpo flotaba.
var elvish: Node3D
var elvish_base := Transform3D.IDENTITY
var two_hand := false # espada de dos manos: hoja más larga y la mano izquierda agarra el pomo
var unarmed := false # sin arma: el brazo sigue los clips de andar/correr y no hay guardia ni golpes
var ground_off := 0.0
func _ground_fix(strength: float) -> void:
	if strength <= .001:
		ground_off = move_toward(ground_off, 0.0, gait_dt * .5)
		return
	var rest_y: float = (feet["L"] as Vector3).y
	var low := minf(skeleton.get_bone_global_pose(skeleton.find_bone("Foot.L")).origin.y, skeleton.get_bone_global_pose(skeleton.find_bone("Foot.R")).origin.y)
	var err := clampf(low - rest_y, -.06, .30)
	ground_off = lerpf(ground_off, err, 1.0 - exp(-12.0 * maxf(gait_dt, .001)))
	var hip := skeleton.find_bone("Hips")
	skeleton.set_bone_pose_position(hip, skeleton.get_bone_pose_position(hip) - Vector3(0, ground_off * strength, 0))

func _gait_mix() -> float:
	return smoothstep(2.4, 3.45, gait_speed) + smoothstep(3.75, 4.95, gait_speed) + smoothstep(5.1, 6.2, gait_speed)

func _gait_style(index: int) -> Vector3:
	return GAIT_VARIANTS[gait_variants[mini(index, 2)]]

func update_gait(local_velocity: Vector3, dt: float, turn_rate := 0.0) -> void:
	var speed := local_velocity.length()
	gait_dt = dt
	gait_speed = lerpf(gait_speed, speed, 1.0 - exp(-10.0 * dt))
	gait_weight = move_toward(gait_weight, smoothstep(.07, .78, gait_speed), dt * 7.0)
	gait_lean = ElfRun.lean(lean_state, speed, turn_rate, dt, true)
	if speed > .08:
		gait_travel = gait_travel.lerp(local_velocity.normalized(), 1.0 - exp(-15.0 * dt))
		var backward := local_velocity.z < -.08
		gait_reverse = lerpf(gait_reverse, -1.0 if backward else 1.0, 1.0 - exp(-12.0 * dt))
		var direction := -local_velocity if backward else local_velocity
		var heading := clampf(atan2(direction.x, direction.z), -1.25, 1.25)
		gait_heading = lerp_angle(gait_heading, heading, 1.0 - exp(-12.0 * dt))
	var mix_ := _gait_mix()
	var slow := mini(2, int(mix_))
	var fast := slow + 1
	var style := _gait_style(slow).lerp(_gait_style(fast), mix_ - slow)
	var period := lerpf(GAIT_PERIODS[slow], GAIT_PERIODS[fast], mix_ - slow) * style.x
	gait_stride = maxf(.32, gait_speed * period) * lerpf(1.0, COMBAT_STRIDE, foot_w)
	var advance := speed * dt / gait_stride
	gait_phase = fposmod(gait_phase + advance, 1.0)
	gait_body_phase = fposmod(gait_body_phase + advance * gait_reverse, 1.0)
	_drive_clip(speed, dt)
	_mx_update(local_velocity, speed, dt)

func _gait_rotation(clip_index: int, bone: int, time: float) -> Quaternion:
	var track: int = gait_tracks[clip_index].get(bone, -1)
	if track < 0:
		return skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var clip := gait_clips[clip_index]
	return clip.rotation_track_interpolate(track, time * clip.length)

func _animate_gait(upper_weight: float) -> void:
	var mix_ := _gait_mix()
	var slow := mini(2, int(mix_))
	var fast := slow + 1
	var weight := mix_ - float(slow)
	for name_ in GAIT_BODY:
		var bone := skeleton.find_bone(name_)
		var a := _gait_rotation(slow, bone, gait_body_phase)
		var b := _gait_rotation(fast, bone, gait_body_phase)
		var anchor_a := _gait_rotation(slow, bone, 0.0)
		var anchor_b := _gait_rotation(fast, bone, 0.0)
		var delta := (anchor_a.inverse() * a).slerp(anchor_b.inverse() * b, weight)
		var current := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, current * Quaternion.IDENTITY.slerp(delta, upper_weight))
	var style := _gait_style(slow).lerp(_gait_style(fast), weight)
	var profile: Vector3 = GAIT_PROFILES[slow].lerp(GAIT_PROFILES[fast], weight)
	profile.x = clampf(profile.x + style.z, .14, .72)
	profile.y *= style.y
	profile = profile.lerp(COMBAT_PROFILE, foot_w)
	_solve_gait_legs(profile)

func _solve_gait_legs(profile: Vector3) -> void:
	var travel := gait_travel.normalized()
	# En guardia los pies siguen mirando al frente y se desplazan en la dirección real (sin girar hacia ella): así no se cruzan.
	var sole_yaw := gait_heading * gait_weight * (1.0 - foot_w)
	var foot_turn := Basis(Vector3.UP, sole_yaw)
	for i in 2:
		var side := "L" if i == 0 else "R"
		var phase := fposmod(gait_phase + .5 * i, 1.0)
		var progress := clampf((phase - profile.x) / (1.0 - profile.x), 0.0, 1.0)
		var half_step := gait_stride * profile.x * .5
		# Durante el apoyo, el pie retrocede lo mismo que avanza el cuerpo.
		var reach := half_step - phase * gait_stride
		if phase > profile.x:
			var carry := -minf(.16, gait_stride * (1.0 - profile.x) / 3.0)
			reach = bezier_interpolate(-half_step, -half_step + carry, half_step - carry, half_step, progress)
		var lift := profile.y * pow(sin(pow(progress, .81) * PI), 2.0)
		var foot := skeleton.find_bone("Foot." + side)
		var ankle_rest := skeleton.get_bone_global_rest(foot)
		var center := foot_turn * Vector3(profile.z * (.5 if i == 0 else -.5), ankle_rest.origin.y, -.045 + (-COMBAT_FOOT_Z if i == 0 else COMBAT_FOOT_Z) * foot_w)
		# El pie que va delante en el sentido de la marcha se adelanta algo y el de detrás se queda atrás: así, en un paso lateral,
		# el que cierra nunca pasa por encima del que abre y las piernas no se cruzan.
		var lead := 1.0 if center.dot(travel) >= 0.0 else -1.0
		center += travel * lead * (COMBAT_SPLIT_X * absf(travel.x) + COMBAT_SPLIT_Z * absf(travel.z)) * foot_w
		var point := center + travel * reach + Vector3.UP * lift
		# Tope duro: cada pie se queda de su lado (el izquierdo a la izquierda del eje, el derecho a la derecha); no hay cruce posible.
		point.x = lerpf(point.x, maxf(point.x, COMBAT_MIN_SIDE) if i == 0 else minf(point.x, -COMBAT_MIN_SIDE), foot_w)
		var target: Vector3 = (feet[side] as Vector3).lerp(point, gait_weight)
		var pole := target + foot_turn * Vector3(0, .48, 1.0)
		_limb("Thigh." + side, "Shin." + side, "Foot." + side, target, pole)
		var pitch := sin(progress * TAU) * sin(progress * PI) * .32
		var basis := foot_turn * Basis(Vector3.RIGHT, pitch) * ankle_rest.basis
		var planted: Basis = foot_bases[side]
		var pose := skeleton.get_bone_global_pose(foot)
		pose.basis = planted.orthonormalized().slerp(basis.orthonormalized(), gait_weight)
		skeleton.set_bone_global_pose(foot, pose)

func _sprint_carry(weapon_pose: Transform3D, weight: float) -> Transform3D:
	var carry := Transform3D(Basis(Vector3.RIGHT, .35) * ready_sword.basis, Vector3(-.35, 1.11, -.12))
	return weapon_pose.interpolate_with(carry, smoothstep(4.5, 6.0, gait_speed) * weight)

func update_stance(index: int, weight: float) -> void:
	ready_sword = ready_sword.interpolate_with(guard_swords[index], weight)
	guard_pose = guard_pose.lerp(GUARD_POSES[index], weight)

func _turn(name_: String, angle: Vector3) -> void:
	var b := skeleton.find_bone(name_)
	skeleton.set_bone_pose_rotation(b, base[b].basis.get_rotation_quaternion() * Quaternion.from_euler(angle))

## Apunta un hueso por su eje actual, conservando su torsión de referencia.
func _aim(bone: int, endpoint: int, target: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var old := skeleton.get_bone_global_pose(endpoint).origin - pose.origin
	var wanted := target - pose.origin
	var rotation := Quaternion(old.normalized(), wanted.normalized())
	skeleton.set_bone_global_pose(bone, Transform3D(Basis(rotation) * pose.basis, pose.origin))
	skeleton.force_update_all_bone_transforms()

## Solución analítica con polo de codo/rodilla para mantener las manos sobre el mango.
func _limb(upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var a := skeleton.find_bone(upper)
	var b := skeleton.find_bone(lower)
	var c := skeleton.find_bone(end)
	var origin := skeleton.get_bone_global_pose(a).origin
	var elbow := skeleton.get_bone_global_pose(b).origin
	var hand := skeleton.get_bone_global_pose(c).origin
	var l1 := origin.distance_to(elbow)
	var l2 := elbow.distance_to(hand)
	var distance := clampf(origin.distance_to(target), .02, l1 + l2 - .001)
	var direction := (target - origin).normalized()
	var along := (l1*l1 - l2*l2 + distance*distance) / (2.0*distance)
	var bend := (pole - origin).slide(direction).normalized()
	var joint := origin + direction*along + bend*sqrt(maxf(0, l1*l1 - along*along))
	_aim(a, b, joint)
	_aim(b, c, target)

## Interpola con velocidad continua entre poses y deja reposar los extremos.
func _slash_curve(values: Array, times: Array, time: float) -> Vector3:
	var index := 0
	while index + 2 < times.size() and time >= float(times[index + 1]):
		index += 1
	var span := float(times[index + 1] - times[index])
	var before := maxi(0, index - 1)
	var after := mini(times.size() - 1, index + 2)
	var start: Vector3 = values[index]
	var finish: Vector3 = values[index + 1]
	var out_tangent: Vector3 = (finish - values[before]) * (span / float(times[index + 1] - times[before])) if index > 0 else Vector3.ZERO
	var in_tangent: Vector3 = (values[after] - start) * (span / float(times[after] - times[index])) if after > index + 1 else Vector3.ZERO
	var u := clampf((time - float(times[index])) / span, 0.0, 1.0)
	return start.bezier_interpolate(start + out_tangent / 3.0, finish - in_tangent / 3.0, finish, u)

func _attack_pose(attack: Dictionary) -> Dictionary:
	var wind := float(attack.wu)
	var release := float(attack.rl)
	var recovery := float(attack.rc)
	var t := float(attack.t)
	var contact := .44 if String(attack.ty) == "pk" else .39
	var times := [0.0, wind * .55, wind, wind + release * contact, wind + release, wind + release + recovery * .33, wind + release + recovery]
	var ready := ready_sword.origin
	var ready_axis := ready_sword.basis.z
	var positions: Array
	var axes: Array
	var hips_turn: Array
	var chest_turn: Array
	var cut_normal := Vector3(0, 1, 0)
	var right := float(attack.side) > 0.0
	match String(attack.ty):
		"ov":
			if right:
				positions = [ready, Vector3(-.26,1.56,.10), Vector3(-.22,1.80,-.02), Vector3(-.14,1.50,.45), Vector3(-.10,1.05,.56), Vector3(-.10,.95,.42), ready]
				axes = [ready_axis, Vector3(0,.95,.30), Vector3(0,.88,-.30), Vector3(0,-.10,1), Vector3(0,-.75,.65), Vector3(0,-.80,.50), ready_axis]
				hips_turn = [0.0, -.18, -.12, .09, .16, .08, 0.0]
				chest_turn = [0.0, -.18, -.20, .09, .24, .15, 0.0]
				cut_normal = Vector3(1,.35,0)
			else:
				positions = [ready, Vector3(-.12,1.56,.12), Vector3(-.10,1.80,-.02), Vector3(-.08,1.50,.45), Vector3(-.06,1.05,.56), Vector3(-.06,.95,.42), ready]
				axes = [ready_axis, Vector3(0,.95,.30), Vector3(0,.88,-.30), Vector3(0,-.10,1), Vector3(0,-.75,.65), Vector3(0,-.80,.50), ready_axis]
				hips_turn = [0.0, .20, .17, -.08, -.21, -.11, 0.0]
				chest_turn = [0.0, .27, .38, -.10, -.28, -.16, 0.0]
				cut_normal = Vector3(1,-.38,0)
		"pk":
			if right:
				positions = [ready, Vector3(-.26,1.25,.14), Vector3(-.26,1.25,.04), Vector3(-.26,1.25,.55), Vector3(-.26,1.25,.64), Vector3(-.26,1.25,.36), ready]
				axes = [ready_axis, Vector3(0,.03,1), Vector3(0,.03,1), Vector3(0,0,1), Vector3(0,0,1), Vector3(0,.03,1), ready_axis]
				hips_turn = [0.0, -.19, -.10, .18, .24, .12, 0.0]
				chest_turn = [0.0, -.22, -.26, .17, .24, .15, 0.0]
			else:
				positions = [ready, Vector3(-.02,1.27,.28), Vector3(.22,1.22,.23), Vector3(-.10,1.20,.57), Vector3(-.17,1.19,.62), Vector3(.04,1.15,.36), ready]
				axes = [ready_axis, Vector3(-.30,.16,1), Vector3(-.26,-.04,1), Vector3(-.25,-.13,1), Vector3(-.19,-.12,1), Vector3(-.13,.08,1), ready_axis]
				hips_turn = [0.0, .23, .20, -.10, -.18, -.12, 0.0]
				chest_turn = [0.0, .25, .38, -.12, -.22, -.16, 0.0]
		_:
			if right:
				positions = [ready, Vector3(-.50,1.30,.12), Vector3(-.58,1.30,.02), Vector3(-.18,1.30,.50), Vector3(.34,1.30,.40), Vector3(.34,1.27,.30), ready]
				axes = [ready_axis, Vector3(-.70,0,.70), Vector3(-.80,0,.55), Vector3(0,0,1), Vector3(.85,0,.45), Vector3(.90,-.05,.10), ready_axis]
				hips_turn = [0.0, -.30, -.07, .34, .47, .26, 0.0]
				chest_turn = [0.0, -.12, -.28, .20, .63, .44, 0.0]
			else:
				positions = [ready, Vector3(.10,1.30,.30), Vector3(.36,1.30,.20), Vector3(-.05,1.30,.50), Vector3(-.50,1.30,.40), Vector3(-.48,1.27,.30), ready]
				axes = [ready_axis, Vector3(.70,0,.70), Vector3(.80,0,.55), Vector3(0,0,1), Vector3(-.85,0,.45), Vector3(-.90,-.05,.10), ready_axis]
				hips_turn = [0.0, .30, .11, -.30, -.45, -.25, 0.0]
				chest_turn = [0.0, .24, .44, -.18, -.46, -.28, 0.0]
				cut_normal = Vector3(0,-1,0)
	var hip_keys: Array = []
	var chest_keys: Array = []
	for i in times.size():
		# La cadera empieza a descargar antes de que el hombro arrastre la espada.
		hip_keys.append(Vector3(hips_turn[i], float(hips_turn[i]) * .11, [0.0,-.035,-.01,.095,.105,.035,0.0][i]))
		chest_keys.append(Vector3(chest_turn[i], [0.0,.03,.05,-.09,-.13,-.055,0.0][i], 0))
	var axis_times := times.duplicate()
	if String(attack.ty) == "ov":
		# Pasa por encima del hombro sin interpolar entre ejes casi opuestos.
		axis_times.insert(3, wind + release * .18)
		axes.insert(3, Vector3(0,.92,.35))
	var grip_position := _slash_curve(positions, times, t)
	var blade_direction := _slash_curve(axes, axis_times, t).normalized()
	if String(attack.ty) == "pk" and not right:
		# Retrae el mango y alinea la punta curva antes de extender el brazo.
		var reach := smoothstep(wind * .22, wind + release * .32, t)
		reach *= 1.0 - smoothstep(wind + release, float(attack.dur), t)
		reach *= lerpf(1.0, .56, smoothstep(wind + release * .27, wind + release * .85, t))
		grip_position += Vector3(-.362, -.161, -.430) * reach
		blade_direction = blade_direction.rotated(Vector3.RIGHT, -.628 * reach).rotated(Vector3.UP, -.244 * reach)
	return {"at": grip_position, "dir": blade_direction,
		# Cadena cinética: la cadera se adelanta al pecho y el pecho al brazo; con más recorrido que antes.
		"hips": _slash_curve(hip_keys, times, minf(t + HIP_LEAD, float(attack.dur))) * Vector3(CHAIN_GAIN, 1, 1), "chest": _slash_curve(chest_keys, times, minf(t + CHEST_LEAD, float(attack.dur))) * Vector3(CHAIN_GAIN, 1, 1), "normal": cut_normal,
		"left_arm": _slash_curve([Vector3.ZERO, Vector3(.035,-.02,.035), Vector3(.065,-.03,.06),
			Vector3(.085,-.075,-.055), Vector3(.11,-.10,-.13), Vector3(.055,-.075,-.08), Vector3.ZERO], times, t)}

## Paso del tajo: el pie que sale da un paso corto hacia donde corta (levantándose), el peso pasa a él y vuelve despacio en la recuperación.
## Devuelve {foot, off (en el esqueleto: x izquierda +, z delante +), lift, e (0-1, cuánto del paso)}.
const HIP_LEAD := .07 # s que la cadera se adelanta a la espada
const CHEST_LEAD := .035
const CHAIN_GAIN := 1.3 # más giro de cadera y pecho
const STEP_HIP := .55 # la cadera sigue al pie esta fracción del paso
const STEP_DIP := .05 # y se hunde un poco al apoyar
const STEP_LEN := {"sl": .22, "ov": .30, "pk": .40}
func _attack_step(attack: Dictionary) -> Dictionary:
	var ty := String(attack.ty)
	var right := float(attack.side) > 0.0
	var wind := float(attack.wu)
	var release := float(attack.rl)
	var recovery := float(attack.rc)
	var t := float(attack.t)
	var ts := wind * .5
	var tl := wind + release * .39
	var tr0 := wind + release + recovery * .25
	var te := float(attack.dur)
	var e := 0.0
	var lift := 0.0
	if t >= ts and t < tl:
		var u := (t - ts) / maxf(tl - ts, .001)
		e = smoothstep(0.0, 1.0, u)
		lift = sin(u * PI) * .13 * float(STEP_LEN.get(ty, .22)) / .3
	elif t >= tl and t < tr0:
		e = 1.0
	elif t >= tr0:
		var u2 := clampf((t - tr0) / maxf(te - tr0, .001), 0.0, 1.0)
		e = 1.0 - smoothstep(0.0, 1.0, u2)
		lift = sin(u2 * PI) * .05 * (1.0 if u2 < 1.0 else 0.0)
	var foot := "R"
	var dir := Vector3(0, 0, 1)
	match ty:
		"sl":
			foot = "L" if right else "R" # el pie del lado hacia el que corta
			dir = Vector3(.08 if right else -.08, 0, 1.0).normalized()
		"ov", "pk":
			foot = "R"
	return {"foot": foot, "off": dir * float(STEP_LEN.get(ty, .22)) * e, "lift": lift, "e": e}

## ---- Golpes de Mixamo (tecla M los activa o desactiva): el clip manda en todo el cuerpo y la espada va en la mano.
const ATK_DIR := "/home/yss/models/pipeline/mixamo_packs/glb/"
const ATK_BONES := ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder.L", "UpperArm.L", "Forearm.L", "Hand.L", "Shoulder.R", "UpperArm.R", "Forearm.R", "Hand.R",
	"Thigh.L", "Shin.L", "Foot.L", "Toes.L", "Thigh.R", "Shin.R", "Foot.R", "Toes.R"]
const AUX_BONES := ["Belt", "Back", "Helmet", "Jaw", "Pauldron.L", "Pauldron.R", "ElbowHelp.L", "ElbowHelp.R", "ForearmTwist.L", "ForearmTwist.R", "UpperArmTwist.L", "UpperArmTwist.R", "Bracer.L", "Bracer.R", "KneeHelp.L", "KneeHelp.R", "Greave.L", "Greave.R"]
const ATK_IN := .22 # fracción del golpe que tarda en entrar el clip (sin saltos)
const ATK_OUT := .32 # y en volver a la guardia
var atk := {} # tag -> {anim, len, rot, pos}
var mx_attacks := true
var sword_roll := 0.0 # giro de la espada alrededor del mango respecto a la mano del clip (calibración)

func _load_attacks() -> void:
	var da := DirAccess.open(ATK_DIR)
	if da == null:
		return
	for f in da.get_files():
		if not f.ends_with(".glb"):
			continue
		var tag := f.get_basename()
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ATK_DIR + f, st) != OK:
			continue
		var m := doc.generate_scene(st)
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		if ap.has_animation(tag):
			var an := ap.get_animation(tag).duplicate() as Animation
			var d := {"anim": an, "len": an.length, "rot": {}, "pos": -1}
			for i in an.get_track_count():
				var b := String(an.track_get_path(i)).get_slice(":", 1)
				if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and b in ATK_BONES:
					d.rot[b] = i
				elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and b == "Hips":
					d.pos = i
			atk[tag] = d
		m.free()

func _atk_tag(attack: Dictionary) -> String:
	var pre := "g_" if two_hand else "s_"
	var key := String(attack.ty)
	if key == "sl" and float(attack.side) < 0.0 and not two_hand:
		key = "sl2"
	if key not in ["sl", "sl2", "ov", "pk"]:
		key = "sl"
	var tag := pre + key
	if not atk.has(tag):
		tag = pre + key.trim_suffix("2")
	return tag

func _atk_clip_pose(attack: Dictionary) -> void:
	var tag := _atk_tag(attack)
	if not atk.has(tag):
		return
	# Los huesos auxiliares (giros, codos, rodillas, hombreras, armadura) vuelven a su reposo: el clip no los conoce
	# y el golpe manual los había dejado colocados para su propio brazo.
	for hb in AUX_BONES:
		var ai := skeleton.find_bone(hb)
		if ai >= 0:
			skeleton.set_bone_pose(ai, base[ai])
	var d: Dictionary = atk[tag]
	var dur := float(attack.dur)
	var t := float(attack.t)
	var w := smoothstep(0.0, ATK_IN, t / dur) * (1.0 - smoothstep(1.0 - ATK_OUT, 1.0, t / dur))
	var ct := clampf(t / dur, 0.0, 1.0) * float(d.len)
	for b in d.rot:
		var bi := skeleton.find_bone(b)
		var q: Quaternion = (d.anim as Animation).rotation_track_interpolate(int(d.rot[b]), ct)
		skeleton.set_bone_pose_rotation(bi, skeleton.get_bone_pose_rotation(bi).slerp(q, w))
	if int(d.pos) >= 0:
		var hi := skeleton.find_bone("Hips")
		var pos: Vector3 = (d.anim as Animation).position_track_interpolate(int(d.pos), ct)
		skeleton.set_bone_pose_position(hi, skeleton.get_bone_pose_position(hi).lerp(pos, w))
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("Hand.R"))
	var grip := hand * Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame
	sword.transform = sword.transform.interpolate_with(grip, w)

func toggle_mx_attacks() -> void:
	mx_attacks = not mx_attacks

func animate(attack: Dictionary, guard: bool) -> void:
	var clip_on := mx_attacks and not unarmed and not bow_mode and not guard and float(attack.t) > 0.0 and float(attack.t) < float(attack.dur) and atk.has(_atk_tag(attack))
	if clip_on:
		# El golpe manual no corre: el cuerpo parte de la guardia y manda solo el clip.
		var idle := attack.duplicate()
		idle.t = idle.dur
		idle.p = 1.0
		_animate_core(idle, false)
		_atk_clip_pose(attack)
	else:
		_animate_core(attack, guard)
	_bow_pose()

func _animate_core(attack: Dictionary, guard: bool) -> void:
	for i in base.size():
		skeleton.set_bone_pose(i, base[i])
	var p := float(attack.p) if not guard else 0.0
	# La misma curva normalizada sirve para cada duración de preparación/corte/recuperación.
	var wu := float(attack.wu)
	var rl := float(attack.rl)
	var rc := float(attack.rc)
	var t := float(attack.t)
	if t < wu:
		p = .35*t/wu
	elif t < wu+rl:
		p = .35+.30*(t-wu)/rl
	else:
		p = .65+.35*minf(1, (t-wu-rl)/rc)
	var active := not guard and p > 0.0 and p < 1.0
	var pose := _attack_pose(attack) if active else {"hips": Vector3.ZERO, "chest": Vector3.ZERO, "left_arm": Vector3.ZERO}
	var hip := skeleton.find_bone("Hips")
	var stp: Dictionary = _attack_step(attack) if active else {}
	var step_w := 1.0 - smoothstep(.05, .4, gait_weight)
	var load_amount := sin(p * PI) if active else 0.0
	var hips: Vector3 = pose.hips
	var chest: Vector3 = pose.chest
	var stance_weight := 1.0 - smoothstep(0.0, .35, p) * (1.0 - smoothstep(.65, 1.0, p)) if active else 1.0
	var stance := guard_pose * stance_weight
	# Transfiere el peso y deja que las rodillas absorban la salida del corte.
	var step_hip := Vector3.ZERO
	if not stp.is_empty():
		var so: Vector3 = stp.off
		step_hip = Vector3(so.x * STEP_HIP, -STEP_DIP * float(stp.e) * sin(float(stp.e) * PI), so.z * STEP_HIP) * step_w
	skeleton.set_bone_pose_position(hip, base[hip].origin + step_hip + Vector3(hips.y, stance.y - COMBAT_CROUCH * combat_w * gait_weight - .045 * load_amount + gait_weight * (.075 + .026 * (1.0 - cos(gait_phase * TAU * 2.0)) * .5), hips.z + stance.z))
	_turn("Hips", Vector3(0, hips.x + stance.x, -hips.y * .48))
	_turn("Spine", Vector3(chest.y * .45 - .065 * gait_weight - gait_lean.x * .60, chest.x * .25, hips.y * .19 + gait_lean.y * .45))
	_turn("Chest", Vector3(chest.y * .55, chest.x * .75, 0))
	# La mirada sigue el blanco mientras el torso gira y vuelve a la guardia.
	_turn("Neck", Vector3(-chest.y * .27, -(hips.x + chest.x) * .28, 0))
	_turn("Head", Vector3(-chest.y * .23, -(hips.x + chest.x) * .23, 0))
	if two_hand and not unarmed and arm_clip < .5:
		_left_grip()
	else:
		_balance_left_arm(pose.left_arm, chest.x, stance)
	var clip_w := _clip_weight()
	var cw_target := 1.0 if (((active or guard) and not unarmed) or bow_mode) else 0.0
	sword.visible = not unarmed
	combat_w = move_toward(combat_w, cw_target, gait_dt * (COMBAT_IN if cw_target > combat_w else COMBAT_OUT))
	state = "cmb" if combat_w > .5 else "mov"
	foot_w = move_toward(foot_w, maxf(combat_w, 1.0 - clip_w), gait_dt * 8.0)
	mx_w = move_toward(mx_w, 1.0 if (mx_ok and foot_w > .5) else 0.0, gait_dt * 8.0)
	if gait_weight > .001:
		var leg_clip := clip_w * (1.0 - combat_w)
		if leg_clip < .999 and mx_w < .999:
			_animate_gait(gait_weight * lerpf(.75, .23, combat_w))
		_apply_clip(gait_weight * leg_clip, gait_weight * clip_w * lerpf(1.0, BODY_IN_COMBAT, combat_w))
		_apply_mixamo(gait_weight * mx_w)
	else:
		_plant_feet(stp, step_w)
	if gait_weight * clip_w * (1.0 - combat_w) < .5 and mx_w < .5:
		foot_plant.apply(skeleton, gait_dt)
	_ground_fix(maxf(mx_w, maxf(combat_w, foot_w)))
	var arm_target := gait_weight * clip_w * (1.0 - combat_w)
	if unarmed: arm_target = clip_w
	if driver_clip != "stride":
		arm_target *= arm_still
	arm_clip = move_toward(arm_clip, arm_target, gait_dt * (4.0 if arm_target > arm_clip else 9.0))
	flip_w = move_toward(flip_w, 0.0 if driver_clip == "stride" else 1.0, gait_dt * 5.0)
	if not active:
		sword.transform = _sprint_carry(ready_sword, 0.0 if guard else 1.0)
		_place_right_hand()
		_blend_arm()
		return
	var direction: Vector3 = pose.dir
	# La hoja sigue la dirección animada. Solo cambia el giro alrededor del mango.
	var normal: Vector3 = pose.normal
	var cut_edge := normal.cross(direction).normalized()
	if String(attack.ty) == "pk":
		cut_edge = Vector3.RIGHT.slide(direction).normalized()
		var thrust_roll := _thrust_roll(float(attack.side))
		cut_edge = cut_edge.rotated(direction, thrust_roll)
	else:
		cut_edge = cut_edge.rotated(direction, deg_to_rad(33.0))
	var ready_direction := ready_sword.basis.z
	var plane_at_ready := normal.cross(ready_direction).normalized()
	if String(attack.ty) == "pk":
		plane_at_ready = Vector3.RIGHT.slide(ready_direction).normalized()
		var thrust_roll := _thrust_roll(float(attack.side))
		plane_at_ready = plane_at_ready.rotated(ready_direction, thrust_roll)
	else:
		plane_at_ready = plane_at_ready.rotated(ready_direction, deg_to_rad(33.0))
	var guard_roll := plane_at_ready.signed_angle_to(ready_sword.basis.x, ready_direction)
	var blend := smoothstep(0.0, .35, p) * (1.0 - smoothstep(.65, 1.0, p))
	var edge := cut_edge.rotated(direction, guard_roll * (1.0 - blend))
	var basis := Basis(edge, direction.cross(edge), direction).orthonormalized()
	sword.transform = _sprint_carry(Transform3D(basis, pose.at), 1.0 - blend)
	_place_right_hand(blend)
	_blend_arm()


func _plant_feet(stp := {}, step_w := 0.0) -> void:
	for side in ["L", "R"]:
		var at: Vector3 = feet[side]
		if not stp.is_empty() and String(stp.foot) == side:
			at += (stp.off as Vector3) * step_w + Vector3(0, float(stp.lift) * step_w, 0)
		_limb("Thigh." + side, "Shin." + side, "Foot." + side, at, at + Vector3(0,.5,1))
		var foot := skeleton.find_bone("Foot." + side)
		var parent := skeleton.get_bone_parent(foot)
		var rest_global: Basis = foot_bases[side]
		skeleton.set_bone_pose_rotation(foot, (skeleton.get_bone_global_pose(parent).basis.inverse() * rest_global).get_rotation_quaternion())

func _balance_left_arm(offset: Vector3, turn: float, stance: Vector3) -> void:
	var shoulder := skeleton.get_bone_global_pose(skeleton.find_bone("UpperArm.L")).origin
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("Hand.L")).origin
	# Acompaña el giro desde el hombro y recoge el brazo durante la recuperación.
	var balance := hand + Vector3(offset.x, offset.y - stance.y * .45, offset.z - turn * .09 + stance.x * .1 + sin(gait_phase * TAU) * .075 * gait_weight)
	_limb("UpperArm.L", "Forearm.L", "Hand.L", balance, shoulder + Vector3(.35,-.28,-.20))

const TORSO_RADII := Vector3(.245, .30, .17)
var arm_clearance := 0.0
var prev_roll := 0.0
const ROLL_RATE := 9.0 # rad/s máx. de giro de la muñeca

func _torso_frame() -> Transform3D:
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("Chest"))
	return chest * Transform3D(Basis.IDENTITY, Vector3(0, .04, .045))

func _torso_clearance(from: Vector3, to: Vector3, inverse_torso: Transform3D) -> float:
	var a := (inverse_torso * from) / TORSO_RADII
	var b := (inverse_torso * to) / TORSO_RADII
	return Geometry3D.get_closest_point_to_segment(Vector3.ZERO, a, b).length() - 1.0

## Codo de bisagra: el hombro y la muñeca fijan un círculo de posiciones posibles.
## Busca primero una flexión exterior y adelanta el puño si la trayectoria entra en el pecho.
func _solve_sword_arm(shoulder: Vector3, wrist_pose: Transform3D, upper_length: float, lower_length: float, attack_weight: float) -> Dictionary:
	var torso := _torso_frame()
	var inverse_torso := torso.affine_inverse()
	var outward := -torso.basis.x
	var forward := torso.basis.z
	var preferred := (outward * .89 - Vector3.UP * .43 + forward * .17).normalized()
	var requested := wrist_pose.origin
	var wrist := requested
	var elbow := shoulder
	var clearance := 0.0
	for iteration in 28:
		var reach := requested - shoulder
		var axis := reach.normalized()
		# Mantiene la bisagra flexionada y evita estirar o acortar los huesos.
		var distance := clampf(reach.length(), .205, .51)
		wrist = shoulder + axis * distance
		var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
		var height := sqrt(maxf(0.0, upper_length * upper_length - along * along))
		var pole := preferred.slide(axis).normalized()
		var desired := (-wrist_pose.basis.y).slide(axis).normalized()
		var turn := pole.cross(desired).dot(axis) * .32 * attack_weight
		elbow = shoulder + axis * along + pole.rotated(axis, turn) * height
		# La unión del deltoides se solapa con la caja torácica en la pose de reposo.
		var upper_clearance := _torso_clearance(shoulder.lerp(elbow, .53), elbow, inverse_torso)
		var lower_clearance := _torso_clearance(elbow, wrist, inverse_torso)
		clearance = minf(upper_clearance, lower_clearance)
		if clearance >= .018:
			break
		var shoulder_push := outward * clampf((.02 - upper_clearance) * .17, 0.0, .055)
		var forearm_push := (forward + outward * .28) * clampf((.02 - lower_clearance) * .13, 0.0, .055)
		requested += shoulder_push + forearm_push
	return {"wrist": wrist, "elbow": elbow, "clearance": clearance}

func _place_right_hand(release_weight := 0.0) -> void:
	# La espada y el puño comparten un marco rígido durante todo el movimiento.
	var upper := skeleton.find_bone("UpperArm.R")
	var lower := skeleton.find_bone("Forearm.R")
	var hand := skeleton.find_bone("Hand.R")
	var clavicle := skeleton.find_bone("Shoulder.R")
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	# Abre la clavícula hacia el lado derecho para que el brazo salga del hombro.
	_aim(clavicle, upper, shoulder + Vector3(-.17, .013, .065))
	shoulder = skeleton.get_bone_global_pose(upper).origin
	var wrist_pose := sword.transform * grip_frame.affine_inverse()
	var upper_ref: Transform3D = arm_reference["UpperArm.R"]
	var lower_ref: Transform3D = arm_reference["Forearm.R"]
	var hand_ref: Transform3D = arm_reference["Hand.R"]
	var solution := _solve_sword_arm(shoulder, wrist_pose, upper_ref.origin.distance_to(lower_ref.origin), lower_ref.origin.distance_to(hand_ref.origin), release_weight)
	wrist_pose.origin = solution.wrist
	arm_clearance = solution.clearance
	_aim(upper, lower, solution.elbow)
	_aim(lower, hand, wrist_pose.origin)
	wrist_pose = _align_arm_skin(upper, lower, wrist_pose, release_weight)
	sword.transform = wrist_pose * grip_frame
	grip_error = skeleton.get_bone_global_pose(hand).origin.distance_to(wrist_pose.origin)
	skeleton.set_bone_global_pose(hand, wrist_pose)

func _arm_basis(along: Vector3, normal: Vector3) -> Basis:
	return Basis(normal, along, normal.cross(along))

func _align_arm_skin(upper: int, lower: int, wrist_pose: Transform3D, attack_weight: float) -> Transform3D:
	var upper_pose := skeleton.get_bone_global_pose(upper)
	var lower_pose := skeleton.get_bone_global_pose(lower)
	var upper_ref: Transform3D = arm_reference["UpperArm.R"]
	var lower_ref: Transform3D = arm_reference["Forearm.R"]
	var hand_ref: Transform3D = arm_reference["Hand.R"]
	var ref_upper := (lower_ref.origin - upper_ref.origin).normalized()
	var ref_lower := (hand_ref.origin - lower_ref.origin).normalized()
	var ref_normal := ref_upper.cross(ref_lower).normalized()
	var upper_axis := (lower_pose.origin - upper_pose.origin).normalized()
	var lower_axis := (wrist_pose.origin - lower_pose.origin).normalized()
	var normal := upper_axis.cross(lower_axis).normalized()
	# El plano del codo orienta ambas secciones y conserva la flexión de la guardia.
	var upper_delta := _arm_basis(upper_axis, normal) * _arm_basis(ref_upper, ref_normal).transposed()
	var lower_delta := _arm_basis(lower_axis, normal) * _arm_basis(ref_lower, ref_normal).transposed()
	upper_pose.basis = upper_delta * upper_ref.basis
	lower_pose.basis = lower_delta * lower_ref.basis
	skeleton.set_bone_global_pose(upper, upper_pose)
	# Limita la flexión y el giro usando el antebrazo como referencia.
	var max_bend := deg_to_rad(lerpf(12.0, 52.0, attack_weight))
	var bend := lower_axis.angle_to(wrist_pose.basis.y)
	if bend > max_bend:
		var correction := Quaternion(wrist_pose.basis.y, lower_axis)
		wrist_pose.basis = Basis(Quaternion.IDENTITY.slerp(correction, 1.0 - max_bend / bend)) * wrist_pose.basis
	var natural := (lower_delta * hand_ref.basis.x).slide(lower_axis).normalized()
	var want := wrist_pose.basis.x.slide(lower_axis).normalized()
	var desired_roll := natural.signed_angle_to(want, lower_axis)
	var roll_limit := deg_to_rad(lerpf(12.0, 69.0, attack_weight))
	var roll := clampf(sin(desired_roll), -roll_limit, roll_limit)
	wrist_pose.basis = Basis(lower_axis, roll - desired_roll) * wrist_pose.basis
	# El giro permitido se reparte por el antebrazo en vez de acumularse en la muñeca.
	lower_pose.basis = Basis(lower_axis, roll * .25) * lower_pose.basis
	skeleton.set_bone_global_pose(lower, lower_pose)
	_shape_right_arm(upper_pose, lower_pose, upper_delta, lower_delta, wrist_pose.origin, roll)
	return wrist_pose

## Los huesos auxiliares deforman la piel sin alterar la cadena hombro-codo-muñeca.
func _shape_right_arm(upper_pose: Transform3D, lower_pose: Transform3D, upper_delta: Basis, lower_delta: Basis, wrist: Vector3, roll: float) -> void:
	var upper_ref: Transform3D = arm_reference["UpperArm.R"]
	var lower_ref: Transform3D = arm_reference["Forearm.R"]
	var hand_ref: Transform3D = arm_reference["Hand.R"]
	var upper_axis := (lower_pose.origin - upper_pose.origin).normalized()
	var lower_axis := (wrist - lower_pose.origin).normalized()
	var ref_bend := (lower_ref.origin - upper_ref.origin).angle_to(hand_ref.origin - lower_ref.origin)
	var bend := upper_axis.angle_to(lower_axis)
	var contraction := smoothstep(.40, 1.85, bend) - smoothstep(.40, 1.85, ref_bend)

	# Vientre del bíceps: aumenta la sección al flexionar y conserva el volumen local.
	var biceps_ref: Transform3D = arm_reference["UpperArmTwist.R"]
	var biceps := upper_pose * upper_ref.affine_inverse() * biceps_ref
	var biceps_center := upper_pose.origin.lerp(lower_pose.origin, .44)
	biceps = _muscle_volume(biceps, biceps_center, upper_axis, 1.0 + .14 * contraction)
	skeleton.set_bone_global_pose(skeleton.find_bone("UpperArmTwist.R"), biceps)

	# La torsión se reparte hacia el puño y el músculo compensa la pérdida de sección.
	var twist_ref: Transform3D = arm_reference["ForearmTwist.R"]
	var twist_at := lower_pose * lower_ref.affine_inverse() * twist_ref.origin
	var twist_basis := Basis(lower_axis, roll * .65) * lower_delta * twist_ref.basis
	var forearm := _muscle_volume(Transform3D(twist_basis, twist_at), lower_pose.origin.lerp(wrist, .46), lower_axis,
		1.0 + .05 * absf(sin(roll)) + .065 * contraction)
	skeleton.set_bone_global_pose(skeleton.find_bone("ForearmTwist.R"), forearm)

	# Corrección del pliegue: el codo sigue el plano medio de la bisagra.
	var elbow_ref: Transform3D = arm_reference["ElbowHelp.R"]
	var elbow_basis := upper_delta.slerp(lower_delta, .5) * elbow_ref.basis
	var outer := (upper_axis - lower_axis).normalized()
	var elbow := Transform3D(elbow_basis, lower_pose.origin + outer * maxf(0.0, contraction) * .012)
	elbow = _muscle_volume(elbow, lower_pose.origin, (upper_axis + lower_axis).normalized(), 1.0 + .075 * maxf(0.0, contraction))
	skeleton.set_bone_global_pose(skeleton.find_bone("ElbowHelp.R"), elbow)

func _muscle_volume(pose: Transform3D, center: Vector3, axis: Vector3, radial_scale: float) -> Transform3D:
	# Al variar la sección, ajusta el largo de la deformación con determinante uno.
	var axial_scale := 1.0 / (radial_scale * radial_scale)
	var difference := axial_scale - radial_scale
	var deformation := Basis(
		Vector3.RIGHT * radial_scale + axis * axis.x * difference,
		Vector3.UP * radial_scale + axis * axis.y * difference,
		Vector3.BACK * radial_scale + axis * axis.z * difference)
	return Transform3D(deformation * pose.basis, center + deformation * (pose.origin - center))

func _thrust_roll(side: float) -> float:
	return -.30 if side > 0.0 else .35
