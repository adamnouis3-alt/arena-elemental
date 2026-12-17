extends Node3D
const Cloth := preload("res://elf_preview/argentum.gd")
const Nature := preload("res://elf_preview/naturaleza.gd")
const LOOPS := ["Idle_Vestido", "mujer_andar_fem", "mujer_andar_normal", "mujer_correr_fem", "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Jump_Loop"]
const ONESHOTS := ["Jump_Start","Jump_Land"]
var raiz: Node3D
var ap: AnimationPlayer
var panel: PanelContainer
var fx: Node3D
var retrato: Node
var selected := true
var fem := true
var look := 1
var menu_open := false
var previous_pin := false
var casting := 0.0
var loaded := false

func load_avatar() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path("res://elf_preview/argentum_xxx.glb"),state) != OK: return
	raiz = doc.generate_scene(state)
	add_child(raiz)
	var sk := raiz.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var sk_path := raiz.get_path_to(sk)
	ap = AnimationPlayer.new()
	raiz.add_child(ap)
	ap.root_node = NodePath("..")
	var lib := AnimationLibrary.new()
	ap.add_animation_library("",lib)
	var doc_a := GLTFDocument.new()
	var st_a := GLTFState.new()
	if doc_a.append_from_file(ProjectSettings.globalize_path("res://elf_preview/motion.glb"),st_a) != OK: return
	var source := doc_a.generate_scene(st_a)
	var orig := source.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	for n in LOOPS + ONESHOTS + ["mujer_idle"]:
		if n == "Idle_Vestido" or not orig.has_animation(n): continue
		var anim := orig.get_animation(n).duplicate() as Animation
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
	fit.preparar(raiz)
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

func tick(hero: Node3D, p, keys: Dictionary, dt: float) -> void:
	var ok: bool = loaded and selected and p.cam != "1p" and p.mount == null and not p.swim and not p.fly and p.dead <= 0 and p.cap == ""
	hero.visible = not ok
	visible = ok
	if not ok:
		if fx != null: fx.power_on=false
		return
	global_transform = hero.global_transform
	
	if casting > 0.0:
		casting -= dt
		return
	var moving: bool = absf(float(keys.get("fw",0.0))) + absf(float(keys.get("st",0.0))) > 0.1
	var clip := "Idle_Vestido"
	if not p.on_ground:
		clip = "Jump_Start" if p.vel.y > 1.5 else "Jump_Loop"
	elif p.land_t > 0.12:
		clip = "Jump_Land"
	elif p.sneak:
		clip = "Crouch_Fwd_Loop" if moving else "Crouch_Idle_Loop"
	elif moving:
		clip = "mujer_correr_fem" if bool(keys.get("run",false)) and not p.fr_tired else ("mujer_andar_fem" if fem else "mujer_andar_normal")
	if ap.current_animation != clip and ap.has_animation(clip): ap.play(clip,0.12)

func cast() -> void:
	if not visible or not loaded or casting > 0.0 or not ap.has_animation("Poder_Naturaleza"): return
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
	avatar.toggled.connect(func(on: bool): selected=on)
	box.add_child(avatar)
	var dress := OptionButton.new()
	for item in ["Pearl & Sage","Ivory & Forest","Deep Forest"]: dress.add_item(item)
	dress.select(look)
	dress.item_selected.connect(set_look)
	box.add_child(dress)
	var step := OptionButton.new()
	for item in ["Andar femenino","Andar normal"]: step.add_item(item)
	step.select(0)
	step.item_selected.connect(func(i: int): fem=i==0)
	box.add_child(step)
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

