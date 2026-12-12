## Orco con esqueleto humanoide y clips horneados en el sitio (assets/orc_rig/orc.glb, ~/models/pipeline/orc).
## Cuerpo texturizado + uñas, dientes, boca y ojos aparte, con equipo de guerra (GEAR); el juego conserva el movimiento y
## las colisiones.
## Clip por estado (reposo, andar, trote, carrera, giros, guardia de combate, tres golpes alternos con la mano Hand.R,
## golpe recibido, muerte, víctima de sigilo / ejecución), ritmo según la velocidad, fundidos cortos. Los clips de lucha
## salen de ~/models/pipeline/scripts/orc_anim/oa_fight.py (brazos apuntados con la espada del juego en la mano). Sin el GLB, creature_visual.gd usa el orco de siempre.
extends RefCounted

const PATH := "res://assets/orc_rig/orc.glb"
const MODEL_SCALE := 1.0 # el modelo mide 1.69 m; la escala de la criatura (sc) la aplica creature_visual.gd
# Velocidades a 1× en unidades del modelo (anim/clips.json).
const WALK_SPEED := 0.9
const JOG_SPEED := 2.5
const RUN_SPEED := 5.5
const TURN_SPEED := deg_to_rad(90.0)
const DRAG_SPEED := 0.6 # m/s del clip drag (0.78 m por ciclo de 1.3 s)
const CARRY_SPEED := 0.85 / 1.1 # m/s del clip carry
const AF_CARRY := 64 # npc_ai.gd: lleva a un cautivo
const AF_SHOULDER := 262144 # npc_ai.gd: el cautivo va al hombro (un jugador)
const WINDUP_AT := 0.30 # pico de la carga del clip attack (espada atrás, sobre el hombro); el tajo llega a 0.46
const GUARD_AT := 0.15
const SWINGS := ["attack", "attack2", "attack3"] # tajo de arriba abajo, tajo horizontal, estocada: se alternan
const FIGHT_T := 4.0 # s en guardia tras el último golpe dado o recibido (también en los invitados, sin `angry`)
const LOOPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard", "drag", "drag_idle", "carry", "carry_idle"]
## Espada del juego (assets/armas) en el puño cerrado de los clips: marco medido en Blender
## (oa_sword_fit.py → parts/sword_fit.json), en el hueso Hand.R (origen en la cabeza, Y a lo largo del hueso).
## Eje de la empuñadura del meñique al índice (la hoja sale por el índice), filo hacia los nudillos, el índice
## justo bajo la guarda. Escala: la empuñadura llena el puño del orco.
const GRIP_C := Vector3(-0.00079, 0.05323, 0.01035) # centro del puño
const GRIP_BASIS := Basis(Vector3(-0.69678, 0.70522, -0.13103), Vector3(0.4041, 0.23502, -0.88401), Vector3(-0.59263, -0.6689, -0.44873))
const GRIP_OFF := 0.06575 # del centro del puño al borde del índice (m del modelo)
const SWORDS := {"orco": ["espada", 1.3, 0.023], "orco_jefe": ["mandoble", 1.1, 0.020]} # arma, escala, base de la guarda
## Músculos (~/models/pipeline/scripts/orc_face/f92_muscles.py): formas correctivas del cuerpo, una por articulación y
## dirección, con el peso según el ángulo del esqueleto. Ángulos en grados medidos en Blender (parts/muscles.json):
## reposo y pose de cada forma. Brazo respecto al pecho, muslo respecto a la cadera (como si estuvieran en reposo).
const ARM_E0 := 24.2 # elevación del brazo en reposo (pose A)
const ARM_FWD := 90.5 # forma arm_fwd: brazo al frente
const ARM_SIDE := 93.6 # arm_side: brazo en cruz
const ARM_UP := 152.6 # arm_up: brazo arriba
const ELBOW := [20.8, 126.8] # flexión del codo: reposo, forma elbow
const THIGH := [13.45, 96.4] # elevación del muslo: reposo, forma hip
const KNEE := {"L": [21.2, 131.1], "R": [18.7, 128.4]}
const MUSCLE_KEYS := ["arm_fwd", "arm_side", "arm_up", "elbow", "hip", "knee"]
## Equipo de guerra (~/models/pipeline/scripts/orc_face/f96_armor.py), una malla por material, con esqueleto:
## cinturón y tahalí, faldar de cuero y brazales, hombrera de hierro con hebilla y tachones, vendas de lino en las espinillas
## y yelmo de guerra (cresta, nasal, carrilleras), rígido sobre la cabeza.
const GEAR := ["orc_gear_belt", "orc_gear_leather", "orc_gear_iron", "orc_gear_cloth", "orc_gear_helm"]

## Color de piel de cada orco (según su id, igual en el anfitrión y en los invitados): [textura base, tinte].
## Las texturas pálida y oscura salen de la verde conservando sus manchas y relieve; el tinte multiplica encima.
const TONES := {
	"verde": ["verde", Color(1, 1, 1)],
	"palido": ["palido", Color(1, 1, 1)],
	"oscuro": ["oscuro", Color(1, 1, 1)],
	"oliva": ["verde", Color(1.1, 0.92, 0.55)],
	"musgo": ["verde", Color(0.62, 0.9, 0.78)],
	"gris": ["palido", Color(0.7, 0.74, 0.82)],
	"azulado": ["palido", Color(0.58, 0.74, 1.0)],
	"rojizo": ["palido", Color(0.82, 0.5, 0.4)],
	"pardo": ["palido", Color(0.82, 0.64, 0.44)],
}
const SKINS := ["verde", "palido", "oscuro", "oliva", "musgo", "gris", "azulado", "rojizo", "pardo"]
const SKIN_TEX := {"palido": "res://assets/orc_rig/orc_skin_pale.png", "oscuro": "res://assets/orc_rig/orc_skin_dark.png"}
const INNER := ["orc_mouth", "orc_teeth", "orc_eyes", "orc_corneas"]
## Contorno del cuerpo: el mismo casco invertido de toon_kit.gd, pero empujado OL_PUSH m hacia atrás (en la vista),
## para que no asome por los pliegues de la cara (comisuras, nariz, párpados) y solo quede en la silueta.
const OL_PUSH := 0.04
const TEETH_COL := Color(0.80, 0.75, 0.62)
const OL_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
uniform vec4 line_col : source_color = vec4(0.08, 0.06, 0.12, 1.0);
uniform float width = 0.012;
uniform float push = 0.03;
void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = clamp(-vp.z / 8.0, 1.0, 5.0);
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vp.xyz += n * width * d;
	vp.xyz += normalize(vp.xyz) * push * d;
	POSITION = PROJECTION_MATRIX * vp;
}
void fragment() { ALBEDO = line_col.rgb; }
"""
static var _ol_shader: Shader

static var _scene: PackedScene
static var off := false # permite comprobar la alternativa


static func available() -> bool:
	if off or (OS.has_feature("editor") and not FileAccess.file_exists(PATH)):
		return false
	return ResourceLoader.exists(PATH)


static func build(cv: Node3D, kind := "orco") -> Node3D:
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
	model.name = "OrcRigGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	for clip in LOOPS:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var mats: Array = cv.get("mats")
	var skin := [] # [malla, superficie, material] de la piel, para cambiar su color
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if INNER.has(String(mi.name)):
			mi.set_meta("no_outline", true) # el contorno toon (casco invertido) asomaría por los labios y los párpados
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as StandardMaterial3D # propio por orco: el destello no se contagia
			m.normal_enabled = m.normal_texture != null
			var rn := String(source.resource_name)
			var tk := {"rim_k": 0.1, "spec_k": 0.2}
			if rn == "orc_skin":
				tk = {"rim_k": 0.12, "spec_k": 0.04}
				skin.append([mi, surface, m, m.albedo_texture])
			elif rn == "orc_teeth":
				# la mancha de la textura sale dorada con el sombreado toon: marfil sucio liso
				m.albedo_texture = null
				m.albedo_color = TEETH_COL
				tk = {"rim_k": 0.0, "spec_k": 0.15}
			elif rn.begins_with("gear_") and rn != "gear_iron" and rn != "gear_helm":
				tk = {"rim_k": 0.06, "spec_k": 0.02} # cuero y lino mates
			elif rn == "gear_iron" or rn == "gear_helm":
				tk = {"rim_k": 0.1, "spec_k": 0.35}
			m.set_meta("toon", tk)
			mi.set_surface_override_material(surface, m)
			mats.append(m)
	var sword := _attach_sword(skel, kind)
	if sword == null:
		sword = cv.call("attach_sword", skel, kind == "orco_jefe")
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	var body := model.find_child("orc_body", true, false) as MeshInstance3D
	var bs := {}
	if body != null and body.mesh != null:
		for side in ["L", "R"]:
			for k in MUSCLE_KEYS:
				var i: int = body.find_blend_shape_by_name(StringName("%s_%s" % [k, side]))
				if i >= 0:
					bs["%s_%s" % [k, side]] = i
		var jaw: int = body.find_blend_shape_by_name(&"jaw_open")
		if jaw >= 0:
			bs["jaw_open"] = jaw
	# equipo de guerra (f96_armor.py): las mismas formas musculares, para que no se hunda en la piel al abultarse
	var gear := []
	for gn in GEAR:
		var gm := model.find_child(gn, true, false) as MeshInstance3D
		if gm == null or gm.mesh == null:
			continue
		var gb := {}
		for side in ["L", "R"]:
			for k in MUSCLE_KEYS:
				var i: int = gm.find_blend_shape_by_name(StringName("%s_%s" % [k, side]))
				if i >= 0:
					gb["%s_%s" % [k, side]] = i
		gear.append([gm, gb])
	var b := {}
	for bn in ["Hips", "Chest", "Jaw"] + _side_bones("L") + _side_bones("R"):
		b[bn] = skel.find_bone(bn)
	cv.set_meta("orc_glb", {"ap": ap, "skel": skel, "sword": sword, "cur": "idle", "dead": false, "action": 0.0,
		"hold": -1.0, "atk": INF, "hp": INF, "flash": 0.0, "yaw": INF, "turn": 0.0, "swing": 0, "tk": "", "fight": 0.0,
		"body": body, "bs": bs, "bones": b, "gear": gear, "skin": skin, "tone": "", "olfix": false})
	return model


## La espada del juego en Hand.R, ajustada al puño (GRIP_*). null si falta el modelo del arma.
static func _attach_sword(skel: Skeleton3D, kind: String) -> Node3D:
	var w: Array = SWORDS.get(kind, SWORDS.orco)
	var p := "res://assets/armas/%s.glb" % w[0]
	if skel.find_bone("Hand.R") < 0 or not ResourceLoader.exists(p):
		return null
	var hand := BoneAttachment3D.new()
	hand.name = "Hand_R"
	hand.bone_name = "Hand.R"
	skel.add_child(hand)
	var sw := (load(p) as PackedScene).instantiate() as Node3D
	sw.name = "Sword"
	sw.set_meta("orc_sword", true)
	var k := float(w[1])
	# el punto de la empuñadura justo bajo la guarda (y = guarda·k − GRIP_OFF) cae en el centro del puño
	sw.transform = Transform3D(GRIP_BASIS * Basis.from_scale(Vector3.ONE * k), GRIP_C - GRIP_BASIS.y * (float(w[2]) * k - GRIP_OFF))
	hand.add_child(sw)
	return sw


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


static func _speed_of(clip: String) -> float:
	return {"walk": WALK_SPEED, "jog": JOG_SPEED, "run": RUN_SPEED, "drag": DRAG_SPEED, "carry": CARRY_SPEED}.get(clip, 1.0)


## Clip de acarreo (capture.gd): al hombro si lleva a un jugador (AF_SHOULDER), a rastras si es un animal o una mascota.
static func haul_for(sp: float, af: int) -> String:
	var c := "carry" if (af & AF_SHOULDER) != 0 else "drag"
	return c if sp > 0.12 else c + "_idle"


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or from >= 0.0:
		ap.play(clip, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = clip
	ap.speed_scale = speed


## Tono de piel de un orco según su id (puro: lo usan los tests).
static func skin_for(id) -> String:
	return SKINS[String(id).md5_text().left(7).hex_to_int() % SKINS.size()] # md5: con hash() casi todos salían del mismo color


## Cambia la textura de la piel (también en el material toon si ya se convirtió).
static func set_skin(s: Dictionary, tone: String) -> void:
	s.tone = tone
	var t: Array = TONES.get(tone, TONES.verde)
	for k in s.skin:
		var tex: Texture2D = load(SKIN_TEX[t[0]]) if SKIN_TEX.has(t[0]) else k[3]
		(k[2] as StandardMaterial3D).albedo_texture = tex
		(k[2] as StandardMaterial3D).albedo_color = t[1]
		var cur = (k[0] as MeshInstance3D).get_surface_override_material(int(k[1]))
		if cur is ShaderMaterial:
			(cur as ShaderMaterial).set_shader_parameter("tex", tex)
			(cur as ShaderMaterial).set_shader_parameter("albedo", t[1])


## Cambia el contorno toon del cuerpo por el que no asoma en los pliegues (OL_CODE), cuando el conversor ya lo puso.
static func fix_outline(s: Dictionary) -> bool:
	var body: MeshInstance3D = s.body
	if body == null:
		return true
	var done := false
	for i in body.mesh.get_surface_count():
		var t = body.get_surface_override_material(i)
		if t is ShaderMaterial and (t as ShaderMaterial).next_pass is ShaderMaterial:
			var ol := (t as ShaderMaterial).next_pass as ShaderMaterial
			if _ol_shader == null:
				_ol_shader = Shader.new()
				_ol_shader.code = OL_CODE
			if ol.shader != _ol_shader:
				var w = ol.get_shader_parameter("width")
				ol.shader = _ol_shader
				ol.set_shader_parameter("width", w if w != null else 0.012)
				ol.set_shader_parameter("push", OL_PUSH)
			done = true
	return done


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float, af := 0) -> void:
	var s: Dictionary = cv.get_meta("orc_glb")
	if not bool(s.olfix):
		s.olfix = fix_outline(s)
	if String(s.tone) == "":
		set_skin(s, String(o.get("tone", skin_for(o.get("id", "")))))
		load("res://scripts/game/orc_head.gd").style(cv, String(o.get("id", ""))) # yelmo, pelo o calva
	var ap: AnimationPlayer = s.ap
	var hp := float(o.get("hp", 1.0))
	var tk := String(o.get("tkv", "")) # víctima de un asesinato sigiloso / ejecución (takedowns.gd)
	if tk != "" and s.tk != tk:
		s.tk = tk
		s.dead = true # la víctima termina en el suelo: el clip lleva la caída entera
		_play(s, "stealth_victim" if tk == "sigilo" else "exec_victim", 0.08, 1.0, 0.0)
	elif hp <= 0.0 and not s.dead:
		die(cv)
	if s.dead:
		ap.advance(dt)
		muscles(s)
		return
	var atk := float(o.get("atk", 0.0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var swing: bool = (s.atk != INF and atk > float(s.atk) + 0.2) or (float(s.hold) >= 0.0 and (af & 3) == 0)
	var yaw := cv.rotation.y
	var turn := wrapf(yaw - float(s.yaw), -PI, PI) / dt if s.yaw != INF and dt > 0.0 else 0.0
	s.turn = lerpf(float(s.turn), turn, minf(1.0, dt * 8.0)) # giro suavizado: sin parpadeo entre giro y reposo
	s.action = maxf(0.0, float(s.action) - dt)
	s.fight = maxf(0.0, float(s.fight) - dt)
	if swing or hit or (af & 3) != 0:
		s.fight = FIGHT_T
	var hold := WINDUP_AT if (af & 2) else (GUARD_AT if (af & 1) else -1.0)
	if swing:
		# golpe: desde la carga si ya estaba arriba; se alternan los tres
		var clip: String = SWINGS[int(s.swing) % SWINGS.size()] if float(s.hold) < WINDUP_AT - 0.01 else "attack"
		if not ap.has_animation(clip):
			clip = "attack"
		s.swing = int(s.swing) + 1
		var from := WINDUP_AT if clip == "attack" and float(s.hold) >= WINDUP_AT - 0.01 else 0.0
		_play(s, clip, 0.08, 1.0, from)
		s.action = ap.get_animation(clip).length - from
		s.hold = -1.0
	elif hold == GUARD_AT and ap.has_animation("guard"):
		# guardia del duelo: la postura de combate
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
		_play(s, "hit", 0.06, 1.0, 0.0)
		s.action = ap.get_animation("hit").length
	elif (af & AF_CARRY) != 0 and float(s.action) <= 0.0:
		# acarreando a un cautivo: a rastras o al hombro
		var sc0 := absf(cv.scale.x)
		var hc := haul_for(sp, af)
		_play(s, hc, 0.3, sp / (maxf(0.01, sc0) * MODEL_SCALE * _speed_of(hc)) if sp > 0.12 else 1.0)
	elif float(s.action) <= 0.0:
		var sc := absf(cv.scale.x)
		var g := gait_for(sp, sc)
		if g != "idle":
			_play(s, g, 0.22, sp / (maxf(0.01, sc) * MODEL_SCALE * _speed_of(g)))
		elif absf(float(s.turn)) > 0.35:
			_play(s, "turn_l" if float(s.turn) > 0.0 else "turn_r", 0.2, clampf(absf(float(s.turn)) / TURN_SPEED, 0.5, 2.0))
		elif (float(o.get("angry", 0.0)) > 0.0 or float(s.fight) > 0.0) and ap.has_animation("guard"):
			_play(s, "guard", 0.25, 1.0) # en combate: en guardia entre golpe y golpe
		else:
			_play(s, "idle", 0.25, 1.0)
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.yaw = yaw
	ap.advance(dt)
	if s.has("bow"):
		load("res://scripts/game/orc_bow.gd").pose(cv, o, dt)
	muscles(s)


static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("orc_glb")
	if s.dead and not at_end:
		return
	s.dead = true
	cv.rotation.x = 0.0
	cv.rotation.z = 0.0
	if String(s.tk) != "":
		return # ya cae con su clip de víctima
	_play(s, "death", 0.0 if at_end else 0.12, 1.0, 0.0)
	if at_end:
		(s.ap as AnimationPlayer).seek((s.ap as AnimationPlayer).get_animation("death").length, true)


static func _side_bones(sd: String) -> Array:
	return ["UpperArm." + sd, "Forearm." + sd, "Hand." + sd, "Thigh." + sd, "Shin." + sd, "Foot." + sd]


## Pesos de las formas musculares a partir de la pose del esqueleto (la misma cuenta que f93_muscle_review.py, en los
## ejes del glTF: arriba +Y, el orco mira a +Z, su izquierda en +X). Devuelve {forma: peso} y los aplica al cuerpo.
static func muscles(s: Dictionary) -> Dictionary:
	var sk: Skeleton3D = s.skel
	var body: MeshInstance3D = s.body
	var bs: Dictionary = s.bs
	if sk == null or body == null or bs.is_empty():
		return {}
	var b: Dictionary = s.bones
	var w := {}
	var down := Vector3(0, -1, 0)
	for side in ["L", "R"]:
		var sg := 1.0 if side == "L" else -1.0
		var p := func(bn: String) -> Vector3: return sk.get_bone_global_pose(int(b[bn + "." + side])).origin
		var a := _rel(sk, int(b.Chest), (p.call("Forearm") - p.call("UpperArm")).normalized())
		var e := rad_to_deg(a.angle_to(down))
		var fw := maxf(0.0, a.z)
		var ou := maxf(0.0, a.x * sg)
		var tot := maxf(1e-6, absf(a.z) + absf(a.x))
		var up := clampf((e - ARM_FWD) / (ARM_UP - ARM_FWD), 0.0, 1.0)
		w["arm_fwd_" + side] = maxf(clampf((e - ARM_E0) / (ARM_FWD - ARM_E0), 0.0, 1.0) * fw / tot, up) # arm_up se hizo con arm_fwd puesto
		# con el brazo arriba ya actúan arm_fwd y arm_up: la forma lateral encima corregiría dos veces (pliegue en la axila)
		w["arm_side_" + side] = clampf((e - ARM_E0) / (ARM_SIDE - ARM_E0), 0.0, 1.0) * ou / tot * (1.0 - up)
		w["arm_up_" + side] = up
		var f := rad_to_deg((p.call("Forearm") - p.call("UpperArm")).angle_to(p.call("Hand") - p.call("Forearm")))
		w["elbow_" + side] = clampf((f - ELBOW[0]) / (ELBOW[1] - ELBOW[0]), 0.0, 1.0)
		var t := _rel(sk, int(b.Hips), (p.call("Shin") - p.call("Thigh")).normalized())
		var te := rad_to_deg(t.angle_to(down))
		w["hip_" + side] = clampf((te - THIGH[0]) / (THIGH[1] - THIGH[0]), 0.0, 1.0) * (1.0 if t.z > 0.0 else 0.0)
		var kn := rad_to_deg((p.call("Shin") - p.call("Thigh")).angle_to(p.call("Foot") - p.call("Shin")))
		var K: Array = KNEE[side]
		w["knee_" + side] = clampf((kn - float(K[0])) / (float(K[1]) - float(K[0])), 0.0, 1.0)
	if bs.has("jaw_open") and int(b.Jaw) >= 0: # la mandíbula: giro del hueso respecto al reposo / 30°
		var q := sk.get_bone_rest(int(b.Jaw)).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(int(b.Jaw))
		w["jaw_open"] = clampf(q.get_angle() / deg_to_rad(30.0), 0.0, 1.5)
	for k in w:
		if bs.has(k):
			body.set_blend_shape_value(int(bs[k]), float(w[k]))
	for g in s.get("gear", []):
		var gm: MeshInstance3D = g[0]
		var gb: Dictionary = g[1]
		for k in gb:
			gm.set_blend_shape_value(int(gb[k]), float(w.get(k, 0.0)))
	return w


## Dirección `v` (espacio del esqueleto) como si el hueso `parent` estuviera en reposo.
static func _rel(sk: Skeleton3D, parent: int, v: Vector3) -> Vector3:
	return sk.get_bone_global_rest(parent).basis.orthonormalized() * (sk.get_bone_global_pose(parent).basis.orthonormalized().inverse() * v)
