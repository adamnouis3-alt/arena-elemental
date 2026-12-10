## Caballero humano (~/models/pipeline/night1/items/human_knight, outfit/knight_armored.glb): armadura, sobreveste,
## capa con muelles, pelo y barba nobles, espada, escudo y 14 clips (los mismos nombres que el enano y el elfo).
## Es el cuerpo de todos los hombres de la colina (kinds *_colina): el `caballero_colina` es el capitán, de rojo y a
## cara descubierta; guardias, soldados y arqueros visten de verde; los vecinos van sin armadura.
## Pelo, barba y capa: assets/caballero/knight_hair.gd (copia del de la cadena; muelles SpringBoneSimulator3D).
## Mismo meta que el dragón ("dragon_glb" con "rig"): destello, muerte y cadáver como los demás rigs.
extends RefCounted

const PATH := "res://assets/caballero/caballero.glb"
const HAIR := "res://assets/caballero/knight_hair.gd"
const HAIR_SHADER := "res://assets/caballero/knight_hair.gdshader"
const MODEL_SCALE := 1.0 # mide 1.87 m
## velocidades a 1× (m/s), las del elfo guerrero: los clips de andar salen del mismo paquete
const WALK_SPEED := 1.25
const JOG_SPEED := 2.7
const RUN_SPEED := 4.3
const TURN_SPEED := deg_to_rad(90.0)
const WINDUP_AT := 0.30 # carga del clip attack; el tajo llega a 0.46
const GUARD_AT := 0.15
const SWINGS := ["attack", "attack2", "attack3"]
const FIGHT_T := 4.0
const LOOPS := ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard"]
const SPRING_FAR := 30.0 # más lejos la capa y el pelo van quietos (la física cuesta)
const CLIPS := ["idle", "walk", "jog", "run", "attack", "attack2", "attack3", "guard", "block", "hit", "death"]
const SOLDIERS := ["guardia_colina", "soldado_colina", "arquero_colina"]
## lo que no lleva un vecino (aldeano, herrero)
const ARMOUR := ["knight_armor", "knight_cloak", "knight_collar", "knight_helm", "knight_shield",
	"knight_shield_studs", "knight_sword", "knight_scabbard", "knight_dagger", "cuff_", "fan_", "knight_rivet", "knight_jewel",
	"knight_gear", "knight_kit", "knight_bead"]
const CLOTH := {"aldeano_colina": Color(0.62, 0.46, 0.3), "aldeana_colina": Color(0.62, 0.46, 0.3), "herrero_colina": Color(0.34, 0.27, 0.24)}
## pelo y barba (multiplican el atlas)
const HAIRS := [Color(0.48, 0.50, 0.50), Color(0.82, 0.55, 0.36), Color(1.15, 0.98, 0.66), Color(0.2, 0.18, 0.18), Color(0.8, 0.8, 0.84)]

static var _green := {} # textura roja -> la misma en verde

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
	model.name = "CaballeroGLB"
	model.scale = Vector3.ONE * MODEL_SCALE
	model.add_child(rig) # mira a +Z (knight_hair.gd)
	for clip in LOOPS:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	# a cara descubierta: el yelmo cerrado tapa el pelo, la barba y la cara pintada (v2/notes.md C5b)
	var helm := rig.find_child("knight_helm", true, false) as MeshInstance3D
	if helm != null:
		helm.visible = false # guardias y soldados se lo ponen en style(), según su id
	load(HAIR).setup(rig, load(HAIR_SHADER))
	var sims := rig.find_children("*", "SpringBoneSimulator3D", true, false)
	var meshes := rig.find_children("*", "MeshInstance3D", true, false)
	var mats: Array = cv.get("mats")
	for node in meshes:
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if nm.begins_with("knight_hair") or nm.begins_with("knight_beard"):
			mi.set_meta("no_outline", true)
			continue # el pelo lleva su sombreador (knight_hair.gd)
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as StandardMaterial3D # propio por caballero: el destello no se contagia
			var mname := String(source.resource_name).to_lower()
			var metal := "plate" in mname or "armor" in mname or "steel" in mname or "gold" in mname or "gauntlet" in mname or "mail" in mname
			m.set_meta("toon", {"rim_k": 0.14 if metal else 0.06, "spec_k": 0.4 if metal else 0.05})
			mi.set_surface_override_material(surface, m)
			mats.append(m)
	var kind := String(cv.get("kind"))
	var civ := CLOTH.has(kind)
	for node in meshes:
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if civ and ARMOUR.any(func(p): return nm.begins_with(p)):
			mi.visible = false
		elif (kind == "arquero_colina" and (nm == "knight_sword" or nm.begins_with("knight_shield"))) or (kind == "soldado_colina" and nm == "knight_cloak"):
			mi.visible = false
		if civ and (nm == "knight_suit" or nm == "knight_gauntlets"): # de paisano: calzas y guantes de cuero
			for i in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(i) as StandardMaterial3D
				if m != null:
					m.albedo_texture = null
					m.albedo_color = Color(0.36, 0.25, 0.16) if nm == "knight_gauntlets" else Color(0.2, 0.19, 0.2)
					m.metallic = 0.0
					m.roughness = 0.9
					m.metallic_texture = null
					m.roughness_texture = null
		if nm in ["knight_surcoat", "knight_cloak", "knight_shield"]:
			for i in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(i) as StandardMaterial3D
				if m == null or m.albedo_texture == null:
					continue
				if civ:
					m.albedo_texture = null
					m.albedo_color = CLOTH[kind]
				elif kind in SOLDIERS:
					m.albedo_texture = green(m.albedo_texture)
	ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf() * ap.get_animation("idle").length, true)
	cv.set_meta("skin", "armadura")
	cv.set_meta("dragon_glb", {"rig": load("res://scripts/game/knight_rig.gd"), "ap": ap, "model": model, "meshes": meshes,
		"flashing": false, "classic_flash": null, "cur": "idle", "dead": false, "action": 0.0, "hold": -1.0,
		"atk": INF, "hp": INF, "flash": 0.0, "yaw": INF, "turn": 0.0, "fight": 0.0, "tr": {}, "nswing": 0, "sims": sims})
	return model


## El arco del arquero (creature_visual.gd, ya con el modelo colgado de cv).
static func arm_archer(cv: Node3D) -> void:
	var bow: Node3D = load("res://scripts/game/orc_bow.gd").attach(cv, "dragon_glb")
	if bow != null:
		cv.props["bow"] = bow


## La tela roja del capitán, en el verde de la colina (se cambian el rojo y el verde solo donde manda el rojo).
static func green(tex: Texture2D) -> Texture2D:
	if not _green.has(tex):
		var img := tex.get_image()
		if img == null:
			return tex
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.resize(mini(512, img.get_width()), mini(512, img.get_height()))
		img.convert(Image.FORMAT_RGBA8)
		var d := img.get_data()
		for i in range(0, d.size(), 4):
			var r := d[i]
			var g := d[i + 1]
			if r * 2 > g * 3 and r * 2 > d[i + 2] * 3:
				d[i] = g
				d[i + 1] = int(r * 0.8)
		var out := Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)
		out.generate_mipmaps()
		_green[tex] = ImageTexture.create_from_image(out)
	return _green[tex]


## Casco y color de pelo según el id; el capitán se queda como está.
static func style(cv: Node3D, s: Dictionary, id) -> void:
	var kind := String(cv.get("kind"))
	if kind == "caballero_colina":
		return
	var h := String(id).md5_text().left(6).hex_to_int()
	var helmed := kind == "guardia_colina" or (kind in SOLDIERS and h % 3 != 0)
	for node in s.meshes:
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if nm == "knight_helm":
			mi.visible = helmed
		elif nm == "knight_hair":
			mi.visible = not helmed # bajo el yelmo no se ve (y son muchos triángulos)
		if mi.material_override is ShaderMaterial and (nm == "knight_hair" or nm == "knight_beard"):
			(mi.material_override as ShaderMaterial).set_shader_parameter("tint", HAIRS[(h >> 4) % HAIRS.size()])


static func gait_for(sp: float, sc: float) -> String:
	if sp <= 0.12:
		return "idle"
	var k := sp / maxf(0.01, sc * MODEL_SCALE)
	if k >= (JOG_SPEED + RUN_SPEED) * 0.5:
		return "run"
	if k >= (WALK_SPEED + JOG_SPEED) * 0.5:
		return "jog"
	return "walk"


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
	if not s.has("styled") and o.has("id"):
		s.styled = true
		style(cv, s, o.id)
	if cv.is_inside_tree():
		var cam := cv.get_viewport().get_camera_3d()
		if cam != null:
			var near := cam.global_position.distance_squared_to(cv.global_position) < SPRING_FAR * SPRING_FAR
			for sim in s.sims:
				if (sim as SpringBoneSimulator3D).active != near:
					(sim as SpringBoneSimulator3D).active = near
	if (s.tr as Dictionary).is_empty() and o.has("id"):
		s.tr = load("res://scripts/game/elf_rig.gd").traits(o.id) # ritmo, retardo, tajo preferido, reacción
	var tr: Dictionary = s.tr if not (s.tr as Dictionary).is_empty() else load("res://scripts/game/elf_rig.gd").traits("?")
	var hp := float(o.get("hp", 1.0))
	if bool(o.get("dead", false)) or hp <= 0.0 or String(o.get("tkv", "")) != "":
		if not s.dead:
			s.dead = true
			_play(s, "death", 0.12, 1.0, 0.0)
		ap.advance(dt)
		return
	if s.dead:
		s.merge({"dead": false, "hp": INF, "flash": 0.0, "atk": INF, "hold": -1.0}, true)
		_play(s, "idle", 0.0, 1.0, 0.0)
	var af := int(o.get("af", 0)) # duelo (melee_pose.gd): 1 en guardia, 2 cargando el tajo
	var atk := float(o.get("atk", 0.0))
	var flash := float(o.get("flash", 0.0))
	var hit: bool = flash > float(s.flash) + 0.05 or (s.hp != INF and hp < float(s.hp))
	var swing: bool = (s.atk != INF and atk > float(s.atk) + 0.2) or (float(s.hold) >= 0.0 and (af & 3) == 0)
	var yaw := cv.rotation.y
	var turn := wrapf(yaw - float(s.yaw), -PI, PI) / dt if s.yaw != INF and dt > 0.0 else 0.0
	s.turn = lerpf(float(s.turn), turn, minf(1.0, dt * 8.0))
	s.action = maxf(0.0, float(s.action) - dt)
	s.fight = maxf(0.0, float(s.fight) - dt)
	if swing or hit or (af & 3) != 0:
		s.fight = FIGHT_T
	var hold := WINDUP_AT if (af & 2) else (GUARD_AT if (af & 1) else -1.0)
	if swing:
		var n := int(s.nswing)
		s.nswing = n + 1
		var clip: String = SWINGS[(tr.order as Array)[n % 3]] if float(s.hold) < WINDUP_AT - 0.01 else "attack"
		var from := WINDUP_AT if clip == "attack" and float(s.hold) >= WINDUP_AT - 0.01 else 0.0
		var speed := float(tr.tempo) * (1.0 + 0.1 * sin(float(n) * 2.3))
		_play(s, clip, 0.08, speed, from)
		s.action = (ap.get_animation(clip).length - from) / maxf(0.1, speed)
		s.hold = -1.0
	elif hold == GUARD_AT:
		if hit:
			_play(s, "block", 0.12, 1.0) # para el golpe con el escudo
		else:
			_play(s, "guard", 0.15, 1.0)
		s.hold = hold
		s.action = 0.0
	elif hold >= 0.0:
		_play(s, "attack", 0.12, 0.0, hold if s.cur != "attack" or absf(float(s.hold) - hold) > 0.01 else -1.0)
		s.hold = hold
		s.action = 0.0
	elif hit:
		_play(s, "hit", 0.06, 1.0 / float(tr.stagger), 0.0)
		s.action = ap.get_animation("hit").length * float(tr.stagger)
	elif float(s.action) <= 0.0:
		var sc := absf(cv.scale.x)
		var g := gait_for(sp, sc)
		if g != "idle":
			var base: float = {"walk": WALK_SPEED, "jog": JOG_SPEED, "run": RUN_SPEED}[g]
			_play(s, g, 0.22, sp / (maxf(0.01, sc) * MODEL_SCALE * base) * float(tr.gait))
		elif absf(float(s.turn)) > 0.35 and ap.has_animation("turn_l"):
			_play(s, "turn_l" if float(s.turn) > 0.0 else "turn_r", 0.2, clampf(absf(float(s.turn)) / TURN_SPEED, 0.5, 2.0))
		elif float(o.get("angry", 0.0)) > 0.0 or float(s.fight) > 0.0:
			_play(s, "guard", 0.25, 1.0)
		else:
			_play(s, "idle", 0.25, float(tr.idle_speed))
	s.atk = atk
	s.hp = hp
	s.flash = flash
	s.yaw = yaw
	ap.advance(dt)
	if s.has("bow"):
		load("res://scripts/game/orc_bow.gd").pose(cv, o, dt)
