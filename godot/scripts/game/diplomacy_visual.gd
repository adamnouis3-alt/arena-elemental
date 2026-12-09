## Señales visibles de los grupos que aceptaron los tratos de la Torre.
extends RefCounted

const COR := "res://scripts/sim/corruption.gd"
const RW := "res://scripts/sim/race_wars.gd"


static func apply(root: Node3D, o: Dictionary, w) -> void:
	_flag(root, o)
	var race: String = load(RW).fac_of(o)
	var corrupted: bool = race != "" and load(COR).is_corrupt(w, o) and not o.has("dpl")
	if corrupted:
		_tint(root)
		_mark(root)
	else:
		_restore(root)


static func _flag(root: Node3D, o: Dictionary) -> void:
	var envoy := o.has("dpl") or o.has("swr")
	if not envoy:
		var old = root.get_node_or_null("Estandarte")
		if old != null:
			root.remove_child(old)
			old.free()
		return
	if root.has_node("Estandarte"):
		return
	var pole := Node3D.new()
	pole.name = "Estandarte"
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.025
	pm.bottom_radius = 0.035
	pm.height = 1.15
	post.mesh = pm
	post.position = Vector3(0, 2.3, 0)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#d8c8a4")
	post.material_override = metal
	pole.add_child(post)
	var cloth := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(0.48, 0.3)
	cloth.mesh = fm
	cloth.position = Vector3(0.24, 2.65, 0)
	var race := String(o.get("dprace", "delfo"))
	var color := Color("#7d22d2") if o.has("swr") or bool(o.get("dpsh", false)) else Color(String(load(RW).COL.get(race, "#eeeeee")))
	var fabric := StandardMaterial3D.new()
	fabric.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.albedo_color = color
	fabric.emission_enabled = true
	fabric.emission = color * 0.35
	cloth.material_override = fabric
	pole.add_child(cloth)
	root.add_child(pole)


static func _tint(root: Node3D) -> void:
	if not root.has_meta("dip_mats"):
		var originals: Array = []
		for node in root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var mat = mi.get_surface_override_material(i)
				if mat == null:
					mat = mi.mesh.surface_get_material(i)
				originals.append([mi, i, mat])
				var tinted: Material = (mat as Material).duplicate() if mat is Material else StandardMaterial3D.new()
				if tinted is StandardMaterial3D:
					(tinted as StandardMaterial3D).albedo_color = (tinted as StandardMaterial3D).albedo_color.lerp(Color(0.19, 0.1, 0.25), 0.62)
					(tinted as StandardMaterial3D).emission_enabled = true
					(tinted as StandardMaterial3D).emission = Color(0.12, 0.025, 0.2)
					(tinted as StandardMaterial3D).emission_energy_multiplier = 0.28
				mi.set_surface_override_material(i, tinted)
		root.set_meta("dip_mats", originals)


static func _restore(root: Node3D) -> void:
	if root.has_meta("dip_mats"):
		for row in root.get_meta("dip_mats"):
			if is_instance_valid(row[0]):
				(row[0] as MeshInstance3D).set_surface_override_material(int(row[1]), row[2])
		root.remove_meta("dip_mats")
	var mark = root.get_node_or_null("SombraMarca")
	if mark != null:
		root.remove_child(mark)
		mark.free()
	for node in root.find_children("OjoSombra*", "MeshInstance3D", false, false):
		root.remove_child(node)
		node.free()


static func _mark(root: Node3D) -> void:
	if not root.has_node("SombraMarca"):
		var ring := MeshInstance3D.new()
		ring.name = "SombraMarca"
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.065
		mesh.outer_radius = 0.09
		mesh.rings = 4
		mesh.ring_segments = 24
		ring.mesh = mesh
		ring.position.y = 0.08
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#a32cff")
		mat.emission_enabled = true
		mat.emission = Color("#7411e8")
		mat.emission_energy_multiplier = 1.8
		ring.material_override = mat
		root.add_child(ring)
	if root.find_children("OjoSombra*", "MeshInstance3D", false, false).is_empty():
		for i in 2:
			var eye := MeshInstance3D.new()
			eye.name = "OjoSombra%d" % (i + 1)
			eye.mesh = SphereMesh.new()
			eye.scale = Vector3(0.055, 0.045, 0.035)
			eye.position = Vector3(-0.13 if i == 0 else 0.13, 1.78, 0.56)
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.albedo_color = Color("#ff163b")
			em.emission_enabled = true
			em.emission = Color("#ff102b")
			em.emission_energy_multiplier = 2.2
			eye.material_override = em
			root.add_child(eye)
