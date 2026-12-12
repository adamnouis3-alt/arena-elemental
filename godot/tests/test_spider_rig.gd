## Araña articulada, materiales y estados de animación en el juego.
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const SpiderRig := preload("res://scripts/game/spider_rig.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const DT := 1.0 / 30.0


func run(h) -> void:
	var v := CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("arana")
	var model := v.find_child("AranaGLB", false, false) as Node3D
	h.ok(model != null and v.has_meta("spider_glb"), "araña con malla articulada")
	if model == null:
		v.free()
		return
	var s: Dictionary = v.get_meta("spider_glb")
	var ap: AnimationPlayer = s.ap
	var sk := model.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var mesh := model.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	h.eq(sk.get_bone_count(), 41, "esqueleto de 41 huesos")
	h.eq(mesh.skin.get_bind_count(), 41, "41 enlaces de piel")
	for clip in ["idle", "walk", "run", "turn_l", "turn_r", "attack", "leap", "hit", "death"]:
		h.ok(ap.has_animation(clip), "clip " + clip)
		var loop: bool = clip in ["idle", "walk", "run", "turn_l", "turn_r"]
		h.eq(ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, loop, "bucle " + clip)

	var bounds := mesh.get_aabb()
	h.ok(absf(bounds.position.y * model.scale.y) < 0.02, "patas al nivel del suelo")
	h.near(bounds.size.x * model.scale.x, 2.7, 0.1, "envergadura de la araña anterior")
	var converter := Toon.Converter.new()
	h.tree.root.add_child(converter)
	converter.convert_tree(v)
	var mat := mesh.get_active_material(0) as ShaderMaterial
	h.ok(mat != null and mat.get_shader_parameter("use_vcol"), "toon con los colores de quitina")
	h.ok(mat != null and mat.get_shader_parameter("use_nrm") and mat.get_shader_parameter("nrm_tex") != null,
		"toon con el mapa normal")
	h.ok(mesh.material_overlay == null, "sin capa de patrones")
	h.eq(mat.get_shader_parameter("albedo"), Color.WHITE, "la quitina conserva el color de vértice")
	v.set_flash(1.0, "#ff0000")
	converter.sync()
	h.ok(mat.get_shader_parameter("emission").r > 0.0, "destello de golpe en el material toon")
	v.set_flash(0.0, "#ff0000")
	converter.sync()
	h.eq(mat.get_shader_parameter("emission"), Color.BLACK, "destello limpio")

	var o := {"kind": "arana", "hp": 70, "pose": 0, "atk": 0.0, "flash": 0.0}
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "idle", "reposo")
	v.anim(o, 0.4, 0.0, DT)
	h.eq(s.cur, "walk", "andar")
	h.near(ap.speed_scale, 0.4 / (SpiderRig.WALK_SPEED * model.scale.x), 0.00001, "paso por metro")
	v.anim(o, 8.5, 0.0, DT)
	h.eq(s.cur, "run", "correr")
	h.near(ap.speed_scale, 8.5 / (SpiderRig.RUN_SPEED * model.scale.x), 0.00001, "carrera por metro")
	v.rotation.y += SpiderRig.TURN_SPEED * DT
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "turn_l", "giro a la izquierda")
	h.near(ap.speed_scale, 1.0, 0.00001, "giro ajustado a velocidad angular")
	v.rotation.y -= SpiderRig.TURN_SPEED * DT
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "turn_r", "giro a la derecha")
	o.y = 0.6
	v.anim(o, 2.0, 0.0, DT)
	h.eq(s.cur, "leap", "salto de emboscada")
	o.y = 0.0
	o.pose = 1
	o.atk = 1.2
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "attack", "mordisco al caer")
	for i in 20:
		v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "idle", "reposo después del mordisco")
	o.hp = 60
	o.flash = 1.0
	v.anim(o, 0.0, 0.0, DT)
	h.eq(s.cur, "hit", "daño recibido")

	var main = load("res://scripts/game/main.gd").new()
	main.world = load("res://scripts/sim/world.gd").new()
	o.hp = 0
	o.dg = 2
	o.pos = Vector3(0.0, 3.0, 0.0)
	v.position = o.pos
	v.set_meta("ent", o)
	main.world.P.pos = v.position
	h.ok(main._to_corpse(v), "el juego conserva el cadáver de la araña")
	for i in 65:
		main._sync_corpses(DT)
	h.eq(s.cur, "death", "muerte horneada")
	h.ok(not ap.is_playing(), "el cadáver permanece al final del clip")
	h.near(v.rotation.z, 0.0, 0.00001, "el esqueleto se vuelca con el nodo nivelado")
	h.near(v.position.y, 3.0, 0.00001, "el cadáver conserva la cota del suelo de mazmorra")
	var belly := sk.find_bone("body")
	var rest_up := sk.get_bone_global_rest(belly).basis.inverse() * Vector3.UP
	h.ok((sk.get_bone_global_pose(belly).basis * rest_up).dot(Vector3.UP) < -0.95, "cadáver boca arriba")
	main.free()
	v.free()
	converter.free()

	var queen := CreatureVisual.new()
	h.tree.root.add_child(queen)
	queen.setup("arana")
	queen.scale = Vector3.ONE * 1.3
	queen.anim({"dg": 2, "dboss": true, "hp": 1600}, 8.5, 0.0, DT)
	var qs: Dictionary = queen.get_meta("spider_glb")
	h.near((qs.ap as AnimationPlayer).speed_scale, 8.5 / (SpiderRig.RUN_SPEED * SpiderRig.MODEL_SCALE * 1.3),
		0.00001, "la reina usa el mismo rig y ajusta la zancada a su escala")
	# La carroña se prepara antes de montar el visual en el árbol.
	var carcass := CreatureVisual.new()
	carcass.setup("arana")
	SpiderRig.die(carcass, true)
	h.tree.root.add_child(carcass)
	var carcass_sk := carcass.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	h.ok((carcass_sk.get_bone_global_pose(belly).basis * rest_up).dot(Vector3.UP) < -0.95,
		"la carroña aparece en la pose final")
	carcass.free()
	queen.free()

	SpiderRig.off = true
	var old := CreatureVisual.new()
	old.setup("arana")
	SpiderRig.off = false
	h.ok(not old.has_meta("spider_glb") and old.legs.size() == 8, "alternativa procedural de ocho patas")
	old.free()
	h.finished = true
