## Gólem v2 (~/models/pipeline/golem/v2: 97 piedras con hueso, núcleo de cristal, 8 clips en el sitio). Lo llevan el
## gólem de práctica (`golem`: quieto; golpe, muerte y reaparición) y el jefe Titán (`titan`: anda, golpe de suelo,
## lanzamiento de la volea y rugido al enfurecerse). Usa el mismo meta que el dragón ("dragon_glb" con "rig"): así
## main.gd y creature_visual.gd tratan igual el destello, la muerte y el cadáver.
extends RefCounted

const PATH := "res://assets/golem/golem.glb"
## mide 2.95 m: el gólem de práctica medía 2.65 y el Titán (cuerpo × 3.1) unos 8.2 antes de vscale
const SCALE := {"golem": 0.9, "titan": 2.8}
const WALK_SPEED := 0.661 # m/s a 1× (clips.json)
const SLAM_HIT := 1.15 # s del clip slam en que los puños tocan el suelo
const PUNCH_AT := 0.35 # la volea sale con el brazo ya atrás
const CLIPS := ["idle", "walk", "slam", "punch", "hit", "roar", "death", "spawn"]
const FIRE := Color("#ff6a2b") # el Titán es de lava (mob_models.gd _titan)
const FROST := Color(0.75, 0.88, 0.95) # ralentizado por hielo

static var _scene: PackedScene
static var off := false # vuelve a los gólems de cajas (mob_models.gd)


static func available() -> bool:
	return not off and ResourceLoader.exists(PATH) and not (OS.has_feature("editor") and not FileAccess.file_exists(PATH))


static func build(cv: Node3D, kind: String, col: String) -> Node3D:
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
	model.name = "GolemGLB"
	model.scale = Vector3.ONE * float(SCALE.get(kind, 1.0))
	model.add_child(rig)
	rig.rotation.y = PI # el GLB mira a -Z; la simulación, a +Z
	var c := FIRE if kind == "titan" else Color(col if col != "" else "#3a9bff")
	var meshes := rig.find_children("*", "MeshInstance3D", true, false)
	var stones: Array = []
	var paint: Array = [] # [material, nombre] para recolorear con el elemento del gólem
	var mats: Array = cv.get("mats")
	for node in meshes:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as StandardMaterial3D # propio por gólem: color del elemento y destello
			var mname := String(source.resource_name)
			m.emission = c # grietas, ojos y núcleo brillan con el color del elemento (v2/NOTES.md)
			var toon := {"rim_k": 0.12, "spec_k": 0.12}
			if mname == "golem_glow":
				m.albedo_color = c
				toon = {"rim_k": 0.0, "spec_k": 0.0}
			elif mname == "golem_gem":
				m.albedo_color = c * 0.12
				toon = {"rim_k": 0.3, "spec_k": 0.6}
			else:
				stones.append(m)
			m.set_meta("toon", toon)
			mi.set_surface_override_material(surface, m)
			mats.append(m)
			paint.append([m, mname])
	ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	ap.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	var core := rig.find_child("golem_core", true, false) as Node3D
	cv.set_meta("dragon_glb", {"rig": load("res://scripts/game/golem_rig.gd"), "ap": ap, "model": model, "meshes": meshes,
		"flashing": false, "classic_flash": null, "cur": "idle", "dead": false, "pose": 0, "st": "", "hp": INF, "flash": 0.0,
		"enr": false, "core": core, "core_b": core.basis if core else Basis(), "spin": randf() * TAU, "stones": stones,
		"slow": false, "kind": kind, "paint": paint, "col": c.to_html(false)})
	return model


static func _play(s: Dictionary, clip: String, blend: float, speed: float, from := -1.0) -> void:
	var ap: AnimationPlayer = s.ap
	if s.cur != clip or from >= 0.0:
		ap.play(clip, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = clip
	ap.speed_scale = speed


static func _is_dead(o: Dictionary) -> bool:
	var d = o.get("dead", false)
	if d is bool:
		return d or float(o.get("hp", 1.0)) <= 0.0
	return float(d) > 0.0 or float(o.get("hp", 1.0)) <= 0.0 # el gólem de práctica cuenta su reaparición en o.dead


static func animate(cv: Node3D, o: Dictionary, sp: float, dt: float) -> void:
	var s: Dictionary = cv.get_meta("dragon_glb")
	var ap: AnimationPlayer = s.ap
	var hp := float(o.get("hp", 1.0))
	if _is_dead(o):
		if not s.dead:
			s.dead = true
			_play(s, "death", 0.12, 1.0, 0.0)
		ap.advance(dt)
		return
	if s.dead:
		# vuelve a levantarse (el gólem de práctica reaparece a los 14 s)
		s.merge({"dead": false, "pose": 0, "hp": INF, "flash": 0.0, "enr": false}, true)
		_play(s, "spawn", 0.0, 1.0, 0.0)
	var pose := int(o.get("pose", 0))
	var st := String(o.get("st", ""))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var mx := float(o.get("max", 0.0))
	var enraged: bool = s.kind == "titan" and mx > 0.0 and hp < mx * 0.5
	var busy: bool = ap.is_playing() and s.cur in ["slam", "punch", "roar", "spawn", "hit"]
	if st == "slam" and String(s.st) != "slam":
		# el golpe de suelo llega cuando acaba el aviso de la simulación (o.st_t)
		var left := maxf(0.2, float(o.get("st_t", 1.0)))
		_play(s, "slam", 0.1, SLAM_HIT / left if left < SLAM_HIT else 1.0, maxf(0.0, SLAM_HIT - left))
	elif pose == 1 and int(s.pose) != 1 and st != "slam":
		_play(s, "punch", 0.1, 1.2, PUNCH_AT) # lanza la volea de fuego
	elif enraged and not s.enr and not busy:
		_play(s, "roar", 0.15, 1.0, 0.0)
	elif hit and not (busy and s.cur != "hit"):
		_play(s, "hit", 0.06, 1.0, 0.0)
	elif not busy:
		var sc := maxf(0.01, absf(cv.scale.x) * float(SCALE.get(s.kind, 1.0)))
		if sp > 0.15:
			_play(s, "walk", 0.2, sp / (sc * WALK_SPEED))
		else:
			_play(s, "idle", 0.25, 1.0)
	s.enr = enraged or bool(s.enr)
	s.pose = pose
	s.st = st
	s.hp = hp
	s.flash = flash
	ap.advance(dt)
	# el cristal del pecho gira despacio por su cuenta (v2/NOTES.md: "gira aparte")
	if s.core != null:
		s.spin = fposmod(float(s.spin) + dt * 2.0, TAU)
		var core: Node3D = s.core
		core.basis = (s.core_b as Basis) * Basis(Vector3.UP, float(s.spin))
	var oc := String(o.get("col", ""))
	if s.kind == "golem" and oc != "" and Color(oc).to_html(false) != String(s.col): # el elemento llega con la entidad
		_paint(s, Color(oc))
	var slow := float(o.get("slow", 0.0)) > 0.0
	if slow != bool(s.slow):
		s.slow = slow
		for m in s.stones:
			(m as StandardMaterial3D).albedo_color = FROST if slow else Color.WHITE


static func _paint(s: Dictionary, c: Color) -> void:
	s.col = c.to_html(false)
	for p in s.paint:
		var m: Material = p[0]
		var mname: String = p[1]
		var albedo := c if mname == "golem_glow" else (c * 0.12 if mname == "golem_gem" else Color.WHITE)
		if m is StandardMaterial3D:
			(m as StandardMaterial3D).emission = c
			if mname != "golem_stone":
				(m as StandardMaterial3D).albedo_color = albedo
