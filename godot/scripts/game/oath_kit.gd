## Procedural mesh kit ported from the user's own game Oathless (scripts/presentation/rig.gd): shared
## materials with small procedural textures (mail, quilt, wood, leather, cloth) and Kit, which builds one
## ArrayMesh out of lofted cross-sections (one surface per material). Used by oath_weapons.gd (weapons),
## oath_skins.gd (human townsfolk and guards) and oath_horse.gd (the horse). Self-contained: no class_name,
## preload it (const OK := preload("res://scripts/game/oath_kit.gd")).
extends RefCounted


## A rotation whose +Y axis points along `direction`.
static func along(direction: Vector3) -> Basis:
	var y := direction.normalized()
	var reference := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := y.cross(reference).normalized()
	return Basis(x, y, x.cross(y))


## Lays a mesh whose length runs along its +Y axis between two points.
static func span(node: Node3D, from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.001:
		return
	node.transform = Transform3D(along(to - from), (from + to) * 0.5)


static func material(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	result.metallic = metallic
	return result


# --- Shared materials and textures -------------------------------------------
# Built once and shared by every model that asks for the same key, so two
# fighters in the same gear cost no more materials than one.

static var _shared := {}


## The value stored under `key`, made by `make` the first time it is asked for.
static func shared(key: String, make: Callable) -> Variant:
	if not _shared.has(key):
		_shared[key] = make.call()
	return _shared[key]


## A shared material. `pattern` names a procedural texture ("mail", "quilt",
## "wood", "leather", "cloth", "" for none) and `density` how many times it
## repeats per texture unit (Kit uses metres).
static func surface(color: Color, roughness: float, metallic: float = 0.0, pattern: String = "",
		density: float = 1.0, two_sided: bool = false) -> StandardMaterial3D:
	var key := "material/%s/%.2f/%.2f/%s/%.2f/%s" % [color.to_html(), roughness, metallic, pattern, density, two_sided]
	return shared(key, func() -> StandardMaterial3D:
		var result := material(color, roughness, metallic)
		if pattern != "":
			var maps: Array = pattern_maps(pattern)
			result.albedo_texture = maps[0]
			result.normal_enabled = true
			result.normal_texture = maps[1]
			result.normal_scale = 0.8
			result.uv1_scale = Vector3(density, density, 1.0)
		if two_sided:
			result.cull_mode = BaseMaterial3D.CULL_DISABLED
		return result)


## [albedo, normal map] for a named pattern: small tiling textures drawn
## here rather than loaded, so the game ships no image files.
static func pattern_maps(pattern: String) -> Array:
	return shared("pattern/" + pattern, func() -> Array:
		var size := 64
		var heights := PackedFloat32Array()
		heights.resize(size * size)
		var shades := PackedFloat32Array()
		shades.resize(size * size)
		var noise := FastNoiseLite.new()
		noise.seed = pattern.hash()
		noise.frequency = 0.08
		for y in size:
			for x in size:
				var h := 0.0
				var shade := 1.0
				match pattern:
					"mail":
						# Rows of interlocking rings, every other row shifted half a ring.
						var best := 0.0
						for row in range(-1, 3):
							for col in range(-1, 3):
								var centre := Vector2(col * 16 + (8 if row % 2 != 0 else 0) + 8, row * 12 + 6)
								var d := Vector2(x, y).distance_to(centre)
								best = maxf(best, clampf(1.0 - absf(d - 6.0) / 2.6, 0.0, 1.0))
						h = best
						shade = lerpf(0.5, 1.0, sqrt(best))
					"quilt":
						# Vertical channels of padding, sewn down between.
						var across := fposmod(x, 16.0) / 16.0
						h = pow(sin(across * PI), 0.6)
						shade = lerpf(0.82, 1.0, h) + noise.get_noise_2d(x, y) * 0.04
					"wood":
						var grain := noise.get_noise_2d(x * 2.0, y * 0.35)
						h = grain * 0.5 + 0.5
						shade = 0.9 + grain * 0.1
					"leather":
						# A wrapped grip: diagonal turns of a thong.
						var turn := fposmod(x + y, 16.0) / 16.0
						h = pow(sin(turn * PI), 0.5)
						shade = lerpf(0.55, 1.0, h) + noise.get_noise_2d(x, y) * 0.06
					_:
						# Woven cloth.
						var weave := 0.5 + 0.25 * sin(x * PI * 0.5) + 0.25 * sin(y * PI * 0.5)
						h = weave
						shade = 0.92 + 0.06 * weave + noise.get_noise_2d(x, y) * 0.08
				heights[y * size + x] = h
				shades[y * size + x] = shade
		var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
		var normal := Image.create(size, size, false, Image.FORMAT_RGB8)
		var steep := 2.0 if pattern == "mail" else (1.2 if pattern == "quilt" else 1.0)
		for y in size:
			for x in size:
				var shade := clampf(shades[y * size + x], 0.0, 1.0)
				albedo.set_pixel(x, y, Color(shade, shade, shade))
				var dx := heights[y * size + (x + 1) % size] - heights[y * size + (x - 1 + size) % size]
				var dy := heights[((y + 1) % size) * size + x] - heights[((y - 1 + size) % size) * size + x]
				var n := Vector3(-dx * steep, dy * steep, 1.0).normalized()
				normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
		albedo.generate_mipmaps()
		normal.generate_mipmaps()
		return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal)])

# --- Cross-sections for Kit.loft ---------------------------------------------
# A cross-section is a list of points in the XZ plane, in order of
# increasing angle from +X towards +Z. Kit.loft scales one per ring.

## A circle (or, scaled, an ellipse).
static func circle(sides: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := TAU * i / sides
		points.append(Vector2(cos(angle), sin(angle)))
	return points


## Between a circle (power 2) and a rounded square (power 4 and up).
static func squircle(sides: int, power: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := TAU * i / sides
		var c := cos(angle)
		var s := sin(angle)
		points.append(Vector2(signf(c) * pow(absf(c), 2.0 / power), signf(s) * pow(absf(s), 2.0 / power)))
	return points


## Part of a circle, from one angle to another in degrees (0 is +X, 90 is
## +Z, the back; 270 is -Z, the front). Use with `closed = false`.
static func arc(from_degrees: float, to_degrees: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var angle := deg_to_rad(lerpf(from_degrees, to_degrees, float(i) / steps))
		points.append(Vector2(cos(angle), sin(angle)))
	return points


## A circle pushed out to a point at the front (-Z): a ridged breastplate
## or helm.
static func ridged(sides: int, ridge: float) -> PackedVector2Array:
	var points := circle(sides)
	for i in points.size():
		var front := maxf(-points[i].y, 0.0)
		points[i].y -= ridge * pow(front, 6.0)
	return points


## Builds one ArrayMesh from lofted shapes, one surface per material, so a
## whole body segment or weapon is a single node.
class Kit:
	extends RefCounted
	## Placement of every shape added from now on.
	var transform := Transform3D.IDENTITY
	## Texture repeats per metre, for shapes added from now on.
	var uv_density := 1.0
	var _surfaces: Array[Dictionary] = []
	var _current: Dictionary

	## Shapes added from now on use this material.
	func use(material: Material) -> void:
		for surface in _surfaces:
			if surface["material"] == material:
				_current = surface
				return
		_current = {
			"material": material, "verts": PackedVector3Array(), "normals": PackedVector3Array(),
			"tangents": PackedFloat32Array(), "uvs": PackedVector2Array(), "indices": PackedInt32Array(),
		}
		_surfaces.append(_current)

	## Sweeps a cross-section along +Y. Each ring is [y, scale x, scale z]
	## with optional [offset x, offset z, blend to `shape_b`]. Rings may go
	## back on themselves (a brim); the outside is on the left of the
	## profile as it is walked.
	func loft(shape: PackedVector2Array, rings: Array, closed: bool = true, flat: bool = false,
			shape_b: PackedVector2Array = PackedVector2Array()) -> void:
		var grid: Array[PackedVector3Array] = []
		for ring: Array in rings:
			var y: float = ring[0]
			var sx: float = ring[1]
			var sz: float = ring[2]
			var dx: float = ring[3] if ring.size() > 3 else 0.0
			var dz: float = ring[4] if ring.size() > 4 else 0.0
			var mix: float = ring[5] if ring.size() > 5 else 0.0
			var points := PackedVector3Array()
			for j in shape.size():
				var p := shape[j]
				if mix > 0.0:
					p = p.lerp(shape_b[j], mix)
				points.append(transform * Vector3(dx + p.x * sx, y, dz + p.y * sz))
			grid.append(points)
		_grid(grid, closed, flat)

	## A tube along a path: each point gets a cross-section `radii` wide
	## (x across `side`, y the other way).
	func tube(path: PackedVector3Array, radii: PackedVector2Array, sides: int = 8,
			side: Vector3 = Vector3.RIGHT) -> void:
		var shape := _circle(sides)
		var grid: Array[PackedVector3Array] = []
		for i in path.size():
			var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
			ahead = ahead.normalized()
			var across := (side - ahead * side.dot(ahead))
			if across.length() < 0.001:
				across = ahead.cross(Vector3.UP)
			across = across.normalized()
			var other := ahead.cross(across)
			var points := PackedVector3Array()
			for p in shape:
				points.append(transform * (path[i] + across * p.x * radii[i].x + other * p.y * radii[i].y))
			grid.append(points)
		_grid(grid, true, false)

	## An ellipsoid.
	func ball(radius: Vector3, at: Vector3 = Vector3.ZERO, sides: int = 12, rings: int = 7) -> void:
		var profile: Array = []
		for i in rings + 1:
			var t := -PI * 0.5 + PI * i / rings
			profile.append([at.y + sin(t) * radius.y, cos(t) * radius.x, cos(t) * radius.z, at.x, at.z])
		loft(_circle(sides), profile)

	## A box with flat faces.
	func box(size: Vector3, at: Vector3 = Vector3.ZERO) -> void:
		var square := PackedVector2Array([Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)])
		var h := size * 0.5
		loft(square, [
			[at.y - h.y, 0.0, 0.0, at.x, at.z], [at.y - h.y, h.x, h.z, at.x, at.z],
			[at.y + h.y, h.x, h.z, at.x, at.z], [at.y + h.y, 0.0, 0.0, at.x, at.z],
		], true, true)

	## The finished mesh, with each surface's material set on it.
	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for surface in _surfaces:
			var verts: PackedVector3Array = surface["verts"]
			if verts.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = surface["normals"]
			arrays[Mesh.ARRAY_TANGENT] = surface["tangents"]
			arrays[Mesh.ARRAY_TEX_UV] = surface["uvs"]
			arrays[Mesh.ARRAY_INDEX] = surface["indices"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, surface["material"])
		return mesh

	func _grid(grid: Array[PackedVector3Array], closed: bool, flat: bool) -> void:
		var rows := grid.size()
		var columns := grid[0].size()
		if rows < 2 or columns < 2:
			return
		# Texture coordinates in metres: around the ring and along the profile.
		var around := 0.0
		for row in grid:
			var length := 0.0
			for j in columns - (0 if closed else 1):
				length += row[j].distance_to(row[(j + 1) % columns])
			around += length / rows
		var along := PackedFloat32Array([0.0])
		for i in range(1, rows):
			var step := 0.0
			for j in columns:
				step += grid[i][j].distance_to(grid[i - 1][j])
			along.append(along[i - 1] + step / columns)
		var spans := columns if closed else columns - 1
		if flat:
			_flat(grid, closed, spans, around, along)
			return

		var verts: PackedVector3Array = _current["verts"]
		var normals: PackedVector3Array = _current["normals"]
		var tangents: PackedFloat32Array = _current["tangents"]
		var uvs: PackedVector2Array = _current["uvs"]
		var indices: PackedInt32Array = _current["indices"]
		var base := verts.size()
		var width := spans + 1
		var normal_grid: Array[PackedVector3Array] = []
		var tangent_grid: Array[PackedVector3Array] = []
		for i in rows:
			var normal_row := PackedVector3Array()
			var tangent_row := PackedVector3Array()
			for j in columns:
				var u := _around(grid, i, j, closed)
				var v := grid[mini(i + 1, rows - 1)][j] - grid[maxi(i - 1, 0)][j]
				normal_row.append(v.cross(u))
				tangent_row.append(u)
			normal_grid.append(normal_row)
			tangent_grid.append(tangent_row)
		# Tips where a ring shrinks to a point borrow the next ring's normals.
		for i in rows:
			for j in columns:
				if normal_grid[i][j].length() < 1e-9:
					var near := i + 1 if i + 1 < rows else i - 1
					var tip := grid[i][j] - (grid[near][j] + grid[near][(j + 1) % columns]) * 0.5
					normal_grid[i][j] = normal_grid[near][j] if normal_grid[near][j].length() > 1e-9 else tip
		for i in rows:
			for k in width:
				var j := k % columns
				var normal := normal_grid[i][j].normalized()
				var tangent := tangent_grid[i][j]
				tangent = (tangent - normal * tangent.dot(normal))
				if tangent.length() < 1e-6:
					tangent = normal.cross(Vector3.UP) if absf(normal.y) < 0.9 else normal.cross(Vector3.RIGHT)
				tangent = tangent.normalized()
				var down := grid[mini(i + 1, rows - 1)][j] - grid[maxi(i - 1, 0)][j]
				var sign := 1.0 if normal.cross(tangent).dot(down) >= 0.0 else -1.0
				verts.append(grid[i][j])
				normals.append(normal)
				tangents.append_array([tangent.x, tangent.y, tangent.z, sign])
				uvs.append(Vector2(around * k / spans, along[i]) * uv_density)
		for i in rows - 1:
			for k in spans:
				var a := base + i * width + k
				var b := a + 1
				var c := a + width
				var d := c + 1
				var facing := normals[a] + normals[b] + normals[c] + normals[d]
				_tri(indices, verts, a, b, c, facing)
				_tri(indices, verts, c, b, d, facing)

	func _flat(grid: Array[PackedVector3Array], _closed: bool, spans: int, around: float,
			along: PackedFloat32Array) -> void:
		var columns := grid[0].size()
		for i in grid.size() - 1:
			for k in spans:
				var j2 := (k + 1) % columns
				var quad := [grid[i][k], grid[i][j2], grid[i + 1][k], grid[i + 1][j2]]
				var uv := [Vector2(around * k / spans, along[i]), Vector2(around * (k + 1) / spans, along[i]),
						Vector2(around * k / spans, along[i + 1]), Vector2(around * (k + 1) / spans, along[i + 1])]
				# Same sense as the smooth normals: along the profile, crossed with around it.
				var u: Vector3 = (quad[1] - quad[0]) + (quad[3] - quad[2])
				var v: Vector3 = (quad[2] - quad[0]) + (quad[3] - quad[1])
				var normal := v.cross(u)
				if normal.length() < 1e-12:
					continue
				_quad(quad, uv, normal.normalized())

	func _quad(quad: Array, uv: Array, normal: Vector3) -> void:
		var verts: PackedVector3Array = _current["verts"]
		var normals: PackedVector3Array = _current["normals"]
		var tangents: PackedFloat32Array = _current["tangents"]
		var uvs: PackedVector2Array = _current["uvs"]
		var indices: PackedInt32Array = _current["indices"]
		var base := verts.size()
		var tangent: Vector3 = quad[1] - quad[0]
		if tangent.length() < 1e-6:
			tangent = quad[3] - quad[2]
		tangent = (tangent - normal * tangent.dot(normal)).normalized()
		for n in 4:
			verts.append(quad[n])
			normals.append(normal)
			tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			uvs.append(uv[n] * uv_density)
		_tri(indices, verts, base, base + 1, base + 2, normal)
		_tri(indices, verts, base + 2, base + 1, base + 3, normal)

	func _around(grid: Array[PackedVector3Array], i: int, j: int, closed: bool) -> Vector3:
		var columns := grid[i].size()
		var after := (j + 1) % columns if closed else mini(j + 1, columns - 1)
		var before := (j - 1 + columns) % columns if closed else maxi(j - 1, 0)
		return grid[i][after] - grid[i][before]

	## Adds a triangle whose front (clockwise, as Godot draws it) faces `facing`.
	static func _tri(indices: PackedInt32Array, verts: PackedVector3Array, a: int, b: int, c: int,
			facing: Vector3) -> void:
		var normal := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		if normal.length_squared() < 1e-14:
			return
		if normal.dot(facing) > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	static func _circle(sides: int) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in sides:
			var angle := TAU * i / sides
			points.append(Vector2(cos(angle), sin(angle)))
		return points


## Kit for one skinned mesh (Oathless skin_kit.gd): every vertex also gets a colour and up to four bone weights.
class SkinKit extends Kit:
	## A Rig.Kit for one skinned mesh (a Skeleton3D and a Skin): besides its
	## shape every vertex gets a colour, which a vertex-colour material takes as
	## its albedo, and up to four bone weights. Set `color` and `bones`, add
	## shapes, then paint() them before changing either; commit() paints what
	## is left. Many parts of one colour scheme then cost one material and one
	## draw call instead of one each.

	## Colour of the shapes added since the last paint(): a Color, or a
	## Callable(Vector3) -> Color of where the vertex is (in the rest pose).
	var color: Variant = Color.WHITE
	## Their bone weights: a bone index, or a Callable(Vector3) -> Array of
	## [bone, weight] pairs (at most four, any total).
	var bones: Variant = 0


	## Gives every vertex added since the last call the current colour and bones.
	func paint() -> void:
		for surface in _surfaces:
			if not surface.has("colors"):
				surface["colors"] = PackedColorArray()
				surface["bones"] = PackedInt32Array()
				surface["weights"] = PackedFloat32Array()
			var verts: PackedVector3Array = surface["verts"]
			var colors: PackedColorArray = surface["colors"]
			var indices: PackedInt32Array = surface["bones"]
			var weights: PackedFloat32Array = surface["weights"]
			for k in range(colors.size(), verts.size()):
				var at := verts[k]
				colors.append(color.call(at) if color is Callable else color)
				var pairs: Array = bones.call(at) if bones is Callable else [[bones, 1.0]]
				var total := 0.0
				for pair: Array in pairs:
					total += pair[1]
				for n in 4:
					if n < pairs.size() and total > 0.0:
						indices.append(pairs[n][0])
						weights.append(pairs[n][1] / total)
					else:
						indices.append(0)
						weights.append(0.0)
			surface["colors"] = colors
			surface["bones"] = indices
			surface["weights"] = weights


	## The finished mesh, with colours and bone weights, each surface's
	## material set on it.
	func commit() -> ArrayMesh:
		paint()
		var mesh := ArrayMesh.new()
		for surface in _surfaces:
			var verts: PackedVector3Array = surface["verts"]
			if verts.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = surface["normals"]
			arrays[Mesh.ARRAY_TANGENT] = surface["tangents"]
			arrays[Mesh.ARRAY_TEX_UV] = surface["uvs"]
			arrays[Mesh.ARRAY_COLOR] = surface["colors"]
			arrays[Mesh.ARRAY_BONES] = surface["bones"]
			arrays[Mesh.ARRAY_WEIGHTS] = surface["weights"]
			arrays[Mesh.ARRAY_INDEX] = surface["indices"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, surface["material"])
		return mesh


	## Bone weights for a vertex near a chain of joints, blending across each
	## joint: `joints` J0..Jm (rest pose), `chain` the m+2 bones before J0,
	## between each pair, and after Jm, `radii` how far either side of each
	## joint the two bones are mixed.
	static func chain_weights(at: Vector3, joints: PackedVector3Array, chain: PackedInt32Array,
			radii: PackedFloat32Array) -> Array:
		# Where along the chain the vertex is (metres from J0, below 0 before it).
		var best := INF
		var arc := 0.0
		var start := 0.0
		var count := joints.size()
		var marks := PackedFloat32Array([0.0])
		for k in count - 1:
			var a := joints[k]
			var b := joints[k + 1]
			var length := a.distance_to(b)
			var t := (at - a).dot(b - a) / maxf(length * length, 1e-6)
			var lo := -INF if k == 0 else 0.0
			var hi := INF if k == count - 2 else 1.0
			var clamped := clampf(t, maxf(lo, -2.0), minf(hi, 3.0))
			var distance := at.distance_to(a.lerp(b, clampf(t, 0.0, 1.0)))
			if distance < best - 1e-5:
				best = distance
				arc = start + clamped * length
			start += length
			marks.append(start)
		var bone := 0
		for k in count:
			if arc >= marks[k]:
				bone = k + 1
		for k in count:
			var r := radii[k]
			if r > 0.0 and absf(arc - marks[k]) < r:
				var t := smoothstep(marks[k] - r, marks[k] + r, arc)
				return [[chain[k], 1.0 - t], [chain[k + 1], t]]
		return [[chain[bone], 1.0]]
