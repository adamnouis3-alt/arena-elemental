## Araña articulada con clips horneados en el sitio. El juego conserva el movimiento y las colisiones.
extends RefCounted

const PATH := "res://assets/arana/arana.glb"
const MODEL_SCALE := 1.35 # Ajuste a la envergadura y altura de la araña anterior.
# Velocidades a 1× en unidades del modelo, medidas en anim/clips.json.
const WALK_SPEED := 0.35 / 1.2
const RUN_SPEED := 0.49 / (22.0 / 30.0)
const TURN_SPEED := deg_to_rad(21.0 / 1.2)
const ATTACK_FROM := 0.30 # El aviso del juego llega al morder, con las patas delanteras ya levantadas.
const GROUND := preload("res://scripts/world/terrain.gd")

static var _scene: PackedScene
static var off := false # Permite comprobar la alternativa procedural.


static func build(cv: Node3D) -> Node3D:
	# En el editor puede quedar una importación en caché aunque se haya borrado el GLB.
	if off or (OS.has_feature("editor") and not FileAccess.file_exists(PATH)) or not ResourceLoader.exists(PATH):
		return null
	if _scene == null:
		_scene = load(PATH)
	if _scene == null:
		return null
	var model := _scene.instantiate() as Node3D
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		model.free()
		return null
	model.name = "AranaGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	var mats: Array = cv.get("mats")
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			# El conversor toon lee el color de vértice, el normal y el destello de este material.
			var chitin := source.duplicate() as StandardMaterial3D
			chitin.albedo_color = Color.WHITE
			chitin.vertex_color_use_as_albedo = true
			chitin.normal_enabled = chitin.normal_texture != null
			chitin.set_meta("toon", {"rim_k": 0.17, "spec_k": 0.13})
			mi.set_surface_override_material(surface, chitin)
			mats.append(chitin)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("skin", "quitina")
	cv.set_meta("spider_glb", {"ap": ap, "cur": "idle", "dead": false, "action": 0.0, "pose": 0,
		"atk": INF, "hp": INF, "flash": 0.0, "airborne": false, "yaw": INF})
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
	var s: Dictionary = cv.get_meta("spider_glb")
	var ap: AnimationPlayer = s.ap
	var hp := float(o.get("hp", 1.0))
	if hp <= 0.0:
		die(cv)
	if s.dead:
		ap.advance(dt)
		return

	var pose := int(o.get("pose", 0))
	var atk := float(o.get("atk", 0.0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var bite: bool = (pose in [1, 6] and s.pose != pose) or atk > float(s.atk) + 0.2
	# La altura de simulación detecta el salto y la caída. Los invitados reciben la posición.
	var air := float(o.get("y", 0.0))
	if o.has("nb") and not o.has("dg"):
		var p: Vector3 = o.get("pos", cv.position)
		air = p.y - GROUND.ground(p.x, p.z)
	var airborne := pose == 0 and air > 0.12
	var yaw := cv.rotation.y
	var turn := wrapf(yaw - float(s.yaw), -PI, PI) / dt if s.yaw != INF and dt > 0.0 else 0.0

	s.action = maxf(0.0, float(s.action) - dt)
	if bite:
		_play(s, "attack", 0.08, 1.0, ATTACK_FROM)
		s.action = ap.get_animation("attack").length - ATTACK_FROM
	elif hit:
		_play(s, "hit", 0.06, 1.0, 0.0)
		s.action = ap.get_animation("hit").length
	elif airborne and not s.airborne:
		# La caída desde el hilo entra directamente en la parte aérea del salto.
		var start := 0.36 if s.pose == 8 or float(o.get("vy", 0.0)) < 0.0 else 0.18
		_play(s, "leap", 0.10, 1.0, start)
		s.action = ap.get_animation("leap").length - start
	elif float(s.action) <= 0.0:
		if sp > 0.12:
			var sc := maxf(0.01, absf(cv.scale.x) * MODEL_SCALE)
			var running := sp >= sc * (WALK_SPEED + RUN_SPEED) * 0.5
			_play(s, "run" if running else "walk", 0.18, sp / (sc * (RUN_SPEED if running else WALK_SPEED)))
		elif absf(turn) > 0.25:
			_play(s, "turn_l" if turn > 0.0 else "turn_r", 0.15, absf(turn) / TURN_SPEED)
		else:
			_play(s, "idle", 0.18, 1.0)
	s.pose = pose
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.airborne = airborne
	s.yaw = yaw
	ap.advance(dt)


static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("spider_glb")
	var ap: AnimationPlayer = s.ap
	if s.dead and not at_end:
		return
	s.dead = true
	cv.rotation.x = 0.0
	cv.rotation.z = 0.0
	var thread := cv.get_meta("thread", null) as Node3D if cv.has_meta("thread") else null
	if thread != null:
		thread.hide()
	_play(s, "death", 0.0 if at_end else 0.12, 1.0, 0.0)
	if at_end:
		ap.seek(ap.get_animation("death").length, true)
