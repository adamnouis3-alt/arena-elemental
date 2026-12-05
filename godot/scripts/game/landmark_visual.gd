## Visual of a landmark placed by scripts/world/landmarks.gd (not in the reference).
## Castell de Sant Ferran: instantiates assets/sant_ferran/castle.glb with Landmarks.model_transform(L)
## (scaled, turned and sheared onto the best-fit plane of the ground), replaces the GLB's grey placeholder
## materials (one per material key: stone, brick, dressed, rubble, cap, render, joinery, plaster, floorIn,
## roof, void, paving) with DRAPE_SHADER (flat colour + the drape field of landmarks.gd added to each
## vertex's world y, so the castle follows the terrain; world_vertex_coords, so the shadow pass drapes
## too; plain GLSL ES 3 for the Compatibility renderer), casts shadows, and adds a billboard sign
## "Castillo de Sant Ferran" over the gate (letters ~3.8 m: readable from ~120 m).
## Model and collider outline: see assets/sant_ferran/LICENSE.md (contains OpenStreetMap data, ODbL).
extends Node3D

const Landmarks := preload("res://scripts/world/landmarks.gd")
const MODEL_PATH := "res://assets/sant_ferran/castle.glb"

## Colours per material key of the GLB (sRGB), after the photographs listed in the model's SOURCES.md:
## dark grey-brown rubble escarps, pale dressed cordons/corners, brick parapets, rendered barracks.
const COLORS := {
	"stone": Color("#7a6e5f"),
	"rubble": Color("#6b6155"),
	"dressed": Color("#b8aa8e"),
	"brick": Color("#94503a"),
	"cap": Color("#a39780"),
	"render": Color("#c9b99c"),
	"plaster": Color("#d6ccba"),
	"joinery": Color("#4f3a28"),
	"floorIn": Color("#6a625a"),
	"roof": Color("#9c4f33"),
	"void": Color("#141210"),
	"paving": Color("#8d8576"),
}

const DRAPE_SHADER := """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float roughness = 0.92;
uniform sampler2D drape : filter_linear, repeat_disable;
uniform vec4 drape_rect = vec4(0.0, 0.0, 1.0, 1.0);
void vertex() {
	vec2 uv = (VERTEX.xz - drape_rect.xy) * drape_rect.zw;
	VERTEX.y += textureLod(drape, uv, 0.0).r;
}
void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
}
"""

var model: Node3D = null
var drape_tex: ImageTexture = null
var _shader: Shader = null
var sign_label: Label3D = null
var mesh_count := 0
var surface_count := 0
var L: Dictionary = {}
var _mats := {}


func build(rec: Dictionary) -> void:
	L = rec
	name = "Landmark_" + String(rec.k)
	if rec.has("drape"):
		drape_tex = ImageTexture.create_from_image(Landmarks.drape_image(rec))
	var ps := load(MODEL_PATH) as PackedScene
	if ps != null:
		model = ps.instantiate() as Node3D
	if model != null:
		model.transform = Landmarks.model_transform(rec)
		add_child(model)
		_restyle(model)
	sign_label = Label3D.new()
	sign_label.name = "Sign"
	sign_label.text = String(rec.n)
	sign_label.font_size = 96
	sign_label.pixel_size = 0.04
	sign_label.outline_size = 18
	sign_label.modulate = Color("#f4e3b5")
	sign_label.outline_modulate = Color(0.08, 0.06, 0.04, 0.9)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.double_sided = true
	sign_label.visibility_range_end = 260.0
	sign_label.visibility_range_end_margin = 20.0
	sign_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var g: Vector3 = rec.gate
	var p: Vector3 = rec.parade
	# over the gate, a little towards the parade so the sign stands above the walls
	var at := g.lerp(p, 0.15)
	sign_label.position = Vector3(at.x, maxf(g.y, p.y) + 10.0, at.z)
	add_child(sign_label)


func _mat(key: String) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = DRAPE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", COLORS.get(key, Color("#8a8070")))
	m.set_shader_parameter("roughness", 0.6 if key == "joinery" else (1.0 if key == "void" else 0.92))
	if drape_tex != null:
		m.set_shader_parameter("drape", drape_tex)
		m.set_shader_parameter("drape_rect", Landmarks.drape_rect(L))
	else: # no drape: a 1x1 zero texture
		var img := Image.create(1, 1, false, Image.FORMAT_RH)
		m.set_shader_parameter("drape", ImageTexture.create_from_image(img))
	_mats[key] = m
	return m


## Material key of a GLB node "fort|<key>|<cell>" or of its imported material name.
static func key_of(node_name: String, mat: Material) -> String:
	if mat != null and COLORS.has(mat.resource_name):
		return mat.resource_name
	var parts := node_name.split("|")
	if parts.size() >= 2 and COLORS.has(parts[1]):
		return parts[1]
	return ""


func _restyle(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mesh_count += 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				surface_count += 1
				var key := key_of(String(mi.name), mi.mesh.surface_get_material(s))
				mi.set_surface_override_material(s, _mat(key))
	for c in n.get_children():
		_restyle(c)
