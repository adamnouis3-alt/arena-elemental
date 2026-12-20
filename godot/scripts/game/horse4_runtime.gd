## Visual-only Horse4 for Planta 1. The native mount owns simulation, rider,
## terrain and fallback. One shared skinned scene, coat textures on demand.
extends RefCounted

const ElfHair = preload("res://elf_preview/hair.gdshader")
const HorseLinks = preload("res://scripts/game/horse4_gait_links.gd")
const HorsePhoto = preload("res://scripts/game/horse4_photo_material.gd")
const TailPhysics = preload("res://scripts/game/horse4_tail_physics.gd")
const PATH := "res://assets/horse4/Horse4-runtime.glb"
const COAT_DATA := [{"id": "Castano", "hair": [0.086, 0.034, 0.016, 1.0]}, {"id": "Marfil", "hair": [0.64, 0.609, 0.539, 1.0]}, {"id": "Obsidiana", "hair": [0.013, 0.014, 0.017, 1.0]}, {"id": "Palomino", "hair": [0.65, 0.571, 0.429, 1.0]}, {"id": "Bahia", "hair": [0.03, 0.018, 0.012, 1]}, {"id": "Dapple", "hair": [0.3, 0.29, 0.26, 1]}, {"id": "Ruano", "hair": [0.028, 0.037, 0.045, 1.0]}, {"id": "Tambor", "hair": [0.09, 0.049, 0.027, 1]}]
const LABELS := {"Castano":"Castaño","Marfil":"Marfil","Obsidiana":"Obsidiana","Palomino":"Palomino","Bahia":"Bahía","Dapple":"Tordo moteado","Ruano":"Ruano","Tambor":"Tambor"}
# X is barrel width, Y is stature and Z is body length. Scale starts at hoof
# level and includes the native saddle/rig, never the player or collision.
const BUILDS := {
	"Castano": Vector3(1.,1.,1.), "Marfil": Vector3(.91,.90,.94),
	"Obsidiana": Vector3(1.16,1.07,1.04), "Palomino": Vector3(.91,.94,.98),
	"Bahia": Vector3(1.02,1.01,1.06), "Dapple": Vector3(1.06,1.06,1.02),
	"Ruano": Vector3(.94,.96,.95), "Tambor": Vector3(1.24,1.13,1.09),
}
const CYCLE := [&"walk",&"trot",&"canter",&"gallop",&"idle"]
const CLIP_HZ := {"walk":.96,"trot":1.55,"canter":1.78,"gallop":2.24}
const SIZE_FIT := 1.38
const CLIP_AIR_IN := 1.295
const CLIP_AIR_OUT := 1.934
const CLIP_RECOVER := 2.245

static var template: PackedScene
static var _loading := false
static var _bad := false
static var _materials: Dictionary = {}
static var _recent: Array[String] = []
static var selection: Dictionary = {}
static var _next_coat_default := 0

var actor: Node3D
var player: AnimationPlayer
var head_index := -1
var skin: Skeleton3D
var tail_physics: TailPhysics
var _photo_body: MeshInstance3D
var _photo := HorsePhoto.new()
var build_ratio := Vector3.ONE
var _native_root_scale := Vector3.ONE
var _scale_known := false
var _active: StringName = &""
var _last_air := false
var _air_t := 0.0
var _recover := -1.0
var _coat := ""
var _last_id := ""
var _slope := 0.0
var _hidden := false
var _gait_speed := -1.0
var _turn_bank := 0.0
var _mounted_pace := -1.0
var _mounted_gait: StringName = &"idle"

static func enabled() -> bool:
	return not _bad and not OS.get_cmdline_user_args().has("--caballo-original") and (ResourceLoader.exists(PATH, "PackedScene") or (OS.has_feature("editor") and FileAccess.file_exists(PATH)))

static func _manifest() -> Array:
	return COAT_DATA

static func next_for(id: String) -> String:
	var info := _manifest()
	if not enabled() or info.is_empty(): return ""
	var index := (selected_for(id, true) + 1) % info.size()
	selection[id] = index
	return String(LABELS.get(String(info[index].id), info[index].id))

static func selected_for(id: String, _mounted: bool) -> int:
	var n := _manifest().size()
	if n == 0: return 0
	if selection.has(id):return int(selection[id]) % n
	return int(abs(hash(id))) % n

static func _source() -> PackedScene:
	if _bad or not enabled(): return null
	if template != null: return template
	if ResourceLoader.exists(PATH, "PackedScene"):
		if not _loading:
			var err := ResourceLoader.load_threaded_request(PATH, "PackedScene")
			_loading = err == OK
		if _loading:
			var status := ResourceLoader.load_threaded_get_status(PATH)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return null
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				template = ResourceLoader.load_threaded_get(PATH) as PackedScene
			_loading = false
			if template != null: return template
	# Raw import makes a clean downloaded project playable without an editor
	# cache. Do it once, never once per animal or coat.
	if not OS.has_feature("editor"):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(PATH, state) != OK:
		_bad = true
		push_warning("Horse4 could not be opened; using native horses.")
		return null
	var generated := doc.generate_scene(state, 60, false, false) as Node3D
	if generated == null:
		_bad = true
		return null
	template = PackedScene.new()
	var success := template.pack(generated) == OK
	generated.free()
	if not success:
		template = null
		_bad = true
	return template

func _mount(parent: Node3D) -> bool:
	if is_instance_valid(actor): return true
	var scene := _source()
	if scene == null: return false
	var node := scene.instantiate() as Node3D
	if node == null: return false
	var ap := node.find_children("*","AnimationPlayer",true,false)
	var bones := node.find_children("*","Skeleton3D",true,false)
	if ap.is_empty() or bones.is_empty():
		node.free()
		_bad = true
		return false
	actor = node
	player = ap[0] as AnimationPlayer
	skin = bones[0] as Skeleton3D
	_photo_body=actor.find_child("Horse",true,false) as MeshInstance3D
	head_index = skin.find_bone("head")
	actor.name = "Horse4"
	actor.rotation.y = PI
	actor.scale = Vector3.ONE * SIZE_FIT
	# Register real materials before the global cel converter sees the meshes.
	for piece: GeometryInstance3D in actor.find_children("*","GeometryInstance3D",true,false):
		piece.set_meta("no_toon",true)
		piece.set_meta("no_outline",true)
	parent.add_child(actor)
	tail_physics=TailPhysics.new()
	tail_physics.name="TailDynamics"
	tail_physics.configure(skin)
	skin.add_child(tail_physics)
	for k in CYCLE:
		if player.has_animation(k):
			player.get_animation(k).loop_mode = Animation.LOOP_LINEAR
	return true

static func _mats_for(id: String, info: Dictionary, body: Material, hair: Material, brush: Material) -> Dictionary:
	if _materials.has(id):
		_recent.erase(id)
		_recent.append(id)
		return _materials[id]
	var path := "res://assets/horse4/coats/%s.webp" % id
	var tex: Texture2D
	if ResourceLoader.exists(path, "Texture2D"):
		tex = ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	elif OS.has_feature("editor"):
		var img := Image.new()
		if img.load(path) == OK:
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex == null: return {}
	var body_color := body.duplicate() as StandardMaterial3D if body != null else null
	var hair_color := hair.duplicate() as StandardMaterial3D if hair != null else null
	var brush_color := brush.duplicate() as StandardMaterial3D if brush != null else null
	if body_color != null:
		body_color.albedo_texture = tex
		body_color.albedo_color = Color.WHITE
	var k: Array = info.hair
	var rgb := Color(float(k[0]),float(k[1]),float(k[2]),1.0).linear_to_srgb()
	for mat in [hair_color,brush_color]:
		if mat == null: continue
		mat.albedo_color = rgb
		mat.vertex_color_use_as_albedo = mat == hair_color
	var out := {"body":body_color,"hair":hair_color,"brush":brush_color}
	_materials[id] = out
	_recent.append(id)
	while _recent.size() > 3:
		_materials.erase(_recent.pop_front())
	return out

func _recoat(index: int) -> void:
	var all := _manifest()
	if all.is_empty(): return
	var info: Dictionary = all[index]
	var id := String(info.id)
	if id == _coat: return
	var main_body: MeshInstance3D
	var hair: MeshInstance3D
	var brush: MeshInstance3D
	for child in actor.find_children("*","MeshInstance3D",true,false):
		var mi := child as MeshInstance3D
		var nm := String(mi.name).to_lower()
		if nm == "leg_feathers":
			mi.visible = id == "Tambor"
			var feather_material := mi.mesh.surface_get_material(0) as StandardMaterial3D
			if feather_material != null: feather_material.vertex_color_use_as_albedo = true
		if nm == "horse": main_body = mi
		elif nm == "tail" and hair == null: hair = mi
		elif "dock_brush" in nm: brush = mi
	if main_body == null or hair == null: return
	var m := _mats_for(id, info, main_body.mesh.surface_get_material(0), hair.mesh.surface_get_material(0), brush.mesh.surface_get_material(0) if brush != null else null)
	if m.is_empty(): return
	if m.body != null: main_body.set_surface_override_material(0,m.body)
	for child in actor.find_children("*","MeshInstance3D",true,false):
		var mi := child as MeshInstance3D
		var nm := String(mi.name).to_lower()
		if mi.mesh == null: continue
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null: continue
			var name0 := base.resource_name.to_lower()
			if "elfribbons" in name0:
				if not m.has(name0):
					var groom:=ShaderMaterial.new()
					groom.shader=ElfHair
					var tint0: Color = m.hair.albedo_color
					groom.set_shader_parameter("tint",tint0.darkened(.105))
					groom.set_shader_parameter("root_tint",tint0.darkened(.23))
					groom.set_shader_parameter("albedo_tex",base.albedo_texture)
					groom.set_shader_parameter("root_len",.14 if nm=="tail" else .19)
					groom.set_shader_parameter("onda",0.)
					groom.set_shader_parameter("push_cuerpo",0.)
					groom.set_shader_parameter("fitted_hair",false)
					groom.set_shader_parameter("borde_cara",0.)
					groom.set_shader_parameter("breeze",0.)
					groom.set_shader_parameter("sheen",.065)
					m[name0]=groom
				mi.set_surface_override_material(i,m[name0])
			elif "brushedroots" in name0:
				if not m.has(name0):
					var groom := base.duplicate() as StandardMaterial3D
					groom.albedo_color=m.hair.albedo_color
					groom.vertex_color_use_as_albedo=true
					groom.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					groom.anisotropy_enabled=true
					groom.anisotropy=.53
					m[name0]=groom
				mi.set_surface_override_material(i,m[name0])
			elif "dock_brush" in nm and m.brush != null:
				mi.set_surface_override_material(i,m.brush)
			elif (nm == "mane" or nm == "tail" or nm.begins_with("mane_") or nm == "tail_dock_hair") and m.hair != null:
				mi.set_surface_override_material(i,m.hair)
			elif name0.begins_with("horse4_soft_lip_pigment") or name0.begins_with("horse4_tongue_muted_rose"):
				base.vertex_color_use_as_albedo = true
	_coat = id

func _activate_clip(k: StringName, fade: float) -> void:
	if not player.has_animation(k): k = &"idle"
	if k == _active: return
	var phase := -1.0
	var key := String(_active) + ":" + String(k)
	if HorseLinks.PHASE_LINKS.has(key) and player.has_animation(_active):
		var length0 := player.get_animation(_active).length
		if length0 > .01:
			var frac := fposmod(player.current_animation_position/length0,1.0)
			var link: Array = HorseLinks.PHASE_LINKS[key]
			phase=float(link[clampi(roundi(frac*float(link.size())),0,link.size()-1)])
	_active = k
	player.play(k,fade)
	if phase>=0.0:
		player.seek(phase*player.get_animation(k).length,false)

func _seek_jump(time: float) -> void:
	if not player.has_animation(&"jump"): return
	_activate_clip(&"jump", 0.06)
	player.pause()
	player.seek(time,true)

func step(parent: Node3D, native_body: MeshInstance3D, native_tack: MeshInstance3D, speed: float, dt: float, gait: String, entity: Dictionary, slope: float, rear: bool) -> void:
	var mounted := bool(entity.get("mounted_visual",false))
	if not enabled(): return
	if not _scale_known:
		_native_root_scale=parent.scale
		_scale_known=true
	var id := String(entity.get("id","horse4"))
	var i := selected_for(id,mounted)
	var target: Vector3 = BUILDS.get(String(COAT_DATA[i].id),Vector3.ONE)
	if not bool(entity.get("air",false)):
		build_ratio=build_ratio.lerp(target,1.-exp(-maxf(dt,0.)*9.5))
	parent.scale=_native_root_scale*build_ratio
	# The native render remains a cheap far-distance representation. Only
	# near horses or the active mount get the detailed shared rig.
	var camera := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	var distance2 := camera.global_position.distance_squared_to(parent.global_position) if camera!=null else INF
	if not mounted and DisplayServer.get_name() != "headless":
		if distance2 > (42.0 if _hidden else 36.0)**2:
			if actor != null:actor.hide()
			if tail_physics != null:tail_physics.set_visible_motion(false)
			_photo.step(_photo_body,_coat,false)
			native_body.show()
			_hidden = false
			return
	if not _mount(parent):
		native_body.show()
		return
	actor.show()
	native_body.hide()
	_hidden = true
	_recoat(i)
	_photo.step(_photo_body,_coat,mounted or distance2 < 324.0)
	var air := bool(entity.get("air",false))
	if tail_physics != null:
		tail_physics.set_visible_motion(true)
		tail_physics.speed_mps=speed
		tail_physics.jumping=air or _last_air or _recover>=0.0
		tail_physics.track_terrain=not air and not rear
		tail_physics.terrain_y=parent.global_position.y
	var instant_speed := speed / maxf(.1, parent.global_transform.basis.get_scale().x) if parent.is_inside_tree() else speed
	_gait_speed=instant_speed if _gait_speed<0.0 else lerpf(_gait_speed,instant_speed,1.0-exp(-maxf(dt,0.)*9.0))
	var local_speed := _gait_speed
	_slope = lerpf(_slope,clampf(slope,-.23,.23),1.0-exp(-maxf(dt,0.0)*9.0))
	actor.rotation.x = _slope * .63 if not air else 0.0
	# Bank gently under lateral acceleration, not under raw input. The
	# same transform carries the saddle, bridle, stirrups and rider.
	var turn_rate := float(entity.get("mounted_turn_rate", 0.0))
	var roll := clampf(turn_rate * speed * .016, -.135, .135) if mounted and not air and not rear else 0.
	_turn_bank = lerpf(_turn_bank, roll, 1.0-exp(-maxf(dt,0.)*9.0))
	actor.rotation.z = _turn_bank
	actor.position.y = .008
	if air and player.has_animation(&"jump"):
		if not _last_air:
			_air_t = 0.0
			_recover = -1.0
		_air_t += dt
		var p := clampf(_air_t/.68,0.0,1.0)
		_seek_jump(lerpf(CLIP_AIR_IN,CLIP_AIR_OUT,p))
		# Physics already lifts the mount. Trim a little of the authored
		# COM arc without touching the actual collision or rider.
		actor.position.y -= .10 * sin(p*PI)
		_last_air = true
		return
	if _last_air: _recover = 0.0
	_last_air = false
	if _recover >= 0.0 and player.has_animation(&"jump"):
		_recover += dt
		if _recover < .26:
			_seek_jump(lerpf(CLIP_AIR_OUT,CLIP_RECOVER,_recover/.26))
			return
		_recover = -1.0
	var clip := &"rear" if rear else StringName(gait) if gait != "stand" else &"idle"
	if mounted and id == "horse4_aurora_playtest" and not rear:
		# Pick the gait from world speed, not coat width. Keep the
		# current gait through small speed fluctuations on rough terrain.
		_mounted_pace = speed if _mounted_pace < 0. else lerpf(_mounted_pace, speed, 1.-exp(-dt*12.))
		clip = _choose_mounted_gait(_mounted_pace)
		_mounted_gait = clip
	elif clip == &"gallop" and local_speed < (9.5 if _active == &"gallop" else 10.5):
		clip = &"canter"
	_activate_clip(clip,.17)
	var desired_rate := 1.0
	if clip == &"rear":
		desired_rate=1.45
	elif CLIP_HZ.has(clip):
		var len0 := player.get_animation(_active).length
		desired_rate=clampf(float(CLIP_HZ[clip])*len0 * (.86+local_speed*.024),.69,1.40)
	player.speed_scale=lerpf(player.speed_scale,desired_rate,1.0-exp(-maxf(dt,0.)*10.0))
	# Old tack, stirrups, seat and controls remain on their native
	# skeleton. Only the original hide renderer is hidden above.


func _choose_mounted_gait(pace: float) -> StringName:
	if pace >= (10.4 if _mounted_gait == &"gallop" else 11.6):
		return &"gallop"
	if pace >= (7.5 if _mounted_gait in [&"canter", &"gallop"] else 8.4):
		return &"canter"
	if pace >= (3.4 if _mounted_gait in [&"trot", &"canter", &"gallop"] else 4.1):
		return &"trot"
	if pace >= (.22 if _mounted_gait != &"idle" else .45):
		return &"walk"
	return &"idle"
