extends RefCounted

const LIMITS := Rect2(-440., -545., 870., 415.)
# Centro, semiejes, giro y cupo. Los claros quedan entre rodales y dentro de ellos.
const STANDS := [
	[Vector2(-362, -478), Vector2(100, 55), -.35, 34],
	[Vector2(-185, -469), Vector2(91, 64), .37, 30],
	[Vector2(12, -481), Vector2(83, 63), -.44, 36],
	[Vector2(172, -483), Vector2(95, 57), .24, 39],
	[Vector2(346, -478), Vector2(92, 69), -.28, 42],
	[Vector2(-361, -366), Vector2(93, 68), .43, 47],
	[Vector2(-210, -370), Vector2(79, 62), -.26, 38],
	[Vector2(-52, -361), Vector2(94, 69), .53, 52],
	[Vector2(107, -375), Vector2(83, 79), -.34, 42],
	[Vector2(289, -369), Vector2(132, 63), .12, 52],
	[Vector2(-362, -236), Vector2(94, 89), -.38, 51],
	[Vector2(-185, -244), Vector2(104, 72), .53, 48],
	[Vector2(-23, -232), Vector2(83, 83), -.49, 45],
	[Vector2(138, -247), Vector2(104, 86), .32, 53],
	[Vector2(324, -229), Vector2(105, 87), -.31, 53],
]
const VARIANTS := 4
const BARK := Color("#584737")


# El padre comparte la cota bruta del terreno; los canales 1–3 son máscaras de 0 a 1.
static func build(parent: Node3D, sample: Callable) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .95
	var meshes: Array[ArrayMesh] = []
	for variant in range(VARIANTS):
		meshes.append(_tree(variant, material))

	var spacing := {}
	var totals := {"trees": 0, "pines": 0, "deciduous": 0, "stands": 0, "batches": 0}
	for stand_index in range(STANDS.size()):
		var stand: Array = STANDS[stand_index]
		var center: Vector2 = stand[0]
		var radii: Vector2 = stand[1]
		var angle: float = stand[2]
		var quota: int = stand[3]
		rng.seed = 961243 + stand_index * 7919
		var batches: Array[Array] = [[], [], [], []]
		var accepted := 0
		for attempt in range(quota * 9):
			if accepted >= quota:
				break
			var unit := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf())
			var point := center + (unit * radii).rotated(angle)
			if not LIMITS.has_point(point):
				continue
			var patch := sin(point.x * .049 + sin(point.y * .033)) * cos(point.y * .055 - point.x * .023)
			if patch < -.54 or (unit.length_squared() > .74 and rng.randf() < .37):
				continue
			if float(sample.call(point, 1)) > .045 or float(sample.call(point, 2)) > .12:
				continue
			var rock := clampf(float(sample.call(point, 3)), 0., 1.)
			var height := float(sample.call(point, 0))
			if rock > .84 or height < 7.2:
				continue
			var exposure := maxf(smoothstep(112., 184., height), smoothstep(.16, .83, rock))
			if rng.randf() < .62 * exposure:
				continue
			if not _reserve(point, spacing):
				continue
			var broadleaf := rng.randf() < .79 * (1. - smoothstep(59., 120., height)) * (1. - exposure)
			var variant := rng.randi_range(0, 1) + (2 if broadleaf else 0)
			var age := lerpf(rng.randf_range(.53, 1.36), .83, exposure) * lerpf(1., .72, exposure)
			var width := age * rng.randf_range(.88, 1.15)
			var stature := age * rng.randf_range(.91, 1.12)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, stature, width))
			var origin := Vector3(point.x - center.x, height - .28, point.y - center.y)
			var tint := Color(1., .97, .88).lerp(Color(.79, .88, .94), exposure)
			tint *= rng.randf_range(.84, 1.)
			tint.a = 1.
			batches[variant].append([Transform3D(basis, origin), tint])
			accepted += 1
			totals["deciduous" if broadleaf else "pines"] += 1

		if accepted == 0:
			continue
		totals["trees"] += accepted
		totals["stands"] += 1
		for variant in range(VARIANTS):
			if batches[variant].is_empty():
				continue
			_add_batch(parent, center, meshes[variant], batches[variant], stand_index, variant)
			totals["batches"] += 1
	return totals


static func _reserve(point: Vector2, spacing: Dictionary) -> bool:
	const GAP := 5.2
	var cell := Vector2i((point / GAP).floor())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for other: Vector2 in spacing.get(cell + Vector2i(dx, dz), []):
				if point.distance_squared_to(other) < GAP * GAP:
					return false
	if not spacing.has(cell):
		spacing[cell] = []
	spacing[cell].append(point)
	return true


static func _add_batch(parent: Node3D, center: Vector2, mesh: Mesh, trees: Array,
		stand_index: int, variant: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = trees.size()
	for i in range(trees.size()):
		mm.set_instance_transform(i, trees[i][0])
		mm.set_instance_color(i, trees[i][1])

	var batch := MultiMeshInstance3D.new()
	batch.name = "ArboledaNorte_%02d_%d" % [stand_index, variant]
	batch.position = Vector3(center.x, 0., center.y)
	batch.multimesh = mm
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)


static func _tree(variant: int, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 84913 + variant * 149
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	if variant < 2:
		var tall := 1. if variant == 0 else .83
		var wide := 1. if variant == 0 else 1.18
		var bend := Vector3(.42, 0., -.26)
		var joint := bend * .35 + Vector3.UP * 4.1 * tall
		_limb(st, Vector3.DOWN * .24, joint, .24, .16)
		_limb(st, joint, bend + Vector3.UP * 10.9 * tall, .16, .035)
		for tier in range(5):
			var t := float(tier) / 4.
			var center := bend * t + Vector3(rng.randf_range(-.56, .56),
					(3.15 + 1.78 * tier) * tall, rng.randf_range(-.48, .48))
			var radius := lerpf(2.64, .62, t) * wide
			var foliage := Color("#3c5436").lerp(Color("#657649"), t * .72)
			_crown(st, rng, center, Vector2(radius, radius * .79),
					2.75 * tall, .15, .60, foliage, 7)
	else:
		var low := variant == 3
		var lift := .86 if low else 1.
		var crown_width := 1.20 if low else 1.
		var fork := Vector3(.24, 3.35 * lift, -.14)
		var tip := Vector3(.06, 7.6 * lift, .05)
		_limb(st, Vector3.DOWN * .24, fork, .34, .22)
		_limb(st, fork, tip, .22, .065)
		var leaves := Color("#68713c") if low else Color("#566e3a")
		for lobe in range(4):
			var ray := Vector2.from_angle(lobe * TAU / 4. + rng.randf_range(-.24, .24))
			var reach := rng.randf_range(1.43, 2.13) * crown_width
			var branch_tip := Vector3(ray.x * reach, rng.randf_range(5.4, 6.8) * lift, ray.y * reach)
			_limb(st, fork, branch_tip, .13, .045)
			var size := rng.randf_range(1.55, 2.26) * crown_width
			_crown(st, rng, branch_tip - Vector3.UP * .53, Vector2(size, size * .83),
					rng.randf_range(2.10, 3.17) * lift, .62, .83, leaves.darkened(lobe * .036), 6)
		_crown(st, rng, tip - Vector3.UP * .33, Vector2(1.94, 1.64) * crown_width,
				2.65 * lift, .75, .83, leaves.lightened(.065), 6)

	st.generate_normals()
	st.set_material(material)
	return st.commit()


# Dos anillos desplazados y tapas cerradas. Cada estrato del pino sobresale bajo el siguiente.
static func _crown(st: SurfaceTool, rng: RandomNumberGenerator, center: Vector3, radii: Vector2,
		height: float, lower: float, shoulder: float, color: Color, sides: int) -> void:
	var rim := PackedVector3Array()
	var upper := PackedVector3Array()
	var shift := Vector3(rng.randf_range(-.39, .39), 0., rng.randf_range(-.39, .39))
	var rotation := rng.randf() * TAU
	var bottom := center - Vector3.UP * height * lower
	var top := center + shift + Vector3.UP * height
	for i in range(sides):
		var ray := Vector2.from_angle(rotation + i * TAU / sides)
		var extent := ray * radii * rng.randf_range(.72, 1.25)
		rim.append(center + Vector3(extent.x, rng.randf_range(-.26, .18), extent.y))
		extent = extent.rotated(.20) * shoulder * rng.randf_range(.80, 1.18)
		upper.append(center + shift * .67 + Vector3(extent.x, height * rng.randf_range(.43, .67), extent.y))
	for i in range(sides):
		var j := (i + 1) % sides
		var side := color.darkened(rng.randf_range(0., .17))
		_face(st, rim[i], upper[i], rim[j], side)
		_face(st, rim[j], upper[i], upper[j], side)
		_face(st, upper[i], top, upper[j], side.lightened(.05))
		_face(st, rim[j], bottom, rim[i], side.darkened(.24))


static func _limb(st: SurfaceTool, start: Vector3, tip: Vector3, base: float, end: float) -> void:
	var axis := (tip - start).normalized()
	var across := Vector3.FORWARD.cross(axis).normalized()
	var depth := across.cross(axis)
	for i in range(5):
		var a := i * TAU / 5.
		var b := (i + 1) * TAU / 5.
		var v := across * cos(a) + depth * sin(a)
		var w := across * cos(b) + depth * sin(b)
		var color := BARK.darkened(.055 * float(i % 3))
		_face(st, start + v * base, tip + v * end, start + w * base, color)
		_face(st, start + w * base, tip + v * end, tip + w * end, color)


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
