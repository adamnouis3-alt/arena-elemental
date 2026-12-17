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
const OJOS_ENTORNADOS := 0.028   # cuánto se entornan los ojos en reposo (0 = como salen del modelo)
const PARP_REPOSO := 0.079      # peso de «parpadeo» con el ojo abierto: el párpado tapa ~la mitad alta del iris, sin llegar a la pupila. blink=1 cierra del todo
const IRIS_OFF_L := Vector2(-1.2, -2.4)   # mm sobre el UV del globo, por ojo (el UV del ojo izquierdo va espejado: x positivo = hacia la nariz en eye_R y hacia fuera en eye_L); y negativo = sube el iris y lo tapa algo el párpado
const IRIS_OFF_R := Vector2(2.0, -2.4)      # los dos iris centrados en su abertura (el derecho estaba 1 mm hacia la nariz: bizqueaba)
const LID_UP_DROP := 0.0036      # m: cuánto baja el párpado de arriba (centro del ojo)
const LID_LOW_RISE := 0.0010      # m: cuánto sube el de abajo
const OJO_ESC := 1.021      # el ojo entero (globo, iris y abertura de los párpados) un 6,5 % más grande, con caída suave hacia la piel de alrededor
const NASAL_L := 1.0
const NASAL_R := -1.0
const OJO_INFLA := 1.04   # escala uniforme de la esfera del ojo
const OJO_HUNDIDO := -0.0015   # m que se hunde el globo del ojo
const KEYS := ["sonrisa", "risa", "triste", "media", "asco", "beso", "a", "o", "m", "neutra"]   # teclas 1..0
var eyes: Array = []            # [MeshInstance3D, ShaderMaterial]
var eye_sk: Skeleton3D = null; var eye_hb := -1; var neck_hb := -1
var blinkers: Array = []        # [MeshInstance3D, índice de «parpadeo»]
var shapes := {}                # nombre de la forma -> [[MeshInstance3D, índice]]
var cur := {}
var skin_mat: ShaderMaterial
var lid_mat: ShaderMaterial      # copia del material de piel para las tiras de párpado (marca el reborde con COLOR.a)
var body_mat: ShaderMaterial
var hair_mat: ShaderMaterial
var hair_motion_active := false
var hair_drive := 0.0
var hair_reported := -1
var hair_chest_index := -1
var hair_hip_index := -1
var scalp_mat: ShaderMaterial
var gesture := ""
var t := 0.0
var pelo_tip := Vector3.ZERO; var pelo_vel := Vector3.ZERO; var pelo_ini := false      # muelle del pelo: una masa que sigue a la cabeza con retraso (inercia al andar y en combate)
var blink := -1.0
var blink_in := 1.5
var look := Vector2.ZERO
var look_to := Vector2.ZERO
var look_in := 1.0
var rng := RandomNumberGenerator.new()
var resumen := ""
var mat_linea: ShaderMaterial
var mat_caruncula: ShaderMaterial
var mat_pestanas: ShaderMaterial
var mat_costura: ShaderMaterial
var blink_fijo := -1.0
var _blink_leido := false

func _tex(p: String) -> ImageTexture:
	var im := Image.load_from_file(ProjectSettings.globalize_path(p))
	if im == null: push_error("no carga " + p); return null      # si falla, el iris procedural sigue (hint_default_black); antes petaba preparar y el ojo se quedaba en el material del GLB
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func preparar(raiz: Node) -> void:
	var skin := ShaderMaterial.new(); skin.shader = load("res://elf_preview/skin.gdshader")
	skin.set_shader_parameter("albedo_tex", _tex("res://elf_preview/assets/albedo_4096.png")); skin.set_shader_parameter("normal_tex", _tex("res://elf_preview/assets/normal_v4_2048.png"))
	skin.set_shader_parameter("wrinkle_tex", _tex("res://elf_preview/assets/arrugas_2048.png"))
	var eye := ShaderMaterial.new(); eye.shader = load("res://elf_preview/eye.gdshader"); eye.set_shader_parameter("push", OJO_HUNDIDO); eye.set_shader_parameter("detail", _tex("res://elf_preview/assets/iris_detalle.png"))
	var lash := ShaderMaterial.new(); lash.shader = load("res://elf_preview/lash.gdshader")
	var teeth := StandardMaterial3D.new(); teeth.albedo_texture = _tex("res://elf_preview/assets/teeth.jpg"); teeth.vertex_color_use_as_albedo = true; teeth.roughness = 0.3
	var wet := StandardMaterial3D.new(); wet.vertex_color_use_as_albedo = true; wet.roughness = 0.55; wet.metallic_specular = 0.25; wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	wet.emission_enabled = true; wet.emission = Color(0.20, 0.07, 0.08)
	var bmat := ShaderMaterial.new(); bmat.shader = load("res://elf_preview/body_skin.gdshader"); body_mat = bmat
	var forro := StandardMaterial3D.new(); forro.albedo_color = Color(0.085, 0.065, 0.055); forro.roughness = 0.62; forro.cull_mode = BaseMaterial3D.CULL_DISABLED      # forro de cuero del tobillo
	var hmat := ShaderMaterial.new(); hmat.shader = load("res://elf_preview/hair.gdshader"); hmat.set_shader_parameter("albedo_tex", _tex("/home/yss/models/pipeline/elfa_final/hair/hair_atlas.png"))      # atlas terminado 2048x1024 (el de assets/ era una versión reducida a 1024x1024 del 14 dic 18:05)
	hair_mat = hmat
	var smat := ShaderMaterial.new(); smat.shader = load("res://elf_preview/hair_scalp.gdshader")
	scalp_mat = smat
	eye_sk = raiz.find_children("*", "Skeleton3D", true, false)[0]; eye_hb = eye_sk.find_bone("Head"); neck_hb = eye_sk.find_bone("Neck")
	hair_chest_index=eye_sk.find_bone("Chest"); hair_hip_index=eye_sk.find_bone("Hips")
	var hi_map:=Image.load_from_file(ProjectSettings.globalize_path("res://elf_preview/envolvente_pelo.png"))
	if hi_map!=null and not hi_map.is_empty() and hair_chest_index>=0 and hair_hip_index>=0:
		hmat.set_shader_parameter("hair_envelope",ImageTexture.create_from_image(hi_map))
		hmat.set_shader_parameter("fitted_hair",true)

	var cuenta := {"piel": 0, "ojos": 0, "pestañas": 0, "dientes": 0, "boca": 0, "cuerpo": 0, "pelo": 0}
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		if n.begins_with("eye"):
			var em: ShaderMaterial = eye.duplicate(); m.material_override = em; eyes.append([m, em]); cuenta["ojos"] += 1
			em.set_shader_parameter("iris_off", _iris_off(n.ends_with("L")) * 0.001); em.set_shader_parameter("iris_aspect", _ojo_aspecto()); em.set_shader_parameter("nasal", NASAL_L if n.ends_with("L") else NASAL_R); em.set_shader_parameter("cx", m.get_aabb().get_center().x); em.set_shader_parameter("ctr", m.get_aabb().get_center()); em.set_shader_parameter("infla", OJO_INFLA)
			if OS.get_environment("OJO_VIEJO") == "": em.set_shader_parameter("infla", 1.0); em.set_shader_parameter("ancho", 0.0); em.set_shader_parameter("relleno", Vector2.ZERO); em.set_shader_parameter("push", 0.0); em.set_shader_parameter("crudo", 1.0)
		elif n.begins_with("pestanas"): m.material_override = lash; cuenta["pestañas"] += 1; m.visible = OS.get_environment("CON_PESTANAS_MALLA") != ""      # las de la malla (tiesas) solo con CON_PESTANAS_MALLA=1; por defecto van las cintas de pelo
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
		if n == "vestido" or n.begins_with("manga"):      # tela ya terminada (vestido/manga _blanco _albedo, _orm, _normal de elfa_final/vestido, como mat2.py); el GLB nuevo no trae material
			if OS.get_environment("SIN_TELA") == "": m.material_override = _tela("manga" if n.begins_with("manga") else "vestido")
			if n == "vestido" and OS.get_environment("FALDA_FIX") == "1": _suelta_falda(m, raiz)
			continue
		if OS.get_environment("SIN_PELO") != "" and (n.begins_with("pelo") or n.begins_with("trenzas") or n.begins_with("borla") or n.begins_with("cuero")): m.visible = false      # solo para fotos de la herramienta de comparación
		elif n.begins_with("cuero"): m.material_override = smat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cuenta["pelo"] += 1
		else: pass      # antes 'continue': saltaba las formas (parpadeo, boca, sonrisa...) de la cara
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
	if OS.get_environment("PELO_VIEJO") == "" and OS.get_environment("SIN_PELO") == "": load("res://elf_preview/pelo_nuevo.gd").new().montar(raiz, hair_mat)      # melena nueva (pelo_nuevo.gd)
	if scalp_mat != null and OS.get_environment("PELO_VIEJO") == "": scalp_mat.set_shader_parameter("tint", Color(0.66, 0.54, 0.36) if OS.get_environment("PELO_COLOR") == "rubia" else Color(0.55, 0.55, 0.58))      # cuero cabelludo: gris frío de raíz, con hebras
	agrandar_ojos(raiz)      # antes que las cejas: los pelos de ceja se plantan sobre la piel ya agrandada (si no, la piel se estira y los entierra)
	cejas(raiz)
	parpados(raiz)
	pliegue(raiz)
	caruncula(raiz)
	linea_agua(raiz)
	_costura(raiz)
	if OS.get_environment("SIN_PESTANAS") == "": (pestanas3d(raiz) if OS.get_environment("PESTANAS_CINTA") != "" else pestanas_hebras(raiz))      # SIN_PESTANAS=1: cara sin pestañas
	_dar_parpadeo(raiz)
	if OS.get_environment("VELLOS") != "": vellos_frente(raiz)      # los pelitos tiesos del nacimiento parecían arañazos; solo con VELLOS=1

# Pelitos de bebé en el nacimiento: cintas finas sobre el borde del cuero (alfa de vértice a medias), se apagan en la raíz y en la punta.
func vellos_frente(raiz: Node) -> void:
	var cuero: MeshInstance3D = raiz.find_child("cuero", true, false)
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	if cuero == null or pest == null or pest.skin == null or cuero.mesh == null: return
	var ar: Array = cuero.mesh.surface_get_arrays(0)
	var V: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var NR: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var C: PackedColorArray = ar[Mesh.ARRAY_COLOR]
	if C.is_empty(): return
	var sk: Skeleton3D = pest.get_node(pest.skeleton)
	var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var rng := RandomNumberGenerator.new(); rng.seed = 19
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array(); var cols := PackedColorArray()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	var frente: Array = []
	var raya: Array = []
	for j in V.size():
		var aj := C[j].a
		var pj: Vector3 = V[j]
		if aj < 0.03 or aj > 0.96: continue
		if pj.y < 0.078 or pj.y > 0.134: continue
		if pj.z < 0.020: continue
		if absf(pj.x) < 0.016 and pj.y > 0.098: raya.append(j)
		if pj.z > 0.038 and absf(pj.x) < 0.072: frente.append(j)
	var cand: Array = []
	var paso_f := maxi(1, int(ceil(float(frente.size()) / 340.0)))
	var kf := 0
	while kf < frente.size():
		cand.append(frente[kf]); kf += paso_f
	var paso_r := maxi(1, int(ceil(float(raya.size()) / 80.0)))
	var kr := 0
	while kr < raya.size() and cand.size() < 430:
		cand.append(raya[kr]); kr += paso_r
	var hechos := 0
	for i in cand:
		var a := C[i].a
		var p: Vector3 = V[i]
		var nrm: Vector3 = NR[i]
		var lateral := (1.0 if p.x >= 0.0 else -1.0) if absf(p.x) > 0.006 else rng.randf_range(-1.0, 1.0)
		var dir := Vector3(lateral * 0.35, -0.88, 0.48)
		if absf(p.x) < 0.018 and p.y > 0.100: dir = Vector3(lateral * 0.92, -0.34, 0.22)
		dir = (dir.normalized() + nrm * 0.12).normalized()
		var largo := rng.randf_range(0.016, 0.034) * (0.70 + 0.30 * (1.0 - a))
		var w0 := rng.randf_range(0.00070, 0.00135)
		var col := Color(0.55, 0.51, 0.46) * rng.randf_range(0.92, 1.06)
		col.a = rng.randf_range(0.85, 1.0)
		var base := verts.size()
		var side := dir.cross(nrm)
		if side.length() < 0.2: side = Vector3(1, 0, 0)
		side = side.normalized()
		for s in 4:
			var f := float(s) / 3.0
			var pos := p + nrm * 0.0034 + Vector3(0.0, -0.0016, 0.0022) + dir * largo * f
			var half := side * (w0 * (1.0 - 0.78 * f))
			for sg in [-1.0, 1.0]:
				verts.append(pos + half * sg); norms.append(nrm); uvs.append(Vector2(0.5 + 0.5 * sg, f)); cols.append(col)
				bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
		for s in 3:
			var o := base + s * 2
			idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
		hechos += 1
	if hechos < 8: print("VELLOS: pocos ", hechos); return
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/vello.gdshader")
	var mi := MeshInstance3D.new(); mi.name = "vellos_frente"; mi.mesh = am; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	print("VELLOS: ", hechos)

func _pose(w: Dictionary) -> void:
	if skin_mat != null:
		skin_mat.set_shader_parameter("frown", float(w.get("ceno", 0.0)))
		skin_mat.set_shader_parameter("raised", float(w.get("cejas", 0.0)) + 0.6 * float(w.get("cejas_dentro", 0.0)))
		if lid_mat != null:
			lid_mat.set_shader_parameter("frown", float(w.get("ceno", 0.0)))
			lid_mat.set_shader_parameter("raised", float(w.get("cejas", 0.0)) + 0.6 * float(w.get("cejas_dentro", 0.0)))
	for nm in shapes:
		for e in shapes[nm]: e[0].set_blend_shape_value(e[1], float(w.get(nm, 0.0)))

func _iris_off(izq: bool) -> Vector2:      # mm; con IRIS_L / IRIS_R="x,y" en el entorno se prueban otros valores sin tocar el código
	var e := OS.get_environment("IRIS_L" if izq else "IRIS_R")
	if e != "": return Vector2(float(e.get_slice(",", 0)), float(e.get_slice(",", 1)))
	return IRIS_OFF_L if izq else IRIS_OFF_R

func _process(dt: float) -> void:
	t += dt; blink_in -= dt
	if blink < 0.0 and blink_in <= 0.0: blink = 0.0
	var o := 0.0
	if blink >= 0.0:
		blink += dt
		o = clampf(blink / 0.07, 0, 1) if blink < 0.10 else clampf(1.0 - (blink - 0.10) / 0.12, 0, 1)
		if blink >= 0.22: blink = -1.0; blink_in = 0.2 if rng.randf() < 0.15 else rng.randf_range(2.0, 5.0)
	look_in -= dt
	if look_in <= 0.0: look_to = Vector2(rng.randf_range(-0.080, 0.080), rng.randf_range(-0.024, 0.024)) if rng.randf() < 0.6 else Vector2.ZERO; look_in = rng.randf_range(0.8, 2.6)
	look = look.lerp(look_to, 1.0 - exp(-dt * 25.0))
	if OS.get_environment("SHOT_DIR") != "": look = Vector2.ZERO
	if OS.get_environment("MIRADA_FOTO") != "": look = Vector2(float(OS.get_environment("MIRADA_FOTO").get_slice(",", 0)), float(OS.get_environment("MIRADA_FOTO").get_slice(",", 1)))      # solo para fotos      # fotos de la herramienta de comparación: sin mirada aleatoria
	var cierre := maxf(o, clampf(-look.y, 0, 0.12) * 1.5)
	if OS.get_environment("CIERRE_FOTO") != "": cierre = float(OS.get_environment("CIERRE_FOTO"))
	if not _blink_leido:
		_blink_leido = true
		for u in OS.get_cmdline_user_args():
			if String(u).begins_with("blink="): blink_fijo = clampf(float(String(u).get_slice("=", 1)), 0.0, 1.0)
	if blink_fijo >= 0.0: cierre = blink_fijo      # blink=0..1 congela el parpadeo para fotos; sin el argumento no cambia el visor
	var reposo := PARP_REPOSO
	if OS.get_environment("PARP_REPOSO") != "": reposo = clampf(float(OS.get_environment("PARP_REPOSO")), 0.0, 0.6)
	var peso := lerpf(reposo, 1.0, cierre)      # el reposo ya baja el párpado; el parpadeo sigue cerrando hasta 1
	for b in blinkers: b[0].set_blend_shape_value(b[1], peso)
	if mat_linea != null: mat_linea.set_shader_parameter("cierre", peso)
	if mat_caruncula != null: mat_caruncula.set_shader_parameter("cierre", peso)
	if mat_pestanas != null: mat_pestanas.set_shader_parameter("cierre", peso)
	if mat_costura != null: mat_costura.set_shader_parameter("cierre", peso)
	for e in eyes: (e[1] as ShaderMaterial).set_shader_parameter("cierre", cierre)      # la sombra extra del iris solo al parpadear, no en el reposo
	if lashes_new != null:
		lashes_new.visible = true      # siempre las nuevas: cambiar a las viejas al cerrar hacía saltar su forma
		for p in lashes_old: p.visible = false
	for e in eyes: (e[1] as ShaderMaterial).set_shader_parameter("gaze", Vector2(look.x, look.y) * 0.0093)      # la bola nueva es más grande (R 22,5 mm frente a 15,5): mismo ángulo de giro
	if eye_sk != null and eye_hb >= 0:      # skin_d = pose de Head · inversa del reposo. El ojo y la piel deshacen el esqueleto con ella.
		var sd := Projection(eye_sk.get_bone_global_pose(eye_hb) * eye_sk.get_bone_global_rest(eye_hb).affine_inverse())
		if OS.get_environment("SIN_OJO_SKIN_FIX") == "":
			for e in eyes: (e[1] as ShaderMaterial).set_shader_parameter("skin_d", sd)
		if skin_mat != null: skin_mat.set_shader_parameter("skin_d", sd)
		if lid_mat != null: lid_mat.set_shader_parameter("skin_d", sd)
		if hair_mat != null: hair_mat.set_shader_parameter("skin_d", sd)
		if hair_mat != null:
			if hair_chest_index>=0 and hair_hip_index>=0:
				var c_d:=eye_sk.get_bone_global_pose(hair_chest_index)*eye_sk.get_bone_global_rest(hair_chest_index).affine_inverse()
				var h_d:=eye_sk.get_bone_global_pose(hair_hip_index)*eye_sk.get_bone_global_rest(hair_hip_index).affine_inverse()
				hair_mat.set_shader_parameter("hair_chest",Projection(c_d))
				hair_mat.set_shader_parameter("hair_hip",Projection(h_d))

			var hw: Vector3 = eye_sk.global_transform * eye_sk.get_bone_global_pose(eye_hb).origin
			var cw: Vector3 = eye_sk.global_transform * (eye_sk.get_bone_global_pose(neck_hb).origin if neck_hb >= 0 else eye_sk.get_bone_global_pose(eye_hb).origin)
			var hip_i := eye_sk.find_bone("Hips")
			var hip: Vector3 = eye_sk.global_transform * eye_sk.get_bone_global_pose(hip_i).origin if hip_i >= 0 else Vector3.ZERO
			var rel := hw * 0.6 + cw * 0.4 - hip
			var enabled := hair_motion_active and OS.get_environment("SIN_PELO_MOV") == ""
			var state := 1 if enabled else 0
			if state != hair_reported:
				hair_reported = state
				print("ARGENTUM IV hair secondary: ", "controlled motion" if enabled else "off in idle/pause")
			if not pelo_ini or not enabled:
				pelo_ini = true; pelo_tip = rel; pelo_vel = Vector3.ZERO; hair_drive = 0.0
			else:
				var h := minf(dt, 1.0 / 30.0)
				var acc := (rel - pelo_tip) * 108.0 - pelo_vel * 24.0
				pelo_vel += acc * h; pelo_tip += pelo_vel * h
				hair_drive = lerpf(hair_drive, 1.0, 1.0 - exp(-dt * 4.0))
			hair_mat.set_shader_parameter("hair_clearance",hair_drive)
			var off := (pelo_tip - rel).limit_length(0.0040) * hair_drive
			hair_mat.set_shader_parameter("breeze", hair_drive * 0.00052)
			hair_mat.set_shader_parameter("inertia", eye_sk.global_transform.basis.inverse() * off)
		if scalp_mat != null: scalp_mat.set_shader_parameter("skin_d", sd)
		if neck_hb >= 0:
			var nd := Projection(eye_sk.get_bone_global_pose(neck_hb) * eye_sk.get_bone_global_rest(neck_hb).affine_inverse())
			if skin_mat != null: skin_mat.set_shader_parameter("neck_d", nd)
			if lid_mat != null: lid_mat.set_shader_parameter("neck_d", nd)
			if body_mat != null: body_mat.set_shader_parameter("skin_d", nd)
	if OS.get_environment("GESTO_FOTO") != "": gesture = OS.get_environment("GESTO_FOTO")      # solo para fotos
	var want: Dictionary = POSES[gesture] if gesture != "" else {}
	want = want.duplicate(); want["entornar"] = maxf(float(want.get("entornar", 0.0)), OJOS_ENTORNADOS)   # ojos menos abiertos de base
	for nm in shapes: cur[nm] = lerpf(float(cur.get(nm, 0.0)), float(want.get(nm, 0.0)), 1.0 - exp(-dt * 9.0))
	_pose(cur)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_B: blink = 0.0
		elif ev.keycode >= KEY_0 and ev.keycode <= KEY_9:
			var g: String = KEYS[(ev.keycode - KEY_1 + 10) % 10]; gesture = "" if gesture == g else g


# ---------- cejas de pelo (3D) ----------
# Los pelos nacen sobre la piel siguiendo la forma de ceja de la textura (mismos puntos que vestido/ojos/pintar_cejas.py, en píxeles del
# recorte (500, 1750) de la textura de 4096): suben en la cabeza de la ceja, siguen la curva en el cuerpo y bajan en la cola.
const CEJA_PTS := [Vector2(672, 440), Vector2(590, 418), Vector2(512, 394), Vector2(430, 372), Vector2(366, 362), Vector2(302, 374), Vector2(236, 410)]      # arco: cabeza baja y llena, pico ~2/3, cola a la altura de la cabeza o un poco por encima
const CEJA_OX := 500.0
const CEJA_OY := 1750.0
const CEJA_XC := 850.0
const CEJA_N := 9000                      # pelos sueltos, bastante densidad en el cuerpo para que se lea de lejos sin ser un bloque
const CEJA_COL := Color(0.36, 0.30, 0.25)      # ceniza / castano claro: va con el pelo plateado

func _curva(pts: Array, por_tramo: int = 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(pts.size() - 1):
		var p0: Vector2 = pts[maxi(i - 1, 0)]; var p1: Vector2 = pts[i]; var p2: Vector2 = pts[i + 1]; var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		for k in por_tramo:
			var t := float(k) / por_tramo
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[pts.size() - 1])
	return out

func cejas(raiz: Node) -> void:
	var low: MeshInstance3D = raiz.find_child("low", true, false)
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	if low == null or pest == null or pest.skin == null: print("CEJAS: falta low/pestanas"); return
	var ar: Array = low.mesh.surface_get_arrays(0)
	var V: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var UV: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]; var NR: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]; var ID: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	# triángulos de la zona de la frente y los ojos, en una rejilla de UV
	var grid := {}
	var G := 96.0
	for t in range(0, ID.size(), 3):
		var a := UV[ID[t]]; var b := UV[ID[t + 1]]; var c := UV[ID[t + 2]]
		var mn := a.min(b).min(c); var mx := a.max(b).max(c)
		if mx.x < 0.10 or mn.x > 0.56 or mx.y < 0.47 or mn.y > 0.58: continue
		for gx in range(int(mn.x * G), int(mx.x * G) + 1):
			for gy in range(int(mn.y * G), int(mx.y * G) + 1):
				var k := gx * 1000 + gy
				if not grid.has(k): grid[k] = []
				grid[k].append(t)
	var punto := func(px: Vector2) -> Variant:       # píxel del recorte -> [posición, normal] sobre la piel
		var uv := Vector2((CEJA_OX + px.x) / 4096.0, (CEJA_OY + px.y) / 4096.0)
		var k := int(uv.x * G) * 1000 + int(uv.y * G)
		if not grid.has(k): return null
		for t in grid[k]:
			var a := UV[ID[t]]; var b := UV[ID[t + 1]]; var c := UV[ID[t + 2]]
			var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
			if absf(d) < 1e-12: continue
			var l1 := ((b.y - c.y) * (uv.x - c.x) + (c.x - b.x) * (uv.y - c.y)) / d
			var l2 := ((c.y - a.y) * (uv.x - c.x) + (a.x - c.x) * (uv.y - c.y)) / d
			var l3 := 1.0 - l1 - l2
			if l1 < -0.001 or l2 < -0.001 or l3 < -0.001: continue
			return [V[ID[t]] * l1 + V[ID[t + 1]] * l2 + V[ID[t + 2]] * l3, (NR[ID[t]] * l1 + NR[ID[t + 1]] * l2 + NR[ID[t + 2]] * l3).normalized()]
		return null
	var hueso := -1
	var sk: Skeleton3D = pest.get_node(pest.skeleton)
	var hb := sk.find_bone("Head")
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: print("CEJAS: no encuentro el hueso Head en el skin"); return
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array(); var cols := PackedColorArray()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	var hechos := 0
	for lado in [1.0, -1.0]:
		var pts: Array = []
		for p in CEJA_PTS: pts.append(Vector2(p.x if lado > 0 else 2.0 * CEJA_XC - p.x, p.y))
		var c := _curva(pts); var n := c.size()
		for _k in CEJA_N:
			var tt := 0.02 + 0.96 * pow(rng.randf(), 0.90); var i := clampi(int(tt * (n - 1)), 0, n - 2)   # densidad en cabeza y cuerpo; la cola se queda rala por el ancho
			var tg := (c[i + 1] - c[i]).normalized(); var nm := Vector2(-tg.y, tg.x)
			if nm.y > 0.0: nm = -nm                                        # hacia arriba (y menor)
			var ancho := lerpf(16.0, 23.0, 1.0 - smoothstep(0.0, 0.28, tt))   # cabeza llena, cuerpo todavía ancho (se lee de frente)
			ancho *= 0.55 + 0.45 * smoothstep(0.0, 0.14, tt)      # la cabeza no acaba en corte recto
			ancho = lerpf(ancho, 2.2, smoothstep(0.68, 1.0, tt))            # la cola se afina
			var off := clampf(rng.randfn(0.0, 0.42), -1.0, 1.0) * ancho
			var raiz_px := c[i] + nm * off
			var sube := 0.18 * pow(maxf(0.0, 1.0 - tt / 0.24), 1.1) + 0.14 * smoothstep(0.62, 1.0, tt)   # la cola no cae: los pelos de la punta suben un poco
			var ang := sube + rng.randfn(0.0, 0.06)
			var dir := tg * cos(ang) + nm * sin(ang)
			var L := rng.randf_range(17.0, 28.0) * lerpf(1.08, 0.42, smoothstep(0.55, 1.0, tt))
			var P: Array = []; var ok := true
			for s in 4:
				var f := float(s) / 3.0
				var pp := raiz_px + dir * L * f + nm * (L * 0.07 * sin(PI * f))
				var q = punto.call(pp)
				if q == null: ok = false; break
				P.append(q)
			if not ok: continue
			var lift := rng.randf_range(0.0004, 0.0016); var w0 := rng.randf_range(0.00022, 0.00034)      # cinta fina, pero se lee de frente como pelo y no como un hilo
			var col := CEJA_COL * rng.randf_range(0.78, 1.12)
			if rng.randf() < 0.12: col = col.lerp(Color(0.86, 0.76, 0.64), 0.55)
			var cola := smoothstep(0.48, 1.0, tt)
			col = col.lerp(Color(0.80, 0.74, 0.68), cola * 0.55)      # la cola y las puntas, más claras
			var arriba := clampf(off / maxf(ancho, 1.0), -1.0, 1.0)
			col.a = (1.0 - 0.48 * cola) * (1.0 - 0.28 * smoothstep(0.15, 0.9, arriba))
			var base := verts.size()
			for s in 4:
				var f := float(s) / 3.0
				var pos: Vector3 = P[s][0]; var nrm: Vector3 = P[s][1]
				var along: Vector3 = (P[mini(s + 1, 3)][0] - P[maxi(s - 1, 0)][0]).normalized()
				var side := along.cross(nrm).normalized() * (w0 * (1.0 - 0.85 * f) * 0.5)
				var c3 := pos + nrm * (0.00025 + lift * pow(f, 1.6))
				for sg in [-1.0, 1.0]:
					verts.append(c3 + side * sg); norms.append(nrm); uvs.append(Vector2(0.5 + 0.5 * sg, f)); cols.append(col)
					bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
			for s in 3:
				var o := base + s * 2
				idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
			hechos += 1
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/ceja.gdshader")
	var mi := MeshInstance3D.new(); mi.name = "cejas_pelo"; mi.mesh = am; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))      # malla con skin: su caja no sigue a la cabeza y el culling las hacía desaparecer
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	print("CEJAS: ", hechos, " pelos, hueso ", hueso)



# ---------- pestañas como pelos sueltos (3D) ----------
# Cada pestaña es una cinta curva que nace en el borde del párpado (mismos puntos de ojo_borde.json), se afila y se riza hacia arriba y fuera.
const HEB_ARRIBA := 175        # por ojo
const HEB_ABAJO := 26
func pestanas_hebras(raiz: Node) -> void:
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or f == null: print("PESTAÑAS3D: faltan datos"); return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _ajusta(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var piel := {}
	var low: MeshInstance3D = raiz.find_child("low", true, false)
	if low != null:
		for v in (low.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if absf(v.x) < 0.08 and v.y > 0.03 and v.y < 0.09 and v.z > 0.04:
				var kc := Vector2i(roundi(v.x / 0.0006), roundi(v.y / 0.0006)); piel[kc] = maxf(float(piel.get(kc, -1.0)), v.z)
	var rg := RandomNumberGenerator.new(); rg.seed = 4242; var roll := 0.0
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	for lado in [1, -1]:
		var sx := 0.0; var sy := 0.0; var cn := 0
		for i in J["pts"].size():
			if int(J["side"][i]) == lado: sx += float(J["pts"][i][0]); sy += float(J["pts"][i][1]); cn += 1
		var ctr := Vector2(sx / maxf(cn, 1.0), sy / maxf(cn, 1.0))
		for arriba in [true, false]:
			var cadena: Array = []
			for i in J["pts"].size():
				if int(J["side"][i]) == lado and bool(J["up"][i]) == arriba:
					var p: Array = J["pts"][i]; cadena.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
			cadena.sort_custom(func(a, b): return a[0] < b[0])
			if cadena.size() < 3: continue
			var n := HEB_ARRIBA if arriba else HEB_ABAJO
			var cl_gap := 0.0; var cl_left := 0; var cl_roll := 0.0; var cl_lean := 1.0; var cl_rizo := 1.0; var cl_len := 1.0
			for s in n:
				if cl_left <= 0:      # nuevo mechón: varias pestañas comparten dirección, curva y largo aproximados
					cl_left = rg.randi_range(3, 6) if arriba else rg.randi_range(1, 3); cl_gap = rg.randf_range(0.0, 1.2)
					cl_roll = rg.randf_range(-0.45, 0.45); cl_lean = rg.randf_range(0.35, 1.5); cl_rizo = rg.randf_range(0.5, 1.7); cl_len = rg.randf_range(0.7, 1.3)
				cl_left -= 1
				var uu := (float(s) + rg.randf_range(-0.35, 1.0) + cl_gap) / float(n)
				uu = clampf(uu, 0.0, 1.0)
				uu = lerpf(0.0, 1.0, uu) if arriba else lerpf(0.05, 0.95, uu)      # todo el perímetro del ojo
				var j := 0
				while j < cadena.size() - 2 and cadena[j + 1][0] < uu: j += 1
				var ua: float = cadena[j][0]; var ub: float = cadena[j + 1][0]
				var root: Vector3 = (cadena[j][1] as Vector3).lerp(cadena[j + 1][1], clampf((uu - ua) / maxf(ub - ua, 1e-5), 0.0, 1.0))
				var tg3: Vector3 = (cadena[mini(j + 1, cadena.size() - 1)][1] as Vector3) - (cadena[j][1] as Vector3)
				var tg2 := Vector2(tg3.x, tg3.y).normalized()
				var nrm2 := Vector2(-tg2.y, tg2.x)
				if nrm2.dot(Vector2(root.x - ctr.x, root.y - ctr.y)) < 0.0: nrm2 = -nrm2
				root += Vector3(nrm2.x, nrm2.y, 0.0) * (0.0002 if arriba else 0.0001) + Vector3(0.0, 0.0, 0.0008 if arriba else 0.0012)      # la raíz queda fuera del blanco, sobre el borde del párpado
				var perfil := (0.40 + 0.85 * smoothstep(0.08, 0.72, uu) * (1.0 - 0.22 * smoothstep(0.93, 1.0, uu))) if arriba else (0.40 + 0.65 * sin(uu * PI))      # largas hacia la sien, cortas junto al lagrimal
				var corta := 0.55 if rg.randf() < 0.14 else 1.0      # alguna muy corta entre las largas
				var L := (0.0118 if arriba else 0.0040) * perfil * lerpf(1.0, cl_len, 0.5) * rg.randf_range(0.82, 1.1) * corta      # algunas más largas, como en pestañas reales
				roll = cl_roll + rg.randf_range(-0.09, 0.09)
				if false: roll = lerpf(roll, rg.randf_range(-0.38, 0.38), 0.35)      # grupos de 2-3 pestañas que van juntas
				nrm2 = nrm2.rotated(roll)
				var dir0 := Vector3(nrm2.x, nrm2.y, 0.0) * (0.70 if arriba else 0.80) + Vector3(float(lado) * ((0.08 + 0.55 * uu * uu) if arriba else 0.2) * rg.randf_range(0.7, 1.25), 0.0, 0.85 if arriba else 0.80)
				dir0 = dir0.normalized()
				var lean := cl_lean * rg.randf_range(0.8, 1.2)
				var rizo := cl_rizo * rg.randf_range(0.75, 1.25) * (1.0 if arriba else -0.8)      # cuánto se curva hacia arriba (abajo: casi recta)
				var grosor := rg.randf_range(0.7, 1.3)
				var seg := 6; var base := verts.size()
				var pos_prev := root
				# arco: sale hacia delante y hacia fuera del borde del párpado y gira suavemente hasta apuntar arriba (la punta, arriba o hacia la ceja)
				var fwd := Vector3(float(lado) * lean * (0.10 + 0.35 * uu), (0.20 if arriba else -0.10), 1.0).normalized()
				var upv := (Vector3(float(lado) * lean * (0.25 + 0.55 * uu) + nrm2.x * 0.4, (1.0 if arriba else -1.0), (-0.10 if arriba else 0.05))).normalized()
				var th_tot: float = (rg.randf_range(1.55, 2.15) * cl_rizo) if arriba else rg.randf_range(0.75, 1.15)      # cuánto gira en total (rad)
				th_tot = clampf(th_tot, 1.2 if arriba else 0.6, 2.4 if arriba else 1.2)
				var cur := root
				for r in seg + 1:
					var fr := float(r) / float(seg)
					if r > 0:
						var fm := (float(r) - 0.5) / float(seg); var th := th_tot * pow(fm, 1.25)
						cur += (fwd * cos(th) + upv * sin(th)).normalized() * (L / float(seg))
					var pos := cur
					var kc := Vector2i(roundi(pos.x / 0.0006), roundi(pos.y / 0.0006)); var zs := -1.0      # nunca por detrás de la piel de la cara
					for dx in [-1, 0, 1]:
						for dy in [-1, 0, 1]: zs = maxf(zs, float(piel.get(kc + Vector2i(dx, dy), -1.0)))
					if zs > 0.0 and pos.z < zs + 0.0009: pos.z = zs + 0.0009
					var tg := (pos - pos_prev) if r > 0 else fwd
					if tg.length() < 1e-6: tg = dir0
					pos_prev = pos
					var ancho := ((Vector3(1, 0, 0) - tg.normalized() * tg.normalized().x) if absf(tg.normalized().x) < 0.95 else Vector3(0, 1, 0)).normalized() * (0.00046 * grosor * (1.0 if arriba else 0.60) * pow(1.0 - fr, 0.8) * 0.5 + 0.00001)
					verts.append(pos - ancho); verts.append(pos + ancho)
					norms.append(Vector3(0, 0, 1)); norms.append(Vector3(0, 0, 1))
					uvs.append(Vector2(0.0, fr)); uvs.append(Vector2(1.0, fr))
					bones.append_array([hueso, 0, 0, 0, hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
				for r in seg:
					var o := base + r * 2
					idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/lash_hair.gdshader"); am.surface_set_material(0, mat); mat_pestanas = mat
	lashes_new = MeshInstance3D.new(); lashes_new.name = "pestanas_pelo"; lashes_new.mesh = am
	lashes_new.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lashes_new.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(lashes_new); lashes_new.skeleton = pest.skeleton; lashes_new.skin = pest.skin
	print("PESTAÑAS3D: pelos sueltos (", HEB_ARRIBA, "+", HEB_ABAJO, " por ojo)")

func _centros() -> Dictionary:
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ); var J: Dictionary = JSON.parse_string(f.get_as_text()); var cs := {1: Vector2.ZERO, -1: Vector2.ZERO}; var cn := {1: 0, -1: 0}
	for i in J["pts"].size():
		var s := int(J["side"][i]); cs[s] += Vector2(float(J["pts"][i][0]), float(J["pts"][i][1])); cn[s] += 1
	for s in [1, -1]: cs[s] /= maxf(float(cn[s]), 1.0)
	return cs

func _ojo_aspecto() -> float:      # estiramiento alto/ancho de la malla del ojo (mismos valores que _tf)
	var e2 := float(OS.get_environment("OJO_ESC2")) if OS.get_environment("OJO_ESC2") != "" else 1.134
	var ey := float(OS.get_environment("OJO_ESCY")) if OS.get_environment("OJO_ESCY") != "" else 1.28
	if OS.get_environment("OJO_ESC0") != "": return 1.0
	return ey / e2

func _k(p: Vector3, cs: Dictionary) -> Vector2:      # factor de estirado (ancho, alto) en ese punto
	var c: Vector2 = cs[1] if p.x > 0.0 else cs[-1]
	var w := 1.0 - smoothstep(0.026, 0.046, (Vector2(p.x, p.y) - c).length())
	var e2 := float(OS.get_environment("OJO_ESC2")) if OS.get_environment("OJO_ESC2") != "" else 1.134      # ANCHO
	var ey := float(OS.get_environment("OJO_ESCY")) if OS.get_environment("OJO_ESCY") != "" else 1.28      # ALTO (OJO_ESCY=1.0 = igual que el ancho)
	var kx := 1.0 + (OJO_ESC * e2 - 1.0) * w
	var ky := 1.0 + (OJO_ESC * ey - 1.0) * w
	# el puente queda entre los dos centros: el ancho (1.134) lo cruzaba y dejaba un filo. Ahí el estirado horizontal se apaga.
	kx = lerpf(1.0, kx, smoothstep(0.003, 0.014, absf(p.x)))
	return Vector2(kx, ky)

func _tf(p: Vector3, cs: Dictionary) -> Vector3:
	var c: Vector2 = cs[1] if p.x > 0.0 else cs[-1]
	var d := Vector2(p.x, p.y) - c; var k := _k(p, cs)
	var nx := c.x + d.x * k.x
	if p.x > 0.0008: nx = maxf(nx, 0.0008)
	elif p.x < -0.0008: nx = minf(nx, -0.0008)
	return Vector3(nx, c.y + d.y * k.y, p.z)

# ---------- parpadeo: una sola línea de cierre por ojo, calculada con los bordes de párpado de ojo_borde.json (ya agrandados y ajustados) ----------
# Sirve para la piel (forma «parpadeo»), las tiras de párpado, el pliegue, la línea de agua, la carúncula y las pestañas: todo cierra al mismo sitio.
var _bl := {}
func _blink_prep() -> void:
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ); var J: Dictionary = JSON.parse_string(f.get_as_text()); _escala(J)      # bordes REALES de la piel (agrandados, sin el ajuste de las tiras): si no, queda una rendija
	for lado in [1, -1]:
		var up: Array = []; var lo: Array = []
		for i in J["pts"].size():
			if int(J["side"][i]) != lado: continue
			var p: Array = J["pts"][i]; (up if bool(J["up"][i]) else lo).append(Vector2(p[0], p[1]))
		up.sort_custom(func(a, b): return a.x < b.x); lo.sort_custom(func(a, b): return a.x < b.x)
		_bl[lado] = [up, lo]

func _interp(arr: Array, x: float) -> float:
	if x <= arr[0].x: return arr[0].y
	for i in arr.size() - 1:
		if x <= arr[i + 1].x:
			var d: float = arr[i + 1].x - arr[i].x
			return arr[i].y if d < 1e-7 else lerpf(arr[i].y, arr[i + 1].y, (x - arr[i].x) / d)
	return arr[arr.size() - 1].y

const BLINK_M := 0.30      # dónde se juntan los párpados, de abajo (0) a arriba (1): el de abajo sube un poco y el de arriba baja el resto
func _blink_d(p: Vector3) -> Vector3:      # desplazamiento de un punto al cerrar del todo
	if _bl.is_empty(): return Vector3.ZERO
	var e: Array = _bl[1 if p.x > 0.0 else -1]; var up: Array = e[0]; var lo: Array = e[1]
	var x0 := maxf(up[0].x, lo[0].x); var x1 := minf(up[up.size() - 1].x, lo[lo.size() - 1].x)
	var wx := smoothstep(x0 - 0.003, x0 + 0.002, p.x) * (1.0 - smoothstep(x1 - 0.002, x1 + 0.003, p.x))
	if wx <= 0.0: return Vector3.ZERO
	var x := clampf(p.x, x0, x1); var yu := _interp(up, x); var yl := _interp(lo, x)
	if yu - yl < 0.0004: return Vector3.ZERO
	var m := yl + (yu - yl) * BLINK_M; var y := p.y; var ny := y
	if y >= yu: ny = y - (yu - m) * (1.0 - smoothstep(0.0, 0.012, y - yu))      # el párpado de arriba y la piel que lo sigue bajan
	elif y <= yl: ny = y + (m - yl) * (1.0 - smoothstep(0.0, 0.007, yl - y))      # el de abajo sube un poco
	else: ny = m      # lo que estaba en la abertura (tiras, pestañas, línea de agua) se junta en la línea de cierre
	ny = lerpf(y, ny, wx)
	var dz := 0.0032 * clampf(absf(ny - y) / maxf(0.6 * (yu - yl), 0.001), 0.0, 1.0) * wx      # al cerrar, el párpado se apoya por delante del globo
	return Vector3(0.0, ny - y, dz)

# Cada pestaña son 14 vértices seguidos (raíz primero). Al cerrar, todas se desplazan como la raíz: siguen el borde.
# Las de arriba se giran hacia abajo para quedar de flequillo oscuro sobre la costura, sin flotar ni desaparecer.
func _pestanas_cerradas(v: PackedVector3Array) -> PackedVector3Array:
	var bv := PackedVector3Array(); bv.resize(v.size()); var n := v.size()
	if n % 14 != 0:
		for i in n: bv[i] = v[i] + _blink_d(v[i])
		return bv
	var g := 0
	while g < n:
		var root := (v[g] + v[g + 1]) * 0.5
		var tip := (v[g + 12] + v[g + 13]) * 0.5
		var disp := _blink_d(root)
		var arriba := tip.y > root.y
		for i in 14:
			if arriba:
				var off := v[g + i] - root
				var lejos := clampf(off.length() / 0.0065, 0.0, 1.0)
				bv[g + i] = root + disp + Vector3(off.x * 0.90, -off.y * 0.70, off.z * 0.35 + 0.0016 * lejos)
			else:
				bv[g + i] = v[g + i] + disp
		g += 14
	return bv

func _dar_parpadeo(raiz: Node) -> void:      # a las mallas sueltas de la zona del ojo les da una forma «parpadeo» con el mismo cierre
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		if not (String(m.name) in ["parpados", "pliegue", "linea_agua", "caruncula", "pestanas_pelo"]) or m.mesh == null or m.mesh.get_blend_shape_count() > 0: continue
		var nm := ArrayMesh.new(); nm.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED; nm.add_blend_shape("parpadeo")
		for k in m.mesh.get_surface_count():
			var ar: Array = m.mesh.surface_get_arrays(k); var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var bv := PackedVector3Array()
			if String(m.name) == "pestanas_pelo": bv = _pestanas_cerradas(v)
			else:
				bv.resize(v.size())
				for i in v.size(): bv[i] = v[i] + _blink_d(v[i])
			var b := []; b.resize(Mesh.ARRAY_MAX); b[Mesh.ARRAY_VERTEX] = bv
			if ar[Mesh.ARRAY_NORMAL] != null: b[Mesh.ARRAY_NORMAL] = ar[Mesh.ARRAY_NORMAL]      # el formato de la forma tiene que coincidir con el de la malla
			if ar[Mesh.ARRAY_TANGENT] != null: b[Mesh.ARRAY_TANGENT] = ar[Mesh.ARRAY_TANGENT]
			nm.add_surface_from_arrays(m.mesh.surface_get_primitive_type(k), ar, [b])
			nm.surface_set_material(k, m.mesh.surface_get_material(k))
		m.mesh = nm; blinkers.append([m, 0])

func _escala(J: Dictionary) -> void:      # mismo agrandado que la malla, para que pestañas, pliegue y línea de agua sigan al ojo
	var cs := _centros()
	for i in J["pts"].size():
		var q := _tf(Vector3(J["pts"][i][0], J["pts"][i][1], J["pts"][i][2]), cs); J["pts"][i] = [q.x, q.y, q.z]

func _suma_arista(cuenta: Dictionary, a: int, b: int) -> void:
	var lo := a if a < b else b
	var hi := b if a < b else a
	var k := lo * 100000 + hi
	cuenta[k] = int(cuenta.get(k, 0)) + 1

func _une(adj: Dictionary, a: int, b: int) -> void:
	if not adj.has(a): adj[a] = []
	(adj[a] as Array).append(b)

func _caja_ojo(p: Vector3, holgada: bool) -> bool:
	var ax := absf(p.x)
	if holgada: return ax > 0.012 and ax < 0.100 and p.y > 0.015 and p.y < 0.085 and p.z > 0.045
	return ax > 0.015 and ax < 0.092 and p.y > 0.020 and p.y < 0.076 and p.z > 0.050

# El bucle del párpado de abajo, junto al lagrimal, tiene vértices fuera de la curva (hasta ~0,8 mm).
# Se alisan en runtime, después del agrandado y del parpadeo. Los cantos se quedan fijos.
func _suavizar_borde_inferior(v: PackedVector3Array, bs: Array, idx, nombres: PackedStringArray, abs_: bool) -> PackedVector3Array:
	if idx == null or not (idx is PackedInt32Array) or (idx as PackedInt32Array).is_empty(): return v
	var id: PackedInt32Array = idx
	var caja := PackedByteArray(); caja.resize(v.size())
	for i in v.size(): caja[i] = 1 if _caja_ojo(v[i], true) else 0
	var cuenta := {}
	var nt := int(id.size() / 3)
	for t in nt:
		var a := id[t * 3]; var b := id[t * 3 + 1]; var c := id[t * 3 + 2]
		if caja[a] == 0 and caja[b] == 0 and caja[c] == 0: continue
		_suma_arista(cuenta, a, b); _suma_arista(cuenta, b, c); _suma_arista(cuenta, c, a)
	var adj := {}
	for k in cuenta:
		if int(cuenta[k]) != 1: continue
		var kk := int(k)
		var hi := kk % 100000
		var lo := int(kk / 100000)
		if lo < 0 or hi >= v.size() or caja[lo] == 0 or caja[hi] == 0: continue
		if not _caja_ojo(v[lo], false) or not _caja_ojo(v[hi], false): continue
		if v[lo].x * v[hi].x <= 0.0: continue
		_une(adj, lo, hi); _une(adj, hi, lo)
	var visto := {}
	var comps: Array = []
	for start in adj.keys():
		var s := int(start)
		if visto.has(s): continue
		var comp: Array = []
		var pila: Array = [s]
		visto[s] = true
		while pila.size() > 0:
			var u: int = pila.pop_back()
			comp.append(u)
			for w in adj[u]:
				var wi := int(w)
				if not visto.has(wi):
					visto[wi] = true
					pila.append(wi)
		comps.append(comp)
	var mejor := {1: [], -1: []}
	for comp in comps:
		var signo := 1 if v[int(comp[0])].x > 0.0 else -1
		if comp.size() > (mejor[signo] as Array).size(): mejor[signo] = comp
	var copias: Array = []
	var copiado := false
	for signo in [1, -1]:
		var comp: Array = mejor[signo]
		if comp.size() < 24: print("PARPADO_INF ", signo, " corto ", comp.size()); continue
		var s0 := int(comp[0])
		for u in comp:
			if (adj[int(u)] as Array).size() == 2: s0 = int(u); break
		var orden: Array = [s0]
		var prev := -1
		var cur := s0
		var guard := 0
		while guard < comp.size() + 2:
			guard += 1
			var nxt := -1
			for w in adj[cur]:
				var wi := int(w)
				if wi != prev: nxt = wi; break
			if nxt < 0 or nxt == s0: break
			orden.append(nxt); prev = cur; cur = nxt
		if orden.size() < 24: print("PARPADO_INF ", signo, " sin lazo ", orden.size()); continue
		var i_in := 0
		var i_out := 0
		for i in orden.size():
			if absf(v[int(orden[i])].x) < absf(v[int(orden[i_in])].x): i_in = i
			if absf(v[int(orden[i])].x) > absf(v[int(orden[i_out])].x): i_out = i
		if absf(v[int(orden[i_in])].x) > 0.036 or absf(v[int(orden[i_out])].x) < 0.048:
			print("PARPADO_INF ", signo, " cantos ", v[int(orden[i_in])].x, " ", v[int(orden[i_out])].x); continue
		var n := orden.size()
		var path_a: Array = []
		var i := i_in
		while path_a.size() <= n:
			path_a.append(orden[i])
			if i == i_out: break
			i = (i + 1) % n
		var path_b: Array = []
		i = i_in
		while path_b.size() <= n:
			path_b.append(orden[i])
			if i == i_out: break
			i = (i - 1 + n) % n
		var mean_a := 0.0
		var mean_b := 0.0
		for p in path_a: mean_a += v[int(p)].y
		for p in path_b: mean_b += v[int(p)].y
		mean_a /= maxf(float(path_a.size()), 1.0)
		mean_b /= maxf(float(path_b.size()), 1.0)
		var lower: Array = path_a if mean_a <= mean_b else path_b
		var upper: Array = path_b if mean_a <= mean_b else path_a
		var extra := mini(8, upper.size() - 1)
		var chain: Array = []
		var kk := extra
		while kk >= 1:
			chain.append(upper[kk]); kk -= 1
		for p in lower: chain.append(p)
		var unicos := {}
		var repetido := false
		for p in chain:
			if unicos.has(p): repetido = true
			unicos[p] = true
		if repetido or chain.size() < 24: print("PARPADO_INF ", signo, " cadena mala ", chain.size()); continue
		var pos: Array = []
		for p in chain: pos.append(v[int(p)])
		var orig: Array = pos.duplicate()
		var npos := pos.size()
		var pin1 := npos - 5
		if pin1 < 10: pin1 = npos - 1
		for paso in 12:
			var nxt: Array = []
			nxt.resize(npos)
			for j in npos:
				if j == 0 or j >= pin1:
					nxt[j] = pos[j]
				else:
					var tgt: Vector3 = (pos[j - 1] + pos[j + 1]) * 0.5
					var fac := 0.62
					if j > pin1 - 4: fac *= float(pin1 - j) / 4.0
					nxt[j] = (pos[j] as Vector3).lerp(tgt, fac)
			pos = nxt
		var max_mv := 0.0
		for j in npos: max_mv = maxf(max_mv, ((pos[j] as Vector3) - (orig[j] as Vector3)).length())
		if max_mv > 0.004:
			print("PARPADO_INF ", signo, " rechazo mm ", snapped(max_mv * 1000.0, 0.01)); continue
		if not copiado:
			for bi in bs.size():
				var b0: Array = bs[bi]
				var bv0: PackedVector3Array = b0[Mesh.ARRAY_VERTEX]
				copias.append(bv0.duplicate() if bv0 != null else null)
			copiado = true
		var aplicado := 0.0
		var vids: Array = []
		var deltas: Array = []
		for j in npos:
			var vi := int(chain[j])
			var viejo: Vector3 = v[vi]
			var nuevo: Vector3 = pos[j]
			var delta := nuevo - viejo
			if delta.length() > 0.0016: delta = delta.normalized() * 0.0016; nuevo = viejo + delta
			aplicado = maxf(aplicado, delta.length())
			v[vi] = nuevo
			vids.append(vi); deltas.append(delta)
		for bi in bs.size():
			if copias[bi] == null: continue
			var nb: PackedVector3Array = copias[bi]
			var nom := String(nombres[bi]) if bi < nombres.size() else ""
			var es_parp := abs_ and nom == "parpadeo"
			for j in npos:
				var delta: Vector3 = deltas[j]
				if delta.length_squared() < 1e-14: continue
				var vi := int(vids[j])
				if es_parp: nb[vi] = v[vi] + _blink_d(v[vi])
				elif abs_: nb[vi] = nb[vi] + delta
			copias[bi] = nb
		print("PARPADO_INF ", signo, " n=", chain.size(), " max_mm=", snapped(aplicado * 1000.0, 0.01))
	if copiado:
		for bi in bs.size():
			if copias[bi] == null: continue
			var b1: Array = bs[bi]
			b1[Mesh.ARRAY_VERTEX] = copias[bi]
	return v

func agrandar_ojos(raiz: Node) -> void:
	_blink_prep()
	if OS.get_environment("OJO_ESC0") != "": return
	var cs := _centros()
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		if not (n == "low" or n.begins_with("low") or n.begins_with("eye")) or m.mesh == null: continue
		var nm := ArrayMesh.new()
		nm.blend_shape_mode = m.mesh.blend_shape_mode
		for b in m.mesh.get_blend_shape_count(): nm.add_blend_shape(m.mesh.get_blend_shape_name(b))      # parpadeo, boca, sonrisa...: sin esto el ojo no cierra y la cara no habla
		for k in m.mesh.get_surface_count():
			var ar: Array = m.mesh.surface_get_arrays(k); var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var bs: Array = m.mesh.surface_get_blend_shape_arrays(k)
			for bi in bs.size():
				var b: Array = bs[bi]; var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
				var abs_ := nm.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED      # glTF: las formas son posiciones absolutas (base + desplazamiento), no desplazamientos
				var es_parp: bool = m.mesh.get_blend_shape_name(bi) == "parpadeo" and abs_
				for i in bv.size():
					var f := _k(v[i], cs); var vt := _tf(v[i], cs)
					if es_parp: bv[i] = vt + _blink_d(vt); continue      # el parpadeo se rehace para el ojo nuevo: la forma vieja cerraba solo hasta media pupila
					var dl := (bv[i] - v[i]) if abs_ else bv[i]
					dl = Vector3(dl.x * f.x, dl.y * f.y, dl.z)
					bv[i] = (vt + dl) if abs_ else dl
				b[Mesh.ARRAY_VERTEX] = bv
			for i in v.size(): v[i] = _tf(v[i], cs)
			if n == "low" or n.begins_with("low"):
				var nombres := PackedStringArray()
				for bi2 in m.mesh.get_blend_shape_count(): nombres.append(m.mesh.get_blend_shape_name(bi2))
				v = _suavizar_borde_inferior(v, bs, ar[Mesh.ARRAY_INDEX], nombres, nm.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED)
			ar[Mesh.ARRAY_VERTEX] = v; nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, bs)
			nm.surface_set_material(k, m.mesh.surface_get_material(k))
		nm.custom_aabb = m.mesh.get_aabb().grow(0.01); m.mesh = nm
	print("OJOS agrandados x", OJO_ESC)

func _ajusta(J: Dictionary) -> void:
	_escala(J)      # baja el borde de arriba y sube el de abajo (más relajado, menos mirada de susto)
	for i in J["pts"].size():
		var u := clampf(float(J["u"][i]), 0.0, 1.0); var pr := pow(sin(u * PI), 0.8)
		J["pts"][i][1] = float(J["pts"][i][1]) + (-LID_UP_DROP if bool(J["up"][i]) else LID_LOW_RISE) * pr

# ---------- línea de agua inferior en 3D: tira fina rosada y húmeda a lo largo del borde del párpado de abajo ----------
func linea_agua(raiz: Node) -> void:
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or f == null: return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _ajusta(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var cols := PackedColorArray(); var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	for lado in [1, -1]:
		var cad: Array = []
		for i in J["pts"].size():
			if int(J["side"][i]) == lado and not bool(J["up"][i]):
				var p: Array = J["pts"][i]; cad.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
		cad.sort_custom(func(a, b): return a[0] < b[0])
		if cad.size() < 4: continue
		var base := verts.size(); var n := cad.size()
		for k in n:
			var u: float = cad[k][0]; var p: Vector3 = cad[k][1]
			var w := 0.00120 * sin(clampf(u, 0.0, 1.0) * PI) * 0.7 + 0.00040      # más ancha en el centro, se afina hacia las esquinas
			# tira inclinada: borde exterior sobre el margen, borde interior un poco hacia dentro del ojo (arriba) y adelante
			verts.append(p + Vector3(0.0, -0.00025, 0.00050)); verts.append(p + Vector3(0.0, w, 0.00085))
			norms.append(Vector3(0, 0.25, 1).normalized()); norms.append(Vector3(0, 0.45, 1).normalized())
			uvs.append(Vector2(u, 0.0)); uvs.append(Vector2(u, 1.0))
			bones.append_array([hueso, 0, 0, 0, hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
		for k in n - 1:
			var o := base + k * 2; idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/linea_agua.gdshader"); mat_linea = mat
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.name = "linea_agua"; mi.mesh = am; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	print("LINEA_AGUA: lista")

# ---------- párpados: tiras de piel que bajan el de arriba y suben el de abajo (misma piel y textura, solo lectura) ----------
func parpados(raiz: Node) -> void:
	if OS.get_environment("SIN_PARPADOS") != "": return
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var low: MeshInstance3D = raiz.find_child("low", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or low == null or f == null: return
	var mat = low.get_active_material(0)
	if mat == null: return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _escala(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var ar: Array = low.mesh.surface_get_arrays(0)
	var lv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var luv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]; var ln: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var cand: Array = []
	for i in lv.size():
		if absf(lv[i].x) < 0.075 and lv[i].y > 0.03 and lv[i].y < 0.09 and lv[i].z > 0.03: cand.append(i)
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	var bverts := PackedVector3Array(); var bnorms := PackedVector3Array(); var cols := PackedColorArray()
	for lado in [1, -1]:
		for arriba in [true, false]:
			var cad: Array = []
			for i in J["pts"].size():
				if int(J["side"][i]) == lado and bool(J["up"][i]) == arriba:
					var p: Array = J["pts"][i]; cad.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
			cad.sort_custom(func(a, b): return a[0] < b[0])
			if cad.size() < 4: continue
			var rows := 6 if arriba else 2
			var base := verts.size()
			var PP: Array = []; var CC: Array = []; var NN: Array = []; var QQ: Array = []      # por posición del borde: filas de puntos (reposo / cerrado), normales y UV
			for k in cad.size():
				var u: float = cad[k][0]; var p: Vector3 = cad[k][1]
				var pr := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.8)
				var d := (-LID_UP_DROP if arriba else LID_LOW_RISE) * pr      # desplazamiento del borde
				var a1 := p + Vector3(0.0, (0.0004 if arriba else -0.0004), 0.0003)      # fila anclada sobre la piel real del párpado
				var a2 := p + Vector3(0.0, d, 0.0007)      # fila del borde nuevo, sobre el globo
				var pts: Array = [a1, a2]
				var cpts: Array = [a1 + _blink_d(a1), a2 + _blink_d(a2)]
				var fwd := Vector3(0.0, -0.28, 1.0).normalized()
				var dn := Vector3(0.0, -1.0, 0.10).normalized()
				if arriba:
					# reborde enrollado (~1 mm de radio, 1,5-2 mm de canto). En reposo va escondido detrás del borde: el ojo abierto no cambia.
					var edge_c: Vector3 = cpts[1]
					var rad := 0.00105 * (0.42 + 0.58 * pr)
					for ri in 4:
						var ang := (float(ri) + 1.0) / 4.0 * 2.15
						pts.append(a2 + Vector3(0.0, -0.00016 * float(ri + 1), -0.00030))
						cpts.append(edge_c + (fwd * sin(ang) + dn * (1.0 - cos(ang))) * rad)
				var nk: Array = []; var qk: Array = []
				for qi in pts.size():
					var q: Vector3 = pts[qi]
					var best := -1; var bd := 1e9
					for i in cand:
						var dd := (lv[i] - q).length_squared()
						if dd < bd: bd = dd; best = i
					var bn: Vector3 = ln[best]
					if arriba and qi >= 2:
						var ang2 := (float(qi) - 1.0) / 4.0 * 2.15
						bn = (fwd * cos(ang2) + dn * sin(ang2)).normalized()
					nk.append([ln[best], bn]); qk.append(luv[best])
				PP.append(pts); CC.append(cpts); NN.append(nk); QQ.append(qk)
			# el borde salía arrugado a media apertura: normales y UV venían del vértice más cercano (a saltos) y los puntos cerrados de una tabla a tramos.
			# Se suavizan a lo largo del borde (extremos fijos), así el canto del párpado es una curva continua.
			var nkk := PP.size()
			for _pasada in 14:
				var C2: Array = []; var N2: Array = []; var Q2: Array = []
				for k in nkk:
					var c_k: Array = []; var n_k: Array = []; var q_k: Array = []
					for qi in rows:
						var k0 := maxi(k - 1, 0); var k1 := mini(k + 1, nkk - 1)
						if k == 0 or k == nkk - 1:
							c_k.append(CC[k][qi]); n_k.append(NN[k][qi]); q_k.append(QQ[k][qi])
						else:
							c_k.append((CC[k0][qi] + 2.0 * CC[k][qi] + CC[k1][qi]) * 0.25)
							n_k.append([((NN[k0][qi][0] + 2.0 * NN[k][qi][0] + NN[k1][qi][0]) * 0.25).normalized(), ((NN[k0][qi][1] + 2.0 * NN[k][qi][1] + NN[k1][qi][1]) * 0.25).normalized()])
							q_k.append((QQ[k0][qi] + 2.0 * QQ[k][qi] + QQ[k1][qi]) * 0.25)
					C2.append(c_k); N2.append(n_k); Q2.append(q_k)
				CC = C2; NN = N2; QQ = Q2
			for k in nkk:
				for qi in rows:
					verts.append(PP[k][qi]); norms.append(NN[k][qi][0]); uvs.append(QQ[k][qi])
					bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
					bverts.append(CC[k][qi]); bnorms.append(NN[k][qi][1])
					cols.append(Color(1, 1, 1, (0.0 if qi == 0 else (0.75 if qi == 1 else 1.0)) if arriba else (0.0 if qi == 0 else 1.0)))      # a = reborde (grosor del párpado)
			for k in cad.size() - 1:
				var o := base + k * rows
				for r in rows - 1:
					idx.append_array([o + r, o + r + 1, o + rows + r, o + r + 1, o + rows + r + 1, o + rows + r])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED; am.add_blend_shape("parpadeo")
	var b := []; b.resize(Mesh.ARRAY_MAX); b[Mesh.ARRAY_VERTEX] = bverts; b[Mesh.ARRAY_NORMAL] = bnorms
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [b])
	var lmat = mat
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null and (mat as ShaderMaterial).shader.code.contains("lid_rim"):
		lid_mat = (mat as ShaderMaterial).duplicate(); lid_mat.set_shader_parameter("lid_rim", 1.0); lmat = lid_mat
	am.surface_set_material(0, lmat)
	var mi := MeshInstance3D.new(); mi.name = "parpados"; mi.mesh = am; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	blinkers.append([mi, 0])
	print("PARPADOS: listos")

# ---------- costura del párpado cerrado: línea de piel un poco más oscura, invisible con el ojo abierto ----------
func _costura(raiz: Node) -> void:
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or f == null: return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _escala(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array(); var bverts := PackedVector3Array()
	for lado in [1, -1]:
		var cad: Array = []
		for i in J["pts"].size():
			if int(J["side"][i]) == lado and bool(J["up"][i]):
				var p: Array = J["pts"][i]; cad.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
		cad.sort_custom(func(a, b): return a[0] < b[0])
		if cad.size() < 4: continue
		var base := verts.size()
		for k in cad.size():
			var u: float = cad[k][0]; var p: Vector3 = cad[k][1]
			var pr := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.8)
			var borde := p + Vector3(0.0, -LID_UP_DROP * pr, 0.0007)
			var cerrado: Vector3 = borde + _blink_d(borde)
			verts.append(borde + Vector3(0.0, 0.00012, 0.00015)); verts.append(borde + Vector3(0.0, -0.00012, 0.00015))
			bverts.append(cerrado + Vector3(0.0, 0.00050, 0.0023)); bverts.append(cerrado + Vector3(0.0, -0.00090, 0.0025))
			norms.append(Vector3(0, 0, 1)); norms.append(Vector3(0, 0, 1))
			uvs.append(Vector2(u, 0.0)); uvs.append(Vector2(u, 1.0))
			bones.append_array([hueso, 0, 0, 0, hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
		for k in cad.size() - 1:
			var o := base + k * 2; idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED; am.add_blend_shape("parpadeo")
	var b := []; b.resize(Mesh.ARRAY_MAX); b[Mesh.ARRAY_VERTEX] = bverts; b[Mesh.ARRAY_NORMAL] = norms
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [b])
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/pliegue.gdshader"); mat.set_shader_parameter("costura", 1.0); mat.render_priority = 3
	am.surface_set_material(0, mat); mat_costura = mat
	var mi := MeshInstance3D.new(); mi.name = "costura"; mi.mesh = am; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	blinkers.append([mi, 0])
	print("COSTURA: lista")

# ---------- pliegue del párpado superior (la línea suave entre el párpado y la ceja), como geometría fina sobre la piel ----------
const PLIEGUE_ALTO := 0.0052      # m sobre el borde del párpado, en el centro del ojo
func pliegue(raiz: Node) -> void:
	if OS.get_environment("SIN_PLIEGUE") != "": return
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var low: MeshInstance3D = raiz.find_child("low", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or low == null or f == null: return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _ajusta(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var piel := {}
	for v in (low.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if absf(v.x) < 0.08 and v.y > 0.03 and v.y < 0.09 and v.z > 0.04:
			var kc := Vector2i(roundi(v.x / 0.0006), roundi(v.y / 0.0006)); piel[kc] = maxf(float(piel.get(kc, -1.0)), v.z)
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	for lado in [1, -1]:
		var cad: Array = []
		for i in J["pts"].size():
			if int(J["side"][i]) == lado and bool(J["up"][i]):
				var p: Array = J["pts"][i]; cad.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
		cad.sort_custom(func(a, b): return a[0] < b[0])
		if cad.size() < 4: continue
		var base := verts.size()
		for k in cad.size():
			var u: float = cad[k][0]; var p: Vector3 = cad[k][1]
			var alto := PLIEGUE_ALTO * (0.25 + 0.75 * sin(clampf(u, 0.0, 1.0) * PI * 0.85 + 0.25)) * (1.0 + 0.25 * u)      # arco que parte del lagrimal y se abre hacia la sien
			var ancho := 0.0035
			for fila in 2:
				var q := p + Vector3(float(lado) * u * 0.0012, alto + (0.0 if fila == 0 else -ancho * 0.7) + ancho * 0.3 * (1.0 - float(fila)), 0.0)      # fila 0 arriba, fila 1 abajo
				var kc := Vector2i(roundi(q.x / 0.0006), roundi(q.y / 0.0006)); var zs := -1.0
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]: zs = maxf(zs, float(piel.get(kc + Vector2i(dx, dy), -1.0)))
				q.z = (zs if zs > 0.0 else p.z) + 0.0014
				verts.append(q); norms.append(Vector3(0, 0, 1)); uvs.append(Vector2(u, float(fila)))
				bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
		for k in cad.size() - 1:
			var o := base + k * 2; idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/pliegue.gdshader"); am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.name = "pliegue"; mi.mesh = am; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	print("PLIEGUE: listo")

# ---------- carúncula (lagrimal) en 3D: solo en el lado de la nariz ----------
func caruncula(raiz: Node) -> void:
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or f == null: return
	var J: Dictionary = JSON.parse_string(f.get_as_text()); _escala(J)
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
	var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
	for lado in [1, -1]:
		var esq := Vector3.ZERO; var umin := 9.0; var cen := Vector3.ZERO; var cn := 0
		for i in J["pts"].size():
			if int(J["side"][i]) != lado: continue
			var p := Vector3(J["pts"][i][0], J["pts"][i][1], J["pts"][i][2]); cen += p; cn += 1
			if float(J["u"][i]) < umin: umin = float(J["u"][i]); esq = p      # esquina interior = u mínimo
		cen /= maxf(cn, 1.0)
		var hacia := Vector3(cen.x - esq.x, 0.0, 0.0).normalized()      # hacia dentro del ojo (lejos de la nariz)
		# dos lóbulos: la carúncula (bultito rosado) y un pliegue pequeño y más claro (plica) pegado al párpado
		for lob in [[0.0011, -0.00015, 0.00115, 0.0017, 0.00105]]:      # un solo lóbulo pequeño: el segundo se veía como otro punto rosa
			var c0: Vector3 = esq + hacia * float(lob[0]) + Vector3(0.0, float(lob[1]), 0.0016)
			var base := verts.size(); var NU := 14; var NV := 8
			for a in NV + 1:
				var th := PI * float(a) / float(NV)
				for b in NU + 1:
					var ph := TAU * float(b) / float(NU)
					var d := Vector3(sin(th) * cos(ph) * float(lob[2]), cos(th) * float(lob[3]), sin(th) * sin(ph) * float(lob[4]))
					d.z = absf(d.z) - 0.0002      # solo media esfera hacia delante
					verts.append(c0 + d)
					norms.append(Vector3(d.x / maxf(float(lob[2]), 1e-5) , d.y / maxf(float(lob[3]), 1e-5), maxf(d.z, 0.0003) / float(lob[4])).normalized())
					uvs.append(Vector2(float(b) / NU, float(a) / NV))
					bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
			for a in NV:
				for b in NU:
					var o := base + a * (NU + 1) + b
					idx.append_array([o, o + NU + 1, o + 1, o + 1, o + NU + 1, o + NU + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/caruncula.gdshader"); mat_caruncula = mat
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.name = "caruncula"; mi.mesh = am; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(mi); mi.skeleton = pest.skeleton; mi.skin = pest.skin
	print("CARUNCULA: lista")

# ---------- pestañas de pelo (3D) ----------
# Nacen en el borde del párpado (ojo_borde.json lo escribe vestido/ojos/moldear_ojos.py, pegado a la malla): las de arriba, largas, densas
# y curvadas hacia arriba y fuera; las de abajo, cortas y claras. Al parpadear se ocultan y vuelven las pestañas del modelo.
var lashes_new: MeshInstance3D
var lashes_old: Array = []
const PEST_ARRIBA := 190      # por ojo
const PEST_ABAJO := 44
const PEST_ALTO := 0.0062        # m de alto de la cinta de arriba
const PEST_ALTO_ABAJO := 0.0022
const PEST_BAJA := 0.0045     # m que baja la raíz de las de arriba con el párpado cerrado
const PEST_ENT := 0.0015      # m con entornar = 1

func pestanas3d(raiz: Node) -> void:
	var pest: MeshInstance3D = raiz.find_child("pestanas", true, false)
	var f := FileAccess.open("res://elf_preview/ojo_borde.json", FileAccess.READ)
	if pest == null or pest.skin == null or f == null: print("PESTAÑAS3D: faltan datos"); return
	var J: Dictionary = JSON.parse_string(f.get_as_text())
	var sk: Skeleton3D = pest.get_node(pest.skeleton); var hb := sk.find_bone("Head"); var hueso := -1
	for i in pest.skin.get_bind_count():
		if pest.skin.get_bind_name(i) == "Head" or pest.skin.get_bind_bone(i) == hb: hueso = i
	if hueso < 0: return
	var piel := {}      # celda de 0,6 mm (x, y) -> z máxima de la piel de la cara
	var low: MeshInstance3D = raiz.find_child("low", true, false)
	if low != null:
		var vl: PackedVector3Array = low.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in vl:
			if absf(v.x) < 0.08 and v.y > 0.03 and v.y < 0.09 and v.z > 0.04:
				var kc := Vector2i(roundi(v.x / 0.0006), roundi(v.y / 0.0006))
				piel[kc] = maxf(float(piel.get(kc, -1.0)), v.z)
	var ctr_ojo := {}
	for lado0 in [1, -1]:
		var sm := Vector3.ZERO; var cn := 0
		for i in J["pts"].size():
			if int(J["side"][i]) == lado0:
				var p0: Array = J["pts"][i]; sm += Vector3(p0[0], p0[1], 0.0); cn += 1
		ctr_ojo[lado0] = sm / maxf(cn, 1.0)
	var am := ArrayMesh.new()
	var mats: Array = []
	for arriba in [true, false]:
		var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
		var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
		for lado in [1, -1]:
			var cadena: Array = []
			for i in J["pts"].size():
				if int(J["side"][i]) == lado and bool(J["up"][i]) == arriba:
					var p: Array = J["pts"][i]; cadena.append([float(J["u"][i]), Vector3(p[0], p[1], p[2])])
			cadena.sort_custom(func(a, b): return a[0] < b[0])
			if cadena.size() < 3: continue
			var ctr: Vector3 = ctr_ojo[lado]
			var N := 48; var filas := 5
			for capa in 1:
				var base := verts.size()
				for k in N + 1:
					var uu := clampf(float(k) / float(N), 0.0, 1.0)
					if not arriba: uu = lerpf(0.10, 0.86, float(k) / float(N))
					var j := 0
					while j < cadena.size() - 2 and cadena[j + 1][0] < uu: j += 1
					var ua: float = cadena[j][0]; var ub: float = cadena[j + 1][0]
					var root: Vector3 = (cadena[j][1] as Vector3).lerp(cadena[j + 1][1], clampf((uu - ua) / maxf(ub - ua, 1e-5), 0.0, 1.0))
					root += Vector3(0.0, (-0.0003 if arriba else 0.0006), 0.0011 if arriba else 0.0016)
					var tg3: Vector3 = (cadena[mini(j + 1, cadena.size() - 1)][1] as Vector3) - (cadena[j][1] as Vector3)
					var tg2 := Vector2(tg3.x, tg3.y).normalized()
					var nrm2 := Vector2(-tg2.y, tg2.x)
					if nrm2.dot(Vector2(root.x - ctr.x, root.y - ctr.y)) < 0.0: nrm2 = -nrm2
					var H := (PEST_ALTO if arriba else PEST_ALTO_ABAJO) * (0.80 if capa == 1 else 1.0)
					H *= clampf(uu / 0.06, 0.35, 1.0) * clampf((1.0 - uu) / 0.04 + 0.5, 0.5, 1.0)
					if not arriba: H *= clampf(minf(float(k), float(N - k)) / 7.0, 0.12, 1.0)      # las de abajo se afinan hacia los dos extremos: sin corte seco
					var dir0 := (Vector3(nrm2.x, nrm2.y, 0.0) * (0.85 if arriba else 0.90) + Vector3(float(lado) * 0.18 * uu, 0.0, 0.50 if arriba else 0.55)).normalized()
					for r in filas:
						var fr := float(r) / float(filas - 1)
						var pos := root + dir0 * (H * fr) + (Vector3(0, 1, 0) * (0.22 * H * fr * fr) if arriba else Vector3(0, -0.10, 0) * H * fr * fr)
						var kc := Vector2i(roundi(pos.x / 0.0006), roundi(pos.y / 0.0006)); var zs := -1.0
						for dx in [-1, 0, 1]:
							for dy in [-1, 0, 1]: zs = maxf(zs, float(piel.get(kc + Vector2i(dx, dy), -1.0)))
						if arriba and zs > 0.0 and pos.z < zs + 0.0006: pos.z = zs + 0.0006
						if not arriba: pos.z = maxf(pos.z, root.z)
						verts.append(pos); norms.append(Vector3(0, 0, 1))
						uvs.append(Vector2(clampf(uu + (0.02 if capa == 1 else 0.0), 0.0, 1.0), (1.0 - fr) if arriba else fr))
						bones.append_array([hueso, 0, 0, 0]); wts.append_array([1.0, 0.0, 0.0, 0.0])
				for k in N:
					for r in filas - 1:
						var o := base + k * filas + r
						idx.append_array([o, o + 1, o + filas, o + 1, o + filas + 1, o + filas])
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := ShaderMaterial.new(); mat.shader = load("res://elf_preview/lash_tex.gdshader")
		mat.set_shader_parameter("tex", _tex("res://elf_preview/assets/pest_sup.png" if arriba else "res://elf_preview/assets/pest_inf.png"))
		if not arriba: mat.set_shader_parameter("col", Vector3(0.16, 0.12, 0.10))
		am.surface_set_material(am.get_surface_count() - 1, mat)
	lashes_new = MeshInstance3D.new(); lashes_new.name = "pestanas_pelo"; lashes_new.mesh = am
	lashes_new.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lashes_new.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	pest.get_parent().add_child(lashes_new); lashes_new.skeleton = pest.skeleton; lashes_new.skin = pest.skin
	lashes_old = [pest]
	print("PESTAÑAS3D: cintas con textura CC0 (MakeHuman)")

var _telas := {}
var TELA_TINTE := Color(0.84, 0.82, 0.77)
var TELA_NORMAL := float(OS.get_environment("TELA_NORMAL")) if OS.get_environment("TELA_NORMAL") != "" else 1.6
func _tela(que: String) -> StandardMaterial3D:      # misma receta que vestido/mat2.py: albedo sRGB, ORM (verde = rugosidad, azul = metal), normal 0.8, sin culling
	if _telas.has(que): return _telas[que]
	var D := "/home/yss/models/pipeline/elfa_final/vestido/"
	var mt := StandardMaterial3D.new(); mt.resource_name = que + "_blanco"
	mt.albedo_texture = _img(D + que + "_blanco_albedo.jpg")
	var orm := _img(D + que + "_blanco_orm.jpg")
	mt.roughness_texture = orm; mt.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mt.metallic_texture = orm; mt.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE; mt.metallic = 1.0
	mt.normal_enabled = true; mt.normal_texture = _img(D + que + "_normal.png"); mt.normal_scale = TELA_NORMAL
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt.albedo_color = TELA_TINTE; mt.metallic_specular = 0.35      # marfil (multiplica la textura) y menos brillo especular: el blanco puro se quemaba y borraba el bordado
	mt.rim_enabled = true; mt.rim = 0.5; mt.rim_tint = 0.6      # el sheen de Blender (0.8) no existe en Godot: un poco de borde suave
	_telas[que] = mt; return mt

func _img(p: String) -> ImageTexture:
	var im := Image.load_from_file(p)
	if im == null: push_error("no carga " + p); return null
	im.generate_mipmaps(); return ImageTexture.create_from_image(im)

# (PROBADO Y DESCARTADO, solo con FALDA_FIX=1: dejaba la pierna más a la vista.) La falda va pesada a los muslos: al andar, la tela sigue a la pierna y se abre dejándola a la vista. Se pasa parte del peso de Thigh/Shin al hueso de cadera del mismo lado (HipMid), que no oscila con el paso. Solo en memoria, el GLB no cambia.
var FALDA_K := float(OS.get_environment("FALDA_K")) if OS.get_environment("FALDA_K") != "" else 0.6
func _suelta_falda(mi: MeshInstance3D, raiz: Node) -> void:
	var sk: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]; var skin := mi.skin
	if skin == null or mi.mesh == null: return
	var idx := {}
	for b in skin.get_bind_count():
		var nb := String(skin.get_bind_name(b)); if nb == "" and skin.get_bind_bone(b) >= 0: nb = sk.get_bone_name(skin.get_bind_bone(b))
		idx[nb] = b
	var dest := {}
	for lado in ["L", "R"]:
		for p in ["Thigh.", "Shin."]:
			if idx.has(p + lado) and idx.has("HipMid." + lado): dest[idx[p + lado]] = idx["HipMid." + lado]
	if dest.is_empty(): return
	var am := ArrayMesh.new(); var movidos := 0
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s); var B: PackedInt32Array = a[Mesh.ARRAY_BONES]; var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var np: int = B.size() / (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for v in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			var mover := 0.0; var hip := -1
			for k in np:
				if dest.has(B[v * np + k]) and W[v * np + k] > 0.0: mover += W[v * np + k] * FALDA_K; hip = dest[B[v * np + k]]
			if hip < 0: continue
			# quita el peso a los huesos de pierna y se lo da a la cadera (ocupando una ranura libre o la de la pierna)
			for k in np:
				if dest.has(B[v * np + k]) and W[v * np + k] > 0.0: W[v * np + k] *= (1.0 - FALDA_K)
			var slot := -1
			for k in np:
				if B[v * np + k] == hip and W[v * np + k] > 0.0: slot = k
			if slot < 0:
				for k in np:
					if W[v * np + k] <= 0.0: slot = k; break
			if slot < 0:
				var mn := 99.0
				for k in np:
					if W[v * np + k] < mn: mn = W[v * np + k]; slot = k
			B[v * np + slot] = hip; W[v * np + slot] = (W[v * np + slot] if B[v * np + slot] == hip and W[v * np + slot] > 0.0 else 0.0) + mover; movidos += 1
			var sw := 0.0
			for k in np: sw += W[v * np + k]
			for k in np: W[v * np + k] /= sw
		a[Mesh.ARRAY_BONES] = B; a[Mesh.ARRAY_WEIGHTS] = W
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mi.mesh.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE))
		am.surface_set_material(s, mi.mesh.surface_get_material(s))
	mi.mesh = am; print("FALDA: pesos de pierna aflojados en ", movidos, " vértices (k=", FALDA_K, ")")
