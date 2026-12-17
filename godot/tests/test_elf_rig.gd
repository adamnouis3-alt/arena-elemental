## Elfo guerrero y hechicera elfa oscura hechos a mano (elf_rig.gd): todos los roles los llevan, que cargan con
## sus clips, el arma en la mano, la marcha por velocidad, el yelmo por id y la caída al morir.
## El jugador no cambia (elf_skin.gd es solo un aspecto opcional).
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const ElfRig := preload("res://scripts/game/elf_rig.gd")

const CLIPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard", "attack", "attack2", "attack3", "hit", "death"]


func run(h) -> void:
	h.eq(ElfRig.which("elfo", "gue"), "warrior", "elfo gue = guerrero")
	h.eq(ElfRig.which("elfo", "rey"), "warrior", "elfo rey = guerrero")
	for role in ["exp", "arq", "cha", "esc", "mer"]: # todos los roles: ya no queda el elfo viejo
		h.eq(ElfRig.which("elfo", role), "warrior", "elfo %s = guerrero" % role)
	for role in ["gue", "exp", "arq", "cha", "esc", "rey", "mer"]:
		h.eq(ElfRig.which("delfo", role), "sorc", "elfo oscuro %s = hechicera" % role)
	h.eq(ElfRig.which("orco", "gue"), "", "los orcos no cambian")
	h.eq(ElfRig.which("enano", "arq"), "", "los enanos no cambian")
	for k in ["elfo_gue", "elfo_rey", "elfo_arq", "elfo_cha", "delfo_cha", "delfo_esc", "delfo_arq"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.has_meta("elf_glb"), "%s: modelo con esqueleto" % k)
		if not v.has_meta("elf_glb"):
			v.free()
			continue
		var st: Dictionary = v.get_meta("elf_glb")
		var ap: AnimationPlayer = st.ap
		for clip in CLIPS:
			h.ok(ap.has_animation(clip), "%s: clip %s" % [k, clip])
		h.ok(v.sword != null, "%s: arma en la mano (%s)" % [k, st.k])
		var dt := 1.0 / 30.0
		var o := {"id": "t_" + k, "hp": 50.0, "max": 50.0, "atk": 0.0, "flash": 0.0, "af": 0, "angry": 0.0}
		for i in 40:
			ElfRig.animate(v, o, 0.0, dt, 0)
		h.eq(st.cur, "idle", "%s: reposo" % k)
		for i in 20:
			ElfRig.animate(v, o, 2.2, dt, 0)
		h.ok(st.cur in ["jog", "walk", "run"], "%s: anda (%s)" % [k, st.cur])
		o.atk = 1.0
		for i in 14: # cada elfo tarda lo suyo en reaccionar (retardo del tajo)
			ElfRig.animate(v, o, 0.0, dt, 0)
		h.ok(String(st.cur).begins_with("attack") or (st.k == "sorc" and String(st.cur).begins_with("sw_")), "%s: tajo (%s)" % [k, st.cur])
		if st.k == "sorc": # la hechicera pelea con los mismos golpes de espada que el elfo del jugador (elf_skin.gd SW)
			for c in ["sw_slash", "sw_slash_b", "sw_over", "sw_thrust", "sw_heavy", "sw_block"]:
				h.ok(ap.has_animation(c), "sorc: clip %s" % c)
			h.ok(String(st.cur).begins_with("sw_"), "sorc: el tajo es un golpe sw_ (%s)" % st.cur)
		o.hp = 0.0
		ElfRig.animate(v, o, 0.0, dt, 0)
		h.eq(st.cur, "death", "%s: cae" % k)
		v.free()
	var Coats = load("res://scripts/game/elf_coats.gd") # ropa élfica de la elfa
	var sc := (load("res://assets/elf_sorc/sorceress.glb") as PackedScene).instantiate()
	h.ok(Coats.available("elfica") and Coats.apply(sc, "elfica"), "elfa: ropa élfica se aplica")
	var swapped := 0
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).get_surface_override_material(0) != null:
			swapped += 1
	h.eq(swapped, 2, "elfa: túnica y manto cambian de material")
	h.ok(not Coats.apply(sc, "nada"), "elfa: ropa desconocida se ignora")
	sc.free()
	h.eq(ElfRig.gait_for("warrior", 0.0, 1.0), "idle", "marcha: parado")
	h.eq(ElfRig.gait_for("warrior", 1.2, 1.0), "walk", "marcha: andar")
	h.eq(ElfRig.gait_for("warrior", 4.5, 1.0), "jog", "marcha: trotar")
	h.eq(ElfRig.gait_for("warrior", 7.8, 1.0), "run", "marcha: correr")
	var with_helm := range(30).filter(func(i): return ElfRig.helm_for("e%d" % i)).size()
	h.ok(with_helm > 5 and with_helm < 25, "unos con yelmo y otros sin él (%d de 30)" % with_helm)
	# cada elfo pelea distinto: ritmos, retardos y tajos preferidos no son iguales para todos
	var tempos := {}
	var lags := {}
	var orders := {}
	for i in 24:
		var tr := ElfRig.traits("npc%d" % i)
		tempos[snappedf(tr.tempo, 0.02)] = true
		lags[snappedf(tr.lag, 0.03)] = true
		orders[str(tr.order)] = true
	h.ok(tempos.size() > 8 and lags.size() > 6 and orders.size() >= 3, "los rasgos varían de un elfo a otro (%d ritmos, %d retardos, %d órdenes)" % [tempos.size(), lags.size(), orders.size()])
	h.eq(str(ElfRig.traits("x1")), str(ElfRig.traits("x1")), "los rasgos son puros: mismo id, mismos rasgos")
	_stance(h)
	h.finished = true


## En reposo unos elfos se quedan como siempre y otros clavan la espada (elf_stance.gd).
func _stance(h) -> void:
	var CV = load("res://scripts/game/creature_visual.gd")
	var ids := {}
	var i := 0
	while ids.size() < 2 and i < 200:
		var post: bool = ElfRig.traits("p%d" % i).post
		if not ids.has(post):
			ids[post] = "p%d" % i
		i += 1
	for post in [true, false]:
		var v = CV.new()
		h.tree.root.add_child(v)
		v.setup("elfo_gue")
		var o := {"id": ids[post], "hp": 50.0, "max": 50.0, "atk": 0.0, "flash": 0.0, "af": 0, "angry": 0.0, "kind": "elfo_gue", "pose": 0, "mv": 0.0, "sc": 1.0, "cy": 1.0, "r": 0.5}
		for k in 120:
			v.anim(o, 0.0, k / 30.0, 1.0 / 30.0)
		var s: Dictionary = v.get_meta("elf_glb")
		h.eq(s.cur, "stance_guard" if post else "idle", "reposo del elfo (guardián: %s)" % post)
		v.anim(o, 0.9, 4.1, 1.0 / 30.0)
		h.eq(s.cur, "walk", "al andar deja la postura")
		for k in 90:
			v.anim(o, 4.5, 4.2 + k / 30.0, 1.0 / 30.0)
		var ST = load("res://scripts/game/elf_stance.gd")
		var sk: Skeleton3D = s.skel
		var hand := sk.get_bone_global_pose(ST._b(sk, "Hand.R"))
		var rest := sk.get_bone_rest(ST._b(sk, "Hand.R")).basis.get_rotation_quaternion()
		var d := rest.inverse() * sk.get_bone_pose_rotation(ST._b(sk, "Hand.R"))
		var tw := Quaternion(0, d.y, 0, d.w).normalized()
		var twist := absf(wrapf(2.0 * atan2(tw.y, tw.w), -PI, PI))
		var bent := (d * tw.inverse()).normalized().get_angle()
		h.ok(twist < 0.1 and bent < 0.6, "al trotar la muñeca de la espada no se retuerce (giro %.0f°, doblez %.0f°)" % [rad_to_deg(twist), rad_to_deg(bent)])
		var sword := hand.affine_inverse() * sk.get_bone_global_pose(ST._b(sk, "Sword"))
		var grip: Transform3D = (s.rel as Transform3D).affine_inverse() * sword
		h.ok(sword.origin.is_finite() and grip.basis.get_rotation_quaternion().get_angle() > 3.0, "y la espada va invertida en el puño")
		h.tree.root.remove_child(v)
		v.free()
