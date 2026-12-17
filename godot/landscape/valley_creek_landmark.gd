extends RefCounted
## Pasamanos del Afluente. An open bank overlook on the east verge of the Levante trail.

const Land := preload("res://landscape/valley_data.gd")
const Trail := preload("res://landscape/valley_coast_trail.gd")
const Creek := preload("res://landscape/valley_tributary.gd")
const Scree := preload("res://landscape/scree_mesh.gd")
const Wood := preload("res://landscape/valley_trail_shelter_wood.gdshader")
const Slate := preload("res://landscape/valley_creek_slate.gdshader")
const ROOT_NAME := &"PasamanosDelAfluente"
const COLLIDER_TAG := &"pasamanos_afluente"
const MAX_TRIANGLES := 540
const MAX_COLLIDERS := 10
const VIEW_DISTANCE := 64.
const RAIL_A := Vector2(595.02, 370.68)
const RAIL_B := Vector2(595.23, 373.36)
const PATH_POINT := Vector2(590.24, 371.93)
const STANDING_POINT := Vector2(593.76, 372.02)
const CREEK_VIEW := Vector2(605., 372.1)

static func enabled() -> bool:
	return Trail.enabled() and Creek.enabled() and not OS.get_cmdline_user_args().has("--pasamanos-afluente-base")


static func install(valley: Node3D) -> Node3D:
	var existing := valley.get_node_or_null(NodePath(ROOT_NAME)) as Node3D
	if existing != null:
		return existing
	if not enabled() or not Land.init_grid() or not _valid_site():
		return null

	var center := RAIL_A.lerp(RAIL_B, .5)
	var origin := _at(center)
	var site := Node3D.new()
	site.name = ROOT_NAME
	# The valley renderer's Y offset converts the terrain datum into gameplay Y.
	site.position = origin
	var rng := RandomNumberGenerator.new()
	rng.seed = 253231
	var wood := SurfaceTool.new()
	var stone := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solids: Array[Vector4] = []

	var rail_a := _at(RAIL_A, .96) - origin
	var rail_b := _at(RAIL_B, .95) - origin
	var axis := (rail_b - rail_a).normalized()
	var cross := axis.cross(Vector3.UP).normalized()
	var rail_start := rail_a - axis * .18
	var rail_end := rail_b + axis * .13
	_timber(wood, rail_start, rail_end, Vector3.UP, Vector2(.125, .18), Color("#785238"), rng)
	for p: Vector2 in [RAIL_A, RAIL_B]:
		var cap := rail_a if p == RAIL_A else rail_b
		var foot := _at(p, -.16) - origin
		var head := cap + Vector3.UP * .115 + cross * .022
		_timber(wood, foot, head, Vector3.BACK, Vector2(.175, .187), Color("#60412b"), rng)
		# Through-pegs mark the joints on the trail-facing side.
		var peg := cap + cross * .082
		_timber(wood, peg - cross * .018, peg + cross * .036, Vector3.UP,
			Vector2(.042, .045), Color("#946846"), rng)
		solids.append(Vector4(p.x, p.y, .13, head.y + origin.y - Land.WATER_LEVEL + .008))

	# The player capsule already supplies the width between these rail samples.
	# Using finite spans preserves free passage above the rail.
	for i in 6:
		var p := rail_start.lerp(rail_end, float(i) / 5.) + origin
		solids.append(Vector4(p.x, p.z, .115, p.y - Land.WATER_LEVEL + .069))

	# Bedding runs at a common strike. Offsets and proportions break the symmetry of the two ends.
	var contact := PackedFloat32Array()
	_boulder(stone, origin, Vector2(595.35, 370.39), Vector3(1.12, .34, .72), .42, 0, rng, solids, contact)
	_boulder(stone, origin, Vector2(595.50, 373.75), Vector3(1.36, .44, .94), .35, 0, rng, solids, contact)
	_boulder(stone, origin, Vector2(596.17, 373.48), Vector3(.82, .22, .62), .48, 2, rng, solids, contact)
	_boulder(stone, origin, Vector2(595.09, 374.14), Vector3(.61, .16, .49), .35, 2, rng, solids, contact)

	# The three flat treads are set into the native bank. The walkable height is still the terrain.
	_inset_slate(stone, origin, Vector2(592.87, 371.79), Vector2(.54, .68), -.16, rng)
	_inset_slate(stone, origin, Vector2(593.58, 372.13), Vector2(.60, .51), .33, rng)
	_inset_slate(stone, origin, Vector2(594.32, 372.03), Vector2(.62, .85), -.24, rng)

	var wood_mat := ShaderMaterial.new()
	wood_mat.shader = Wood
	var slate_mat := ShaderMaterial.new()
	slate_mat.shader = Slate
	slate_mat.set_shader_parameter("slate_grain", preload("res://landscape/assets/cliff.jpg"))
	wood.set_material(wood_mat)
	stone.set_material(slate_mat)
	var mesh := wood.commit()
	stone.commit(mesh)
	var visual := MeshInstance3D.new()
	visual.name = "RobleYPizarra"
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.visibility_range_end = VIEW_DISTANCE
	visual.set_meta("no_toon", true)
	site.add_child(visual)
	site.set_meta("solids", solids)
	site.set_meta("stone_contact", contact)
	valley.add_child(site)
	return site


static func register(site: Node3D, world) -> void:
	if site == null or world.has_meta(COLLIDER_TAG):
		return
	var solids: Array = site.get_meta("solids")
	for i in solids.size():
		var solid: Vector4 = solids[i]
		var base := Land.ground(solid.x, solid.y)
		world.cols.add_col_h(solid.x, solid.y, solid.z, solid.w - base, base, COLLIDER_TAG, i)
	world.set_meta(COLLIDER_TAG, true)


static func _at(p: Vector2, offset := 0.) -> Vector3:
	return Vector3(p.x, Land.raw(p.x, p.y) + offset, p.y)


static func _valid_site() -> bool:
	var route := Trail.profile(PATH_POINT)
	if route.x > .25:
		return false
	var bank_min := INF
	var bank_max := -INF
	for z in range(-2, 3):
		for x in range(-1, 2):
			var p := RAIL_A.lerp(RAIL_B, .5) + Vector2(x * .8, z * .88)
			var floor_y := Land.ground(p.x, p.y)
			var stream := Creek.profile(p)
			var path := Trail.profile(p)
			if floor_y < stream.x + .58 or stream.z < stream.y + 2. or path.x - path.z < 1.55:
				return false
			bank_min = minf(bank_min, floor_y)
			bank_max = maxf(bank_max, floor_y)
	var wet_y := Land.ground(CREEK_VIEW.x, CREEK_VIEW.y)
	var view_stream := Creek.profile(CREEK_VIEW)
	if bank_max - bank_min > .68 or view_stream.x - wet_y < .65 or view_stream.z >= view_stream.y:
		return false
	var last := _at(PATH_POINT)
	for i in range(1, 9):
		var p := PATH_POINT.lerp(STANDING_POINT, float(i) / 8.)
		var step := _at(p)
		if absf(step.y - last.y) > .20 * Vector2(step.x - last.x, step.z - last.z).length():
			return false
		last = step
	return true


static func _boulder(st: SurfaceTool, origin: Vector3, p: Vector2, size: Vector3, strike: float,
		kind: int, rng: RandomNumberGenerator, solids: Array[Vector4], contact: PackedFloat32Array) -> void:
	var rim := Scree.outline(rng, p, size, strike, kind, false)
	var piece := SurfaceTool.new()
	piece.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gap := Scree.write(piece, origin, p, rim, size.y, kind, false, _at_height, rng)
	var data := piece.commit_to_arrays()
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var top := -INF
	for i in vertices.size():
		st.set_color(colors[i])
		st.set_normal(normals[i])
		st.add_vertex(vertices[i])
		top = maxf(top, vertices[i].y)
	contact.append(gap)
	if kind == 0:
		solids.append(Vector4(p.x, p.y, size.x * .44, top + origin.y - Land.WATER_LEVEL))


static func _at_height(p: Vector2, channel: int) -> float:
	return Land.raw(p.x, p.y, channel)


static func _inset_slate(st: SurfaceTool, origin: Vector3, p: Vector2, size: Vector2, angle: float,
		rng: RandomNumberGenerator) -> void:
	var rim := Scree.outline(rng, p, Vector3(size.x, .04, size.y), angle, 0, false)
	var middle := _at(p, .034) - origin
	var tone := Color(.64, .12, rng.randf_range(.36, .75), .4)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var lip_a := _at(a, .019) - origin
		var lip_b := _at(b, .019) - origin
		_stone_face(st, middle, lip_a, lip_b, Vector3.UP, tone)
		var outward := Vector3(a.x + b.x - 2. * p.x, 0., a.y + b.y - 2. * p.y)
		var foot_a := _at(a, -.07) - origin
		var foot_b := _at(b, -.07) - origin
		_stone_face(st, lip_a, foot_a, foot_b, outward, tone.darkened(.24))
		_stone_face(st, lip_a, foot_b, lip_b, outward, tone.darkened(.24))


static func _stone_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, tone: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var front := normal.dot(outward) >= 0.
	st.set_color(tone)
	st.set_normal(normal if front else -normal)
	st.add_vertex(a)
	st.add_vertex(b if front else c)
	st.add_vertex(c if front else b)


static func _timber(st: SurfaceTool, a: Vector3, b: Vector3, across: Vector3,
		size: Vector2, tone: Color, rng: RandomNumberGenerator) -> void:
	var axis := (b - a).normalized()
	across = (across - axis * across.dot(axis)).normalized()
	var depth := axis.cross(across)
	var h := size * .5
	var chamfer := minf(h.x, h.y) * .31
	var profile := PackedVector2Array([
		Vector2(-h.x + chamfer, -h.y), Vector2(h.x - chamfer, -h.y),
		Vector2(h.x, -h.y + chamfer), Vector2(h.x, h.y - chamfer),
		Vector2(h.x - chamfer, h.y), Vector2(-h.x + chamfer, h.y),
		Vector2(-h.x, h.y - chamfer), Vector2(-h.x, -h.y + chamfer)])
	var first := PackedVector3Array()
	var last := PackedVector3Array()
	for p in profile:
		var lateral := across * p.x + depth * p.y
		first.append(a + lateral + axis * rng.randf_range(-.005, .005))
		last.append(b + lateral * rng.randf_range(.87, 1.04) + axis * rng.randf_range(-.005, .005))
	var seed := rng.randf_range(0., 80.)
	for i in profile.size():
		var j := (i + 1) % profile.size()
		var face := tone.darkened(rng.randf_range(0., .16))
		var edge := (first[j] - first[i]).slide(axis).normalized()
		_wood_face(st, first[i], first[j], last[j], first[i] - a, first[i], edge, axis, face, Vector2(0., seed))
		_wood_face(st, first[i], last[j], last[i], first[i] - a, first[i], edge, axis, face, Vector2(0., seed))
		_wood_face(st, a, first[i], first[j], -axis, a, across, depth, tone, Vector2(1., seed))
		_wood_face(st, b, last[i], last[j], axis, b, across, depth, tone, Vector2(1., seed))


static func _wood_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3,
		origin: Vector3, u: Vector3, v: Vector3, tone: Color, grain: Vector2) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var front := normal.dot(outward) >= 0.
	st.set_normal(normal if front else -normal)
	st.set_color(tone)
	st.set_uv2(grain)
	for p: Vector3 in [a, b if front else c, c if front else b]:
		var d := p - origin
		st.set_uv(Vector2(d.dot(u), d.dot(v)))
		st.add_vertex(p)
