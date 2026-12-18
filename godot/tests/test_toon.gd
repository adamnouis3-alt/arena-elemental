## Estilo anime (toon_kit.gd): shaders toon, contorno, conversión de StandardMaterial3D y copia en vivo del color.
extends RefCounted

const Toon := preload("res://scripts/game/toon_kit.gd")
const Settings := preload("res://scripts/game/settings.gd")


func run(h) -> void:
	for v in ["o", "s", "t"]:
		var s := Toon.shader(v)
		h.ok(s != null and s.code.contains("void light()"), "shader toon " + v)
	var m := Toon.mat(Color.RED, {"outline": true})
	h.ok(m.next_pass is ShaderMaterial, "mat con contorno")
	h.eq(m.get_shader_parameter("albedo"), Color.RED, "color del toon")
	# conversión
	var conv = Toon.Converter.new()
	h.tree.root.add_child(conv)
	h.ok(Toon.active(), "activo con el Converter en el árbol")
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.2, 0.6, 0.3)
	mi.material_override = sm
	var fx := MeshInstance3D.new()
	fx.mesh = SphereMesh.new()
	var um := StandardMaterial3D.new()
	um.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fx.material_override = um
	var skip := MeshInstance3D.new()
	skip.mesh = BoxMesh.new()
	skip.material_override = sm
	skip.set_meta("no_toon", true)
	var big := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(100, 100)
	big.mesh = pm
	big.material_override = StandardMaterial3D.new()
	var root := Node3D.new()
	for n in [mi, fx, skip, big]:
		root.add_child(n)
	h.tree.root.add_child(root)
	conv.convert_tree(root)
	h.ok(mi.material_override is ShaderMaterial, "StandardMaterial3D sombreado → toon")
	h.ok(mi.material_override.next_pass != null, "malla pequeña: con contorno")
	h.ok(big.material_override is ShaderMaterial and big.material_override.next_pass == null, "malla grande: sin contorno")
	h.ok(fx.material_override == um, "los efectos sin sombrear no se tocan")
	h.ok(skip.material_override == sm, "no_toon respeta el material")
	var mi2 := MeshInstance3D.new()
	mi2.mesh = BoxMesh.new()
	mi2.material_override = sm
	root.add_child(mi2)
	conv.convert_tree(mi2)
	h.ok(mi2.material_override == mi.material_override, "caché: mismo material toon para el mismo original")
	sm.albedo_color = Color(0.9, 0.1, 0.1)
	conv.sync()
	h.eq(mi.material_override.get_shader_parameter("albedo"), Color(0.9, 0.1, 0.1), "el cambio de color en vivo llega al toon")
	root.queue_free()
	conv.queue_free()
	h.tree.root.remove_child(conv)
	h.ok(not Toon.active(), "inactivo al quitar el Converter")
	# textura de emisión y triplanar se copian
	var em := StandardMaterial3D.new()
	em.emission_enabled = true
	em.emission_texture = PlaceholderTexture2D.new()
	em.uv1_triplanar = true
	em.albedo_texture = PlaceholderTexture2D.new()
	var tm := Toon.from_standard(em, false)
	h.ok(tm.get_shader_parameter("use_emission_tex") == true, "textura de emisión copiada")
	h.ok(tm.get_shader_parameter("triplanar") == true, "triplanar copiado")
	var nm := StandardMaterial3D.new()
	nm.normal_enabled = true
	nm.normal_texture = PlaceholderTexture2D.new()
	nm.normal_scale = 0.8
	var tn := Toon.from_standard(nm, true)
	h.ok(tn.get_shader_parameter("use_nrm") == true and is_equal_approx(float(tn.get_shader_parameter("nrm_k")), 0.8), "mapa de normales copiado")
	h.ok(Toon.from_standard(StandardMaterial3D.new(), true).get_shader_parameter("use_nrm") != true, "sin mapa de normales: apagado")
	h.ok(Toon.shader_code("o").contains("AO = mix(1.0 - ao_k") and Toon.shader_code("s").contains("ao_k"), "oclusión de cielo (sin SSAO en Compatibility): lo que mira al suelo recibe menos ambiente")
	# ajuste
	h.eq(Settings.defaults().estilo, "anime", "estilo por defecto: anime")
	h.eq(Settings.sanitize({"estilo": "raro"}).estilo, "anime", "estilo desconocido → anime")
	h.eq(Settings.sanitize({"estilo": "clasico"}).estilo, "anime", "un «clasico» guardado se corrige a anime (siempre anime)")
	h.finished = true
