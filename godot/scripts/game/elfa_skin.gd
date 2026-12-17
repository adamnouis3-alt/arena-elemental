## La elfa de armadura de plata y hojas doradas (assets/elfa/): personaje elegible igual que el elfo (elf_skin.gd la crea
## cuando la elección es "elfa"; misma interfaz: skin, build, set_first_person, anim). Reposo, andar, trote, esprint,
## agacharse, saltar, rodar, tres tajos, bloqueo, guardia, golpe y caída; con la espada élfica en la mano usa sus clips
## «esp_*». El modelo trae sus clips; los de combate (c_*) son los del elfo llevados a su esqueleto (retarget_combate.gd).
## La cara (parpadeo, mirada, materiales) la lleva cara.gd. Sin elfa.glb (pesa 106 MB y no va al repositorio) no está disponible.
extends Node3D

const DIR := "res://assets/elfa/"
const PATH := DIR + "elfa.glb"
const SWORD := DIR + "espada_produccion.glb"
const SWORD_GRIP := DIR + "espada_agarre.json"
const COMBAT := DIR + "elfa_combate.res"
const HEIGHT := 1.78 # alto de la cabeza (hueso Head + 0,22) en metros
const SWORDS := ["espada", "elfica"] # tipos de arma que se ven como su espada
const SWINGS := [["c_attack", 0.09, 0.28], ["c_attack2", 0.11, 0.28], ["c_attack3", 0.14, 0.34]]
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump",
	"esp_idle", "esp_walk", "esp_run", "esp_run2", "esp_agachado_andar", "c_guard"]
## clip: [metros por segundo que avanza a velocidad 1 (sin escalar el cuerpo)]
const SPEED := {"Walk": 1.148, "Jog_Fwd": 6.251, "Sprint": 9.46, "Crouch_Fwd": 0.811,
	"esp_walk": 1.521, "esp_run": 4.198, "esp_run2": 4.446, "esp_agachado_andar": 0.56}

## Piezas de la armadura según la ranura de equipo (P.eq, elf_gear.gd PARTS): sin la pieza puesta no se ve su malla.
const PART_MESHES := {"yelmo": ["helmet", "borla"], "armadura": ["torso", "faldar_L", "faldar_R"], "hombreras": ["shoulder_L", "shoulder_R"],
	"brazales": ["brazal_L", "brazal_R", "codal_L", "codal_R"], "guantes": ["hand_L", "hand_R"],
	"quijotes": ["quijote_L", "quijote_R", "rodillera_L", "rodillera_R"], "grebas": ["greba_L", "greba_R"], "botas": ["foot_L", "foot_R"]}
const PARTS := {"armadura": "arm_guardiana", "yelmo": "g_yelmo", "hombreras": "g_hombreras", "brazales": "g_brazales", "guantes": "g_guantes",
	"quijotes": "g_quijotes", "grebas": "g_grebas", "botas": "g_botas"}

static var helmet := true # (F7 lo cambia en ElfSkin; aquí el yelmo es parte de la armadura)

var skin := "elfa"
var model: Node3D
var holder: Node3D
var skel: Skeleton3D
var ap: AnimationPlayer
var face: Node
var sword: Node3D
var cur := ""
var shared := false
var _k := 1.0 # escala del cuerpo
var _fp := false
var _arms # fp_arms.gd: solo brazos y manos en primera persona
var _fph # fp_hand.gd: dónde va la mano en primera persona
var _blade_l := Vector3(0, 1, 0) # eje de la hoja y de los nudillos en el hueso de la mano (espada_agarre.json)
var _knuck_l := Vector3(0, 0, 1)
var _swing := 0
var _last_atk = null
var _was_sword := false
var _seen := false
var _dr := 0.0 # sacar y envainar: segundo del clip en curso
var _dr_clip := ""
var _land := -1.0
var _was_ground := true
var _parts_key := ""


static func available() -> bool:
	return ResourceLoader.exists(PATH)


func build(want := "elfa") -> void:
	skin = want
	holder = Node3D.new()
	add_child(holder)
	model = (load(PATH) as PackedScene).instantiate()
	holder.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	ap = model.find_children("*", "AnimationPlayer", true, false)[0]
	var lib := ap.get_animation_library("")
	var lc := load(COMBAT) as AnimationLibrary
	for n in lc.get_animation_list():
		if not lib.has_animation(n):
			lib.add_animation(n, lc.get_animation(n))
	for n in LOOPS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("Idle")
	ap.seek(0.0, true)
	ap.advance(0.0)
	skel.force_update_all_bone_transforms()
	# escala y suelo: la cabeza a HEIGHT y el pie más bajo en y=0
	var head := _wy("Head") + 0.22
	var low := head
	for b in ["Foot.L", "Foot.R", "Toe.L", "Toe.R"]:
		if skel.find_bone(b) >= 0:
			low = minf(low, _wy(b))
	low -= 0.065 # del hueso del pie a la suela
	_k = HEIGHT / maxf(head - low, 0.5)
	holder.scale = Vector3.ONE * _k
	holder.position.y = -low * _k
	face = (load(DIR + "cara.gd") as GDScript).new()
	add_child(face)
	face.preparar(model)
	for mi in model.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_toon", true)
		mi.set_meta("no_outline", true)
		(mi as GeometryInstance3D).extra_cull_margin = 1.0
	_make_sword()
	_arms = load("res://scripts/game/fp_arms.gd").new()
	_arms.setup(model, skel, ["Clavicle.R", "Clavicle.L"], [])
	_fph = load("res://scripts/game/fp_hand.gd").new()
	_play("Idle", 0.0)


## Altura (en el espacio de holder, sin escalar) de un hueso.
func _wy(bone: String) -> float:
	return (holder.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone))).origin.y


func _make_sword() -> void:
	var gj = JSON.parse_string(FileAccess.get_file_as_string(SWORD_GRIP))
	var bi := skel.find_bone("Hand.R")
	if gj == null or bi < 0 or not ResourceLoader.exists(SWORD):
		return
	var d := Vector3(gj.hoja[0], gj.hoja[1], gj.hoja[2]).normalized()
	var kn := Vector3(gj.nudillos[0], gj.nudillos[1], gj.nudillos[2])
	var w := (kn - d * d.dot(kn)).normalized()
	_blade_l = d
	_knuck_l = kn
	var ba := BoneAttachment3D.new()
	ba.name = "Mano_R_espada"
	skel.add_child(ba)
	ba.bone_name = "Hand.R"
	sword = (load(SWORD) as PackedScene).instantiate()
	ba.add_child(sword)
	var y := -d
	var z := w.cross(y).normalized()
	sword.transform = Transform3D(Basis(w, y, z), Vector3(gj.centro[0], gj.centro[1], gj.centro[2]))
	sword.visible = false
	for mi in sword.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_toon", true)
		mi.set_meta("no_outline", true)


## Pone las piezas de la armadura según P.eq. La primera vez que juegas con la elfa, si no tienes ninguna pieza
## (ni puesta ni en la mochila), se te da el conjunto entero puesto.
func _parts(P) -> void:
	var key := ""
	for sl in PARTS:
		key += "1" if P.eq.get(sl) == PARTS[sl] else "0"
	if key == "00000000" and not P.has_meta("elfa_kit"):
		P.set_meta("elfa_kit", true)
		var none := true
		for sl in PARTS:
			if int(P.inv.get(PARTS[sl], 0)) > 0:
				none = false
		if none:
			for sl in PARTS:
				P.eq[sl] = PARTS[sl]
			key = "11111111"
	if key == _parts_key:
		return
	_parts_key = key
	for sl in PART_MESHES:
		var on: bool = P.eq.get(sl) == PARTS[sl]
		for n in PART_MESHES[sl]:
			var mi := model.find_child(n, true, false)
			if mi != null:
				mi.set_meta("armor_on", on)
				mi.visible = on and not (_fp and sl == "yelmo")


func set_first_person(on: bool) -> void:
	if on != _fp:
		_fp = on
		if _arms != null:
			_arms.apply(on)
	if model != null:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name)
			# sin cabeza, pelo ni yelmo: la cámara está dentro de la cabeza
			if n in ["pelo", "trenzas", "pestanas", "low", "eye_L", "eye_R", "dientes", "dientes_bajos", "lengua", "boca_interior"]:
				mi.visible = not on
			elif n == "helmet":
				mi.visible = not on and bool(mi.get_meta("armor_on", true))


func _play(n: String, blend := 0.18, speed := 1.0) -> void:
	if not ap.has_animation(n):
		return
	if cur != n:
		cur = n
		ap.play(n, blend)
	ap.speed_scale = speed


## Clip llevado por un reloj del juego (tajo, caída, bloqueo, rodar).
func _drive(n: String, at: float, dt: float, blend: float) -> void:
	if not ap.has_animation(n):
		return
	_play(n, blend)
	ap.seek(maxf(0.0, at - dt), false)
	ap.advance(dt)


func _len(n: String) -> float:
	return ap.get_animation(n).length if ap.has_animation(n) else 1.0


func _swing_to(A: Dictionary, dt: float) -> void:
	if _last_atk == null or float(A.t) < float(_last_atk):
		_swing = 2 if bool(A.get("big", false)) else ((_swing + 1) % 3 if _last_atk != null else 0)
	_last_atk = float(A.t)
	var S: Array = SWINGS[_swing]
	var t := float(A.t)
	var wu := maxf(0.001, float(A.get("wu", float(A.dur) * 0.35)))
	var rl := maxf(0.001, float(A.get("rl", float(A.dur) * 0.3)))
	var rc := maxf(0.001, float(A.get("rc", float(A.dur) - wu - rl)))
	var f: float
	if t < wu:
		f = float(S[1]) * t / wu
	elif t < wu + rl:
		f = lerpf(float(S[1]), float(S[2]), (t - wu) / rl)
	else:
		f = lerpf(float(S[2]), 0.85, minf(1.0, (t - wu - rl) / rc))
	_drive(S[0], f * _len(S[0]), dt, 0.08)


## ¿Lleva la espada élfica en esta mano? (el arma equipada es una espada y está desenvainada)
func _dress(P, drawn: bool) -> bool:
	var arma := String(P.eq.arma) if P.eq.get("arma") != null else ""
	var t := String(load("res://scripts/data/ref_data.gd").wpn(arma).get("t", "")) if arma != "" else ""
	return SWORDS.has(t) and drawn and String(P.hand) != "baculo"


func anim(hv: Node3D, P, st: Dictionary, dt: float) -> void:
	_parts(P)
	var drawn := bool(st.get("drawn", false)) or st.get("atk") != null or bool(st.get("guard", false))
	var armed := _dress(P, drawn)
	var hs := float(st.get("hs", 0.0))
	var A = st.get("atk")
	if _fp:
		A = null
	var ground := bool(st.get("ground", true))
	# sacar y envainar: el clip de la elfa, quieta
	if not _seen:
		_seen = true
		_was_sword = armed
	elif armed != _was_sword:
		_was_sword = armed
		_dr_clip = "esp_sacar" if armed else "esp_envainar"
		_dr = 0.0
	if _dr_clip != "" and (A != null or hs > 0.3 or not ground or bool(st.get("dead", false)) or st.has("roll")
			or String(st.get("ride", "")) != "" or bool(st.get("swim", false)) or bool(st.get("guard", false)) or bool(st.get("stun", false))):
		_dr_clip = ""
	var xf := Transform3D()
	var pose_sword := armed
	if bool(st.get("dead", false)):
		_drive("c_death", minf(float(st.get("dead_t", 99.0)), _len("c_death") - 0.01), dt, 0.12)
	elif String(st.get("ride", "")) != "":
		_play("Idle" if not armed else "esp_idle", 0.2)
		ap.advance(dt)
		var hip: float = hv.to_local(hv.model.body.global_position).y if hv.is_inside_tree() else 0.9
		xf.origin.y = hip - 0.95 - 0.24
		if A != null:
			_swing_to(A, dt)
	elif st.has("roll"):
		_drive("Roll", clampf(float(st.roll), 0.0, 1.0) * (_len("Roll") - 0.01), dt, 0.06)
	elif A != null:
		_swing_to(A, dt)
	elif _dr_clip != "":
		_dr += dt
		_drive(_dr_clip, minf(_dr, _len(_dr_clip) - 0.01), dt, 0.1)
		pose_sword = true
		if _dr >= _len(_dr_clip):
			_dr_clip = ""
	elif bool(st.get("swim", false)):
		_play("Jog_Fwd" if hs > 0.4 else "Idle", 0.25, 0.7)
		ap.advance(dt)
		var c := Vector3(0, 0.95, 0)
		xf = Transform3D(Basis(), c) * Transform3D(Basis(Vector3.RIGHT, 1.15 if hs > 0.4 else 0.25), Vector3.ZERO) * Transform3D(Basis(), -c)
	elif float(st.get("blk", 0.0)) > 0.0:
		_drive("c_block", (1.0 - float(st.blk)) * 0.5, dt, 0.06)
	elif bool(st.get("stun", false)) or float(st.get("hurt", 0.0)) > 0.55:
		_play("c_hit", 0.06)
		ap.advance(dt)
	elif bool(st.get("guard", false)) or bool(st.get("cast", false)):
		_play("c_guard", 0.12)
		ap.advance(dt)
	elif not ground and not bool(st.get("fly", false)) and not bool(st.get("climb", false)):
		var vy := float(st.get("vy", 0.0)) if st.get("vy") != null else 0.0
		if vy > 1.5:
			_drive("Jump_Start", clampf(0.55 + 0.1 * vy / 8.0, 0.35, 0.65) * _len("Jump_Start"), dt, 0.12)
		else:
			_play("Jump", 0.22)
			ap.advance(dt)
	elif bool(st.get("fly", false)):
		_play("Jump", 0.25)
		ap.advance(dt)
		var c := Vector3(0, 0.95, 0)
		var pitch := clampf(-float(st.get("fvy", 0.0)) * 0.05, -0.5, 0.5) + (0.9 if hs > 3.0 else 0.0)
		xf = Transform3D(Basis(), c) * Transform3D(Basis.from_euler(Vector3(pitch, 0.0, clampf(-float(st.get("turn", 0.0)) * 0.1, -0.5, 0.5))), Vector3.ZERO) * Transform3D(Basis(), -c)
	else:
		var sneak := bool(st.get("sneak", false))
		var k := hs / _k
		if _land >= 0.0:
			_drive("Jump_Land", _land, dt, 0.08)
		elif hs <= 0.3:
			_play("Crouch_Idle" if sneak else ("esp_idle" if armed else "Idle"), 0.2)
			ap.advance(dt)
		else:
			var n := "Crouch_Fwd" if sneak else ("esp_walk" if k < 1.8 else ("esp_run" if k < 6.0 else "esp_run2")) if armed else \
				("Crouch_Fwd" if sneak else ("Walk" if k < 1.8 else ("Jog_Fwd" if k < 7.0 else "Sprint")))
			_play(n, 0.2, clampf(k / float(SPEED.get(n, 4.0)), 0.55, 1.6))
			ap.advance(dt)
	# aterrizaje tras una caída
	var lk := float(st.get("land", 0.0)) if st.get("land") != null else 0.0
	if ground and not _was_ground and lk > 0.0 and not _fp:
		_land = 0.1
	_was_ground = ground
	if _land >= 0.0:
		_land += dt
		if not ground or _land >= _len("Jump_Land") - 0.02 or hs > 0.3 or A != null:
			_land = -1.0
	model.transform = xf
	if sword != null:
		sword.visible = pose_sword or (armed and not _fp)
		if _fp:
			sword.visible = armed
	if _fp and _arms != null and P is Object and P.get("pitch") != null:
		_fp_reach(P, dt)


## Primera persona: la mano derecha de la elfa, con la espada en ella, va a donde manda fp_hand.gd (abajo a la
## derecha, la hoja arriba) vaya como vaya el cuerpo; el resto del cuerpo no se dibuja (fp_arms.gd).
func _fp_reach(P, dt: float) -> void:
	if Engine.get_process_frames() % 20 == 0:
		_arms.refresh()
	_fph.update(P, dt)
	var ub := skel.find_bone("UpperArm.R")
	var fb := skel.find_bone("Forearm.R")
	var hb := skel.find_bone("Hand.R")
	if ub < 0 or fb < 0 or hb < 0:
		return
	var seat := 0.0
	var eb: Basis = _fph.eye_basis(P)
	var eye: Vector3 = _fph.eye_pos(P, seat)
	var tw: Vector3 = eye + eb * _fph.pos # la mano, en el mundo
	var bw: Vector3 = eb * _fph.blade
	var to_skel := skel.global_transform.affine_inverse()
	var sb: Basis = to_skel.basis
	var hand_w: Basis = _arms.hand_basis(_blade_l, _knuck_l, bw, _fph.roll)
	var pole: Vector3 = sb * (eb * Vector3(0.5, -1.0, 0.3))
	_arms.reach(skel, ub, fb, hb, to_skel * tw, sb.orthonormalized() * hand_w, pole)
