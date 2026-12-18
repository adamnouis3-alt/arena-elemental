## Tu personaje con el aspecto del elfo guerrero acorazado (assets/elf_hero). F6 cambia de aspecto (héroe y tres colores
## de armadura), F7 quita o pone el yelmo; se recuerda en user://aspecto.cfg. Solo cambia lo que se ve: hero_visual.gd lo
## llama cada frame con el estado de animHero. En primera persona se ven los brazos de siempre, y en el cooperativo los
## demás te ven como héroe. El elfo trae reposo, andar, trotar, correr, guardia, bloqueo, tres tajos, golpe y caída; saltar,
## rodar, nadar, montar y agacharse se componen aquí sobre esos clips.
extends Node3D

const MoveFeel := preload("res://scripts/game/move_feel.gd")
const PATH := "res://assets/elf_hero/elfo.glb"
## la armadura de la elfa (piezas Hunyuan) ajustada al elfo y sin pecho: ~/models/pipeline/elf_armor_parts/elfo/vestir_elfo.py.
## Mismo esqueleto; cambian elf_armor (placas) y elf_helm. Con armor_hy = false vuelve la armadura de antes.
const PATH_HY := "res://assets/elf_hero/elfo_hy.glb"
static var armor_hy := true
const DIR := "res://assets/elf_hero/"
const CFG := "user://aspecto.cfg"
const SKINS := ["", "elfa"] # "elfa" = la elfa del vestido (elf_preview/avatar.gd, la dibuja main.gd);
# solo el héroe: el elfo y la elfa de armadura se quitaron; la elfa del vestido es elf_preview/avatar.gd (F10)
const NAMES := {"": "Héroe", "elfa": "Elfa del vestido"}
const SCALE := 0.97 # ~1,84 m
const HIP := 1.01 # altura de la cadera en reposo
const WALK := Joints.WALK # andar: clip "stride" (elf_joints.gd)
const JOG := 5.4 # trote cazador, carrera de carga y a tope (elf_run.gd)
const RUN := 8.0
const SPRINT := 12.5
const SPRINT_FROM := 9.0
const WALK_TO := 2.4 # a partir de aquí trota; y de RUN_FROM, corre
const RUN_FROM := 6.0
const LOOPS := ["idle", "walk", "stride", "jog", "run", "sprint", "sprint_all", "sprint_free_all", "guard", "turn_l", "turn_r"]
const STOWED := ["idle", "walk", "stride", "jog", "run", "sprint", "sprint_all", "sprint_free_all", "turn_l", "turn_r"] # clips con la espada en la vaina
## Fase del paso de los ciclos del elfo tras elf_walk.gd y elf_run.gd: instante (0..1) con el pie izquierdo más adelantado.
const STEP_PHASE := {"walk": 0.02, "jog": 0.885, "run": 0.875, "sh/run_warrior": 0.842, "sh/run_sword": 0.846,
	"sh/run_warrior_fast": 0.867, "sh/run_sword_fast": 0.867}
## Carreras del héroe (hero_moves.py) llevadas al elfo por shared_anim: libre, o de espada con la hoja en la mano,
## y su esprint mezclado por velocidad en la misma fase (_run_mix). SH_RUN_FROM: m/s desde los que se usan (por
## debajo, andar y el trote propio). SH_RUN_K: metros por ciclo del elfo respecto a los del héroe (HClips.RUN_D),
## medido en el juego con tools/shot_carrera.gd -- elfo (pie apoyado quieto).
const SH_RUN_FROM := 4.5
const SH_RUN_K := 1.1
const RUN_BLADE := Vector3(-0.14, -0.32, -0.94) # hoja en la carrera de espada (hero_moves.py SWORD_ARM wR)


## Carrera compartida para el elfo: de espada con la hoja en la mano, libre si no.
static func _run_name(sword: bool) -> String:
	return HClips.RUN_SWORD if sword else HClips.RUN_FREE


## Mezcla el esprint (sh/<carrera>_fast) encima de la carrera que suena, en la misma fase, según la velocidad
## (HClips.run_mix): la zancada se alarga sin cambiar de clip, como en el héroe. El peso sigue a la velocidad a
## RUN_MIX_RATE por segundo, para que un cambio brusco de velocidad no dé un salto de pose.
const RUN_MIX_RATE := 2.5
var _rmix := 0.0


func _run_mix(hs: float, dt: float) -> void:
	if not cur.begins_with("sh/run_") or ap.current_animation != cur:
		_rmix = 0.0
		return
	var rc := cur.trim_prefix("sh/")
	_rmix = move_toward(_rmix, HClips.run_mix(hs, rc), dt * RUN_MIX_RATE)
	var m := _rmix
	var fn := _sh(String(HClips.RUN_PAIRS.get(rc, ""))) if m > 0.001 else ""
	if fn == "":
		return
	var a := ap.get_animation(cur)
	var fa := ap.get_animation(fn)
	var ft := ap.current_animation_position / a.length * fa.length
	for i in fa.get_track_count():
		var bi := skel.find_bone(String(fa.track_get_path(i).get_subname(0)))
		if bi < 0:
			continue
		match fa.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				skel.set_bone_pose_position(bi, skel.get_bone_pose_position(bi).lerp(fa.position_track_interpolate(i, ft), m))
			Animation.TYPE_ROTATION_3D:
				skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(fa.rotation_track_interpolate(i, ft), m))
const SWORDS := ["espada", "elfica"] # con estas se usa su propia espada
## tajo: clip, fracción del clip donde acaba la preparación y donde acaba el golpe
const SWINGS := [["attack", 0.09, 0.28], ["attack2", 0.11, 0.28], ["attack3", 0.14, 0.34]]
## Golpes de espada a una mano de la Universal Animation Library de Quaternius (CC0), pasados al elfo (tools/bake_elf_sword.gd).
## golpe -> [clip, fracción donde acaba la preparación, donde acaba el corte, hasta dónde vuelve a la guardia]
const SWORD_LIB := "res://assets/anim/elf_sword.res"
const SW := {"slash": ["sw_slash", 0.22, 0.33, 0.75], "slash_b": ["sw_slash_b", 0.08, 0.23, 0.67], "over": ["sw_over", 0.06, 0.29, 0.77],
	"thrust": ["sw_thrust", 0.12, 0.42, 1.0], "heavy": ["sw_heavy", 0.42, 0.65, 1.0]}
const SW_GUARD := 0.32 # s de sw_block (1,23 s): la hoja cruzada delante del cuerpo
## empuñadura en el espacio de Hand.R (v2/anim_report.json del elfo)
const Run := preload("res://scripts/game/elf_run.gd")
const Joints := preload("res://scripts/game/elf_joints.gd")
const Feet := preload("res://scripts/game/elf_feet.gd")
const Stance := preload("res://scripts/game/elf_stance.gd")
const HipPlates := preload("res://scripts/game/elf_hip_plates.gd") # las dos placas de cadera cuelgan y se mueven
const Shared := preload("res://scripts/game/shared_anim.gd") # clips del héroe llevados a este esqueleto
const HClips := preload("res://scripts/game/hero_clips.gd")
const SHARED_WARM := ["jump_start", "jump_loop", "jump_land", "roll"] # se convierten al construir (el primer salto no tira)
const REST_AFTER := 4.0 # segundos quieto con la espada fuera antes de clavarla (elf_stance.gd)
const GRIP_C := Vector3(0.030, 0.072, -0.0014)
const GRIP_AXIS := Vector3(0.0512, 0.5634, -0.8246)
const GRIP_KNUCKLE := Vector3(0.0028, 0.9990, -0.0449)
## el cielo del juego es azul y el acero lo refleja entero: algo menos metálico y templado
const STEEL := ["elf_armor", "elf_helmsteel", "elf_gorget", "elf_trim", "elf_gold", "scab_gold", "Material_1"]
const SWAN_S := 0.6 # escala de la espada de cisne (1,65 m de modelo)
const WARM := Color(1.0, 0.94, 0.85)
## sacar y envainar: el clip "draw" (3,4 s, la hoja sube ante el rostro y baja a la guardia) va más deprisa
const DRAW_SPD := 3.0
const SHEATH_SPD := 3.6
## ojos: centro del ojo izquierdo en el espacio del esqueleto y tamaño del párpado
const EYE := Vector3(0.0335, 1.770, 0.086)
const LID_TONE := 0.80 # los párpados se ven más claros que la cara con la misma luz
## primera persona: el brazo de la espada se alarga y se lleva delante del ojo (el ojo, en coordenadas del esqueleto, según main.gd
## FP_RAISE / FP_BACK; la mano, respecto al ojo, con x negativa = derecha); al golpear manda el clip
const FP_EYE := Vector3(0.0, 1.46, 0.26)
const FP_HAND := Vector3(-0.23, -0.17, 0.46)
const FP_STRETCH := 1.4
const LID := Vector3(0.0175, 0.0125, 0.0050)
## materiales sin textura que cambian de color en cada armadura (lineal, como en el glTF)
const TINTS := {
	"oro": {"elf_cloth": Color(0.0144, 0.0545, 0.0252), "elf_trim": Color(0.745, 0.445, 0.093), "elf_gold": Color(0.745, 0.445, 0.093),
		"scab_leather": Color(0.0116, 0.0273, 0.0144), "scab_gold": Color(0.745, 0.445, 0.093), "Material_1": Color(0.745, 0.445, 0.093)},
	"plata": {"elf_cloth": Color(0.0423, 0.0976, 0.0612), "scab_leather": Color(0.0212, 0.0452, 0.0296)},
	"negro": {"elf_armor": Color(0.045, 0.048, 0.056), "elf_helmsteel": Color(0.045, 0.048, 0.056), "elf_gorget": Color(0.045, 0.048, 0.056)},
}

static var _choice := "-" # sin leer todavía
static var helmet := true

var skin := ""
var model: Node3D
var skel: Skeleton3D
var ap: AnimationPlayer
var cur := ""
var _still := 0.0
var _lead_c := 0.0 # giro de hombros y cabeza por delante del cuerpo (rad)
var _lead_h := 0.0
var _feet := Feet.new()
var _turnw := 1.0 # cuánto gira la muñeca para bajar la hoja (0 en trote y carrera)
var _tilt := {} # inclinación al girar y acelerar (elf_run.gd)
var _stw := 0.0 # cuánto lleva ya de la postura de guardián (0..1)
var shared := true # salto, caída, aterrizaje, voltereta y vuelo con los clips compartidos (la vista de Personajes no los pide)
var _land_t := -1.0 # s dentro de jump_land (-1 = sin aterrizaje), como hero_clips.gd _landing
var _was_ground := true
var _fly_tilt := Vector2.ZERO # cabeceo y alabeo en vuelo (como hero_clips.gd _fly_lean)
var _helm := true
var _fp := false
var _arms # fp_arms.gd
var _fp_tilt := Vector3.ZERO
var _fp_last := -1.0
var _fpw := 0.0 # cuánto manda la pose de primera persona sobre el clip
var _gear_k := ""
var _gear: Array[Node] = []
var _sword_rel := Transform3D()
var _swan: Node3D
var _swan_hand := Transform3D() # espada en el puño
var _swan_b: Node3D # la misma espada, envainada en la cadera
var _own := false
var _swan_rel := Transform3D()
var _swan_sc: Node3D # su vaina curva, en la cadera # la espada elfica de hoja curva (assets/elf_hero/espada_cisne.glb), en el hueso Sword
var _fingers := {} # hueso -> rotación con la mano cerrada
var _swing := 0
var _last_atk = null
var _dr := 0.0 # sacar/envainar: segundo del clip "draw"
var _dr_dir := 0
var _was_sword := false
var _seen := false
var _lids: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _feel_hs := 0.0
var _gaze := Vector2.ZERO
var _gaze_to := Vector2.ZERO
var _gaze_in := 1.0
var _blink := -1.0
var _blink_in := 2.0
var _skin_uv := Vector2(0.5, 0.5)
var _nod := 0.0
var _rider: SkeletonModifier3D # a caballo: asiento, vaivén con el paso y riendas (rider_legs.gd + ride_motion.gd)


static func choice() -> String:
	if _choice == "-":
		var c := ConfigFile.new()
		_choice = "elfa" # sin archivo guardado se juega con la elfa, como antes de que fuera elegible
		if c.load(CFG) == OK:
			var s = c.get_value("aspecto", "personaje", "elfa") # clave nueva: los archivos viejos (skin = "") no quitan a la elfa
			if s is String and SKINS.has(s):
				_choice = s
			helmet = bool(c.get_value("aspecto", "yelmo", true))
	return _choice


static func available() -> bool:
	return ResourceLoader.exists(PATH)


static func set_choice(s: String, persist := true) -> void:
	choice()
	_choice = s if SKINS.has(s) else ""
	if persist:
		var c := ConfigFile.new()
		c.set_value("aspecto", "skin", _choice)
		c.set_value("aspecto", "personaje", _choice)
		c.set_value("aspecto", "yelmo", helmet)
		c.save(CFG)


## F6: siguiente aspecto. Devuelve su nombre.
static func cycle(persist := true) -> String:
	if not available():
		return NAMES[""]
	set_choice(SKINS[(SKINS.find(choice()) + 1) % SKINS.size()], persist)
	return NAMES[_choice]


## F7: yelmo sí / no. Devuelve el texto para el aviso.
static func toggle_helmet(persist := true) -> String:
	helmet = not helmet
	set_choice(choice(), persist)
	return "Yelmo puesto" if helmet else "Yelmo quitado"


## Pone, quita y anima el aspecto sobre el HeroVisual `hv` (solo el jugador local).
static func sync(hv: Node3D, P, st: Dictionary, dt: float) -> void:
	var want := choice()
	var n = hv.get_node_or_null("ElfSkin")
	if n != null and (want == "" or n.skin != want):
		hv.remove_child(n)
		n.queue_free()
		n = null
		hv.model.g.visible = true
	if want == "" or want == "elfa" or not available():
		return # la elfa del vestido no es un aspecto del héroe: la pinta elf_preview/avatar.gd
	if n == null:
		n = load("res://scripts/game/elfa_skin.gd").new() if want == "elfa" else load("res://scripts/game/elf_skin.gd").new()
		n.name = "ElfSkin"
		hv.add_child(n)
		n.build(want)
	# primera persona: se ven los brazos y la espada del elfo (sin yelmo, pelo ni párpados: la cámara está dentro de la cabeza)
	hv.model.g.visible = false
	n.visible = true
	n.set_first_person(hv.model.first_person)
	n.anim(hv, P, st, dt)


func build(want: String) -> void:
	skin = want
	var hy := armor_hy and ResourceLoader.exists(PATH_HY)
	model = (load(PATH_HY if hy else PATH) as PackedScene).instantiate()
	model.scale = Vector3.ONE * SCALE
	add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	ap = model.find_children("*", "AnimationPlayer", true, false)[0]
	load("res://scripts/game/elf_walk.gd").noble(ap, model.find_children("*", "Skeleton3D", true, false)[0])
	Run.apply(ap, model.find_children("*", "Skeleton3D", true, false)[0])
	Joints.player(ap, skel)
	if ResourceLoader.exists(SWORD_LIB):
		var sl := load(SWORD_LIB) as AnimationLibrary
		var sk_path := String(ap.get_node(ap.root_node).get_path_to(skel))
		for n in sl.get_animation_list():
			var an := sl.get_animation(n).duplicate() as Animation
			for i in an.get_track_count(): # las pistas se hornearon como "Skeleton3D:<hueso>": a la ruta real del esqueleto
				an.track_set_path(i, NodePath(sk_path + ":" + String(an.track_get_path(i)).get_slice(":", 1)))
			ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation(n, an)
			Run.drape(ap, skel, n)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for a in LOOPS:
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_dye()
	load("res://assets/elf_hero/elf_hair.gd").setup(model)
	_arms = load("res://scripts/game/fp_arms.gd").new() # primera persona: solo brazos y manos (fp_arms.gd)
	_arms.setup(model, skel, ["Shoulder.R", "Shoulder.L"], [])
	for mi in model.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_toon", true)
		mi.set_meta("no_outline", true)
		(mi as GeometryInstance3D).extra_cull_margin = 1.0
	_set_helmet(helmet)
	_rider = load("res://scripts/game/rider_legs.gd").new()
	_rider.name = "Jinete"
	_rider.body = model
	_rider.thigh = Vector3(0.34, -0.6, 0.72) # muslo hacia delante y abajo, abierto lo justo para el barril del caballo
	_rider.shin = Vector3(0.08, -0.97, -0.2) # caña colgando, el pie en el estribo bajo la cadera
	skel.add_child(_rider)
	# cómo va la espada en el puño y cómo se cierran los dedos: del primer instante de la guardia
	ap.play("guard")
	ap.seek(0.0, true)
	var hand := _bone("Hand.R")
	_sword_rel = skel.get_bone_global_pose(hand).affine_inverse() * skel.get_bone_global_pose(_bone("Sword"))
	for f in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for i in [1, 2, 3]:
			var b := _bone("%s%d.R" % [f, i])
			if b >= 0:
				_fingers[b] = skel.get_bone_pose_rotation(b)
				var bl := _bone("%s%d.L" % [f, i]) # la izquierda, en espejo: agarra la perilla a caballo (rider_legs.gd)
				if bl >= 0:
					var q: Quaternion = _fingers[b]
					_rider.grip_l[bl] = Quaternion(q.x, -q.y, -q.z, q.w)
	if shared:
		for c in SHARED_WARM:
			Shared.ensure(ap, skel, c)
	_play("idle", 0.0)
	_rng.randomize()
	_make_lids()
	if not hy: # rodilleras y escarcelas de la armadura vieja
		_fix_knees()
		_hip_plates()
	_make_swan()


func _bone(n: String) -> int:
	var b := skel.find_bone(n)
	return b if b >= 0 else skel.find_bone(n.replace(".", "_"))


func _dye() -> void:
	var tints: Dictionary = TINTS.get(skin, {})
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			var key := String(m.resource_name)
			var tex := ""
			for ext in ["jpg", "png"]:
				var p := "%s%s_%s.%s" % [DIR, skin, key, ext]
				if ResourceLoader.exists(p):
					tex = p
			var steel := STEEL.has(key)
			if tex == "" and not tints.has(key) and not steel:
				continue
			var own := m.duplicate() as BaseMaterial3D
			if tex != "":
				own.albedo_texture = load(tex)
			if tints.has(key):
				own.albedo_color = (tints[key] as Color).linear_to_srgb()
			if steel:
				own.albedo_color *= WARM
				own.metallic *= 0.72
				own.roughness = minf(1.0, own.roughness * 1.12)
			if key == "elf_armor" and ResourceLoader.exists(DIR + "elfo_armor_normal.png"): # ranuras grabadas y relieve del filo (se hornea con tools/armor_bake)
				own.normal_enabled = true
				own.normal_texture = load(DIR + "elfo_armor_normal.png")
				own.normal_scale = 1.0
			mi.set_surface_override_material(i, own)


## con yelmo no hay pelo y las orejas van por dentro; en primera persona no se ve ni el yelmo ni el pelo
func _set_helmet(on: bool) -> void:
	_helm = on
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("elf_body_helm"):
			mi.visible = on and not _fp
		elif n.begins_with("elf_helm"):
			mi.visible = on and not _fp
		elif n.begins_with("elf_hair") or n.begins_with("elf_scalp"):
			mi.visible = not on and not _fp
		elif n.begins_with("elf_body_armored"):
			mi.visible = not on and not _fp


func set_first_person(on: bool) -> void:
	if on != _fp:
		_fp = on
		if _arms != null:
			_arms.apply(on)
		_set_helmet(_helm)
		if not on:
			_fpw = 0.0
			for b in ["UpperArm.R", "Forearm.R", "Hand.R"]:
				if _bone(b) >= 0:
					skel.set_bone_pose_scale(_bone(b), Vector3.ONE)


## Gira el hueso para que lo que apuntaba a `from` apunte a `to` (espacio del esqueleto), con peso w sobre el clip.
func _aim(bone: int, from: Vector3, to: Vector3, w: float) -> void:
	var G := skel.get_bone_global_pose(bone)
	var PG := skel.get_bone_global_pose(skel.get_bone_parent(bone))
	var nb := Basis(Quaternion(from.normalized(), to.normalized())) * G.basis.orthonormalized()
	var local := PG.basis.orthonormalized().inverse() * nb
	skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone).slerp(local.get_rotation_quaternion(), w))


## Desplazamiento de la mano durante el tajo (preparación hacia atrás, barrido y recuperación), según el tipo de golpe.
func _fp_slash(A) -> Vector3:
	if A == null:
		_fp_last = -1.0
		return Vector3.ZERO
	var t := float(A.t)
	if _fp_last < 0.0 or t < _fp_last:
		_swing = 2 if bool(A.get("big", false)) else ((_swing + 1) % 3)
	_fp_last = t
	var wu := maxf(0.001, float(A.get("wu", float(A.dur) * 0.35)))
	var rl := maxf(0.001, float(A.get("rl", float(A.dur) * 0.3)))
	var rc := maxf(0.001, float(A.get("rc", float(A.dur) - wu - rl)))
	var a: Vector3
	var b: Vector3
	match _swing:
		0: a = Vector3(-0.12, 0.05, -0.05); b = Vector3(0.42, -0.08, 0.14)   # tajo horizontal, de derecha a izquierda
		1: a = Vector3(-0.10, 0.30, -0.02); b = Vector3(0.34, -0.30, 0.16)   # diagonal hacia abajo
		_: a = Vector3(0.05, 0.42, -0.10); b = Vector3(0.0, -0.34, 0.26)     # golpe descendente
	if t < wu:
		return a * smoothstep(0.0, 1.0, t / wu)
	if t < wu + rl:
		return a.lerp(b, smoothstep(0.0, 1.0, (t - wu) / rl))
	return b.lerp(Vector3.ZERO, smoothstep(0.0, 1.0, (t - wu - rl) / rc))


## Brazo derecho de primera persona: dos huesos hasta un punto delante del ojo, con el codo hacia fuera y abajo.
func _fp_arms(P, A, dt: float) -> void:
	var ub := _bone("UpperArm.R")
	var fb := _bone("Forearm.R")
	var hb := _bone("Hand.R")
	if ub < 0 or fb < 0 or hb < 0:
		return
	_fpw = lerpf(_fpw, 1.0, 1.0 - exp(-10.0 * dt))
	skel.set_bone_pose_scale(ub, Vector3(1, FP_STRETCH, 1))
	skel.set_bone_pose_scale(fb, Vector3(1, FP_STRETCH, 1))
	skel.set_bone_pose_scale(hb, Vector3(1, 1.0 / FP_STRETCH, 1))
	var pitch := float(P.pitch) if P is Object and P.get("pitch") != null else 0.0
	var sl := _fp_slash(A)
	_fp_tilt = sl
	var T := FP_EYE + Basis(Vector3.RIGHT, pitch) * (FP_HAND + sl)
	var A0 := skel.get_bone_global_pose(ub).origin
	var E0 := skel.get_bone_global_pose(fb).origin
	var H0 := skel.get_bone_global_pose(hb).origin
	var l1 := A0.distance_to(E0)
	var l2 := E0.distance_to(H0)
	var dv := A0.distance_to(T)
	var d := clampf(dv, absf(l1 - l2) + 0.02, l1 + l2 - 0.01)
	var dir := (T - A0).normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pole := Vector3(-0.6, -1.0, -0.3)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var E := A0 + dir * a + perp * h
	_aim(ub, E0 - A0, E - A0, _fpw)
	var E1 := skel.get_bone_global_pose(fb).origin
	var H1 := skel.get_bone_global_pose(hb).origin
	_aim(fb, H1 - E1, (A0 + dir * d) - E1, _fpw)


func _show(prefix: String, on: bool) -> void:
	for mi in model.find_children(prefix + "*", "MeshInstance3D", true, false):
		mi.visible = on


## Reloj del aterrizaje (hero_clips.gd _landing): empieza al tocar suelo tras una caída que hunde el cuerpo y se corta
## al moverse, al atacar o al volver al aire.
func _landing(st: Dictionary, hs: float, A, dt: float) -> void:
	var ground := bool(st.get("ground", true))
	var lk := float(st.get("land", 0.0)) if st.get("land") != null else 0.0
	if ground and not _was_ground and lk > 0.0 and shared and not _fp:
		_land_t = HClips.LAND_FROM
	_was_ground = ground
	if _land_t < 0.0:
		return
	_land_t += dt * HClips.LAND_RATE * (1.0 - 0.2 * clampf(lk, 0.0, 1.0))
	if not ground or _land_t >= HClips.LAND_END or hs > 0.3 or A != null:
		_land_t = -1.0


## Nombre del clip compartido en este AnimationPlayer ("" si no se usan o no está).
func _sh(clip: String) -> String:
	return Shared.ensure(ap, skel, clip) if shared and ap != null else ""


func _play(n: String, blend := 0.18, speed := 1.0) -> void:
	if cur != n:
		# entre ciclos de marcha se conserva el pie adelantado (STEP_PHASE); si no, el clip nuevo empieza en 0 y en el
		# fundido las piernas se cruzan
		var ph := -1.0
		if STEP_PHASE.has(cur) and STEP_PHASE.has(n) and ap.current_animation == cur and ap.current_animation_length > 0.0:
			ph = fposmod(ap.current_animation_position / ap.current_animation_length - float(STEP_PHASE[cur]) + float(STEP_PHASE[n]), 1.0)
		cur = n
		ap.play(n, blend)
		if ph >= 0.0:
			ap.seek(ph * ap.current_animation_length, false)
	ap.speed_scale = speed


## Clip llevado por un reloj del juego (tajo, caída, bloqueo): salta al instante pedido y deja avanzar la mezcla.
## Con solo seek() la mezcla no avanza y se queda la postura anterior.
func _drive(n: String, at: float, dt: float, blend: float) -> void:
	_play(n, blend)
	ap.seek(maxf(0.0, at - dt), false)
	ap.advance(dt)


## Armas del juego en sus manos o a la espalda; con una espada, la suya.
func _dress(hv: Node3D, P, drawn: bool) -> bool:
	var arma := String(P.eq.arma) if P.eq.get("arma") != null else ""
	var staff := String(P.eq.baculo) if P.eq.get("baculo") != null else ""
	var use_staff: bool = String(P.hand) == "baculo" and staff != ""
	var t := String(load("res://scripts/data/ref_data.gd").wpn(arma).get("t", "")) if arma != "" else ""
	var own: bool = SWORDS.has(t)
	var k := "%s|%s|%s|%s" % [arma, staff, P.hand, drawn]
	if k != _gear_k:
		_gear_k = k
		for g in _gear:
			g.get_parent().remove_child(g)
			g.queue_free()
		_gear.clear()
		_show("elf_sword", false) # su espada es la de cisne (_make_swan)
		_show("elf_scabbard", false)
		_own = own
		var sc: float = hv.model.g.scale.x / SCALE
		if use_staff:
			_hold(staff, "Hand.R", sc)
		if arma != "" and not own and t != "puno":
			if drawn and not use_staff:
				_hold(arma, "Hand.L" if t == "arco" else "Hand.R", sc)
				if t == "daga":
					_hold(arma, "Hand.L", sc)
			else:
				_stow(arma, sc)
	return own and drawn and not use_staff


## Espada elfica de hoja curva y empuñadura de cisne (noche 3): en el hueso Sword, a ~1,2 m. Base calculada del eje de su empuñadura.
func _make_swan() -> void:
	var ps = load("res://assets/elf_hero/espada_cisne.glb")
	if ps == null: return
	_swan = ps.instantiate()
	for mi in _swan.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_outline", true)
		mi.set_meta("no_toon", true)
		var m = mi.get_active_material(0) # el cielo azul lo refleja entero: menos metal, como el resto del acero
		if m is BaseMaterial3D:
			m = m.duplicate()
			m.metallic = 0.55
			mi.material_override = m
	# la empuñadura de la espada (eje del cuello de cisne) va en el puño, como las demás armas (GRIP_*), y de ahí al hueso Sword
	var rb := Basis(Vector3(-0.9689, -0.0497, 0.1925), Vector3(0.1864, -0.5369, 0.8183), Vector3(0.0627, 0.8286, 0.5417)).orthonormalized()
	var bl := GRIP_AXIS.normalized()
	var kn := (GRIP_KNUCKLE - bl * GRIP_KNUCKLE.dot(bl)).normalized()
	var full := Basis(kn, bl.cross(kn), bl) * rb * SWAN_S
	var gc := Vector3(0.016, -0.001, -0.165) # centro de su empuñadura
	_swan_hand = _sword_rel.affine_inverse() * Transform3D(full, GRIP_C - full * gc)
	# envainada: del mismo punto de la vieja vaina (cadera izquierda) y a lo largo de su eje; la hoja se curva hacia atrás
	var dd := Vector3(0.174, -0.808, -0.564).normalized()
	var ww := (Vector3(0, 0, -1) - dd * dd.z * -1.0).normalized()
	ww = (ww - dd * ww.dot(dd)).normalized()
	var fb := Basis(ww, dd.cross(ww), dd) * rb * SWAN_S
	var q0 := gc + rb.transposed() * Vector3(0, 0, 0.23) # el punto de la espada que queda en la boca de la vaina
	_swan_rel = skel.get_bone_global_rest(_bone("Hips")).affine_inverse() * Transform3D(fb, Vector3(0.234, 1.013, 0.106) - fb * q0)
	_swan.transform = _swan_hand
	Stance.add(ap, skel, Stance.SWAN_CLIP, Stance.node_points(_swan))
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(_bone("Sword"))
	skel.add_child(at)
	at.add_child(_swan)
	_swan.visible = false
	# la vaina curva y la espada envainada van a la cadera (hueso Hips)
	var vs = load("res://assets/elf_hero/vaina_cisne.glb")
	if vs == null: return
	var ah := BoneAttachment3D.new()
	ah.bone_name = skel.get_bone_name(_bone("Hips"))
	skel.add_child(ah)
	_swan_sc = vs.instantiate()
	_swan_b = ps.instantiate()
	for nd in [_swan_sc, _swan_b]:
		for mi in nd.find_children("*", "GeometryInstance3D", true, false):
			mi.set_meta("no_outline", true)
			mi.set_meta("no_toon", true)
			if nd == _swan_b:
				var m = mi.get_active_material(0)
				if m is BaseMaterial3D:
					m = m.duplicate()
					m.metallic = 0.55
					mi.material_override = m
		nd.transform = _swan_rel
		nd.visible = false
		ah.add_child(nd)


func _attach(bone: String) -> BoneAttachment3D:
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(_bone(bone))
	skel.add_child(at)
	_gear.append(at)
	return at


func _mesh(id: String) -> Node3D:
	var w: Node3D = load("res://scripts/game/hero_model.gd").w_mesh(id)
	for mi in w.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_outline", true)
	return w


func _hold(id: String, bone: String, sc: float) -> void:
	var left := bone.ends_with("L")
	var m := Vector3(-1, 1, 1) if left else Vector3.ONE
	var y := (GRIP_AXIS * m).normalized()
	var x := (GRIP_KNUCKLE * m - y * (GRIP_KNUCKLE * m).dot(y)).normalized()
	var w := _mesh(id)
	w.transform = Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3.ONE * sc), GRIP_C * m)
	_attach(bone).add_child(w)


func _stow(id: String, sc: float) -> void:
	var rest := skel.get_bone_global_rest(_bone("Chest"))
	var w := _mesh(id)
	# cruzada a la espalda, por encima de la capa
	w.transform = rest.affine_inverse() * Transform3D(Basis(Vector3(0, 0, 1), 2.55).scaled_local(Vector3.ONE * sc), Vector3(0.14, 1.46, -0.27))
	_attach("Chest").add_child(w)


func anim(hv: Node3D, P, st: Dictionary, dt: float) -> void:
	if _helm != helmet:
		_set_helmet(helmet)
	var drawn := bool(st.get("drawn", false)) or st.get("atk") != null or bool(st.get("guard", false))
	# el caballo se encabrita (R): la espada sale a la mano para alzarla (main.gd _rear_horse, rider_legs.gd)
	drawn = drawn or float((hv.get_meta("ride_m", {}) as Dictionary).get("rear", 0.0)) > 0.05
	var sword := _dress(hv, P, drawn)
	var hs := float(st.get("hs", 0.0))
	if _fp and _arms != null and Engine.get_process_frames() % 20 == 0:
		_arms.refresh() # armadura o prendas nuevas: también solo brazos
	var A = st.get("atk")
	var Afp = null
	if _fp: # primera persona: el cuerpo no sigue el clip del golpe (la cabeza pasaría por delante de la cámara); solo el brazo traza el tajo
		Afp = A
		A = null
	# sacar o envainar la espada (M, o al equiparla): el clip "draw" entero, sin moverse ni pelear
	if not _seen:
		_seen = true
		_was_sword = sword
	elif sword != _was_sword:
		_was_sword = sword
		_dr_dir = 1 if sword else -1
		_dr = 0.0 if sword else ap.get_animation("draw").length
	if _dr_dir != 0 and (A != null or hs > 0.3 or not bool(st.get("ground", true)) or bool(st.get("dead", false)) or String(st.get("ride", "")) != "" or st.has("roll")
			or bool(st.get("swim", false)) or bool(st.get("guard", false)) or bool(st.get("cast", false)) or bool(st.get("stun", false)) or float(st.get("hurt", 0.0)) > 0.55 or float(st.get("blk", 0.0)) > 0.0):
		_dr_dir = 0
	var lunge := false # clips con la cadera yendo hacia delante: se compensa para que el cuerpo no se aleje de su sitio
	var xf := Transform3D().scaled(Vector3.ONE * SCALE)
	var pose := "" # ajuste de huesos tras el clip
	var calm := false # quieto, en paz y con la espada en la mano
	if bool(st.get("dead", false)):
		_drive("death", minf(float(st.get("dead_t", 99.0)), ap.get_animation("death").length - 0.01), dt, 0.12)
	elif String(st.get("ride", "")) != "":
		_play("guard" if A != null else "idle", 0.2)
		ap.advance(dt)
		_rider.motion = hv.get_meta("ride_m", {})
		_rider.reins = 0 if A != null else (1 if drawn or float(_rider.motion.get("rear", 0.0)) > 0.0 else 2)
		_rider.sword_rel = _sword_rel
		_rider.grip_axis = GRIP_AXIS
		_rider.grip_knuckle = GRIP_KNUCKLE
		_rider.sword_follow = sword and A == null
		_rider.drive(false, false, hs, dt)
		# la cadera, donde la tiene sentada el héroe (así vale para cualquier montura)
		var hip: float = hv.to_local(hv.model.body.global_position).y if hv.is_inside_tree() else HIP * SCALE
		xf.origin.y = hip - HIP * SCALE - 0.24 # sentado en la silla, no encima
		if A != null:
			_swing_to(A, dt, true)
	elif st.has("roll") and _sh("roll") != "": # la voltereta del héroe (el giro va en la cadera del clip)
		var rc := _sh("roll")
		_drive(rc, clampf(float(st.roll), 0.0, 1.0) * (ap.get_animation(rc).length - 0.01), dt, 0.06)
	elif st.has("roll"):
		_play("jog", 0.05)
		ap.advance(dt)
		pose = "tuck"
		var c := Vector3(0, 0.62, 0)
		xf = Transform3D(Basis(), c) * Transform3D(Basis(Vector3.RIGHT, TAU * float(st.roll)), Vector3.ZERO) * Transform3D(Basis(), -c) * Transform3D(xf.basis, Vector3(0, -0.28, 0))
	elif bool(st.get("fly", false)) and A == null and not bool(st.get("guard", false)) and not bool(st.get("cast", false)) and _sh("fly_hover") != "":
		var fc := HClips.fly_clip(st) # el mismo reparto de clips de vuelo que el héroe
		var fn := _sh(String(fc[0]))
		if fn == "":
			fn = _sh("fly_hover")
		if float(fc[2]) >= 0.0:
			_drive(fn, float(fc[2]) * (ap.get_animation(fn).length - 0.01), dt, HClips.FLY_FADE)
		else:
			_play(fn, HClips.FLY_FADE, float(fc[1]))
			ap.advance(dt)
		var tk := fn.ends_with("fly_takeoff") or fn.ends_with("fly_land")
		var want := Vector2(0.0 if tk else clampf(-float(st.get("fvy", 0.0)) * HClips.PITCH_K, -HClips.PITCH_MAX, HClips.PITCH_MAX),
			clampf(-float(st.get("turn", 0.0)) * HClips.BANK_K, -HClips.BANK_MAX, HClips.BANK_MAX))
		_fly_tilt = _fly_tilt.lerp(want, 1.0 - exp(-dt * 5.0))
		var c := Vector3(0, HIP * SCALE, 0)
		xf = Transform3D(Basis(), c) * Transform3D(Basis.from_euler(Vector3(_fly_tilt.x, 0.0, _fly_tilt.y)), Vector3.ZERO) * Transform3D(Basis(), -c) * xf
	elif A != null:
		_swing_to(A, dt)
		lunge = true
	elif _dr_dir != 0:
		var len_ := ap.get_animation("draw").length
		_dr = clampf(_dr + dt * (DRAW_SPD if _dr_dir > 0 else -SHEATH_SPD), 0.0, len_)
		_drive("draw", minf(_dr, len_ - 0.01), dt, 0.1)
		lunge = true
		if (_dr_dir > 0 and _dr >= len_) or (_dr_dir < 0 and _dr <= 0.0):
			_dr_dir = 0
	elif bool(st.get("swim", false)):
		_play("jog" if hs > 0.4 else "idle", 0.25, 0.7)
		ap.advance(dt)
		var c := Vector3(0, 0.95, 0)
		xf = Transform3D(Basis(), c) * Transform3D(Basis(Vector3.RIGHT, 1.15 if hs > 0.4 else 0.25), Vector3.ZERO) * Transform3D(Basis(), -c) * xf
	elif float(st.get("blk", 0.0)) > 0.0:
		_drive("block", (1.0 - float(st.blk)) * 0.5, dt, 0.06)
	elif bool(st.get("stun", false)) or float(st.get("hurt", 0.0)) > 0.55:
		_play("hit", 0.06)
		ap.advance(dt)
	elif bool(st.get("guard", false)) and ap.has_animation("sw_block"):
		_drive("sw_block", SW_GUARD, dt, 0.12)
	elif bool(st.get("guard", false)) or bool(st.get("cast", false)):
		_play("guard", 0.12)
		ap.advance(dt)
	elif not bool(st.get("ground", true)) and not bool(st.get("fly", false)) and not bool(st.get("climb", false)):
		var vy := float(st.get("vy", 0.0)) if st.get("vy") != null else 0.0
		var js := _sh("leap_air") if bool(st.get("leap", false)) else _sh("jump_start" if vy > 1.5 else "jump_loop")
		if js.ends_with("jump_start"): # subiendo: el impulso, sostenido en su punto alto (como el héroe)
			_drive(js, clampf(0.55 + 0.1 * vy / 8.0, 0.35, 0.65) * ap.get_animation(js).length, dt, 0.12)
		elif js != "":
			_play(js, 0.22)
			ap.advance(dt)
		else:
			_drive("run", 0.16 if vy > 0.0 else 0.30, dt, 0.12)
	else:
		var k := hs / SCALE
		if hs <= 0.3:
			var turn := float(st.get("turn", 0.0))
			var rest := "turn_l" if turn > 1.4 else ("turn_r" if turn < -1.4 else "idle")
			calm = rest == "idle" and sword and not _fp and A == null and not bool(st.get("sneak", false)) and ap.has_animation(Stance.SWAN_CLIP)
			if _land_t >= 0.0 and _sh("jump_land") != "": # recién caído y quieto: el aterrizaje del héroe
				pose = "land"
				_drive(_sh("jump_land"), _land_t, dt, 0.08)
			elif calm and _still > REST_AFTER:
				_play(Stance.SWAN_CLIP, 0.8)
			else:
				_play(rest, 0.2)
		elif k < WALK_TO:
			_play("stride", 0.2, clampf(k / WALK, 0.35, 2.3))
		elif k >= RUN_FROM and not sword and String(P.hand) != "baculo": # sin espada no hay brazo quieto: bracea
			_play("sprint_free_all", 0.2, clampf(k / SPRINT, 0.48, 1.3))
		elif k < RUN_FROM:
			_play("jog", 0.2, clampf(k / JOG, 0.6, 1.4))
		elif k < SPRINT_FROM:
			_play("run", 0.2, clampf(k / RUN, 0.75, 1.4))
		else:
			_play("sprint_all", 0.2, clampf(k / SPRINT, 0.7, 1.3))
		ap.advance(dt)
		_run_mix(hs, dt)
		if bool(st.get("sneak", false)):
			pose = "sneak"
	_still = _still + dt if calm else 0.0
	_landing(st, hs, A, dt)
	if lunge:
		var h := skel.get_bone_global_pose(_bone("Hips")).origin
		xf.origin -= Vector3(h.x - 0.01, 0.0, h.z + 0.07) * SCALE * 0.8
	var on_foot: bool = not _fp and String(st.get("ride", "")) == "" and bool(st.get("ground", true)) and not bool(st.get("swim", false)) and not bool(st.get("dead", false)) and not st.has("roll") and A == null
	var tilt := Run.lean(_tilt, float(st.get("hs", 0.0)), float(st.get("turn", 0.0)), dt, on_foot)
	if on_foot:
		xf = Transform3D(Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y))) * xf
	if pose == "land": # el clip ya agacha el cuerpo
		pose = ""
	elif st.has("land") and A == null and pose == "": # aterrizaje: el cuerpo se hunde y se encoge, más cuanto más alta la caída
		xf.origin.y -= float(st.land) * 0.20 * SCALE
	model.transform = xf
	_run_feel(st, dt)
	if A == null:
		_last_atk = null
	_pose(pose)
	_life(dt, st, A)
	if _fp and not bool(st.get("dead", false)) and not bool(st.get("swim", false)):
		_fp_arms(P, Afp, dt)
	if on_foot and pose == "" and not st.has("land") and cur in ["idle", "turn_l", "turn_r", "stride", "jog", "run", "sprint_all", "sprint_free_all"]:
		_feet.apply(skel, dt) # el pie apoyado no gira ni resbala con el cuerpo
	else:
		_feet.reset()
	var posed := cur == Stance.SWAN_CLIP
	_stw = move_toward(_stw, 1.0 if posed else 0.0, dt / (0.8 if posed else 0.22))
	var shrun := cur.begins_with("sh/run_")
	if (posed or STOWED.has(cur) or shrun) and (drawn or String(P.hand) == "baculo"):
		var staff_hand := String(P.hand) == "baculo"
		var ran := (cur == "jog" or cur == "run" or cur == "sprint" or cur == "sprint_all") and not staff_hand and not _fp
		_turnw = move_toward(_turnw, 0.0 if ran else 1.0, dt / 0.22)
		# en la carrera de espada compartida, la hoja baja hacia delante por fuera de la pierna (como el héroe)
		_carry(staff_hand, minf(_turnw, 1.0 - _stw), RUN_BLADE if shrun and not staff_hand and not _fp else Vector3.ZERO)
		if sword:
			_sword_in_hand(0.0 if staff_hand else 1.0 - _turnw)
			Stance.plant(skel, ap, Stance.SWAN_CLIP, _stw)
	else:
		_turnw = 1.0 # un tajo la devuelve a la empuñadura normal
	if _swan:
		var sheathed: bool = (STOWED.has(cur) or shrun) and not sword
		_swan.visible = _own and not sheathed
		if _swan_b:
			_swan_b.visible = _own and sheathed
			_swan_sc.visible = _own and not _fp


## La inclinación del cuerpo entero y los escalones los pone hero_visual (move_feel.gd); aquí, el reparto en la columna
## y la cabeza que se adelanta hacia donde se corre. Los brazos siguen el vaivén de los clips.
func _run_feel(st: Dictionary, dt: float) -> void:
	var lf := float(st.get("lean_f", 0.0))
	_turn_bone("Spine", Vector3.RIGHT, lf * 0.45)
	_turn_bone("Neck", Vector3.RIGHT, -lf * 0.30)
	# al girar, la cabeza mira primero a donde se quiere ir, luego van los hombros y al final la cadera
	var k := minf(1.0, dt * 11.0)
	_lead_c = lerpf(_lead_c, float(st.get("lead_c", 0.0)), k)
	_lead_h = lerpf(_lead_h, float(st.get("lead_h", st.get("look_h", 0.0))), k)
	_turn_bone("Chest", Vector3.UP, _lead_c)
	var hy := _lead_h
	_turn_bone("Neck", Vector3.UP, hy * 0.45)
	_turn_bone("Head", Vector3.UP, hy * 0.55)
	model.rotation.z = 0.0
	var ld := float(st.get("land", 0.0))
	if ld > 0.0:
		_turn_bone("Spine", Vector3.RIGHT, ld * 0.40)
		_turn_bone("Neck", Vector3.RIGHT, -ld * 0.25)
		for s in ["L", "R"]:
			_turn_bone("Thigh." + s, Vector3.RIGHT, -ld * 0.55)
			_turn_bone("Shin." + s, Vector3.RIGHT, ld * 0.75)


## El tajo sigue el reloj del golpe del juego: preparación, golpe y recuperación.
func _swing_to(A: Dictionary, dt: float, mounted := false) -> void: # a caballo siguen los tajos de antes (los clips nuevos se hicieron de pie)
	if _last_atk == null or float(A.t) < float(_last_atk):
		_swing = 2 if bool(A.get("big", false)) else ((_swing + 1) % 3 if _last_atk != null else 0)
	_last_atk = float(A.t)
	var t := float(A.t)
	var key := ""
	if ap.has_animation("sw_slash") and not mounted:
		if bool(A.get("big", false)): key = "heavy"
		else:
			match String(A.get("ty", "sl")):
				"ov": key = "over"
				"pk": key = "thrust"
				_: key = "slash_b" if int(A.get("side", 1)) < 0 else "slash"
	var S: Array = SW[key] if key != "" else SWINGS[_swing]
	var wu := maxf(0.001, float(A.get("wu", float(A.dur) * 0.35)))
	var rl := maxf(0.001, float(A.get("rl", float(A.dur) * 0.3)))
	var rc := maxf(0.001, float(A.get("rc", float(A.dur) - wu - rl)))
	var f: float
	if t < wu:
		f = float(S[1]) * t / wu
	elif t < wu + rl:
		f = lerpf(float(S[1]), float(S[2]), (t - wu) / rl)
	else:
		f = lerpf(float(S[2]), float(S[3]) if S.size() > 3 else 0.85, minf(1.0, (t - wu - rl) / rc))
	_drive(S[0], f * ap.get_animation(S[0]).length, dt, 0.08)


## Color de la piel de la cara (de la textura, junto a la mejilla) para los párpados.
func _skin_color() -> Color:
	var mi := model.find_child("elf_body_armored", true, false) as MeshInstance3D
	var fallback := Color(0.86, 0.72, 0.68)
	if mi == null:
		return fallback
	var m := mi.mesh.surface_get_material(0) as BaseMaterial3D
	var arr := mi.mesh.surface_get_arrays(0)
	if m == null or m.albedo_texture == null:
		return fallback
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var best := 0
	var bd := 1e9
	for i in v.size():
		var d := v[i].distance_squared_to(Vector3(0.045, 1.745, 0.075))
		if d < bd:
			bd = d
			best = i
	_skin_uv = uv[best]
	var img := m.albedo_texture.get_image()
	if img == null:
		return fallback
	if img.is_compressed():
		img.decompress()
	var c := img.get_pixelv(Vector2i(clampi(int(uv[best].x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv[best].y * img.get_height()), 0, img.get_height() - 1)))
	return c if c.a > 0.5 else fallback


## Dos láminas de placa por muslo, sujetas al hueso del muslo, con el material de la armadura (mismo brillo y color en cada aspecto).
## La rodillera del modelo va pesada solo a la espinillera: al doblar la rodilla (agachado, a caballo) gira con la
## espinilla y se aparta del frente de la rodilla. Aquí sus vértices pasan a seguir en parte al muslo (más cuanto más arriba),
## así se queda sobre la rodilla en cualquier postura.
const KNEE_Y0 := 0.50 # por debajo, solo espinilla
const KNEE_Y1 := 0.64 # por encima, el reparto máximo
const KNEE_THIGH := 0.60


func _fix_knees() -> void:
	var mi := model.find_child("elf_armor", true, false) as MeshInstance3D
	if mi == null:
		return
	var pair := {}
	for side in ["L", "R"]:
		var g := _bone("Greave." + side)
		var t := _bone("Thigh." + side)
		if g >= 0 and t >= 0:
			pair[g] = t
	if pair.is_empty():
		return
	var ar := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var bn: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var wt: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	if v.is_empty() or bn.size() % v.size() != 0 or bn.size() == v.size():
		return
	var per := bn.size() / v.size()
	var changed := 0
	for i in v.size():
		var y := v[i].y
		if y <= KNEE_Y0 or y > 0.80:
			continue
		var share := KNEE_THIGH * smoothstep(KNEE_Y0, KNEE_Y1, y)
		for k in per:
			var b := bn[i * per + k]
			if pair.has(b) and wt[i * per + k] > 0.5:
				var free := -1
				for m in per:
					if wt[i * per + m] <= 0.0001:
						free = m
						break
				if free >= 0:
					var take: float = wt[i * per + k] * share
					bn[i * per + free] = pair[b]
					wt[i * per + free] = take
					wt[i * per + k] -= take
					changed += 1
				break
	if changed == 0:
		return
	ar[Mesh.ARRAY_BONES] = bn
	ar[Mesh.ARRAY_WEIGHTS] = wt
	var old := mi.mesh
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	am.surface_set_material(0, old.surface_get_material(0))
	mi.mesh = am


func _hip_plates() -> void:
	var mi := model.find_child("elf_armor", true, false) as MeshInstance3D
	if HipPlates.rig(mi, skel) > 0:
		skel.add_child(HipPlates.new())


func _make_lids() -> void:
	var hb := _bone("Head")
	if hb < 0:
		return
	var rest := skel.get_bone_global_rest(hb).affine_inverse()
	var face := model.find_child("elf_body_armored", true, false) as MeshInstance3D
	_skin_color() # fija _skin_uv
	var mat := StandardMaterial3D.new() # piel lisa, sin brillo: la de la cara lleva mapas que no valen para un punto
	mat.albedo_color = _skin_color() * LID_TONE * Color(1.0, 0.95, 0.91)
	mat.roughness = 0.85
	mat.metallic = 0.0
	mat.metallic_specular = 0.15
	for side in [1.0, -1.0]:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 12
		sp.rings = 6
		var ar := sp.get_mesh_arrays()
		var uvs := PackedVector2Array()
		uvs.resize((ar[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		uvs.fill(_skin_uv) # todo el párpado muestrea un punto de la mejilla: mismo color y luz que la cara
		ar[Mesh.ARRAY_TEX_UV] = uvs
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
		mi.mesh = am
		mi.material_override = mat
		mi.set_meta("no_toon", true)
		mi.set_meta("no_outline", true)
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var at := BoneAttachment3D.new()
		at.bone_name = skel.get_bone_name(hb)
		skel.add_child(at)
		at.add_child(mi)
		mi.set_meta("home", rest * Transform3D(Basis(), Vector3(EYE.x * side, EYE.y, EYE.z)))
		_lids.append(mi)


## Vida en la cara: la cabeza mira a un lado y vuelve, parpadea, respira y abre la boca al golpear o al recibir un golpe.
func _life(dt: float, st: Dictionary, A) -> void:
	_clock += dt
	var dead := bool(st.get("dead", false))
	var hs := float(st.get("hs", 0.0))
	_gaze_in -= dt
	if _gaze_in <= 0.0:
		_gaze_to = Vector2(_rng.randf_range(-0.40, 0.40), _rng.randf_range(-0.14, 0.10)) if _rng.randf() < 0.6 else Vector2.ZERO
		_gaze_in = _rng.randf_range(1.3, 3.8)
	_gaze = _gaze.lerp(_gaze_to, 1.0 - exp(-2.4 * dt))
	var amp := 0.0 if dead else (1.0 if hs <= 0.3 else 0.2)
	var yaw := _gaze.x * amp
	var pit := _gaze.y * amp + sin(_clock * 1.6) * 0.012 * amp
	_turn_bone("Neck", Vector3.UP, yaw * 0.4)
	_turn_bone("Head", Vector3.UP, yaw * 0.6)
	_turn_bone("Neck", Vector3.RIGHT, pit * 0.4)
	_turn_bone("Head", Vector3.RIGHT, pit * 0.6)
	_turn_bone("Chest", Vector3.RIGHT, sin(_clock * 1.5) * 0.010)
	# gestos: al recibir un golpe echa la cabeza atrás; al golpear la baja, con la mirada al frente
	var hurt := bool(st.get("stun", false)) or float(st.get("hurt", 0.0)) > 0.55
	var jt := 0.0
	if dead:
		jt = 0.30
	elif hurt:
		jt = -0.28
	elif A != null and float(A.t) > float(A.get("wu", 0.0)) * 0.7 and float(A.t) < float(A.get("wu", 0.0)) + float(A.get("rl", 0.2)) + 0.12:
		jt = 0.14
	_nod = lerpf(_nod, jt, 1.0 - exp(-14.0 * dt))
	_turn_bone("Neck", Vector3.RIGHT, _nod * 0.4)
	_turn_bone("Head", Vector3.RIGHT, _nod * 0.6)
	# párpados
	_blink_in -= dt
	if _blink < 0.0 and _blink_in <= 0.0:
		_blink = 0.0
	var o := 0.0
	if _blink >= 0.0:
		_blink += dt
		o = clampf(_blink / 0.06, 0.0, 1.0) if _blink < 0.09 else clampf(1.0 - (_blink - 0.09) / 0.09, 0.0, 1.0)
		if _blink >= 0.18:
			_blink = -1.0
			_blink_in = 0.18 if _rng.randf() < 0.18 else _rng.randf_range(2.0, 5.5)
	if dead and float(st.get("dead_t", 99.0)) > 0.25:
		o = 1.0
	elif hurt:
		o = maxf(o, 0.75)
	for l in _lids:
		l.visible = o > 0.04 and visible and not _fp
		if l.visible:
			var home: Transform3D = l.get_meta("home")
			l.transform = home * Transform3D(Basis.from_scale(Vector3(LID.x, LID.y * o, LID.z)), Vector3(0.0, LID.y * (1.0 - o) * 0.9, 0.0))


func _turn_bone(name_: String, axis: Vector3, a: float) -> void:
	var b := _bone(name_)
	if b >= 0:
		skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b) * Quaternion(axis, a))


func _pose(kind: String) -> void:
	if kind == "":
		return
	var k: Array = {"ride": [-1.35, 1.40, 0.05, 0.34], "tuck": [-1.9, 2.1, 0.7, 0.05], "sneak": [-0.85, 1.55, 0.28, 0.10]}[kind]
	if kind == "sneak":
		# agachado: pasos cortos y bajos. El clip de andar levantaría la rodilla hasta la cintura, así que se
		# le deja una parte del vaivén de piernas y brazos y la agachada se pone encima
		for b in ["Thigh.", "Shin.", "Foot.", "UpperArm.", "Forearm."]:
			for s in ["L", "R"]:
				var i := _bone(b + s)
				if i >= 0:
					var r := skel.get_bone_rest(i).basis.get_rotation_quaternion()
					skel.set_bone_pose_rotation(i, r.slerp(skel.get_bone_pose_rotation(i), 0.5 if b.begins_with("Thigh") or b.begins_with("Shin") else 0.55))
	for s in ["L", "R"]:
		_turn_bone("Thigh." + s, Vector3.RIGHT, k[0])
		_turn_bone("Thigh." + s, Vector3.BACK, k[3] if s == "L" else -k[3])
		_turn_bone("Shin." + s, Vector3.RIGHT, k[1])
		_turn_bone("Foot." + s, Vector3.RIGHT, -(k[0] + k[1]) if kind == "sneak" else 0.0)
	_turn_bone("Spine", Vector3.RIGHT, k[2])
	_turn_bone("Neck", Vector3.RIGHT, -k[2] * (0.9 if kind == "sneak" else 0.6))
	if kind == "sneak":
		_turn_bone("Head", Vector3.RIGHT, -0.12) # la mirada al frente, no al suelo
		model.position.y -= 0.28


func _close_hand() -> void:
	for b in _fingers:
		skel.set_bone_pose_rotation(b, _fingers[b])


## Cierra el puño y gira la muñeca: la hoja baja hacia delante (el báculo, casi derecho).
func _carry(staff: bool, turn_w := 1.0, axis := Vector3.ZERO) -> void:
	_close_hand()
	var h := _bone("Hand.R")
	var G := skel.get_bone_global_pose(h)
	var now := (G.basis * GRIP_AXIS).normalized()
	var want := Vector3(-0.10, 0.92, 0.38).normalized() if staff else Vector3(-0.18, -0.60, 0.78).normalized()
	if axis != Vector3.ZERO:
		want = axis.normalized()
	if _fp and _fpw > 0.5:
		want = Vector3(0.18 + _fp_tilt.x * 1.2, 0.62 + _fp_tilt.y * 1.5, 0.76).normalized() if not staff else Vector3(0.05, 0.95, 0.3).normalized() # a la vista: la hoja arriba y al frente
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), turn_w))
	var local := skel.get_bone_global_pose(skel.get_bone_parent(h)).basis.inverse() * turn * G.basis
	skel.set_bone_pose_rotation(h, local.get_rotation_quaternion())


## En los clips de paseo la espada va envainada: si la llevas desenvainada, se la pone en el puño.
func _sword_in_hand(reverse := 0.0) -> void:
	_close_hand()
	var sw := _bone("Sword")
	var want := skel.get_bone_global_pose(_bone("Hand.R")) * Stance.flip(_sword_rel, reverse)
	var par := skel.get_bone_parent(sw)
	var local := want if par < 0 else skel.get_bone_global_pose(par).affine_inverse() * want
	skel.set_bone_pose_position(sw, local.origin)
	skel.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
