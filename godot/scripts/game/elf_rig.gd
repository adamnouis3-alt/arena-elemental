## Todos los elfos de las civilizaciones llevan los modelos hechos a mano (petición del usuario; los viejos se borraron):
##  - "warrior": el elfo guerrero acorazado (assets/elf_hero/elfo.glb: 74 huesos, 14 clips, capa, tabardo, pelo con
##    física, espada de la vaina al puño). Lo llevan todos los elfos de la luz.
##  - "sorc": la hechicera elfa oscura (assets/elf_sorc/sorceress.glb: túnica, pelo con física, diadema, pendientes,
##    báculo en la mano; 12 clips). La llevan todos los elfos oscuros.
## Arqueros: no hay arco en assets/, así que conservan la espada o el báculo y apuntan en guardia (la flecha la
## lanza la simulación). Mercaderes: tranquilos, solo idle, con la espada en la vaina.
## Cada elfo tiene su manera de pelear (traits, salen de su id): ritmo de los tajos, retardo al reaccionar, qué
## tajo prefiere y cómo encaja un golpe (se encoge, aguanta o se tambalea más rato), así no atacan todos a la vez ni igual.
## El jugador NO cambia: su aspecto de elfo es elf_skin.gd (F6) y por defecto es el héroe de siempre.
## Misma lógica de clips que dwarf_rig.gd / orc_rig.gd: el juego conserva el movimiento y las colisiones, el modelo
## elige el clip por velocidad, giro, golpe y guardia. Sin los GLB, creature_visual.gd pone el cuerpo procedural.
extends RefCounted

const FIGHT_T := 4.0
const GUARD_AT := 0.15
const WINDUP_AT := 0.30 # carga del clip attack; el tajo llega a 0.46 (v2/anim_report.json)
const SWINGS := ["attack", "attack2", "attack3"]
const LOOPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard"]
const HAIR_FAR := 42.0 # más lejos el pelo va quieto (la física cuesta)
const CARDS_FAR := 75.0 # y más lejos aún se ocultan las tiras (queda la capa de raíces)
const MODELS := {
	"warrior": {"path": "res://assets/elf_hero/elfo.glb", "scale": 0.97, "walk": 0.75, "jog": 5.4, "run": 8.0, "walk_to": 1.8, "run_from": 6.0,
		"hair": "res://assets/elf_hero/elf_hair.gd", "cards": "elf_hair"},
	"sorc": {"path": "res://assets/elf_sorc/sorceress.glb", "scale": 0.93, "walk": 1.21, "jog": 2.64, "run": 4.22,
		"hair": "res://assets/elf_sorc/sorc_hair.gd", "cards": "sorc_hair",
		"staff": "res://assets/elf_sorc/staff.glb"},
}
## Empuñadura en el espacio de Hand.R (v2/anim_report.json de cada modelo): centro, eje y nudillos
const GRIP := {
	"warrior": [Vector3(0.030, 0.072, -0.0014), Vector3(0.0512, 0.5634, -0.8246), Vector3(0.0028, 0.9990, -0.0449)],
	"sorc": [Vector3(0.02990, 0.07195, -0.00376), Vector3(-0.02610, 0.56837, -0.82236), Vector3(-0.00124, 0.99924, -0.03895)],
}
const Run := preload("res://scripts/game/elf_run.gd")
const Stance := preload("res://scripts/game/elf_stance.gd")
## Hechicera: mismos golpes de espada que el elfo del jugador (elf_skin.gd SW), horneados sobre su esqueleto (tools/bake_sorc_sword.gd).
## clip, fracción del clip hasta donde se deja correr tras el golpe
const SORC_LIB := "res://assets/anim/sorc_sword.res"
const SORC_SW := [["sw_slash", 0.75], ["sw_slash_b", 0.67], ["sw_over", 0.77], ["sw_thrust", 0.9], ["sw_heavy", 1.0]]
const SORC_GUARD := 0.32 # s de sw_block: la hoja cruzada delante del cuerpo
const STOWED := ["idle", "walk", "jog", "run", "turn_l", "turn_r"] # clips del guerrero con la espada en la vaina

## Rasgos de combate de un elfo, puros (mismo id → mismos rasgos en anfitrión e invitados). r(i) en [0,1).
static func traits(id) -> Dictionary:
	var r := func(i: int) -> float: return float(absi(("%s#%d" % [id, i]).hash()) % 1009) / 1009.0
	var order := [0, 1, 2]
	if r.call(1) > 0.5: order = [1, 0, 2]
	if r.call(2) > 0.66: order = [2, 1, 0]
	return {"tempo": lerpf(0.86, 1.2, r.call(0)), "lag": r.call(3) * 0.32, "order": order, "mix": r.call(4) * 0.6,
		"tough": r.call(5), "stagger": lerpf(0.8, 1.5, r.call(6)), "gait": lerpf(0.94, 1.07, r.call(7)),
		"guard_after": lerpf(0.0, 0.5, r.call(8)), "idle_speed": lerpf(0.9, 1.1, r.call(9)), "hcol": r.call(10), "hlen": r.call(11),
		"post": r.call(12) < 0.5, "settle": lerpf(1.2, 3.5, r.call(13))} # post: en reposo clava la espada (elf_stance.gd)


## Colores de pelo (multiplican la textura plateada) y cuota de cada uno: [prob. acumulada, color]
const HAIR_WARRIOR := [[0.20, Color(0.84, 0.84, 0.87)], [0.50, Color(1.0, 0.84, 0.50)], [0.70, Color(0.17, 0.16, 0.19)],
	[0.88, Color(0.40, 0.25, 0.15)], [1.0, Color(0.50, 0.26, 0.15)]] # plata, rubio, negro, castaño, cobrizo
const HAIR_SORC := [[0.45, Color(0.68, 0.67, 0.73)], [0.75, Color(0.16, 0.16, 0.24)], [0.90, Color(0.36, 0.22, 0.52)],
	[1.0, Color(0.50, 0.50, 0.55)]] # blanco, azabache, violeta, ceniza
static var _scenes := {}


## Qué modelo lleva esta raza (cualquier rol: gue, exp, arq, cha, esc, rey, mer; "" = no es elfo).
static func which(race: String, _role := "") -> String:
	if race == "elfo":
		return "warrior"
	if race == "delfo":
		return "sorc"
	return ""


static func available(k: String) -> bool:
	return MODELS.has(k) and ResourceLoader.exists(String(MODELS[k].path))


## `role`: "mer" se queda tranquilo (solo idle, espada envainada); "arq" apunta en guardia.
static func build(cv: Node3D, k: String, role := "") -> Node3D:
	if not available(k):
		return null
	var cfg: Dictionary = MODELS[k]
	if not _scenes.has(k):
		_scenes[k] = load(String(cfg.path))
	var scene: PackedScene = _scenes[k]
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if ap == null or skel == null:
		model.free()
		return null
	model.name = "ElfRigGLB"
	model.scale = Vector3.ONE * float(cfg.scale)
	for clip in LOOPS:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if k == "warrior": # andar noble (elf_walk.gd)
		load("res://scripts/game/elf_walk.gd").noble(ap, skel)
		Run.apply(ap, skel) # trote cazador y carrera de carga
	var sim: SpringBoneSimulator3D = load(String(cfg.hair)).setup(model)
	var mats: Array = cv.get("mats")
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		node.set_meta("no_toon", true) # sus materiales ya traen luz y color propios
		node.set_meta("no_outline", true)
		(node as GeometryInstance3D).extra_cull_margin = 1.0
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue # el pelo lleva su propio shader
			var m := source.duplicate() as StandardMaterial3D # propio por elfo: el destello no se contagia
			mi.set_surface_override_material(surface, m)
			mats.append(m)
	var helm: Array = []
	var bare: Array = []
	if k == "warrior":
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name)
			if n.begins_with("elf_helm") or n.begins_with("elf_body_helm"):
				helm.append(mi)
				mi.visible = false # lo decide el primer animate, según el id (helm_for)
			elif n.begins_with("elf_hair") or n.begins_with("elf_scalp") or n.begins_with("elf_body_armored"):
				bare.append(mi)
	var cards: Array = []
	var hair_mats: Array = []
	var scalp_mats: Array = []
	for mi in model.find_children(String(cfg.cards) + "*", "MeshInstance3D", true, false):
		cards.append(mi)
		var hm := (mi as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
		if hm != null:
			hair_mats.append(hm)
	for mi in model.find_children(String(cfg.cards).replace("hair", "scalp") + "*", "MeshInstance3D", true, false):
		var sm := (mi as MeshInstance3D).get_surface_override_material(0)
		if sm is ShaderMaterial or sm is StandardMaterial3D:
			scalp_mats.append(sm)
	var st := {"ap": ap, "sim": sim, "skel": skel, "k": k, "cur": "idle", "dead": false, "action": 0.0, "hold": -1.0,
		"atk": INF, "hp": INF, "flash": 0.0, "yaw": INF, "turn": 0.0, "swing": 0, "fight": 0.0, "aws": 0,
		"helm": helm, "bare": bare, "helmed": false, "bare_on": true, "cards": cards, "hair_mats": hair_mats, "scalp_mats": scalp_mats, "sword": null, "role": role, "near": true, "cards_on": true, "tr": {}, "pend": -1.0, "pend_clip": "", "pend_from": 0.0, "swing_speed": 1.0, "nswing": 0, "hit_n": 0, "still": 0.0, "stw": 0.0, "turnw": 1.0, "model": model}
	if k == "warrior":
		st.sword = _prepare_sword(st, model)
		if role != "mer" and st.sword != null and not ap.has_animation(Stance.NPC_CLIP):
			Stance.add(ap, skel, Stance.NPC_CLIP, Stance.skin_points(st.sword as MeshInstance3D, skel))
	else:
		st.sword = _attach_staff(skel, String(cfg.staff))
		_add_sorc_clips(ap, skel)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("elf_glb", st)
	return model


## Algunos guerreros llevan yelmo y otros la cabeza descubierta, según su id (puro: igual en anfitrión e invitados).
static func helm_for(id) -> bool:
	return absi(str(id).hash()) % 5 < 2


## Color y largo del pelo de este elfo (de sus rasgos): rubios, negros, castaños, cobrizos, plateados; largo, medio o corto.
static func _style_hair(s: Dictionary, tr: Dictionary) -> void:
	var table: Array = HAIR_WARRIOR if s.k == "warrior" else HAIR_SORC
	var col: Color = (table[-1] as Array)[1]
	for e in table:
		if float(tr.hcol) < float(e[0]):
			col = e[1]
			break
	var hl := float(tr.hlen)
	var cut := 1.0 if hl < 0.55 else (0.74 if hl < 0.8 else 0.52) # largo (55 %), medio (25 %), corto (20 %)
	if s.k == "sorc" and cut < 0.7:
		cut = 0.74 # ellas, como mucho de largo medio
	for m in s.hair_mats:
		(m as ShaderMaterial).set_shader_parameter("tint", col)
		(m as ShaderMaterial).set_shader_parameter("cut", cut)
	for m in s.scalp_mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("tint", col)
		else:
			(m as StandardMaterial3D).albedo_color = col


static func _bone(skel: Skeleton3D, n: String) -> int:
	var b := skel.find_bone(n)
	return b if b >= 0 else skel.find_bone(n.replace(".", "_"))


## El guerrero: cómo va la espada en el puño y cómo se cierran los dedos (de la guardia). En los clips con la
## espada en la vaina se la pone en la mano a mano (sword_in_hand), porque el guardia la lleva desenvainada.
static func _prepare_sword(st: Dictionary, model: Node3D) -> Node3D:
	var skel: Skeleton3D = st.skel
	var ap: AnimationPlayer = st.ap
	ap.play("guard")
	ap.seek(0.0, true)
	var hand := _bone(skel, "Hand.R")
	var sw := _bone(skel, "Sword")
	st.hand = hand
	st.sw = sw
	if hand >= 0 and sw >= 0:
		st.rel = skel.get_bone_global_pose(hand).affine_inverse() * skel.get_bone_global_pose(sw)
	var fingers := {}
	for f in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for i in [1, 2, 3]:
			var b := _bone(skel, "%s%d.R" % [f, i])
			if b >= 0:
				fingers[b] = skel.get_bone_pose_rotation(b)
	st.fingers = fingers
	var blade := model.find_child("elf_sword", true, false) as Node3D
	return blade


static func _sword_in_hand(st: Dictionary, turn_w := 1.0, reverse := 0.0) -> void:
	var skel: Skeleton3D = st.skel
	if not st.has("rel"):
		return
	for b in st.fingers:
		skel.set_bone_pose_rotation(b, st.fingers[b])
	# gira la muñeca: la hoja baja hacia delante en vez de salir de lado (elf_skin.gd _carry)
	var G := skel.get_bone_global_pose(st.hand)
	var now := (G.basis * (GRIP.warrior[1] as Vector3)).normalized()
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(now, Vector3(-0.18, -0.60, 0.78).normalized()), turn_w))
	var loc := skel.get_bone_global_pose(skel.get_bone_parent(st.hand)).basis.inverse() * turn * G.basis
	skel.set_bone_pose_rotation(st.hand, loc.get_rotation_quaternion())
	var want: Transform3D = skel.get_bone_global_pose(st.hand) * Stance.flip(st.rel, reverse)
	var par := skel.get_bone_parent(st.sw)
	var local: Transform3D = want if par < 0 else skel.get_bone_global_pose(par).affine_inverse() * want
	skel.set_bone_pose_position(st.sw, local.origin)
	skel.set_bone_pose_rotation(st.sw, local.basis.get_rotation_quaternion())


## La hechicera: su báculo en el puño derecho (v2/staff/staff_fit.json).
static func _attach_staff(skel: Skeleton3D, path: String) -> Node3D:
	var bone := _bone(skel, "Hand.R")
	if bone < 0 or not ResourceLoader.exists(path):
		return null
	var hand := BoneAttachment3D.new()
	hand.name = "Hand_R"
	skel.add_child(hand)
	hand.bone_name = skel.get_bone_name(bone)
	var staff := (load(path) as PackedScene).instantiate() as Node3D
	staff.name = "Sword"
	var g: Array = GRIP.sorc
	var y: Vector3 = (g[1] as Vector3).normalized()
	var x: Vector3 = ((g[2] as Vector3) - y * (g[2] as Vector3).dot(y)).normalized()
	staff.transform = Transform3D(Basis(x, y, x.cross(y)), g[0])
	for gi in staff.find_children("*", "GeometryInstance3D", true, false):
		gi.set_meta("no_toon", true)
		gi.set_meta("no_outline", true)
	hand.add_child(staff)
	return staff


## Clip de locomoción para una velocidad `sp` (m/s) y escala de criatura `sc` (puro, lo usan los tests).
static func gait_for(k: String, sp: float, sc: float) -> String:
	if sp <= 0.12:
		return "idle"
	var cfg: Dictionary = MODELS[k]
	var v := sp / maxf(0.01, sc * float(cfg.scale))
	if v >= float(cfg.get("run_from", (float(cfg.jog) + float(cfg.run)) * 0.5)):
		return "run"
	if v >= float(cfg.get("walk_to", (float(cfg.walk) + float(cfg.jog)) * 0.5)):
		return "jog"
	return "walk"


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if not ap.has_animation(clip):
		clip = "idle"
	if s.cur != clip or from >= 0.0:
		ap.play(clip, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = clip
	ap.speed_scale = speed


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float, af := 0) -> void:
	var s: Dictionary = cv.get_meta("elf_glb")
	var ap: AnimationPlayer = s.ap
	var k: String = s.k
	if not s.helmed and o.has("id"):
		s.helmed = true
		if not (s.helm as Array).is_empty():
			var on := helm_for(o.id)
			s.bare_on = not on
			for mi in s.helm:
				(mi as MeshInstance3D).visible = on
			for mi in s.bare:
				(mi as MeshInstance3D).visible = not on
	if (s.tr as Dictionary).is_empty() and o.has("id"):
		s.tr = traits(o.id)
		_style_hair(s, s.tr)
	var tr: Dictionary = s.tr if not (s.tr as Dictionary).is_empty() else traits("?")
	_lod(cv, s)
	if s.role == "arq" and (bool(o.get("aim", false)) or int(o.get("pose", 0)) == 2):
		af = af | 1 # el arquero apunta: guardia con su arma (no hay clip de arco)
	var hp := float(o.get("hp", 1.0))
	if hp <= 0.0 and not s.dead:
		die(cv)
	if s.dead or String(o.get("tkv", "")) != "": # muerto o víctima de un asesinato / ejecución (takedowns.gd): cae
		if not s.dead:
			s.dead = true
			_play(s, "death", 0.08, 1.0, 0.0)
			if is_instance_valid(s.get("model")):
				(s.model as Node3D).rotation = Vector3.ZERO
		ap.advance(dt)
		return
	var aws := int(o.get("aws", 0))
	s.aws = aws
	var calm: bool = (af & 1048576) != 0 # neutral y tranquilo (neutrals.gd): espada en la vaina; al enfadarse, clip draw
	if bool(s.get("calm", false)) and not calm and k == "warrior" and ap.has_animation("draw"):
		_play(s, "draw", 0.1, 2.2, 0.0)
		s.action = ap.get_animation("draw").length / 2.2
		s.hold = -1.0
	s.calm = calm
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
	var quiet := sp <= 0.12 and float(s.fight) <= 0.0 and float(s.action) <= 0.0 and absf(float(s.turn)) <= 0.35
	s.still = float(s.still) + dt if quiet else 0.0
	if float(s.pend) >= 0.0: # el tajo ya decidido espera su retardo (cada uno tarda lo suyo en reaccionar)
		s.pend = float(s.pend) - dt
		if float(s.pend) < 0.0:
			_play(s, s.pend_clip, 0.08, float(s.swing_speed), float(s.pend_from))
			s.action = (ap.get_animation(s.cur).length * float(s.get("keep", 1.0)) - float(s.pend_from)) / maxf(0.1, float(s.swing_speed))
			s.hold = -1.0
	if swing:
		# qué tajo: cada elfo tiene su orden y a veces se sale de él; el ritmo y el retardo también son suyos
		var n := int(s.nswing)
		s.nswing = n + 1
		var pick: int = (tr.order as Array)[n % 3]
		if float(tr.mix) > 0.0 and fmod(float(absi(("%s%d" % [o.get("id", ""), n]).hash()) % 997) / 997.0, 1.0) < float(tr.mix):
			pick = absi(("%s_%d" % [o.get("id", ""), n]).hash()) % 3
		var clip: String = SWINGS[pick] if float(s.hold) < WINDUP_AT - 0.01 else "attack"
		var from := WINDUP_AT if clip == "attack" and float(s.hold) >= WINDUP_AT - 0.01 else 0.0
		s.keep = 1.0
		if k == "sorc" and ap.has_animation("sw_slash") and from == 0.0: # los golpes del elfo: tres tajos y, de vez en cuando, el pesado
			var sw: Array = SORC_SW[4 if n % 5 == 4 else (pick if pick < 3 else 0)]
			clip = sw[0]
			s.keep = float(sw[1])
		s.swing = int(s.swing) + 1
		s.swing_speed = float(tr.tempo) * (1.0 + 0.1 * sin(float(n) * 2.3))
		s.pend_clip = clip
		s.pend_from = from
		s.pend = float(tr.lag) if from == 0.0 and float(s.hold) < 0.0 else 0.0
		if float(s.pend) <= 0.0:
			s.pend = 0.0001
		s.action = float(tr.lag) + 0.2
		s.hold = -1.0
	elif hold == GUARD_AT:
		if k == "sorc" and ap.has_animation("sw_block"):
			_play(s, "sw_block", 0.15, 0.0, SORC_GUARD if s.cur != "sw_block" else -1.0)
		else:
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
		# unos se encogen, otros aguantan el golpe sin inmutarse y otros se tambalean más rato
		s.hit_n = int(s.hit_n) + 1
		var shrug := float(tr.tough) > 0.72 and absi(("%s%d" % [o.get("id", ""), int(s.hit_n)]).hash()) % 3 != 0
		if not shrug:
			_play(s, "hit", 0.06, 1.0 / float(tr.stagger), 0.0)
			s.action = ap.get_animation(s.cur).length * float(tr.stagger)
	elif float(s.action) <= 0.0:
		var sc := absf(cv.scale.x)
		var g := gait_for(k, sp, sc)
		if g != "idle":
			var cfg: Dictionary = MODELS[k]
			_play(s, g, 0.22, sp / (maxf(0.01, sc) * float(cfg.scale) * float(cfg[g])) * float(tr.gait))
		elif absf(float(s.turn)) > 0.35:
			_play(s, "turn_l" if float(s.turn) > 0.0 else "turn_r", 0.2, clampf(absf(float(s.turn)) / deg_to_rad(90.0), 0.5, 2.0))
		elif s.role != "mer" and not calm and (float(o.get("angry", 0.0)) > 0.0 or (float(s.fight) > 0.0 and float(s.fight) < FIGHT_T - float(tr.guard_after))):
			_play(s, "guard", 0.25, float(tr.idle_speed))
		elif bool(tr.post) and k == "warrior" and s.role != "mer" and float(s.still) > float(tr.settle):
			_play(s, Stance.NPC_CLIP, 0.8, float(tr.idle_speed)) # unos descansan clavando la espada
		else:
			_play(s, "idle", 0.25, float(tr.idle_speed))
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.yaw = yaw
	ap.advance(dt)
	if k == "warrior" and is_instance_valid(s.get("model")):
		var tilt := Run.lean(s, sp, float(s.turn), dt, float(s.action) <= 0.0)
		var mdl: Node3D = s.model
		mdl.rotation = Vector3(tilt.x, 0.0, tilt.y)
	var posed := String(s.cur) == Stance.NPC_CLIP
	s.stw = move_toward(float(s.stw), 1.0 if posed else 0.0, dt / (0.8 if posed else 0.22))
	if k == "warrior" and (posed or STOWED.has(String(s.cur))) and s.role != "mer" and not bool(s.get("calm", false)): # el mercader y el neutral tranquilo (neutrals.gd) la dejan en la vaina
		var ran := String(s.cur) == "jog" or String(s.cur) == "run" # esos clips ya traen la muñeca puesta, y la espada va invertida
		s.turnw = move_toward(float(s.turnw), 0.0 if ran else 1.0, dt / 0.22)
		_sword_in_hand(s, minf(float(s.turnw), 1.0 - float(s.stw)), 1.0 - float(s.turnw))
		Stance.plant(s.skel, ap, Stance.NPC_CLIP, float(s.stw))
	else:
		s.turnw = 1.0 # un tajo la devuelve a la empuñadura normal


## Añade a la hechicera los golpes de espada del elfo (pistas "Skeleton3D:<hueso>" → ruta real del esqueleto).
static func _add_sorc_clips(ap: AnimationPlayer, skel: Skeleton3D) -> void:
	if not ResourceLoader.exists(SORC_LIB):
		return
	var lib := load(SORC_LIB) as AnimationLibrary
	var path := String(ap.get_node(ap.root_node).get_path_to(skel))
	var dst := ap.get_animation_library(ap.get_animation_library_list()[0])
	for n in lib.get_animation_list():
		var an := lib.get_animation(n).duplicate() as Animation
		for i in an.get_track_count():
			an.track_set_path(i, NodePath(path + ":" + String(an.track_get_path(i)).get_slice(":", 1)))
		dst.add_animation(n, an)


## Más lejos que HAIR_FAR el pelo no tiene física; más lejos que CARDS_FAR se ocultan las tiras.
static func _lod(cv: Node3D, s: Dictionary) -> void:
	if not cv.is_inside_tree():
		return
	var cam := cv.get_viewport().get_camera_3d()
	if cam == null:
		return
	var d2 := cam.global_position.distance_squared_to(cv.global_position)
	var near := d2 < HAIR_FAR * HAIR_FAR
	if s.sim != null and (s.sim as SpringBoneSimulator3D).active != near:
		(s.sim as SpringBoneSimulator3D).active = near
	var cards_on := d2 < CARDS_FAR * CARDS_FAR
	if cards_on != s.cards_on:
		s.cards_on = cards_on
		for mi in s.cards:
			(mi as MeshInstance3D).visible = cards_on and s.bare_on


static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("elf_glb")
	if s.dead and not at_end:
		return
	s.dead = true
	cv.rotation.x = 0.0
	cv.rotation.z = 0.0
	_play(s, "death", 0.0 if at_end else 0.12, 1.0, 0.0)
	if at_end:
		(s.ap as AnimationPlayer).seek((s.ap as AnimationPlayer).get_animation("death").length, true)
