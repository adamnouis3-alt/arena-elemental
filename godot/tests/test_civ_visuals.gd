## Civilisation visuals (creature_visual.gd / mob_models.gd / camp_visual.gd) and capitals (landmarks.gd +
## landmark_visual.gd). Kinds `<race>_<role>`: orc glTF (rey on orco_jefe), elf glTF (arq on the archer),
## dark elves = elf models re-tinted, dwarves = civBody port; a hand prop each; clips by state; merchants.
## Landmarks next to the settlements (landmarks.gd, placed after civs_gen.gd as main.gd does): the Torre Oscura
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
	var e = CreatureVisual.new()
	var d = CreatureVisual.new()
	h.tree.root.add_child(e)
	h.tree.root.add_child(d)
	e.setup("elfo_gue")
	d.setup("delfo_gue")
	if String(e.model_path).begins_with("res://assets/elf_ai/"): # cuerpos de IA: piel y ojos en su propia textura
		h.ok(_mat_named(e, "Elf_AI") != null and _mat_named(d, "Elf_AI") != null, "AI elf material on both")
		h.ok(String(d.model_path) != String(e.model_path), "dark elves get their own AI model")
		e.free()
		d.free()
		return
	var es := _mat_named(e, "Elf_Skin")
	var ds := _mat_named(d, "Elf_Skin")
	h.ok(es != null and ds != null, "elf skin material on both")
	if es and ds:
		h.ok(es.albedo_color.v > ds.albedo_color.v + 0.3, "dark-elf skin darker (%.2f vs %.2f)" % [ds.albedo_color.v, es.albedo_color.v])
		h.ok(ds.albedo_color.b > ds.albedo_color.g, "dark-elf skin violet-grey")
	var eye := _mat_named(d, "Elf_Eye")
	h.ok(eye != null and eye.emission_enabled and eye.emission.b > eye.emission.g, "dark-elf eyes glow violet")
	# per-instance: a second elf keeps the light skin; the flash restores the eye glow
	var e2 = CreatureVisual.new()
	h.tree.root.add_child(e2)
	e2.setup("elfo_esc")
	h.near(_mat_named(e2, "Elf_Skin").albedo_color.v, es.albedo_color.v, 1e-4, "tint does not leak to other elves")
	d.set_flash(1.0, "#ffffff")
	d.set_flash(0.0, "#ffffff")
	h.ok(eye.emission_enabled and eye.emission.b > eye.emission.g, "eye glow restored after the hit flash")
	for v in [e, d, e2]:
		v.free()


func _anims(h) -> void:
	for k in ["elfo_gue", "delfo_cha", "orco_arq", "elfo_arq"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		var o := {"wob": 0.0, "pose": 0, "sw": 0.0, "atk": 0.0, "lvl": 40}
		v.anim(o, 0.0, 0.0, 0.016)
		h.eq(v.orc_anim, "Idle", "%s: still → Idle" % k)
		v.anim(o, 4.0, 0.1, 0.016)
		h.eq(v.orc_anim, "March", "%s: moving → March" % k)
		o.sw = 1.0
		v.anim(o, 4.0, 0.2, 0.016)
		h.eq(v.orc_anim, "Attack", "%s: swing (sw) → Attack" % k)
		var ca := String(v.anim_player.current_animation) # elfos de IA: un tajo de la biblioteca "ual" (elf_motion.gd)
		h.ok(ca == "Attack" or (v.has_meta("elf_ual") and ca.begins_with("ual/sword")), "%s: player plays an attack (%s)" % [k, ca])
		o.sw = 0.0
		for i in 60:
			v.anim(o, 0.0, 0.3 + i * 0.016, 0.016)
		h.eq(v.orc_anim, "Idle", "%s: back to Idle" % k)
		v.free()
	var dw = CreatureVisual.new()
	h.tree.root.add_child(dw)
	dw.setup("enano_gue")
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
		if v.rig:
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
	var s0: int = w.rnd.a
	var lms: Array = Landmarks.place(w)
	h.eq(w.rnd.a, s0, "Landmarks.place spends no w.rnd draws")
	h.eq(lms.size(), 2, "two landmarks: the tower and the hill town")
	var names: Array = lms.map(func(L): return String(L.n))
	h.eq(names, [Landmarks.TOWER_NAME, Landmarks.TOWN_NAME], "Torre Oscura + Salón de la Colina")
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
