extends RefCounted
## Mallas en metros, con Y = 0 en el suelo. El tronco se extiende a lo largo de X.

const BARK := Color(0.34, 0.30, 0.27)
const GROOVE := Color(0.21, 0.18, 0.16)
const WOOD := Color(0.54, 0.39, 0.28)
const HEART := Color(0.39, 0.26, 0.18)
const STONE := Color(0.39, 0.42, 0.44)
const SEDIMENT := Color(0.47, 0.42, 0.35)


## Tres perfiles: laja baja, bloque alto y cuña fracturada.
static func shale(variant: int) -> ArrayMesh:
	var shape := posmod(variant, 3)
	var rng := _rng(variant, 173)
	var height: float = [0.39, 0.84, 0.62][shape]
	var depth: float = [0.91, 1.04, 0.74][shape]
	var outline := PackedVector2Array([
		Vector2(-0.48, -0.29), Vector2(-0.33, -0.46), Vector2(0.06, -0.50),
		Vector2(0.36, -0.43), Vector2(0.50, -0.23), Vector2(0.45, 0.06),
		Vector2(0.48, 0.23), Vector2(0.27, 0.47), Vector2(-0.04, 0.50),
		Vector2(-0.32, 0.43), Vector2(-0.50, 0.26), Vector2(-0.46, -0.04),
	])
	for i in outline.size():
		outline[i] += Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.05, 0.05))
	var levels := [0.0, 0.10, 0.28, 0.32, 0.37, 0.59, 0.63, 0.70, 0.91, 1.0]
	var widths := [0.76, 0.97, 1.0, 0.96, 1.01, 0.96, 0.91, 0.96, 0.87, 0.72]
	var rings: Array[PackedVector3Array] = []
	var min_x := INF
	var max_x := -INF
	for row in levels.size():
		var t: float = levels[row]
		var ring := PackedVector3Array()
		for i in outline.size():
			var p := outline[i]
			var scale: float = widths[row]
			var tilt := 0.09 * p.x - 0.065 * p.y
			if shape == 2:
				tilt -= 0.48 * p.x
				scale *= 1.0 - 0.24 * t
			var relief := rng.randf_range(-0.024, 0.024)
			var x := p.x * (scale + relief) + (0.19 if shape == 2 else -0.065) * t
			var y := height * (t + smoothstep(0.0, 0.4, t) * (tilt + relief))
			ring.append(Vector3(x, y, depth * (p.y * (scale + relief) + 0.09 * t)))
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
		rings.append(ring)

	var top := 0.0
	for row in rings.size():
		var ring := rings[row]
		for i in ring.size():
			var p := ring[i]
			p.x = (p.x - (min_x + max_x) * 0.5) * 1.4 / (max_x - min_x)
			top = maxf(top, p.y)
			ring[i] = p
		rings[row] = ring
	var st := _surface()
	for row in range(1, rings.size()):
		var color := STONE
		if row in [3, 7]:
			color = SEDIMENT.darkened(0.14)
		elif row in [4, 6]:
			color = SEDIMENT
		elif row == 9:
			color = STONE.lightened(0.12)
		_row(st, rings[row - 1], rings[row], color, rng, row, false)
	_fan(st, rings[0], _center(rings[0]), Vector3.DOWN, STONE.darkened(0.20))
	var rim := rings[-1]
	var crown := _center(rim) + Vector3(0.08, 0.020, -0.06)
	crown.y = minf(top, crown.y)
	_fan(st, rim, crown, Vector3.UP, STONE.lightened(0.08), rng)
	return st.commit()


## Dos extremos con anillos en relieve y dos ramas rotas.
static func fallen_log(variant: int) -> ArrayMesh:
	var rng := _rng(variant, 359)
	var st := _surface()
	var profile := _wood_profile(rng)
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	var floor_y := INF
	var bend := rng.randf_range(-0.19, 0.19)
	var girth := rng.randf_range(0.29, 0.37)
	var radii := [1.0, 0.99, 0.87, 0.83, 0.74]
	for row in radii.size():
		var t := row / 4.0
		var center := Vector3(lerpf(-1.90, 1.90, t), 0.04 * sin(t * PI), bend * sin(t * PI))
		centers.append(center)
		var ring := PackedVector3Array()
		for i in profile.size():
			var p := profile[i].rotated(0.09 * sin(t * PI))
			var radius: float = girth * radii[row] * rng.randf_range(0.94, 1.06)
			var inset := 0.0
			if row == 0 or row == 4:
				inset = rng.randf_range(0.0, 0.075 if row == 0 else 0.17) if i != 0 else 0.0
				inset *= 1.0 if row == 0 else -1.0
			var point := center + Vector3(inset, p.x * radius, p.y * radius * 1.12)
			floor_y = minf(floor_y, point.y)
			ring.append(point)
		rings.append(ring)

	for row in rings.size():
		var ring := rings[row]
		for i in ring.size():
			ring[i] -= Vector3.UP * floor_y
		rings[row] = ring
		centers[row] -= Vector3.UP * floor_y
		if row > 0:
			_row(st, rings[row - 1], ring, BARK, rng, row, true)
	_endgrain(st, rings[0], Vector3.LEFT, rng, 0.019)
	_endgrain(st, rings[-1], Vector3.RIGHT, rng, 0.046)

	for i in 2:
		var side := -1.0 if (i + posmod(variant, 2)) % 2 == 0 else 1.0
		var base := centers[i + 1]
		var elbow := base + Vector3(0.15, 0.23, side * 0.18)
		var tip := elbow + Vector3(rng.randf_range(0.14, 0.31), 0.20, side * 0.10)
		_branch(st, base, elbow, tip, 0.125 - 0.025 * i, rng)
	return st.commit()


## Las raíces forman parte de la misma envolvente que la corteza.
static func stump(variant: int) -> ArrayMesh:
	var rng := _rng(variant, 587)
	var st := _surface()
	var profile := _wood_profile(rng)
	var root_phase := rng.randf_range(0.0, TAU)
	var lean := Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.06, 0.06))
	var girth := rng.randf_range(0.27, 0.35)
	var heights := [0.0, 0.065, 0.18, 0.35, 0.50, 0.57]
	var radii := [1.26, 1.20, 1.08, 0.95, 0.94, 0.90]
	var flare := [0.37, 0.28, 0.095, 0.018, 0.0, 0.0]
	var rings: Array[PackedVector3Array] = []
	for row in heights.size():
		var ring := PackedVector3Array()
		for i in profile.size():
			var p := profile[i]
			var angle := p.angle() - root_phase
			var root := pow(maxf(0.0, cos(4.0 * angle + 0.57 * sin(3.0 * angle))), 2.0)
			var radius: float = girth * radii[row] + flare[row] * root
			var h: float = heights[row]
			if row == 5:
				h += rng.randf_range(-0.095, 0.035)
			elif row in [1, 2]:
				h += 0.041 * root
			ring.append(Vector3(p.x * radius + lean.x * h, h, p.y * radius + lean.y * h))
		rings.append(ring)
		if row > 0:
			_row(st, rings[row - 1], ring, BARK, rng, row, true)
	_fan(st, rings[0], Vector3.ZERO, Vector3.DOWN, GROOVE)
	_endgrain(st, rings[-1], Vector3.UP, rng, 0.027)
	return st.commit()


static func _rng(variant: int, seed_key: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (variant & 0x7fffffff) * 48271 + seed_key
	return rng


static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.94
	st.set_material(material)
	return st


# Cada tercer vértice talla un surco longitudinal entre placas anchas.
static func _wood_profile(rng: RandomNumberGenerator) -> PackedVector2Array:
	var profile := PackedVector2Array()
	var phase := rng.randf_range(0.0, TAU)
	for i in 20:
		var angle := phase + TAU * i / 20.0 + rng.randf_range(-0.07, 0.07)
		var radius := rng.randf_range(0.96, 1.08) + 0.10 * sin(3.0 * angle)
		if i % 3 == 1:
			radius *= 0.82
		profile.append(Vector2.from_angle(angle) * radius)
	return profile


static func _center(ring: PackedVector3Array) -> Vector3:
	var center := Vector3.ZERO
	for p in ring:
		center += p
	return center / float(ring.size())


static func _row(st: SurfaceTool, lower: PackedVector3Array, upper: PackedVector3Array,
		color: Color, rng: RandomNumberGenerator, row: int, bark: bool) -> void:
	var center := (_center(lower) + _center(upper)) * 0.5
	for i in lower.size():
		var j := (i + 1) % lower.size()
		var shade := color
		if bark and i % 3 == 1:
			shade = color.lerp(GROOVE, 0.79)
		shade = shade.lerp(Color.WHITE, rng.randf_range(0.0, 0.055))
		shade = shade.darkened(rng.randf_range(0.0, 0.12))
		var outward := (lower[i] + lower[j] + upper[i] + upper[j]) * 0.25 - center
		var u0 := i / float(lower.size())
		var u1 := (i + 1) / float(lower.size())
		_quad(st, lower[i], lower[j], upper[j], upper[i], outward, shade,
			Vector2(u0, (row - 1) * 0.2), Vector2(u1, row * 0.2))


static func _endgrain(st: SurfaceTool, rim: PackedVector3Array, axis: Vector3,
		rng: RandomNumberGenerator, recess: float) -> void:
	var center := _center(rim)
	var pith := center.lerp(rim[rng.randi_range(0, rim.size() - 1)], 0.10) - axis * recess
	var crack := rng.randi_range(0, rim.size() - 1)
	var previous := rim
	var sizes := [0.85, 0.65, 0.49, 0.23]
	var colors := [HEART, WOOD, WOOD.lerp(HEART, 0.52), WOOD.lightened(0.06)]
	for row in sizes.size():
		var next := PackedVector3Array()
		for i in rim.size():
			var delta := rim[i] - center
			var radial := delta.slide(axis)
			var scale: float = sizes[row] + 0.029 * sin(i * 1.2 + row)
			var step := recess * (0.22 if row % 2 == 0 else -0.24)
			if i == crack or i == (crack + 7) % rim.size():
				step -= recess * (1.3 if row < 3 else 0.6)
			next.append(pith + radial * scale + axis * (step + delta.dot(axis) * scale))
		for i in rim.size():
			var j := (i + 1) % rim.size()
			var color: Color = colors[row]
			if i == crack or (row < 3 and i == (crack + 7) % rim.size()):
				color = color.lerp(GROOVE, 0.81)
			color = color.darkened(rng.randf_range(0.0, 0.085))
			_tri(st, previous[i], previous[j], next[j], axis, color, _plane_uv(previous[i], axis),
				_plane_uv(previous[j], axis), _plane_uv(next[j], axis))
			_tri(st, previous[i], next[j], next[i], axis, color, _plane_uv(previous[i], axis),
				_plane_uv(next[j], axis), _plane_uv(next[i], axis))
		previous = next
	_fan(st, previous, pith, axis, HEART, rng)


static func _branch(st: SurfaceTool, base: Vector3, elbow: Vector3, tip: Vector3,
		radius: float, rng: RandomNumberGenerator) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var points := [base, elbow, tip]
	var radii := [radius, radius * 0.83, radius * 0.47]
	var previous := PackedVector3Array()
	for row in 3:
		var ring := PackedVector3Array()
		for i in 8:
			var angle := TAU * i / 8.0
			var radial := u * cos(angle) + v * sin(angle)
			var point: Vector3 = points[row] + radial * radii[row] * rng.randf_range(0.86, 1.14)
			if row == 2:
				point += axis * rng.randf_range(-0.04, 0.04)
			ring.append(point)
		if row > 0:
			_row(st, previous, ring, BARK, rng, row, true)
		previous = ring
	_fan(st, previous, tip - axis * 0.018, axis, WOOD, rng)


static func _plane_uv(p: Vector3, axis: Vector3) -> Vector2:
	if absf(axis.x) > 0.5:
		return Vector2(p.z, p.y)
	return Vector2(p.x, p.z)


static func _fan(st: SurfaceTool, ring: PackedVector3Array, center: Vector3, axis: Vector3,
		color: Color, rng: RandomNumberGenerator = null) -> void:
	for i in ring.size():
		var j := (i + 1) % ring.size()
		var shade := color if rng == null else color.darkened(rng.randf_range(0.0, 0.10))
		_tri(st, center, ring[i], ring[j], axis, shade, _plane_uv(center, axis),
			_plane_uv(ring[i], axis), _plane_uv(ring[j], axis))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		outward: Vector3, color: Color, uv0: Vector2, uv1: Vector2) -> void:
	_tri(st, a, b, c, outward, color, uv0, Vector2(uv1.x, uv0.y), uv1)
	_tri(st, a, c, d, outward, color, uv0, uv1, Vector2(uv0.x, uv1.y))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3,
		color: Color, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	# Godot usa el sentido horario para la cara visible.
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		normal = -normal
		_vertex(st, a, normal, color, uv_a)
		_vertex(st, c, normal, color, uv_c)
		_vertex(st, b, normal, color, uv_b)
	else:
		_vertex(st, a, normal, color, uv_a)
		_vertex(st, b, normal, color, uv_b)
		_vertex(st, c, normal, color, uv_c)


static func _vertex(st: SurfaceTool, point: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.set_uv(uv)
	st.add_vertex(point)
