## La Puerta del Valle (planta 1): el portal que da nombre al valle. En el centro de un estrado de losas, el
## gólem de piedra (assets/golem) sostiene sobre la cabeza un mundo en miniatura, la planta a la que lleva; detrás,
## un trilito antiguo con runas que brillan en la cara interior de los pilares y un velo de aire que ondula entre
## ellos; alrededor, un corro de menhires gastados. Con [E] lleva a la planta siguiente (plantas.gd use).
## plantas.gd lo coloca (SITE, YAW, choques, suelo del estrado); aquí solo se dibuja. Sin w.rnd: sus piedras
## salen de un RandomNumberGenerator con semilla propia. Se quita con --sin-puerta.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const STONE_SH := preload("res://landscape/valley_portal_stone.gdshader")
const VEIL_SH := preload("res://landscape/valley_portal_veil.gdshader")
const GROUND_SH := preload("res://landscape/valley_portal_ground.gdshader")

## Pradera al sur de la Casa de la Loma, de cara al inicio y con la sierra nevada detrás.
const SITE := Vector2(7.5, 380.0)
const YAW := PI # mira a -Z (hacia el inicio, Land.START)
const SEED := 4242
## Medidas (m): hueco libre del arco, pilares, dintel y estrado.
const GAP := 3.4
const PIL := Vector3(1.1, 5.0, 0.95)
const LINTEL := Vector3(6.1, 0.9, 1.05)
const ARCH_Z := -2.2 # el arco queda detrás del gólem (eje Z local, +Z = de cara al inicio)
const GOLEM_Z := 0.5
const GOLEM_SC := 1.25
const WORLD_SH := preload("res://landscape/valley_portal_world.gdshader")
const DAIS_R := 4.4
const DAIS_TOP := 0.2 # altura de las losas sobre el suelo
const RING_R := 7.6 # corro de menhires
const COL := Color(0.48, 0.84, 1.0)

var w
var veil_mat: ShaderMaterial
var rune_mats: Array = []
var light: OmniLight3D
var motes: CPUParticles3D
var glow_mats: Array = []
var world_mat: ShaderMaterial
var world_orb: MeshInstance3D
var orb_light: OmniLight3D
var t := 0.0

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-puerta")

## Altura del suelo del estrado (mundo).
static func base_y() -> float:
	var lo := 1e9
	for a in range(0, 360, 30):
		var p := SITE + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * DAIS_R
		lo = minf(lo, Land.ground(p.x, p.y))
	return minf(lo, Land.ground(SITE.x, SITE.y))

## Choques y suelo del estrado (los llama plantas.gd place). Pilares y menhires en pie son círculos con altura.
static func place(w) -> void:
	var by := base_y()
	var top := by + DAIS_TOP
	var c := SITE
	var surf := {"puerta": true, "x0": c.x - DAIS_R, "x1": c.x + DAIS_R, "z0": c.y - DAIS_R, "z1": c.y + DAIS_R,
		"h": func(x: float, z: float) -> float: return top if Vector2(x, z).distance_to(c) < DAIS_R - 0.15 else -1e9}
	w.cols.surfs.append(surf)
	var side := Vector2(cos(YAW), -sin(YAW)) # eje X local del arco en el mundo
	var fwd := Vector2(sin(YAW), cos(YAW)) # eje Z local
	var gp: Vector2 = c + fwd * GOLEM_Z
	w.cols.add_col_h(gp.x, gp.y, 1.15, 4.6 * GOLEM_SC + DAIS_TOP, by)
	for s in [-1.0, 1.0]:
		var p: Vector2 = c + fwd * ARCH_Z + side * s * (GAP * 0.5 + PIL.x * 0.5)
		w.cols.add_col_h(p.x, p.y, 0.62, PIL.y + DAIS_TOP + LINTEL.y, by)
	for m in ring():
		if not m.fallen:
			w.cols.add_col_h(m.p.x, m.p.y, m.r, m.h, Land.ground(m.p.x, m.p.y))

## El corro de menhires: posición, tamaño, inclinación y si está caído (determinista).
static func ring() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 7
	var out: Array = []
	var n := 7
	for i in n:
		var a := YAW + PI + TAU * (float(i) + 0.5) / n + rng.randf_range(-0.12, 0.12)
		var r := RING_R + rng.randf_range(-0.5, 0.6)
		var p := SITE + Vector2(sin(a), cos(a)) * r
		var h := rng.randf_range(1.5, 2.6)
		out.append({"p": p, "a": a, "h": h, "r": 0.42, "w": rng.randf_range(0.55, 0.8), "d": rng.randf_range(0.4, 0.55),
			"lean": rng.randf_range(-0.14, 0.14), "fallen": i == 2, "seed": SEED + 31 * i})
	return out

static func install(main_node, world):
	if not enabled() or not Terrain_valley(): return null
	var g = load("res://landscape/valley_portal.gd").new()
	g.name = "LaPuerta"
	g.w = world
	main_node.add_child(g)
	g._build()
	return g

static func Terrain_valley() -> bool:
	return load("res://scripts/world/terrain.gd").valley

# ------------------------------------------------------------------ materiales

func _stone(moss := 0.55, worn := 0.0, rune_side := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STONE_SH
	m.set_shader_parameter("alb", load("res://landscape/assets/cliff.jpg"))
	m.set_shader_parameter("hgt_tex", load("res://landscape/assets/rock-micro-height.jpg"))
	m.set_shader_parameter("base_y", base_y())
	m.set_shader_parameter("origin", Vector3(SITE.x, 0.0, SITE.y))
	m.set_shader_parameter("moss", moss)
	m.set_shader_parameter("worn", worn)
	m.set_shader_parameter("rune_side", rune_side)
	m.set_shader_parameter("rune_h0", 0.75)
	m.set_shader_parameter("rune_h1", PIL.y - 0.55)
	m.set_shader_parameter("rune_col", COL)
	if rune_side != 0.0: rune_mats.append(m)
	return m

# ------------------------------------------------------------------ mallas

## Ruido de valor 3D suave y determinista (para desbastar la piedra).
static func _h3(i: Vector3i, s: int) -> float:
	var h := (i.x * 73856093) ^ (i.y * 19349663) ^ (i.z * 83492791) ^ (s * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0

static func _n3(p: Vector3, s: int) -> float:
	var i := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	var f := p - Vector3(i)
	f = f * f * (Vector3(3, 3, 3) - 2.0 * f)
	var a := lerpf(lerpf(_h3(i, s), _h3(i + Vector3i(1, 0, 0), s), f.x), lerpf(_h3(i + Vector3i(0, 1, 0), s), _h3(i + Vector3i(1, 1, 0), s), f.x), f.y)
	var b := lerpf(lerpf(_h3(i + Vector3i(0, 0, 1), s), _h3(i + Vector3i(1, 0, 1), s), f.x), lerpf(_h3(i + Vector3i(0, 1, 1), s), _h3(i + Vector3i(1, 1, 1), s), f.x), f.y)
	return lerpf(a, b, f.z)

static func _fbm(p: Vector3, s: int) -> float:
	return _n3(p, s) * 0.55 + _n3(p * 2.1, s + 1) * 0.3 + _n3(p * 4.3, s + 2) * 0.15

## Bloque de piedra tallada a mano: caja con aristas redondeadas, desbastada con ruido (sin grietas en las
## costuras: el ruido depende solo de la posición) y que se estrecha hacia arriba (taper).
static func block(size: Vector3, round_r: float, seed_: int, amp: float, taper := 1.0, sag := 0.0) -> ArrayMesh:
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = int(clampf(size.x / 0.12, 4, 40))
	bm.subdivide_height = int(clampf(size.y / 0.12, 4, 40))
	bm.subdivide_depth = int(clampf(size.z / 0.12, 4, 40))
	var arr := bm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var h := size * 0.5
	var r := minf(round_r, minf(h.x, minf(h.y, h.z)) * 0.9)
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in v.size():
		var p := v[i]
		var inner := Vector3(clampf(p.x, -h.x + r, h.x - r), clampf(p.y, -h.y + r, h.y - r), clampf(p.z, -h.z + r, h.z - r))
		var d := p - inner
		var n := d.normalized() if d.length() > 1e-5 else Vector3.UP
		var q := inner + n * r
		# desbaste grande (forma), golpes de cincel (medio) y lascas en las aristas
		var big := _fbm(q * 0.9, seed_) - 0.5
		var mid := _fbm(q * 3.2, seed_ + 11) - 0.5
		var chip := maxf(0.0, _n3(q * 6.5, seed_ + 23) - 0.62) * 2.2
		var edge := clampf(1.0 - minf(h.x - absf(p.x), minf(h.y - absf(p.y), h.z - absf(p.z))) / (r + 0.05), 0.0, 1.0)
		q += n * (big * amp + mid * amp * 0.45 - chip * amp * 0.9 * edge)
		var k := lerpf(1.0, taper, (q.y + h.y) / size.y)
		q.x *= k
		q.z *= k
		q.y -= sag * (1.0 - pow(q.x / h.x, 2.0))
		out[i] = q
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in idx: st.add_vertex(out[i])
	st.generate_normals()
	st.index()
	return st.commit()

## Losa: polígono (XZ) extruido con un bisel en el borde de arriba.
static func slab(poly: PackedVector2Array, top: float, depth: float, bevel: float, st: SurfaceTool, xf: Transform3D) -> void:
	var c := Vector2.ZERO
	for p in poly: c += p
	c /= poly.size()
	var inset := PackedVector2Array()
	for p in poly: inset.append(p + (c - p).normalized() * bevel)
	var n := poly.size()
	var ct := xf * Vector3(c.x, top, c.y)
	for i in n:
		var j := (i + 1) % n
		var a := xf * Vector3(inset[i].x, top, inset[i].y)
		var b := xf * Vector3(inset[j].x, top, inset[j].y)
		st.add_vertex(ct); st.add_vertex(a); st.add_vertex(b)
		var a2 := xf * Vector3(poly[i].x, top - bevel * 0.8, poly[i].y)
		var b2 := xf * Vector3(poly[j].x, top - bevel * 0.8, poly[j].y)
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(b2)
		st.add_vertex(a); st.add_vertex(b2); st.add_vertex(a2)
		var a3 := xf * Vector3(poly[i].x, top - depth, poly[i].y)
		var b3 := xf * Vector3(poly[j].x, top - depth, poly[j].y)
		st.add_vertex(a2); st.add_vertex(b2); st.add_vertex(b3)
		st.add_vertex(a2); st.add_vertex(b3); st.add_vertex(a3)

## Estrado: una losa central y dos anillos de losas irregulares con juntas de tierra.
static func dais_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var gap := 0.07
	# losa central (octógono irregular)
	var poly := PackedVector2Array()
	for i in 9:
		var a := TAU * i / 9.0
		poly.append(Vector2(cos(a), sin(a)) * (1.15 + rng.randf_range(-0.06, 0.06)))
	slab(poly, DAIS_TOP + 0.02, 0.45, 0.05, st, Transform3D.IDENTITY)
	for ring_i in 2:
		var r0: float = [1.15, 2.75][ring_i] + gap
		var r1: float = [2.75, DAIS_R][ring_i] - gap * 0.5
		var count: int = [8, 13][ring_i]
		var a0 := rng.randf() * TAU
		var cuts: Array = []
		for i in count: cuts.append(a0 + TAU * (i + rng.randf_range(-0.22, 0.22)) / count)
		for i in count:
			var aa: float = cuts[i] + gap / r0
			var ab: float = (cuts[(i + 1) % count] + (TAU if i == count - 1 else 0.0)) - gap / r0
			var rr1 := r1 + (rng.randf_range(-0.18, 0.05) if ring_i == 1 else 0.0)
			var p := PackedVector2Array()
			var steps := 5
			for k in steps + 1:
				var a := lerpf(aa, ab, float(k) / steps)
				p.append(Vector2(cos(a), sin(a)) * rr1)
			for k in range(steps, -1, -1):
				var a := lerpf(aa, ab, float(k) / steps)
				p.append(Vector2(cos(a), sin(a)) * r0)
			# losas algo hundidas o levantadas, y ligeramente ladeadas
			var top := DAIS_TOP + rng.randf_range(-0.035, 0.03)
			var tilt := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.025))
			slab(p, top, 0.45, 0.045, st, Transform3D(tilt, Vector3.ZERO))
	st.generate_normals()
	st.index()
	return st.commit()

## Disco de suelo que copia el terreno (para la tierra pisada).
static func ground_disc(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 14
	var segs := 48
	var pt := func(i: int, j: int) -> Vector3:
		var rr := r * float(i) / rings
		var a := TAU * float(j) / segs
		var x := SITE.x + cos(a) * rr
		var z := SITE.y + sin(a) * rr
		return Vector3(x - SITE.x, Land.ground(x, z) + 0.04, z - SITE.y)
	for i in rings:
		for j in segs:
			var a: Vector3 = pt.call(i, j); var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1); var d: Vector3 = pt.call(i, j + 1)
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
			st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
	st.generate_normals()
	st.index()
	return st.commit()

# ------------------------------------------------------------------ montaje

func _mi(mesh: Mesh, mat: Material, xf: Transform3D, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	parent.add_child(mi)
	return mi

func _build() -> void:
	var by := base_y()
	position = Vector3(SITE.x, 0.0, SITE.y)
	# tierra pisada (coordenadas del mundo relativas a SITE; la altura ya va en la malla)
	var gm := ShaderMaterial.new()
	gm.shader = GROUND_SH
	gm.set_shader_parameter("alb", load("res://landscape/assets/forest_ground_04_albedo.jpg"))
	gm.set_shader_parameter("nrm", load("res://landscape/assets/forest_ground_04_normal.jpg"))
	gm.set_shader_parameter("center", SITE)
	gm.set_shader_parameter("radius", RING_R + 1.5)
	var gd := _mi(ground_disc(RING_R + 1.5), gm, Transform3D.IDENTITY)
	gd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# el arco, girado hacia el inicio
	var arch := Node3D.new()
	arch.name = "Arco"
	arch.position = Vector3(0, by, 0)
	arch.rotation.y = YAW
	add_child(arch)
	_mi(dais_mesh(), _stone(0.4, 1.0), Transform3D.IDENTITY, arch)
	# pilares: ligeramente inclinados hacia dentro, con las runas en la cara que mira al hueco
	for s in [-1.0, 1.0]:
		var x: float = s * (GAP * 0.5 + PIL.x * 0.5)
		var b := Basis(Vector3(0, 0, 1), -s * 0.025) * Basis(Vector3.UP, s * 0.04)
		var m := block(PIL, 0.12, SEED + int(s * 5.0) + 50, 0.07, 0.9)
		_mi(m, _stone(0.5, 0.0, -s), Transform3D(b, Vector3(x, DAIS_TOP + PIL.y * 0.5 - 0.05, ARCH_Z)), arch)
	# dintel: algo combado, descansa un poco desplazado
	var lm := block(LINTEL, 0.14, SEED + 90, 0.08, 1.0, 0.05)
	_mi(lm, _stone(0.7), Transform3D(Basis(Vector3(0, 1, 0), 0.03) * Basis(Vector3(0, 0, 1), 0.012), Vector3(0.08, DAIS_TOP + PIL.y + LINTEL.y * 0.5 - 0.12, ARCH_Z + 0.03)), arch)
	# piedras sueltas al pie
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 3
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(DAIS_R + 0.2, DAIS_R + 1.4)
		var sz := Vector3(rng.randf_range(0.3, 0.7), rng.randf_range(0.2, 0.4), rng.randf_range(0.3, 0.6))
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var g := Land.ground(SITE.x + p.x, SITE.y + p.z)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.3, 0.3)), Vector3(p.x, g + sz.y * 0.25, p.z))
		_mi(block(sz, 0.1, SEED + 200 + i, 0.05, 0.85), _stone(0.8), xf)
	# corro de menhires
	for m in ring():
		var pl := Vector3(m.p.x - SITE.x, 0, m.p.y - SITE.y)
		var g := Land.ground(m.p.x, m.p.y)
		var sz := Vector3(m.w, m.h, m.d)
		var mesh := block(sz, 0.13, m.seed, 0.08, 0.72)
		var face := Basis(Vector3.UP, m.a + PI * 0.5)
		var xf: Transform3D
		if m.fallen:
			xf = Transform3D(face * Basis(Vector3(1, 0, 0), PI * 0.5 - 0.08), Vector3(pl.x, g + m.d * 0.35, pl.z))
		else:
			xf = Transform3D(face * Basis(Vector3(1, 0, 0), m.lean), Vector3(pl.x, g + m.h * 0.5 - 0.25, pl.z))
		_mi(mesh, _stone(0.85), xf)
	# velo entre los pilares
	veil_mat = ShaderMaterial.new()
	veil_mat.shader = VEIL_SH
	veil_mat.set_shader_parameter("col", COL)
	var q := QuadMesh.new()
	q.size = Vector2(GAP + 0.25, PIL.y - 0.05)
	var veil := _mi(q, veil_mat, Transform3D(Basis.IDENTITY, Vector3(0, DAIS_TOP + q.size.y * 0.5, ARCH_Z)), arch)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.name = "Velo"
	# luz suave que baña el estrado y los pilares
	light = OmniLight3D.new()
	light.light_color = COL
	light.omni_range = 8.5
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	light.position = Vector3(0, DAIS_TOP + 2.2, ARCH_Z + 1.2)
	arch.add_child(light)
	# motas de luz que suben despacio por el hueco
	motes = CPUParticles3D.new()
	motes.amount = 48
	motes.lifetime = 5.0
	motes.preprocess = 5.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(GAP * 0.45, 0.2, 0.25)
	motes.direction = Vector3.UP
	motes.spread = 25.0
	motes.gravity = Vector3(0, 0.12, 0)
	motes.initial_velocity_min = 0.15
	motes.initial_velocity_max = 0.4
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0)); curve.add_point(Vector2(0.2, 1)); curve.add_point(Vector2(1, 0))
	motes.scale_amount_curve = curve
	var mq := QuadMesh.new()
	mq.size = Vector2(0.045, 0.045)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.albedo_color = Color(COL.r, COL.g, COL.b, 0.9)
	mm.albedo_texture = _dot_tex()
	mq.material = mm
	motes.mesh = mq
	motes.position = Vector3(0, DAIS_TOP + 0.25, ARCH_Z)
	arch.add_child(motes)
	_golem(arch)

# ------------------------------------------------------------------ el gólem que sostiene el mundo

## Pose fija sobre el reposo del GLB: hombros arriba, brazos por IK de dos huesos hasta juntar los puños sobre la
## cabeza, espalda algo arqueada, cabeza que mira al mundo y rodillas un poco dobladas por el peso.
## Coordenadas del GLB (mira a -Z, 2,65 m de alto).
const HANDS_Y := 3.3
const HANDS_Z := -0.45
const ORB_R := 0.82

static func _subtree(sk: Skeleton3D, i: int) -> Array:
	var out := [i]
	var k := 0
	while k < out.size():
		for j in sk.get_bone_children(out[k]): out.append(j)
		k += 1
	return out

## Gira el hueso i (y todo lo que cuelga de él) con R, en coordenadas del modelo, alrededor de su origen.
static func _rot(sk: Skeleton3D, G: Array, i: int, R: Basis) -> void:
	var pv: Vector3 = G[i].origin
	for j in _subtree(sk, i):
		G[j] = Transform3D(R * G[j].basis, pv + R * (G[j].origin - pv))

static func _turn(a: Vector3, b: Vector3) -> Basis:
	return Basis(Quaternion(a.normalized(), b.normalized()))

## hands: {"L": Vector3, "R": Vector3} en coordenadas del GLB; vacío = los puños juntos sobre la cabeza.
## spine/head: giro (rad, eje X del GLB) de la espalda (+ atrás) y de la cabeza (+ mira arriba).
static func atlas_pose(sk: Skeleton3D, hands := {}, pole_up := -0.35, spine := 0.1, head := 0.32) -> void:
	var n := sk.get_bone_count()
	var G: Array = []
	for i in n: G.append(sk.get_bone_global_rest(i))
	var B := func(nm: String) -> int: return sk.find_bone(nm)
	# rodillas dobladas por el peso y piernas algo abiertas
	for sd in [["L", -1.0], ["R", 1.0]]:
		_rot(sk, G, B.call("thigh_" + sd[0]), Basis(Vector3(0, 0, 1), sd[1] * 0.08) * Basis(Vector3(1, 0, 0), 0.22))
		_rot(sk, G, B.call("shin_" + sd[0]), Basis(Vector3(1, 0, 0), -0.38))
		_rot(sk, G, B.call("foot_" + sd[0]), Basis(Vector3(1, 0, 0), 0.16))
	_rot(sk, G, B.call("spine"), Basis(Vector3(1, 0, 0), spine)) # arquea la espalda hacia atrás
	_rot(sk, G, B.call("head"), Basis(Vector3(1, 0, 0), head)) # mira arriba, al mundo
	for sd in [["L", -1.0], ["R", 1.0]]:
		var x: float = sd[1]
		_rot(sk, G, B.call("shoulder_" + sd[0]), Basis(Vector3(0, 0, 1), x * 0.3))
		var u: int = B.call("upper_arm_" + sd[0])
		var f: int = B.call("forearm_" + sd[0])
		var h: int = B.call("hand_" + sd[0])
		var S: Vector3 = G[u].origin
		var L1: float = (G[f].origin - S).length()
		var L2: float = (G[h].origin - G[f].origin).length()
		var T: Vector3 = hands.get(sd[0], Vector3(x * 0.36, HANDS_Y, HANDS_Z))
		var d := clampf((T - S).length(), absf(L1 - L2) + 0.01, L1 + L2 - 0.01)
		var dir := (T - S).normalized()
		var pole := Vector3(x * 1.0, pole_up, 0.15) # codos hacia fuera y un poco atrás
		var perp := (pole - dir * pole.dot(dir)).normalized()
		var a := (L1 * L1 - L2 * L2 + d * d) / (2.0 * d)
		var E := S + dir * a + perp * sqrt(maxf(L1 * L1 - a * a, 0.0))
		_rot(sk, G, u, _turn(G[f].origin - S, E - S))
		_rot(sk, G, f, _turn(G[h].origin - G[f].origin, T - G[f].origin))
		# el puño sigue al antebrazo, con los nudillos hacia el mundo
		_rot(sk, G, h, Basis(Vector3(0, 0, 1), -x * 0.25))
	for i in n:
		var p := sk.get_bone_parent(i)
		var L: Transform3D = G[i] if p < 0 else (G[p] as Transform3D).affine_inverse() * G[i]
		sk.set_bone_pose_position(i, L.origin)
		sk.set_bone_pose_rotation(i, L.basis.get_rotation_quaternion())

func _golem(arch: Node3D) -> void:
	if not ResourceLoader.exists("res://assets/golem/golem.glb"): return
	var holder := Node3D.new()
	holder.name = "GolemAtlas"
	holder.position = Vector3(0, DAIS_TOP - 0.02, GOLEM_Z)
	holder.scale = Vector3.ONE * GOLEM_SC
	arch.add_child(holder)
	var rig := (load("res://assets/golem/golem.glb") as PackedScene).instantiate() as Node3D
	rig.rotation.y = PI # el GLB mira a -Z; el estrado, a +Z
	holder.add_child(rig)
	var ap := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap: ap.queue_free() # pose fija
	var sk := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	atlas_pose(sk)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("no_toon", true)
		for si in (mi as MeshInstance3D).mesh.get_surface_count():
			var src := (mi as MeshInstance3D).get_active_material(si) as StandardMaterial3D
			if src == null: continue
			var m := src.duplicate() as StandardMaterial3D
			m.emission = COL
			if String(src.resource_name) == "golem_glow": m.albedo_color = COL
			glow_mats.append(m)
			(mi as MeshInstance3D).set_surface_override_material(si, m)
	# el mundo: la planta de arriba en miniatura, apoyada en los puños
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = ORB_R
	sm.height = ORB_R * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	orb.mesh = sm
	world_mat = ShaderMaterial.new()
	world_mat.shader = WORLD_SH
	world_mat.set_shader_parameter("glow", COL)
	orb.material_override = world_mat
	orb.position = Vector3(0, HANDS_Y + 0.32 + ORB_R * 0.8, -HANDS_Z)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(orb)
	world_orb = orb
	var ol := OmniLight3D.new()
	ol.light_color = COL.lerp(Color.WHITE, 0.3)
	ol.omni_range = 7.0
	ol.light_energy = 0.8
	ol.position = orb.position + Vector3(0, -0.2, 0.6)
	holder.add_child(ol)
	orb_light = ol

static func _dot_tex() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)

func _process(dt: float) -> void:
	t += dt
	var day := 1.0
	if w != null: day = float(Weather.sky(w).day)
	var night := 1.0 - day
	var pulse := 0.85 + 0.15 * sin(t * 1.1) + 0.05 * sin(t * 3.7)
	light.light_energy = (0.35 + 1.5 * night) * pulse
	veil_mat.set_shader_parameter("power", 0.55 + 0.45 * night)
	for m in rune_mats: m.set_shader_parameter("rune_k", (0.55 + 0.9 * night) * pulse)
	motes.visible = (w == null) or w.P.pos.distance_to(position) < 90.0
	if world_orb:
		world_orb.rotation.y = t * 0.12
		orb_light.light_energy = (0.5 + 1.4 * night) * pulse
		world_mat.set_shader_parameter("power", 0.6 + 0.4 * night)
	for m in glow_mats: m.emission_energy_multiplier = (0.8 + 1.2 * night) * pulse
