## Importación, material y movimiento del Wyvern de Tormenta.
extends RefCounted

const Visual := preload("res://scripts/game/creature_visual.gd")
const Rig := preload("res://scripts/game/dragon_rig.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const World := preload("res://scripts/sim/world.gd")
const Flyers := preload("res://scripts/sim/flyers.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const DT := 1.0 / 60.0


func run(h) -> void:
	var w := World.new()
	w.P.pos = Vector3(100.0, Terrain.ground(100.0, 100.0), 100.0)
	Admin.run_cmd(w, "/spawn boss dragon")
	h.eq(w.ents.size(), 1, "el comando invoca un jefe")
	var o: Dictionary = w.ents.front()
	h.eq(o.kind, "wyvern", "dragon es el Wyvern de Tormenta")
	# El cuerpo v5 lo lleva ahora el Dragón Negro (con su chorro); aquí se prueba el rig con el vuelo del jefe volador.
	var v := _dragon_body(h, o.kind)
	h.ok(v.has_meta("dragon_glb"), "la ruta normal monta el GLB de color")
	if not v.has_meta("dragon_glb"):
		v.free()
		return
	var s: Dictionary = v.get_meta("dragon_glb")
	var model: Node3D = s.model
	var ap: AnimationPlayer = s.ap
	var sk := model.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var mesh := model.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	h.eq(sk.get_bone_count(), 63, "esqueleto de 63 huesos")
	h.eq(mesh.skin.get_bind_count(), 63, "63 enlaces de piel")
	var lengths := [3.0, 40.0 / 30.0, 20.0 / 30.0, 1.2, 1.2, 1.0, 2.0, 1.2, 1.2, 0.8, 1.6, 1.0, 0.4, 2.2]
	# El GLB se horneó a 30 Hz: Godot informa la última muestra, un fotograma antes del intervalo total.
	for i in Rig.CLIPS.size():
		var clip: String = Rig.CLIPS[i]
		var anim := ap.get_animation(clip)
		h.ok(anim != null, "clip " + clip)
		h.eq(anim.loop_mode == Animation.LOOP_LINEAR, clip in Rig.LOOPS, "bucle " + clip)
		h.near(anim.length, lengths[i], 1.0 / 30.0 + 0.001, "duración " + clip)
	h.near((mesh.get_aabb().position.y + model.get_child(0).position.y) * model.scale.y,
		0.0, 0.001, "garras de la malla a ras del suelo")
	var hips := sk.find_bone("hips")
	h.near(sk.get_bone_global_rest(hips).origin.y * model.scale.y * float(o.vscale),
		float(o.cy), 0.03, "altura de la cadera en el centro de combate")
	var head := sk.find_bone("head")
	h.ok(sk.get_bone_global_rest(head).origin.z > sk.get_bone_global_rest(hips).origin.z, "el hocico apunta al frente del combate")
	h.near(model.scale.x * float(o.vscale), float(o.cy) / Rig.HOVER, 0.03, "escala visual del jefe")
	_material(h, v, mesh)
	_movement(h, v, o, s, sk)
	_attacks(h, w, v, o, s, sk)
	_death(h, v, o, s)
	v.free()

	var Storm = load("res://scripts/game/storm_wyvern_rig.gd")
	var storm := Visual.new()
	storm.setup("wyvern")
	h.ok(storm.has_meta("dragon_glb") and storm.get_meta("dragon_glb").get("rig") == Storm, "el Wyvern de Tormenta lleva el wyvern gris")
	storm.free()
	Storm.off = true
	var fallback := Visual.new()
	fallback.setup("wyvern")
	Storm.off = false
	h.ok(fallback.wyvern != null and not fallback.has_meta("dragon_glb"), "el wyvern anterior sirve de alternativa")
	fallback.free()
	var black := Visual.new()
	h.tree.root.add_child(black)
	black.setup("dragon_negro")
	h.ok(black.has_meta("dragon_glb") and black.get_meta("dragon_glb").has("flame"), "el Dragón Negro lleva el dragón v5 con su chorro")
	black.free()
	Rig.off = true
	var old_black := Visual.new()
	old_black.setup("dragon_negro")
	Rig.off = false
	h.ok(old_black.wyvern != null and old_black.wyvern.kind == "dragon_negro" and not old_black.has_meta("dragon_glb"),
		"el Dragón Negro anterior sirve de alternativa")
	old_black.free()
	load("res://scripts/game/wild_fx.gd").glb_flame = false
	h.finished = true


## El cuerpo del dragón v5 montado a mano sobre una criatura de tipo `kind` (sin el chorro del Dragón Negro).
func _dragon_body(h, kind: String) -> Node3D:
	var v := Visual.new()
	h.tree.root.add_child(v)
	v.kind = kind
	var body := Rig.build(v)
	if body != null:
		v.add_child(body)
	return v


func _material(h, v: Node3D, mesh: MeshInstance3D) -> void:
	var base := mesh.get_active_material(0) as StandardMaterial3D
	h.ok(base.albedo_texture != null and base.albedo_texture.get_width() == 4096, "albedo pintado de 4096")
	h.ok(base.albedo_texture.get_image().has_mipmaps(), "albedo con mipmaps (nítido de lejos)")
	h.ok(base.roughness_texture != null, "mapa ORM de rugosidad por zonas")
	h.ok(base.normal_enabled and base.normal_texture != null, "mapa normal de origen")
	h.ok(base.ao_enabled and base.ao_texture != null, "mapa de oclusión de origen")
	h.ok(base.emission_enabled and base.emission_texture != null and base.emission_texture.get_width() == 4096,
		"máscara de emisión de ojos, boca y grietas")
	var emissive_mask := base.emission_texture
	v.set_flash(0.6, "#9ad8ff")
	h.ok(mesh.material_overlay != null and base.emission_texture == emissive_mask, "destello clásico conserva la máscara")
	v.set_flash(0.0, "#9ad8ff")
	h.ok(mesh.material_overlay == null, "limpia el destello clásico")
	var converter := Toon.Converter.new()
	h.tree.root.add_child(converter)
	converter.convert_tree(v)
	var mat := mesh.get_active_material(0) as ShaderMaterial
	h.ok(mat != null and mat.get_shader_parameter("use_tex") and mat.get_shader_parameter("tex") == base.albedo_texture,
		"el estilo anime usa el albedo de la piel")
	h.ok(mat.get_shader_parameter("use_nrm") and mat.get_shader_parameter("nrm_tex") == base.normal_texture,
		"el estilo anime usa las normales de la piel")
	h.ok(mat.get_shader_parameter("use_ao_tex") and mat.get_shader_parameter("ao_tex") == base.ao_texture,
		"el estilo anime usa la oclusión de la piel")
	h.ok(mat.get_shader_parameter("use_emission_tex") and mat.get_shader_parameter("emission_tex") == emissive_mask,
		"el estilo anime usa la máscara de emisión de Velkrath")
	h.ok(mesh.material_overlay == null, "sin capa de patrones")
	h.ok(mat.get_shader_parameter("use_orm") and mat.get_shader_parameter("orm_tex") == base.roughness_texture,
		"el estilo anime usa la rugosidad por zonas")
	var names := v.find_children("*", "MeshInstance3D", true, false).map(func(n): return String(n.name))
	h.ok(names.any(func(n): return "teeth" in n) and names.any(func(n): return "tongue" in n), "dientes y lengua como mallas aparte")
	var surf_names := []
	for i in mesh.mesh.get_surface_count():
		surf_names.append(String((mesh.mesh.surface_get_material(i) as Material).resource_name).to_lower())
	var wing := surf_names.find(surf_names.filter(func(n): return "wing" in n).front() if surf_names.any(func(n): return "wing" in n) else "")
	h.ok(wing >= 0, "membrana de las alas como superficie propia")
	if wing >= 0:
		h.ok(float((mesh.get_active_material(wing) as ShaderMaterial).get_shader_parameter("backlight_k")) > 0.0, "las alas dejan pasar la luz")
	var other := _dragon_body(h, "wyvern")
	converter.convert_tree(other)
	var other_mesh := other.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	var other_mat := other_mesh.get_active_material(0) as ShaderMaterial
	var other_flash: Variant = other_mat.get_shader_parameter("flash")
	var emission: Color = mat.get_shader_parameter("emission")
	v.set_flash(0.6, "#9ad8ff")
	converter.sync()
	h.ok(mat.get_shader_parameter("flash").b > 1.0, "destello anime de daño en toda la piel")
	h.eq(mat.get_shader_parameter("emission"), emission, "el destello respeta la emisión base")
	h.eq(other_mat.get_shader_parameter("flash"), other_flash, "el destello pertenece al jefe golpeado")
	v.set_flash(0.0, "#9ad8ff")
	converter.sync()
	h.eq(mat.get_shader_parameter("flash"), Color.BLACK, "limpia el destello sin perder la textura")
	h.eq(mat.get_shader_parameter("emission_tex"), emissive_mask, "la máscara sigue instalada")
	h.eq(mat.get_shader_parameter("tex"), base.albedo_texture, "el mapa sigue instalado")
	other.free()
	converter.free()


func _step(v: Node3D, o: Dictionary, speed: float) -> void:
	v.rotation.y = float(o.rot_y)
	v.position += Vector3(0.0, 0.0, speed * DT)
	v.position.y = float(o.y)
	v.anim(o, speed, 0.0, DT)


func _clip_delta(ap: AnimationPlayer, phase: float) -> float:
	return fposmod(ap.current_animation_position - phase, ap.current_animation_length)


func _movement(h, v: Node3D, o: Dictionary, s: Dictionary, sk: Skeleton3D) -> void:
	var ap: AnimationPlayer = s.ap
	var model: Node3D = s.model
	v.scale = Vector3.ONE * 1.2
	var sc := v.scale.x * model.scale.x
	o.rot_y = 0.0
	o.fh = 0.0
	_step(v, o, 0.0)
	h.eq(s.cur, "idle", "reposo en tierra")
	var toe := sk.find_bone("hind_l_toe")
	var walk := sc * Rig.WALK_SPEED * 1.1
	for i in 12:
		_step(v, o, walk)
	h.eq(s.cur, "walk", "andar")
	h.near(ap.get_playing_speed(), 1.1, 0.0001, "cadencia de marcha con vscale no unitario")
	var phase := ap.current_animation_position
	var foot := sk.global_transform * sk.get_bone_global_pose(toe).origin
	var drift := 0.0
	for i in 12:
		_step(v, o, walk)
		var point := sk.global_transform * sk.get_bone_global_pose(toe).origin
		drift = maxf(drift, point.distance_to(foot))
	h.near(_clip_delta(ap, phase), DT * 12 * 1.1, 0.001, "el reloj de marcha avanza por distancia")
	h.ok(drift < 0.05, "pata plantada durante la marcha")

	var run_speed := sc * Rig.RUN_SPEED * 0.9
	var old_foot := sk.get_bone_global_pose(toe).origin
	phase = ap.current_animation_position / ap.current_animation_length
	_step(v, o, run_speed)
	h.eq(s.cur, "run", "carrera")
	h.near(ap.current_animation_position / ap.current_animation_length,
		phase + DT * 0.9 / ap.current_animation_length, 0.001, "el cambio de marcha conserva la fase")
	h.ok(old_foot.distance_to(sk.get_bone_global_pose(toe).origin) < 0.05, "sin salto de la pata al cambiar de marcha")
	phase = ap.current_animation_position
	for i in 16:
		_step(v, o, run_speed)
	h.near(_clip_delta(ap, phase), DT * 16 * 0.9, 0.001, "el reloj de carrera avanza por distancia")
	for i in 16:
		_step(v, o, 0.0)
	h.eq(s.cur, "idle", "la carrera vuelve al reposo")

	# Cambio brusco de objetivo a través de -PI y PI.
	o.rot_y = 3.08
	for i in 210:
		_step(v, o, 0.0)
	var yaw := float(s.yaw)
	o.rot_y = -2.52
	_step(v, o, 0.0)
	h.eq(s.cur, "turn_l", "cruce angular por el camino corto")
	var first_turn := wrapf(float(s.yaw) - yaw, -PI, PI)
	h.ok(first_turn > 0.0 and first_turn <= Rig.TURN_IN_PLACE_MAX * DT + 0.001, "un cambio de objetivo no gira el cuerpo de golpe")
	var max_turn := first_turn
	for i in 85:
		yaw = float(s.yaw)
		_step(v, o, 0.0)
		max_turn = maxf(max_turn, absf(wrapf(float(s.yaw) - yaw, -PI, PI)))
	h.ok(max_turn <= Rig.TURN_IN_PLACE_MAX * DT + 0.001, "giro angular muestreado")
	h.near(wrapf(model.rotation.y + v.rotation.y - float(o.rot_y), -PI, PI), 0.0, 0.001, "el visual alcanza el rumbo del jefe")
	o.rot_y -= 0.6
	_step(v, o, 0.0)
	h.eq(s.cur, "turn_r", "giro contrario")
	h.near(ap.get_playing_speed(), absf(wrapf(float(s.yaw) - float(o.rot_y + 0.6), -PI, PI)) / (DT * Rig.TURN_SPEED),
		0.005, "cadencia del giro según el rumbo dibujado")

	var wing := sk.find_bone("wing_l_upper")
	var tail := sk.find_bone("tail_05")
	var prior := sk.get_bone_pose_rotation(wing)
	var flight_speed := sc * Rig.FLY_SPEED * 1.35
	var max_wing_step := 0.0
	var last_clip := String(s.cur)
	var states: Array[String] = []
	o.fh = 14.0
	for i in 110:
		o.y = lerpf(o.y, o.fh, DT * Flyers.climb(o))
		_step(v, o, flight_speed)
		if i == 15:
			h.ok(ap.get_playing_speed() <= 1.25, "el despegue no se acelera más de 1,25× (aleteo pesado)")
		var q := sk.get_bone_pose_rotation(wing)
		max_wing_step = maxf(max_wing_step, q.angle_to(prior))
		prior = q
		if s.cur != last_clip:
			last_clip = s.cur
			states.append(last_clip)
	h.eq(states, ["takeoff", "fly"], "el despegue termina en vuelo sin reiniciar")
	h.ok(max_wing_step < 0.35, "ala continua durante despegue y vuelo, salto máximo %.3f rad" % max_wing_step)
	h.ok(ap.get_playing_speed() >= 0.8 and ap.get_playing_speed() <= 1.2, "aleteo pesado entre 0,8× y 1,2× (flight_pose.gd): %.2f" % ap.get_playing_speed())
	h.near(v.rotation.x, 0.0, 0.0001, "sin segundo cabeceo de las poses genéricas")
	o.pose = 2
	var glide_speed := sc * Rig.GLIDE_SPEED * 1.1
	_step(v, o, glide_speed)
	h.eq(s.cur, "glide", "planeo en picado")
	h.ok(sk.get_bone_pose_rotation(wing).angle_to(prior) < 0.13, "el primer fotograma de planeo conserva el ala anterior")
	phase = ap.current_animation_position
	for i in 15:
		_step(v, o, glide_speed)
	h.ok(_clip_delta(ap, phase) >= DT * 15 * 0.8 - 0.001 and _clip_delta(ap, phase) <= DT * 15 * 1.2 + 0.001, "planeo a ritmo pesado")

	o.pose = 0
	o.fh = 0.0
	states.clear()
	last_clip = s.cur
	var prior_tail := sk.get_bone_pose_rotation(tail)
	var max_tail_step := 0.0
	for i in 150:
		o.y = lerpf(o.y, 0.0, DT * Flyers.climb(o))
		_step(v, o, 0.0)
		var q := sk.get_bone_pose_rotation(tail)
		max_tail_step = maxf(max_tail_step, q.angle_to(prior_tail))
		prior_tail = q
		if s.cur != last_clip:
			last_clip = s.cur
			states.append(last_clip)
	h.eq(states, ["fly", "land", "idle"], "el descenso se enlaza con un solo aterrizaje y reposo")
	h.ok(max_tail_step < 0.30, "cola continua durante el aterrizaje")
	h.near(model.position.y, 0.0, 0.01, "el modelo vuelve al plano de apoyo")
	print("Dragón a 60 Hz: deriva %.5f m, giro %.4f rad/paso, ala %.4f rad/paso, cola %.4f rad/paso." %
		[drift, max_turn, max_wing_step, max_tail_step])


func _attacks(h, w, v: Node3D, o: Dictionary, s: Dictionary, sk: Skeleton3D) -> void:
	var ap: AnimationPlayer = s.ap
	var glow: OmniLight3D = s.glow
	var target := {"pos": o.pos + Vector3(0, 0, 15)}
	o.atk = 0.0
	o.dcd = 4.0
	o.scd = 4.0
	o.y = 5.0
	Flyers.tick(w, o, target, 15.0, DT, 0.0, false)
	h.eq(o.pose, 1, "el evento real de volea publica la pose")
	h.eq(w.orbs.size(), 3, "la volea conserva los tres orbes de la IA")
	_step(v, o, 11.0)
	h.eq(s.cur, "breath", "la volea usa el aliento")
	h.eq(String(ap.assigned_animation), "air/breath", "la volea en vuelo mantiene el ciclo de las alas y patas")
	h.near(ap.current_animation_position, Rig.BREATH_FROM + DT, 0.001, "la volea empieza en el fotograma de fuego")
	h.ok(glow.visible, "el brillo del hocico comienza con el fuego")
	var jaw := sk.find_bone("jaw")
	var jaw0 := sk.get_bone_pose_rotation(jaw)
	var lit := 0
	var largest_jaw_motion := 0.0
	var lit_in_window := true
	for i in 60:
		_step(v, o, 11.0)
		largest_jaw_motion = maxf(largest_jaw_motion, sk.get_bone_pose_rotation(jaw).angle_to(jaw0))
		if glow.visible:
			lit += 1
			lit_in_window = lit_in_window and ap.current_animation_position <= Rig.BREATH_TO
	h.ok(lit_in_window, "brillo dentro de la ventana de fuego")
	h.ok(lit >= 33 and lit <= 35, "la ventana visible dura aproximadamente 0.58 s")
	h.ok(largest_jaw_motion > 0.2, "la mandíbula se abre durante el aliento")
	h.ok(not glow.visible, "el brillo se apaga al acabar la ventana")

	o.pose = 0
	o.st = "walk"
	_step(v, o, 11.0)
	o.st = "aim"
	o.pose = 1
	_step(v, o, 11.0)
	h.ok(s.cur != "breath", "el aviso de picado no se confunde con una volea")
	o.st = "dive"
	o.pose = 2
	_step(v, o, 11.0)
	h.eq(s.cur, "glide", "picado con alas extendidas")
	o.st = "walk"
	o.pose = 0
	o.atk = 1.5
	o.y = 0.0
	_step(v, o, 2.0)
	h.eq(s.cur, "tail_swipe", "el impacto de picado usa el coletazo")
	h.near(ap.current_animation_position, Rig.TAIL_FROM + DT, 0.001, "impacto dentro de la ventana del coletazo")
	o.st = "swoop"
	o.pose = 2
	o.y = 2.5
	_step(v, o, 30.0)
	h.eq(s.cur, "bite", "la pasada de garras usa el mordisco")
	for i in 52:
		_step(v, o, 14.0)
	o.st = "walk"
	o.pose = 0
	o.hp -= 20
	o.flash = 1.0
	_step(v, o, 14.0)
	h.eq(s.cur, "hit", "el daño activa la reacción")


func _death(h, v: Node3D, o: Dictionary, s: Dictionary) -> void:
	var ap: AnimationPlayer = s.ap
	var model: Node3D = s.model
	o.dead = 3.0
	o.hp = 0.0
	o.y = 6.0
	_step(v, o, 0.0)
	h.eq(s.cur, "death", "muerte animada")
	h.ok(Rig.death_visible(v), "el jefe queda visible durante la muerte")
	for i in 135:
		_step(v, o, 0.0)
	h.ok(not ap.is_playing() and not Rig.death_visible(v), "el jefe se oculta al terminar el clip")
	h.near(model.position.y * v.scale.y, -6.0, 0.001, "el cadáver cae a tierra")
	o.dead = 0.0
	o.hp = o.max
	o.y = 0.0
	o.flash = 0.0
	_step(v, o, 0.0)
	h.eq(s.cur, "idle", "el jefe reaparece en reposo")
	h.near(model.position.y, 0.0, 0.001, "la nueva aparición no hereda la caída")
