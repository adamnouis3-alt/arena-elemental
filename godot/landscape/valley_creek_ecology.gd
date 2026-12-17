extends RefCounted
## Ecología de la orilla opuesta frente al Pasamanos del Afluente.
## Solo aspecto: dos dibujos sin sombra (piedra estratificada oscura y matas de junco y carrizo),
## colocados sobre la rejilla real. No toca la lámina de agua, el terreno ni los choques.
## Reversible: `--ecologia-afluente-base` la apaga y `remove(valley)` la quita en caliente.

const Land := preload("res://landscape/valley_data.gd")
const Creek := preload("res://landscape/valley_tributary.gd")
const Landmark := preload("res://landscape/valley_creek_landmark.gd")
const Scree := preload("res://landscape/scree_mesh.gd")
const Foliage := preload("res://landscape/foliage_ground.gd")
const ROOT_NAME := &"EcologiaDelAfluente"
const BASE_FLAG := "--ecologia-afluente-base"
const SEED := 5310272
const MAX_TRIANGLES := 2600
const MAX_CLUMPS := 48
const VIEW_DISTANCE := 92.
# Orilla este del afluente entre z 362 y 384 (la del pasamanos es la oeste).
const BANK_SIDE := 1.
# Grupos con intención: el bloque principal queda frente al eje de vista del pasamanos;
# los dos menores, aguas arriba y abajo, rompen la línea plana de la ribera.
# z del grupo, margen sobre la lámina (m), tamaño (largo, alto, fondo), giro sobre el rumbo, tipo de Scree.
const OUTCROPS := [
	[371.2, .34, Vector3(2.35, .86, 1.30), .10, 0],
	[372.6, 1.02, Vector3(1.30, .70, .86), -.22, 1],
	[377.6, .30, Vector3(1.65, .40, .92), .18, 0],
	[365.4, .22, Vector3(1.35, .30, .74), -.12, 0],
]
# Cantos mojados al pie: z, desplazamiento hacia tierra desde la línea de agua y tamaño.
const COBBLES := [
	[370.15, -.10, .46], [370.95, .05, .34], [372.25, -.18, .29], [373.05, .02, .52],
	[376.75, -.06, .38], [378.45, .04, .27], [364.85, -.08, .33], [366.05, .00, .25],
]
# Juncales y aberturas: z inicial, z final, margen mínimo y máximo, matas, escala mínima y máxima.
# Entre 371.6 y 372.9 y entre 366.6 y 368.8 queda la orilla limpia para que se lea el agua.
const BEDS := [
	[368.9, 370.7, -.06, .42, 11, .82, 1.18],
	[373.4, 375.6, -.05, .46, 10, .78, 1.12],
	[378.9, 380.4, -.04, .40, 7, .74, 1.05],
	[369.6, 374.2, .55, 1.40, 9, .42, .60],
	[364.0, 366.2, -.03, .38, 6, .66, .96],
]

# sRGB sobre el grano neutro (media 0,52) de rock-micro-height: carbón, veta ante y limo mojado.
const DRY_DARK := Color(.30, .292, .278)
const DRY_VEIN := Color(.50, .465, .405)
const WET := Color(.205, .2, .186)

static func enabled() -> bool:
	return Creek.enabled() and Landmark.enabled() and not OS.get_cmdline_user_args().has(BASE_FLAG)


static func install(valley: Node3D) -> Node3D:
	var existing := valley.get_node_or_null(NodePath(ROOT_NAME)) as Node3D
	if existing != null:
		return existing
	if not enabled() or not Land.init_grid():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var avoid := _existing_rocks(valley)
	var stones := SurfaceTool.new()
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin := _at(_shore(Landmark.CREEK_VIEW.y, .6))
	var placed: Array[Vector3] = []
	var gaps := PackedFloat32Array()
	for spec: Array in OUTCROPS:
		var z: float = spec[0]
		var tangent := _tangent(z)
		var size: Vector3 = spec[2]
		for attempt in 8:
			var p := _shore(z + rng.randf_range(-.45, .45) * float(attempt), spec[1])
			if _blocked(p, maxf(size.x, size.z) * .5, avoid, placed, .62):
				continue
			var gap := _stone(stones, origin, p, size, tangent.angle() + float(spec[3]), int(spec[4]), false, rng)
			if is_finite(gap):
				gaps.append(gap)
				placed.append(Vector3(p.x, p.y, maxf(size.x, size.z) * .5))
				break
	for spec: Array in COBBLES:
		var p := _shore(spec[0], .02) + _normal(spec[0]) * float(spec[1])
		var s: float = spec[2]
		if _blocked(p, s * .5, avoid, placed):
			continue
		var gap := _stone(stones, origin, p, Vector3(s, s * rng.randf_range(.42, .58), s * rng.randf_range(.66, .92)),
			rng.randf() * TAU, 1, true, rng)
		if is_finite(gap):
			gaps.append(gap)
			placed.append(Vector3(p.x, p.y, s * .5))
	var clumps := _clumps(rng, avoid, placed)
	if gaps.is_empty():
		return null

	var site := Node3D.new()
	site.name = ROOT_NAME
	site.position = origin
	var stone_mesh := stones.commit()
	var stone_mat := stone_material()
	var rock := MeshInstance3D.new()
	rock.name = "PizarraHumeda"
	rock.mesh = stone_mesh
	rock.material_override = stone_mat
	_quiet(rock)
	site.add_child(rock)
	var wind = valley.get("flora").wind if valley.get("flora") != null else null
	if wind != null and not clumps.is_empty():
		var reeds := MultiMeshInstance3D.new()
		reeds.name = "JuncalDeLaOrilla"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = clump_mesh()
		mm.instance_count = clumps.size()
		for i in clumps.size():
			var t := clumps[i]
			t.origin -= origin
			mm.set_instance_transform(i, t)
		reeds.multimesh = mm
		reeds.material_override = wind.material(.72)
		_quiet(reeds)
		site.add_child(reeds)
	site.set_meta("stone_gaps", gaps)
	site.set_meta("stone_spots", placed)
	site.set_meta("clumps", clumps)
	valley.add_child(site)
	print("VALLE_ECOLOGIA_AFLUENTE piedras=", placed.size(), " matas=", clumps.size(),
		" apoyo_max=", snappedf(Array(gaps).max(), .001))
	return site


static func remove(valley: Node3D) -> void:
	var site := valley.get_node_or_null(NodePath(ROOT_NAME))
	if site != null:
		valley.remove_child(site)
		site.free()


## Material integrado (sin sombreador propio): grano neutro de rock-micro-height.jpg en triplanar del mundo,
## multiplicado por el color de vértice que lleva estratos, tono cálido-oscuro y línea de humedad.
static func stone_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	# cliff.jpg es pardo-rojizo (media .38/.27/.19) y teñía la pizarra de chocolate.
	mat.albedo_texture = preload("res://landscape/assets/rock-micro-height.jpg")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 4.
	mat.uv1_scale = Vector3.ONE * .85
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.roughness = .84
	mat.metallic_specular = .32
	return mat


## Mata lista para lotes: carrizo en el centro y faldón de hierba corta, una sola superficie.
static func clump_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(Foliage.reeds(), 0, Transform3D.IDENTITY)
	st.append_from(Foliage.grass(), 0, Transform3D(Basis.from_scale(Vector3(1.35, .78, 1.35)), Vector3.ZERO))
	st.append_from(Foliage.grass(true), 0,
		Transform3D(Basis(Vector3.UP, 1.9).scaled(Vector3(1.6, .62, 1.6)), Vector3(.09, 0., -.06)))
	return st.commit()


static func _quiet(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = VIEW_DISTANCE
	node.visibility_range_end_margin = 6.
	# Sin fundido: el fundido pasaría las matas a la cola transparente.
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	node.set_meta("no_toon", true)


static func _clumps(rng: RandomNumberGenerator, avoid: Array[Vector3], placed: Array[Vector3]) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for bed: Array in BEDS:
		var want: int = bed[4]
		var got := 0
		for trial in want * 5:
			if got >= want or result.size() >= MAX_CLUMPS:
				break
			# Las matas se agrupan hacia el centro del lecho y dejan huecos irregulares.
			var t := clampf(.5 + (rng.randf() - rng.randf()) * .62, 0., 1.)
			var z := lerpf(bed[0], bed[1], t)
			var margin := rng.randf_range(bed[2], bed[3])
			var p := _shore(z, maxf(margin, -.02))
			if margin < -.02:
				p -= _normal(z) * rng.randf_range(0., .22)
			var m := margin_at(p)
			if m < -.08 or m > float(bed[3]) + .25 or Land.raw(p.x, p.y, 1) > .021 or _grade(p) > .95:
				continue
			if _blocked(p, .18, avoid, placed, .72):
				continue
			var spaced := true
			for other in result:
				spaced = spaced and Vector2(other.origin.x, other.origin.z).distance_to(p) > .34
			if not spaced:
				continue
			var s := rng.randf_range(bed[5], bed[6])
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(.86, 1.08), s, s))
			result.append(Transform3D(basis, Vector3(p.x, Land.raw(p.x, p.y) - .03, p.y)))
			got += 1
	return result


static func _stone(st: SurfaceTool, origin: Vector3, p: Vector2, size: Vector3, angle: float, kind: int,
		rounded: bool, rng: RandomNumberGenerator) -> float:
	var rim := Scree.outline(rng, p, size, angle, kind, rounded)
	for q in rim:
		if Land.raw(q.x, q.y, 1) > .021:
			return INF
	var piece := SurfaceTool.new()
	piece.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gap := Scree.write(piece, origin, p, rim, size.y, kind, rounded, _height_callable(), rng)
	var data := piece.commit_to_arrays()
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var water := Creek.profile(p).x + Land.WATER_LEVEL
	var strata := rng.randf_range(0., 6.)
	for i in vertices.size():
		var world_y := vertices[i].y + origin.y
		var shelf := colors[i].g
		# Estratos: bandas de ~0,22 m que alternan pizarra carbón y veta parda; la fila de
		# la repisa (canal G de Scree) oscurece las juntas.
		var band := smoothstep(.45, .85, .5 + .5 * sin(world_y * 21. + strata + vertices[i].x * .6))
		var tone := DRY_DARK.lerp(DRY_VEIN, band * .85)
		if shelf > .5 or shelf < .15: tone = tone.darkened(.18)
		# Cara superior algo más clara y seca; línea de humedad oscura hasta ~0,4 m sobre la lámina.
		tone = tone.lightened(maxf(normals[i].y, 0.) * .10)
		var wet := 1. - smoothstep(.04, .42, world_y - water)
		tone = tone.lerp(WET, wet * .9)
		st.set_color(tone)
		st.set_normal(normals[i])
		st.add_vertex(vertices[i])
	return gap


static func _height_callable() -> Callable:
	return func(q: Vector2, channel: int) -> float: return Land.raw(q.x, q.y, channel)


static func _existing_rocks(valley: Node3D) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var banks = valley.get("tributary_banks")
	if banks != null:
		for rock: Dictionary in banks.large:
			var p: Vector2 = rock.p
			result.append(Vector3(p.x, p.y, float(rock.visual_radius)))
		for mark: Dictionary in banks.marks:
			if int(mark.kind) == 5 and float(mark.radius) > .3:
				var q: Vector2 = mark.p
				result.append(Vector3(q.x, q.y, float(mark.radius)))
	return result


static func _blocked(p: Vector2, r: float, avoid: Array[Vector3], placed: Array[Vector3], k := .85) -> bool:
	for list: Array[Vector3] in [avoid, placed]:
		for o in list:
			if p.distance_to(Vector2(o.x, o.y)) < (r + o.z) * k:
				return true
	return false


## Punto de la orilla este a la altura `rise` sobre la lámina, buscado en la rejilla final.
static func _shore(z: float, rise: float) -> Vector2:
	# En este tramo el cauce corre casi norte-sur: buscar en +X conserva la z del diseño.
	var n := Vector2(BANK_SIDE, 0.)
	var base := _center(z)
	for j in 60:
		var p := base + n * (.12 * j)
		if margin_at(p) > rise:
			return p
	return base + n * 7.2


static func margin_at(p: Vector2) -> float:
	return Land.raw(p.x, p.y) - (Creek.profile(p).x + Land.WATER_LEVEL)


static func _center(z: float) -> Vector2:
	var data := Creek.sections()
	for i in data.size() - 1:
		var a := Vector2(data[i].x, data[i].y)
		var b := Vector2(data[i + 1].x, data[i + 1].y)
		if (z - a.y) * (z - b.y) <= 0. and a.y != b.y:
			return a.lerp(b, (z - a.y) / (b.y - a.y))
	return Vector2(605., z)


static func _tangent(z: float) -> Vector2:
	return (_center(z + .8) - _center(z - .8)).normalized()


static func _normal(z: float) -> Vector2:
	var f := _tangent(z)
	var n := Vector2(-f.y, f.x)
	return n if n.x * BANK_SIDE > 0. else -n


static func _grade(p: Vector2) -> float:
	var d := .4
	return Vector2(Land.raw(p.x - d, p.y) - Land.raw(p.x + d, p.y),
		Land.raw(p.x, p.y - d) - Land.raw(p.x, p.y + d)).length() / (2. * d)


static func _at(p: Vector2, offset := 0.) -> Vector3:
	return Vector3(p.x, Land.raw(p.x, p.y) + offset, p.y)
