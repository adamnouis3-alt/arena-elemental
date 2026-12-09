## Estilo anime 3D (cel shading) para todo el juego. No está en la referencia mundo.html.
## - `mat(color, opt)` crea un material toon (luz en 2 bandas con sombra tintada, borde de luz, brillo duro).
## - `outline(color, w)` es el contorno negro de dibujo animado (casco invertido) que va en next_pass.
## - `Converter` (nodo) convierte en tiempo de ejecución cada StandardMaterial3D sombreado del árbol de la escena
##   a su equivalente toon y sigue copiando color/emisión/alfa del original (así el código que cambia
##   `mat.albedo_color` en directo, como el broche del héroe, sigue funcionando). main.gd lo crea solo si
##   el ajuste «Estilo gráfico» (settings.gd `estilo`) es "anime".
## Funciona con el renderizador Compatibility (light() propio, sin pantalla de post-proceso).
extends RefCounted

## Ajustes globales del estilo (los usa también main.gd para el entorno)
const SHADE_TINT := Color(0.58, 0.62, 0.95) # las sombras tiran a azul/violeta, como en el anime
const OUTLINE_W := 0.012 # grosor del contorno en metros (en el mundo, sin importar la escala del modelo)
const OUTLINE_MAX_SIZE := 14.0 # mallas más grandes (terreno, agua) no llevan contorno

static var _shaders := {}
static var _outline_shader: Shader = null
static var _active := false


## Verdadero mientras el Converter está en la escena (ajuste «Estilo gráfico: Anime»).
static func active() -> bool:
	return _active


## Código del shader toon. Variantes: "o" opaco, "s" recorte alfa (hojas), "t" transparente; con "d" al final,
## doble cara (capas, hojas planas).
static func shader_code(variant: String) -> String:
	var cull := "cull_disabled" if variant.ends_with("d") else "cull_back"
	variant = variant.trim_suffix("d")
	var rm := "render_mode " + cull + ", depth_draw_opaque"
	if variant == "t":
		rm = "render_mode blend_mix, depth_draw_opaque, " + cull
	var c := "shader_type spatial;\n" + rm + ";\n"
	c += """
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = false;
uniform bool use_vcol = false;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_emission_tex = false;
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec3 shade_tint : source_color = vec3(0.58, 0.62, 0.95);
uniform float shade_k = 0.30;
uniform float rim_k = 0.35;
uniform float spec_k = 0.25;
uniform float alpha_cut = 0.5;
uniform bool triplanar = false;
uniform float tri_sharp = 1.0;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_nrm = false;
uniform float nrm_k = 1.0;
uniform float ao_k = 0.38;
uniform sampler2D ao_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_ao_tex = false;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_orm = false; // glTF ORM map: G = roughness scales the hard highlight per area (glossy horns, satin scales)
uniform float backlight_k = 0.0; // thin membranes (dragon wings) let the light through from behind
varying float spec_m;
varying vec3 tri_pos;
varying vec3 tri_nrm;
void vertex() {
	UV = UV * uv_scale.xy + uv_offset.xy;
	// proyección triplanar en espacio local (como uv1_triplanar de StandardMaterial3D)
	tri_pos = VERTEX * uv_scale + uv_offset;
	tri_nrm = pow(abs(NORMAL), vec3(tri_sharp));
	tri_nrm /= max(dot(tri_nrm, vec3(1.0)), 0.0001);
}
void fragment() {
	vec4 c = albedo;
	if (use_tex && triplanar) {
		c *= texture(tex, tri_pos.zy) * tri_nrm.x + texture(tex, tri_pos.xz) * tri_nrm.y + texture(tex, tri_pos.xy) * tri_nrm.z;
	} else if (use_tex) { c *= texture(tex, UV); }
	if (use_vcol) { c *= COLOR; }
	ALBEDO = c.rgb;
	EMISSION = emission.rgb * emission_energy;
	if (use_emission_tex) { EMISSION *= texture(emission_tex, UV).rgb; }
	EMISSION += flash.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// sky occlusion (the Compatibility renderer has no SSAO): what faces the ground sees less sky, so chins, bellies,
	// the undersides of arms and brims take less ambient light and the forms read in the shade too
	float wy = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	AO = mix(1.0 - ao_k, 1.0, smoothstep(-0.75, 0.45, wy));
	if (use_ao_tex) { AO *= texture(ao_tex, UV).r; }
	AO_LIGHT_AFFECT = 0.0;
	spec_m = 1.0;
	if (use_orm) { spec_m = clamp(1.6 - 1.8 * texture(orm_tex, UV).g, 0.15, 1.6); }
	// normal map of the source material (low-poly heads keep brow, nose and jaw detail under the bands)
	if (use_nrm && !triplanar) { NORMAL_MAP = texture(nrm_tex, UV).rgb; NORMAL_MAP_DEPTH = nrm_k; }
"""
	if variant == "s":
		c += "\tALPHA = c.a;\n\tALPHA_SCISSOR_THRESHOLD = alpha_cut;\n"
	elif variant == "t":
		c += "\tALPHA = c.a;\n"
	c += """}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	// 3 bandas: sombra tintada / media luz / luz plena (niveles calibrados con el lambert de Godot para no quemar)
	float b1 = smoothstep(0.0, 0.05, ndl);
	float b2 = smoothstep(0.42, 0.47, ndl);
	float sh = LIGHT_IS_DIRECTIONAL ? smoothstep(0.25, 0.55, ATTENUATION) : 1.0;
	float lit = b1 * sh;
	float level = mix(0.42, 0.68, b2);
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	vec3 dark = shade_tint * shade_k;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(dark, vec3(level), lit) * fall;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ALBEDO * backlight_k * clamp(-ndl, 0.0, 1.0) * fall;
	float rim = smoothstep(0.62, 0.68, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * lit;
	vec3 h = normalize(LIGHT + VIEW);
	float sp = smoothstep(0.965, 0.975, max(dot(NORMAL, h), 0.0)) * lit;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * (rim * rim_k + sp * spec_k * spec_m) * fall;
}
"""
	return c


static func shader(variant: String = "o") -> Shader:
	if not _shaders.has(variant):
		var s := Shader.new()
		s.code = shader_code(variant)
		_shaders[variant] = s
	return _shaders[variant]


const OUTLINE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
uniform vec4 line_col : source_color = vec4(0.08, 0.06, 0.12, 1.0);
uniform float width = 0.012;
void vertex() {
	// el grosor crece un poco con la distancia para que no desaparezca de lejos
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = clamp(-vp.z / 8.0, 1.0, 5.0);
	float sc = max(length(MODEL_MATRIX[1].xyz), 0.0001);
	VERTEX += NORMAL * width * d / sc;
}
void fragment() { ALBEDO = line_col.rgb; }
"""


static func outline(col: Color = Color(0.08, 0.06, 0.12), w: float = OUTLINE_W) -> ShaderMaterial:
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = OUTLINE_CODE
	var m := ShaderMaterial.new()
	m.shader = _outline_shader
	m.set_shader_parameter("line_col", col)
	m.set_shader_parameter("width", w)
	m.render_priority = -1
	return m


## Material toon nuevo. opt: tex (Texture2D), vcol (bool), emission (Color), emission_energy, alpha ("o"/"s"/"t"),
## outline (bool), outline_col (Color), shade_k, rim_k, spec_k.
static func mat(col: Color, opt: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(String(opt.get("alpha", "o")))
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("shade_tint", SHADE_TINT)
	if opt.has("tex") and opt.tex != null:
		m.set_shader_parameter("tex", opt.tex)
		m.set_shader_parameter("use_tex", true)
	if opt.get("vcol", false):
		m.set_shader_parameter("use_vcol", true)
	if opt.has("emission"):
		m.set_shader_parameter("emission", opt.emission)
		m.set_shader_parameter("emission_energy", float(opt.get("emission_energy", 1.0)))
	for k in ["shade_k", "rim_k", "spec_k"]:
		if opt.has(k):
			m.set_shader_parameter(k, float(opt[k]))
	if opt.get("outline", false):
		m.next_pass = outline(opt.get("outline_col", line_color(col)))
	return m


## Los colores casi negros se aclaran un poco (sin luz de cielo especular se verían negros del todo).
static func lift(c: Color) -> Color:
	if c.v >= 0.32:
		return c
	return Color.from_hsv(c.h, c.s * 0.9, 0.32 * 0.55 + c.v * 0.45, c.a)


## Color del contorno: el propio color, muy oscuro y algo más saturado (queda mejor que negro puro).
static func line_color(c: Color) -> Color:
	var h := c.h
	return Color.from_hsv(h, clampf(c.s * 1.2 + 0.15, 0.0, 1.0), clampf(c.v * 0.22, 0.03, 0.2))


## ¿Se puede convertir este material? Solo los StandardMaterial3D sombreados (los sin sombrear son efectos).
static func convertible(m) -> bool:
	if not (m is StandardMaterial3D):
		return false
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return false
	if m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	return true


static func variant_of(m: StandardMaterial3D) -> String:
	match m.transparency:
		BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			return "s"
		BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			return "t"
	return "o"


## Material toon equivalente a `m` (sin caché; Converter guarda la caché).
static func from_standard(m: StandardMaterial3D, with_outline: bool) -> ShaderMaterial:
	var v := variant_of(m)
	var dbl := m.cull_mode == BaseMaterial3D.CULL_DISABLED
	var opt := {"alpha": v + ("d" if dbl else ""), "vcol": m.vertex_color_use_as_albedo}
	if m.albedo_texture != null:
		opt.tex = m.albedo_texture
	if m.emission_enabled:
		opt.emission = m.emission
		opt.emission_energy = m.emission_energy_multiplier
	var t := mat(lift(m.albedo_color), opt)
	if m.emission_enabled and m.emission_texture != null: # sin esto, la emisión fuerte con textura sale blanca entera
		t.set_shader_parameter("emission_tex", m.emission_texture)
		t.set_shader_parameter("use_emission_tex", true)
	if m.normal_enabled and m.normal_texture != null:
		t.set_shader_parameter("nrm_tex", m.normal_texture)
		t.set_shader_parameter("use_nrm", true)
		t.set_shader_parameter("nrm_k", m.normal_scale)
	if m.uv1_triplanar:
		t.set_shader_parameter("triplanar", true)
		t.set_shader_parameter("tri_sharp", m.uv1_triplanar_sharpness)
	t.set_shader_parameter("uv_scale", m.uv1_scale)
	t.set_shader_parameter("uv_offset", m.uv1_offset)
	if v == "s":
		t.set_shader_parameter("alpha_cut", m.alpha_scissor_threshold)
	t.render_priority = m.render_priority
	for k in m.get_meta("toon", {}): # a material's own toon settings (spec_k, rim_k, shade_k), e.g. horse_mesh.gd
		t.set_shader_parameter(k, m.get_meta("toon")[k])
	if with_outline and v == "o" and not dbl: # las piezas de doble cara (capas) no llevan contorno
		t.next_pass = outline(line_color(m.albedo_color))
	elif not with_outline: # mallas grandes (suelos, muros largos): sin borde de luz, que vistas de lado se blanquean
		t.set_shader_parameter("rim_k", 0.0)
		t.set_shader_parameter("spec_k", 0.0)
	return t


# ---------------------------------------------------------------------------------------------------
## Nodo que convierte la escena. Se engancha a SceneTree.node_added y repasa los materiales nuevos.
class Converter extends Node:
	var cache := {} # [src instance id, outline] -> ShaderMaterial
	var pairs: Array = [] # [src, dst, last_albedo, last_emission]
	var _pending: Array = []
	var _t := 0.0
	var root_node: Node = null
	var enabled := true

	func _enter_tree() -> void:
		load("res://scripts/game/toon_kit.gd")._active = true

	func _exit_tree() -> void:
		load("res://scripts/game/toon_kit.gd")._active = false

	func _ready() -> void:
		get_tree().node_added.connect(_on_added)
		if root_node != null:
			convert_tree(root_node)

	func _on_added(n: Node) -> void:
		if enabled and n is GeometryInstance3D:
			_pending.append(n)

	func _process(dt: float) -> void:
		if not _pending.is_empty():
			var p := _pending
			_pending = []
			for n in p:
				if is_instance_valid(n):
					convert_node(n)
		_t += dt
		if _t >= 0.2:
			_t = 0.0
			sync()

	func convert_tree(n: Node) -> void:
		if n is GeometryInstance3D:
			convert_node(n)
		for ch in n.get_children():
			convert_tree(ch)

	func _toon_for(src: StandardMaterial3D, ol: bool) -> ShaderMaterial:
		var key := "%d:%s" % [src.get_instance_id(), ol]
		if cache.has(key):
			return cache[key]
		var t: ShaderMaterial = load("res://scripts/game/toon_kit.gd").from_standard(src, ol)
		cache[key] = t
		pairs.append([src, t, src.albedo_color, src.emission * src.emission_energy_multiplier if src.emission_enabled else Color.BLACK])
		return t

	## Convierte los materiales de un nodo (override del nodo, de cada superficie o los de la malla).
	func convert_node(gi: GeometryInstance3D) -> void:
		if gi.has_meta("no_toon"):
			return
		var ol := false
		var K = load("res://scripts/game/toon_kit.gd")
		if gi is MeshInstance3D and gi.mesh != null:
			var sz: Vector3 = gi.mesh.get_aabb().size * gi.global_transform.basis.get_scale() if gi.is_inside_tree() else gi.mesh.get_aabb().size
			ol = maxf(sz.x, maxf(sz.y, sz.z)) < K.OUTLINE_MAX_SIZE and not gi.has_meta("no_outline")
		if gi.material_override != null: # un override propio (ShaderMaterial de viento, efectos…) manda sobre la malla
			if K.convertible(gi.material_override):
				gi.material_override = _toon_for(gi.material_override, ol)
			return
		if gi is MeshInstance3D and gi.mesh != null:
			for i in gi.mesh.get_surface_count():
				var m = gi.get_surface_override_material(i)
				if m == null:
					m = gi.mesh.surface_get_material(i)
				if K.convertible(m):
					gi.set_surface_override_material(i, _toon_for(m, ol))
		elif gi is MultiMeshInstance3D and gi.multimesh != null and gi.multimesh.mesh != null:
			var mm: Mesh = gi.multimesh.mesh
			if mm.get_surface_count() == 1 and K.convertible(mm.surface_get_material(0)):
				gi.material_override = _toon_for(mm.surface_get_material(0), false)

	## Copia los cambios en vivo del material original (color, alfa, emisión) al toon.
	func sync() -> void:
		var keep: Array = []
		for p in pairs:
			var src = p[0]
			if not is_instance_valid(src):
				continue
			keep.append(p)
			if src.albedo_color != p[2]:
				p[2] = src.albedo_color
				p[1].set_shader_parameter("albedo", load("res://scripts/game/toon_kit.gd").lift(src.albedo_color))
				if p[1].next_pass != null:
					p[1].next_pass.set_shader_parameter("line_col", load("res://scripts/game/toon_kit.gd").line_color(src.albedo_color))
			var e: Color = src.emission * src.emission_energy_multiplier if src.emission_enabled else Color.BLACK
			if e != p[3]:
				p[3] = e
				p[1].set_shader_parameter("emission", e)
				p[1].set_shader_parameter("emission_energy", 1.0)
		pairs = keep
