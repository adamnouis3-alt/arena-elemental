extends RefCounted

const Land := preload("res://landscape/valley_data.gd")
const Pine := preload("res://landscape/foliage_pine.gd")

static func install(world, valley: Node3D) -> int:
	var pines: Pine = valley.pines
	var profile := _bark_radius(pines.close_wood)
	for tree in world.trees:
		# Se conserva el mismo diccionario que activa y desactiva Interact al talar y rebrotar.
		tree.col.r = profile
	var flora = valley.flora
	if flora == null: return 0
	for pose: Transform3D in flora.trunks:
		var p := pose.origin
		for col in world.cols.near_cols(p.x,p.z):
			if is_equal_approx(col.x,p.x) and is_equal_approx(col.z,p.z) and col.t == null:
				col.r = profile*pose.basis.x.length()
				break
	var far := 0
	for form in [Pine.Form.VIEJO,Pine.Form.JOVEN]:
		var parts: Array[Dictionary] = pines.form_meshes(form).mid_wood
		var radius := _bark_radius(parts)
		if DisplayServer.get_name() == "headless":
			# El servidor gráfico ficticio no devuelve las transformaciones de MultiMesh.
			for stand: Array in flora.DISTANT:
				for i in range(stand.size()):
					var row: Array = stand[i]
					if i%2 == form-1 and flora.plantable(Vector2(row[0],row[1]),.56,.48,.17):
						_add_far(world,flora.pine_pose(row),radius)
						far += 1
			continue
		for part in parts:
			if not part.trunk: continue
			var local: Transform3D = part.transform
			local.origin.y -= Pine.WOOD_SINK
			var inverse := local.affine_inverse()
			for node in flora.get_children():
				if not node is MultiMeshInstance3D or node.multimesh.mesh != part.mesh: continue
				for i in range(node.multimesh.instance_count):
					var pose: Transform3D = node.global_transform*node.multimesh.get_instance_transform(i)*inverse
					_add_far(world,pose,radius)
					far += 1
	return far


static func _add_far(world, pose: Transform3D, radius: float) -> void:
	var p := pose.origin
	world.cols.add_col_h(p.x,p.z,radius*pose.basis.x.length(),4.6*pose.basis.y.length(),Land.ground(p.x,p.z),&"pino_lejano")


static func _bark_radius(parts: Array[Dictionary]) -> float:
	for part in parts:
		if not part.trunk: continue
		var pose: Transform3D = part.transform
		var mesh: Mesh = part.mesh
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var radii := PackedFloat32Array()
		for vertex in vertices:
			var p := pose*vertex
			# El cuello de corteza por encima del arranque excluye las raíces y el faldón.
			if p.y > .54+Pine.WOOD_SINK and p.y < .90+Pine.WOOD_SINK:
				radii.append(Vector2(p.x,p.z).length())
		if not radii.is_empty():
			radii.sort()
			return radii[floori(radii.size()/3.)]
	return .37
