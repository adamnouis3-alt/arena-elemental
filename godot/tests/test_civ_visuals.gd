## Civilisation visuals (creature_visual.gd / mob_models.gd / camp_visual.gd) and capitals (landmarks.gd +
## landmark_visual.gd). Kinds `<race>_<role>`: orc glTF (rey on orco_jefe), todos los elfos en el elfo guerrero y
## los elfos oscuros en la hechicera (elf_rig.gd), dwarves = civBody port; a hand prop each; clips by state; merchants.
## Landmarks next to the settlements (landmarks.gd, placed after civs_gen.gd as main.gd does): the Salón de la Colina
## and the Salón de la Colina only, Spanish names, clear of the settlements, models without foreign names.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const LandmarkVisual := preload("res://scripts/game/landmark_visual.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const MobModels := preload("res://scripts/game/mob_models.gd")
const CampVisual := preload("res://scripts/game/camp_visual.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const RACES := ["orco", "elfo", "delfo", "enano"]
const ROLES := ["gue", "exp", "arq", "cha", "esc", "rey"]


func run(h) -> void:
	_kinds(h)
	_tint(h)
	_anims(h)
	_merchants(h)
	_world(h)
	h.finished = true


static func _hand_item(v) -> bool:
	if v.rig:
		if v.sword != null and v.sword.visible:
			return true
		for k in ["staff", "bow", "shield", "dagger"]:
			if v.props.has(k):
				return true
		return false
	var m: Node3D = v.get_meta("mm_model")
	var w := m.find_child("Weapon", true, false)
	return (w != null and w.get_child_count() > 0) or m.find_child("Bow", true, false) != null


func _kinds(h) -> void:
	var kinds: Array = Ref.tables().KINDS
	var in_kinds := 0
	for race in RACES:
		for role in ROLES:
			var k: String = race + "_" + role
			if kinds.has(k):
				in_kinds += 1
			var v = CreatureVisual.new()
			h.tree.root.add_child(v)
			v.setup(k)
			var want := CreatureVisual.civ_model_path(race, role)
			if k == "enano_gue": # enano guerrero nuevo (dwarf_rig.gd)
				h.ok(v.has_meta("dwarf_glb") and v.sword != null, "%s: modelo con esqueleto y hacha" % k)
				if v.has_meta("dwarf_glb"):
					var ap: AnimationPlayer = v.get_meta("dwarf_glb").ap
					for clip in ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard", "attack", "attack2", "attack3", "hit", "death", "stealth_victim", "exec_victim"]:
						h.ok(ap.has_animation(clip), "%s: clip %s" % [k, clip])
					var DR = load("res://scripts/game/dwarf_rig.gd") # mitad con casco, según el id
					var with_helm := range(20).filter(func(i): return DR.helm_for("m%d" % i)).size()
					h.ok(with_helm > 4 and with_helm < 16, "%s: unos con casco y otros sin él (%d de 20)" % [k, with_helm])
					for id in ["m1", "m2"]:
						v.get_meta("dwarf_glb").helmed = false
						DR.animate(v, {"id": id, "hp": 10.0}, 0.0, 0.016)
						h.eq((v.get_meta("dwarf_glb").helm as Node3D).visible, DR.helm_for(id), "%s: casco de %s" % [k, id])
				v.free()
				continue
			if race == "elfo" or race == "delfo": # todos los roles en el modelo nuevo (elf_rig.gd)
				var es: Dictionary = v.get_meta("elf_glb", {})
				h.eq(String(es.get("k", "")), "warrior" if race == "elfo" else "sorc", "%s: modelo nuevo" % k)
				h.eq(String(es.get("role", "")), role, "%s: rol en el rig" % k)
				h.ok(v.sword != null, "%s: espada o báculo en la mano" % k)
				h.ok(v.find_child("Elf_Curved_Sword", true, false) == null, "%s: nada del elfo viejo" % k)
				v.free()
				continue
			if race == "orco": # todos los orcos en el cuerpo nuevo (orc_rig.gd)
				h.ok(v.has_meta("orc_glb") and v.sword != null, "%s: orco nuevo con esqueleto" % k)
				if role == "cha":
					h.ok(v.props.has("staff") and not v.sword.visible, "%s: staff instead of the blade" % k)
				if role == "esc":
					h.ok(v.props.has("shield"), "%s: shield" % k)
				if role == "arq":
					h.ok(v.props.has("bow") and not v.sword.visible, "%s: bow" % k)
				v.free()
				continue
			if race == "enano":
				h.ok(not v.rig and v.has_meta("mm_model"), "%s: procedural civBody" % k)
				var ex: Dictionary = v.get_meta("mm_extra")
				h.eq(str(ex.get("race", "")), "enano", "%s: civBody race" % k)
				h.ok(ex.has("aL") and ex.has("aR") and ex.has("torso") and ex.has("head"), "%s: pivots" % k)
				h.eq(v.legs.size(), 2, "%s: two legs" % k)
			else:
				h.ok(v.rig, "%s: glTF rig" % k)
				h.eq(v.model_path, want, "%s: model %s" % [k, want.get_file()])
				h.ok(v.anim_player != null and v.anim_player.has_animation("Attack"), "%s: Idle/March/Attack clips" % k)
			h.ok(_hand_item(v), "%s: holds a hand item" % k)
			if role == "cha" and race != "enano":
				h.ok(v.props.has("staff") and not v.sword.visible, "%s: staff instead of the blade" % k)
			if role == "esc" and race != "enano":
				h.ok(v.props.has("shield"), "%s: shield" % k)
			if role == "arq" and race == "orco":
				h.ok(v.props.has("bow"), "%s: bow" % k)
			v.free()
	print("  civ kinds present in KINDS: %d / 24" % in_kinds)
	h.ok(in_kinds == 0 or in_kinds == 24, "KINDS has all 24 civ kinds or none yet (%d)" % in_kinds)


static func _mat_named(v, nm: String) -> StandardMaterial3D:
	for m in v.mats:
		if m is StandardMaterial3D and String(m.resource_name) == nm:
			return m
	return null


func _tint(h) -> void:
	# cada elfo lleva sus propios materiales: el destello de un golpe no se contagia a los demás
	var e = CreatureVisual.new()
	var e2 = CreatureVisual.new()
	h.tree.root.add_child(e)
	h.tree.root.add_child(e2)
	e.setup("elfo_gue")
	e2.setup("elfo_esc")
	h.ok(not e.mats.is_empty() and not e2.mats.is_empty(), "elfos: materiales propios")
	if not e.mats.is_empty() and not e2.mats.is_empty():
		h.ok(e.mats[0] != e2.mats[0], "los materiales no se comparten entre elfos")
		var c0: Color = (e2.mats[0] as StandardMaterial3D).emission
		e.set_flash(1.0, "#ffffff")
		h.ok((e.mats[0] as StandardMaterial3D).emission_enabled, "el elfo golpeado destella")
		h.ok((e2.mats[0] as StandardMaterial3D).emission.is_equal_approx(c0), "el destello no se contagia")
		e.set_flash(0.0, "#ffffff")
	for v in [e, e2]:
		v.free()


func _anims(h) -> void:
	# el arquero orco sube el arco y tensa al apuntar, con la flecha puesta; al dejar de apuntar lo baja
	var v = CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("orco_arq")
	var o := {"id": "m1", "kind": "orco_arq", "hp": 10.0}
	v.anim(o, 0.0, 0.0, 0.016)
	var sb: Dictionary = v.get_meta("orc_glb")
	var sk: Skeleton3D = sb.skel
	var hl := sk.find_bone("Hand.L")
	var low: float = sk.get_bone_global_pose(hl).origin.y
	h.ok(not (sb.bow.arrow as Node3D).visible, "orco_arq: sin flecha en reposo")
	o.aim = true
	for i in 30:
		v.anim(o, 0.0, 0.0, 0.016)
	h.ok(sk.get_bone_global_pose(hl).origin.y > low + 0.4, "orco_arq: levanta el brazo del arco al apuntar")
	h.ok((sb.bow.arrow as Node3D).visible, "orco_arq: flecha puesta")
	var up: Vector3 = (sk.global_transform * sk.get_bone_global_pose(hl) * (sb.bow.grip as Transform3D)).basis.y.normalized()
	h.ok(up.y > 0.95, "orco_arq: arco vertical al apuntar (%.2f)" % up.y)
	o.aim = false
	for i in 30:
		v.anim(o, 0.0, 0.0, 0.016)
	h.ok(is_equal_approx(float(sb.bow.k), 0.0) and not (sb.bow.arrow as Node3D).visible, "orco_arq: baja el arco")
	v.free()
	# elfos (elf_rig.gd): el arquero apunta en guardia; el mercader sigue tranquilo aunque esté enfadado
	var ER = load("res://scripts/game/elf_rig.gd")
	for k in ["elfo_arq", "delfo_arq"]:
		var a = CreatureVisual.new()
		h.tree.root.add_child(a)
		a.setup(k)
		for i in 10:
			ER.animate(a, {"id": "a1", "hp": 10.0, "aim": true}, 0.0, 0.016)
		h.eq(String(a.get_meta("elf_glb").cur), "guard", "%s: apunta en guardia" % k)
		a.free()
	for k in ["elfo_mer", "delfo_mer"]:
		var m = CreatureVisual.new()
		h.tree.root.add_child(m)
		m.setup(k)
		for i in 10:
			ER.animate(m, {"id": "m1", "hp": 10.0, "angry": 1.0}, 0.0, 0.016)
		h.eq(String(m.get_meta("elf_glb").cur), "idle", "%s: tranquilo, en idle" % k)
		m.free()
	var dw = CreatureVisual.new()
	h.tree.root.add_child(dw)
	dw.setup("enano_esc")
	var o2 := {"wob": 0.0, "pose": 0, "sw": 0.0, "lvl": 48}
	dw.anim(o2, 0.0, 0.0, 0.016)
	h.eq(dw.civ_anim, "Idle", "dwarf: Idle")
	var leg0: Node3D = dw.legs[0]
	for i in 10:
		dw.anim(o2, 4.0, 0.1 + i * 0.03, 0.016)
	h.eq(dw.civ_anim, "March", "dwarf: March")
	h.ok(absf(leg0.rotation.x) > 0.01, "dwarf legs swing")
	o2.sw = 1.0
	dw.anim(o2, 0.0, 1.0, 0.016)
	h.eq(dw.civ_anim, "Attack", "dwarf: Attack")
	dw.free()


func _merchants(h) -> void:
	for race in RACES:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(race + "_mer")
		h.ok(v.merchant, "%s merchant flag" % race)
		if v.has_meta("elf_glb"): # elfos: el modelo nuevo, en rol de mercader
			h.eq(String(v.get_meta("elf_glb").role), "mer", "%s merchant: rol mer en el rig" % race)
		elif v.rig or v.has_meta("orc_glb"):
			h.ok(v.props.has("hat") and v.props.has("pack") and not v.sword.visible, "%s merchant: hat + pack, no weapon" % race)
		else:
			var m: Node3D = v.get_meta("mm_model")
			h.ok(m.find_child("Hat", true, false) != null and m.find_child("Pack", true, false) != null, "%s merchant: hat + pack" % race)
		v.free()
		var v2 = CreatureVisual.new()
		h.tree.root.add_child(v2)
		v2.setup(race + "_gue", -1.0, true)
		h.ok(v2.merchant and v2.civ_role == "mer", "%s: setup(kind, -1, true) gives the merchant look" % race)
		v2.free()


func _world(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	var CG = load("res://scripts/world/civs_gen.gd")
	if CG == null:
		h.ok(true, "civs_gen.gd not available: capitals skipped")
		return
	CG.generate(w)
	var civ_camps := 0
	for c in w.camps:
		if CampVisual.is_civ(c):
			civ_camps += 1
	print("  civ settlements: %d" % civ_camps)
	# settlement looks
	var cv = CampVisual.new()
	h.tree.root.add_child(cv)
	cv.build(w)
	var civ_recs := 0
	for rec in cv.camps:
		if rec.has("civ"):
			civ_recs += 1
			h.ok(rec.door != null and rec.torches.size() == 7 and int(rec.stakes) > 10, "%s settlement: wall, door, 7 torches" % rec.civ)
			h.ok(not rec.tc.is_equal_approx(CampVisual.TORCH_IDLE), "%s torches in race colour" % rec.civ)
	h.eq(civ_recs, civ_camps, "every civ camp drawn with its race look")
	cv.free()
	# mercados: los mercaderes elfos llevan el modelo nuevo (elf_rig.gd, rol mer); los demás, su figura
	var mv: Node3D = load("res://scripts/game/market_visual.gd").build(w)
	h.tree.root.add_child(mv)
	var elf_mer := mv.get_children().filter(func(c): return c.has_meta("elf_glb"))
	h.eq(elf_mer.size(), 2 * load("res://scripts/sim/markets.gd").list(w).size(), "un elfo y un elfo oscuro con el modelo nuevo en cada mercado")
	for c in elf_mer:
		h.eq(String(c.get_meta("elf_glb").role), "mer", "%s: rol de mercader" % c.name)
	mv._process(0.016)
	mv.free()
	var s0: int = w.rnd.a
	var lms: Array = Landmarks.place(w)
	h.eq(w.rnd.a, s0, "Landmarks.place spends no w.rnd draws")
	h.eq(lms.size(), 1, "one landmark: the hill town")
	var names: Array = lms.map(func(L): return String(L.n))
	h.eq(names, [Landmarks.TOWN_NAME], "Salón de la Colina")
	for L in lms:
		var nm: String = L.n
		h.ok(JS.hypot(L.x, L.z) > float(L.r) + 26.0, "%s clear of the plaza" % nm)
		for c in w.camps:
			h.ok(JS.hypot(float(c.x) - float(L.x), float(c.z) - float(L.z)) > float(L.r) + float(c.R), "%s clear of camp %s" % [nm, str(c.get("civ", "gob"))])
		h.eq(Landmarks.name_at(w, L.x, L.z), nm, "%s: name_at centre" % nm)
		h.ok(Landmarks.name_at(w, float(L.x) + float(L.r) + 40.0, float(L.z)) != nm, "%s: no name far outside" % nm)
	# visual
	for L in lms:
		var lv = LandmarkVisual.new()
		h.tree.root.add_child(lv)
		lv.build(L)
		h.ok(lv.model != null and lv.mesh_count > 0, "%s: model instantiated (%d meshes)" % [L.n, lv.mesh_count])
		h.ok(lv.sign_label == null, "%s: no floating name" % L.n)
		lv.free()
