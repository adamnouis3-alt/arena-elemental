## Orco nuevo con esqueleto humanoide (orc_rig.gd): malla, piezas aparte, clips, estados y alternativa.
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const OrcRig := preload("res://scripts/game/orc_rig.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const DT := 1.0 / 30.0
const CLIPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard", "attack", "attack2", "attack3", "hit", "death", "stealth_victim", "exec_victim", "drag", "drag_idle", "carry", "carry_idle"]


func run(h) -> void:
	var v := CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("orco")
	var model := v.find_child("OrcRigGLB", false, false) as Node3D
	h.ok(model != null and v.has_meta("orc_glb"), "orco con el rig nuevo")
	if model == null:
		v.free()
		h.finished = true
		return
	var s: Dictionary = v.get_meta("orc_glb")
	var ap: AnimationPlayer = s.ap
	var sk: Skeleton3D = s.skel
	h.eq(sk.get_bone_count(), 60, "esqueleto de 60 huesos")
	for bn in ["Hips", "Head", "Jaw", "Hand.R", "UpperArm.L", "UpperArm.R", "Thigh.L", "Thigh.R", "Toes.L"]:
		h.ok(sk.find_bone(bn) >= 0, "hueso " + bn)
	var names := []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		names.append(String(mi.name))
	for part in ["orc_body", "orc_nails", "orc_teeth", "orc_mouth", "orc_eyes", "orc_corneas"]:
		h.ok(names.has(part), "pieza " + part)
	h.ok(not names.has("orc_hair") and not names.has("orc_cloth"), "sin pelo ni taparrabos (solo copias de seguridad)")
	# equipo de guerra (f96_armor.py): cinturón, cuero, hierro y lino, con esqueleto y las formas musculares del cuerpo
	for gn in OrcRig.GEAR:
		h.ok(names.has(gn), "equipo " + gn)
	h.eq((s.gear as Array).size(), OrcRig.GEAR.size(), "equipo registrado para los músculos")
	for g in s.gear:
		var gm: MeshInstance3D = g[0]
		h.ok(gm.skin != null and gm.get_parent() is Skeleton3D, "%s con esqueleto" % gm.name)
	var gear_keys := 0
	for g in s.gear:
		gear_keys += (g[1] as Dictionary).size()
	h.ok(gear_keys >= 10, "el equipo lleva formas musculares (%d)" % gear_keys)
	for clip in CLIPS:
		h.ok(ap.has_animation(clip), "clip " + clip)
		if ap.has_animation(clip):
			h.eq(ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, clip in OrcRig.LOOPS, "bucle " + clip)
	var body := model.find_child("orc_body", true, false) as MeshInstance3D
	var bounds := body.get_aabb()
	h.ok(absf(bounds.position.y) < 0.03, "pies al nivel del suelo")
	h.near(bounds.size.y, 1.69, 0.05, "altura del orco")
	h.ok(v.sword != null and (v.sword.get_parent() as BoneAttachment3D).bone_name == "Hand.R", "arma en la mano Hand.R")
	# la espada del juego (assets/armas/espada.glb) con la empuñadura dentro del puño cerrado
	h.ok(v.sword.has_meta("orc_sword") and v.sword.find_child("Empunadura", true, false) != null, "la espada del juego, no la de cajas")
	v.anim({"hp": 100}, 0.0, 0.0, DT)
	(v.sword.get_parent() as BoneAttachment3D).on_skeleton_update() # la unión sigue al hueso en el siguiente aviso
	var hand_t: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hand.R"))
	var grip: Vector3 = v.sword.global_transform * Vector3(0, 0.023 - OrcRig.GRIP_OFF / 1.3, 0)
	var mid: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Middle1.R")).origin
	var sc := absf(v.scale.x)
	h.ok(grip.distance_to(hand_t * OrcRig.GRIP_C) < 0.005 * maxf(1.0, sc), "la empuñadura en el centro del puño (%.4f)" % grip.distance_to(hand_t * OrcRig.GRIP_C))
	h.ok(grip.distance_to(mid) < 0.07 * maxf(1.0, sc), "el puño rodea la empuñadura (%.3f m del nudillo)" % grip.distance_to(mid))
	var blade_dir: Vector3 = v.sword.global_transform.basis.y.normalized()
	h.ok(blade_dir.dot((hand_t.basis * OrcRig.GRIP_BASIS.y).normalized()) > 0.99, "la hoja sale por el lado del índice")
	var jv := CreatureVisual.new()
	h.tree.root.add_child(jv)
	jv.setup("orco_jefe")
	h.ok(jv.sword != null and jv.sword.find_child("Blade", true, false) != null and jv.sword.scene_file_path.ends_with("mandoble.glb"), "el jefe lleva el mandoble")
	jv.free()
	var skin := body.get_active_material(0) as StandardMaterial3D
	h.ok(skin != null and skin.albedo_texture != null and skin.normal_enabled, "piel con textura de color y mapa normal")
	h.ok(v.mats.size() >= 6, "materiales propios para el destello (%d)" % v.mats.size())
	v.set_flash(1.0, "#ff0000")
	h.ok((v.mats[0] as StandardMaterial3D).emission_enabled, "destello de golpe")
	v.set_flash(0.0, "#ff0000")
	# músculos: 12 formas correctivas + la mandíbula, con peso según la pose (f92_muscles.py)
	h.eq((s.bs as Dictionary).size(), 13, "formas musculares y mandíbula en el cuerpo")
	ap.play("idle")
	ap.seek(0.0, true) # el reposo empieza en un punto al azar: se mide al principio del clip
	var w0: Dictionary = OrcRig.muscles(s)
	var same := true
	for g in s.gear:
		for k in g[1]:
			same = same and is_equal_approx((g[0] as MeshInstance3D).get_blend_shape_value(int(g[1][k])), float(w0.get(k, 0.0)))
	h.ok(same, "el equipo sigue los músculos del cuerpo")
	var mx := 0.0
	for k in w0:
		if not String(k).begins_with("knee") and not String(k).begins_with("elbow"):
			mx = maxf(mx, float(w0[k]))
	h.ok(mx < 0.2, "en reposo los músculos casi no actúan (%.2f)" % mx)
	var peak := func(clip: String, keys: Array) -> float:
		var anim: Animation = ap.get_animation(clip)
		var best := 0.0
		ap.play(clip)
		for f in int(anim.length * 15.0):
			ap.seek(f / 15.0, true)
			var w: Dictionary = OrcRig.muscles(s)
			for k in keys:
				best = maxf(best, float(w.get(k, 0.0)))
		return best
	var arm: float = peak.call("attack", ["arm_fwd_R", "arm_up_R", "arm_side_R", "elbow_R"])
	h.ok(arm > 0.3, "el tajo mueve los músculos del brazo derecho (%.2f)" % arm)
	var leg: float = peak.call("run", ["hip_L", "hip_R", "knee_L", "knee_R"])
	h.ok(leg > 0.3, "la carrera mueve cadera y rodilla (%.2f)" % leg)
	var bi := int((s.bs as Dictionary)["knee_L"])
	h.ok((s.body as MeshInstance3D).get_blend_shape_value(bi) >= 0.0, "peso puesto en la malla")
	ap.play("idle")

	var cd := 1.2
	var o := {"kind": "orco", "hp": 100, "pose": 0, "atk": 0.0, "flash": 0.0}
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "idle", "reposo")
	v.anim(o, 0.8, 0.0, DT)
	h.eq(s.cur, "walk", "andar")
	h.near(ap.speed_scale, 0.8 / (OrcRig.WALK_SPEED * absf(v.scale.x)), 0.0001, "paso por metro")
	v.anim(o, 2.4, 0.0, DT)
	h.eq(s.cur, "jog", "trote")
	v.anim(o, 6.6, 0.0, DT)
	h.eq(s.cur, "run", "carrera")
	h.near(ap.speed_scale, 6.6 / (OrcRig.RUN_SPEED * absf(v.scale.x)), 0.0001, "zancada por metro")
	for i in 8:
		v.rotation.y += OrcRig.TURN_SPEED * DT
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "turn_l", "giro a la izquierda")
	for i in 16:
		v.rotation.y -= OrcRig.TURN_SPEED * DT
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "turn_r", "giro a la derecha")
	for i in 20:
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "idle", "vuelve al reposo")
	o.atk = cd # el juego acaba de golpear
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack", "tajo")
	for i in 40:
		o.atk = maxf(0.0, cd - (i + 1) * DT)
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "guard", "en guardia después del tajo")
	o.atk = cd
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack2", "el segundo tajo alterna")
	for i in 40:
		v.anim(o, 0.0, 0.0, DT)
	o.atk = 0.0
	v.anim(o, 0.0, 0.0, DT)
	o.atk = cd
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack3", "el tercero es la estocada")
	for i in 40:
		v.anim(o, 0.0, 0.0, DT)
	o.atk = 0.0
	v.anim(o, 0.0, 0.0, DT)
	o.atk = cd
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack", "y vuelve al primero")
	for i in 40:
		v.anim(o, 0.0, 0.0, DT)
	o.hp = 80
	o.flash = 1.0
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "hit", "daño recibido")
	for i in 20:
		v.anim(o, 0.0, 0.0, DT)
	for i in int(OrcRig.FIGHT_T / DT) + 10:
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "idle", "sin pelea, vuelve al reposo")
	o.angry = 2.0
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "guard", "enfadado: en guardia")
	o.angry = 0.0
	# duelo: la guardia es la postura de combate; la carga congela el ataque en su punto, la suelta golpea desde la carga
	o.af = 1
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "guard", "guardia del duelo")
	o.af = 2
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack", "carga del duelo")
	for i in 30:
		v.anim(o, 0.0, 0.0, DT)
	h.near(ap.current_animation_position, OrcRig.WINDUP_AT, 0.02, "carga sostenida en lo alto")
	o.af = 0
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack", "suelta del golpe")
	h.ok(ap.speed_scale > 0.5, "la suelta corre")
	# boca: sin contorno toon en las piezas de dentro; dientes de marfil; el contorno del cuerpo no asoma en los pliegues
	for part in OrcRig.INNER:
		var pm := model.find_child(part, true, false)
		h.ok(pm != null and pm.has_meta("no_outline"), "sin contorno: " + part)
	var teeth := model.find_child("orc_teeth", true, false) as MeshInstance3D
	var tm := teeth.get_surface_override_material(0) as StandardMaterial3D if teeth != null else null
	h.ok(tm != null and tm.albedo_texture == null and tm.albedo_color.is_equal_approx(OrcRig.TEETH_COL), "dientes de marfil")
	var bm := StandardMaterial3D.new()
	var tmat: ShaderMaterial = Toon.from_standard(bm, true)
	var pbody: MeshInstance3D = s.body
	var keep = pbody.get_surface_override_material(0)
	pbody.set_surface_override_material(0, tmat)
	h.ok(OrcRig.fix_outline(s) and (tmat.next_pass as ShaderMaterial).shader.code.contains("push"), "contorno del cuerpo empujado atrás")
	pbody.set_surface_override_material(0, keep)
	# piel: verde, pálida u oscura según el id (igual en todos los equipos), con su textura en el material
	h.eq(s.tone, OrcRig.skin_for(""), "tono elegido en el primer fotograma")
	var seen := {}
	for i in 200:
		seen[OrcRig.skin_for("m%d" % i)] = true
	h.eq(seen.size(), OrcRig.SKINS.size(), "salen todos los tonos")
	h.eq(OrcRig.skin_for("m7"), OrcRig.skin_for("m7"), "el mismo id, el mismo tono")
	for tone in OrcRig.SKINS:
		OrcRig.set_skin(s, tone)
		var sm: StandardMaterial3D = s.skin[0][2]
		h.ok(sm.albedo_texture != null and (OrcRig.TONES[tone][0] == "verde") == not sm.albedo_texture.resource_path.contains("orc_skin_"), "textura de piel " + tone)
	# acarreo (capture.gd): a rastras un animal o una mascota, al hombro un jugador; parado, el mismo agarre
	o.af = 0
	for i in 40:
		v.anim(o, 0.0, 0.0, DT)
	h.eq(OrcRig.AF_SHOULDER, load("res://scripts/sim/npc_ai.gd").AF_SHOULDER, "bit AF_SHOULDER igual que npc_ai.gd")
	o.af = OrcRig.AF_CARRY
	v.anim(o, OrcRig.DRAG_SPEED * sc, 0.0, DT)
	h.eq(s.cur, "drag", "arrastra a un animal")
	h.near(ap.speed_scale, 1.0, 0.05, "pasos del arrastre a su ritmo")
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "drag_idle", "parado sin soltarlo")
	o.af = OrcRig.AF_CARRY | OrcRig.AF_SHOULDER
	v.anim(o, OrcRig.CARRY_SPEED * sc, 0.0, DT)
	h.eq(s.cur, "carry", "un jugador al hombro")
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "carry_idle", "al hombro, parado")
	o.af = 0
	v.anim(o, 0.0, 0.0, DT)
	h.ok(not String(s.cur).begins_with("carry"), "lo suelta: deja el clip de acarreo")
	v.free()

	# víctima de una ejecución: su clip entero, termina en el suelo
	var vic := CreatureVisual.new()
	h.tree.root.add_child(vic)
	vic.setup("orco")
	var vs: Dictionary = vic.get_meta("orc_glb")
	vic.anim({"hp": 100, "tkv": "ejec"}, 0.0, 0.0, DT)
	h.eq(vs.cur, "exec_victim", "víctima de ejecución")
	vic.anim({"hp": 0, "tkv": "ejec"}, 0.0, 0.0, DT)
	h.eq(vs.cur, "exec_victim", "la muerte no corta el clip de la víctima")
	vic.free()
	var vic2 := CreatureVisual.new()
	h.tree.root.add_child(vic2)
	vic2.setup("orco")
	vic2.anim({"hp": 100, "tkv": "sigilo"}, 0.0, 0.0, DT)
	h.eq(vic2.get_meta("orc_glb").cur, "stealth_victim", "víctima de sigilo")
	vic2.free()

	# muerte y cadáver
	var d := CreatureVisual.new()
	h.tree.root.add_child(d)
	d.setup("orco")
	d.anim({"hp": 0}, 0.0, 0.0, DT)
	h.eq(d.get_meta("orc_glb").cur, "death", "muerte horneada")
	d.free()

	# el jefe usa el mismo rig, más grande
	var boss := CreatureVisual.new()
	h.tree.root.add_child(boss)
	boss.setup("orco_jefe")
	h.ok(boss.has_meta("orc_glb"), "orco_jefe con el mismo rig")
	boss.scale = Vector3.ONE * 1.2
	boss.anim({"hp": 100}, 6.2, 0.0, DT)
	h.near((boss.get_meta("orc_glb").ap as AnimationPlayer).speed_scale, 6.2 / (OrcRig.RUN_SPEED * 1.2), 0.0001, "zancada a su escala")
	boss.free()

	h.eq(OrcRig.gait_for(0.0, 1.0), "idle", "gait_for reposo")
	h.eq(OrcRig.gait_for(1.0, 1.0), "walk", "gait_for andar")
	h.eq(OrcRig.gait_for(3.0, 1.0), "jog", "gait_for trote")
	h.eq(OrcRig.gait_for(6.0, 1.0), "run", "gait_for carrera")

	OrcRig.off = true
	var old := CreatureVisual.new()
	old.setup("orco")
	OrcRig.off = false
	h.ok(not old.has_meta("orc_glb") and old.orc, "alternativa: el orco glTF de siempre")
	old.free()
	h.finished = true
