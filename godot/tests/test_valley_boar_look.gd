extends SceneTree

const Creature := preload("res://scripts/game/creature_visual.gd")
const Look := preload("res://landscape/valley_fauna_look.gd")
const Boar := preload("res://scripts/game/valley_boar_look.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var base := specimen("jabali", false)
	var valley := specimen("jabali", true)
	var base_head := base.head.get_node(Boar.HEAD_MESH) as MeshInstance3D
	var base_jaw := base.jaw.get_node(Boar.JAW_MESH) as MeshInstance3D
	var enabled := not ("--jabali-acabado-base" in OS.get_cmdline_user_args() or "--fauna-estilo-base" in OS.get_cmdline_user_args())
	var tusks := valley.jaw.get_node_or_null("ValleyBoarTusks") as MeshInstance3D
	check(base_head.mesh.surface_get_array_index_len(0) == 5142 and base_jaw.mesh.surface_get_array_index_len(0) == 3408,
		"El jabalí fuera del Valle conserva los índices originales")
	check(base.head.has_node("AnimeEyeL") and not base_head.has_meta("no_toon"), "El acabado clásico sigue disponible")
	check((tusks != null) == enabled, "La variante del Valle respeta los dos argumentos de estilo")
	var armored := specimen("jabali_acorazado", true)
	check(armored.find_child("Barding", true, false) != null and not armored.has_meta("valley_boar_tusks"),
		"El jabalí acorazado conserva la barda y su variante")
	if tusks != null:
		verify_finish(base, valley, tusks, base_head, base_jaw)
	else:
		check(valley.head.has_node("AnimeEyeL") and not valley.head.get_node(Boar.HEAD_MESH).has_meta("no_toon"),
			"El argumento de estilo recupera los ojos y materiales clásicos")
	quit(1 if failures else 0)


func verify_finish(base: Creature, valley: Creature, tusks: MeshInstance3D,
		base_head: MeshInstance3D, base_jaw: MeshInstance3D) -> void:
	var brow := valley.head.get_node(Boar.HEAD_MESH) as MeshInstance3D
	var lip := valley.jaw.get_node(Boar.JAW_MESH) as MeshInstance3D
	check(valley.head.transform.is_equal_approx(base.head.transform) and valley.jaw.transform.is_equal_approx(base.jaw.transform),
		"Se conservan ambos pivotes de producción")
	check(not valley.head.has_node("AnimeEyeL") and not valley.head.has_node("AnimeEyeR"), "Quedan a la vista los ojos del GLB")
	check(tusks.has_meta("no_toon") and brow.has_meta("no_toon") and lip.has_meta("no_toon"), "Acabado natural en cabeza, mandíbula y marfil")
	check(valid_subset(base_head.mesh, brow.mesh, 152) and valid_subset(base_jaw.mesh, lip.mesh, 272),
		"Se eliminan los dos pares antiguos y se conservan los LOD del resto de la boca")

	var a := tusks.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var clockwise := true
	for i in range(0, idx.size(), 3):
		var p := idx[i]
		var q := idx[i + 1]
		var r := idx[i + 2]
		var face := (verts[r] - verts[p]).cross(verts[q] - verts[p])
		clockwise = clockwise and face.dot(normals[p] + normals[q] + normals[r]) > 0.0
	check(clockwise, "Las caras del marfil miran hacia fuera en ambos lados")
	var half := verts.size() >> 1
	var embedded := true
	for i in Boar.SIDES:
		embedded = embedded and inside_lip(lip.mesh, verts[i]) and inside_lip(lip.mesh, verts[half + i])
	check(embedded, "Los dos anillos de raíz quedan dentro de la mandíbula")
	var arc := 0.0
	for i in 100:
		arc += Boar.ROOT.bezier_interpolate(Boar.SWEEP, Boar.CURL, Boar.TIP, i / 100.0).distance_to(
			Boar.ROOT.bezier_interpolate(Boar.SWEEP, Boar.CURL, Boar.TIP, (i + 1) / 100.0))
	var size := tusks.mesh.get_aabb().size
	print("Marfil (unidades GLB): arco ", arc, ", dimensiones del par ", size)
	check(size.x > 0.84 and size.y > 0.44 and size.z > 0.19 and arc > 0.59,
		"El par ensancha y eleva la silueta y cada curva avanza hacia el hocico")

	var point := Boar.TIP * Vector3(-1, 1, 1)
	var before := valley.head.to_local(tusks.to_global(point))
	var o := {"wob": 0.13, "pose": 1, "id": "prueba-jabali"}
	for i in 12:
		base.anim(o, 2.0, i / 60.0, 1.0 / 60.0)
		valley.anim(o, 2.0, i / 60.0, 1.0 / 60.0)
	check(valley.jaw.rotation.x > 0.35 and before.distance_to(valley.head.to_local(tusks.to_global(point))) > 0.10
		and tusks.to_global(point).is_equal_approx(valley.jaw.to_global(point))
		and valley.head.transform.is_equal_approx(base.head.transform) and valley.jaw.transform.is_equal_approx(base.jaw.transform),
		"El mordisco anima cabeza y mandíbula como en el original y arrastra los colmillos")
	check(brow.material_overlay != null and tusks.material_overlay == null, "El pelaje individual se aplica sin teñir el marfil")
	var ivory := tusks.material_override as StandardMaterial3D
	valley.set_flash(0.4, "#cc4020")
	check(ivory.roughness > 0.8 and ivory.emission_enabled, "Marfil mate que sigue el destello de impacto")
	valley.set_flash(0.0, "#cc4020")
	check(not ivory.emission_enabled, "El destello se limpia")


func valid_subset(source: Mesh, replacement: Mesh, removed_triangles: int) -> bool:
	var before := RenderingServer.mesh_get_surface(source.get_rid(), 0)
	var after := RenderingServer.mesh_get_surface(replacement.get_rid(), 0)
	var old_lods: Array = before.get("lods", [])
	var new_lods: Array = after.get("lods", [])
	if old_lods.size() != new_lods.size() or before.index_count - after.index_count != 3 * removed_triangles:
		return false
	var legacy_indices := PackedByteArray()
	legacy_indices.resize(before.vertex_count)
	for index in source.surface_get_arrays(0)[Mesh.ARRAY_INDEX]:
		legacy_indices[index] = 1
	for index in replacement.surface_get_arrays(0)[Mesh.ARRAY_INDEX]:
		legacy_indices[index] = 0
	for i in old_lods.size():
		var data: PackedByteArray = new_lods[i].index_data
		if data.size() > old_lods[i].index_data.size() or new_lods[i].edge_length != old_lods[i].edge_length:
			return false
		for offset in range(0, data.size(), 2):
			if legacy_indices[data.decode_u16(offset)] != 0:
				return false
	return true


func inside_lip(mesh: Mesh, point: Vector3) -> bool:
	var ray := Vector3(1.0 if point.x > 0.0 else -1.0, 0.0, 0.0)
	var a := mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var distance := INF
	var exit := false
	for i in range(0, idx.size(), 3):
		var v0 := p[idx[i]]
		var v1 := p[idx[i + 1]]
		var v2 := p[idx[i + 2]]
		var hit: Variant = Geometry3D.ray_intersects_triangle(point, ray, v0, v1, v2)
		if hit != null and point.distance_to(hit) < distance:
			distance = point.distance_to(hit)
			exit = (v2 - v0).cross(v1 - v0).dot(ray) > 0.0
	return exit


func specimen(kind: String, is_valley: bool) -> Creature:
	var visual := Creature.new()
	Look.setup(visual, kind, is_valley)
	root.add_child(visual)
	return visual


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)
