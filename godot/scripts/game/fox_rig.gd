## Zorro de nueve colas: malla con esqueleto (pelaje, arreos y nueve colas) y clips horneados en el sitio.
## Usa el mismo meta que el dragón ("dragon_glb" con "rig"): así main.gd trata igual el destello y la muerte.
extends RefCounted

const ToonKit := preload("res://scripts/game/toon_kit.gd")
const PATH := "res://assets/zorro/zorro.glb"
const MODEL_SCALE := 1.1
const WALK_SPEED := 0.8
const RUN_SPEED := 5.0
const ACTIONS := {1: "bite", 2: "swipe", 3: "spirit_fire"}
const CLIPS := ["idle", "walk", "run", "bite", "swipe", "spirit_fire", "hit", "death"]

## Vaivén de los mechones: la punta se mueve y la raíz no. Cuánto avanza cada vértice por su mechón sale de la UV
## (el atlas tiene celdas de 24 x 48 px sobre 2048, una por mechón); "stream" los echa hacia atrás al correr.
const SWAY := """	{
		float cell = (1.0 - UV.y) * 2048.0 / 48.0;
		float along = clamp((fract(cell) * 48.0 - 0.7) / 46.6, 0.0, 1.0);
		float id = floor(UV.x * 2048.0 / 24.0) + floor(cell) * 7.31;
		float flex = along * along * step(cell, 40.0); // filas 40+: bigotes y demás, rígidos
		float gust = 0.65 + 0.35 * sin(TIME * 0.7 - VERTEX.z * 1.6 + VERTEX.x);
		float a = TIME * 2.4 - VERTEX.z * 3.2 + VERTEX.y * 1.7 + fract(id * 0.618) * 2.2;
		VERTEX += swing * flex * gust * vec3(0.030 * sin(a), 0.020 * sin(a * 1.37 + 1.0), 0.026 * cos(a * 0.83));
		VERTEX += swing * flex * stream * vec3(0.0, 0.025 + 0.030 * sin(TIME * 13.0 + id), -0.100);
	}
"""

static var _scene: PackedScene
static var _sway: Shader
static var _dot: GradientTexture2D


static func build(cv: Node3D) -> Node3D:
	if (OS.has_feature("editor") and not FileAccess.file_exists(PATH)) or not ResourceLoader.exists(PATH):
		return null
	if _scene == null:
		_scene = load(PATH) as PackedScene
	if _scene == null:
		return null
	var rig := _scene.instantiate() as Node3D
	var ap := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	var sk := skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	if ap == null or sk == null or not CLIPS.all(func(clip): return ap.has_animation(clip)):
		rig.free()
		return null
	var model := Node3D.new()
	model.name = "ZorroNueveColas"
	model.scale = Vector3.ONE * MODEL_SCALE
	model.add_child(rig)
	var meshes := rig.find_children("*", "MeshInstance3D", true, false)
	var glows: Array = []
	var furs: Array = []
	for node in meshes:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as StandardMaterial3D
			var mname := source.resource_name.to_lower()
			var toon := {"rim_k": 0.10, "spec_k": 0.08}
			if "fur" in mname: # pelo: recortado, sin brillo y que deje pasar algo de luz
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.36
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				toon = {"rim_k": 0.06, "spec_k": 0.0, "backlight_k": 0.25}
			elif mname == "fox_eye": # rojo brasa: con la emisión del GLB el toon los ponía naranjas
				m.albedo_color = Color(0.55, 0.0, 0.02)
				m.emission_enabled = true
				m.emission = Color(0.75, 0.0, 0.03)
				m.emission_energy_multiplier = 0.8
				toon = {"rim_k": 0.0, "spec_k": 0.3}
			elif "gold" in mname:
				toon = {"rim_k": 0.2, "spec_k": 0.5}
			elif "mouth" in mname or "tongue" in mname or "lip" in mname:
				toon = {"rim_k": 0.0, "spec_k": 0.25}
			if mname == "fox_skin" or "fur" in mname: # con el sol del juego el blanco se quemaba y se perdía el pintado
				m.albedo_color = m.albedo_color * Color(0.84, 0.81, 0.86)
			m.set_meta("toon", toon)
			if "fur" in mname and ToonKit.active():
				var soft := _swaying(m)
				furs.append(soft)
				mi.set_surface_override_material(surface, soft)
			else:
				mi.set_surface_override_material(surface, m)
			if mname == "fox_skin" or mname == "fox_fur_red":
				glows.append([mi, surface])
	for clip in ["idle", "walk", "run"]:
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	cv.set_meta("dragon_glb", {"rig": load("res://scripts/game/fox_rig.gd"), "ap": ap, "model": model, "meshes": meshes,
		"flashing": false, "classic_flash": null, "cur": "idle", "dead": false, "pose": 0, "hp": INF, "flash": 0.0,
		"glows": glows, "furs": furs, "stream": 0.0, "pulse": -1.0, "orbs": _orbs(sk)})
	return model


## El material toon de siempre con el vaivén metido al principio de vertex() (sin tocar toon_kit.gd).
static func _swaying(m: StandardMaterial3D) -> ShaderMaterial:
	var t: ShaderMaterial = ToonKit.from_standard(m, false)
	if _sway == null:
		_sway = Shader.new()
		_sway.code = ToonKit.shader_code("sd").replace("void vertex() {\n", "uniform float stream = 0.0;\nuniform float swing = 1.0;\nvoid vertex() {\n" + SWAY)
	t.shader = _sway
	return t


## Nueve llamas de aviso, una en la punta de cada cola.
static func _orbs(sk: Skeleton3D) -> Array:
	if _dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1.0, 0.85, 0.88, 1.0), Color(1.0, 0.16, 0.30, 0.85), Color(1.0, 0.05, 0.2, 0.0)])
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _dot
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.6
	quad.material = mat
	var out: Array = []
	for k in 9:
		var bone := "tail%d_07" % k
		var i := sk.find_bone(bone)
		var prev := sk.find_bone("tail%d_06" % k)
		if i < 0 or prev < 0:
			continue
		var at := BoneAttachment3D.new()
		at.bone_name = bone
		sk.add_child(at)
		var orb := MeshInstance3D.new()
		orb.mesh = quad
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.position = Vector3(0, sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(prev).origin), 0)
		orb.visible = false
		at.add_child(orb)
		out.append(orb)
	return out


static func _play(s: Dictionary, clip: String, blend: float, speed: float, restart := false) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or restart:
		ap.play(clip, blend)
		if restart:
			ap.seek(0.0)
		s.cur = clip
	ap.speed_scale = speed


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float) -> void:
	var s: Dictionary = cv.get_meta("dragon_glb")
	var ap: AnimationPlayer = s.ap
	var hp := float(o.get("hp", 1.0))
	if o.get("dead", false) or hp <= 0.0:
		if not s.dead:
			s.dead = true
			_play(s, "death", 0.14, 1.0, true)
			_glow(s, 0.0, 0.0)
		ap.advance(dt)
		return
	if s.dead:
		s.merge({"dead": false, "pose": 0, "hp": INF, "flash": 0.0}, true)
		_play(s, "idle", 0.0, 1.0, true)
	var pose := int(o.get("pose", 0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var busy: bool = ap.is_playing() and (s.cur in ACTIONS.values() or s.cur == "hit")
	if pose != int(s.pose) and ACTIONS.has(pose):
		_play(s, ACTIONS[pose], 0.12, 1.0, true)
	elif hit and not (busy and s.cur != "hit"):
		_play(s, "hit", 0.08, 1.0, true)
	elif not busy:
		var sc := maxf(0.01, absf(cv.scale.x) * MODEL_SCALE)
		if sp > 0.15:
			var running := sp > 2.6
			_play(s, "run" if running else "walk", 0.2, sp / (sc * (RUN_SPEED if running else WALK_SPEED)))
		else:
			_play(s, "idle", 0.25, 1.0)
	s.pose = pose
	s.hp = hp
	s.flash = flash
	ap.advance(dt)
	var stream := move_toward(float(s.stream), clampf((sp - 0.6) / 4.0, 0.0, 1.0), dt * 2.5)
	if stream != float(s.stream):
		s.stream = stream
		for m in s.furs:
			(m as ShaderMaterial).set_shader_parameter("stream", stream)
	var t := ap.current_animation_position if ap.is_playing() else 0.0
	var charge := 0.0
	if s.cur == "spirit_fire" and t > 0.2 and t < 1.62:
		charge = (t - 0.2) / 1.42
	var after := clampf(1.0 - (t - 1.62) / 1.0, 0.0, 1.0) if s.cur == "spirit_fire" and t >= 1.62 else 0.0
	_glow(s, maxf(charge, after), t)


## Las marcas rojas se encienden al cargar el fuego y crecen las llamas de las colas.
static func _glow(s: Dictionary, k: float, t: float) -> void:
	var orbs: Array = s.orbs
	for i in orbs.size():
		var orb: MeshInstance3D = orbs[i]
		orb.visible = k > 0.0 and t < 1.62
		if orb.visible:
			orb.scale = Vector3.ONE * (0.2 + 0.9 * k) * (1.0 + 0.14 * sin(t * (14.0 + 14.0 * k) + i * 1.7))
	var e := snappedf(0.12 + 1.5 * k, 0.04)
	if is_equal_approx(e, float(s.pulse)):
		return
	s.pulse = e
	for g in s.glows:
		var m: Material = (g[0] as MeshInstance3D).get_active_material(g[1])
		if m is ShaderMaterial:
			m.set_shader_parameter("emission_energy", e)
			if not m.get_shader_parameter("use_emission_tex"):
				m.set_shader_parameter("emission", Color(0.8, 0.04, 0.1) if k > 0.0 else Color.BLACK)
		elif m is StandardMaterial3D and m.emission_enabled:
			m.emission_energy_multiplier = e
