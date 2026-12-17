extends RefCounted
## Mirador de la Umbría, un solo cobijo abierto sobre el suelo del sendero.
const Land := preload("res://landscape/valley_data.gd")
const Trail := preload("res://landscape/valley_coast_trail.gd")
const Signs := preload("res://landscape/valley_coast_signs.gd")
const River := preload("res://landscape/valley_tributary.gd")
const WoodShader := preload("res://landscape/valley_trail_shelter_wood.gdshader")
const Eagle:=preload("res://landscape/valley_trail_eagle.gd")
const Dressing:=preload("res://landscape/valley_trail_shelter_dressing.gd")

const ROOT_NAME := &"MiradorDeLaUmbria"
const POST_TAG := &"mirador_umbria_poste"
const POST_RADIUS := .118
const MAX_TRIANGLES := 3700
const TRAIL_REFERENCE := Vector2(680., 447.)
const HALF_ROOF := Vector2(1.69, 1.17)
const POSTS := [Vector2(-1.35, .81), Vector2(1.35, .81), Vector2(-1.35, -.81), Vector2(1.35, -.81)]
const EAVE := 2.29
const PITCH := .50
const OLD_WOOD := Color("#91806c")
const SHAKE := Color("#807267")

static func enabled() -> bool:
	return Trail.enabled() and not OS.get_cmdline_user_args().has("--mirador-umbria-base")

static func install(valley: Node3D) -> Node3D:
	var existing := valley.get_node_or_null(NodePath(ROOT_NAME)) as Node3D
	if existing != null:
		return existing
	var shelter := Node3D.new()
	shelter.name = ROOT_NAME
	valley.add_child(shelter)
	shelter.set_meta("display_name", "Mirador de la Umbría")
	shelter.set_meta("active", false)
	shelter.set_meta("positions", {})
	shelter.set_meta("points", PackedVector2Array())
	shelter.set_meta("anchors", [])
	shelter.set_meta("contact", {})
	shelter.set_meta("bounds", AABB())
	shelter.set_meta("shape_budget", {"surfaces": 0, "triangles": 0, "posts": 0})
	if not Trail.enabled() or not Land.init_grid():
		return shelter
	var site := _find_site(_obstacles(valley))
	if site.is_empty():
		push_warning("Mirador de la Umbría: no se encontró un hombro seco y estable.")
		return shelter

	var center: Vector2 = site.center
	var along: Vector2 = site.along
	var front: Vector2 = site.front
	var raw_y := Land.raw(center.x, center.y)
	shelter.transform = Transform3D(Basis(Vector3(along.x, 0., along.y), Vector3.UP,
		Vector3(front.x, 0., front.y)), Vector3(center.x, raw_y, center.y))
	var line := Trail.centerline()
	var approach: Vector2 = line[maxi(0, int(site.index) - 2)]
	var eye := Vector3(approach.x, Land.ground(approach.x, approach.y) + 1.67, approach.y)
	var aim := Vector3(center.x, Land.ground(center.x, center.y) + 1.34, center.y)
	shelter.set_meta("positions", {"center": center, "path": site.path, "raw_y": raw_y,
		"ground_y": Land.ground(center.x, center.y), "along": along, "front": front,
		"camera": eye, "target": aim, "view": (aim - eye).normalized()})
	if not enabled():
		return shelter

	var rng := RandomNumberGenerator.new()
	rng.seed = 683447
	var timber := SurfaceTool.new()
	var stone := SurfaceTool.new()
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var anchors: Array[Dictionary] = []
	var points := PackedVector2Array()
	var contact := {"grade_delta": site.grade_delta, "path_gap": site.path_gap,
		"dry_min": site.dry_min, "approach_grade": site.approach_grade,
		"stone_sink_min": INF, "stone_sink_max": 0., "walk_headroom": 2.02 - site.high - Land.WATER_LEVEL + raw_y}
	for i in POSTS.size():
		var post: Vector2 = POSTS[i]
		var p := _project(center, along, front, post)
		var y := Land.raw(p.x, p.y) - raw_y
		var seat: float = y + [.249, .221, .280, .236][i]
		var foot := Vector3(post.x, seat - .026, post.y)
		var head := Vector3(post.x - signf(post.x) * .014, 2.183, post.y - signf(post.y) * .012)
		_pier(stone, shelter.transform, post, y, seat, i, contact, rng)
		_beam(timber, foot, head, Vector2(.176, .160), Vector3.RIGHT, OLD_WOOD, rng, true)
		points.append(p)
		anchors.append({"point": p, "ground": Land.ground(p.x, p.y), "raw": y + raw_y,
			"foot": foot, "head": head, "seat": seat, "radius": POST_RADIUS,
			"height": head.y - y})
	_frame(timber, rng)
	_roof(timber, rng)
	_bench(timber, stone, shelter.transform, contact, rng)

	var mesh := ArrayMesh.new()
	timber.index()
	timber.commit(mesh)
	stone.generate_tangents()
	stone.index()
	stone.commit(mesh)
	var wood := ShaderMaterial.new()
	wood.shader = WoodShader
	mesh.surface_set_material(0, wood)
	mesh.surface_set_material(1, _stone_material())
	var visual := MeshInstance3D.new()
	visual.name = "MaderaYCaliza"
	visual.mesh = mesh
	visual.visibility_range_end = 130.
	visual.set_meta("no_toon", true)
	shelter.add_child(visual)
	var triangles := int((mesh.surface_get_array_index_len(0) + mesh.surface_get_array_index_len(1)) / 3.)
	shelter.set_meta("active", true)
	shelter.set_meta("points", points)
	shelter.set_meta("anchors", anchors)
	shelter.set_meta("contact", contact)
	shelter.set_meta("bounds", mesh.get_aabb())
	shelter.set_meta("shape_budget", {"surfaces": mesh.get_surface_count(), "triangles": triangles, "posts": anchors.size()})
	Eagle.install(shelter,wood,_wood_face)
	Dressing.install(shelter,valley.flora.wind if "flora" in valley and valley.flora!=null else null)
	return shelter

static func register(shelter: Node3D, world) -> void:
	if shelter == null or not shelter.get_meta("active", false):
		return
	for i in shelter.get_meta("anchors").size():
		var anchor: Dictionary = shelter.get_meta("anchors")[i]
		var p: Vector2 = anchor.point
		var exists := false
		for col: Dictionary in world.cols.near_cols(p.x, p.y):
			if col.t == POST_TAG and col.i == i and is_equal_approx(col.x, p.x) and is_equal_approx(col.z, p.y):
				exists = true
				break
		if not exists:
			world.cols.add_col_h(p.x, p.y, anchor.radius, anchor.height, Land.ground(p.x, p.y), POST_TAG, i)
	Eagle.register(shelter,world)

static func _project(center: Vector2, along: Vector2, front: Vector2, point: Vector2) -> Vector2:
	return center + along * point.x + front * point.y

static func _obstacles(valley: Node3D) -> PackedVector2Array:
	var points := PackedVector2Array()
	var line := Trail.centerline()
	for mark: Vector3 in Signs.CAIRNS:
		var reference := Vector2(mark.x, mark.y)
		var position := Signs.spot(reference, mark.z, line, false)
		points.append(reference)
		if position.is_finite():
			points.append(position)
	if "gather_trees" in valley:
		for p: Vector2 in valley.gather_trees:
			points.append(p)
	if "flora" in valley and valley.flora != null:
		for pose: Transform3D in valley.flora.trunks:
			points.append(Vector2(pose.origin.x, pose.origin.z))
	if "ecology" in valley and valley.ecology != null:
		for p: Vector2 in valley.ecology.tree_map:
			points.append(p)
	for layer: String in ["tributary_banks", "lake_banks", "highland_dressing", "den_pines"]:
		if layer not in valley or valley.get(layer) == null:
			continue
		var trees: Array = valley.get(layer) if layer == "den_pines" else valley.get(layer).trees
		for p: Vector3 in trees:
			points.append(Vector2(p.x, p.z if layer == "den_pines" else p.y))
	return points

static func _find_site(obstacles: PackedVector2Array) -> Dictionary:
	var best := {}
	var score := INF
	var line := Trail.centerline()
	# Primero el hombro inmediato. Si no hay un banco pisable se amplía la búsqueda lateral.
	for offsets: Array in [[5.9, 6.6, 7.4], [8.4, 9.8, 11.5, 13.5, 16.]]:
		for i in range(1, line.size() - 1):
			var path := line[i]
			if path.x < 650. or path.x > 700.:
				continue
			var tangent := (line[i + 1] - line[i - 1]).normalized()
			var valleyward := -tangent.orthogonal()
			for side: float in [1., -1.]:
				var front := valleyward * side
				var along := tangent * side
				for offset: float in offsets:
					var center := path - front * offset
					if not Rect2(650., 409., 50., 44.).has_point(center):
						continue
					var candidate := _check_site(center, path, along, front, obstacles, line)
					if candidate.is_empty():
						continue
					var cost: float = path.distance_to(TRAIL_REFERENCE) * .035 + candidate.grade_delta * 2.
					cost += (offset - 5.9) * .19 + candidate.approach_grade + (0. if side > 0. else 1.)
					if cost < score:
						score = cost
						best = candidate
						best.merge({"center": center, "path": path, "along": along, "front": front, "index": i})
		if not best.is_empty():
			return best
	return best

static func _check_site(center: Vector2, path: Vector2, along: Vector2, front: Vector2,
		obstacles: PackedVector2Array, line: PackedVector2Array) -> Dictionary:
	for obstacle in obstacles:
		if center.distance_squared_to(obstacle) < 25.:
			return {}
	var low := INF
	var high := -INF
	var gap := INF
	for x: float in [-HALF_ROOF.x, -1., 0., 1., HALF_ROOF.x]:
		for z: float in [-HALF_ROOF.y, -.58, 0., .58, HALF_ROOF.y]:
			var p := _project(center, along, front, Vector2(x, z))
			var y := Land.ground(p.x, p.y)
			if not _dry(p, y):
				return {}
			low = minf(low, y)
			high = maxf(high, y)
			var profile := Trail.profile(p)
			if is_inf(profile.x):
				var nearest := Signs.nearest(p, line)
				profile = Trail.profile(nearest.at)
				profile.x = nearest.distance
			gap = minf(gap, profile.x - profile.z)
	if high - low >= .6 or gap < 3.:
		return {}
	var previous := Land.ground(path.x, path.y)
	var step := path.distance_to(center) / 12.
	var grade := 0.
	for i in range(1, 13):
		var p := path.lerp(center, i / 12.)
		var y := Land.ground(p.x, p.y)
		if not _dry(p, y):
			return {}
		grade = maxf(grade, absf(y - previous) / step)
		previous = y
	if grade > .28:
		return {}
	var support_min := INF
	var support_max := -INF
	for point: Vector2 in POSTS:
		var p := _project(center, along, front, point)
		var level := Land.ground(p.x, p.y)
		support_min = minf(support_min, level)
		support_max = maxf(support_max, level)
	return {"grade_delta": support_max - support_min, "path_gap": gap, "dry_min": low,
		"high": high, "approach_grade": grade}

static func _dry(p: Vector2, height: float) -> bool:
	return height > 1.1 and Land.raw(p.x, p.y, 2) < .24 and Land.raw(p.x, p.y, 3) < .55 		and River.surface_at(p, height) == INF

static func _frame(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for z: float in [-.81, .81]:
		_beam(st, Vector3(-1.53, 2.186, z), Vector3(1.53, 2.186, z),
			Vector2(.144, .252), Vector3.BACK, OLD_WOOD, rng)
		for side: float in [-1., 1.]:
			var color := OLD_WOOD.darkened(.075)
			_beam(st, Vector3(side * 1.35, 1.64, z), Vector3(side * .91, 2.085, z),
				Vector2(.098, .112), Vector3.BACK, color, rng)
			for p: Vector2 in [Vector2(side * 1.33, 1.70), Vector2(side * 1.00, 2.114)]:
				# Clavijas de madera oscurecida en las uniones de caja y espiga.
				_beam(st, Vector3(p.x, p.y, z - .087), Vector3(p.x, p.y, z + .090),
					Vector2(.035, .034), Vector3.UP, Color("#5e4d3b"), rng)
	for x: float in [-1.36, -.47, .52, 1.36]:
		for side: float in [-1., 1.]:
			_beam(st, Vector3(x, EAVE - .100, side * 1.14), Vector3(x, EAVE + .491, 0.),
				Vector2(.093, .123), Vector3.RIGHT, OLD_WOOD.darkened(.04), rng)
		if absf(x) > 1.:
			_beam(st, Vector3(x, 2.098, -.93), Vector3(x, 2.098, .93),
				Vector2(.128, .141), Vector3.RIGHT, OLD_WOOD, rng)
			_beam(st, Vector3(x, 2.14, 0.), Vector3(x, 2.74, 0.),
				Vector2(.097, .103), Vector3.RIGHT, OLD_WOOD.darkened(.06), rng)
			var foot_z := .55 if x < 0. else -.55
			_beam(st, Vector3(x, 2.16, foot_z), Vector3(x, 2.49, .06 * signf(foot_z)),
				Vector2(.076, .085), Vector3.RIGHT, OLD_WOOD, rng)
	_beam(st, Vector3(-1.62, 2.80, 0.), Vector3(1.62, 2.80, 0.),
		Vector2(.112, .124), Vector3.BACK, OLD_WOOD.darkened(.15), rng)

static func _roof(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for side: float in [-1., 1.]:
		# Entablado bajo las juntas abiertas de las tablillas.
		for row in 3:
			var run := (.5 + row) * .386
			var y := EAVE + run * PITCH - .033
			var z := side * (1.157 - run)
			_beam(st, Vector3(-1.64, y, z), Vector3(1.64, y, z),
				Vector2(.432, .026), Vector3(0., -PITCH, side), SHAKE.darkened(.14), rng)
		for row in 5:
			var run := row * .229
			var x := -1.665 + rng.randf_range(-.014, .013)
			# Anchos partidos a mano y juntas desplazadas en cada hilada.
			var width := rng.randf_range(.095, .235)
			while x < 1.62:
				var end := minf(1.665 + rng.randf_range(-.010, .014), x + width)
				if end > 1.54:
					end = 1.665 + rng.randf_range(-.010, .014)
				_shake(st, side, x, end, run, rng)
				x = end + rng.randf_range(.003, .008)
				width = rng.randf_range(.165, .330)
	# Caballete de dos tapajuntas inclinados, solapados en tramos de distinto largo.
	for side: float in [-1., 1.]:
		var seam := -.36 if side > 0. else .47
		for section: Vector2 in [Vector2(-1.687, seam + .05), Vector2(seam - .045, 1.68)]:
			var y := 2.881 + (.008 if section.x > -1. else 0.) + (.006 if side > 0. else 0.)
			_beam(st, Vector3(section.x, y, side * .068), Vector3(section.y, y + .008, side * .068),
				Vector2(.174, .036), Vector3(0., -PITCH, side), SHAKE.darkened(.035), rng)
	for side: float in [-1., 1.]:
		for x: float in [-1.641, 1.641]:
			_beam(st, Vector3(x, EAVE - .033, side * 1.165), Vector3(x, 2.822, 0.),
				Vector2(.071, .088), Vector3.RIGHT, OLD_WOOD.darkened(.09), rng)

static func _shake(st: SurfaceTool, side: float, start: float, end: float, run: float,
		rng: RandomNumberGenerator) -> void:
	var width := end - start
	var tip := rng.randf_range(-.017, .022)
	var camber := rng.randf_range(-.004, .011)
	var taper := rng.randf_range(-.024, .025)
	var upper := minf(1.159, run + rng.randf_range(.300, .372))
	var split := .009 if rng.randf() < .64 else rng.randf_range(.018, .034)
	var heel := rng.randf_range(.001, .009)
	var tone := SHAKE.lerp(Color("#9b8e7c"), rng.randf_range(.0, .62))
	tone = tone.darkened(rng.randf_range(.0, .30))
	var tail_y := rng.randf_range(-.009, .009)
	var outline := PackedVector3Array([
		Vector3(start + taper, upper, heel),
		Vector3(start, run + tip, .031 + tail_y),
		Vector3(start + width * .42, run + tip + split, .036 + camber),
		Vector3(end, run + rng.randf_range(-.014, .025), .031 - tail_y),
		Vector3(end + taper * .7, upper, heel)])
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	var seed := rng.randf_range(0., 96.)
	for p in outline:
		top.append(Vector3(p.x, EAVE + p.y * PITCH + p.z, side * (1.157 - p.y)))
		bottom.append(Vector3(p.x, EAVE + p.y * PITCH - .014, side * (1.157 - p.y)))
	var up := Vector3(0., 1., side * PITCH)
	var origin := Vector3(start, EAVE, side * (1.157 - run))
	var grain := Vector3(0., PITCH, -side).normalized()
	for i in range(1, top.size() - 1):
		_wood_face(st, top[0], top[i], top[i + 1], up, origin, Vector3.RIGHT, grain, tone, seed)
	# El canto que mira a la cumbrera queda cubierto por la hilada siguiente.
	for i in range(top.size() - 1):
		var j := i + 1
		var boundary := (top[j] - top[i]).cross(up) * side
		_wood_face(st, top[i], bottom[i], bottom[j], boundary, origin, Vector3.RIGHT, grain, tone.darkened(.18), seed)
		_wood_face(st, top[i], bottom[j], top[j], boundary, origin, Vector3.RIGHT, grain, tone.darkened(.18), seed)

static func _bench(wood: SurfaceTool, stone: SurfaceTool, pose: Transform3D, contact: Dictionary,
		rng: RandomNumberGenerator) -> void:
	var z := -.57
	var left := _local_ground(pose, Vector2(-.68, z))
	var right := _local_ground(pose, Vector2(.69, z))
	var seat := (left + right) * .5 + .443
	for x: float in [-.68, .69]:
		var floor_y := _local_ground(pose, Vector2(x, z))
		_fieldstone(stone, pose, Vector3(x, floor_y, z), Vector2(.45, .40), .18, .06, contact, rng)
		_fieldstone(stone, pose, Vector3(x + .018, floor_y + .133, z + .015),
			Vector2(.36, .34), seat - floor_y - .154, .0, contact, rng)
	for plank: float in [-.096, .099]:
		_beam(wood, Vector3(-1.005, seat, z + plank), Vector3(.995, seat + .009, z + plank * .93),
			Vector2(.192, .076), Vector3.BACK, OLD_WOOD.lightened(.055), rng)
	contact["bench_seat"] = seat - (left + right) * .5

static func _pier(st: SurfaceTool, pose: Transform3D, p: Vector2, y: float, seat: float,
		index: int, contact: Dictionary, rng: RandomNumberGenerator) -> void:
	var lean := -1. if index % 2 == 0 else 1.
	_fieldstone(st, pose, Vector3(p.x - .024 * lean, y, p.y + .016), Vector2(.478, .422), .133, .054, contact, rng)
	_fieldstone(st, pose, Vector3(p.x - .092 * lean, y + .079, p.y + .039), Vector2(.24, .30), .096, .0, contact, rng)
	_fieldstone(st, pose, Vector3(p.x + .097 * lean, y + .087, p.y - .036), Vector2(.228, .294), .092, .0, contact, rng)
	_fieldstone(st, pose, Vector3(p.x + .015, y + .154, p.y), Vector2(.337, .317),
		seat - y - .137, .0, contact, rng)

static func _local_ground(pose: Transform3D, p: Vector2) -> float:
	var at := pose * Vector3(p.x, 0., p.y)
	return Land.raw(at.x, at.z) - pose.origin.y

static func _fieldstone(st: SurfaceTool, pose: Transform3D, center: Vector3, size: Vector2,
		height: float, sink: float, contact: Dictionary, rng: RandomNumberGenerator) -> void:
	var turn := rng.randf_range(-.55, .55)
	var base := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crown := PackedVector3Array()
	var tone := Color("#bfb7a6").lerp(Color("#8f8a7c"), rng.randf())
	var tilt := Vector2(rng.randf_range(-.12, .12), rng.randf_range(-.15, .15))
	for i in 7:
		var angle := TAU * i / 7. + rng.randf_range(-.14, .14)
		var radial := Vector2(cos(angle), sin(angle)) * size * rng.randf_range(.43, .535)
		radial = radial.rotated(turn)
		var toe := Vector2(center.x, center.z) + radial * .82
		var bottom := center.y + tilt.dot(radial) * .25
		if sink > .0:
			var ground := _local_ground(pose, toe)
			bottom = ground - sink
			contact.stone_sink_min = minf(contact.stone_sink_min, ground - bottom)
			contact.stone_sink_max = maxf(contact.stone_sink_max, ground - bottom)
		base.append(Vector3(toe.x, bottom, toe.y))
		shoulder.append(center + Vector3(radial.x, height * rng.randf_range(.43, .67), radial.y))
		crown.append(center + Vector3(radial.x * .70 + .016, height + tilt.dot(radial), radial.y * .73 - .011))
	for i in 7:
		var j := (i + 1) % 7
		var outward := (shoulder[i] + shoulder[j]) * .5 - center
		outward.y = .0
		var shade := tone.darkened(rng.randf_range(.02, .17))
		_stone_face(st, base[i], base[j], shoulder[j], outward, shade.darkened(.12))
		_stone_face(st, base[i], shoulder[j], shoulder[i], outward, shade)
		_stone_face(st, shoulder[i], shoulder[j], crown[j], outward + Vector3.UP * .32, shade)
		_stone_face(st, shoulder[i], crown[j], crown[i], outward + Vector3.UP * .32, shade)
		_stone_face(st, crown[i], crown[j], center + Vector3(.02, height - .009, -.026), Vector3.UP, tone)

static func _beam(st: SurfaceTool, start: Vector3, end: Vector3, section: Vector2,
		across: Vector3, tone: Color, rng: RandomNumberGenerator, post: bool = false) -> void:
	var axis := (end - start).normalized()
	across = (across - axis * across.dot(axis)).normalized()
	var depth := axis.cross(across)
	var h := section * .5
	var chip := minf(section.x, section.y) * rng.randf_range(.09, .19)
	var profile := PackedVector2Array([
		Vector2(-h.x + chip, -h.y), Vector2(h.x - chip, -h.y), Vector2(h.x, -h.y + chip),
		Vector2(h.x, h.y - chip), Vector2(h.x - chip, h.y), Vector2(-h.x + chip, h.y),
		Vector2(-h.x, h.y - chip), Vector2(-h.x, -h.y + chip)])
	var rings: Array[PackedVector3Array] = []
	var seed := rng.randf_range(0., 96.)
	var cuts := PackedFloat32Array([0., .17, 1.] if post else [0., 1.])
	for t in cuts:
		var ring := PackedVector3Array()
		var center := start.lerp(end, t)
		for p in profile:
			var wander := rng.randf_range(-chip, chip) * .53
			ring.append(center + across * (p.x + wander) + depth * (p.y - wander * .64)
				+ axis * rng.randf_range(-chip, chip) * .40)
		rings.append(ring)
	var u := .0
	for i in profile.size():
		var j := (i + 1) % profile.size()
		var across_face := (rings[0][j] - rings[0][i]).normalized()
		var normal := across * (profile[i].x + profile[j].x) + depth * (profile[i].y + profile[j].y)
		var face := tone.darkened(rng.randf_range(0., .17))
		var origin := rings[0][i] - across_face * u
		for k in range(1, rings.size()):
			var a := rings[k - 1]
			var b := rings[k]
			var damp := .35 if post else .0
			_wood_face(st, a[i], a[j], b[j], normal, origin, across_face, axis, face, seed, 0., damp)
			_wood_face(st, a[i], b[j], b[i], normal, origin, across_face, axis, face, seed, 0., damp)
		u += profile[i].distance_to(profile[j])
	for i in range(1, profile.size() - 1):
		_wood_face(st, rings[0][0], rings[0][i], rings[0][i + 1], -axis, start, across, depth, tone, seed, 1.)
		var last := rings[-1]
		_wood_face(st, last[0], last[i], last[i + 1], axis, end, across, depth, tone, seed, 1.)

static func _wood_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3,
		origin: Vector3, across: Vector3, along: Vector3, color: Color, seed: float, end_grain: float = 0., damp: float = 0.) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var keep := normal.dot(outward) >= 0.
	st.set_normal(normal if keep else -normal)
	st.set_color(color)
	st.set_uv2(Vector2(end_grain, seed))
	for p: Vector3 in ([a, b, c] if keep else [a, c, b]):
		var offset := p - origin
		var length := offset.dot(along)
		if damp > 0.:
			st.set_color(color.darkened(.20 * (1. - smoothstep(.025, damp, length))))
		st.set_uv(Vector2(offset.dot(across), length))
		st.add_vertex(p)

static func _stone_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var keep := normal.dot(outward) >= 0.
	if not keep:
		normal = -normal
	var dominant := normal.abs()
	var face_side := dominant.x >= dominant.y and dominant.x >= dominant.z
	var face_top := not face_side and dominant.y >= dominant.z
	var u := Vector3.BACK if face_side else Vector3.RIGHT
	var v := Vector3.BACK if face_top else Vector3.UP
	st.set_normal(normal)
	st.set_color(color)
	for p: Vector3 in ([a, b, c] if keep else [a, c, b]):
		st.set_uv(Vector2(p.dot(u), p.dot(v)) * 1.65)
		st.add_vertex(p)

static func _stone_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://landscape/assets/hero-rock-baked_rock_moss_set_02_diff_1k.jpg")
	material.roughness_texture = preload("res://landscape/assets/hero-rock-baked_rock_moss_set_02_rough_1k.png")
	material.normal_texture = preload("res://landscape/assets/rock_moss_set_02/textures/rock_moss_set_02_nor_gl_1k.jpg")
	material.normal_enabled = true
	material.normal_scale = .62
	material.roughness = .98
	material.metallic_specular = .24
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	return material
