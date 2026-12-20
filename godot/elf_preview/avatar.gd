extends Node3D
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Cloth := preload("res://elf_preview/argentum.gd")
const Nature := preload("res://elf_preview/naturaleza.gd")
const LOOPS := ["Idle_Vestido", "mujer_andar_fem", "mujer_andar_normal", "mujer_correr_fem", "mujer_correr_normal", "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Jump_Loop", "mujer_lado_der_andar", "mujer_lado_izq_andar", "esp1_atras"]
# Velocity is sampled after terrain/prop collision. Clip rates are expressed in
# metres/second at playback 1×; the controller never infers gait from key presses.
const PACE := {
	"ArmorStudio_Sprint": 4.35,
	"mujer_andar_fem": 1.088, "mujer_andar_normal": 1.49,
	"mujer_correr_fem": 2.34, "mujer_correr_normal": 3.70,
	"mujer_lado_der_andar": 2.06, "mujer_lado_izq_andar": 2.06,
	"esp1_atras": 1.206, "Crouch_Fwd_Loop": 0.81,
}
# Phase of the left foot furthest ahead on each native in-place clip.
# Carry that timing, not raw normalized clip time, across gait switches.
const LEFT_FOOT_PHASE := {
	"ArmorStudio_Sprint": .84722222,
	"mujer_andar_fem": .100, "mujer_andar_normal": .208,
	"mujer_correr_fem": .762, "mujer_correr_normal": .267,
	"mujer_lado_der_andar": .412, "mujer_lado_izq_andar": .283,
	"esp1_atras": .738, "Crouch_Fwd_Loop": .133,
}
# Captured toe/heel positions sampled at 240 instants per native cycle.
# Start near a supported foot and close to the quiet pose, not at arbitrary t=0.
const ENTRY_FOOT_PHASE := {
	"ArmorStudio_Sprint": .042,
	"mujer_andar_fem": .363, "mujer_andar_normal": .35,
	"mujer_correr_fem": .087, "mujer_correr_normal": .154,
	"mujer_lado_der_andar": .625, "mujer_lado_izq_andar": .15,
	"esp1_atras": .971, "Crouch_Fwd_Loop": .25,
}
const STATE_ENTER := 0.19
const STATE_LEAVE := 0.12
var locomotion_velocity := Vector2.ZERO # x / z, actual ground displacement
var locomotion_speed := 0.0
var gait_rate := 1.0
var frame_speed := 0.0
var _last_world := Vector3.ZERO
var _tracked := false
var _moving := false
var _run_active := false
var _direction := 0 # 0 forward, 1 right, -1 left, 2 reverse
var _view_yaw := 0.0
var _air := false
var _air_age := 0.0
var _land_left := 0.0
var _takeoff := false
const ONESHOTS := ["Jump_Start","Jump_Land"]
var raiz: Node3D
var ap: AnimationPlayer
var panel: PanelContainer
var fx: Node3D
var retrato: Node
var selected := true
var fem := true # conserva el andar femenino que pidió Flint
var armored_ground_motion := false
var armored_idle_walk_phases:Dictionary={}
var armored_idle_skirt:Dictionary={}
var run_fem := false # carrera normal: zancada nativa más rápida, sin acelerar el clip
var look := 1
var menu_open := false
var previous_pin := false
var casting := 0.0
var loaded := false
var sleep_blend := 0.0
const SLEEP_CLIP := "Loma_Dormir"
const SIT_CLIP := "Loma_Sentada"
const SIT_THIGH := -1.45 # rad: muslo hacia delante
const SIT_SHIN := 1.3
const SIT_DROP := 1.0
var sit_drop := 0.0 # m que baja el cuerpo entero al sentarse (los pies siguen en el suelo bajo el banco)

func load_avatar() -> void:
	raiz = preload("res://elf_preview/packed_assets.gd").scene("res://elf_preview/argentum_xxx.glb")
	if raiz == null: return
	add_child(raiz)
	var sk := raiz.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var sk_path := raiz.get_path_to(sk)
	ap = AnimationPlayer.new()
	raiz.add_child(ap)
	ap.root_node = NodePath("..")
	var lib := AnimationLibrary.new()
	ap.add_animation_library("",lib)
	var source := preload("res://elf_preview/packed_assets.gd").scene("res://elf_preview/motion.glb")
	if source == null: return
	var orig := source.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	for n in LOOPS + ONESHOTS + ["mujer_idle"]:
		if n == "Idle_Vestido": continue
		# Godot's packaged scene import marks looping clips and strips the suffix.
		var source_clip: String = n if orig.has_animation(n) else n.trim_suffix("_Loop")
		if not orig.has_animation(source_clip): continue
		var anim := orig.get_animation(source_clip).duplicate() as Animation
		anim.loop_mode = Animation.LOOP_NONE if n in ONESHOTS else Animation.LOOP_LINEAR
		for i in range(anim.get_track_count()-1,-1,-1):
			var track := anim.track_get_path(i)
			if track.get_subname_count() != 1 or sk.find_bone(track.get_subname(0)) < 0:
				anim.remove_track(i)
				continue
			anim.track_set_path(i,NodePath(str(sk_path)+":"+str(track.get_subname(0))))
		lib.add_animation(n,anim)
	source.free()
	_idle_vestido()
	_enderezar_cabeza()
	_make_sleep_clip(sk)
	_make_sit_clip(sk)
	if not ap.has_animation("Idle_Vestido"): return
	Nature.add_cast(ap,sk)
	var bounds := AABB()
	var first := true
	for m: MeshInstance3D in raiz.find_children("*","MeshInstance3D",true,false):
		var a: AABB = global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		bounds = a if first else bounds.merge(a)
		first=false
	if bounds.size.y < 1.0 or bounds.size.y > 3.0:
		raiz.scale = Vector3.ONE * (1.75 / maxf(.001,bounds.size.y))
	raiz.position.y -= bounds.position.y * raiz.scale.y
	retrato = preload("res://elf_preview/cara.gd").new()
	add_child(retrato)
	retrato.preparar(raiz)
	Cloth.aplicar(raiz)
	var fit := preload("res://elf_preview/contacto_piernas.gd").new()
	add_child(fit)
	fit.preparar(raiz, self)
	preload("res://elf_preview/joyas.gd").colocar(raiz)
	preload("res://elf_preview/ropa_fisica.gd").new().montar(raiz)
	set_look(look)
	fx = Nature.new()
	add_child(fx)
	fx.ready_for(raiz)
	for geo in find_children("*","GeometryInstance3D",true,false): geo.set_meta("no_toon",true)
	ap.play("Idle_Vestido")
	loaded=true
	print("PLANTA_ELF_PLAYER_READY bounds=",bounds," clips=",ap.get_animation_list())

func set_look(index: int) -> void:
	look=index
	if raiz != null:
		Cloth.estilo(raiz,look)
		Cloth.capa_exterior(raiz,look,true)

func gait_name(running: bool) -> String:
	if running and armored_ground_motion: return "ArmorStudio_Sprint"
	if running:
		return "mujer_correr_fem" if run_fem else "mujer_correr_normal"
	return "mujer_andar_fem" if fem else "mujer_andar_normal"

func standing_clip()->String:
	if not armored_ground_motion:return "Idle_Vestido"
	return "ArmorStudio_Idle" if fem else "ArmorStudio_IdleNormal"

func ground_pace(running: bool) -> float:
	return float(PACE[gait_name(running)])

func tick(hero: Node3D, p, keys: Dictionary, dt: float) -> void:
	selected = ElfSkin.choice() == "elfa" # se elige en el menú «Personajes» / Opciones (y con F10)
	var ok: bool = loaded and selected and p.cam != "1p" and p.mount == null and not p.swim and not p.fly and p.dead <= 0 and p.cap == ""
	hero.visible = not ok
	visible = ok
	if not ok:
		_tracked = false
		if fx != null: fx.power_on=false
		return
	global_transform = hero.global_transform
	var rest:=String(p.get_meta("loma_rest",""))
	var sleeping := rest == "bed"
	if not rest.is_empty():
		_tracked = false
		ap.speed_scale = 1.0
	sleep_blend = move_toward(sleep_blend, 1.0 if sleeping else 0.0, dt * 4.0)
	retrato.sleep_closed = sleep_blend
	if sleeping:
		# The bed interaction supplies a measured mattress anchor, not a standing floor.
		global_transform.basis = hero.global_transform.basis * Basis(Vector3.RIGHT, -PI * .5).scaled_local(Vector3(1., .94, 1.))
		if ap.current_animation != SLEEP_CLIP: ap.play(SLEEP_CLIP, .18)
		return
	if rest == "bench":
		# Sentada de verdad: cadera a la altura de las rodillas, muslos horizontales, espalda recta y manos en el regazo.
		if ap.has_animation(SIT_CLIP):
			if ap.current_animation != SIT_CLIP: ap.play(SIT_CLIP, .25)
			global_position.y -= sit_drop
		elif ap.current_animation != "Crouch_Idle_Loop": ap.play("Crouch_Idle_Loop", .12)
		return

	_update_movement(hero, p, keys, dt)
	if casting > 0.0:
		ap.speed_scale = 1.0
		casting = maxf(casting - dt, 0.0)
		return

	var grounded: bool = p.on_ground
	if not grounded:
		if not _air:
			_air_age = 0.0
			_takeoff = p.vel.y > 1.05
		_air_age += dt
		_land_left = 0.0
	elif _air:
		_land_left = 0.11 if p.land_t < 0.05 else clampf(p.land_t + 0.06, 0.15, 0.25)
	_air = not grounded
	var clip := standing_clip()
	if not grounded:
		clip = "Jump_Start" if _takeoff and _air_age < 0.19 else "Jump_Loop"
	elif _land_left > 0.0:
		_land_left = maxf(0.0, _land_left - dt)
		clip = "Jump_Land"
	elif p.sneak:
		clip = "Crouch_Fwd_Loop" if _moving else "Crouch_Idle_Loop"
	elif _moving:
		match _direction:
			1: clip = "mujer_lado_der_andar"
			-1: clip = "mujer_lado_izq_andar"
			2: clip = "esp1_atras"
			_: clip = gait_name(_run_active)

	var pace := float(PACE.get(clip, 0.0))
	if pace > 0.0:
		var measured := locomotion_speed if not armored_ground_motion else frame_speed
		var intended := clampf(measured / pace, .0 if armored_ground_motion else .14, 1.0)
		# Never take full-length rapid steps while the body rotates in place.
		# Directional clips already move sideways/backwards and keep their rate.
		if not armored_ground_motion and _direction == 0 and locomotion_velocity.length_squared() > 0.017:
			var misalign := absf(wrapf(atan2(locomotion_velocity.x, locomotion_velocity.y) - _view_yaw, -PI, PI))
			intended *= lerpf(1.0, 0.64, smoothstep(0.45, 1.28, misalign))
		var tempo_follow := 18.0 if intended < gait_rate else 12.0
		if armored_ground_motion or not PACE.has(String(ap.current_animation)):
			gait_rate = intended
		else:
			gait_rate = lerpf(gait_rate, intended, 1.0-exp(-dt*tempo_follow))
		ap.speed_scale = minf(1.0, gait_rate)
	else:
		gait_rate = lerpf(gait_rate, 1.0, 1.0-exp(-dt*12.0))
		ap.speed_scale = 1.0
	if not ap.has_animation(clip):
		clip = "mujer_andar_fem" if pace > 0.0 else "Idle_Vestido"
	if ap.current_animation != clip and ap.has_animation(clip):
		# Preserve gait phase while switching walk/run or a direction instead
		# of snapping the same foot forward again every time.
		var old := String(ap.current_animation)
		var carry := PACE.has(old) and PACE.has(clip)
		var phase := fposmod(ap.current_animation_position / maxf(ap.current_animation_length, .001), 1.0) if carry else 0.0
		var duration := .15 if carry else (.09 if not grounded or clip == "Jump_Land" else .145)
		if armored_ground_motion and grounded and _land_left <= 0.0:
			duration = .12 if carry else (.10 if pace > 0.0 else .13)
		ap.play(clip, duration)
		if carry:
			phase = fposmod(phase - float(LEFT_FOOT_PHASE.get(old, 0.0)) + float(LEFT_FOOT_PHASE.get(clip, 0.0)), 1.0)
			ap.seek(phase * ap.get_animation(clip).length, false)
		elif armored_ground_motion and armored_idle_walk_phases.has(clip) and old==standing_clip():
			ap.seek(float(armored_idle_walk_phases[clip]) * ap.get_animation(clip).length, false)
		elif ENTRY_FOOT_PHASE.has(clip):
			ap.seek(float(ENTRY_FOOT_PHASE[clip]) * ap.get_animation(clip).length, false)

func _update_movement(hero: Node3D, p, keys: Dictionary, dt: float) -> void:
	var here: Vector3 = p.pos
	var body_yaw: float = hero.global_rotation.y
	var consumed := clampf(dt, .001, .075)
	if not _tracked:
		_last_world = here
		_view_yaw = body_yaw
		locomotion_velocity = Vector2.ZERO
		locomotion_speed = 0.0
		_moving = false
		_run_active = false
		_direction = 0
		_air = not p.on_ground
		_air_age = 0.0
		_land_left = 0.0
		_takeoff = p.vel.y > 1.05
		_tracked = true
	var move := Vector2(here.x - _last_world.x, here.z - _last_world.z)
	_last_world = here
	# Large teleports/camera cuts don't turn into one frame of ultra-sprinting.
	if move.length() > maxf(.36, consumed*8.5):
		locomotion_velocity = Vector2.ZERO
		locomotion_speed = 0.0
		_view_yaw = body_yaw
		move = Vector2.ZERO
	var raw := move / consumed
	var fw := float(keys.get("fw",0.0))
	var st := float(keys.get("st",0.0))
	var requested := Vector2(sin(float(p.yaw))*fw-cos(float(p.yaw))*st, cos(float(p.yaw))*fw+sin(float(p.yaw))*st)
	var has_intent := requested.length_squared() > .02
	var raw_speed := raw.length()
	frame_speed = raw_speed
	var quick := 1.0 - exp(-consumed * (26.0 if raw_speed<locomotion_speed else 18.0))
	var was_moving := _moving
	locomotion_velocity = locomotion_velocity.lerp(raw, quick)
	# If collision/release physically stopped her, don't finish a stride in place.
	if p.on_ground and raw_speed < (.020 if has_intent else .044):
		locomotion_speed = move_toward(locomotion_speed, 0.0, consumed*45.0)
	else:
		locomotion_speed = lerpf(locomotion_speed, raw_speed, quick)
	_moving = locomotion_speed >= (STATE_LEAVE if was_moving else minf(STATE_ENTER,.105) if has_intent and p.on_ground else STATE_ENTER)
	var wants_run: bool = bool(keys.get("run",false)) and not p.fr_tired and not p.sneak
	var walk_reference := ground_pace(false)
	_run_active = _moving and (
		(wants_run and locomotion_speed > (walk_reference + (.03 if _run_active else .33))) or
		(not wants_run and _run_active and locomotion_speed > walk_reference + .48)
		)
	var locked: bool = p.face_t > 0.0 or bool(keys.get("guard",false)) or casting > 0.0
	var goal := _view_yaw
	if locked:
		goal = body_yaw
	elif p.on_ground and has_intent and (raw_speed > .07 or _moving):
		var wanted := atan2(requested.x, requested.y)
		goal = wanted
		if locomotion_velocity.length_squared() > .0225:
			var moving_yaw := atan2(locomotion_velocity.x, locomotion_velocity.y)
			var corner := absf(wrapf(wanted-moving_yaw, -PI, PI))
			# Anticipate the new heading only through a deliberate sharp turn.
			goal = lerp_angle(moving_yaw, wanted, .68*smoothstep(.57, 1.78, corner))
	elif _moving and p.on_ground and locomotion_velocity.length_squared() > .0196:
		goal = atan2(locomotion_velocity.x, locomotion_velocity.y)
	elif not p.on_ground and locomotion_velocity.length_squared() > .085:
		goal = atan2(locomotion_velocity.x, locomotion_velocity.y)
	# Slew-limited, damped visual facing, independent of the camera.
	var delta := wrapf(goal - _view_yaw, -PI, PI)
	var slew := 7.6 if not p.on_ground else (10.3 if _run_active else 8.5)
	_view_yaw += clampf(delta*(1.0-exp(-consumed*15.0)), -slew*consumed, slew*consumed)
	if armored_ground_motion and p.on_ground:
		_view_yaw = body_yaw
	var body := global_transform
	var scale0 := body.basis.get_scale()
	body.basis = Basis(Vector3.UP, _view_yaw).scaled_local(scale0)
	global_transform = body
	var goal_dir := 0
	if locked and _moving and not p.sneak and locomotion_velocity.length_squared() > .017:
		var heading := wrapf(atan2(locomotion_velocity.x, locomotion_velocity.y)-_view_yaw,-PI,PI)
		var angle := absf(heading)
		if angle > (2.12 if _direction == 2 else 2.44): goal_dir = 2
		elif angle > (.54 if abs(_direction)==1 else .78): goal_dir = 1 if heading < 0.0 else -1
	_direction = goal_dir

func cast() -> void:
	if not visible or not loaded or casting > 0.0 or not ap.has_animation("Poder_Naturaleza"): return
	ap.speed_scale = 1.0
	ap.play("Poder_Naturaleza",0.18)
	casting=ap.get_animation("Poder_Naturaleza").length
	fx.cast()
	_set_power(true)

func toggle_power() -> void:
	if fx != null: _set_power(not fx.power_on)

func _set_power(on: bool) -> void:
	fx.power_on=on
	if retrato != null:
		for eye in retrato.eyes:
			(eye[1] as ShaderMaterial).set_shader_parameter("emerald_power",1.0 if on else 0.0)

func build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer=25
	add_child(layer)
	panel=PanelContainer.new()
	layer.add_child(panel)
	panel.position=Vector2(24,92)
	panel.custom_minimum_size=Vector2(300,0)
	var style := StyleBoxFlat.new()
	style.bg_color=Color("#101e1bee")
	style.border_color=Color("#a1b99d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left=20
	style.content_margin_right=20
	style.content_margin_top=16
	style.content_margin_bottom=16
	panel.add_theme_stylebox_override("panel",style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	panel.add_child(box)
	var title := Label.new()
	title.text="EL ATUENDO DE LA ELFA"
	title.add_theme_color_override("font_color",Color("#dce4ad"))
	title.add_theme_font_size_override("font_size",19)
	box.add_child(title)
	var avatar := CheckButton.new()
	avatar.text="Jugar como la elfa"
	avatar.button_pressed=selected
	avatar.toggled.connect(func(on: bool): ElfSkin.set_choice("elfa" if on else "", DisplayServer.get_name() != "headless"); selected=on)
	box.add_child(avatar)
	var dress := OptionButton.new()
	for item in ["Pearl & Sage","Ivory & Forest","Deep Forest"]: dress.add_item(item)
	dress.select(look)
	dress.item_selected.connect(set_look)
	box.add_child(dress)
	var step := OptionButton.new()
	for item in ["Andar femenino","Andar normal"]: step.add_item(item)
	step.select(0 if fem else 1)
	step.item_selected.connect(func(i: int): fem=i==0)
	box.add_child(step)
	var run_choice := OptionButton.new()
	for item in ["Carrera normal", "Carrera femenina"]: run_choice.add_item(item)
	run_choice.select(1 if run_fem else 0)
	run_choice.item_selected.connect(func(i: int): run_fem=i==1)
	box.add_child(run_choice)
	var hint := Label.new()
	hint.text="Mayús + W: correr · N: agacharse\nEspacio: saltar · F3: poder de la naturaleza\nF4: aura esmeralda · F10: cerrar"
	box.add_child(hint)
	panel.hide()

func menu(on: bool, ui, world) -> void:
	if panel == null: return
	menu_open=on
	panel.visible=on
	if on:
		previous_pin=ui.pin_free
		ui.pin_free=true
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	else:
		ui.pin_free=previous_pin
		if not previous_pin and world.playing and not world.ui_open:
			Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _idle_vestido() -> void:      # idle para vestido largo: arriba el de mujer_idle (Mixamo, el más calmado); piernas rectas y juntas (reposo del esqueleto) y cadera en su sitio
	var sk: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]
	var lib := ap.get_animation_library("")
	if not lib.has_animation("mujer_idle"): return
	var an := lib.get_animation("mujer_idle").duplicate() as Animation
	var piernas := ["Thigh.L", "Thigh.R", "Shin.L", "Shin.R", "Foot.L", "Foot.R", "Toe.L", "Toe.R"]
	for ti in range(an.get_track_count()):
		var p := String(an.track_get_path(ti)); var b := p.get_slice(":", 1); var bi := sk.find_bone(b)
		if bi < 0: continue
		var ty := an.track_get_type(ti)
		var val = null
		var dedo := b.begins_with("Index") or b.begins_with("Middle") or b.begins_with("Ring") or b.begins_with("Little") or b.begins_with("Thumb")
		if dedo and ty == Animation.TYPE_ROTATION_3D:      # mano relajada: dedos algo curvados y juntos, no abiertos
			var seg := int(b.substr(b.length() - 3, 1)) if b.length() > 3 else 1
			var ang := (0.18 + 0.12 * seg) if not b.begins_with("Thumb") else 0.10
			var ej := Vector3(1, 0, 0)
			if OS.get_environment("CURL_AXIS") != "": ej = Vector3(float(OS.get_environment("CURL_AXIS").get_slice(",", 0)), float(OS.get_environment("CURL_AXIS").get_slice(",", 1)), float(OS.get_environment("CURL_AXIS").get_slice(",", 2)))
			val = sk.get_bone_rest(bi).basis.get_rotation_quaternion() * Quaternion(ej.normalized(), ang * (-1.0 if b.ends_with(".R") and OS.get_environment("CURL_MIRROR") != "" else 1.0))
		elif b in piernas:
			if ty == Animation.TYPE_ROTATION_3D: val = sk.get_bone_rest(bi).basis.get_rotation_quaternion()
			elif ty == Animation.TYPE_POSITION_3D: val = sk.get_bone_rest(bi).origin
		if val == null and b == "Hips" and ty == Animation.TYPE_POSITION_3D: val = sk.get_bone_rest(bi).origin
		if val == null: continue
		while an.track_get_key_count(ti) > 0: an.track_remove_key(ti, 0)
		an.track_insert_key(ti, 0.0, val)
		if an.track_get_key_count(ti) == 1: an.track_insert_key(ti, an.length, val)
	_dedos(an, sk)
	an.loop_mode = Animation.LOOP_LINEAR; lib.add_animation("Idle_Vestido", an)

func _dedos(an: Animation, sk: Skeleton3D) -> void:      # los dedos no tienen pistas en el clip: se crean con una mano relajada y natural
	var pre := String(an.track_get_path(0)).get_slice(":", 0)
	# curvatura por falange (nudillo, medio, punta) y abanico: el índice casi estirado y el meñique el más curvado
	var curl := {"Index": [0.16, 0.26, 0.14], "Middle": [0.24, 0.34, 0.18], "Ring": [0.32, 0.42, 0.22], "Little": [0.40, 0.48, 0.24], "Thumb": [0.06, 0.12, 0.10]}
	var fan := {"Index": -0.18, "Middle": -0.07, "Ring": 0.11, "Little": 0.32, "Thumb": 0.0}      # los dedos se juntan (el reposo del esqueleto los deja separados)
	if OS.get_environment("FAN") != "":
		var fv := OS.get_environment("FAN").split(","); fan = {"Index": float(fv[0]), "Middle": float(fv[1]), "Ring": float(fv[2]), "Little": float(fv[3]), "Thumb": 0.0}
	var amp := 0.07 if OS.get_environment("DEDOS_K") == "" else float(OS.get_environment("DEDOS_K"))
	var sfan := 1.0 if OS.get_environment("FAN_SIGN") == "" else float(OS.get_environment("FAN_SIGN"))
	for lado in ["L", "R"]:
		var sg := 1.0 if lado == "L" else -1.0
		var asim := 1.0 if lado == "L" else 0.88      # la otra mano algo más suelta: nunca idénticas
		for dd in curl:
			for seg in [1, 2, 3]:
				var bn := "%s%d.%s" % [dd, seg, lado]; var bi := sk.find_bone(bn)
				if bi < 0: continue
				var q := sk.get_bone_rest(bi).basis.get_rotation_quaternion() * Quaternion(Vector3(1, 0, 0), curl[dd][seg - 1] * amp * asim)
				if seg == 1 and dd != "Thumb": q = q * Quaternion(Vector3(0, 0, 1), fan[dd] * sg * sfan * asim)
				if dd == "Thumb" and seg == 1: q = q * Quaternion(Vector3(0, 0, 1), 0.6 * sg)      # el pulgar cae junto al índice (en espejo en cada mano)
				var ti := an.add_track(Animation.TYPE_ROTATION_3D); an.track_set_path(ti, NodePath(pre + ":" + bn)); an.track_insert_key(ti, 0.0, q); an.track_insert_key(ti, an.length, q)

const CABEZA_CLIPS := ["mujer_andar_normal", "mujer_andar_fem", "mujer_correr_fem"]
var CABEZA_OBJ := float(OS.get_environment("CABEZA_OBJ")) if OS.get_environment("CABEZA_OBJ") != "" else 6.0      # cabeceo neto objetivo (grados): ajustado a ojo para que la oreja y la nariz queden como en el idle (el idle da +1 en esta medida, pero el tronco también influye)
func _enderezar_cabeza() -> void:
	if OS.get_environment("SIN_CABEZA_FIX") != "": return
	var sk: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]; var lib := ap.get_animation_library("")
	for nm in CABEZA_CLIPS:
		if not lib.has_animation(nm): continue
		var an := lib.get_animation(nm); var tr := {}
		for ti in range(an.get_track_count()):
			if an.track_get_type(ti) != Animation.TYPE_ROTATION_3D: continue
			var b := String(an.track_get_path(ti)).get_slice(":", 1)
			if b in ["Spine", "Chest", "Neck"]: tr[b] = ti
		if not (tr.has("Spine") and tr.has("Chest") and tr.has("Neck")): continue
		for ki in an.track_get_key_count(tr["Neck"]):
			var t := an.track_get_key_time(tr["Neck"], ki); var net := 0.0
			for b in ["Spine", "Chest", "Neck"]:
				var r0 := sk.get_bone_rest(sk.find_bone(b)).basis.get_rotation_quaternion()
				var q: Quaternion = r0.inverse() * an.rotation_track_interpolate(tr[b], t)
				net += rad_to_deg(Basis(q).get_euler().x)
			var qn: Quaternion = an.track_get_key_value(tr["Neck"], ki)
			an.track_set_key_value(tr["Neck"], ki, qn * Quaternion(Vector3(1, 0, 0), deg_to_rad(CABEZA_OBJ - net)))


# Build a dedicated, slow-breathing rest clip on the avatar's own rig.
# Directions are in skeleton space: Y up, Z forward (toward the ceiling in bed).
func _make_sleep_clip(sk: Skeleton3D) -> void:
	var lib := ap.get_animation_library("")
	if not lib.has_animation("Idle_Vestido"): return
	ap.play("Idle_Vestido")
	ap.advance(.20)
	sk.force_update_all_bone_transforms()
	var clip := Animation.new()
	clip.length = 4.6
	clip.loop_mode = Animation.LOOP_LINEAR
	var adjustments := {
		"Hips": Vector3(0.,0.,.065),
		"Spine": Vector3(-.04,0.,-.045), "Chest": Vector3(.075,0.,-.09),
		"Neck": Vector3(-.10,.10,.01), "Head": Vector3(.085,.12,-.045),
		"UpperArm.L": Vector3(-.12,-.09,.21), "Forearm.L": Vector3(-.25,.04,-.44),
		"Hand.L": Vector3(.08,-.14,-.095),
		"UpperArm.R": Vector3(-.08,.04,.055), "Forearm.R": Vector3(-.09,-.03,.12),
		"Hand.R": Vector3(.10,.10,.00),
		"Thigh.L": Vector3(-.17,.02,.00), "Shin.L": Vector3(.27,0.,0.),
		"Foot.L": Vector3(.26,-.04,0.), "Toe.L": Vector3(.09,0.,0.),
		"Thigh.R": Vector3(-.125,-.04,-.015), "Shin.R": Vector3(.20,0.,.012),
		"Foot.R": Vector3(.34,.08,0.), "Toe.R": Vector3(.07,0.,0.),
	}
	var sk_path := raiz.get_path_to(sk)
	for id in sk.get_bone_count():
		var bone := sk.get_bone_name(id)
		var parent := sk.get_bone_parent(id)
		var pb := Quaternion.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		var q := sk.get_bone_pose_rotation(id)
		if adjustments.has(bone):
			var adj: Vector3 = adjustments[bone]
			q = (pb.inverse() * Basis.from_euler(adj).get_rotation_quaternion() * pb * q).normalized()
		var rot := clip.add_track(Animation.TYPE_ROTATION_3D)
		var path := NodePath(str(sk_path)+":"+bone)
		clip.track_set_path(rot,path)
		clip.rotation_track_insert_key(rot,0.,q)
		if bone == "Chest" or bone == "Spine":
			var breath := Quaternion(Vector3.RIGHT,.013 if bone == "Chest" else .008)
			clip.rotation_track_insert_key(rot,clip.length*.46,(pb.inverse()*breath*pb*q).normalized())
		clip.rotation_track_insert_key(rot,clip.length,q)
		var pos := clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(pos,path)
		clip.position_track_insert_key(pos,0.,sk.get_bone_pose_position(id))
	lib.add_animation(SLEEP_CLIP,clip)
	ap.stop()


# Sentada: parte de la postura quieta, baja la cadera lo que mide el muslo y dobla muslos (adelante) y espinillas (abajo).
func _make_sit_clip(sk: Skeleton3D) -> void:
	var lib := ap.get_animation_library("")
	if not lib.has_animation("Idle_Vestido"): return
	ap.play("Idle_Vestido")
	ap.advance(.20)
	sk.force_update_all_bone_transforms()
	var hips := sk.find_bone("Hips")
	var thigh := sk.find_bone("Thigh.L")
	var shin := sk.find_bone("Shin.L")
	if hips < 0 or thigh < 0 or shin < 0: return
	var thigh_len := (sk.get_bone_global_pose(shin).origin - sk.get_bone_global_pose(thigh).origin).length()
	var clip := Animation.new()
	clip.length = 4.0
	clip.loop_mode = Animation.LOOP_LINEAR
	var adjustments := {
		"Thigh.L": Vector3(SIT_THIGH, 0., -.05), "Thigh.R": Vector3(SIT_THIGH, 0., .05),
		"Shin.L": Vector3(-SIT_THIGH * SIT_SHIN, 0., 0.), "Shin.R": Vector3(-SIT_THIGH * SIT_SHIN, 0., 0.),
		"Foot.L": Vector3(SIT_THIGH * .25, 0., 0.), "Foot.R": Vector3(SIT_THIGH * .25, 0., 0.),
		"Spine": Vector3(.03, 0., 0.), "Chest": Vector3(.02, 0., 0.),
		"UpperArm.L": Vector3(.35, 0., -.10), "UpperArm.R": Vector3(.35, 0., .10),
		"Forearm.L": Vector3(-.9, 0., 0.), "Forearm.R": Vector3(-.9, 0., 0.),
	}
	var sk_path := raiz.get_path_to(sk)
	for id in sk.get_bone_count():
		var bone := sk.get_bone_name(id)
		var parent := sk.get_bone_parent(id)
		var pb := Quaternion.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		var q := sk.get_bone_pose_rotation(id)
		if adjustments.has(bone):
			var adj: Vector3 = adjustments[bone]
			q = (pb.inverse() * Basis.from_euler(adj).get_rotation_quaternion() * pb * q).normalized()
		var path := NodePath(str(sk_path) + ":" + bone)
		var rot := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(rot, path)
		clip.rotation_track_insert_key(rot, 0., q)
		if bone == "Chest":
			clip.rotation_track_insert_key(rot, clip.length * .5, (pb.inverse() * Quaternion(Vector3.RIGHT, .012) * pb * q).normalized())
		clip.rotation_track_insert_key(rot, clip.length, q)
		var pos := clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(pos, path)
		var pp := sk.get_bone_pose_position(id)
		if id == hips: pp += Vector3(0., -thigh_len * SIT_DROP, -thigh_len * .12) # skeleton-space: baja y echa atrás la cadera
		clip.position_track_insert_key(pos, 0., pp)
	lib.add_animation(SIT_CLIP, clip)
	ap.stop()
	sit_drop = 0.0
