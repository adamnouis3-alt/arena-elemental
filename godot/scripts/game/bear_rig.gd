## Oso pardo nuevo (~/models/pipeline/bear: esculpido, músculos y mechas con muelles, 8 clips en el sitio). Sustituye
## al oso de pivotes (assets/oso-bear.glb), que vuelve con `off = true` (lo usan las pruebas viejas, test_bear.gd).
## Mismo meta que el dragón ("dragon_glb" con "rig"): destello, muerte y cadáver como los demás rigs.
## Poses de la simulación (wildlife.gd): 1 ataque (zarpazo o mordisco, alternos), 3 erguido rugiendo.
extends RefCounted

const PATH := "res://assets/oso_nuevo/oso.glb"
const MODEL_SCALE := 1.2 # 2.05 m de largo → 2.46, como el oso anterior (luego wild_kinds.gd lo agranda ×1.6)
const WALK_SPEED := 0.519 # unidades del modelo por segundo a 1× (anim/clips.json)
const RUN_SPEED := 2.9318
const CLIPS := ["idle", "walk", "run", "swipe", "bite", "roar", "hit", "death"]
## montado: el lomo del oso nuevo queda más bajo que el del viejo (BEAR_RIDE de creature_visual.gd, seat 2.0)
const RIDE := {"seat": 1.45, "back": 0.25, "spread": 1.0}

static var _scene: PackedScene
static var off := false


static func available() -> bool:
	return not off and ResourceLoader.exists(PATH) and not (OS.has_feature("editor") and not FileAccess.file_exists(PATH))


static func build(cv: Node3D) -> Node3D:
	if not available():
		return null
	if _scene == null:
		_scene = load(PATH) as PackedScene
	if _scene == null:
		return null
	var rig := _scene.instantiate() as Node3D
	var ap := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or not CLIPS.all(func(c): return ap.has_animation(c)):
		rig.free()
		return null
	var model := Node3D.new()
	model.name = "OsoGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	model.add_child(rig) # mira a +Z, como la simulación
	var meshes := rig.find_children("*", "MeshInstance3D", true, false)
	var mats: Array = cv.get("mats")
	for node in meshes:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as StandardMaterial3D
			var mname := String(source.resource_name)
			var toon := {"rim_k": 0.08, "spec_k": 0.05}
			if mname == "bear_hairs": # mechas: recortadas (con 0.65 se ven más finas, NOTES.md) y sin brillo
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.65
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				toon = {"rim_k": 0.05, "spec_k": 0.0, "backlight_k": 0.2}
				mi.set_meta("no_outline", true)
			elif mname == "bear_eye":
				toon = {"rim_k": 0.0, "spec_k": 0.5}
			elif mname == "bear_mouth" or mname == "bear_claw":
				toon = {"rim_k": 0.0, "spec_k": 0.3}
			m.set_meta("toon", toon)
			mi.set_surface_override_material(surface, m)
			mats.append(m)
	for clip in ["idle", "walk", "run"]:
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("skin", "pelo") # el pelaje ya va pintado (creature_profiles no lo vuelve a teñir)
	cv.set_meta("dragon_glb", {"rig": load("res://scripts/game/bear_rig.gd"), "ap": ap, "model": model, "meshes": meshes,
		"flashing": false, "classic_flash": null, "cur": "idle", "dead": false, "pose": 0, "atk": INF, "hp": INF,
		"flash": 0.0, "nswing": 0})
	return model


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or from >= 0.0:
		ap.play(clip, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = clip
	ap.speed_scale = speed


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float) -> void:
	var s: Dictionary = cv.get_meta("dragon_glb")
	var ap: AnimationPlayer = s.ap
	var hp := float(o.get("hp", 1.0))
	if bool(o.get("dead", false)) or hp <= 0.0:
		if not s.dead:
			s.dead = true
			_play(s, "death", 0.12, 1.0, 0.0)
		ap.advance(dt)
		return
	if s.dead:
		s.merge({"dead": false, "pose": 0, "hp": INF, "flash": 0.0, "atk": INF}, true)
		_play(s, "idle", 0.0, 1.0, 0.0)
	var pose := int(o.get("pose", 0))
	var atk := float(o.get("atk", 0.0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var strike: bool = (pose == 1 and int(s.pose) != 1) or (s.atk != INF and atk > float(s.atk) + 0.2)
	var busy: bool = ap.is_playing() and s.cur in ["swipe", "bite", "roar", "hit"]
	if strike:
		s.nswing = int(s.nswing) + 1
		_play(s, "swipe" if int(s.nswing) % 2 else "bite", 0.08, 1.15, 0.0)
	elif pose == 3 and int(s.pose) != 3:
		_play(s, "roar", 0.15, 1.0, 0.0) # se yergue y ruge (wildlife.gd)
	elif hit and not (busy and s.cur != "hit"):
		_play(s, "hit", 0.06, 1.0, 0.0)
	elif not busy:
		var sc := maxf(0.01, absf(cv.scale.x) * MODEL_SCALE)
		if sp > 0.15:
			var running := sp / sc > (WALK_SPEED + RUN_SPEED) * (0.42 if s.cur == "run" else 0.5)
			_play(s, "run" if running else "walk", 0.2, sp / (sc * (RUN_SPEED if running else WALK_SPEED)))
		else:
			_play(s, "idle", 0.25, 1.0)
	s.pose = pose
	s.atk = atk
	s.hp = hp
	s.flash = flash
	ap.advance(dt)
