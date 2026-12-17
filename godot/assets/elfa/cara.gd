extends Node
# Cara de la elfa en el visor de animaciones: materiales (piel con arrugas, ojos con iris, pestañas, dientes, boca, pelo) y vida
# (parpadeo, mirada, gestos). Materiales y gestos tomados de elf_face2/face/viewer (viewer_elfa.gd). Teclas: 1-0 gestos (otra vez = suelta), B parpadea.
const POSES := {
	"sonrisa": {"sonrisa_i": 1.0, "sonrisa_d": 1.0, "hoyuelo_i": 0.3, "hoyuelo_d": 0.3},
	"risa": {"sonrisa_i": 1.0, "sonrisa_d": 1.0, "labio_arriba": 0.6, "labio_abajo": 0.5, "boca": 0.4},
	"triste": {"comisura_abajo_i": 1.0, "comisura_abajo_d": 1.0, "menton": 0.7},
	"media": {"sonrisa_i": 0.9, "hoyuelo_i": 0.4},
	"asco": {"labio_arriba": 1.0, "comisura_abajo_i": 0.4, "comisura_abajo_d": 0.4, "menton": 0.3},
	"beso": {"beso": 1.0},
	"a": {"boca": 0.75, "labio_arriba": 0.2, "beso": 0.15},
	"e": {"estirar_i": 0.55, "estirar_d": 0.55, "boca": 0.32, "labio_abajo": 0.3},
	"i": {"estirar_i": 0.8, "estirar_d": 0.8, "sonrisa_i": 0.25, "sonrisa_d": 0.25, "boca": 0.14},
	"o": {"beso": 0.4, "boca": 0.45},
	"u": {"beso": 0.5, "boca": 0.16},
	"m": {"apretar": 1.0},
	"f": {"menton": 0.6, "labio_arriba": 0.35, "apretar": 0.25, "boca": 0.06},
	"sorpresa": {"cejas": 1.0, "boca": 0.35, "beso": 0.2},
	"enfado": {"ceno": 1.0, "aletas": 0.8, "apretar": 0.6, "entornar": 0.25, "comisura_abajo_i": 0.3, "comisura_abajo_d": 0.3},
	"preocupada": {"cejas_dentro": 1.0, "ceno": 0.35, "comisura_abajo_i": 0.3, "comisura_abajo_d": 0.3, "apretar": 0.3},
	"asco_nariz": {"arrugar_nariz": 1.0, "ceno": 0.5, "labio_arriba": 0.4, "entornar": 0.3},
	"sonrisa_ojos": {"sonrisa_i": 1.0, "sonrisa_d": 1.0, "entornar": 0.7, "hoyuelo_i": 0.3, "hoyuelo_d": 0.3},
	"neutra": {}}
const KEYS := ["sonrisa", "risa", "triste", "media", "asco", "beso", "a", "o", "m", "neutra"]   # teclas 1..0
var eyes: Array = []            # [MeshInstance3D, ShaderMaterial]
var blinkers: Array = []        # [MeshInstance3D, índice de «parpadeo»]
var shapes := {}                # nombre de la forma -> [[MeshInstance3D, índice]]
var cur := {}
var skin_mat: ShaderMaterial
var gesture := ""
var t := 0.0
var blink := -1.0
var blink_in := 1.5
var look := Vector2.ZERO
var look_to := Vector2.ZERO
var look_in := 1.0
var rng := RandomNumberGenerator.new()
var resumen := ""

func _tex(p: String) -> ImageTexture:
	var im := Image.load_from_file(ProjectSettings.globalize_path(p)); im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func preparar(raiz: Node) -> void:
	var skin := ShaderMaterial.new(); skin.shader = load("res://assets/elfa/skin.gdshader")
	skin.set_shader_parameter("albedo_tex", _tex("res://assets/elfa/albedo_4096.png")); skin.set_shader_parameter("normal_tex", _tex("res://assets/elfa/normal_v4_2048.png"))
	skin.set_shader_parameter("wrinkle_tex", _tex("res://assets/elfa/arrugas_2048.png"))
	var eye := ShaderMaterial.new(); eye.shader = load("res://assets/elfa/eye.gdshader"); eye.set_shader_parameter("detail", _tex("res://assets/elfa/iris_detalle.png"))
	var lash := ShaderMaterial.new(); lash.shader = load("res://assets/elfa/lash.gdshader")
	var teeth := StandardMaterial3D.new(); teeth.albedo_texture = _tex("res://assets/elfa/teeth.jpg"); teeth.vertex_color_use_as_albedo = true; teeth.roughness = 0.3
	var wet := StandardMaterial3D.new(); wet.vertex_color_use_as_albedo = true; wet.roughness = 0.55; wet.metallic_specular = 0.25; wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	wet.emission_enabled = true; wet.emission = Color(0.20, 0.07, 0.08)
	var bmat := ShaderMaterial.new(); bmat.shader = load("res://assets/elfa/body_skin.gdshader")
	var forro := StandardMaterial3D.new(); forro.albedo_color = Color(0.085, 0.065, 0.055); forro.roughness = 0.62; forro.cull_mode = BaseMaterial3D.CULL_DISABLED      # forro de cuero del tobillo
	var hmat := ShaderMaterial.new(); hmat.shader = load("res://assets/elfa/hair.gdshader"); hmat.set_shader_parameter("albedo_tex", _tex("res://assets/elfa/hair_atlas.png"))
	var smat := ShaderMaterial.new(); smat.shader = load("res://assets/elfa/hair_scalp.gdshader")
	var cuenta := {"piel": 0, "ojos": 0, "pestañas": 0, "dientes": 0, "boca": 0, "cuerpo": 0, "pelo": 0}
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		if n.begins_with("eye"): var em: ShaderMaterial = eye.duplicate(); m.material_override = em; eyes.append([m, em]); cuenta["ojos"] += 1
		elif n.begins_with("pestanas"): m.material_override = lash; cuenta["pestañas"] += 1
		elif n.begins_with("dientes"): m.material_override = teeth; cuenta["dientes"] += 1
		elif n.begins_with("lengua") or n.begins_with("boca"): m.material_override = wet; cuenta["boca"] += 1
		elif n == "low" or n.begins_with("low"): m.material_override = skin; skin_mat = skin; cuenta["piel"] += 1
		elif n.begins_with("cuerpo"):
			for k in m.mesh.get_surface_count():      # el orden de las superficies lo decide el exportador: se reconoce el forro de cuero por el nombre de su material
				var mt: Material = m.mesh.surface_get_material(k)
				if mt != null and String(mt.resource_name).begins_with("forro"):
					m.set_surface_override_material(k, forro); continue
				m.set_surface_override_material(k, bmat)
			cuenta["cuerpo"] += 1
		elif n.begins_with("pelo") or n.begins_with("trenzas") or n.begins_with("borla"): m.material_override = hmat; cuenta["pelo"] += 1
		elif n.begins_with("cuero"): m.material_override = smat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cuenta["pelo"] += 1
		else: continue
		var i: int = m.find_blend_shape_by_name("parpadeo")
		if i >= 0: blinkers.append([m, i])
		if m.mesh:
			for k in m.mesh.get_blend_shape_count():
				var nm: String = m.mesh.get_blend_shape_name(k)
				if nm == "parpadeo": continue
				if not shapes.has(nm): shapes[nm] = []
				shapes[nm].append([m, k])
	resumen = "CARA materiales: %s · formas: %d · parpadeo en %d mallas" % [str(cuenta), shapes.size(), blinkers.size()]
	print(resumen)

func _pose(w: Dictionary) -> void:
	if skin_mat != null:
		skin_mat.set_shader_parameter("frown", float(w.get("ceno", 0.0)))
		skin_mat.set_shader_parameter("raised", float(w.get("cejas", 0.0)) + 0.6 * float(w.get("cejas_dentro", 0.0)))
	for nm in shapes:
		for e in shapes[nm]: e[0].set_blend_shape_value(e[1], float(w.get(nm, 0.0)))

func _process(dt: float) -> void:
	t += dt; blink_in -= dt
	if blink < 0.0 and blink_in <= 0.0: blink = 0.0
	var o := 0.0
	if blink >= 0.0:
		blink += dt
		o = clampf(blink / 0.07, 0, 1) if blink < 0.10 else clampf(1.0 - (blink - 0.10) / 0.12, 0, 1)
		if blink >= 0.22: blink = -1.0; blink_in = 0.2 if rng.randf() < 0.15 else rng.randf_range(2.0, 5.0)
	look_in -= dt
	if look_in <= 0.0: look_to = Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.12, 0.10)) if rng.randf() < 0.6 else Vector2.ZERO; look_in = rng.randf_range(0.8, 2.6)
	look = look.lerp(look_to, 1.0 - exp(-dt * 25.0))
	var cierre := maxf(o, clampf(-look.y, 0, 0.12) * 1.5)
	for b in blinkers: b[0].set_blend_shape_value(b[1], cierre)
	for e in eyes: (e[1] as ShaderMaterial).set_shader_parameter("gaze", Vector2(look.x, look.y) * 0.0135)
	var want: Dictionary = POSES[gesture] if gesture != "" else {}
	for nm in shapes: cur[nm] = lerpf(float(cur.get(nm, 0.0)), float(want.get(nm, 0.0)), 1.0 - exp(-dt * 9.0))
	_pose(cur)

