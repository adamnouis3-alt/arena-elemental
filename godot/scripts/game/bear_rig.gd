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

const SKIN_ROUGH_PATH:="res://assets/oso_nuevo/valley_bear_skin_rough.png"
const EYE_PALETTE_PATH:="res://assets/oso_nuevo/valley_bear_eye_palette.png"
const MOUTH_COLOR_PATH:="res://assets/oso_nuevo/valley_bear_mouth.png"
const MOUTH_ROUGH_PATH:="res://assets/oso_nuevo/valley_bear_mouth_rough.png"
const ValleyPace:=preload("res://scripts/game/valley_animal_pace.gd")
const VALLEY_GROOM:=preload("res://scripts/game/valley_wolf_fur.gdshader")
const ValleyFur:=preload("res://scripts/game/valley_fur_cards.gd")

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
	var natural:=bool(cv.get_meta("valley_natural_fauna",false))
	var natural_eyes:=natural and not bool(cv.get_meta("oso_primordial",false)) and not OS.get_cmdline_user_args().has("--ojos-fauna-base")
	for node in meshes:
		var mi := node as MeshInstance3D
		if natural and mi.mesh is ArrayMesh:
			var hair_index:=-1
			var skin_index:=-1
			for i in mi.mesh.get_surface_count():
				var sm:=mi.get_active_material(i)
				if sm==null: continue
				if sm.resource_name=="bear_hairs": hair_index=i
				if sm.resource_name=="bear_skin": skin_index=i
			if hair_index>=0 and skin_index>=0:
				mi.mesh=ValleyFur.coat_mesh(mi.mesh,mi.mesh,hair_index,skin_index,.31)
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
			if natural:
				# Color, normales y ORM horneados se mantienen; solo afinamos su respuesta a la luz.
				m.metallic=0.
				m.emission_enabled=false
				match mname:
					"bear_skin":
						m.albedo_color*=Color("#d4cfc5")
						m.normal_scale=.95
						m.roughness=1.
						m.metallic_specular=.24
						if ResourceLoader.exists(SKIN_ROUGH_PATH):
							m.roughness_texture=load(SKIN_ROUGH_PATH)
							m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
					"bear_hairs":
						m.albedo_color*=Color("#e7dccb")
						m.alpha_scissor_threshold=.62
						m.roughness=.95
						m.metallic_specular=.15
					"bear_eye":
						m.albedo_color*=Color("#d9c7ab")
						m.roughness=.19
						m.metallic_specular=.28
						if natural_eyes and ResourceLoader.exists(EYE_PALETTE_PATH):
							# Solo el ojo usa este palet; la piel del párpado y la boca conservan los suyos.
							m.albedo_texture=load(EYE_PALETTE_PATH)
							m.roughness=.24
							m.metallic_specular=.23
					"bear_mouth":
						m.roughness=1.
						m.metallic_specular=.22
						if ResourceLoader.exists(MOUTH_COLOR_PATH) and ResourceLoader.exists(MOUTH_ROUGH_PATH):
							m.albedo_texture=load(MOUTH_COLOR_PATH)
							m.roughness_texture=load(MOUTH_ROUGH_PATH)
							m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
					"bear_claw":
						m.albedo_color*=Color("#cca882")
						m.roughness=.78
						m.metallic_specular=.15
			var finish:Material=m
			if natural and mname=="bear_hairs" and source.albedo_texture!=null:
				var coat:=ShaderMaterial.new()
				coat.shader=VALLEY_GROOM
				coat.resource_name="bear_hairs"
				coat.set_shader_parameter("coat_tex",source.albedo_texture)
				coat.set_shader_parameter("coat_tint",Color("#cfcbbe"))
				coat.set_shader_parameter("ursid",true)
				coat.set_meta("valley_bear_coat",true)
				finish=coat
			finish.set_meta("toon", toon)
			mi.set_surface_override_material(surface, finish)
			mats.append(finish)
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
		var natural_pace:bool=bool(cv.get_meta("valley_natural_fauna",false)) and not o.get("oso_primordial",false) and not o.get("boss",false) and not o.get("ridden",false) and not o.get("tame",false) and not OS.get_cmdline_user_args().has("--locomocion-fauna-base")
		if natural_pace:
			var gait:=ValleyPace.bear(String(s.cur),sp/sc)
			var clip:="idle" if gait<0 else ("walk" if gait==0 else "run")
			var speed:=1. if gait<0 else clampf(sp/(sc*(WALK_SPEED if gait==0 else RUN_SPEED)),.15,2.80)
			_play(s,clip,ValleyPace.blend(String(s.cur),clip,1.),speed)
		else:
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


## Only this render subtree leans; locomotion, body collider, simulation and bone animations stay untouched.
static func fit_wild_ground(cv:Node3D,o:Dictionary,ground:Callable,dt:float) -> void:
	var state:Dictionary=cv.get_meta("dragon_glb",{})
	if state.is_empty() or state.rig!=load("res://scripts/game/bear_rig.gd"): return
	var model:=state.model as Node3D
	var b:=Basis.IDENTITY
	var y:=0.
	var at:=cv.global_position
	var unit:=absf(cv.scale.x)
	var on_ground:=float(ground.call(at.x,at.z,at.y))
	var calm:bool=state.cur=="idle" and int(o.get("pose",0))==0 and float(o.get("atk",0.))<.04 and float(o.get("flash",0.))<.02 and float(o.get("mv",0.))<.16
	if calm and not o.get("dead",false) and not o.get("boss",false) and not o.get("ridden",false) and not o.get("tame",false) and absf(at.y-on_ground)<.14 and unit>.1:
		var frame:=Basis(Vector3.UP,cv.rotation.y)
		var contacts:=PackedFloat32Array()
		for q in [Vector3(-.25,0.,.66),Vector3(.25,0.,.66),Vector3(-.25,0.,-.61),Vector3(.25,0.,-.61)]:
			var p:Vector3=at+frame*(q*unit)
			contacts.append(float(ground.call(p.x,p.z,at.y))-at.y)
		var grad_x:=(contacts[1]+contacts[3]-contacts[0]-contacts[2])/(1.00*unit)
		var grad_z:=(contacts[0]+contacts[1]-contacts[2]-contacts[3])/(2.54*unit)
		var cross_bias:=absf(contacts[0]+contacts[3]-contacts[1]-contacts[2])
		if cross_bias<.16*unit and Vector2(grad_x,grad_z).length()<.73:
			var up:=Vector3(-grad_x,1.,-grad_z).normalized()
			var front:=(Vector3.BACK-up*up.dot(Vector3.BACK)).normalized()
			b=Basis(up.cross(front),up,front)
			y=clampf((contacts[0]+contacts[1]+contacts[2]+contacts[3])/(4.*unit)-.025*grad_z,-.21,.21)
	var factor:=1.-exp(-10.*maxf(dt,0.))
	if not calm:
		factor=1.
	model.basis=model.basis.orthonormalized().slerp(b,factor).scaled_local(Vector3.ONE*MODEL_SCALE)
	model.position.y=lerpf(model.position.y,y,factor)
