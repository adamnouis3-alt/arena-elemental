extends RefCounted
## Acabado local del jabalí del Valle sobre las mallas y pivotes de producción.

const HEAD_MESH := "Brow, flared snout and upper teeth"
const JAW_MESH := "Hinged jaw with paired lower tusks"

# Coordenadas de jabaliHeadJaw en el GLB (+Z hacia el hocico). La raíz queda dentro del labio.
const ROOT := Vector3(0.062, -0.131, 0.310)
const SWEEP := Vector3(0.320, -0.280, 0.392)
const CURL := Vector3(0.510, -0.047, 0.443)
const TIP := Vector3(0.398, 0.266, 0.479)
const RINGS := 28
const SIDES := 12

static var _cleaned: Dictionary[Mesh, ArrayMesh] = {}
static var _ivory_mesh: ArrayMesh


static func apply(visual: Node3D) -> bool:
	if visual.has_meta("valley_boar_tusks"):
		return true
	var head := visual.find_child("jabaliHead", true, false) as Node3D
	if head == null:
		return false
	var jaw := head.get_node_or_null("jabaliHeadJaw") as Node3D
	if jaw == null:
		return false
	var brow := head.get_node_or_null(HEAD_MESH) as MeshInstance3D
	var lip := jaw.get_node_or_null(JAW_MESH) as MeshInstance3D
	if brow == null or lip == null:
		return false
	var clean_brow := _without_canines(brow.mesh, false)
	var clean_lip := _without_canines(lip.mesh, true)
	if clean_brow == null or clean_lip == null:
		return false
	brow.mesh = clean_brow
	lip.mesh = clean_lip

	# El GLB ya lleva iris ámbar, pupilas y un reflejo pequeño bajo los ojos añadidos.
	for eye_name in ["AnimeEyeL", "AnimeEyeR"]:
		var eye := head.get_node_or_null(eye_name)
		if eye != null:
			eye.free()
	var mats: Array = visual.get("mats")
	for entry in mats:
		var hide := entry as StandardMaterial3D
		if hide != null:
			hide.albedo_color *= Color(0.81, 0.90, 0.98)
			hide.roughness = maxf(hide.roughness, 0.89)
			hide.metallic_specular = minf(hide.metallic_specular, 0.25)

	if _ivory_mesh == null:
		_ivory_mesh = _make_tusks()
	var ivory := StandardMaterial3D.new()
	ivory.vertex_color_use_as_albedo = true
	ivory.roughness = 0.82
	ivory.metallic_specular = 0.24
	var tusks := MeshInstance3D.new()
	tusks.name = "ValleyBoarTusks"
	tusks.mesh = _ivory_mesh
	tusks.material_override = ivory
	jaw.add_child(tusks)
	mats.append(ivory)
	visual.set_meta("valley_boar_tusks", tusks)
	return true


# Los caninos son componentes separados dentro de una sola superficie pintada.
# Se reúnen también las costuras de posición donde la exportación separó las aristas planas.
static func _without_canines(source: Mesh, lower: bool) -> ArrayMesh:
	if source == null:
		return null
	if _cleaned.has(source):
		return _cleaned[source]
	if source.get_surface_count() != 1 or source.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return null
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		return null
	var parents := PackedInt32Array()
	parents.resize(vertices.size())
	var positions := {}
	for i in vertices.size():
		var key := vertices[i]
		if not positions.has(key):
			positions[key] = i
		parents[i] = positions[key]
	for i in range(0, indices.size(), 3):
		var root := _component(parents, indices[i])
		parents[_component(parents, indices[i + 1])] = root
		parents[_component(parents, indices[i + 2])] = root
	var bounds: Dictionary[int, AABB] = {}
	for i in indices:
		var root := _component(parents, i)
		bounds[root] = bounds.get(root, AABB(vertices[i], Vector3.ZERO)).expand(vertices[i])
	var removed := {}
	for root in bounds:
		var box := bounds[root]
		var inner_x := absf(box.get_center().x) - box.size.x * 0.5
		if lower:
			if inner_x > 0.06 and box.size.y > 0.30 and box.position.z > 0.23:
				removed[root] = true
		elif inner_x > 0.10 and box.size.y > 0.12 and box.position.z > 0.46 and box.end.z < 0.60:
			removed[root] = true
	if removed.size() != 2:
		return null
	var excluded := PackedByteArray()
	excluded.resize(vertices.size())
	for i in vertices.size():
		excluded[i] = int(removed.has(_component(parents, i)))
	arrays[Mesh.ARRAY_INDEX] = _filter_triangles(indices, excluded)

	# Los LOD del importador comparten los mismos vértices (índices de 16 bits en estas mallas).
	var lods := {}
	var packed := RenderingServer.mesh_get_surface(source.get_rid(), 0)
	if vertices.size() <= 65536:
		for lod in packed.get("lods", []):
			var bytes: PackedByteArray = lod.index_data
			var lod_indices := PackedInt32Array()
			lod_indices.resize(bytes.size() >> 1)
			for i in lod_indices.size():
				lod_indices[i] = bytes.decode_u16(i * 2)
			var filtered := _filter_triangles(lod_indices, excluded)
			if not filtered.is_empty():
				lods[lod.edge_length] = filtered
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	mesh.surface_set_material(0, source.surface_get_material(0))
	_cleaned[source] = mesh
	return mesh


static func _component(parents: PackedInt32Array, i: int) -> int:
	while parents[i] != i:
		parents[i] = parents[parents[i]]
		i = parents[i]
	return i


static func _filter_triangles(indices: PackedInt32Array, excluded: PackedByteArray) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if excluded[a] == 0 and excluded[b] == 0 and excluded[c] == 0:
			kept.append(a)
			kept.append(b)
			kept.append(c)
	return kept


static func _make_tusks() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for sign_x in [-1.0, 1.0]:
		var mirror := Vector3(sign_x, 1.0, 1.0)
		var first := vertices.size()
		for ring in RINGS:
			var t := float(ring) / RINGS
			var center := ROOT.bezier_interpolate(SWEEP, CURL, TIP, t) * mirror
			var tangent := (ROOT.bezier_derivative(SWEEP, CURL, TIP, t) * mirror).normalized()
			var u := Vector3.BACK.cross(tangent).normalized()
			var v := tangent.cross(u)
			var radius := 0.039 * pow(1.0 - t, 0.77)
			for side in SIDES:
				var angle := TAU * float(side) / SIDES
				var cu := cos(angle)
				var sv := sin(angle)
				var groove := 1.0 + 0.035 * cos(angle * 5.0 + t * 3.0) * (1.0 - t)
				vertices.append(center + radius * groove * (u * cu + v * sv * 0.84))
				normals.append((u * cu + v * (sv / 0.84) + tangent * (0.05 + t * 0.09)).normalized())
				var ivory := Color(0.38, 0.24, 0.13).lerp(Color(0.90, 0.81, 0.66), smoothstep(0.0, 0.46, t))
				var grain := 0.96 + 0.027 * cos(angle * 5.0 + t * 3.0) + 0.018 * sin(t * 53.0) * (1.0 - t)
				colors.append(Color(ivory.r * grain, ivory.g * grain, ivory.b * grain))
		var tip := vertices.size()
		vertices.append(TIP * mirror)
		normals.append(((TIP - CURL) * mirror).normalized())
		colors.append(Color(0.90, 0.81, 0.66))
		var base := vertices.size()
		vertices.append(ROOT * mirror)
		normals.append(((ROOT - SWEEP) * mirror).normalized())
		colors.append(Color(0.38, 0.24, 0.13))
		for side in SIDES:
			var next := (side + 1) % SIDES
			indices.append_array([first + side, first + next, base])
			for ring in RINGS - 1:
				var row := first + ring * SIDES
				var above := row + SIDES
				indices.append_array([row + side, above + side, row + next, row + next, above + side, above + next])
			var last := tip - SIDES
			indices.append_array([last + side, tip, last + next])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
