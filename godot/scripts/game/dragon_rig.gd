## Dragón Negro (Velkrath v5, ~/models/pipeline/dragon/v5): malla articulada y clips en el sitio. Antes era el cuerpo del
## Wyvern de Tormenta, que ahora lleva el wyvern gris (storm_wyvern_rig.gd). Al Dragón Negro le añade el chorro de
## fuego nuevo (assets/dragon_anim/flame_thrower.gd, solo aspecto: el daño sigue en dragon_fire.gd), el aliento
## sostenido mientras escupe (pose 3) y el rugido al enfurecerse.
extends RefCounted

const PATH := "res://assets/dragon_anim/dragon_anim_color.glb"
const TERRAIN := preload("res://scripts/world/terrain.gd")
const FP := preload("res://scripts/game/flight_pose.gd") # aleteo, cabeceo y alabeo del vuelo (común con el otro rig)
const Fire := preload("res://scripts/sim/dragon_fire.gd")
# La cadera (0.347 m en el GLB) queda en el centro de combate (1.6 m antes de vscale).
const MODEL_SCALE := 4.6
const GROUND_Y := 0.000233
const HOVER := 0.3471
const WALK_SPEED := 0.2864
const RUN_SPEED := 0.9893
const TURN_SPEED := TAU * 26.67 / 360.0
const TURN_IN_PLACE_MAX := TURN_SPEED * 2.6
const FLY_SPEED := 2.2
const GLIDE_SPEED := 2.6
const BREATH_FROM := 0.62
const BREATH_TO := 1.2
const BITE_FROM := 0.22
const TAIL_FROM := 0.42
const LOOPS := ["idle", "walk", "run", "turn_l", "turn_r", "fly", "glide"]
const ACTIONS := ["bite", "breath", "tail_swipe", "hit"]
const CLIPS := LOOPS + ["takeoff", "land"] + ACTIONS + ["death"]
const FLAME := "res://assets/dragon_anim/flame_thrower.gd"
const BELLY := "res://assets/dragon_anim/velkrath_belly_mask.png"
const MOUTH := Vector3(0.012, 0.475, 0.93) # boca en el espacio del esqueleto (flame/fire_reel.gd)
const HOLD_FROM := 0.80 # mientras escupe, el aliento va y viene entre estos tiempos (boca abierta 0.62-1.2)
const HOLD_TO := 1.10

static var _scene: PackedScene
static var _air_actions: AnimationLibrary
static var _quality_textures := {}
static var off := false # Permite comprobar la alternativa anterior.


static func build(cv: Node3D) -> Node3D:
	if off or (OS.has_feature("editor") and not FileAccess.file_exists(PATH)) or not ResourceLoader.exists(PATH):
		return null
	if _scene == null:
		_scene = load(PATH) as PackedScene
	if _scene == null:
		return null
	var rig := _scene.instantiate() as Node3D
	var ap := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	var sk := skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	if ap == null or sk == null or sk.find_bone("head") < 0 or not CLIPS.all(func(clip): return ap.has_animation(clip)):
		rig.free()
		return null
	var model := Node3D.new()
	model.name = "DragonAnim"
	model.scale = Vector3.ONE * MODEL_SCALE
	model.add_child(rig)
	# El GLB y la simulación miran hacia +Z.
	rig.position.y = GROUND_Y
	var meshes := rig.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var scales := source.duplicate() as StandardMaterial3D
			if source.resource_name.to_lower().contains("skin"):
				scales.albedo_texture = _painted_4k(scales.albedo_texture)
				scales.emission_texture = _painted_4k(scales.emission_texture)
			var toon := {"rim_k": 0.19, "spec_k": 0.15,
				"use_ao_tex": scales.ao_enabled, "ao_tex": scales.ao_texture}
			if scales.roughness_texture != null: # ORM: brillo duro por zonas (cuernos y garras brillan, escamas satinadas)
				toon.merge({"use_orm": true, "orm_tex": scales.roughness_texture, "spec_k": 0.32})
			var mname := source.resource_name.to_lower()
			if "wing" in mname: # membrana fina: deja pasar la luz por detrás
				toon.merge({"rim_k": 0.08, "spec_k": 0.1, "backlight_k": 0.55}, true)
			elif "mouth" in mname or "tongue" in mname:
				toon.merge({"rim_k": 0.0, "spec_k": 0.35}, true)
			elif "teeth" in mname:
				toon.merge({"rim_k": 0.1, "spec_k": 0.45}, true)
			scales.set_meta("toon", toon)
			mi.set_surface_override_material(surface, scales)
	var head := sk.find_bone("head")
	var mouth := BoneAttachment3D.new()
	mouth.name = "Hocico"
	mouth.bone_name = "head"
	sk.add_child(mouth)
	var glow := OmniLight3D.new()
	glow.position = sk.get_bone_global_rest(head).affine_inverse() * Vector3(0.016, 0.47, 0.968)
	glow.light_color = Color("#ff7b32")
	glow.omni_range = 0.8
	glow.visible = false
	mouth.add_child(glow)
	if _air_actions == null:
		_air_actions = _make_air_actions(ap)
	ap.add_animation_library("air", _air_actions)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	var layer = load("res://scripts/game/flight_layer.gd").new() # cola, cuello y alas con retardo (flight_layer.gd)
	layer.model = model
	layer.fly = ap.get_animation("fly")
	sk.add_child(layer)
	cv.set_meta("dragon_glb", {"ap": ap, "model": model, "glow": glow, "cur": "idle", "dead": false,
		"meshes": meshes, "flashing": false, "classic_flash": null,
		"death_height": 0.0, "death_start": 0.0, "death_time": 0.0, "pose": 0, "state": "",
		"hp": INF, "flash": 0.0, "airborne": false, "height": INF, "yaw": INF,
		"climb": 0.0, "gliding": false, "running": false, "proxy_dive": false, "pulse": -1.0, "layer": layer,
		"piv": (sk.get_bone_global_rest(sk.find_bone("hips")).origin.y + GROUND_Y) * MODEL_SCALE, "base_y": 0.0,
		"sk": sk, "head": head, "enr": false})
	if String(cv.get("kind")) == "dragon_negro" and ResourceLoader.exists(FLAME):
		# chorro de fuego nuevo; el cono de wild_fx.gd deja de dibujarse (sus chispas, luz y manchas siguen)
		var flame: Node3D = load(FLAME).new()
		flame.name = "Llamarada"
		cv.add_child(flame)
		flame.setup(Fire.RANGE * 0.85)
		if ResourceLoader.exists(BELLY):
			flame.chill_target(rig, load(BELLY))
		cv.get_meta("dragon_glb").flame = flame
		load("res://scripts/game/wild_fx.gd").glb_flame = true
	return model


## El GLB nuevo trae los mapas de piel a 2048²; se preparan a 4096² con mipmaps al importarlos.
static func _painted_4k(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var id := texture.get_instance_id()
	if _quality_textures.has(id):
		return _quality_textures[id]
	var image := texture.get_image()
	if image.get_width() != 4096 or image.get_height() != 4096:
		image.resize(4096, 4096, Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	var upgraded := ImageTexture.create_from_image(image)
	_quality_textures[id] = upgraded
	return upgraded


## Destello sobre la superficie entera; la emisión de ojos y garganta sigue activa.
static func set_flash(s: Dictionary, intensity: float, tint: String) -> void:
	var on := intensity > 0.0
	if not on and not s.flashing:
		return
	s.flashing = on
	var color := Color(tint) if on else Color.BLACK
	for node in s.meshes:
		var mi := node as MeshInstance3D
		var classic := false
		for i in mi.mesh.get_surface_count():
			var material := mi.get_active_material(i) as ShaderMaterial
			if material != null:
				material.set_shader_parameter("flash", color * intensity * 4.0 if on else Color.BLACK)
			else:
				classic = true
		if classic and on:
			if s.classic_flash == null:
				var overlay := StandardMaterial3D.new()
				overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				s.classic_flash = overlay
			s.classic_flash.albedo_color = Color(color, minf(intensity * 4.0, 1.0))
			mi.material_overlay = s.classic_flash
		else:
			mi.material_overlay = null


## Las acciones se hornearon en tierra. En vuelo el tronco ejecuta el ataque y
## las alas, patas y cola mantienen la postura de vuelo, salvo en el coletazo.
static func _make_air_actions(ap: AnimationPlayer) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var flight := ap.get_animation("fly")
	for clip in ACTIONS:
		var motion := ap.get_animation(clip).duplicate() as Animation
		for track in motion.get_track_count():
			var path := motion.track_get_path(track)
			var bone := String(path.get_subname(0)) if path.get_subname_count() > 0 else ""
			var air_tail: bool = bone.begins_with("tail_") and clip != "tail_swipe"
			if bone == "hips" and motion.track_get_type(track) == Animation.TYPE_POSITION_3D:
				# la cadera sube a la altura del vuelo (horneado en fly): en el aire el cuerpo ya no cae al atacar
				var src := flight.find_track(path, Animation.TYPE_POSITION_3D)
				if src >= 0:
					var lift := flight.position_track_interpolate(src, 0.0) - motion.position_track_interpolate(track, 0.0)
					for key in motion.track_get_key_count(track):
						motion.track_set_key_value(track, key, motion.track_get_key_value(track, key) + lift)
				continue
			if not (bone.begins_with("wing_") or bone.begins_with("front_") or bone.begins_with("hind_") or air_tail):
				continue
			var kind := motion.track_get_type(track)
			var source := flight.find_track(path, kind)
			if source < 0:
				continue
			for key in motion.track_get_key_count(track):
				var phase := fposmod(motion.track_get_key_time(track, key), flight.length)
				match kind:
					Animation.TYPE_POSITION_3D:
						motion.track_set_key_value(track, key, flight.position_track_interpolate(source, phase))
					Animation.TYPE_ROTATION_3D:
						motion.track_set_key_value(track, key, flight.rotation_track_interpolate(source, phase))
					Animation.TYPE_SCALE_3D:
						motion.track_set_key_value(track, key, flight.scale_track_interpolate(source, phase))
		lib.add_animation(clip, motion)
	return lib


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or from >= 0.0:
		# La zancada conserva la fase de apoyo de la pata trasera derecha.
		if from < 0.0 and s.cur in ["walk", "run"] and clip in ["walk", "run"]:
			from = fposmod(ap.current_animation_position / ap.current_animation_length, 1.0) * ap.get_animation(clip).length
		# acción aérea (lleva la altura del vuelo horneada, como fly) solo bien por encima del suelo: a punto de
		# posarse usa la de tierra, que al tocar el suelo no cambia (antes el cuerpo caía de golpe al aterrizar escupiendo)
		s["air_act"] = s.airborne and clip in ACTIONS and (float(s.get("h_now", 0.0)) > float(s.get("h_air", 0.0)) or float(s.climb) > 0.3)
		ap.play("air/" + clip if s.air_act else clip, blend)
		# la compensación de la altura horneada se funde con el mismo peso lineal que el clip (sin bache al cambiar)
		s["hv0"] = float(s.get("hv", 0.0))
		s["hv_t"] = 0.0
		s["hv_b"] = maxf(blend, 0.001)
		if from >= 0.0:
			ap.seek(from)
	s.cur = clip
	ap.speed_scale = speed


static func _height(cv: Node3D, o: Dictionary) -> float:
	if o.has("nb"):
		return maxf(0.0, cv.position.y - maxf(0.0, TERRAIN.ground(cv.position.x, cv.position.z)))
	return maxf(0.0, float(o.get("y", 0.0)))


static func death_visible(cv: Node3D) -> bool:
	var s: Dictionary = cv.get_meta("dragon_glb")
	return not s.dead or (s.ap as AnimationPlayer).is_playing()


static func _die(cv: Node3D, s: Dictionary, height: float, dt: float) -> void:
	var ap: AnimationPlayer = s.ap
	var model: Node3D = s.model
	if not s.dead:
		s.dead = true
		s.death_height = height
		s.death_start = model.position.y
		s.death_time = 0.0
		(s.glow as OmniLight3D).hide()
		if s.has("flame"):
			s.flame.firing = false
		_play(s, "death", 0.14, 1.0)
	s.death_time += dt
	ap.advance(dt)
	var fall := clampf(float(s.death_time) / 0.8, 0.0, 1.0)
	model.position.y = lerpf(float(s.death_start), -float(s.death_height) / cv.scale.y, fall * fall)
	var settle := exp(-8.0 * dt)
	model.position.x *= settle
	model.position.z *= settle
	model.rotation.x *= settle
	model.rotation.z *= settle


static func _locomotion(s: Dictionary, sp: float, sc: float, turn: float, diving: bool) -> void:
	if s.airborne:
		# Aleteo pesado: bate para subir o ganar velocidad y planea entre tandas; cambia de clip en la fase en que las
		# alas coinciden y con fundido (flight_pose.gd). Tras una acción aérea retoma el ciclo donde lo dejó flight_layer.
		var wv: Array = FP.wings(s, s.ap, sp, sc, FLY_SPEED, float(s.climb), diving, float(s.get("dt", 0.0)))
		var from: float = wv[2]
		if wv[0] == "fly" and s.cur in ACTIONS:
			from = float((s.layer as Object).get("_wing_t"))
		_play(s, wv[0], FP.XF, wv[1], from)
	elif sp > (0.085 if s.cur in ["walk", "run"] else 0.14):
		var change := (WALK_SPEED + RUN_SPEED) * 0.5
		s.running = sp / sc > change * (0.89 if s.running else 1.11)
		var speed := RUN_SPEED if s.running else WALK_SPEED
		_play(s, "run" if s.running else "walk", 0.19, sp / (speed * sc))
	elif absf(turn) > (0.10 if s.cur in ["turn_l", "turn_r"] else 0.19):
		_play(s, "turn_l" if turn > 0 else "turn_r", 0.19, absf(turn) / TURN_SPEED)
	else:
		_play(s, "idle", 0.20, 1.0)


static func _takeoff_speed(phase: float, climb: float) -> float:
	# El empuje se adelanta si la IA gana altura rápidamente. El enlace a fly vuelve a 1×.
	return 1.0 + 0.22 * smoothstep(0.35, 6.0, climb) * (1.0 - smoothstep(0.35, 0.68, phase)) # como mucho 1,22×: pesado


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float) -> void:
	var s: Dictionary = cv.get_meta("dragon_glb")
	var ap: AnimationPlayer = s.ap
	var model: Node3D = s.model
	var height := _height(cv, o)
	var hp := float(o.get("hp", 1.0))
	if o.get("dead", false) or hp <= 0.0:
		_die(cv, s, height, dt)
		return
	if s.dead:
		height = 0.0 # La simulación puede conservar la altura del último vuelo al reaparecer.
		s.merge({"dead": false, "airborne": false, "height": INF, "yaw": INF, "hp": INF,
			"flash": 0.0, "climb": 0.0, "pose": 0, "state": "", "gliding": false, "running": false,
			"proxy_dive": false, "wb": {}, "wy0": null, "base_y": 0.0, "pitch": 0.0, "pitch_v": 0.0, "bank": 0.0, "bank_v": 0.0}, true)
		model.position.y = 0.0
		model.rotation = Vector3.ZERO
		_play(s, "idle", 0.0, 1.0)

	var pose := int(o.get("pose", 0))
	var state := String(o.get("st", ""))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or hp < float(s.hp) and s.hp != INF
	var prev_height := float(s.height)
	var target_yaw := cv.rotation.y
	var prev_yaw := target_yaw if s.yaw == INF else float(s.yaw)
	var max_turn := TURN_IN_PLACE_MAX if height < 0.32 and sp < 0.14 else 5.0
	var yaw_step := clampf(wrapf(target_yaw - prev_yaw, -PI, PI) * (1.0 - exp(-10.0 * dt)),
		-max_turn * dt, max_turn * dt)
	s.yaw = wrapf(prev_yaw + yaw_step, -PI, PI)
	model.rotation.y = wrapf(float(s.yaw) - target_yaw, -PI, PI)
	var turn := yaw_step / dt if dt > 0.0 else 0.0
	s["h_now"] = height
	s["h_air"] = HOVER * MODEL_SCALE * absf(cv.scale.y) # altura del vuelo horneado en metros
	FP.climb(s, cv.position.y, dt) # subida en el mundo, no sobre el suelo (los baches del terreno la hacían saltar)
	s["dt"] = dt

	var sc := maxf(0.01, absf(cv.scale.x) * MODEL_SCALE)
	var was_airborne: bool = s.airborne
	var proxy := o.has("nb")
	var wants_ground := float(o.get("fh", height)) < 0.35 or (
		proxy and pose != 2 and float(s.climb) < -0.7 and height < sc * 0.63)
	s.airborne = height > (0.32 if was_airborne else 0.52)
	if prev_height != INF and height >= 0.03 and height > prev_height and not wants_ground:
		s.airborne = true # subiendo: sigue en el aire aunque aún esté bajo el umbral (antes alternaba land/fly cada fotograma)
	var fresh_pose: bool = pose != int(s.pose)
	if proxy and fresh_pose and pose == 2:
		s.proxy_dive = s.pose == 1
	var breath := fresh_pose and (pose == 3 or (pose == 1 and state != "aim"))
	var bite: bool = (state == "swoop" and s.state != "swoop") or (proxy and fresh_pose and pose == 2 and not s.proxy_dive)
	var tail: bool = (s.state == "dive" and state == "walk" and float(o.get("atk", 0.0)) > 1.4) or (
		proxy and fresh_pose and pose == 0 and s.pose == 2 and s.proxy_dive and height < 3.5)
	var action: bool = ap.is_playing() and s.cur in ACTIONS
	if action and s.airborne and not s.get("air_act", false) and float(s.climb) > 0.5 and height > 0.5:
		action = false # una acción de tierra mientras ya sube: se deja para despegar (el cuerpo subía en postura de tierra)
	var land_soon := wants_ground and float(s.climb) < -0.5 and height < sc * 0.63
	var negro: bool = s.has("flame")
	var mx := float(o.get("max", 0.0))
	var enraged: bool = mx > 0.0 and hp < mx * 0.5
	if negro and breath and pose == 1:
		# Dragón Negro: toma aire durante el aviso (1.3 s) y se queda con la boca a punto de abrirse
		_play(s, "breath", 0.2 if s.airborne else 0.12, 0.5, 0.0)
	elif breath:
		# La volea ya sale en este tick; el fuego del clip empieza a los 0.62 s.
		_play(s, "breath", 0.2 if s.airborne else 0.08, 1.0, BREATH_FROM)
	elif negro and enraged and not s.enr and not s.airborne and not action and ap.has_animation("roar"):
		_play(s, "roar", 0.15, 1.0, 0.0) # ruge al quedar a media vida
	elif tail:
		_play(s, "tail_swipe", 0.2 if s.airborne else 0.08, 1.0, TAIL_FROM)
	elif bite:
		_play(s, "bite", 0.2 if s.airborne else 0.10, 1.0, BITE_FROM)
	elif hit and not action and not s.cur in ["takeoff", "land", "roar"]:
		_play(s, "hit", 0.2 if s.airborne else 0.09, 1.0)
	elif s.cur == "land" and (ap.is_playing() or (s.airborne and wants_ground)):
		if not wants_ground and float(s.climb) > 0.7:
			_locomotion(s, sp, sc, turn, pose == 2)
		elif ap.is_playing() and s.airborne:
			# el aterrizaje toca el suelo cuando lo toca la simulación: ritmo según el tiempo que le falta
			var left := ap.get_animation("land").length - ap.current_animation_position
			ap.speed_scale = clampf(left / maxf(height / maxf(-float(s.climb), 0.4), 0.05), 0.6, 1.2)
	elif s.cur == "takeoff" and ap.is_playing():
		if not s.airborne and wants_ground:
			_locomotion(s, sp, sc, turn, false)
		else:
			ap.speed_scale = _takeoff_speed(ap.current_animation_position, float(s.climb))
	elif (not action and not (s.cur == "roar" and ap.is_playing())) or (proxy and fresh_pose and pose == 2 and s.proxy_dive):
		if s.cur != "land" and (was_airborne and not s.airborne or s.airborne and land_soon):
			_play(s, "land", 0.25, 1.0)
		elif prev_height != INF and s.airborne and (not was_airborne or (s.cur in ACTIONS and not s.get("air_act", false)
				and height < float(s.h_air))): # sube tras una acción de tierra: despega, no salta al ciclo de vuelo
			_play(s, "takeoff", 0.22, _takeoff_speed(0.0, float(s.climb)))
		else:
			_locomotion(s, sp, sc, turn, pose == 2)

	if negro:
		s.enr = enraged
	ap.advance(dt)
	if negro and s.cur == "breath" and ap.is_playing():
		if pose == 1 and ap.current_animation_position > BREATH_FROM - 0.04:
			ap.seek(BREATH_FROM - 0.04, true)
		elif pose == 3 and ap.current_animation_position > HOLD_TO:
			ap.speed_scale = -absf(ap.speed_scale) # sostiene el aliento yendo y viniendo (el salto atrás daba un tirón)
		elif pose == 3 and ap.current_animation_position < HOLD_FROM and ap.speed_scale < 0.0:
			ap.speed_scale = absf(ap.speed_scale)
		elif pose != 3 and ap.speed_scale < 0.0:
			ap.speed_scale = absf(ap.speed_scale)
	var phase := ap.current_animation_position if ap.is_playing() else 0.0
	if not ap.is_playing() and s.cur in ["land", "takeoff"]:
		phase = ap.get_animation(s.cur).length # acabado: se queda en su último fotograma (antes volvía a 0 y la altura saltaba)
	var hover := HOVER if s.cur in ["fly", "glide"] or (s.get("air_act", false) and s.cur in ACTIONS) else 0.0
	if s.cur in ["takeoff", "land"]:
		# la elevación que lleva horneada el clip en este instante, leída de su cadera (flight_pose.gd baked_lift)
		var lf := FP.baked_lift(ap, s.cur, phase)
		if lf < 0.0:
			lf = smoothstep(0.48, 1.07, phase) if s.cur == "takeoff" else 1.0 - smoothstep(0.0, 0.52, phase)
		hover = HOVER * lf
	# Compensa la elevación horneada, limitada por la altura real cerca del suelo.
	s["hv_t"] = float(s.get("hv_t", 1.0)) + dt * absf(ap.speed_scale) # el fundido del clip corre a su ritmo
	hover = lerpf(float(s.get("hv0", hover)), hover, clampf(float(s.hv_t) / float(s.get("hv_b", 0.001)), 0.0, 1.0))
	s["hv"] = hover
	# el tope por la altura real cerca del suelo, suavizado: a ras del suelo copiaba cada bache del terreno
	var hc := maxf(0.0, height - 0.02) / cv.scale.y
	s["hc"] = hc if not s.has("hc") else lerpf(float(s.hc), hc, 1.0 - exp(-10.0 * dt))
	var offset := -minf(hover * MODEL_SCALE, float(s.hc))
	s.base_y = offset
	var free_flight: bool = s.airborne and s.cur not in ["takeoff", "land"]
	# al posarse levanta el morro y frena con las alas; al despegar, un poco hacia arriba
	var flare := 0.0
	if s.cur == "land" and ap.is_playing():
		flare = 0.24 * (1.0 - smoothstep(0.55, 1.0, phase))
	elif s.cur == "takeoff" and ap.is_playing() and s.airborne:
		flare = 0.12 * smoothstep(0.3, 0.7, phase)
	FP.attitude(s, model, float(s.base_y), float(s.piv), sp, turn, float(s.climb), pose, state, free_flight, flare, dt)
	# las acciones aéreas (aliento, mordisco, golpe) congelan alas, patas y cola: siguen con el ciclo de vuelo
	(s.layer as SkeletonModifier3D).drive_wings(s.airborne and s.cur in ACTIONS, clampf(float(s.get("fr", 1.0)), 0.8, 1.3), dt,
		ap.current_animation_position if s.cur == "fly" else -1.0, s.cur == "tail_swipe")
	(s.layer as SkeletonModifier3D).drive(free_flight, turn, float(s.climb), sp, model.rotation.x, model.rotation.z, dt)

	var glow: OmniLight3D = s.glow
	glow.visible = s.cur == "breath" and phase >= BREATH_FROM and phase <= BREATH_TO
	_pulse(s, phase)
	glow.light_energy = (2.6 + 0.6 * sin(phase * 53.0)) if glow.visible else 0.0
	if negro:
		_flame(cv, s, o, pose == 3 and s.cur == "breath")
	s.pose = pose
	s.state = state
	s.hp = hp
	s.flash = flash
	s.height = height


## Las grietas de lava laten despacio y se encienden con el aliento de fuego.
static func _pulse(s: Dictionary, phase: float) -> void:
	var k := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.0021)
	if s.cur == "breath":
		var charge := smoothstep(0.25, BREATH_FROM, phase) * (1.0 - smoothstep(BREATH_TO, BREATH_TO + 0.3, phase))
		k += charge * (2.2 + 0.4 * sin(phase * 41.0))
	k = snappedf(k, 0.03)
	if is_equal_approx(k, float(s["pulse"])):
		return
	s["pulse"] = k
	for node in s.meshes:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is ShaderMaterial:
				if m.get_shader_parameter("use_emission_tex"):
					m.set_shader_parameter("emission_energy", k)
			elif m is StandardMaterial3D and m.emission_enabled and m.emission_texture != null:
				m.emission_energy_multiplier = k


## Chorro de fuego del Dragón Negro: sale de la boca del modelo y apunta al suelo donde quema la simulación
## (o.br.a en el anfitrión; en los invitados, el mismo punto de dragon_fire.gd delante y abajo).
static func _flame(cv: Node3D, s: Dictionary, o: Dictionary, on: bool) -> void:
	var flame: Node3D = s.flame
	flame.firing = on and cv.is_inside_tree()
	if not flame.firing:
		flame.hit(null)
		return
	var sk: Skeleton3D = s.sk
	var b: int = s.head
	var pose := sk.global_transform * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse()
	var m := pose * MOUTH
	var br = o.get("br")
	var aim: Vector3
	if br is Dictionary and br.get("on", false) and br.get("a") is Vector3:
		aim = br.a
	else:
		aim = Fire.ground_aim(o, float(o.get("rot_y", cv.rotation.y)), 14.0 + float(o.get("vscale", 1.0)) * Fire.MOUTH_Z)
	var dir := aim - m
	if dir.length() < 0.5:
		dir = pose.basis * Vector3(0, -0.23, 1)
	flame.aim(m, dir.normalized())
	flame.hit(aim if m.distance_to(aim) < Fire.RANGE + 4.0 else null)
