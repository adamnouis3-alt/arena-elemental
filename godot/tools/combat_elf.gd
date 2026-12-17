## Cuerpo de esgrima SOLO Mixamo: el elfo desnudo reproduce clips horneados y nada más.
## Cada fotograma: todos los huesos al reposo → rotaciones de los clips → espada pegada a Hand.R.
## No hay IK, marcha procedural, guardia calculada ni arco: eso estaba en la versión orgánica,
## guardada en tools/organic_backup/ por si algún día se vuelve a animar a mano.
extends Node3D

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Stance := preload("res://scripts/game/elf_stance.gd")
const Face := preload("res://scripts/game/elf_face.gd")
static var share_clips := false # varios elfos a la vez (tools/all_clips.gd): cargan los clips una sola vez
static var _shared_clips: Dictionary = {}
var ATK_DIR := OS.get_environment("MX_ATK") if OS.has_environment("MX_ATK") else "/home/yss/models/pipeline/mixamo_packs/glb/" # golpes, idle, andar y correr (fuera del repo: licencia)
const MX_DIR := "/home/yss/models/pipeline/mixamo_footwork/glb/" # pasos laterales y hacia atrás
const UAL_LAB := "/home/yss/models/pipeline/ual_lab/ual_lab.res" # puños y paso agachado de la UAL (CC0), tools/bake_lab_ual.gd
const ARMS := ["Shoulder.L", "UpperArm.L", "Forearm.L", "Hand.L", "Shoulder.R", "UpperArm.R", "Forearm.R", "Hand.R"]
## sin arma: golpe del visor -> clip (clic directo, Alt+clic cruzado, rueda abajo volado, rueda arriba gancho al mentón, rueda-clic gancho)
const FISTS := {"sl": "u_jab", "sl2": "u_cross", "ov": "u_punch", "pk": "u_kick", "sp": "u_hook"} # volado = puñetazo de Mixamo, rueda arriba = patada, golpe fuerte = gancho (o patada alta si va por la izquierda)
const FIST_ALT := {"u_punch": "u_cross", "u_kick": "u_jab", "u_kick2": "u_hook", "u_over": "u_cross", "u_upper": "u_jab"} # si falta el clip de Mixamo (fuera del repo), el de la UAL
const BONES := ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder.L", "UpperArm.L", "Forearm.L", "Hand.L", "Shoulder.R", "UpperArm.R", "Forearm.R", "Hand.R",
	"Thigh.L", "Shin.L", "Foot.L", "Toes.L", "Thigh.R", "Shin.R", "Foot.R", "Toes.R"]
const LEGS := ["Hips", "Thigh.L", "Shin.L", "Foot.L", "Toes.L", "Thigh.R", "Shin.R", "Foot.R", "Toes.R"]
const FADE_IN := .18 # fracción del golpe que tarda en entrar el clip
const FADE_OUT := .30 # y en volver al idle
const OUT_FROM := {"a_horiz": .50, "a_360h": .62, "a_down": .58, "a_360l": .60, "a_back": .58, "a_runjump": .65, "g_ov": .6} # a dos manos: desde qué punto del golpe vuelve a la guardia (el final del clip deja los brazos cruzados y la hoja colgando)
const PINNED := ["g_pk"] # golpes que en el clip saltan (g_pk es un tajo en salto): los pies se quedan en el suelo
const NO_TURN := ["s_pk"] # golpes cuyo clip gira el cuerpo: solo mandan de la cintura para arriba
const TORSO_K := {"u_punch": .5, "g_sl": .65, "g_sl2": .65, "g_ov": .65, "g_pk": .5, "g_sp": .5} # golpes cuyo clip gira demasiado el tronco (el volado de Mixamo da la espalda): cuánto de cadera, lomo y pecho llega
## Golpes a dos manos hechos a mano (los clips g_* de Mixamo dan espadazos confusos con la hoja por detrás de la cabeza): la espada va por
## una trayectoria clara, en el espacio del pecho (x izquierda, y arriba, z delante, desde la articulación del pecho) y los dos brazos la siguen por IK.
## Cada golpe: [preparación, punto medio del tajo, final] = [posición del puño, dirección de la hoja, giro del tronco (rad, + hacia la izquierda), inclinación al frente (rad)]
const GUARD2 := [Vector3(-0.08, -0.15, 0.30), Vector3(-0.05, 0.95, 0.30), 0.0, 0.0]
const PROC2 := {
	"sl": [[Vector3(-0.40, 0.22, 0.02), Vector3(-0.15, 0.80, -0.55), -0.55, -0.05], [Vector3(-0.08, 0.02, 0.45), Vector3(0.45, -0.05, 0.89), 0.1, 0.12], [Vector3(0.14, -0.30, 0.32), Vector3(0.88, -0.30, 0.38), 0.6, 0.18]], # tajo diagonal de derecha a izquierda
	"ov": [[Vector3(-0.10, 0.60, 0.00), Vector3(0.0, 0.55, -0.83), 0.0, -0.18], [Vector3(-0.06, 0.28, 0.36), Vector3(0.0, 0.12, 0.99), 0.0, 0.05], [Vector3(-0.03, -0.20, 0.44), Vector3(0.0, -0.70, 0.71), 0.0, 0.32]], # vertical de arriba abajo
	"pk": [[Vector3(-0.26, -0.10, 0.06), Vector3(0.18, 0.12, 0.98), -0.45, -0.05], [Vector3(-0.12, -0.04, 0.34), Vector3(0.08, 0.06, 1.0), -0.1, 0.05], [Vector3(-0.06, 0.03, 0.52), Vector3(0.03, 0.04, 1.0), 0.25, 0.2]], # estocada: la hoja siempre al frente
	"sp": [[Vector3(-0.44, 0.06, -0.04), Vector3(-0.95, 0.15, -0.25), -0.85, -0.05], [Vector3(-0.06, 0.02, 0.42), Vector3(0.45, 0.05, 0.89), 0.0, 0.1], [Vector3(0.32, -0.05, 0.16), Vector3(0.96, 0.0, -0.05), 0.85, 0.12]], # barrido horizontal fuerte
}
## A dos manos, los g_* de Mixamo son tímidos (la punta recorre ~1 m); estos clips de hacha a dos manos recorren 2-3 m: golpe -> clip (el resto sigue con g_*)
const TWO_ATK := {"sl": "a_horiz", "sl2": "c_g2slash3", "ov": "a_down"}
const ARMLESS := ["u_kick3"] # clips que a dos manos solo mandan en piernas y tronco: los brazos siguen sujetando la espada
const HIPS_FLAT := {"a_runjump": [0.0, 0.4]} # clips que traen carrera y salto: cuánto de su avance (xz) y de su altura (y) llega a la cadera (el personaje no se desplaza)
const HEAD_SWING := .4 # cuánto del cabeceo y el ladeo del tronco conserva la cabeza
const CLAV_K := .35 # a dos manos: cuánto de las clavículas del clip llega (llegaban a girar 70° y encogían los hombros)
const HEAD_FWD := ["a_horiz", "a_360h", "a_down", "a_360l", "a_back", "a_runjump", "g_ov", "g_sl", "g_sl2", "g_sp", "g_pk"] # golpes en los que la cabeza sigue mirando al frente de la cadera
const LEG_K := {"g_pk": .35, "g_sp": .5, "g_ov": .7} # cuánto de las piernas y la cadera del clip llega (el tajo en salto y el giro se agachaban demasiado: se pierde la postura)
const HEAD_FRONT := 0.9 # cuánto se endereza la cabeza hacia el frente de la cadera durante la estocada
const HEAD_K := 0.25 # cuánto del clip de golpe llega al cuello y la cabeza
const LOCO_FADE := 7.0 # 1/s: rapidez del fundido entre idle, andar, correr y pasos
const CROUCH_FADE := 5.0 # 1/s: rapidez al agacharse y al levantarse
# Paso relajado: los clips del elfo del juego (elf_run.gd/elf_joints.gd), con la espada en la mano como allí:
# al andar la muñeca baja la hoja por delante y al trotar y correr va con la empuñadura invertida.
const RELAX := {"e_idle": ["idle", 0.0], "e_walk": ["stride", 1.08], "e_jog": ["jog", 5.4], "e_run": ["run", 8.0], "e_sprint": ["sprint_all", 12.5]}
const TIERS := ["e_walk", "e_jog", "e_run", "e_sprint"]
const TIER_AT := [1.15, 5.2, 7.8, 10.3] # velocidad del visor (m/s) a la que manda cada uno
const RUN_TIERS := ["e_jog", "e_run", "e_sprint"]
const CARRY_DIR := Vector3(-0.18, -0.60, 0.78) # (elf_skin.gd _carry) hacia dónde apunta el mango al andar relajado
const CLAVICLE_K := 0.3 # de lo que las clavículas de los clips del juego se apartan del reposo, lo que se queda (echaban los hombros atrás)
const COMBAT_HOLD := 3.5 # s en guardia de combate tras el último golpe; luego vuelve al paso relajado
const COMBAT_IN := 6.0 # 1/s
const COMBAT_OUT := 1.4 # 1/s
## Aislar la causa de un golpe feo (solo pruebas): MX_NOLIMIT=1 sin _limit_hands · MX_RAW=1 sin amortiguar torso ni piernas · MX_OLDSWORD=1 la espada de una mano en vez del mandoble
static func _dbg(n: String) -> bool: return OS.get_environment(n) == "1"
const GRIP2 := .085 # m: a dos manos, el puño izquierdo va pegado al derecho, hacia el pomo
const XFADE_T := .16 # s: fundido desde la pose de ese momento al empezar otro golpe (fintas, cadenas, cancelar con Q)

# ---- interfaz que usa el visor (los campos que ya no hacen nada se quedan para no romperlo)
class FootStub extends RefCounted:
	func reset() -> void: pass
var foot_plant := FootStub.new()
var skeleton: Skeleton3D
var sword := Node3D.new()
var base: Array[Transform3D] = [] # reposo de cada hueso
var gait_variants := Vector3i.ZERO
var gait_phase := 0.0
var gait_body_phase := 0.0
var gait_speed := 0.0
var gait_weight := 0.0
var shoulder_k := .45
var combat_w := 0.0
var foot_w := 0.0
var mx_w := 0.0
var mx_ok := false
var mx_style := "1h" # "1h" una mano · "2h" dos manos
var mx_attacks := true
var unarmed := false
var two_hand := false
var proc_on := false # golpes a dos manos con trayectoria propia (PROC2) en vez de los clips g_*: apagado hasta que se elija en tools/clip_gallery.gd
var bow_mode := false
var bow_held := false
const BOW_MIN_DRAW := .12 # tensión mínima (0-1) para que el disparo cuente
const BOW_READY := .2 # s: se levanta el arco antes de empezar a tirar de la cuerda
const BOW_DRAW := 1.0 # s: tirar de la cuerda de punta a punta
var draw_k := 0.0 # tensión actual de la cuerda (0 sin tirar, 1 a tope)
var anchor_w := 0.0
const BOW_REC := .35 # s que dura el retroceso al soltar
const REC_USE := .45 # fracción del clip b_rec que se usa: el resto vuelve a levantar el arco y parecía otro disparo
const BOW_HOLD := 1.1 # s del clip b_aim hasta tener la cuerda al máximo
var bow_t := 0.0 # tiempo tensando
var bow_rec := 0.0 # retroceso pendiente
var bow_shot := 0.0
var bow_w := 0.0 # peso del cuerpo superior de apuntar
var bow_node: Node3D
var bow_string: MeshInstance3D
var bow_arrow: Node3D
var arrows: Array = []
var ground_off := 0.0
var floor_y := NAN
var grip_frame := Transform3D.IDENTITY
var sword_roll := 0.0 # giro de la espada sobre el mango respecto a la mano del clip (calibración)

var clips := {} # tag -> {anim, len, rot: {hueso: pista}, pos: pista de Hips, dir: Vector2, nat: m/s, kind: atk|loco|idle}
var finger_pose := {} # hueso de dedo -> rotación del puño cerrado sobre la empuñadura
var local_vel := Vector3.ZERO
var speed := 0.0
var dt_ := 0.016
var loco_w := {} # tag -> peso actual
var loco_phase := 0.0
var idle_t := 0.0
var crouch := false # agachado: idle agachado (s_cidle/g_cidle) y pasos agachados (k_*)
var crouch_w := 0.0 # 0 de pie → 1 agachado, con fundido
var fight_k := 0.0 # 0 paso relajado → 1 guardia de combate (sube al golpear o cubrirse y dura COMBAT_HOLD)
var fight_hold := 0.0
var rev_on := false # empuñadura invertida pedida (con histéresis: no cambia a cada vaivén entre andar y trotar)
var turnw := 1.0 # como en elf_skin.gd: 1 muñeca girada (andar), 0 empuñadura invertida (trote y carrera)
var xf := 0.0 # fundido entre golpes: peso de la pose congelada
var xf_pose := {}
var xf_hips := Vector3.ZERO
var last_out := {}
var last_hips := Vector3.ZERO
var prev_tag := ""
var prev_t := 0.0
var prev_aw := 0.0
var atk_chain := false # este golpe empezó encima de otro: entra sin pasar por la pose de andar
var fwd_axis := Vector3.BACK # adelante y a la izquierda del esqueleto (se miden en build)
var left_axis := Vector3.RIGHT
var elvish: Node3D
var mandoble: Node3D # a dos manos: el mandoble del juego (assets/armas/mandoble.glb, empuñadura en y -0,25…0,03, guarda en 0,03, hoja recta hasta 1,07)
var lgrip_w := 0.0 # a dos manos: cuánto se agarra la izquierda al mango (IK de dos huesos sobre el clip)
var lfingers := {} # dedo derecho -> [nada, dedo izquierdo]: el puño izquierdo es el derecho reflejado
var lgrip_err := 0.0 # m: lo que se separa el puño izquierdo de su sitio en el mango (0 = agarra)
var _lgrip := [] # en la mano izquierda: eje, nudillos y centro del puño (el de la derecha reflejado)
var _hand: int
var _hips: int
var face_model: Node # con armadura: la cabeza del elfo del juego (cara retocada, ojos, párpados y pestañas)
var face_eyes: Array = []
var _blink_t := -1.0
var _blink_in := 2.0

## La cabeza terminada del elfo del juego (elfo.glb: cara, orejas, pelo y cuero cabelludo) sobre este esqueleto: los huesos
## de la cabeza están en el mismo sitio. elf_face.gd le pone la cara retocada, los ojos, los párpados y la boca. El pelo va
## rígido con la cabeza (este esqueleto no tiene los huesos de los mechones). CASCO=1: la versión para yelmo, sin pelo.
func _game_head(model: Node) -> void:
	var src := (load(ElfSkin.PATH) as PackedScene).instantiate() as Node3D
	var helm := OS.get_environment("CASCO") == "1"
	var want := ["elf_body_helm"] if helm else ["elf_body_armored", "elf_hair", "elf_scalp"]
	for sm: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var nm := String(sm.name)
		if not want.any(func(w): return nm.begins_with(w)) or sm.skin == null:
			continue
		var ssk := sm.get_node(sm.skeleton) as Skeleton3D
		var head_pose := Transform3D()
		for b in sm.skin.get_bind_count():
			var bn := String(sm.skin.get_bind_name(b))
			if (bn if not bn.is_empty() else ssk.get_bone_name(sm.skin.get_bind_bone(b))) == "Head":
				head_pose = sm.skin.get_bind_pose(b)
		var sk := Skin.new()
		for b in sm.skin.get_bind_count():
			var bn := String(sm.skin.get_bind_name(b))
			if bn.is_empty():
				bn = ssk.get_bone_name(sm.skin.get_bind_bone(b))
			if skeleton.find_bone(bn) < 0: # mechones y demás huesos que este esqueleto no tiene: rígidos con la cabeza
				sk.add_named_bind("Head", head_pose)
			else:
				sk.add_named_bind(bn, sm.skin.get_bind_pose(b))
		var mi := MeshInstance3D.new()
		mi.name = "elf_body_armored" if nm.begins_with("elf_body") else nm # el nombre que busca elf_face.gd
		mi.mesh = _no_hands(sm.mesh) if nm.begins_with("elf_body") else sm.mesh
		mi.skin = sk
		mi.transform = _to_root(ssk).affine_inverse() * _to_root(sm)
		for i in sm.get_surface_override_material_count():
			mi.set_surface_override_material(i, sm.get_surface_override_material(i))
		skeleton.add_child(mi)
		mi.skeleton = mi.get_path_to(skeleton)
	src.free()
	var bare := OS.get_environment("SIN_ARMADURA") == "1"
	for n in model.find_children("elf_low*", "MeshInstance3D", true, false):
		if bare: # SIN_ARMADURA=1: su cuerpo real se queda, solo sin la cabeza vieja (la nueva va encima)
			(n as MeshInstance3D).mesh = _no_head(n as MeshInstance3D, skeleton)
		else:
			n.free() # la cara que traía el GLB
	if bare:
		for n in model.find_children("*", "MeshInstance3D", true, false):
			if String(n.name).begins_with("elf_armor") or String(n.name).begins_with("elf_suit"):
				n.visible = false
	Face.reshape(model)
	face_eyes = Face.add_eyes(model, skeleton, Color(0.80, 0.66, 0.60))
	face_model = model
	if not helm:
		var hair := load("res://assets/elf_hero/elf_hair.gd")
		hair._material(model)

## la piel del elfo acorazado trae también las manos desnudas: aquí van dentro del guantelete
static func _no_hands(mesh: Mesh) -> Mesh:
	var ar := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		if v[ix[t]].y > 1.45 and v[ix[t + 1]].y > 1.45 and v[ix[t + 2]].y > 1.45:
			keep.append_array([ix[t], ix[t + 1], ix[t + 2]])
	ar[Mesh.ARRAY_INDEX] = keep
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	am.surface_set_material(0, mesh.surface_get_material(0))
	return am

## el cuerpo sin la cabeza vieja: fuera los triángulos que mueve sobre todo el hueso Head (o sus hijos); la cabeza nueva va encima
static func _no_head(mi: MeshInstance3D, sk: Skeleton3D) -> Mesh:
	var mesh := mi.mesh
	var head := sk.find_bone("Head")
	var is_head := {}
	for bi in mi.skin.get_bind_count():
		var bn := String(mi.skin.get_bind_name(bi))
		var b := sk.find_bone(bn) if not bn.is_empty() else mi.skin.get_bind_bone(bi)
		while b >= 0 and b != head: b = sk.get_bone_parent(b)
		if b == head and head >= 0: is_head[bi] = true
	var am := ArrayMesh.new()
	var src := mesh as ArrayMesh
	var nb := src.get_blend_shape_count() if src else 0
	for k in nb:
		am.add_blend_shape(src.get_blend_shape_name(k))
	if src: am.blend_shape_mode = src.blend_shape_mode
	for s in mesh.get_surface_count():
		var ar := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = ar[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(1, v.size())
		var hv := PackedByteArray(); hv.resize(v.size())
		for i in v.size():
			var w := 0.0
			for k in per:
				if is_head.has(bones[i * per + k]): w += wts[i * per + k]
			hv[i] = 1 if w > 0.5 else 0
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ix.is_empty():
			ix.resize(v.size())
			for i in v.size(): ix[i] = i
		var keep := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			if not (hv[ix[t]] == 1 and hv[ix[t + 1]] == 1 and hv[ix[t + 2]] == 1):
				keep.append_array([ix[t], ix[t + 1], ix[t + 2]])
		print("SIN_ARMADURA cuerpo: ", keep.size() / 3, " de ", ix.size() / 3, " triángulos")
		ar[Mesh.ARRAY_INDEX] = keep
		var bs: Array = mesh.surface_get_blend_shape_arrays(s) if nb > 0 else []
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, bs, {}, mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		am.surface_set_material(s, mesh.surface_get_material(s))
	return am

static func _to_root(n: Node) -> Transform3D: # transformación hasta la raíz de su escena (sin estar en el árbol)
	var t := Transform3D.IDENTITY
	while n != null:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

## parpadeo (como en tools/face_viewer.gd): cierra deprisa, abre más despacio, a veces dos seguidos
func _blink(dt: float) -> void:
	if face_model == null:
		return
	_blink_in -= dt
	if _blink_t < 0.0 and _blink_in <= 0.0:
		_blink_t = 0.0
	var shut := 0.0
	if _blink_t >= 0.0:
		_blink_t += dt
		shut = smoothstep(0.0, 0.075, _blink_t) if _blink_t < 0.11 else 1.0 - smoothstep(0.11, 0.26, _blink_t)
		if _blink_t >= 0.26:
			_blink_t = -1.0
			_blink_in = 0.2 if randf() < 0.15 else randf_range(1.8, 4.6)
	for m in face_eyes:
		m.set_shader_parameter("blink", shut)
	Face.set_face(face_model, {"parpadeo": shut})

func build() -> void:
	# con armadura (la de la elfa ajustada a este cuerpo: elf_armor_parts/elfo/vestir_elfo.py, DESTINO=banco); MX_NOARMOR=1 la quita
	var hy_path := "res://tools/combat_assets/elf_body_m_hy.glb"
	var path := "res://tools/combat_assets/elf_body_m.glb"
	if OS.has_environment("MX_ORIG"):
		path = "res://tools/combat_assets/elf_body.glb"
	elif not OS.has_environment("MX_NOARMOR") and OS.get_environment("SIN_ARMADURA") != "1" and ResourceLoader.exists(hy_path):
		path = hy_path
	# SIN_ARMADURA=1: el cuerpo nuevo de MakeHuman (~/models/pipeline/elfo_cuerpo_mh/construir.py) si está; CUERPO=viejo, el de antes
	if OS.get_environment("SIN_ARMADURA") == "1" and OS.get_environment("CUERPO") != "viejo" and ResourceLoader.exists("res://tools/combat_assets/elf_body_mh.glb"):
		path = "res://tools/combat_assets/elf_body_mh.glb"
	var model = (load(path) as PackedScene).instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.reset_bone_poses()
	if path == hy_path or OS.get_environment("SIN_ARMADURA") == "1": # SIN_ARMADURA=1: su cuerpo real con la cara nueva
		_game_head(model)
	for i in skeleton.get_bone_count():
		base.append(skeleton.get_bone_rest(i))
	_hand = skeleton.find_bone("Hand.R")
	_hips = skeleton.find_bone("Hips")
	# Solo los dedos se toman del elfo del juego (puño cerrado sobre el mango): los clips de Mixamo no los traen.
	var game_model := (load(ElfSkin.PATH) as PackedScene).instantiate() as Node3D
	game_model.hide()
	add_child(game_model)
	var game_skeleton := game_model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var game_player := game_model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	game_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	game_player.play("guard")
	game_player.seek(0.0, true)
	for i in skeleton.get_bone_count():
		if not _under_hand(i):
			continue
		var src := game_skeleton.find_bone(skeleton.get_bone_name(i))
		if src >= 0:
			finger_pose[i] = game_skeleton.get_bone_pose_rotation(src)
	game_model.queue_free()
	for f in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for k in [1, 2, 3]:
			var r := skeleton.find_bone("%s%d.R" % [f, k])
			if r >= 0: lfingers[r] = [null, skeleton.find_bone("%s%d.L" % [f, k])]
	var hr := Stance._rest(skeleton, "Hand.R")
	var hl := Stance._rest(skeleton, "Hand.L")
	var mi := func(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, v.z)
	_lgrip = [(hl.basis.inverse() * mi.call(hr.basis * ElfSkin.GRIP_AXIS)).normalized(), (hl.basis.inverse() * mi.call(hr.basis * ElfSkin.GRIP_KNUCKLE)).normalized(), hl.affine_inverse() * mi.call(hr * ElfSkin.GRIP_C)]
	if share_clips and not _shared_clips.is_empty():
		clips = _shared_clips
	else:
		_load_clips(ATK_DIR, true)
		_load_clips(MX_DIR, false)
		_load_ual()
		_reverse_crouch_walks()
		_load_game_clips()
		_align_phases()
		if share_clips: _shared_clips = clips
	mx_ok = clips.size() > 0
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("b99b87")
	skin.roughness = 0.8
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).begins_with("elf_low"): # con armadura: solo la cara; el traje, las placas y el yelmo traen lo suyo
			mesh.material_override = skin
	# Marco calibrado del puño (el mismo del elfo del juego): media vuelta sobre el mango para presentar el filo curvo.
	var axis := ElfSkin.GRIP_AXIS.normalized()
	var knuckle := (ElfSkin.GRIP_KNUCKLE - axis * ElfSkin.GRIP_KNUCKLE.dot(axis)).normalized()
	grip_frame = Transform3D(Basis(-knuckle, -axis.cross(knuckle), axis), ElfSkin.GRIP_C)
	add_child(sword)
	elvish = load("res://assets/elf_hero/espada_cisne.glb").instantiate()
	sword.add_child(elvish)
	var alignment := Basis(Vector3(-0.9689, -0.0497, 0.1925), Vector3(0.1864, -0.5369, 0.8183), Vector3(0.0627, 0.8286, 0.5417)).orthonormalized() * 0.6
	var handle_center := alignment * Vector3(0.016, -0.001, -0.165) + Vector3(-.004, -.003, -.063)
	elvish.transform = Transform3D(alignment, -handle_center)
	mandoble = (load("res://assets/armas/mandoble.glb") as PackedScene).instantiate()
	sword.add_child(mandoble)
	mandoble.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, 0.06)) # la hoja (+y del modelo) sale por +z; el puño derecho queda bajo la guarda
	mandoble.hide()
	for mesh in elvish.find_children("*", "GeometryInstance3D", true, false):
		var material = mesh.get_active_material(0)
		if material is BaseMaterial3D:
			material = material.duplicate()
			material.metallic = 0.55
			mesh.material_override = material
	animate({"t": 0.0, "dur": 1.0}, true)
	fight_hold = 0.0 # esa primera pose (en guardia) no cuenta: arranca relajado
	fight_k = 0.0

func _under_hand(i: int) -> bool:
	var a := skeleton.get_bone_parent(i)
	while a >= 0:
		if skeleton.get_bone_name(a).begins_with("Hand."):
			return true
		a = skeleton.get_bone_parent(a)
	return false

func _load_clips(dir: String, from_packs: bool) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		if not f.ends_with(".glb"):
			continue
		var tag := f.get_basename()
		var meta = JSON.parse_string(FileAccess.get_file_as_string(dir + tag + ".json"))
		if typeof(meta) != TYPE_DICTIONARY:
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(dir + f, st) != OK:
			continue
		var m := doc.generate_scene(st)
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		if ap.has_animation(tag):
			var an := ap.get_animation(tag).duplicate() as Animation
			var d := {"anim": an, "len": an.length, "rot": {}, "pos": -1}
			for i in an.get_track_count():
				var b := String(an.track_get_path(i)).get_slice(":", 1)
				if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and b in BONES:
					d.rot[b] = i
				elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and b == "Hips":
					d.pos = i
			var v := Vector2(float(meta.x), float(meta.z))
			d.dir = v.normalized() if v.length() > .3 else Vector2.ZERO
			d.nat = maxf(v.length(), .3)
			d.style = String(meta.style)
			d.run = false
			d.kind = "loco"
			d.legs_only = not from_packs # los pasos laterales traen solo piernas y columna: el tronco y los brazos los pone el idle
			if from_packs and tag.begins_with("k_"): # paso agachado: solo piernas, vale para una y dos manos
				d.kind = "cloco"
				d.legs_only = true
			elif from_packs:
				var part := tag.get_slice("_", 1)
				var bowc := tag.begins_with("b_") or tag.begins_with("u_") # sin arma: andar y correr (u_walk, u_runb…) se leen como los del arco
				var mv: bool = part in ["walk", "run"] or (bowc and (part.begins_with("walk") or part.begins_with("run")))
				var aim_walk := bowc and part.begins_with("awalk") # arco apuntando: solo las piernas (el tronco lo pone el clip de apuntar)
				d.kind = "idle" if part == "idle" or tag == "u_calm" else ("cidle" if part == "cidle" else ("aloco" if aim_walk else ("loco" if mv else "atk")))
				if aim_walk:
					d.legs_only = true
					d.run = false
					d.nat = maxf(Vector2(float(meta.x), float(meta.z)).length(), .3)
					d.dir = Vector2(0, 1) if part == "awalk" else (Vector2(0, -1) if part.ends_with("b") else Vector2(1 if part.ends_with("l") else -1, 0))
				if d.kind == "loco": # andar y correr del pack: siempre hacia delante (el signo de la deriva de la cadera no es fiable)
					if not bowc or part in ["walk", "run"]:
						d.dir = Vector2(0, 1)
					elif part.ends_with("b"): # arco: atrás, izquierda (+x) y derecha (-x) salen de la cadera medida
						d.dir = Vector2(0, -1)
					else:
						d.dir = Vector2(1 if part.ends_with("l") else -1, 0)
					d.run = part.begins_with("run")
					if bowc: d.nat = maxf(Vector2(float(meta.x), float(meta.z)).length(), .3)
			else:
				d.run = tag in ["lfr", "rtr"]
				if tag == "gfw": # duplicado de g_walk
					m.free()
					continue
			clips[tag] = d
		m.free()

## Puños (guardia, directo, cruzado, gancho…) y paso agachado hacia delante, pasados de la UAL al esqueleto del elfo.
func _load_ual() -> void:
	if not FileAccess.file_exists(UAL_LAB):
		return
	var lib := load(UAL_LAB) as AnimationLibrary
	for nm in lib.get_animation_list():
		var an := (lib.get_animation(nm) as Animation).duplicate() as Animation
		var d := {"anim": an, "len": an.length, "rot": {}, "pos": -1, "style": "un", "run": false, "legs_only": false, "dir": Vector2.ZERO, "nat": .3, "kind": "atk"}
		for i in an.get_track_count():
			var b := String(an.track_get_path(i)).get_slice(":", 1)
			if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and b in BONES:
				d.rot[b] = i
			elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and b == "Hips":
				d.pos = i
		var tag := String(nm)
		if tag == "u_enter": # la guardia de boxeo es el final de la entrada, quieta
			tag = "u_idle"
			d.kind = "idle"
			d.hold = true
		elif tag == "u_cidle":
			d.kind = "cidle"
		elif tag == "k_fwd": # agachado hacia delante: solo piernas, para los dos estilos
			d.kind = "cloco"
			d.legs_only = true
			d.style = "any"
			d.dir = Vector2(0, 1)
			d.nat = maxf(float(an.get_meta("speed", .6)), .3) * .8 # el "speed" medido se pasa: con un 80 % el pie apoyado no patina
		clips[tag] = d

## Paso relajado: los clips del elfo del juego. Su esqueleto es el mismo que el de este cuerpo (mismos reposos).
func _load_game_clips() -> void:
	var e = ElfSkin.new()
	add_child(e)
	e.build("oro")
	e.hide()
	for tag in RELAX:
		var src: String = RELAX[tag][0]
		if not e.ap.has_animation(src):
			continue
		var an := (e.ap.get_animation(src) as Animation).duplicate() as Animation
		var d := {"anim": an, "len": an.length, "rot": {}, "pos": -1, "style": "any", "run": false, "legs_only": false}
		for i in an.get_track_count():
			var b := String(an.track_get_path(i)).get_slice(":", 1)
			if an.track_get_type(i) == Animation.TYPE_ROTATION_3D and b in BONES:
				d.rot[b] = i
			elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and b == "Hips":
				d.pos = i
		d.kind = "ridle" if tag == "e_idle" else "rloco"
		d.dir = Vector2.ZERO if tag == "e_idle" else Vector2(0, 1)
		d.nat = maxf(float(RELAX[tag][1]), .3)
		d.damp = {"Shoulder.L": CLAVICLE_K, "Shoulder.R": CLAVICLE_K}
		clips[tag] = d
	e.queue_free()

## Cinemática directa a mano (sin tocar el esqueleto): pose de un hueso con las rotaciones del clip en t.
func _gp(d: Dictionary, t: float, i: int, memo: Dictionary) -> Transform3D:
	if memo.has(i):
		return memo[i]
	var rest := skeleton.get_bone_rest(i)
	var n := skeleton.get_bone_name(i)
	var bs := rest.basis
	if d.rot.has(n):
		bs = Basis(_clip_q(d, n, t))
	var org := rest.origin
	if n == "Hips" and int(d.pos) >= 0:
		org = (d.anim as Animation).position_track_interpolate(int(d.pos), t)
	var g := Transform3D(bs, org)
	var p := skeleton.get_bone_parent(i)
	if p >= 0:
		g = _gp(d, t, p, memo) * g
	memo[i] = g
	return g

## Rotación de un hueso en el clip. Con clavículas amortiguadas (damp), el brazo conserva su dirección en el mundo:
## solo el hombro vuelve hacia delante, el vaivén del brazo es el del clip.
const DAMP_CHILD := {"UpperArm.L": "Shoulder.L", "UpperArm.R": "Shoulder.R"}
func _clip_q(d: Dictionary, b: String, t: float) -> Quaternion:
	var an := d.anim as Animation
	var q: Quaternion = an.rotation_track_interpolate(int(d.rot[b]), t)
	var damp: Dictionary = d.get("damp", {})
	if damp.has(b):
		return skeleton.get_bone_rest(skeleton.find_bone(b)).basis.get_rotation_quaternion().slerp(q, float(damp[b]))
	var sh: String = DAMP_CHILD.get(b, "")
	if sh != "" and damp.has(sh) and d.rot.has(sh):
		var raw: Quaternion = an.rotation_track_interpolate(int(d.rot[sh]), t)
		var tamed := skeleton.get_bone_rest(skeleton.find_bone(sh)).basis.get_rotation_quaternion().slerp(raw, float(damp[sh]))
		return tamed.inverse() * raw * q
	return q

func _clip_t(d: Dictionary, phase01: float) -> float:
	if bool(d.get("hold", false)): return float(d.len)
	var t := fposmod(phase01 + float(d.get("ph0", 0.0)), 1.0) * float(d.len)
	return float(d.len) - t if bool(d.get("rev", false)) else t

## Todos los pasos comparten una fase: se alinean para que en la fase 0 el pie izquierdo vaya delante en el sentido de la marcha.
## Sin esto, al fundir dos sentidos (o andar y trotar) las piernas se cruzan.
func _align_phases() -> void:
	var fl := skeleton.find_bone("Foot.L")
	var fr := skeleton.find_bone("Foot.R")
	var rest := {"anim": null, "rot": {}, "pos": -1}
	var memo := {}
	var toe := _gp(rest, 0.0, skeleton.find_bone("Toes.L"), memo).origin - _gp(rest, 0.0, fl, memo).origin
	var side := _gp(rest, 0.0, skeleton.find_bone("Thigh.L"), memo).origin - _gp(rest, 0.0, skeleton.find_bone("Thigh.R"), memo).origin
	fwd_axis = Vector3(toe.x, 0, toe.z).normalized()
	left_axis = Vector3(side.x, 0, side.z).normalized()
	for tag in clips:
		var d: Dictionary = clips[tag]
		if not _is_move(String(d.kind)) or (d.dir as Vector2) == Vector2.ZERO:
			continue
		var dir3 := left_axis * (d.dir as Vector2).x + fwd_axis * (d.dir as Vector2).y
		var best := -1e9
		var at := 0.0
		d.ph0 = 0.0
		for k in 48:
			var ph := k / 48.0
			var m := {}
			var t := _clip_t(d, ph)
			var lead := (_gp(d, t, fl, m).origin - _gp(d, t, fr, m).origin).dot(dir3)
			if lead > best:
				best = lead
				at = ph
		d.ph0 = at

## Sentidos agachados sin clip propio: el paso del sentido contrario al revés (adelante = atrás invertido, derecha = izquierda invertida).
func _reverse_crouch_walks() -> void:
	for tag in clips.keys():
		var d: Dictionary = clips[tag]
		if String(d.kind) != "cloco":
			continue
		var opposite := -(d.dir as Vector2)
		var covered := false
		for t2 in clips:
			if String(clips[t2].kind) == "cloco" and (clips[t2].dir as Vector2).dot(opposite) > .7:
				covered = true
		if not covered or tag == "k_back": # atrás al revés: con k_fwd ya hay paso hacia delante, este queda para correr agachado (zancada más larga)
			var r := d.duplicate()
			r.dir = opposite
			r.rev = true
			r.run = covered
			clips[tag + "_rev"] = r

func _is_move(kind: String) -> bool:
	return kind == "loco" or kind == "cloco" or kind == "rloco" or kind == "aloco"

func _idle_tag() -> String:
	var t := _style() + ("_cidle" if crouch else "_idle")
	return t if clips.has(t) else _style() + "_idle"

# ---- interfaz del visor
func toggle_two_hand() -> void:
	two_hand = not two_hand
	bow_mode = false
	mx_style = "un" if unarmed else ("2h" if two_hand else "1h")
func toggle_mx_style() -> void:
	toggle_two_hand()
func toggle_unarmed() -> void:
	unarmed = not unarmed
	bow_mode = false
	mx_style = "un" if unarmed else ("2h" if two_hand else "1h") # sin arma mandan los clips u_* (andar y correr de Mixamo)
func toggle_mx_attacks() -> void:
	mx_attacks = not mx_attacks
## Arco (clips b_* del Pro Longbow Pack): B lo saca y lo guarda. Clic izquierdo mantenido tensa; al soltar, dispara y retrocede.
func toggle_bow() -> void:
	bow_mode = not bow_mode
	unarmed = false
	bow_held = false
	bow_t = 0.0
	mx_style = "bow" if bow_mode else ("2h" if two_hand else "1h")
func bow_release() -> void:
	if bow_held and draw_k > BOW_MIN_DRAW:
		_loose_arrow(draw_k)
		bow_rec = BOW_REC # el retroceso sale del clip b_rec
		bow_shot = bow_t
	bow_held = false
func update_stance(_index: int, _weight: float) -> void: pass # las guardias (alta/media/baja) eran poses calculadas

## Velocidad local (x derecha, z delante) y paso de tiempo. Solo guarda datos: los clips se eligen en animate().
func update_gait(local_velocity: Vector3, dt: float, _turn_rate := 0.0) -> void:
	local_vel = Vector3(local_velocity.x, 0, local_velocity.z)
	speed = local_vel.length()
	dt_ = dt
	_blink(dt)
	gait_speed = speed
	gait_weight = clampf(speed / .6, 0.0, 1.0)

func _style() -> String:
	return "b" if bow_mode else "u" if unarmed else ("g" if two_hand else "s")

## Pesos objetivo: agachado, o una mezcla entre el paso relajado (clips del juego) y la guardia de combate (Mixamo) según fight_k.
func _loco_targets() -> Dictionary:
	if bow_mode and (bow_held or bow_rec > 0.0) and clips.has("b_awalk"):
		# apuntando: piernas de andar apuntando hasta el paso vivo y de ahí las de correr (el tronco lo lleva el clip de apuntar)
		var run_k := smoothstep(3.0, 5.0, speed)
		var a := _dir_targets("aloco", "b_idle")
		var r := _dir_targets("loco", "b_idle")
		var out := {}
		for t in a: out[t] = float(a[t]) * (1.0 - run_k)
		for t in r: out[t] = float(out.get(t, 0.0)) + float(r[t]) * run_k
		return out
	if crouch and clips.has(_style() + "_cidle"):
		return _dir_targets("cloco", _style() + "_cidle")
	var fight := _dir_targets("loco", _style() + "_idle")
	if unarmed and clips.has("u_calm"): # sin arma: relajado el idle y el paso de Mixamo, en guardia de boxeo tras golpear
		var calm := _dir_targets("loco", "u_calm")
		var mix := {}
		for t in fight:
			mix[t] = float(fight[t]) * fight_k
		for t in calm:
			mix[t] = float(mix.get(t, 0.0)) + float(calm[t]) * (1.0 - fight_k)
		return mix
	if fight_k >= .999 or not clips.has("e_idle"):
		return fight
	var relax := _relax_targets()
	var want := {}
	for t in fight:
		want[t] = float(fight[t]) * fight_k
	for t in relax:
		want[t] = float(want.get(t, 0.0)) + float(relax[t]) * (1.0 - fight_k)
	return want

## Relajado el cuerpo avanza siempre hacia donde mira (la velocidad gira con él, combat_viewer.gd): solo el paso hacia
## delante del juego. Los pasos de combate (con su guardia y su espada) no entran aunque un giro cerrado lo deje un instante de lado.
func _relax_targets() -> Dictionary:
	var want := {"e_idle": 1.0 - smoothstep(.12, .5, speed)}
	var moving := 1.0 - float(want.e_idle)
	if moving <= 0.0:
		return want
	var tw := _tier_weights()
	for t in tw:
		want[t] = float(tw[t]) * moving
	return want

## Reparto por velocidad entre andar, trote, carrera y esprint (entre los dos que la rodean).
func _tier_weights() -> Dictionary:
	var have := []
	var at := []
	for i in TIERS.size():
		if clips.has(TIERS[i]):
			have.append(TIERS[i])
			at.append(TIER_AT[i])
	var out := {}
	if have.is_empty():
		return out
	if speed <= float(at[0]):
		out[have[0]] = 1.0
		return out
	for i in range(have.size() - 1):
		if speed < float(at[i + 1]):
			var f := smoothstep(float(at[i]), float(at[i + 1]), speed)
			out[have[i]] = 1.0 - f
			out[have[i + 1]] = f
			return out
	out[have[-1]] = 1.0
	return out

## Idle + pasos de un juego de clips (combate "loco" o agachado "cloco") según el sentido y la velocidad.
func _dir_targets(lk: String, idle_tag: String) -> Dictionary:
	var want := {}
	var moving := smoothstep(.12, .5, speed)
	if clips.has(idle_tag):
		want[idle_tag] = 1.0 - moving
	if moving <= 0.0:
		return want
	var u := Vector2(local_vel.x, local_vel.z).normalized()
	var run := smoothstep(1.4, 2.2, speed) if lk == "cloco" else smoothstep(3.0, 5.0, speed)
	var cand := {}
	var sum := 0.0
	for tag in clips:
		var d: Dictionary = clips[tag]
		if String(d.kind) != lk:
			continue
		var w := pow(maxf(0.0, (d.dir as Vector2).dot(u)), 1.6) * (run if d.run else 1.0 - run)
		if String(d.style) != mx_style and String(d.style) != "any":
			# el otro estilo solo entra si el actual no cubre ese sentido y velocidad
			var covered := false
			for t2 in clips:
				var e: Dictionary = clips[t2]
				if String(e.kind) == "loco" and String(e.style) == mx_style and bool(e.run) == bool(d.run) and (e.dir as Vector2).dot(d.dir) > .7:
					covered = true
			if covered:
				w = 0.0
		cand[tag] = w
		sum += w
	if sum < .0001: # correr hacia un lado o atrás: no hay clip, vale el de andar
		for tag in clips:
			var d2: Dictionary = clips[tag]
			if String(d2.kind) == lk and not d2.run and String(d2.style) == mx_style:
				cand[tag] = pow(maxf(0.0, (d2.dir as Vector2).dot(u)), 1.6)
				sum += cand[tag]
	if sum < .0001: # estilo sin ese sentido (dos manos hacia atrás): el otro estilo
		for tag in clips:
			var d3: Dictionary = clips[tag]
			if String(d3.kind) == lk and not d3.run:
				cand[tag] = pow(maxf(0.0, (d3.dir as Vector2).dot(u)), 1.6)
				sum += cand[tag]
	for tag in cand:
		if sum > .0001:
			want[tag] = float(cand[tag]) / sum * moving
	return want

func _sample(tag: String, phase01: float, acc: Dictionary, w: float, hips_pos: Array) -> void:
	var d: Dictionary = clips[tag]
	var t := _clip_t(d, phase01)
	var damp: Dictionary = d.get("damp", {})
	var no_arms := unarmed and String(d.style) in ["1h", "2h"] # sin arma, los pasos de espada no traen sus brazos: los pone la guardia
	for b in d.rot:
		if bool(d.get("legs_only", false)) and b not in LEGS:
			continue
		if no_arms and b in ARMS:
			continue
		var q: Quaternion = (d.anim as Animation).rotation_track_interpolate(int(d.rot[b]), t)
		if not damp.is_empty():
			q = _clip_q(d, b, t)
		if acc.has(b):
			var a: Array = acc[b] # [quat, peso acumulado]
			var tot: float = a[1] + w
			acc[b] = [(a[0] as Quaternion).slerp(q, w / tot), tot]
		else:
			acc[b] = [q, w]
	if int(d.pos) >= 0:
		hips_pos[0] += (d.anim as Animation).position_track_interpolate(int(d.pos), t) * w
		hips_pos[1] += w

func _atk_tag(attack: Dictionary) -> String:
	var pre := "g_" if two_hand else "s_"
	var key := String(attack.ty)
	if key.begins_with("x_"): return key.substr(2) # clip directo por nombre (pruebas)
	if unarmed:
		var fk := "sp" if bool(attack.get("big", false)) else ("sl2" if key == "sl" and float(attack.side) < 0.0 else key)
		var ft: String = FISTS.get(fk, "u_jab")
		if fk == "sp" and float(attack.side) < 0.0: # golpe fuerte por el lado izquierdo: patada alta
			ft = "u_kick2"
		return ft if clips.has(ft) else String(FIST_ALT.get(ft, "u_jab"))
	if bool(attack.get("big", false)): key = "sp" # ataque especial (golpe fuerte)
	elif key == "sl" and float(attack.side) < 0.0:
		key = "sl2"
	if key not in ["sl", "sl2", "ov", "pk", "sp"]:
		key = "sl"
	if two_hand and TWO_ATK.has(key) and clips.has(TWO_ATK[key]) and not _dbg("MX_NOTWOATK"):
		return TWO_ATK[key]
	var tag := pre + key
	return tag if clips.has(tag) else pre + key.trim_suffix("2")

func animate(attack: Dictionary, guard: bool) -> void:
	# 1) todo al reposo (los huesos auxiliares: giros, codos, rodillas, armadura… se quedan así) y el puño cerrado
	for i in base.size():
		skeleton.set_bone_pose(i, base[i])
	for i in finger_pose:
		skeleton.set_bone_pose_rotation(int(i), finger_pose[i])
	# 2) desplazamiento: idle + andar/correr/pasos, mezclados con pesos que se mueven poco a poco
	crouch_w = move_toward(crouch_w, 1.0 if crouch else 0.0, dt_ * CROUCH_FADE)
	var swinging := float(attack.t) > 0.0 and float(attack.t) < float(attack.dur)
	fight_hold = COMBAT_HOLD if swinging or guard else maxf(0.0, fight_hold - dt_)
	var fk := 1.0 if fight_hold > 0.0 or bow_mode else 0.0 # con el arco no hay paso relajado: siempre sus clips
	fight_k = move_toward(fight_k, fk, dt_ * (COMBAT_IN if fk > fight_k else COMBAT_OUT))
	var want := _loco_targets()
	var total := 0.0
	for tag in clips:
		if String(clips[tag].kind) == "atk":
			continue
		loco_w[tag] = move_toward(float(loco_w.get(tag, 0.0)), float(want.get(tag, 0.0)), dt_ * LOCO_FADE)
		total += float(loco_w[tag])
	if total < .001: # primer fotograma: arranca en idle
		var it := "e_idle" if clips.has("e_idle") else _idle_tag()
		loco_w[it] = 1.0
		total = 1.0
	# fase común: cada clip aporta su ritmo propio (1/duración) y el total se acelera o frena según la velocidad real
	var rate := 0.0
	var freq := 0.0
	var move_share := 0.0
	var run_share := 0.0
	var calm_share := 0.0
	for tag in loco_w:
		if not clips.has(tag):
			continue
		var w := float(loco_w[tag]) / total
		if _is_move(String(clips[tag].kind)):
			rate += w * float(clips[tag].nat)
			freq += w / float(clips[tag].len)
			move_share += w
		if tag in RUN_TIERS:
			run_share += w
		elif tag == "e_walk" or tag == "e_idle":
			calm_share += w
	if move_share > .001:
		var top := 4.0 if crouch else 1.6 # agachado y corriendo, el paso bajo se acelera mucho (no hay clip de carrera agachada)
		loco_phase = fposmod(loco_phase + dt_ * freq / move_share * clampf(speed / maxf(rate / move_share, .3), .5, top), 1.0)
	idle_t += dt_
	var pose := {}
	var hp := [Vector3.ZERO, 0.0]
	for tag in loco_w:
		var w := float(loco_w[tag]) / total
		if w <= .001 or not clips.has(tag):
			continue
		var ph := fposmod(idle_t / float(clips[tag].len), 1.0) if String(clips[tag].kind) in ["idle", "cidle"] else loco_phase
		_sample(tag, ph, pose, w, hp)
	# tronco y brazos que ningún clip de desplazamiento trae (pasos laterales y agachados): los del idle, de pie o agachado según crouch_w
	var idle_pose := {}
	var stand_tag := _style() + "_idle"
	var low_tag := _style() + "_cidle"
	var calm_tag := "u_calm" if unarmed and clips.has("u_calm") else "e_idle"
	if clips.has(calm_tag) and fight_k < .999: # relajado: el tronco del idle del juego (sin arma, el idle de Mixamo)
		_sample(calm_tag, idle_t / float(clips[calm_tag].len), idle_pose, 1.0, [Vector3.ZERO, 0.0])
		_sample(stand_tag, idle_t / float(clips[stand_tag].len), idle_pose, fight_k / maxf(.001, 1.0 - fight_k), [Vector3.ZERO, 0.0])
	else:
		_sample(stand_tag, idle_t / float(clips[stand_tag].len), idle_pose, 1.0, [Vector3.ZERO, 0.0])
	if crouch_w > .001 and clips.has(low_tag):
		_sample(low_tag, idle_t / float(clips[low_tag].len), idle_pose, crouch_w / maxf(.001, 1.0 - crouch_w), [Vector3.ZERO, 0.0])
	for b in idle_pose:
		if not pose.has(b):
			pose[b] = idle_pose[b]
	var hips_pos: Vector3 = (hp[0] / float(hp[1])) if float(hp[1]) > 0.0 else skeleton.get_bone_rest(_hips).origin
	# 3) golpe: el clip entra y sale con un fundido; en movimiento solo manda de la cadera para arriba
	var aw := 0.0
	var atk_pose := {}
	var ahp := [Vector3.ZERO, 0.0]
	var tag_a := ""
	var bow_pose := {}
	var baw := _bow_pose(bow_pose)
	var run_lean := smoothstep(2.0, 5.0, speed)
	if mx_attacks and not guard and float(attack.t) > 0.0 and float(attack.t) < float(attack.dur):
		tag_a = _atk_tag(attack)
	# otro golpe encima del anterior (cadena o finta) o golpe cortado (Q): se parte de la pose de este momento
	var started := tag_a != "" and (tag_a != prev_tag or float(attack.t) < prev_t - .0001)
	if started:
		atk_chain = prev_aw > .05
	if (started and atk_chain) or (tag_a == "" and prev_aw > .2):
		xf_pose = last_out.duplicate()
		xf_hips = last_hips
		xf = 1.0
	if clips.has(tag_a):
		var u := clampf(float(attack.t) / float(attack.dur), 0.0, 1.0)
		aw = (1.0 if atk_chain else smoothstep(0.0, FADE_IN, u)) * (1.0 - smoothstep(float(OUT_FROM.get(tag_a, 1.0 - FADE_OUT)) if two_hand and not unarmed else 1.0 - FADE_OUT, 1.0, u))
		_sample(tag_a, u, atk_pose, 1.0, ahp)
		if _proc_kind(tag_a) != "": # a dos manos manda la trayectoria propia, no el clip
			atk_pose = {}
			ahp = [Vector3.ZERO, 0.0]
	prev_tag = tag_a
	free_left = two_hand and not unarmed and tag_a.begins_with("w_") and aw > 0.0 # clips UAL de espada (una mano): la izquierda sigue al clip, sin agarrar
	lg_clip = tag_a.begins_with("g_") or tag_a.begins_with("c_g2") or tag_a.begins_with("m_") # el clip trae sus dos manos; los w_ (UAL, una mano) solo la derecha
	pure_now = two_hand and not unarmed and not bow_mode and (tag_a.begins_with("g_") or tag_a.begins_with("c_g2") or tag_a.begins_with("w_") or tag_a.begins_with("m_")) and aw > 0.0 and not _dbg("MX_CORR") # clips del espadón: se reproducen tal cual, sin IK ni límites (traen su propio agarre a dos manos)
	prev_t = float(attack.t)
	prev_aw = aw
	var xk := smoothstep(0.0, 1.0, xf)
	var still := 0.0 if tag_a in NO_TURN else (1.0 - move_share) * (1.0 - crouch_w) # agachado el golpe tampoco mueve las piernas: se queda abajo # la estocada es siempre como andando: solo el tronco, la cadera y las piernas no giran
	for b in BONES:
		var bi := skeleton.find_bone(b)
		var q: Quaternion = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
		if pose.has(b):
			q = pose[b][0]
		if aw > 0.0 and atk_pose.has(b) and not (tag_a in ARMLESS and b in ARMS and two_hand and not unarmed):
			var wb := aw * (still if b in LEGS else (HEAD_K if b == "Neck" or b == "Head" else 1.0)) # la cabeza apenas sigue al clip: así no cabecea con el golpe
			if TORSO_K.has(tag_a) and b in ["Hips", "Spine", "Chest"] and not _dbg("MX_RAW") and not pure_now:
				wb *= float(TORSO_K[tag_a])
			if two_hand and not unarmed and (b == "Shoulder.L" or b == "Shoulder.R") and not _dbg("MX_RAW") and not pure_now:
				wb *= CLAV_K
			if LEG_K.has(tag_a) and b in LEGS and not _dbg("MX_RAW") and not pure_now:
				wb *= float(LEG_K[tag_a])
			q = q.slerp(atk_pose[b][0], wb)
		if baw > 0.0 and bow_pose.has(b) and b != "Hips" and b not in LEGS:
			q = q.slerp(bow_pose[b][0], baw)
		elif baw > 0.0 and bow_pose.has(b) and b == "Hips":
			q = q.slerp(bow_pose[b][0], baw * AIM_HIPS * run_lean) # corriendo, la cadera inclinada del clip tuerce el tronco de apuntar
		if xk > 0.0 and xf_pose.has(b):
			q = q.slerp(xf_pose[b], xk)
		last_out[b] = q
		skeleton.set_bone_pose_rotation(bi, q)
	var hpos := hips_pos
	if aw > 0.0 and int(ahp[1]) > 0:
		hpos = hips_pos.lerp(ahp[0] / float(ahp[1]), aw * still * (1.0 if _dbg("MX_RAW") else float(LEG_K.get(tag_a, 1.0))))
	if HIPS_FLAT.has(tag_a) and aw > 0.0:
		var dl: Vector3 = hpos - hips_pos
		var fl: Array = HIPS_FLAT[tag_a]
		var plan: Vector3 = fwd_axis * dl.dot(fwd_axis) + left_axis * dl.dot(left_axis)
		hpos = hips_pos + plan * float(fl[0]) + (dl - plan) * float(fl[1])
	if xk > 0.0:
		hpos = hpos.lerp(xf_hips, xk)
	last_hips = hpos
	xf = maxf(0.0, xf - dt_ / XFADE_T)
	skeleton.set_bone_pose_position(_hips, hpos)
	if aw > 0.0 and (tag_a in NO_TURN or (two_hand and tag_a in HEAD_FWD and not pure_now)): # la cabeza sigue mirando al frente de la cadera aunque el tronco gire con el golpe
		var hi := skeleton.find_bone("Head")
		var hq := skeleton.get_bone_global_pose(hi).basis.get_rotation_quaternion()
		var pq := skeleton.get_bone_global_pose(skeleton.get_bone_parent(hi)).basis.get_rotation_quaternion()
		var tw := Quaternion(0.0, hq.y, 0.0, hq.w).normalized()
		var sw := hq * tw.inverse()
		if two_hand: sw = Quaternion.IDENTITY.slerp(sw, lerpf(1.0, HEAD_SWING, aw)) # a dos manos la cabeza tampoco se ladea ni cabecea con el tronco
		var hp_q := skeleton.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
		var tw_h := Quaternion(0.0, hp_q.y, 0.0, hp_q.w).normalized()
		var fwd := tw.slerp(tw_h, aw * HEAD_FRONT) * sw
		skeleton.set_bone_pose_rotation(hi, pq.inverse() * fwd)
	combat_w = aw
	mx_w = move_share
	# 4) los pies no atraviesan el suelo (en un salto del clip se deja subir)
	_ground_fix(0.0 if tag_a in PINNED else aw * still, 60.0 if tag_a in PINNED and aw > 0.0 else 20.0) # solo los golpes que mueven las piernas pueden saltar; agachado o andando el pie sigue pegado al suelo
	if aw > 0.0 and _proc_kind(tag_a) != "":
		_proc2h(_proc_kind(tag_a), attack, aw)
	_capture_arms()
	if aw > 0.0 and two_hand and not unarmed and not bow_mode and _proc_kind(tag_a) == "" and not _dbg("MX_NOLIMIT") and tag_a not in ARMLESS and not pure_now:
		_limit_hands(aw)
	if two_hand and not unarmed and not bow_mode and not _dbg("MX_NOANAT") and not pure_now and (aw > 0.0 or lgrip_w > .3):
		_anatomy(maxf(aw, lgrip_w))
	else:
		r_filt = false
		twist_ok = {"R": false, "L": false}
	# 5) relajado, como en el juego: al trotar o correr la espada va invertida; al andar o quieto la muñeca baja la hoja
	if aw > 0.0 or run_share < .3:
		rev_on = false
	elif run_share > .65:
		rev_on = true
	turnw = move_toward(turnw, 0.0 if rev_on else 1.0, dt_ / (.1 if aw > 0.0 else .22))
	var carry := turnw * calm_share * (1.0 - aw)
	if carry > .001 and not unarmed and not bow_mode:
		var g := skeleton.get_bone_global_pose(_hand)
		var now := (g.basis * ElfSkin.GRIP_AXIS).normalized()
		var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(now, CARRY_DIR.normalized()), carry))
		var local := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_hand)).basis.inverse() * turn * g.basis
		skeleton.set_bone_pose_rotation(_hand, local.get_rotation_quaternion())
	var reverse := (1.0 - turnw) * clampf(run_share + calm_share, 0.0, 1.0)
	_slew_arm("R", aw)
	# 6) la espada, pegada a la mano ya colocada
	sword.visible = not unarmed and not bow_mode
	elvish.visible = not two_hand or _dbg("MX_OLDSWORD")
	mandoble.visible = two_hand and not _dbg("MX_OLDSWORD")
	var hand := skeleton.get_bone_global_pose(_hand)
	sword.transform = hand * Stance.flip(Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame, reverse)
	if (_dbg("MX_HANDSWORD") or (pure_now and lg_clip)) and two_hand and not unarmed and not bow_mode: # prueba: la espada sigue las DOS manos del clip (eje de la izquierda a la derecha), sin IK ni límites
		var hl := Stance._g(skeleton, "Hand.L").origin
		var hr := hand.origin
		var ax := hr - hl
		if ax.length() > .03:
			var zz := ax.normalized()
			var yy := (hand.basis.y - zz * hand.basis.y.dot(zz)).normalized()
			var bs := Basis(yy.cross(zz).normalized(), yy, zz)
			var gf := Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame
			var by_hands := Transform3D(bs, hr) * gf
			var by_hand := sword.transform # orientación solo con la mano derecha, cuando las dos están casi juntas el eje entre ellas no es fiable
			var kk := smoothstep(.04, .09, ax.length())
			sword.transform = Transform3D(by_hand.basis.get_rotation_quaternion().slerp(by_hands.basis.get_rotation_quaternion(), kk), by_hands.origin.lerp(by_hand.origin, 1.0 - kk))
	# 7) a dos manos el puño izquierdo agarra el mango debajo del derecho (los clips de Mixamo traen otra espada)
	lgrip_w = move_toward(lgrip_w, 1.0 if two_hand and not unarmed and not bow_mode and reverse < .05 and not free_left and (fight_k > .5 or aw > 0.0 or crouch_w > .5) else 0.0, dt_ * 6.0)
	if lgrip_w > .001 and not _dbg("MX_HANDSWORD"):
		_left_grip(lgrip_w)
	elif unarmed or pure_now or (two_hand and not bow_mode): # sin arma, o a dos manos con el clip tal cual (no trae dedos): los dos puños cerrados
		Stance._mirror_fingers(skeleton, lfingers)
	_slew_arm("L", aw)
	if _dbg("MX_ANAT"): _anat_stats()
	_bow_attach(baw)
	_arrows_step()

var pure_now := false
var lg_clip := false
var free_left := false
var slew_prev := {}
const SLEW_DPS := 3600.0 # ° por segundo que puede girar una articulación del brazo: un vuelco de 150° de un fotograma se reparte en varios

## Tope de velocidad de las articulaciones del brazo a dos manos: ningún salto del clip o de la IK llega a la pantalla.
func _slew_arm(side: String, aw_: float) -> void:
	var on := not _dbg("MX_NOSLEW") and not pure_now and two_hand and not unarmed and not bow_mode and (aw_ > 0.0 or lgrip_w > .3)
	for n in ["UpperArm.", "Forearm.", "Hand."]:
		var bi := skeleton.find_bone(n + side)
		if bi < 0: continue
		var q := skeleton.get_bone_pose_rotation(bi)
		if on and slew_prev.has(bi):
			var pq: Quaternion = slew_prev[bi]
			var ang := q.angle_to(pq)
			var lim := deg_to_rad(SLEW_DPS) * dt_
			if ang > lim:
				q = pq.slerp(q, lim / ang)
				skeleton.set_bone_pose_rotation(bi, q)
		slew_prev[bi] = q

func _proc_kind(tag: String) -> String:
	if not proc_on or not two_hand or unarmed or bow_mode or not tag.begins_with("g_"):
		return ""
	var k := tag.substr(2).trim_suffix("2")
	return k if PROC2.has(k) else ""

static func _ease_in(x: float) -> float:
	return x * x

static func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)

## Pose del golpe en u (0..1 del swing): [posición, dirección, giro, inclinación]. Preparación suave, tajo que acelera y frena, y recuperación.
func _proc_pose(kind: String, A: Dictionary, sd: float) -> Array:
	var u := clampf(float(A.t) / float(A.dur), 0.0, 1.0)
	var a := float(A.wu) / float(A.dur)
	var b := (float(A.wu) + float(A.rl)) / float(A.dur)
	var k: Array = PROC2[kind]
	var from: Array
	var to: Array
	var f: float
	if u < a:
		from = GUARD2
		to = k[0]
		f = smoothstep(0.0, 1.0, u / maxf(a, .001))
	elif u < (a + b) * .5:
		from = k[0]
		to = k[1]
		f = _ease_in((u - a) / maxf((b - a) * .5, .001))
	elif u < b:
		from = k[1]
		to = k[2]
		f = _ease_out((u - (a + b) * .5) / maxf((b - a) * .5, .001))
	else:
		from = k[2]
		to = GUARD2
		f = smoothstep(0.25, 1.0, (u - b) / maxf(1.0 - b, .001)) # un momento de remate antes de volver a guardia
	var pos: Vector3 = (from[0] as Vector3).lerp(to[0], f)
	var dir: Vector3 = (from[1] as Vector3).normalized().slerp((to[1] as Vector3).normalized(), f)
	pos.x *= sd
	dir.x *= sd
	return [pos, dir, lerpf(float(from[2]), float(to[2]), f) * -sd * -1.0, lerpf(float(from[3]), float(to[3]), f)]

## Pone el tronco y los dos brazos del golpe a dos manos (peso w); la espada se coloca luego pegada al puño derecho.
func _proc2h(kind: String, A: Dictionary, w: float) -> void:
	var sd := -1.0 if float(A.side) < 0.0 else 1.0
	var ps := _proc_pose(kind, A, sd)
	var chest_rest := skeleton.get_bone_global_rest(skeleton.find_bone("Chest")).basis
	# 1) giro e inclinación del tronco (el pecho y el lomo se reparten el ángulo)
	for n in ["Spine", "Chest"]:
		var turn := Basis(Vector3.UP, float(ps[2]) * w * .5) * Basis(left_axis, float(ps[3]) * w * .5)
		Stance._set_basis(skeleton, n, turn * Stance._g(skeleton, n).basis)
		last_out[n] = skeleton.get_bone_pose_rotation(skeleton.find_bone(n))
	var ch := Stance._g(skeleton, "Chest")
	var delta := ch.basis * chest_rest.inverse()
	var rel := func(v: Vector3) -> Vector3: return delta * (left_axis * v.x + Vector3.UP * v.y + fwd_axis * v.z)
	var dir: Vector3 = (rel.call(ps[1]) as Vector3).normalized()
	var xs := Vector3.UP.cross(dir)
	if xs.length() < .2:
		xs = fwd_axis.cross(dir)
	xs = xs.normalized()
	var sw := Transform3D(Basis(xs, dir.cross(xs), dir), ch.origin + rel.call(ps[0]))
	var hand_t := sw * (Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame).affine_inverse()
	var keep := {}
	for n in ["UpperArm.R", "Forearm.R", "Hand.R", "Bracer.R"]:
		var bi := skeleton.find_bone(n)
		if bi >= 0: keep[bi] = skeleton.get_bone_pose_rotation(bi)
	for i in 2:
		Stance._ik(skeleton, "UpperArm.R", "Forearm.R", "Hand.R", hand_t.origin, delta * Vector3(-1.0, -.6, -.4))
		Stance._turn_arm(skeleton, "R", hand_t.basis)
	for bi in keep:
		var q := (keep[bi] as Quaternion).slerp(skeleton.get_bone_pose_rotation(bi), w)
		skeleton.set_bone_pose_rotation(bi, q)
		last_out[skeleton.get_bone_name(bi)] = q

## Límites anatómicos a dos manos: el puño derecho (que lleva la espada) nunca va por detrás del pecho, no atraviesa el tronco y se queda al alcance
## de los dos hombros (la izquierda agarra el mango 8,5 cm más abajo). Si el clip se pasa, se lleva el puño al punto válido más cercano hacia el centro
## y el brazo derecho se recoloca por IK con la misma orientación de mano. Con el puño bien colocado la izquierda ya no tiene que estirarse.
const H_REACH := .54 # m desde el hombro (brazo + antebrazo = 0,53; la izquierda ya agarra con el codo algo flexionado)
const H_CENTER := Vector3(-0.05, 0.0, 0.38) # punto seguro hacia el que se recoge el puño
func _limit_hands(w: float) -> void:
	var ci := skeleton.find_bone("Chest")
	var ch := Stance._g(skeleton, "Chest")
	var delta := ch.basis * skeleton.get_bone_global_rest(ci).basis.inverse()
	var inv := delta.inverse()
	var to_loc := func(v: Vector3) -> Vector3:
		var l: Vector3 = inv * v
		return Vector3(l.dot(left_axis), l.y, l.dot(fwd_axis))
	var to_mod := func(v: Vector3) -> Vector3: return delta * (left_axis * v.x + Vector3.UP * v.y + fwd_axis * v.z)
	var hand := Stance._g(skeleton, "Hand.R")
	var grip := hand * Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame
	var p0: Vector3 = to_loc.call(grip.origin - ch.origin)
	var a: Vector3 = to_loc.call(grip.basis.z)
	var p := p0
	var zmin := lerpf(.10, .03, smoothstep(.25, .6, p.y)) # las manos nunca se van atrás: ni la derecha ni la izquierda (la hoja manda hacia atrás en la preparación del vertical)
	p.z = maxf(p.z, maxf(zmin, zmin + a.z * GRIP2))
	p.x = clampf(p.x, -.50, .12) # ni más allá del hombro izquierdo (el tajo acababa con los brazos cruzados sobre el pecho)
	if absf(p.y) < .38: # fuera del tronco (elipse de 20 × 14 cm)
		var e := Vector2(p.x / .21, p.z / .15)
		if e.length() < 1.0:
			e = e.normalized() if e.length() > .01 else Vector2(0, 1)
			p.x = e.x * .21 * 1.08
			p.z = maxf(e.y * .15 * 1.08, p.z)
	var sh_r := Vector3(-.2, .17, -.03)
	var sh_l := Vector3(.2, .17, -.03)
	for i in 24: # al alcance de los dos hombros
		if p.distance_to(sh_r) <= H_REACH and (p - a * GRIP2).distance_to(sh_l) <= H_REACH:
			break
		p = p.lerp(Vector3(H_CENTER.x, clampf(p.y, -.15, .55), H_CENTER.z), .1) # se recoge hacia el centro SIN bajar: la preparación por encima de la cabeza se conserva
	if p.distance_to(p0) < .003:
		return
	var target: Vector3 = hand.origin + (to_mod.call(p) as Vector3) - (to_mod.call(p0) as Vector3)
	var keep := {}
	for n in ["UpperArm.R", "Forearm.R", "Hand.R", "Bracer.R"]:
		var bi := skeleton.find_bone(n)
		if bi >= 0: keep[bi] = skeleton.get_bone_pose_rotation(bi)
	for i in 2:
		Stance._ik(skeleton, "UpperArm.R", "Forearm.R", "Hand.R", target, delta * Vector3(-1.0, -.6, -.4))
		Stance._turn_arm(skeleton, "R", hand.basis)
	for bi in keep:
		var q := (keep[bi] as Quaternion).slerp(skeleton.get_bone_pose_rotation(bi), minf(1.0, w * 3.0))
		skeleton.set_bone_pose_rotation(bi, q)
		last_out[skeleton.get_bone_name(bi)] = q

## IK del brazo izquierdo al mango: el puño es el derecho reflejado, con el mismo eje y los nudillos hacia el mismo lado. Un puño sobre un cilindro puede girar
## libremente alrededor del mango: se elige el giro que menos dobla la muñeca, y la mano se desliza por la empuñadura si el brazo no llega.
const LG2_MAX := .14 # m: lo más abajo del mango que agarra la izquierda (la empuñadura mide ~28 cm y el pomo cae a 19)
var lroll := 0.0
var lsw := 0.0 # giro del plano del codo izquierdo (rad)
var lg2 := GRIP2
var lgrip_at := Vector3.ZERO
func _elbow_est(S: Vector3, T: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := clampf(S.distance_to(T), absf(l1 - l2) + .001, l1 + l2 - .001)
	var u := (T - S).normalized()
	var aa := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var hh := sqrt(maxf(0.0, l1 * l1 - aa * aa))
	var p := (pole - u * pole.dot(u))
	p = p.normalized() if p.length() > 1e-4 else Vector3.UP
	return [S + u * aa + p * hh, S + u * d]

func _left_grip(w: float, commit := true) -> void:
	var arm := ["UpperArm.L", "Forearm.L", "Hand.L", "Bracer.L"]
	var keep := {}
	for n in arm:
		var b := skeleton.find_bone(n)
		if b >= 0: keep[b] = skeleton.get_bone_pose_rotation(b)
	for r in lfingers:
		var l: int = lfingers[r][1]
		if l >= 0: keep[l] = skeleton.get_bone_pose_rotation(l)
	var a := sword.transform.basis.z.normalized()
	var k := skeleton.get_bone_global_pose(_hand).basis * ElfSkin.GRIP_KNUCKLE
	var want0 := Stance._frame(a, k) * Stance._frame(_lgrip[0], _lgrip[1]).transposed()
	var c2: Vector3 = _lgrip[2]
	var grip: Vector3 = sword.transform.origin
	var S := Stance._g(skeleton, "UpperArm.L").origin
	var l1 := Stance._rest(skeleton, "UpperArm.L").origin.distance_to(Stance._rest(skeleton, "Forearm.L").origin)
	var l2 := Stance._rest(skeleton, "Forearm.L").origin.distance_to(Stance._rest(skeleton, "Hand.L").origin)
	var pole := _chest_delta() * Vector3(1.0, -.6, -.4) # el plano del codo va con el pecho (en coordenadas del mundo se volvía degenerado al girar el cuerpo)
	var reach := (l1 + l2) * .985
	if pure_now and lg_clip: # clip del espadón: la mano izquierda ya está casi en el mango; solo se acerca, con su propia orientación y el codo donde lo puso el clip (sin búsquedas ni saltos)
		var hl := Stance._g(skeleton, "Hand.L")
		var el := Stance._g(skeleton, "Forearm.L").origin
		var at_p: Vector3 = grip - a * GRIP2 - hl.basis * (want0.inverse() * (want0 * c2)) if false else grip - a * GRIP2 - hl.basis * (want0.transposed() * (want0 * c2))
		lgrip_at = at_p
		var ul2 := (at_p - S).normalized()
		var pe := (el - S)
		var pl2 := pe - ul2 * pe.dot(ul2)
		pl2 = pl2.normalized() if pl2.length() > 1e-4 else Vector3.UP
		_arm_ik("L", at_p, hl.basis, pl2, false, false)
		lgrip_err = (Stance._g(skeleton, "Hand.L").origin - at_p).length()
		Stance._mirror_fingers(skeleton, lfingers)
		if w < .999:
			for b in keep:
				skeleton.set_bone_pose_rotation(b, (keep[b] as Quaternion).slerp(skeleton.get_bone_pose_rotation(b), w))
		return
	# 1) cuánto se baja por el mango para llegar
	var g2 := GRIP2
	var dmin := 1e9
	for cand in [GRIP2, .075, .10, .115, .13, LG2_MAX]: # el primero que llega; si ninguno, el que más se acerca
		var dd := S.distance_to(grip - a * cand - want0 * c2)
		if dd <= reach:
			g2 = cand
			break
		if dd < dmin:
			dmin = dd
			g2 = cand
	var g2_use := g2
	if commit:
		lg2 = lerpf(lg2, g2, 1.0 - exp(-dt_ * (16.0 if g2 > lg2 else 6.0)))
		g2_use = lg2
	# 2) giro del puño alrededor del mango y giro del plano del codo: los que menos doblan la muñeca (sin meter el codo en el cuerpo y con preferencia por seguir cerca de lo anterior)
	_hand_axis("L")
	var th0: float = _wrist0["L"]
	if commit:
		var fr := _body_frame()
		var best := lroll
		var best_sw := lsw
		var best_cost := 1e9
		for i in range(-11, 12):
			var phi := deg_to_rad(i * 10.0)
			var wn := Basis(a, phi) * want0
			var at_p := grip - a * g2_use - wn * c2
			var d := clampf(S.distance_to(at_p), absf(l1 - l2) + .001, l1 + l2 - .001)
			var u := (at_p - S).normalized()
			var aa := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
			var hh := sqrt(maxf(0.0, l1 * l1 - aa * aa))
			var p0 := pole - u * pole.dot(u)
			p0 = p0.normalized() if p0.length() > 1e-4 else Vector3.UP
			var T := S + u * d
			var hv: Vector3 = wn * (_ha_local["L"] as Vector3)
			for j in range(-6, 7):
				var psi := deg_to_rad(j * 20.0)
				var E := S + u * aa + p0.rotated(u, psi) * hh
				var th := (T - E).angle_to(hv)
				var cost := maxf(0.0, th - th0 - .44) + 6.0 * _push(E, fr, 3).length() + .25 * absf(phi - lroll) + .15 * absf(psi - lsw)
				if cost < best_cost:
					best_cost = cost
					best = phi
					best_sw = psi
		lroll = lerpf(lroll, best, 1.0 - exp(-dt_ * 8.0))
		lsw = lerpf(lsw, best_sw, 1.0 - exp(-dt_ * 8.0))
	var want := Basis(a, lroll) * want0
	var at: Vector3 = grip - a * g2_use - want * c2
	lgrip_at = at
	var ul := (at - S).normalized()
	var pl := pole - ul * pole.dot(ul)
	pl = (pl.normalized() if pl.length() > 1e-4 else Vector3.UP).rotated(ul, lsw)
	_arm_ik("L", at, want, pl, commit, false)
	lgrip_err = (Stance._g(skeleton, "Hand.L").origin - at).length()
	Stance._mirror_fingers(skeleton, lfingers)
	if w < .999:
		for b in keep:
			skeleton.set_bone_pose_rotation(b, (keep[b] as Quaternion).slerp(skeleton.get_bone_pose_rotation(b), w))

# ---- anatomía: ni las manos, ni los codos, ni la espada atraviesan el cuerpo (torso, cabeza, piernas)
const BODY_M := .02 # m de margen alrededor del cuerpo
const TORSO_R := Vector3(.21, .17, .14) # semiejes del tronco: izquierda, arriba, delante
const HEAD_R := .12
const LEG_RAD := .085
var anat := {} # estadísticas de la última pose (MX_ANAT=1): penetración máxima en m y giros de muñeca en grados
func _body_frame() -> Dictionary:
	var sk := skeleton
	var P := func(n: String) -> Vector3: return Stance._g(sk, n).origin
	var ci := sk.find_bone("Chest")
	var delta := Stance._g(sk, "Chest").basis * sk.get_bone_global_rest(ci).basis.inverse()
	var head: Vector3 = P.call("Head")
	var neck: Vector3 = P.call("Neck")
	return {"torso": [P.call("Hips"), P.call("Spine"), P.call("Chest"), neck], "L": delta * left_axis, "F": delta * fwd_axis, "U": delta * Vector3.UP,
		"head": head + (head - neck).normalized() * .09,
		"legs": [[P.call("Thigh.L"), P.call("Shin.L")], [P.call("Shin.L"), P.call("Foot.L")], [P.call("Thigh.R"), P.call("Shin.R")], [P.call("Shin.R"), P.call("Foot.R")]]}

static func _seg_pt(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return a + ab * t

## Cuánto hay que desplazar p para sacarlo del cuerpo (cero si está fuera). what: 1 tronco, 2 cabeza, 4 piernas.
func _push(p: Vector3, fr: Dictionary, what := 7) -> Vector3:
	var best := Vector3.ZERO
	if what & 1:
		var t: Array = fr.torso
		for i in 3:
			var c := _seg_pt(t[i], t[i + 1], p)
			var d := p - c
			var q := Vector3(d.dot(fr.L) / (TORSO_R.x + BODY_M), d.dot(fr.U) / (TORSO_R.y + BODY_M), d.dot(fr.F) / (TORSO_R.z + BODY_M))
			var e := q.length()
			if e < 1.0:
				var v: Vector3 = d * (1.0 / e - 1.0) if e > .02 else (fr.F as Vector3) * (TORSO_R.z + BODY_M)
				if v.length() > best.length(): best = v
	if what & 2:
		var d2: Vector3 = p - (fr.head as Vector3)
		var e2 := d2.length() / (HEAD_R + BODY_M)
		if e2 < 1.0:
			var v2: Vector3 = d2 * (1.0 / e2 - 1.0) if e2 > .02 else (fr.F as Vector3) * (HEAD_R + BODY_M)
			if v2.length() > best.length(): best = v2
	if what & 4:
		for sg in fr.legs:
			var d3: Vector3 = p - _seg_pt(sg[0], sg[1], p)
			var e3 := d3.length() / (LEG_RAD + BODY_M)
			if e3 < 1.0 and e3 > .02:
				var v3 := d3 * (1.0 / e3 - 1.0)
				if v3.length() > best.length(): best = v3
	return best

func _grip_now() -> Transform3D:
	return Stance._g(skeleton, "Hand.R") * Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame

## Corrige el puño derecho (la espada va con él y el izquierdo la sigue): lo saca del cuerpo y gira la hoja alrededor del puño si la hoja lo atraviesa.
func _anatomy(w: float) -> void:
	var keep_l := {}
	for n in ["UpperArm.L", "Forearm.L", "Hand.L", "Bracer.L"]:
		var bl := skeleton.find_bone(n)
		if bl >= 0: keep_l[bl] = skeleton.get_bone_pose_rotation(bl)
	for r in lfingers:
		var lf: int = lfingers[r][1]
		if lf >= 0: keep_l[lf] = skeleton.get_bone_pose_rotation(lf)
	for it in 5:
		var hand := Stance._g(skeleton, "Hand.R")
		sword.transform = hand * Transform3D(Basis(Vector3(0, 0, 1), sword_roll), Vector3.ZERO) * grip_frame
		_left_grip(1.0, false) # la izquierda ya agarrando: así se ven también su codo y su antebrazo
		var fr := _body_frame()
		var gr := _grip_now()
		var o := gr.origin
		var a := gr.basis.z.normalized()
		var t := Vector3.ZERO
		for pt in [o, o - a * GRIP2, o + a * .06, Stance._g(skeleton, "Hand.L").origin]:
			var v := _push(pt, fr, 3)
			if v.length() > t.length(): t = v
		for sd in ["R", "L"]: # codos y antebrazos fuera del tronco y la cabeza: si el brazo no tiene sitio, se aparta toda la espada
			var el := Stance._g(skeleton, "Forearm." + sd).origin
			var ha := Stance._g(skeleton, "Hand." + sd).origin
			for pt2 in [el, (el + ha) * .5]:
				var v2 := _push(pt2, fr, 3)
				v2 *= 1.6
				if v2.length() > t.length(): t = v2
		var miss := lgrip_at - Stance._g(skeleton, "Hand.L").origin # la izquierda no llega: se acerca toda la espada a lo que alcanza
		if miss.length() > .006: t -= miss * .9
		var ch0 := fr.torso[2] as Vector3
		for sd2 in ["R", "L"]: # los codos no cruzan la línea media del cuerpo: el derecho no pasa al lado izquierdo ni el izquierdo al derecho
			var ex := (Stance._g(skeleton, "Forearm." + sd2).origin - ch0).dot(fr.L)
			if sd2 == "R" and ex > .06:
				t += (fr.L as Vector3) * -(ex - .06) * 2.5
			elif sd2 == "L" and ex < -.06:
				t += (fr.L as Vector3) * (-.06 - ex) * 1.6
		if t.length() > .15: t = t.normalized() * .15
		var rotv := Vector3.ZERO
		for s2 in [.15, .3, .45, .6, .75, .9, 1.05]:
			var v3 := _push(o + t + a * (s2 + .06), fr, 7)
			var vp := v3 - a * v3.dot(a)
			if vp.length() > .004:
				rotv += a.cross(vp).normalized() * (vp.length() / (s2 + .06))
		# la muñeca izquierda: si el antebrazo izquierdo queda casi paralelo al mango (muñeca doblada ~90°), se inclina la hoja hacia él
		var fl := (Stance._g(skeleton, "Hand.L").origin - Stance._g(skeleton, "Forearm.L").origin).normalized()
		var ang := a.angle_to(fl)
		if ang > deg_to_rad(112.0):
			rotv += a.cross(fl).normalized() * minf(.3, (ang - deg_to_rad(112.0)) * .6)
		var up := fr.U as Vector3 # la hoja no se barre más allá de YAW_MAX hacia la izquierda del cuerpo: más allá el pomo queda en la cadera derecha y los antebrazos se cruzan en X
		var ah := a - up * a.dot(up)
		if ah.length() > .3:
			var yaw := atan2(ah.dot(fr.L), ah.dot(fr.F))
			if yaw > YAW_MAX:
				rotv += up * -(yaw - YAW_MAX) * .7
		if rotv.length() > .6: rotv = rotv.normalized() * .6
		if t.length() < .004 and rotv.length() < .01:
			break
		var rb := Basis(rotv.normalized(), rotv.length()) if rotv.length() > .0001 else Basis()
		var nb := rb * hand.basis
		var target: Vector3 = o + t + rb * (hand.origin - o)
		target = hand.origin.lerp(target, minf(1.0, w * 4.0))
		_arm_ik("R", target, hand.basis.slerp(nb, minf(1.0, w * 4.0)), _chest_delta() * Vector3(-1.0, -.6, -.4))
	var hf := Stance._g(skeleton, "Hand.R")
	if r_filt: # el puño derecho (y con él la espada) se suaviza en el tiempo: los saltos de las correcciones no llegan a la pantalla
		var al := 1.0 - exp(-dt_ * FILT_HZ)
		r_pos = r_pos.lerp(hf.origin, al)
		var tq := hf.basis.get_rotation_quaternion()
		var step := r_q.angle_to(tq)
		var lim := deg_to_rad(MAX_SWORD_DEG) # la espada gira como mucho esto por fotograma: los tirones del clip (28° en uno) se reparten en varios
		r_q = r_q.slerp(tq, minf(al, lim / maxf(step, .0001)) if step > .0001 else 1.0)
		hf = Transform3D(Basis(r_q), r_pos)
	else:
		r_pos = hf.origin
		r_q = hf.basis.get_rotation_quaternion()
		r_filt = true
	_arm_ik("R", hf.origin, hf.basis, _chest_delta() * Vector3(-1.0, -.6, -.4), true) # solución definitiva del brazo derecho (suavizada)
	for bl in keep_l: # la izquierda vuelve a como estaba: el paso 7 la coloca con su peso de agarre
		skeleton.set_bone_pose_rotation(bl, keep_l[bl])
	for n in ["UpperArm.R", "Forearm.R", "Hand.R", "Bracer.R"]:
		var bi2 := skeleton.find_bone(n)
		if bi2 >= 0: last_out[n] = skeleton.get_bone_pose_rotation(bi2)

const WRIST_MAX := deg_to_rad(55.0) # lo más que se dobla la muñeca sobre su reposo
const TWIST_MAX := deg_to_rad(100.0) # lo más que se gira el antebrazo sobre el giro del clip
const MAX_SWORD_DEG := 16.0
const YAW_MAX := deg_to_rad(40.0)
const FILT_HZ := 30.0 # 1/s: rapidez del filtro del puño derecho
var r_filt := false
var r_pos := Vector3.ZERO
var r_q := Quaternion.IDENTITY
var arm_base := {"R": {}, "L": {}} # hueso -> rotación del clip, antes de cualquier IK: cada solución parte de ahí (sin acumular ni saltar)
var pole_mem := {}
var twist_mem := {"R": 0.0, "L": 0.0}
var twist_ok := {"R": false, "L": false}
var _turn1 := {"R": 0.0, "L": 0.0}
var _ha_local := {}
var _wrist0 := {}

func _capture_arms() -> void:
	for sd in ["R", "L"]:
		for n in ["UpperArm.", "Forearm.", "Hand.", "Bracer."]:
			var bi := skeleton.find_bone(n + sd)
			if bi >= 0: arm_base[sd][bi] = skeleton.get_bone_pose_rotation(bi)

func _hand_axis(side: String) -> Vector3: # eje de la mano (de la muñeca al nudillo del medio) en su propio espacio
	if not _ha_local.has(side):
		var hr := Stance._rest(skeleton, "Hand." + side)
		var mr := Stance._rest(skeleton, "Middle1." + side)
		_ha_local[side] = (hr.basis.inverse() * (mr.origin - hr.origin)).normalized()
		_wrist0[side] = (hr.origin - Stance._rest(skeleton, "Forearm." + side).origin).angle_to(mr.origin - hr.origin)
	return _ha_local[side]

## Giro del antebrazo hacia la orientación want, con tope: la muñeca no se dobla más de WRIST_MAX sobre el reposo y el antebrazo no gira más de TWIST_MAX
## (si el clip lo pide, se gira la espada, no el brazo). Devuelve la orientación de mano que queda.
func _turn_lim(side: String, want: Basis) -> Basis:
	var up := "UpperArm." + side; var low := "Forearm." + side; var hand := "Hand." + side
	var B := Stance._g(skeleton, low).origin
	var f := (Stance._g(skeleton, hand).origin - B).normalized()
	var hv := want * _hand_axis(side)
	var th := f.angle_to(hv)
	var lim: float = float(_wrist0[side]) + WRIST_MAX
	if th > lim:
		var n := f.cross(hv)
		if n.length() > 1e-4:
			want = Basis(n.normalized(), -(th - lim)) * want
	var lp := (Stance._rest(skeleton, hand).basis.inverse() * (Stance._rest(skeleton, "Hand.R").basis * Vector3.RIGHT)).normalized()
	if side == "L":
		lp = (Stance._rest(skeleton, hand).basis.inverse() * Stance._mirror(Stance._rest(skeleton, "Hand.R").basis * Vector3.RIGHT)).normalized()
	var u := (B - Stance._g(skeleton, up).origin).normalized()
	var now := Stance._g(skeleton, hand).basis * lp
	var goal := want * lp
	var turn := (now - f * now.dot(f)).signed_angle_to(goal - f * goal.dot(f), f)
	var mem: float = twist_mem[side] if twist_ok[side] else turn
	turn = mem + wrapf(turn - mem, -PI, PI) # sin saltos de 360°
	turn = mem + (turn - mem) * (1.0 - exp(-dt_ * 30.0)) # y como mucho 14° por fotograma: el reparto del giro entre antebrazo y muñeca no pega saltos (la mano acaba exacta en el paso siguiente)
	if absf(turn) > TWIST_MAX:
		var ex := turn - signf(turn) * TWIST_MAX
		want = Basis(f, -ex) * want
		turn = signf(turn) * TWIST_MAX
	_turn1[side] = turn
	var F0 := Stance._g(skeleton, low).basis
	var brace := "Bracer." + side
	var B0 := Stance._g(skeleton, brace).basis if Stance._b(skeleton, brace) >= 0 else Basis()
	Stance._set_basis(skeleton, up, Basis(u, turn * 0.5) * Stance._g(skeleton, up).basis)
	Stance._set_basis(skeleton, low, Basis(f, turn) * F0)
	if Stance._b(skeleton, brace) >= 0:
		Stance._set_basis(skeleton, brace, Basis(f, turn * 0.35) * B0)
	Stance._set_basis(skeleton, hand, want)
	return want

const ARM_MAX_K := .965 # fracción de la longitud del brazo hasta la que se estira: con el brazo recto el plano del codo se indetermina y salta
func _arm_pass(side: String, target: Vector3, want: Basis, pole: Vector3) -> void:
	for bi in arm_base[side]:
		skeleton.set_bone_pose_rotation(bi, arm_base[side][bi])
	var sh := Stance._g(skeleton, "UpperArm." + side).origin
	var full := Stance._rest(skeleton, "UpperArm." + side).origin.distance_to(Stance._rest(skeleton, "Forearm." + side).origin) + Stance._rest(skeleton, "Forearm." + side).origin.distance_to(Stance._rest(skeleton, "Hand." + side).origin)
	if sh.distance_to(target) > full * ARM_MAX_K:
		target = sh + (target - sh).normalized() * full * ARM_MAX_K
	Stance._ik(skeleton, "UpperArm." + side, "Forearm." + side, "Hand." + side, target, pole)
	var w2 := _turn_lim(side, want)
	Stance._ik(skeleton, "UpperArm." + side, "Forearm." + side, "Hand." + side, target, pole)
	Stance._turn_arm(skeleton, side, w2)

## IK de un brazo hasta target con la mano en la orientación want. Siempre parte de la pose del clip. Si el codo queda dentro del tronco o la cabeza, gira el plano
## del brazo hacia fuera. commit = true: es la solución definitiva del fotograma (el plano del codo y el giro del antebrazo se suavizan en el tiempo).
func _arm_ik(side: String, target: Vector3, want: Basis, pole0: Vector3, commit := false, use_mem := true) -> void:
	var pole: Vector3 = pole_mem.get(side, pole0) if use_mem else pole0
	var n0 := pole.normalized()
	for rep in (4 if use_mem else 1): # la izquierda elige el plano del codo en su búsqueda (sin saltos); la derecha lo corrige solo si el codo entra en el cuerpo
		_arm_pass(side, target, want, pole)
		if not use_mem:
			break
		var fr0 := _body_frame()
		var el0 := Stance._g(skeleton, "Forearm." + side).origin
		var v := _push(el0, fr0, 3)
		var ex := (el0 - (fr0.torso[2] as Vector3)).dot(fr0.L) # codo derecho al lado izquierdo del cuerpo = brazo cruzado sobre el pecho
		if side == "R" and ex > .06:
			v += (fr0.L as Vector3) * -(ex - .04)
		if v.length() < .004:
			break
		pole = n0 + v.normalized() * minf(.9, .3 + .3 * rep) # se suma, nunca se invierte: el plano del codo gira poco a poco
	if commit and not use_mem:
		twist_mem[side] = _turn1[side]
		twist_ok[side] = true
	elif commit:
		var pm: Vector3 = (pole_mem.get(side, pole0) as Vector3).normalized()
		var pn := pm.lerp(pole.normalized(), 1.0 - exp(-dt_ * 30.0))
		pn = pn.lerp(pole0.normalized(), 1.0 - exp(-dt_ * 9.0)).normalized()
		pole_mem[side] = pn
		if pn.distance_to(pole.normalized()) > .01:
			_arm_pass(side, target, want, pn)
		twist_mem[side] = _turn1[side]
		twist_ok[side] = true

func _chest_delta() -> Basis:
	return Stance._g(skeleton, "Chest").basis * skeleton.get_bone_global_rest(skeleton.find_bone("Chest")).basis.inverse()

func _elbow_fix_r() -> void:
	var fr := _body_frame()
	if _push(Stance._g(skeleton, "Forearm.R").origin, fr, 3).length() < .004:
		return
	var hand := Stance._g(skeleton, "Hand.R")
	_arm_ik("R", hand.origin, hand.basis, _chest_delta() * Vector3(-1.0, -.6, -.4))

## Cuánto se dobla la muñeca (grados) respecto al reposo: ángulo entre el antebrazo y la mano (hasta el nudillo del dedo medio).
func _wrist_bend(side: String) -> float:
	_hand_axis(side)
	var f := Stance._g(skeleton, "Forearm." + side).origin
	var h := Stance._g(skeleton, "Hand." + side).origin
	var mp := Stance._g(skeleton, "Middle1." + side).origin
	return absf(rad_to_deg((h - f).angle_to(mp - h) - float(_wrist0[side])))

func _anat_stats() -> void:
	var fr := _body_frame()
	var gr := _grip_now()
	var o := gr.origin
	var a := gr.basis.z.normalized()
	var bt := 0.0; var bh := 0.0; var bl := 0.0
	for s in [.1, .2, .3, .4, .5, .6, .7, .8, .9, 1.0, 1.1]:
		var p: Vector3 = o + a * s
		bt = maxf(bt, _push(p, fr, 1).length()); bh = maxf(bh, _push(p, fr, 2).length()); bl = maxf(bl, _push(p, fr, 4).length())
	var hd := 0.0
	for n in ["Hand.R", "Hand.L"]:
		hd = maxf(hd, _push(Stance._g(skeleton, n).origin, fr, 3).length())
	var el := 0.0
	for n in ["Forearm.R", "Forearm.L"]:
		el = maxf(el, _push(Stance._g(skeleton, n).origin, fr, 1).length())
	var wr := 0.0
	for sd in ["R", "L"]:
		wr = maxf(wr, _wrist_bend(sd))
	anat = {"lgrip_err": lgrip_err, "blade_torso": bt, "blade_head": bh, "blade_legs": bl, "hands": hd, "elbows": el, "wrist": wr}

func _ground_fix(attack_w: float, rate := 20.0) -> void:
	var low := 1e9
	for n in ["Foot.L", "Foot.R", "Toes.L", "Toes.R"]:
		low = minf(low, skeleton.get_bone_global_pose(skeleton.find_bone(n)).origin.y)
	if is_nan(floor_y):
		floor_y = low # altura de los pies del primer fotograma (idle)
	var off := floor_y - low
	off = lerpf(off, maxf(0.0, off), attack_w) # el golpe puede saltar, nunca hundirse
	ground_off = lerpf(ground_off, off, 1.0 - exp(-rate * dt_))
	var p := skeleton.get_bone_pose_position(_hips)
	skeleton.set_bone_pose_position(_hips, p + Vector3(0, ground_off, 0))

## Cuerpo superior del arco: tensar (b_aim hasta la cuerda al máximo, aguantando ahí) y retroceso (b_rec). Devuelve el peso.
func _bow_pose(out: Dictionary) -> float:
	if not bow_mode or not clips.has("b_aim"):
		bow_w = move_toward(bow_w, 0.0, dt_ * 8.0)
		bow_t = 0.0
		return 0.0
	var dead := false
	if not bow_held and bow_rec <= 0.0:
		draw_k = 0.0
	if bow_held:
		bow_t += dt_
		bow_rec = 0.0
		bow_w = move_toward(bow_w, 1.0, dt_ * BOW_IN)
		draw_k = smoothstep(0.0, 1.0, (bow_t - BOW_READY) / BOW_DRAW)
		var len_a := float(clips.b_aim.len)
		_sample("b_aim", minf(bow_t, BOW_HOLD) / len_a, out, 1.0, [Vector3.ZERO, 0.0])
	elif bow_rec > 0.0 and clips.has("b_rec"):
		bow_rec = maxf(0.0, bow_rec - dt_)
		bow_w = move_toward(bow_w, 1.0, dt_ * 8.0)
		_sample("b_rec", (1.0 - bow_rec / BOW_REC) * REC_USE, out, 1.0, [Vector3.ZERO, 0.0])
	else:
		bow_t = 0.0
		bow_w = move_toward(bow_w, 0.0, dt_ * BOW_OUT)
		dead = true
		draw_k = 0.0
		_sample("b_rec" if clips.has("b_rec") else "b_aim", REC_USE if clips.has("b_rec") else 0.0, out, 1.0, [Vector3.ZERO, 0.0]) # se desvanece desde la pose del retroceso, no desde el inicio de tensar
	return smoothstep(0.0, 1.0, bow_w) if not dead or bow_w > 0.0 else 0.0

## Arco procedural en la mano izquierda (dos brazos curvos y la cuerda hasta la mano derecha) y la flecha al tensar.
func _bow_attach(aw: float) -> void:
	if bow_node == null:
		bow_node = Node3D.new()
		add_child(bow_node)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color("5a3a22")
		wood.roughness = .6
		var pts := []
		for i in 13:
			var u := float(i) / 12.0 * 2.0 - 1.0 # -1..1 a lo largo del arco
			pts.append(Vector3(0, u * .72, .18 * u * u)) # el centro (agarre) en z=0 y las puntas hacia el arquero (+z): la panza mira al frente
		for i in 12:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var m := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.height = a.distance_to(b)
			c.top_radius = .014 - absf(float(i) - 5.5) * .0006
			c.bottom_radius = c.top_radius
			m.mesh = c
			m.material_override = wood
			bow_node.add_child(m)
			m.transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.RIGHT) * Basis(Vector3.RIGHT, PI / 2.0), (a + b) * .5)
		bow_string = MeshInstance3D.new()
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color("e8e0cc")
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bow_string.material_override = sm
		add_child(bow_string)
		bow_arrow = Node3D.new()
		bow_arrow = _make_arrow()
		add_child(bow_arrow)
	bow_node.visible = bow_mode
	bow_string.visible = bow_mode
	bow_arrow.visible = bow_mode and aw > .5 and bow_held
	if not bow_mode:
		return
	# manos: la izquierda cierra el puño sobre la empuñadura (el derecho reflejado) y la derecha engancha la cuerda con los dedos a medio cerrar
	Stance._mirror_fingers(skeleton, lfingers)
	# mano de la cuerda, agarre mediterráneo: índice, corazón y anular enganchan la cuerda con la segunda falange (la flecha queda encima),
	# el meñique y el pulgar se pliegan sin tocarla. Cuanto más se tensa, más se cierra el gancho.
	var pull := draw_k
	for f in HOOK:
		for k in 3:
			var bi := skeleton.find_bone("%s%d.R" % [f, k + 1])
			if bi >= 0 and finger_pose.has(bi):
				skeleton.set_bone_pose_rotation(bi, base[bi].basis.get_rotation_quaternion().slerp(finger_pose[bi], float(HOOK[f][k]) * (.65 + .35 * pull)))
	_aim_pitch(aw)
	_split_neck(aw)
	_bow_arm_push(aw)
	var hl := skeleton.get_bone_global_pose(skeleton.find_bone("Hand.L"))
	# el arco no sigue el giro de la muñeca: apunta hacia donde apunta el brazo al tensar (y hacia delante en reposo), con las puntas en vertical
	var fa := skeleton.get_bone_global_pose(skeleton.find_bone("Forearm.L")).origin
	var arm_dir := (hl.origin - fa).normalized()
	var fwd := fwd_axis.slerp(arm_dir, clampf(aw, 0.0, 1.0)).normalized()
	# la empuñadura es el eje del puño izquierdo (el mismo del mango de la espada, reflejado); las puntas, hacia arriba
	var up_b: Vector3 = (hl.basis * (_lgrip[0] as Vector3)).normalized()
	if up_b.y < 0.0: up_b = -up_b
	up_b = Vector3.UP.slerp(up_b, clampf(aw * 1.4, 0.0, 1.0)).normalized() # en reposo y andando el arco va derecho, no como lo cierre la muñeca
	fwd = (fwd - up_b * fwd.dot(up_b)).normalized()
	bow_node.transform = Transform3D(Basis.looking_at(fwd, up_b), hl * (_lgrip[2] as Vector3) + BOW_OFF)
	var rest := bow_node.transform * Vector3(0, 0, .093)
	# la mano derecha recorre la cuerda de punta a punta: del reposo (junto al arco) al anclaje de la mejilla según se tensa;
	# al soltar el efecto se apaga rápido y la mano vuelve a la pose del retroceso
	anchor_w = move_toward(anchor_w, clampf(aw, 0.0, 1.0) * smoothstep(0.0, .2, bow_t) if bow_held else 0.0, dt_ * (6.0 if bow_held else 14.0))
	_bow_anchor(anchor_w, rest)
	var hold_r := _string_hold()
	# cuerda: de punta a punta de brazo; con la mano derecha tirando cuando tensa
	var tip_a := bow_node.transform * Vector3(0, .72, .093)
	var tip_b := bow_node.transform * Vector3(0, -.72, .093)
	var mid: Vector3 = rest.lerp(hold_r, anchor_w)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	im.surface_add_vertex(tip_a)
	im.surface_add_vertex(mid)
	im.surface_add_vertex(tip_b)
	im.surface_end()
	bow_string.mesh = im
	# la flecha va encima de los dedos (en la cuerda) y descansa sobre el puño del arco, un poco por encima del agarre
	var nock := mid + Vector3.UP * NOCK_UP
	var shelf: Vector3 = bow_node.transform * Vector3(0, .045, 0)
	var dir := (shelf - nock).normalized() if nock.distance_to(shelf) > .05 else (bow_node.transform.basis * Vector3(0, 0, -1)).normalized()
	bow_arrow.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), nock + dir * (ARROW_LEN * .5 - .06))

const BOW_BASIS := Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)) # calibrar con el visor
const BOW_OFF := Vector3(0, 0, 0) # desplazamiento del agarre en la mano izquierda

const ARROW_LEN := .8
## Flecha: astil claro, punta de acero y tres plumas; -Z es la punta.
func _make_arrow() -> Node3D:
	var n := Node3D.new()
	var shaft_m := StandardMaterial3D.new()
	shaft_m.albedo_color = Color("d8c08a")
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("b8bcc4")
	steel.metallic = .8
	steel.roughness = .35
	var fletch := StandardMaterial3D.new()
	fletch.albedo_color = Color("c8d8e8")
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.height = ARROW_LEN
	cm.top_radius = .006
	cm.bottom_radius = .006
	shaft.mesh = cm
	shaft.material_override = shaft_m
	shaft.rotation.x = PI / 2.0
	n.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.height = .07
	tm.top_radius = 0.0
	tm.bottom_radius = .014
	tip.mesh = tm
	tip.material_override = steel
	tip.rotation.x = -PI / 2.0
	tip.position = Vector3(0, 0, -ARROW_LEN * .5 - .03)
	n.add_child(tip)
	for k in 3:
		var f := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(.1, .028)
		f.mesh = qm
		f.material_override = fletch
		fletch.cull_mode = BaseMaterial3D.CULL_DISABLED
		f.rotation = Vector3(PI / 2.0, 0, 0)
		f.rotate_z(k * TAU / 3.0)
		f.position = Vector3(0, 0, ARROW_LEN * .5 - .07)
		f.transform = Transform3D(Basis(Vector3(0, 0, 1), k * TAU / 3.0) * Basis(Vector3(0, 1, 0), PI / 2.0), Vector3(0, 0, ARROW_LEN * .5 - .07))
		n.add_child(f)
	return n

## Suelta una flecha desde la que está en la cuerda. Física: velocidad de salida según lo tensado (la energía del arco crece con el
## cuadrado de la tensión), gravedad, resistencia del aire cuadrática, orientación que sigue al viento relativo con retraso
## (la cola se estabiliza por las plumas), giro sobre su eje, vibración de salida (paradoja del arquero) y clavado en el suelo.
const G_ACC := 9.81
const DRAG_K := .0022 # 1/m: a = -K·|v|·v (pierde ~15 % de velocidad en 70 m)
const ARROW_VMAX := 58.0 # m/s con el arco a tope
const WEATHERCOCK := 9.0 # 1/s con la que el morro vuelve a seguir al viento relativo
const SPIN := 22.0 # rad/s sobre el eje
const STICK_T := 9.0 # s clavada antes de desvanecerse
func _loose_arrow(power: float) -> void:
	if bow_arrow == null:
		return
	var a := _make_arrow()
	a.top_level = true
	add_child(a)
	a.global_transform = bow_arrow.global_transform
	var dir := -a.global_transform.basis.z
	var v0 := ARROW_VMAX * sqrt(clampf(.12 + .88 * power, 0.0, 1.0))
	arrows.append({"n": a, "v": dir * v0, "face": dir, "t": 0.0, "stuck": false, "life": 0.0, "spin": 0.0, "dir0": dir})

func _arrows_step() -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var d: Dictionary = arrows[i]
		var n: Node3D = d.n
		if bool(d.stuck):
			d.life = float(d.life) + dt_
			var life: float = d.life
			var wob := exp(-life * 5.0) * sin(life * 60.0) * .06 # vibra al clavarse
			var b: Basis = d.basis_hit
			n.global_transform = Transform3D(b * Basis(Vector3.RIGHT, wob) * Basis(Vector3.UP, wob * .6), d.pos_hit)
			if life > STICK_T:
				n.queue_free()
				arrows.remove_at(i)
			continue
		var steps := maxi(1, int(ceil(dt_ / (1.0 / 240.0))))
		var h := dt_ / float(steps)
		for k in steps:
			var v: Vector3 = d.v
			var sp := v.length()
			var acc := Vector3(0, -G_ACC, 0) - v * sp * DRAG_K
			var before := n.global_position
			v += acc * h
			d.v = v
			n.global_position += v * h
			d.t = float(d.t) + h
			# el morro sigue al viento relativo con retraso; al principio, además, cabecea (paradoja del arquero)
			var want := v.normalized()
			var face: Vector3 = d.face
			var rate := 1.0 - exp(-WEATHERCOCK * h)
			face = face.slerp(want, rate).normalized()
			var wob := exp(-float(d.t) * 6.0) * sin(float(d.t) * 70.0) * .035
			var right := face.cross(Vector3.UP).normalized()
			var fd := (face + right * wob).normalized()
			d.face = face
			d.spin = float(d.spin) + SPIN * h
			var basis := Basis.looking_at(fd, Vector3.UP)
			basis = basis * Basis(Vector3(0, 0, 1), d.spin)
			n.global_transform.basis = basis
			# punta: choca con el suelo (y = 0 del visor) → se clava según el ángulo de llegada
			var tip := n.global_position + fd * (ARROW_LEN * .5 + .06)
			if tip.y <= 0.0:
				var hit_dir := v.normalized()
				var depth := clampf(sp * .006, .04, .25) * clampf(absf(hit_dir.y) + .3, .3, 1.0) # más hondo cuanto más rápida y más vertical
				var p := before + (n.global_position - before)
				var tip_hit := Vector3(tip.x, 0.0, tip.z)
				d.stuck = true
				d.life = 0.0
				d.basis_hit = Basis.looking_at(hit_dir, Vector3.UP)
				d.pos_hit = tip_hit - hit_dir * (ARROW_LEN * .5 + .06 - depth)
				break

## El clip de Mixamo deja la mano de la cuerda bajo la mandíbula, dentro del cuello de este cuerpo: se lleva al anclaje
## (comisura de la boca, por fuera de la mandíbula) con un IK de dos huesos y el codo atrás y afuera.
const ANCHOR := Vector3(-.10, -.012, .095) # desde el hueso Head: x = derecha del arquero (negativo), y arriba, z delante
func _bow_anchor(w: float, rest: Vector3) -> void:
	if w <= .001:
		return
	var keep := {}
	for n in ["UpperArm.R", "Forearm.R", "Hand.R"]:
		var b := skeleton.find_bone(n)
		keep[b] = skeleton.get_bone_pose_rotation(b)
	var hand := skeleton.get_bone_global_pose(_hand).origin
	var hold := _string_hold()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var pr := Basis(left_axis, -aim_pitch_s)
	var anchor := head + pr * ((-left_axis) * -ANCHOR.x + Vector3.UP * ANCHOR.y + fwd_axis * ANCHOR.z)
	anchor = rest.lerp(anchor, draw_k) # recorrido de la mano: reposo de la cuerda → mejilla
	# la escápula se retrae (como al tirar de verdad): el hombro derecho va hacia atrás y el brazo se abre menos
	var cl := skeleton.find_bone("Shoulder.R")
	if cl >= 0:
		var cp := skeleton.get_bone_global_pose(skeleton.get_bone_parent(cl)).basis
		var ua := skeleton.find_bone("UpperArm.R")
		var z0 := skeleton.get_bone_global_pose(ua).origin.dot(fwd_axis)
		var cq := skeleton.get_bone_pose_rotation(cl)
		var turn := retract * draw_k
		for sgn in [1.0, -1.0]:
			var g := Basis(Vector3.UP, turn * sgn) * (cp * Basis(cq))
			skeleton.set_bone_pose_rotation(cl, (cp.inverse() * g).get_rotation_quaternion())
			if skeleton.get_bone_global_pose(ua).origin.dot(fwd_axis) < z0 - .004:
				break
			skeleton.set_bone_pose_rotation(cl, cq)
		keep[cl] = cq
	for i in 2:
		Stance._ik(skeleton, "UpperArm.R", "Forearm.R", "Hand.R", anchor - (hold - hand), left_axis * pole_r.x + Vector3.UP * pole_r.y + fwd_axis * pole_r.z)
		hand = skeleton.get_bone_global_pose(_hand).origin
		hold = _string_hold()
	if w < .999:
		for b in keep:
			skeleton.set_bone_pose_rotation(b, (keep[b] as Quaternion).slerp(skeleton.get_bone_pose_rotation(b), w))

const HOOK := {"Index": [.25, .95, .85], "Middle": [.25, .95, .85], "Ring": [.3, .9, .8], "Pinky": [.6, .6, .6], "Thumb": [.4, .4, .4]} # cuánto del puño cerrado lleva cada falange
const NOCK_UP := .018 # m: la flecha va encima de los dedos que enganchan la cuerda
## Donde descansa la cuerda: dentro del gancho, hacia la segunda falange de índice, corazón y anular.
func _string_hold() -> Vector3:
	var p := Vector3.ZERO
	var n := 0
	for f in ["Index", "Middle", "Ring"]:
		var bi := skeleton.find_bone(f + "2.R")
		if bi >= 0:
			p += skeleton.get_bone_global_pose(bi).origin
			n += 1
	return p / n if n > 0 else skeleton.get_bone_global_pose(_hand).origin

## El clip gira la cabeza casi 90° hacia el blanco y todo el giro cae en el hueso Head: el cuello se retuerce. Se reparte entre
## Neck y Head (la cabeza no se mueve: solo cambia dónde se dobla la malla).
const NECK_SHARE := .55
func _split_neck(w: float) -> void:
	if w <= .001:
		return
	var ni := skeleton.find_bone("Neck")
	var hi := skeleton.find_bone("Head")
	var head_old := skeleton.get_bone_pose_rotation(hi)
	var delta := base[hi].basis.get_rotation_quaternion().inverse() * head_old
	var share := Quaternion.IDENTITY.slerp(delta, NECK_SHARE)
	skeleton.set_bone_pose_rotation(ni, skeleton.get_bone_pose_rotation(ni) * share)
	skeleton.set_bone_pose_rotation(hi, share.inverse() * head_old)

const AIM_HIPS := .85 # cuánto de la cadera del clip de apuntar se impone a la de correr (a velocidad de carrera)

## Puntería vertical (arriba/abajo): el tronco, el cuello y la cabeza cabecean alrededor del eje izquierda-derecha; los brazos
## (con el arco y la flecha) los siguen. aim_pitch en radianes, positivo = apuntar hacia arriba.
const PITCH_SHARE := {"Spine": .25, "Chest": .4, "Neck": .1, "Head": .25} # reparto del ángulo entre los huesos (suma 1)
const BOW_IN := 3.2 # 1/s: rapidez de pasar de postura normal a tensar
const BOW_OUT := 4.0 # 1/s: y de volver
var aim_pitch := 0.0
var aim_pitch_s := 0.0 # suavizado
func _aim_pitch(w: float) -> void:
	aim_pitch_s = lerpf(aim_pitch_s, aim_pitch, 1.0 - exp(-12.0 * dt_))
	var ang := aim_pitch_s * clampf(w, 0.0, 1.0)
	if absf(ang) < .002:
		return
	var axis := left_axis if left_axis.length() > .5 else Vector3.RIGHT
	for n in ["Spine", "Chest", "Neck", "Head"]:
		var bi := skeleton.find_bone(n)
		var par := skeleton.get_bone_parent(bi)
		var pg := skeleton.get_bone_global_pose(par).basis
		var g := pg * Basis(skeleton.get_bone_pose_rotation(bi))
		var ng := Basis(axis, -ang * float(PITCH_SHARE[n])) * g
		skeleton.set_bone_pose_rotation(bi, (pg.inverse() * ng).get_rotation_quaternion())

## Empujar y tirar: al empezar a tensar, la mano del arco está recogida (la cuerda en reposo queda al alcance de la mano derecha)
## y el brazo se extiende hacia el blanco según la derecha tira de la cuerda, como hace un arquero de verdad.
const PUSH := .24 # m que va recogido el brazo del arco al empezar a tensar
var push_k := 0.0 # 0 recogido → 1 extendido
func _bow_arm_push(w: float) -> void:
	if w < .02:
		push_k = 0.0
		return
	push_k = move_toward(push_k, draw_k if bow_held else 1.0, dt_ * 3.0)
	var back := PUSH * (1.0 - smoothstep(0.0, 1.0, push_k)) * clampf(w, 0.0, 1.0)
	if back < .004:
		return
	var hl := skeleton.get_bone_global_pose(skeleton.find_bone("Hand.L")).origin
	var fa := skeleton.get_bone_global_pose(skeleton.find_bone("Forearm.L")).origin
	var dir := (hl - fa).normalized()
	Stance._ik(skeleton, "UpperArm.L", "Forearm.L", "Hand.L", hl - dir * back, Vector3(1.0, -.6, -.4))

var retract := 0.0 # rad: cuánto se retrae el hombro derecho al llegar a tensión máxima
var pole_r := Vector3(-1.0, 0.0, -.8) # hacia dónde apunta el codo derecho (x: afuera, y: arriba, z: atrás); ajuste fino
