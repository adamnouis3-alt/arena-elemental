## Mounted horse photographic PBR. At most one coat set is held by this
## object; normal/roughness/AO are shared with other active HQ assignments.
extends RefCounted

const ROOT_DIR := "res://assets/horse4/"
static var _common := {}
static var _coat_maps := {}
static var _coat_recent: Array[String] = []
static var _requests := {}
var _id := ""
var _base: StandardMaterial3D
var _ready_material: StandardMaterial3D

static func _fetch(path: String, common: bool) -> Texture2D:
	if _common.has(path):
		return _common[path] as Texture2D
	if _coat_maps.has(path):
		_coat_recent.erase(path)
		_coat_recent.append(path)
		return _coat_maps[path] as Texture2D
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	if not _requests.has(path):
		var err := ResourceLoader.load_threaded_request(path,"Texture2D",false,ResourceLoader.CACHE_MODE_IGNORE)
		if err != OK: return null
		_requests[path] = true
	var load_status := ResourceLoader.load_threaded_get_status(path)
	if load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return null
	_requests.erase(path)
	if load_status != ResourceLoader.THREAD_LOAD_LOADED: return null
	var tex := ResourceLoader.load_threaded_get(path) as Texture2D
	if tex != null:
		if common:_common[path] = tex
		else:
			_coat_maps[path]=tex
			_coat_recent.append(path)
			while _coat_recent.size()>3: _coat_maps.erase(_coat_recent.pop_front())
	return tex

func _drain_invalid() -> void:
	for path in _requests.keys():
		if "/coats_hq/" in path and path != ROOT_DIR+"coats_hq/%s.webp" % _id:
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED: ResourceLoader.load_threaded_get(path)
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS: _requests.erase(path)

func step(body: MeshInstance3D, id: String, enabled: bool) -> void:
	if not is_instance_valid(body): return
	var want := id if enabled else ""
	if want.is_empty() and _id.is_empty(): return
	if want != _id:
		if _ready_material != null and body.get_surface_override_material(0) == _ready_material:
			body.set_surface_override_material(0,_base)
		_ready_material = null
		_base = null
		_id = want
	if not enabled or id.is_empty() or _ready_material != null: return
	var n := _fetch(ROOT_DIR+"hq-normal.png",true)
	var orm := _fetch(ROOT_DIR+"hq-orm.webp",true)
	# Queuing the coat only after shared maps prevents reloading it while
	# the two maps are still being uploaded.
	if n==null or orm==null:return
	var color_map := _fetch(ROOT_DIR+"coats_hq/%s.webp" % id,false)
	if color_map == null: return
	_base = body.get_active_material(0) as StandardMaterial3D
	if _base == null: return
	var mat := _base.duplicate() as StandardMaterial3D
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = color_map
	mat.metallic = 0.0
	mat.metallic_specular = .34
	mat.roughness = 1.0
	mat.roughness_texture = orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.ao_enabled = true
	mat.ao_light_affect = .18
	mat.ao_texture = orm
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.normal_enabled = true
	mat.normal_texture = n
	mat.normal_scale = .66
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_ready_material = mat
	body.set_surface_override_material(0,mat)
