## Suelo encantado en 3D bajo el menú principal (menu_backdrop.gd lo pone encima del cielo pintado por shader):
## un altar de losas con un círculo de runas grabado que brilla, escalón, ocho menhires con runas, cristales que
## flotan, hierba que se mece, flores luminosas, líneas de energía en el suelo y motas que suben. Se dibuja en un
## SubViewport transparente con su propio World3D (no toca el mundo del juego que carga detrás).
##
## Parámetros (los anima menu_cinematic.gd a través de menu_backdrop.gd set_param):
##   glow  brillo del círculo y de las runas (1 en el menú)
##   dive  0..1: la cámara avanza hasta el altar, se pone encima y baja en espiral hasta dentro del círculo;
##         sube una columna de luz y tres anillos de runas se elevan alrededor.
## target_y: fracción de la altura de pantalla donde debe quedar el centro del círculo (bajo los botones).
extends SubViewportContainer

const C_VIO := Color(0.475, 0.322, 0.8)
const C_VIO_L := Color(0.69, 0.518, 1.0)
const C_GOLD := Color(0.831, 0.718, 0.49)
const DAIS_R := 5.2
const SEED := 7
const FOV := 34.0

var vp: SubViewport
var cam: Camera3D
var root3d: Node3D
var glow := 1.0
var dive := 0.0
var target_y := 0.88
var t := 0.0
var _mats: Array = [] # materiales con uniform glow / dive / time propio
var crystals: Array = [] # [Node3D, base_y, fase]
var lifts: Array = [] # anillos de runas que se elevan en la cinemática
var pillar: MeshInstance3D
var center_light: OmniLight3D
var motes: GPUParticles3D
var noise := FastNoiseLite.new()


func _init() -> void:
	name = "suelo_3d"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new()
	vp.name = "vista"
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if DisplayServer.get_name() != "headless" else SubViewport.UPDATE_DISABLED
	add_child(vp)
	noise.seed = SEED
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	_build()


# ------------------------------------------------------------------------------------------------ altura del suelo
## Altura del terreno en (x, z): llano alrededor del altar, colinas suaves que enmarcan a los lados y al fondo.
func ground_h(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
	var rise := smoothstep(9.0, 34.0, r)
	var side := smoothstep(6.0, 26.0, absf(x)) # más alto a los lados que delante de la cámara
	return rise * (0.5 + 2.6 * n) * (0.35 + 0.65 * side) + (n - 0.5) * 0.35 * smoothstep(6.5, 9.0, r) - 0.05


# ------------------------------------------------------------------------------------------------ construcción
func _build() -> void:
	root3d = Node3D.new()
	root3d.name = "escena"
	vp.add_child(root3d)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.18, 0.36)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.05
	cam.far = 200.0
	root3d.add_child(cam)
	# luz de luna fría y la luz violeta del círculo
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.95)
	moon.light_energy = 0.7
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 40.0
	moon.rotation_degrees = Vector3(-32, 25, 0) # desde delante a la izquierda: se ven las caras de los menhires
	root3d.add_child(moon)
	center_light = OmniLight3D.new()
	center_light.light_color = C_VIO_L
	center_light.light_energy = 3.0
	center_light.omni_range = 16.0
	center_light.omni_attenuation = 1.4
	center_light.position = Vector3(0, 1.1, 0)
	root3d.add_child(center_light)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.45, 0.55, 1.0)
	rim.light_energy = 1.6
	rim.omni_range = 22.0
	rim.position = Vector3(0, 6, -12)
	root3d.add_child(rim)
	_build_ground()
	_build_dais()
	_build_stones()
	_build_crystals()
	_build_grass()
	_build_flowers()
	_build_motes()
	_build_cinematic()
	_mark_no_toon(root3d)
	_place_cam()


## El conversor del estilo normal (toon_kit.gd) no toca esta escena: sus materiales son propios.
func _mark_no_toon(n: Node) -> void:
	if n is GeometryInstance3D:
		n.set_meta("no_toon", true)
	for ch in n.get_children():
		_mark_no_toon(ch)


func _mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	_mats.append(m)
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, nm := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if nm != "":
		mi.name = nm
	root3d.add_child(mi)
	return mi


## Terreno: malla polar (anillos más separados lejos), alturas de ground_h, fundido a transparente en el horizonte.
func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var SEG := 160
	var radii: Array = []
	var r := 5.0
	while r < 90.0:
		radii.append(r)
		r += 0.35 + r * 0.07
	for i in radii.size():
		for s in SEG + 1:
			var a := TAU * float(s) / SEG
			var x := cos(a) * float(radii[i])
			var z := sin(a) * float(radii[i])
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, ground_h(x, z), z))
	for i in radii.size() - 1:
		for s in SEG:
			var a0 := i * (SEG + 1) + s
			var b0 := (i + 1) * (SEG + 1) + s
			st.add_index(a0)
			st.add_index(b0)
			st.add_index(a0 + 1)
			st.add_index(a0 + 1)
			st.add_index(b0)
			st.add_index(b0 + 1)
	st.generate_normals()
	var m := _mat(GROUND_SHADER)
	var mi := _add_mesh(st.commit(), m, Vector3.ZERO, "terreno")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_dais() -> void:
	var top := CylinderMesh.new()
	top.top_radius = DAIS_R
	top.bottom_radius = DAIS_R + 0.25
	top.height = 0.5
	top.radial_segments = 96
	top.rings = 1
	_add_mesh(top, _mat(DAIS_SHADER), Vector3(0, 0.25, 0), "altar")
	var step := CylinderMesh.new()
	step.top_radius = DAIS_R + 1.05
	step.bottom_radius = DAIS_R + 1.35
	step.height = 0.26
	step.radial_segments = 96
	step.rings = 1
	var sm := _mat(DAIS_SHADER)
	sm.set_shader_parameter("is_step", 1.0)
	_add_mesh(step, sm, Vector3(0, 0.1, 0), "escalon")


## Malla de roca facetada: cilindro con los vértices movidos por ruido y normales planas (estilo del juego).
func _rock_mesh(h: float, r0: float, r1: float, sd: int, seg := 7) -> Mesh:
	var cm := CylinderMesh.new()
	cm.top_radius = r1
	cm.bottom_radius = r0
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 4
	var arr := cm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n2 := FastNoiseLite.new()
	n2.seed = sd
	n2.frequency = 1.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var moved := PackedVector3Array()
	moved.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var k := 1.0 + 0.22 * n2.get_noise_3d(v.x * 2.0, v.y, v.z * 2.0)
		var top_k := clampf((v.y + h * 0.5) / h, 0.0, 1.0)
		v.x *= k
		v.z *= k * 0.72 # losas: más anchas que gruesas
		if top_k > 0.99: # cima irregular e inclinada
			v.y += n2.get_noise_2d(v.x * 3.0, v.z * 3.0) * 0.35 - v.x * 0.25
		moved[i] = v
	for j in range(0, idx.size(), 3):
		var a := moved[idx[j]]
		var b := moved[idx[j + 1]]
		var c := moved[idx[j + 2]]
		var nrm := (b - a).cross(c - a).normalized() * -1.0
		for v in [a, b, c]:
			st.set_normal(nrm)
			st.set_uv(Vector2(v.x, v.y))
			st.add_vertex(v)
	return st.commit()


func _build_stones() -> void:
	var m := _mat(STONE_SHADER)
	for i in 8: # en el semicírculo del fondo y a los lados (nada delante de la cámara)
		var a := deg_to_rad(lerpf(178.0, 362.0, float(i) / 7.0))
		var rr := 8.6 + 0.4 * sin(i * 2.1)
		var h := 3.0 + 1.6 * fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var p := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		p.y = ground_h(p.x, p.z) + h * 0.5 - 0.25
		var mi := _add_mesh(_rock_mesh(h, 0.62, 0.42, 30 + i), m, p, "menhir_%d" % i)
		mi.look_at_from_position(p, Vector3(0, p.y, 0), Vector3.UP) # la cara de las runas mira al círculo
		mi.rotate_object_local(Vector3.FORWARD, 0.06 * sin(i * 3.7)) # un poco ladeados
	# rocas sueltas y escombros
	for i in 14:
		var a := TAU * fposmod(i * 0.618, 1.0)
		var rr := 7.0 + 9.0 * fposmod(i * 0.381 + 0.2, 1.0)
		var s := 0.35 + 0.5 * fposmod(i * 0.7071, 1.0)
		var p := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		if p.z > 2.0 and absf(p.x) < 9.0:
			continue # delante de la cámara queda libre
		p.y = ground_h(p.x, p.z) + s * 0.25
		var mi := _add_mesh(_rock_mesh(s, s * 0.9, s * 0.6, 80 + i, 6), m, p, "roca_%d" % i)
		mi.rotation = Vector3(0.3 * sin(i), a, 0.2 * cos(i * 1.3))


func _crystal_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	var top := Vector3(0, 1.0, 0)
	var bot := Vector3(0, -0.55, 0)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * 0.22, 0.25, sin(a0) * 0.22)
		var p1 := Vector3(cos(a1) * 0.22, 0.25, sin(a1) * 0.22)
		for tri in [[top, p1, p0], [bot, p0, p1]]:
			var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(nrm)
				st.add_vertex(v)
	return st.commit()


func _halo_mat(col: Color, size_k := 1.0) -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.35))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = col
	m.no_depth_test = false
	m.disable_receive_shadows = true
	return m


func _build_crystals() -> void:
	var m := _mat(CRYSTAL_SHADER)
	var mesh := _crystal_mesh()
	var spots := [Vector3(-6.4, 2.6, -4.2), Vector3(6.6, 3.1, -3.6), Vector3(-5.6, 3.6, -8.6), Vector3(5.8, 2.4, -8.8), Vector3(-8.6, 1.9, 1.6), Vector3(8.8, 2.2, 1.2)]
	for i in spots.size():
		var piv := Node3D.new()
		piv.position = spots[i]
		root3d.add_child(piv)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.scale = Vector3.ONE * (0.8 + 0.35 * (i % 3))
		mi.rotation = Vector3(0.25 * sin(i * 1.7), 0, 0.25 * cos(i * 2.3))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.add_child(mi)
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.4, 2.4) * mi.scale.x
		halo.mesh = q
		halo.material_override = _halo_mat(Color(C_VIO_L, 0.55))
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.add_child(halo)
		var l := OmniLight3D.new()
		l.light_color = C_VIO_L
		l.light_energy = 0.9
		l.omni_range = 4.0
		piv.add_child(l)
		crystals.append([piv, spots[i].y, float(i) * 1.37])


## Hierba: MultiMesh de briznas (3 tramos, se estrechan) con viento por instancia; más densa junto a los menhires.
func _build_grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 3
	for i in segs:
		var y0 := float(i) / segs
		var y1 := float(i + 1) / segs
		var w0 := 0.045 * (1.0 - y0)
		var w1 := 0.045 * (1.0 - y1)
		var quad := [Vector3(-w0, y0, 0), Vector3(w0, y0, 0), Vector3(w1, y1, 0), Vector3(-w1, y1, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(Vector2(0.5, 1.0 - quad[k].y))
			st.add_vertex(quad[k])
	var blade := st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = blade
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var pts: Array = []
	var tries := 0
	while pts.size() < 5500 and tries < 40000:
		tries += 1
		var a := rng.randf() * TAU
		var rr := 6.3 + pow(rng.randf(), 1.5) * 24.0
		var x := cos(a) * rr
		var z := sin(a) * rr
		if z > 5.5 and absf(x) < 1.6 + (z - 5.5) * 0.08: # camino de losas hacia la cámara
			continue
		pts.append(Vector3(x, ground_h(x, z), z))
	mm.instance_count = pts.size()
	for i in pts.size():
		var p: Vector3 = pts[i]
		var s := rng.randf_range(0.3, 0.65) * (1.0 + 0.6 * smoothstep(12.0, 30.0, Vector2(p.x, p.z).length()))
		var b := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3(1, 0, 0), rng.randf_range(-0.2, 0.2))
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3(1.0, s, 1.0)), p))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "hierba"
	mmi.multimesh = mm
	mmi.material_override = _mat(GRASS_SHADER)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3d.add_child(mmi)


func _build_flowers() -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 8
	sm.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sm
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 3
	mm.instance_count = 260
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		var rr := 6.6 + pow(rng.randf(), 1.3) * 16.0
		var x := cos(a) * rr
		var z := sin(a) * rr
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.6, 1.4)), Vector3(x, ground_h(x, z) + rng.randf_range(0.12, 0.3), z)))
		mm.set_instance_custom_data(i, Color(rng.randf(), 1.0 if rng.randf() < 0.18 else 0.0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "flores"
	mmi.multimesh = mm
	mmi.material_override = _mat(FLOWER_SHADER)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3d.add_child(mmi)


func _build_motes() -> void:
	motes = GPUParticles3D.new()
	motes.name = "motas"
	motes.amount = 220
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 24, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 9.0
	pm.emission_ring_inner_radius = 0.5
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, 0.12, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 4.0
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 0.8))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var hm := _halo_mat(Color(C_VIO_L.r * 1.6, C_VIO_L.g * 1.6, C_VIO_L.b * 1.6, 1.0))
	hm.vertex_color_use_as_albedo = true
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = hm
	motes.draw_pass_1 = q
	root3d.add_child(motes)


## Columna de luz y anillos de runas que se elevan (solo en la cinemática: dive > 0).
func _build_cinematic() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 48
	cm.cap_top = false
	cm.cap_bottom = false
	pillar = _add_mesh(cm, _mat(PILLAR_SHADER), Vector3(0, 0, 0), "columna")
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.visible = false
	for i in 3:
		var pm := PlaneMesh.new()
		pm.size = Vector2(1, 1)
		var m := _mat(RUNE_RING_SHADER)
		m.set_shader_parameter("seed", float(i) * 3.1)
		var mi := _add_mesh(pm, m, Vector3.ZERO, "anillo_%d" % i)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		lifts.append(mi)


# ------------------------------------------------------------------------------------------------ cámara y animación
func set_param(k: String, v: float) -> void:
	match k:
		"glow":
			glow = v
		"dive":
			dive = v


## Cámara del menú: delante del altar, mirando al centro de forma que quede a target_y de la pantalla. Con dive
## avanza, se pone encima del círculo y baja girando hasta dentro.
func _place_cam() -> void:
	var sway := Vector3(sin(t * 0.11) * 0.6, sin(t * 0.07) * 0.18, sin(t * 0.05) * 0.4) # movimiento lento de cámara
	var base := Vector3(0, 6.2, 21.5) + sway
	var center := Vector3(0, 0.45, 0)
	# inclinación para que el centro caiga en target_y (0,5 = mitad de pantalla)
	var ndc := (target_y - 0.5) * 2.0 # positivo hacia abajo
	var off := atan(ndc * tan(deg_to_rad(cam.fov) * 0.5))
	var d := base - center
	var down := atan2(d.y, Vector2(d.x, d.z).length())
	var pitch := -(down - off)
	var look_dir := Vector3(-d.x, 0, -d.z).normalized()
	var base_basis := Basis.looking_at(look_dir, Vector3.UP).rotated(Basis.looking_at(look_dir, Vector3.UP).x, pitch)
	if dive <= 0.0001:
		cam.transform = Transform3D(base_basis, base)
		cam.fov = FOV
		return
	# 0 → 0,55: hacia el altar y por encima; 0,55 → 1: espiral hacia abajo dentro del círculo
	var a := smoothstep(0.0, 0.6, dive)
	var b := smoothstep(0.5, 1.0, dive)
	var spin := b * b * 2.4
	var above := Vector3(sin(spin) * 2.2 * (1.0 - b), lerpf(9.5, 0.9, b * b), cos(spin) * 2.2 * (1.0 - b) + 1.5 * (1.0 - a))
	var pos := base.lerp(above, a)
	var top := Basis.looking_at(Vector3(0, -1, 0), Vector3(-sin(spin), 0, -cos(spin)))
	var bs := base_basis.slerp(top, smoothstep(0.15, 0.7, dive))
	cam.transform = Transform3D(bs, pos)
	cam.fov = lerpf(FOV, 62.0, b)


func _process(dt: float) -> void:
	# Rendimiento: con UPDATE_ALWAYS la vista 3D se seguía dibujando (MSAA 2x, ~500 llamadas) durante toda la
	# partida, con el menú oculto. Solo se dibuja mientras se ve.
	var shown := is_visible_in_tree() and DisplayServer.get_name() != "headless"
	var mode := SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if vp.render_target_update_mode != mode: vp.render_target_update_mode = mode
	if not shown:
		return
	t += dt
	_place_cam()
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("glow", glow)
		(m as ShaderMaterial).set_shader_parameter("dive", dive)
	center_light.light_energy = 3.0 * glow * (0.85 + 0.15 * sin(t * 1.4)) + dive * 2.0
	for c in crystals:
		var piv: Node3D = c[0]
		piv.position.y = float(c[1]) + sin(t * 0.8 + float(c[2])) * 0.25 + dive * dive * 3.0
		piv.rotation.y = t * 0.35 + float(c[2])
	# columna y anillos
	var pk := smoothstep(0.2, 0.65, dive)
	pillar.visible = pk > 0.001
	pillar.scale = Vector3(lerpf(0.3, 1.6, pk), 40.0 * pk, lerpf(0.3, 1.6, pk))
	pillar.position.y = 20.0 * pk
	for i in lifts.size():
		var mi: MeshInstance3D = lifts[i]
		var k := smoothstep(0.1 + i * 0.08, 0.7 + i * 0.05, dive)
		mi.visible = k > 0.001
		var s := lerpf(DAIS_R * 1.9, 2.6 + i * 1.4, k)
		mi.scale = Vector3(s, 1, s)
		mi.position.y = 0.55 + k * (1.6 + i * 1.7)
		mi.rotation.y = t * (0.25 + i * 0.2) * (1.0 if i % 2 == 0 else -1.0)
		(mi.material_override as ShaderMaterial).set_shader_parameter("alpha", k * (1.0 - smoothstep(0.92, 1.0, dive)))


## La escena 3D en coordenadas de pantalla del contenedor (pruebas): centro del círculo.
func circle_screen() -> Vector2:
	return cam.unproject_position(Vector3(0, 0.45, 0))


# ------------------------------------------------------------------------------------------------ shaders
const NOISE_LIB := """
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { float s = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { s += a * vn(p); p = p * 2.03 + 17.1; a *= 0.5; } return s; }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }
// círculo de runas en coordenadas locales (radio 1 = borde): anillos, marcas, runas que giran y hexagrama
float rune_circle(vec2 q, float t, float sd) {
	float r = length(q);
	float a = atan(q.y, q.x);
	float aa = fwidth(r) * 1.2 + 0.002;
	float v = 0.0;
	v += smoothstep(aa + 0.006, 0.0, abs(r - 0.93));
	v += smoothstep(aa + 0.004, 0.0, abs(r - 0.87)) * 0.8;
	v += smoothstep(aa + 0.004, 0.0, abs(r - 0.6)) * 0.85;
	v += smoothstep(aa + 0.003, 0.0, abs(r - 0.56)) * 0.6;
	v += smoothstep(aa + 0.003, 0.0, abs(r - 0.3)) * 0.7;
	float tk = fract((a + t * 0.04) * 72.0 / 6.2832);
	v += smoothstep(0.35, 0.3, abs(tk - 0.5)) * step(0.87, r) * step(r, 0.93) * 0.45;
	// runas: celdas con trazos verticales / diagonales según el azar
	float ra = (a - t * 0.06) * 28.0 / 6.2832;
	float cell = floor(ra);
	float fx = fract(ra);
	float fy = (r - 0.63) / 0.21;
	if (fy > 0.0 && fy < 1.0) {
		float h = h21(vec2(cell, sd));
		float g = 0.0;
		g += smoothstep(0.06, 0.02, abs(fx - 0.5)) * step(0.3, h);
		g += smoothstep(0.06, 0.02, abs(fx - fy)) * step(0.55, h) * step(fy, 0.7);
		g += smoothstep(0.06, 0.02, abs(fx - (1.0 - fy))) * step(h, 0.45) * step(0.3, fy);
		g += smoothstep(0.07, 0.03, abs(fy - 0.5)) * step(0.7, h) * step(0.2, fx) * step(fx, 0.8);
		g *= smoothstep(0.0, 0.1, fx) * smoothstep(1.0, 0.9, fx) * smoothstep(0.0, 0.1, fy) * smoothstep(1.0, 0.9, fy);
		v += g * 0.9;
	}
	// hexagrama
	for (int i = 0; i < 3; i++) {
		vec2 s = rot(float(i) * 1.0472 + t * 0.02) * q;
		v += smoothstep(aa + 0.004, 0.0, abs(s.y - 0.28)) * step(abs(s.x), 0.485) * step(r, 0.57) * 0.6;
		v += smoothstep(aa + 0.004, 0.0, abs(s.y + 0.28)) * step(abs(s.x), 0.485) * step(r, 0.57) * 0.6;
	}
	// núcleo
	v += smoothstep(0.09, 0.0, r) * 0.5;
	return v;
}
"""

const GROUND_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
uniform float glow = 1.0;
uniform float dive = 0.0;
varying vec3 wp;
""" + NOISE_LIB + """
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = length(wp.xz);
	float n = fbm(wp.xz * 0.35);
	float n2 = fbm(wp.xz * 2.2 + 7.0);
	vec3 moss = vec3(0.035, 0.07, 0.07);
	vec3 soil = vec3(0.06, 0.05, 0.075);
	vec3 col = mix(soil, moss, smoothstep(0.35, 0.65, n));
	col *= 0.75 + 0.5 * n2;
	// camino de losas hacia la cámara
	float path = step(5.3, wp.z) * smoothstep(1.7, 1.4, abs(wp.x) - (wp.z - 5.5) * 0.08);
	vec2 tl = vec2(wp.x * 1.4, wp.z * 1.1);
	tl.x += step(1.0, mod(floor(tl.y), 2.0)) * 0.5;
	vec2 ft = abs(fract(tl) - 0.5);
	float seam = smoothstep(0.42, 0.47, max(ft.x, ft.y));
	vec3 slab = vec3(0.14, 0.13, 0.18) * (0.75 + 0.4 * h21(floor(tl)));
	col = mix(col, mix(slab, moss * 0.6, seam), path * smoothstep(0.25, 0.4, vn(wp.xz * 1.3) + 0.2));
	ALBEDO = col;
	ROUGHNESS = 0.92;
	// líneas de energía (ley lines) que salen del círculo y laten hacia fuera
	vec2 w = wp.xz * 0.16;
	w += vec2(fbm(w * 1.7), fbm(w * 1.7 + 4.0)) * 1.3;
	float ley = abs(fbm(w * 1.4) - 0.5);
	float line = smoothstep(0.022, 0.0, ley) * smoothstep(5.0, 7.0, r) * smoothstep(26.0, 9.0, r);
	float travel = 0.55 + 0.45 * sin(r * 0.9 - TIME * 1.6);
	vec3 e = vec3(0.69, 0.518, 1.0) * line * travel * (0.6 * glow + dive * 1.5);
	e += vec3(0.475, 0.322, 0.8) * exp(-(r - 5.0) * 0.35) * 0.18 * glow * step(5.0, r);
	EMISSION = e;
	// fundido en el horizonte (deja ver las montañas pintadas)
	float far = length(wp.xz - vec2(0.0, 6.0));
	ALPHA = smoothstep(60.0, 34.0, far);
}
"""

const DAIS_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float glow = 1.0;
uniform float dive = 0.0;
uniform float is_step = 0.0;
varying vec3 lp;
varying float up;
""" + NOISE_LIB + """
void vertex() { lp = VERTEX; up = NORMAL.y; }
void fragment() {
	float r = length(lp.xz);
	float a = atan(lp.z, lp.x);
	vec3 col;
	float seam;
	float id;
	if (up > 0.5) {
		// losas en anillos concéntricos
		float ring = floor(r / 1.3);
		float n = 6.0 + ring * 7.0;
		float s = a / 6.2832 * n + ring * 0.37;
		vec2 cell = vec2(ring, floor(s));
		float sr = abs(fract(r / 1.3) - 0.5) * 1.3;
		float sa = abs(fract(s) - 0.5) * 6.2832 * max(r, 0.4) / n;
		seam = smoothstep(0.6, 0.63, max(sr / 1.3 * 2.0 * 0.65, 0.0)) ;
		seam = max(smoothstep(0.62, 0.645, sr), smoothstep(0.035, 0.015, (6.2832 * max(r, 0.4) / n) * 0.5 - sa));
		seam *= step(0.6, r);
		id = h21(cell + is_step * 9.0);
	} else {
		// lado: sillares
		float u = a * (5.4 + is_step);
		float v = lp.y * 5.0;
		u += step(1.0, mod(floor(v), 2.0)) * 0.5;
		vec2 f = abs(fract(vec2(u, v)) - 0.5);
		seam = smoothstep(0.43, 0.48, max(f.x, f.y));
		id = h21(floor(vec2(u, v)));
	}
	float n = fbm(lp.xz * 3.0 + lp.y * 4.0);
	col = vec3(0.16, 0.15, 0.21) * (0.7 + 0.45 * id) * (0.8 + 0.4 * n);
	col = mix(col, vec3(0.04, 0.07, 0.06), seam * 0.85);
	// musgo en los bordes de las losas exteriores
	col = mix(col, vec3(0.05, 0.1, 0.08), smoothstep(0.55, 0.8, fbm(lp.xz * 1.7)) * smoothstep(3.6, 5.2, r) * 0.7);
	ALBEDO = col;
	ROUGHNESS = 0.85 - seam * 0.2;
	// runas grabadas: canal oscuro con luz dentro
	if (up > 0.5 && is_step < 0.5) {
		float v = rune_circle(lp.xz / 5.0, TIME, 1.0);
		float pulse = 0.8 + 0.2 * sin(TIME * 1.4);
		ALBEDO = mix(ALBEDO, vec3(0.02, 0.01, 0.05), clamp(v, 0.0, 1.0) * 0.6);
		EMISSION = vec3(0.69, 0.518, 1.0) * v * (0.7 * glow * pulse + dive * 1.2);
		EMISSION += vec3(0.831, 0.718, 0.49) * smoothstep(0.08, 0.0, r / 5.0) * (0.4 * glow + dive * 1.0);
	} else if (is_step > 0.5) {
		EMISSION = vec3(0.475, 0.322, 0.8) * seam * 0.25 * glow * step(0.5, up);
	}
}
"""

const STONE_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float glow = 1.0;
uniform float dive = 0.0;
varying vec3 lp;
varying vec3 ln;
""" + NOISE_LIB + """
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	float n = fbm(lp.xy * 3.0 + lp.z * 2.0);
	vec3 col = vec3(0.13, 0.13, 0.17) * (0.7 + 0.5 * n);
	col = mix(col, vec3(0.05, 0.09, 0.07), smoothstep(0.5, 0.75, fbm(lp.xz * 4.0 + lp.y)) * smoothstep(0.0, -1.2, lp.y) * 0.8); // musgo abajo
	ALBEDO = col;
	ROUGHNESS = 0.9;
	// runas en la cara que mira al círculo (-Z local)
	float face = smoothstep(-0.4, -0.8, ln.z);
	vec2 g = vec2(lp.x * 7.0, lp.y * 4.5);
	vec2 c = floor(g);
	vec2 f = fract(g);
	float h = h21(c + 3.0);
	float glyph = 0.0;
	glyph += smoothstep(0.1, 0.03, abs(f.x - 0.5)) * step(0.35, h);
	glyph += smoothstep(0.1, 0.03, abs(f.y - f.x)) * step(0.6, h);
	glyph += smoothstep(0.1, 0.03, abs(f.y - 0.5)) * step(h, 0.3);
	glyph *= step(abs(lp.x), 0.15) * step(-1.0, lp.y) * step(lp.y, 1.1);
	float pulse = 0.6 + 0.4 * sin(TIME * 1.1 + lp.y * 2.0);
	EMISSION = vec3(0.69, 0.518, 1.0) * glyph * face * pulse * (1.2 * glow + dive * 3.0);
}
"""

const CRYSTAL_SHADER := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float glow = 1.0;
uniform float dive = 0.0;
void fragment() {
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = vec3(0.16, 0.09, 0.34);
	METALLIC = 0.1;
	ROUGHNESS = 0.15;
	float inner = 0.55 + 0.45 * sin(TIME * 1.7 + VERTEX.y * 3.0);
	EMISSION = mix(vec3(0.3, 0.17, 0.62), vec3(0.69, 0.518, 1.0), fr) * (0.45 + 0.55 * fr) * inner * (glow + dive * 2.0);
}
"""

const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float glow = 1.0;
uniform float dive = 0.0;
varying float tip;
varying vec3 wp;
void vertex() {
	tip = 1.0 - UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = INSTANCE_CUSTOM.x * 6.2832;
	float wind = sin(TIME * 1.3 + w.x * 0.35 + w.z * 0.2 + ph) * 0.12 + sin(TIME * 2.7 + ph * 2.0) * 0.04;
	VERTEX.x += wind * tip * tip;
	VERTEX.z += wind * 0.5 * tip * tip;
	wp = w;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 base = vec3(0.02, 0.045, 0.045);
	vec3 top = mix(vec3(0.07, 0.16, 0.15), vec3(0.3, 0.22, 0.5), step(0.75, fract(wp.x * 3.1 + wp.z * 1.7)));
	ALBEDO = mix(base, top, tip);
	ROUGHNESS = 0.8;
	float r = length(wp.xz);
	EMISSION = vec3(0.475, 0.322, 0.8) * tip * tip * exp(-(r - 6.0) * 0.25) * 0.35 * (glow + dive * 2.0);
}
"""

const FLOWER_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform float glow = 1.0;
uniform float dive = 0.0;
varying vec2 ic;
void vertex() { ic = INSTANCE_CUSTOM.xy; }
void fragment() {
	float ph = ic.x * 6.2832;
	float p = 0.55 + 0.45 * sin(TIME * 1.8 + ph);
	vec3 c = mix(vec3(0.69, 0.518, 1.0), vec3(0.6, 0.85, 1.0), ic.y);
	ALBEDO = c * p * (1.3 * glow + dive * 2.0);
}
"""

const PILLAR_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float glow = 1.0;
uniform float dive = 0.0;
varying vec3 lp;
""" + NOISE_LIB + """
void vertex() { lp = VERTEX; }
void fragment() {
	float a = atan(lp.z, lp.x);
	float y = lp.y + 0.5;
	float streak = smoothstep(0.55, 1.0, vn(vec2(a * 6.0, y * 3.0 - TIME * 2.5)));
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);
	float fade = smoothstep(0.0, 0.05, y) * smoothstep(1.0, 0.2, y);
	vec3 c = mix(vec3(0.69, 0.518, 1.0), vec3(1.0, 0.95, 1.0), streak);
	ALBEDO = c * (0.15 + streak * 0.5 + edge * 0.35) * fade * smoothstep(0.15, 0.4, dive);
}
"""

const RUNE_RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float glow = 1.0;
uniform float dive = 0.0;
uniform float alpha = 0.0;
uniform float seed = 0.0;
""" + NOISE_LIB + """
void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float v = rune_circle(q, TIME * 2.0, seed);
	v *= smoothstep(0.25, 0.5, length(q)); // sin núcleo: solo el aro
	ALBEDO = vec3(0.55, 0.4, 0.95) * min(v, 1.0) * alpha * 0.55;
}
"""
